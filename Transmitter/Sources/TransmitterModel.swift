import Foundation
import Combine
import UIKit
import MultipeerConnectivity
import RoboticsProtocol

@MainActor
final class TransmitterModel: ObservableObject {
    @Published var mode: Mode = .generateCatalogue
    @Published private(set) var statusText: String = "Idle"
    @Published private(set) var discoveredPeers: [String] = []
    @Published private(set) var isConnected: Bool = false
    @Published private(set) var isSending: Bool = false
    @Published private(set) var lastClassification: ClassificationResult?
    @Published private(set) var lastNavigationHint: NavigationHint?
    @Published private(set) var lastCatalogueResult: CatalogueResult?
    @Published private(set) var lastItemResult: ItemDetectionResult?
    @Published private(set) var lastMatchResult: MatchCardResult?
    @Published private(set) var lastCapturedMatchImage: UIImage?
    @Published private(set) var isMatching: Bool = false
    @Published private(set) var matchProgressStatus: String = ""
    @Published private(set) var isStreaming: Bool = false
    @Published private(set) var framesSent: Int = 0
    @Published var activeMatchInfo: ItemMatchInfo?
    @Published var showingMatchModal: Bool = false

    let capture: CaptureSession
    private let peer: PeerService
    private var peerByName: [String: MCPeerID] = [:]
    private var eventsTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    init() {
        self.peer = PeerService(role: .transmitter, displayName: UIDevice.current.name)
        self.capture = CaptureSession()

        // Forward capture session objectWillChange events to ensure UI updates
        capture.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    func start() {
        peer.start()
        capture.start()
        statusText = "Browsing for receivers…"
        AppLogger.shared.log(.transmitter, "Transmitter started browsing for receivers and initializing camera...")
        eventsTask = Task { [weak self] in
            guard let self else { return }
            for await event in peer.events {
                await self.handle(event)
            }
        }
    }

    func invite(named name: String) {
        guard let id = peerByName[name] else { return }
        peer.invite(id)
        statusText = "Inviting \(name)…"
        AppLogger.shared.log(.transmitter, "Invited receiver '\(name)'")
    }

    func startCamera() {
        capture.start()
    }

    func stopCamera() {
        capture.stop()
    }

    func toggleCameraPower() {
        capture.togglePower()
    }

    func switchCamera() {
        capture.switchCamera()
    }

    func toggleTorch() {
        capture.toggleTorch()
    }

    func captureAndSendImage() {
        guard isConnected else {
            statusText = "Cannot send; not connected to any receiver"
            return
        }

        guard capture.state.isActive else {
            statusText = "Cannot capture; camera is inactive (\(capture.state.title))"
            AppLogger.shared.log(.transmitter, "Capture aborted: camera is inactive.")
            return
        }

        isSending = true
        statusText = "Capturing photo..."
        AppLogger.shared.log(.transmitter, "Capturing photo in mode: \(mode.rawValue)...")

        Task {
            do {
                let jpeg = try await capture.captureStillJPEG(quality: 0.85)
                let env = Envelope(mode: mode, payload: .imageJPEG(jpeg))
                try peer.send(env)
                statusText = "Sent \(mode.rawValue) image (\(jpeg.count / 1024) KB)"
                AppLogger.shared.log(.transmitter, "Successfully sent \(mode.rawValue) image (\(jpeg.count / 1024) KB) to receiver.")
            } catch {
                statusText = "Capture/Send failed: \(error.localizedDescription)"
                AppLogger.shared.log(.transmitter, "Capture/Send failed: \(error.localizedDescription)")
            }
            isSending = false
        }
    }

    func captureAndMatchItem() {
        guard isConnected else {
            statusText = "Cannot match; not connected to any receiver"
            return
        }

        guard capture.state.isActive else {
            statusText = "Cannot capture; camera is inactive (\(capture.state.title))"
            AppLogger.shared.log(.transmitter, "Match capture aborted: camera is inactive.")
            return
        }

        isMatching = true
        matchProgressStatus = "Capturing photo..."
        statusText = "Capturing photo to match..."
        AppLogger.shared.log(.transmitter, "Capturing card photo for catalogue matching...")

        Task {
            do {
                let jpeg = try await capture.captureStillJPEG(quality: 0.85)
                lastCapturedMatchImage = UIImage(data: jpeg)
                lastMatchResult = nil
                matchProgressStatus = "Transmitting image to Receiver..."

                let env = Envelope(mode: .match, payload: .imageJPEG(jpeg))
                try peer.send(env)

                matchProgressStatus = "Receiver is searching catalogue & comparing cards..."
                statusText = "Matching card on receiver..."
                AppLogger.shared.log(.transmitter, "Transmitted match image (\(jpeg.count / 1024) KB) to receiver.")
            } catch {
                isMatching = false
                matchProgressStatus = ""
                statusText = "Match capture failed: \(error.localizedDescription)"
                AppLogger.shared.log(.transmitter, "Match capture failed: \(error.localizedDescription)")
            }
        }
    }

    func clearMatchResult() {
        lastMatchResult = nil
        lastCapturedMatchImage = nil
        isMatching = false
        matchProgressStatus = ""
    }

    func toggleStream() {
        if isStreaming {
            capture.stopStreaming()
            isStreaming = false
            statusText = "Streaming stopped"
            AppLogger.shared.log(.transmitter, "Navigation video stream stopped.")
        } else {
            guard capture.state.isActive else {
                statusText = "Cannot stream; camera is inactive"
                capture.start()
                return
            }
            capture.onFrame = { [weak self] jpeg, ts in
                guard let self else { return }
                let env = Envelope(mode: .videoNavigate, payload: .videoFrame(jpeg: jpeg, timestamp: ts))
                try? self.peer.send(env, reliability: .unreliable)
                Task { @MainActor in self.framesSent += 1 }
            }
            capture.startStreaming(fps: 10)
            isStreaming = true
            framesSent = 0
            statusText = "Streaming at ~10 fps"
            AppLogger.shared.log(.transmitter, "Navigation video stream started at ~10 fps.")
        }
    }

    private func handle(_ event: PeerEvent) async {
        switch event {
        case .peerDiscovered(let id):
            if !discoveredPeers.contains(id.displayName) {
                discoveredPeers.append(id.displayName)
                peerByName[id.displayName] = id
                AppLogger.shared.log(.transmitter, "Discovered receiver: \(id.displayName)")
            }
        case .peerLost(let id):
            discoveredPeers.removeAll { $0 == id.displayName }
            peerByName.removeValue(forKey: id.displayName)
            AppLogger.shared.log(.transmitter, "Lost receiver: \(id.displayName)")
        case .peerConnected(let id):
            isConnected = true
            statusText = "Connected to \(id.displayName)"
            AppLogger.shared.log(.transmitter, "Connected to receiver: \(id.displayName)")
        case .peerDisconnected(let id):
            isConnected = false
            statusText = "Disconnected from \(id.displayName)"
            AppLogger.shared.log(.transmitter, "Disconnected from receiver: \(id.displayName)")
            if isStreaming { toggleStream() }
        case .envelopeReceived(let envelope, let id):
            AppLogger.shared.log(.transmitter, "Received response envelope: mode=\(envelope.mode.rawValue) from '\(id.displayName)'")
            switch envelope.payload {
            case .catalogueResult(let result):
                lastCatalogueResult = result
                statusText = "Catalogue created with \(result.items.count) items"
                AppLogger.shared.log(.transmitter, "Catalogue result received: \(result.items.count) items [\(result.items.map(\.name).joined(separator: ", "))]")
            case .itemResult(let result):
                lastItemResult = result
                statusText = "Card analyzed: \(result.detectedObjects.count) objects"
                AppLogger.shared.log(.transmitter, "Card item result received: \(result.detectedObjects.count) objects [\(result.detectedObjects.joined(separator: ", "))]")
                if let match = result.matchInfo, match.isMatchFound {
                    activeMatchInfo = match
                    showingMatchModal = true
                    AppLogger.shared.log(.transmitter, "⚠️ Card matches existing item '\(match.matchedItemLabel ?? "")'! Top 2 matching objects: [\(match.topMatchingObjects.joined(separator: ", "))]")
                }
            case .matchResult(let result):
                lastMatchResult = result
                isMatching = false
                matchProgressStatus = ""
                if result.isMatchFound {
                    statusText = "Match found: \(result.matchedCardLabel ?? "Card") (\(String(format: "%.0f%%", result.similarityScore * 100)))"
                    AppLogger.shared.log(.transmitter, "Match result received: \(result.matchedCardLabel ?? "Card") with \(result.commonObjects.count) common objects [\(result.commonObjects.joined(separator: ", "))]")
                } else {
                    statusText = "No matching card found"
                    AppLogger.shared.log(.transmitter, "Match result received: No close match found")
                }
            case .classification(let result):
                lastClassification = result
                statusText = "Classification received"
            case .navigation(let hint):
                lastNavigationHint = hint
            case .imageJPEG, .videoFrame:
                break
            }
        case .decodeFailed(let err, let id):
            statusText = "Decode failed from \(id.displayName): \(err.localizedDescription)"
            AppLogger.shared.log(.transmitter, "Decode failed from \(id.displayName): \(err.localizedDescription)")
        }
    }

    func dismissMatchModal() {
        showingMatchModal = false
    }
}
