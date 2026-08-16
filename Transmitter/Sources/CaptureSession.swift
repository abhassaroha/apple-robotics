import Foundation
import AVFoundation
import UIKit
import CoreImage
import Combine
import RoboticsProtocol

/// Represents the status and lifecycle states of the camera hardware.
public enum CameraState: Equatable {
    case uninitialized
    case requestingPermission
    case unauthorized
    case noDeviceAvailable
    case running
    case stopped
    case error(String)

    public var isActive: Bool {
        self == .running
    }

    public var title: String {
        switch self {
        case .uninitialized:
            return "Camera Ready"
        case .requestingPermission:
            return "Requesting Camera Access…"
        case .unauthorized:
            return "Camera Access Denied"
        case .noDeviceAvailable:
            return "No Camera Detected"
        case .running:
            return "Camera Active"
        case .stopped:
            return "Camera Inactive"
        case .error:
            return "Camera Error"
        }
    }

    public var message: String {
        switch self {
        case .uninitialized:
            return "Tap the power button to initialize and start the camera feed."
        case .requestingPermission:
            return "Please allow camera access when prompted by the system."
        case .unauthorized:
            return "Camera permission is required to scan cards, capture legends, and stream video. Enable access in System Settings."
        case .noDeviceAvailable:
            return "No camera device was detected on this hardware. Connect an external camera or ensure device permissions."
        case .running:
            return "Live camera preview active."
        case .stopped:
            return "Camera preview is paused to conserve battery and resources."
        case .error(let msg):
            return msg
        }
    }
}

/// Unified camera manager owning the AVCaptureSession for the Transmitter.
/// - Manages preview session for live viewfinder display.
/// - One-shot high-resolution JPEG still capture via AVCapturePhotoOutput.
/// - Live video frame streaming via AVCaptureVideoDataOutput.
/// - Handles camera permissions, device discovery, interruption states, and fallback when inactive.
@MainActor
final class CaptureSession: NSObject, ObservableObject {
    @Published private(set) var state: CameraState = .uninitialized
    @Published private(set) var isTorchOn: Bool = false
    @Published private(set) var currentPosition: AVCaptureDevice.Position = .back
    @Published private(set) var hasMultipleCameras: Bool = false
    @Published private(set) var isTorchAvailable: Bool = false

    let session = AVCaptureSession()

    var onFrame: ((Data, TimeInterval) -> Void)?

    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "transmitter.capture.session")
    private let videoQueue = DispatchQueue(label: "transmitter.capture.video")
    private let ciContext = CIContext(options: nil)

    private var activeDevice: AVCaptureDevice?
    private var isStreaming = false
    private var minFrameInterval: TimeInterval = 0.1
    private var lastSentAt: TimeInterval = 0
    private var isAnalyzing = false
    private var photoContinuations: [Int64: (CheckedContinuation<Data, Error>, CGFloat)] = [:]
    private var notificationTokens: [NSObjectProtocol] = []

    override init() {
        super.init()
        setupNotificationObservers()
        checkAvailableDevices()
    }

    deinit {
        for token in notificationTokens {
            NotificationCenter.default.removeObserver(token)
        }
    }

    // MARK: - Lifecycle

    func start() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            state = .requestingPermission
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if granted {
                        self.configureAndStart()
                    } else {
                        self.state = .unauthorized
                        AppLogger.shared.log(.transmitter, "Camera permission denied by user.")
                    }
                }
            }
        case .denied, .restricted:
            state = .unauthorized
            AppLogger.shared.log(.transmitter, "Camera permission restricted or denied.")
        @unknown default:
            state = .unauthorized
        }
    }

    func stop() {
        isStreaming = false
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
            Task { @MainActor [weak self] in
                self?.state = .stopped
                self?.isTorchOn = false
                AppLogger.shared.log(.transmitter, "Camera capture session stopped.")
            }
        }
    }

    func togglePower() {
        if state.isActive {
            stop()
        } else {
            start()
        }
    }

    // MARK: - Camera Controls

    func switchCamera() {
        currentPosition = (currentPosition == .back) ? .front : .back
        configureAndStart()
        AppLogger.shared.log(.transmitter, "Switched camera position to \(currentPosition == .back ? "Back" : "Front")")
    }

    func toggleTorch() {
        guard let device = activeDevice, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            if device.torchMode == .on {
                device.torchMode = .off
                isTorchOn = false
            } else {
                try device.setTorchModeOn(level: 1.0)
                isTorchOn = true
            }
            device.unlockForConfiguration()
        } catch {
            AppLogger.shared.log(.transmitter, "Torch toggle failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Streaming Controls

    func startStreaming(fps: Double) {
        minFrameInterval = 1.0 / max(1, fps)
        isStreaming = true
        if !state.isActive {
            start()
        }
    }

    func stopStreaming() {
        isStreaming = false
    }

    // MARK: - Still Photo Capture

    func captureStillJPEG(quality: CGFloat = 0.85) async throws -> Data {
        guard state.isActive else {
            throw NSError(
                domain: "Transmitter.CaptureSession",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Camera is not active (\(state.title)). Turn on the camera to capture."]
            )
        }

        return try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: NSError(
                        domain: "Transmitter.CaptureSession",
                        code: -2,
                        userInfo: [NSLocalizedDescriptionKey: "Capture session is unavailable."]
                    ))
                    return
                }

                let settings: AVCapturePhotoSettings
                if self.photoOutput.availablePhotoCodecTypes.contains(.jpeg) {
                    settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
                } else {
                    settings = AVCapturePhotoSettings()
                }

                Task { @MainActor in
                    self.photoContinuations[settings.uniqueID] = (continuation, quality)
                }

                self.photoOutput.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    // MARK: - Internal Configuration

    private func configureAndStart() {
        sessionQueue.async { [weak self] in
            guard let self else { return }

            self.session.beginConfiguration()
            self.session.sessionPreset = .high

            // Remove existing inputs
            for input in self.session.inputs {
                self.session.removeInput(input)
            }

            guard let device = self.selectDevice(for: self.currentPosition) else {
                self.session.commitConfiguration()
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.state = .noDeviceAvailable
                    self.activeDevice = nil
                    self.isTorchAvailable = false
                    AppLogger.shared.log(.transmitter, "No suitable video capture device found.")
                }
                return
            }

            do {
                let input = try AVCaptureDeviceInput(device: device)
                if self.session.canAddInput(input) {
                    self.session.addInput(input)
                } else {
                    self.session.commitConfiguration()
                    Task { @MainActor [weak self] in
                        self?.state = .error("Unable to add camera input to session.")
                    }
                    return
                }
            } catch {
                self.session.commitConfiguration()
                Task { @MainActor [weak self] in
                    self?.state = .error("Camera input error: \(error.localizedDescription)")
                }
                return
            }

            // Setup Photo Output
            if !self.session.outputs.contains(self.photoOutput) {
                if self.session.canAddOutput(self.photoOutput) {
                    self.session.addOutput(self.photoOutput)
                }
            }

            // Setup Video Data Output
            if !self.session.outputs.contains(self.videoOutput) {
                if self.session.canAddOutput(self.videoOutput) {
                    self.videoOutput.alwaysDiscardsLateVideoFrames = true
                    self.videoOutput.videoSettings = [
                        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
                    ]
                    self.videoOutput.setSampleBufferDelegate(self, queue: self.videoQueue)
                    self.session.addOutput(self.videoOutput)
                }
            }

            self.session.commitConfiguration()

            if !self.session.isRunning {
                self.session.startRunning()
            }

            let hasTorch = device.hasTorch
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.activeDevice = device
                self.isTorchAvailable = hasTorch
                self.state = self.session.isRunning ? .running : .stopped
                self.checkAvailableDevices()
                AppLogger.shared.log(.transmitter, "Camera started successfully (\(device.localizedName)).")
            }
        }
    }

    private func selectDevice(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [
                .builtInWideAngleCamera,
                .builtInDualCamera,
                .builtInTripleCamera,
                .builtInTrueDepthCamera
            ],
            mediaType: .video,
            position: position
        )
        if let device = discovery.devices.first {
            return device
        }
        return AVCaptureDevice.default(for: .video)
    }

    private func checkAvailableDevices() {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .builtInDualCamera, .builtInTrueDepthCamera],
            mediaType: .video,
            position: .unspecified
        )
        hasMultipleCameras = discovery.devices.count > 1
    }

    private func setupNotificationObservers() {
        let nc = NotificationCenter.default

        let t1 = nc.addObserver(forName: .AVCaptureSessionDidStartRunning, object: session, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.state = .running
        }
        let t2 = nc.addObserver(forName: .AVCaptureSessionDidStopRunning, object: session, queue: .main) { [weak self] _ in
            guard let self else { return }
            if self.state == .running {
                self.state = .stopped
            }
        }
        let t3 = nc.addObserver(forName: .AVCaptureSessionWasInterrupted, object: session, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.state = .stopped
            AppLogger.shared.log(.transmitter, "Camera session was interrupted.")
        }
        let t4 = nc.addObserver(forName: .AVCaptureSessionInterruptionEnded, object: session, queue: .main) { [weak self] _ in
            guard let self else { return }
            if self.session.isRunning {
                self.state = .running
                AppLogger.shared.log(.transmitter, "Camera session interruption ended.")
            }
        }
        let t5 = nc.addObserver(forName: .AVCaptureSessionRuntimeError, object: session, queue: .main) { [weak self] notif in
            guard let self else { return }
            if let error = notif.userInfo?[AVCaptureSessionErrorKey] as? AVError {
                self.state = .error(error.localizedDescription)
                AppLogger.shared.log(.transmitter, "Camera runtime error: \(error.localizedDescription)")
            } else {
                self.state = .error("An unknown camera capture error occurred.")
            }
        }

        notificationTokens = [t1, t2, t3, t4, t5]
    }
}

// MARK: - AVCapturePhotoCaptureDelegate

extension CaptureSession: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let uniqueID = photo.resolvedSettings.uniqueID
        Task { @MainActor in
            guard let (continuation, quality) = self.photoContinuations.removeValue(forKey: uniqueID) else { return }

            if let error = error {
                continuation.resume(throwing: error)
                return
            }

            guard let data = photo.fileDataRepresentation() else {
                continuation.resume(throwing: NSError(
                    domain: "Transmitter.CaptureSession",
                    code: -3,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to extract JPEG image data from photo capture."]
                ))
                return
            }

            if quality < 0.99, let uiImage = UIImage(data: data), let recompressed = uiImage.jpegData(compressionQuality: quality) {
                continuation.resume(returning: recompressed)
            } else {
                continuation.resume(returning: data)
            }
        }
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

extension CaptureSession: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let now = CACurrentMediaTime()

        Task { @MainActor in
            guard self.isStreaming else { return }
            guard now - self.lastSentAt >= self.minFrameInterval, !self.isAnalyzing else { return }
            self.isAnalyzing = true
            self.lastSentAt = now

            let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
            self.videoQueue.async { [weak self] in
                guard let self else { return }
                defer {
                    Task { @MainActor [weak self] in
                        self?.isAnalyzing = false
                    }
                }

                let ci = CIImage(cvPixelBuffer: pixelBuffer)
                guard let cg = self.ciContext.createCGImage(ci, from: ci.extent) else { return }
                let ui = UIImage(cgImage: cg)
                guard let jpeg = ui.jpegData(compressionQuality: 0.5) else { return }

                Task { @MainActor [weak self] in
                    self?.onFrame?(jpeg, timestamp)
                }
            }
        }
    }
}
