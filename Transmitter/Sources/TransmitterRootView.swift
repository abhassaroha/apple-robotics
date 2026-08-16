import SwiftUI
import AVFoundation
import UIKit
import RoboticsProtocol

struct TransmitterRootView: View {
    @StateObject private var model = TransmitterModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    modePicker
                    connectionPanel
                    cameraViewfinderSection
                    Divider()
                    modeContent
                    Spacer(minLength: 20)
                }
                .padding()
            }
            .navigationTitle("Transmitter")
        }
        .sheet(isPresented: $model.showingMatchModal) {
            if let match = model.activeMatchInfo {
                DuplicateItemMatchModalView(
                    matchInfo: match,
                    newCardObjects: model.lastItemResult?.detectedObjects ?? [],
                    onDismiss: { model.dismissMatchModal() }
                )
            }
        }
        .task { model.start() }
    }

    // MARK: - Mode Picker

    private var modePicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Operation Mode")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            Picker("Mode", selection: $model.mode) {
                Text("Catalogue").tag(Mode.generateCatalogue)
                Text("Create Item").tag(Mode.createItem)
                Text("Match").tag(Mode.match)
                Text("Classify").tag(Mode.imageClassify)
                Text("Navigate").tag(Mode.videoNavigate)
            }
            .pickerStyle(.segmented)
        }
    }

    // MARK: - Connection Panel

    private var connectionPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(model.isConnected ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                Text(model.statusText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if !model.discoveredPeers.isEmpty && !model.isConnected {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Available Receivers:")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    ForEach(model.discoveredPeers, id: \.self) { name in
                        Button("Connect to \(name)") { model.invite(named: name) }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Camera Viewfinder Section

    private var cameraViewfinderSection: some View {
        CameraViewfinderView(model: model)
    }

    // MARK: - Mode Specific Content

    @ViewBuilder
    private var modeContent: some View {
        switch model.mode {
        case .generateCatalogue:
            CatalogueCaptureView(model: model)
        case .createItem:
            ItemCaptureView(model: model)
        case .match:
            MatchCardView(model: model)
        case .imageClassify:
            ImageClassifyView(model: model)
        case .videoNavigate:
            VideoNavigateView(model: model)
        }
    }
}

// MARK: - Camera Viewfinder View

private struct CameraViewfinderView: View {
    @ObservedObject var model: TransmitterModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header Bar with Controls
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "camera.viewfinder")
                        .foregroundStyle(.primary)
                    Text("Camera Viewfinder")
                        .font(.headline)
                }

                Spacer()

                // Status Pill
                cameraStatusBadge

                // Torch Toggle
                if model.capture.isTorchAvailable {
                    Button {
                        model.toggleTorch()
                    } label: {
                        Image(systemName: model.capture.isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                            .foregroundStyle(model.capture.isTorchOn ? .yellow : .secondary)
                            .padding(6)
                            .background(Color.secondary.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Toggle Flashlight / Torch")
                }

                // Switch Camera (Front/Back)
                if model.capture.hasMultipleCameras {
                    Button {
                        model.switchCamera()
                    } label: {
                        Image(systemName: "camera.rotate.fill")
                            .foregroundStyle(.secondary)
                            .padding(6)
                            .background(Color.secondary.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Switch Camera")
                }

                // Camera Power Button
                Button {
                    model.toggleCameraPower()
                } label: {
                    Image(systemName: "power")
                        .foregroundStyle(model.capture.state.isActive ? .green : .red)
                        .padding(6)
                        .background(Color.secondary.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .help(model.capture.state.isActive ? "Turn Camera Off" : "Turn Camera On")
            }

            // Viewport Box
            ZStack {
                if model.capture.state.isActive {
                    // Active Camera Feed
                    CameraPreviewView(session: model.capture.session)
                        .overlay(alignment: .center) {
                            viewfinderOverlay
                        }
                } else {
                    // Inactive Camera State View
                    CameraInactivePlaceholderView(model: model)
                }
            }
            .frame(height: 280)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 4)
        }
    }

    // MARK: - Status Badge

    private var cameraStatusBadge: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(model.capture.state.isActive ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
            Text(model.capture.state.isActive ? (model.isStreaming ? "STREAMING" : "LIVE") : "INACTIVE")
                .font(.caption2.bold())
                .foregroundStyle(model.capture.state.isActive ? (model.isStreaming ? .red : .green) : .secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            (model.capture.state.isActive ? (model.isStreaming ? Color.red : Color.green) : Color.secondary)
                .opacity(0.12),
            in: Capsule()
        )
    }

    // MARK: - Viewfinder Reticle Overlay

    private var viewfinderOverlay: some View {
        ZStack {
            // Mode-specific alignment guide
            VStack {
                HStack {
                    Text(model.capture.currentPosition == .front ? "Front Camera" : "Back Camera")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.6), in: Capsule())
                    Spacer()
                    if model.isStreaming {
                        HStack(spacing: 4) {
                            Circle().fill(Color.red).frame(width: 6, height: 6)
                            Text("10 FPS")
                                .font(.caption2.monospacedDigit().bold())
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.6), in: Capsule())
                    }
                }
                .padding(12)

                Spacer()

                // Reticle targeting brackets
                ViewfinderBrackets()
                    .frame(width: 170, height: 170)

                Spacer()

                // Guidance prompt at bottom
                Text(guidanceText)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 12)
            }
        }
    }

    private var guidanceText: String {
        switch model.mode {
        case .generateCatalogue:
            return "Align reference legend sheet in frame"
        case .createItem:
            return "Align card in center reticle"
        case .match:
            return "Align card in center reticle to match"
        case .imageClassify:
            return "Point camera at target object"
        case .videoNavigate:
            return model.isStreaming ? "Transmitting navigation video stream" : "Tap Start Stream below"
        }
    }
}

// MARK: - Reticle Brackets

private struct ViewfinderBrackets: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let length: CGFloat = 24
            let lineWidth: CGFloat = 3
            let color = Color.white.opacity(0.85)

            ZStack {
                // Top-Left
                Path { path in
                    path.move(to: CGPoint(x: 0, y: length))
                    path.addLine(to: CGPoint(x: 0, y: 0))
                    path.addLine(to: CGPoint(x: length, y: 0))
                }
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

                // Top-Right
                Path { path in
                    path.move(to: CGPoint(x: w - length, y: 0))
                    path.addLine(to: CGPoint(x: w, y: 0))
                    path.addLine(to: CGPoint(x: w, y: length))
                }
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

                // Bottom-Left
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h - length))
                    path.addLine(to: CGPoint(x: 0, y: h))
                    path.addLine(to: CGPoint(x: length, y: h))
                }
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

                // Bottom-Right
                Path { path in
                    path.move(to: CGPoint(x: w - length, y: h))
                    path.addLine(to: CGPoint(x: w, y: h))
                    path.addLine(to: CGPoint(x: w, y: h - length))
                }
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

                // Center crosshair dot
                Circle()
                    .fill(Color.white.opacity(0.5))
                    .frame(width: 4, height: 4)
            }
        }
    }
}

// MARK: - Camera Inactive Placeholder View

private struct CameraInactivePlaceholderView: View {
    @ObservedObject var model: TransmitterModel

    var body: some View {
        ZStack {
            Color(uiColor: .secondarySystemBackground)

            VStack(spacing: 12) {
                switch model.capture.state {
                case .requestingPermission:
                    ProgressView()
                        .scaleEffect(1.2)
                    Text(model.capture.state.title)
                        .font(.headline)
                    Text(model.capture.state.message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)

                case .unauthorized:
                    Image(systemName: "camera.slash.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(.red)
                    Text(model.capture.state.title)
                        .font(.headline)
                    Text(model.capture.state.message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Label("Open Settings", systemImage: "gearshape.fill")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)

                case .noDeviceAvailable:
                    Image(systemName: "video.slash.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(.secondary)
                    Text(model.capture.state.title)
                        .font(.headline)
                    Text(model.capture.state.message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Button {
                        model.startCamera()
                    } label: {
                        Label("Retry Detection", systemImage: "arrow.clockwise")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.bordered)

                case .stopped, .uninitialized:
                    Image(systemName: "camera.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(.blue)
                    Text(model.capture.state.title)
                        .font(.headline)
                    Text(model.capture.state.message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Button {
                        model.startCamera()
                    } label: {
                        Label("Activate Camera", systemImage: "play.fill")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.borderedProminent)

                case .error(let message):
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(.orange)
                    Text(model.capture.state.title)
                        .font(.headline)
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Button {
                        model.startCamera()
                    } label: {
                        Label("Retry Camera", systemImage: "arrow.clockwise")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)

                case .running:
                    EmptyView()
                }
            }
            .padding()
        }
    }
}

// MARK: - Native Camera Preview Layer Representable

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> CameraPreviewUIView {
        let view = CameraPreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: CameraPreviewUIView, context: Context) {
        if uiView.previewLayer.session != session {
            uiView.previewLayer.session = session
        }
    }
}

final class CameraPreviewUIView: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var previewLayer: AVCaptureVideoPreviewLayer {
        guard let layer = layer as? AVCaptureVideoPreviewLayer else {
            fatalError("Layer must be AVCaptureVideoPreviewLayer")
        }
        return layer
    }
}

// MARK: - Catalogue Capture View

private struct CatalogueCaptureView: View {
    @ObservedObject var model: TransmitterModel

    var isReadyToCapture: Bool {
        model.isConnected && model.capture.state.isActive && !model.isSending
    }

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 32))
                    .foregroundStyle(.blue)
                Text("Step 1: Generate Catalogue")
                    .font(.headline)
                Text("Point camera at the reference legend image showing all icons and their names.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal)

            if !model.capture.state.isActive {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(.orange)
                    Text("Camera is inactive. Turn on the camera above to capture.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }

            Button {
                model.captureAndSendImage()
            } label: {
                HStack {
                    if model.isSending {
                        ProgressView()
                    } else {
                        Image(systemName: "camera.fill")
                    }
                    Text(model.isSending ? "Capturing & Sending..." : "Capture Reference Legend")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding()
            }
            .buttonStyle(.borderedProminent)
            .disabled(!isReadyToCapture)

            if let result = model.lastCatalogueResult {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text("Catalogue Generated (\(result.items.count) objects)")
                            .font(.headline)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(result.items) { item in
                                Text(item.name)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.blue.opacity(0.12), in: Capsule())
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}

// MARK: - Item Capture View

private struct ItemCaptureView: View {
    @ObservedObject var model: TransmitterModel

    var isReadyToCapture: Bool {
        model.isConnected && model.capture.state.isActive && !model.isSending
    }

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Image(systemName: "photo.stack")
                    .font(.system(size: 32))
                    .foregroundStyle(.purple)
                Text("Step 2: Add Card Items")
                    .font(.headline)
                Text("Point camera at each card/item 1-by-1 to detect and register its objects.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal)

            if !model.capture.state.isActive {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(.orange)
                    Text("Camera is inactive. Turn on the camera above to capture.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }

            Button {
                model.captureAndSendImage()
            } label: {
                HStack {
                    if model.isSending {
                        ProgressView()
                    } else {
                        Image(systemName: "camera.viewfinder")
                    }
                    Text(model.isSending ? "Analyzing Card..." : "Capture & Add Card")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding()
            }
            .buttonStyle(.borderedProminent)
            .tint(.purple)
            .disabled(!isReadyToCapture)

            if let result = model.lastItemResult {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text("Card Registered (\(result.detectedObjects.count) objects)")
                            .font(.headline)
                    }

                    if let match = result.matchInfo, match.isMatchFound {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Matches \(match.matchedItemLabel ?? "Existing Card")")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.orange)
                                Text("Top matches: \(match.topMatchingObjects.joined(separator: ", "))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("View Details") {
                                model.activeMatchInfo = match
                                model.showingMatchModal = true
                            }
                            .font(.caption.bold())
                            .buttonStyle(.bordered)
                            .tint(.orange)
                        }
                        .padding(10)
                        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(result.detectedObjects, id: \.self) { obj in
                                Text(obj)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.purple.opacity(0.12), in: Capsule())
                                    .foregroundStyle(.purple)
                            }
                        }
                    }
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}

// MARK: - Duplicate Item Match Modal View

struct DuplicateItemMatchModalView: View {
    let matchInfo: ItemMatchInfo
    var newCardObjects: [String] = []
    let onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Header Alert Icon & Status
                    VStack(spacing: 8) {
                        Image(systemName: "sparkles.rectangle.stack.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(.orange)
                            .padding(.top, 10)

                        Text("Matching Item Detected")
                            .font(.title2.bold())

                        Text(matchInfo.matchReason)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)

                        // Similarity pill
                        HStack(spacing: 6) {
                            Image(systemName: "chart.bar.fill")
                            Text("Similarity: \(String(format: "%.0f%%", matchInfo.similarityScore * 100))")
                                .font(.caption.bold())
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.orange.opacity(0.15), in: Capsule())
                        .foregroundStyle(.orange)
                    }

                    // 2 Closest Matching Objects Card
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Image(systemName: "sparkle.magnifyingglass")
                                .foregroundStyle(.blue)
                            Text("2 Closest Matching Objects")
                                .font(.headline)
                        }

                        if matchInfo.topMatchingObjects.isEmpty {
                            Text("No specific common objects found.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            HStack(spacing: 12) {
                                ForEach(Array(matchInfo.topMatchingObjects.enumerated()), id: \.offset) { index, obj in
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Text("#\(index + 1)")
                                                .font(.caption2.bold())
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.blue.opacity(0.2), in: Capsule())
                                                .foregroundStyle(.blue)
                                            Spacer()
                                            Image(systemName: "checkmark.seal.fill")
                                                .foregroundStyle(.blue)
                                                .font(.caption)
                                        }

                                        Text(obj)
                                            .font(.title3.bold())
                                            .foregroundStyle(.primary)

                                        Text("Common between both items")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding()
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(Color.blue.opacity(0.25), lineWidth: 1)
                                    )
                                }
                            }
                        }
                    }
                    .padding()
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))

                    // Comparison Breakdown
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Comparison Breakdown")
                            .font(.headline)

                        // Newly Captured Card
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Current Photo Objects:")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)

                            FlowChipsView(
                                objects: newCardObjects.isEmpty ? matchInfo.topMatchingObjects : newCardObjects,
                                highlighted: Set(matchInfo.topMatchingObjects)
                            )
                        }

                        Divider()

                        // Existing Matched Card
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Matched '\(matchInfo.matchedItemLabel ?? "Existing Card")' Objects:")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)

                            FlowChipsView(
                                objects: matchInfo.matchedItemDetectedObjects,
                                highlighted: Set(matchInfo.topMatchingObjects)
                            )
                        }
                    }
                    .padding()
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))

                    // Dismiss Button
                    Button {
                        onDismiss()
                    } label: {
                        Text("Acknowledge & Continue")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .padding(.top, 4)
                }
                .padding()
            }
            .navigationTitle("Match Found")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        onDismiss()
                    }
                }
            }
        }
    }
}

// Flow / Grid chip view helper
private struct FlowChipsView: View {
    let objects: [String]
    let highlighted: Set<String>

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(objects, id: \.self) { obj in
                    let isHigh = highlighted.contains(obj)
                    HStack(spacing: 4) {
                        if isHigh {
                            Image(systemName: "star.fill")
                                .font(.caption2)
                        }
                        Text(obj)
                            .font(.caption.bold())
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(isHigh ? Color.blue.opacity(0.2) : Color.gray.opacity(0.12), in: Capsule())
                    .foregroundStyle(isHigh ? Color.blue : Color.primary)
                    .overlay(
                        Capsule().stroke(isHigh ? Color.blue.opacity(0.4) : Color.clear, lineWidth: 1)
                    )
                }
            }
        }
    }
}

// MARK: - Match Card View

private struct MatchCardView: View {
    @ObservedObject var model: TransmitterModel

    var isReadyToCapture: Bool {
        model.isConnected && model.capture.state.isActive && !model.isMatching
    }

    var body: some View {
        VStack(spacing: 16) {
            // Action Trigger Header Card
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "sparkles.rectangle.stack")
                        .foregroundStyle(.purple)
                        .font(.title3)
                    Text("Match Card Against Catalogue")
                        .font(.headline)
                    Spacer()
                }

                Text("Capture a photo of a card to instantly find the closest matching card in the repository and compare shared objects.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))

            // Capture & Match Button
            Button {
                model.captureAndMatchItem()
            } label: {
                HStack(spacing: 8) {
                    if model.isMatching {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "sparkle.magnifyingglass")
                    }
                    Text(model.isMatching ? "Processing Match..." : "Capture & Find Match")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding()
            }
            .buttonStyle(.borderedProminent)
            .tint(.purple)
            .disabled(!isReadyToCapture)

            if !model.isConnected {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Connect to a Receiver to run card matching.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // Real-time Feedback while processing on receiver
            if model.isMatching {
                VStack(spacing: 14) {
                    HStack(spacing: 12) {
                        ProgressView()
                            .scaleEffect(1.2)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Analyzing on Receiver...")
                                .font(.subheadline.bold())
                                .foregroundStyle(.primary)
                            Text(model.matchProgressStatus.isEmpty ? "Comparing card objects against repository..." : model.matchProgressStatus)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding()
                    .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.purple.opacity(0.3), lineWidth: 1)
                    )
                }
            }

            // Match Result Presentation
            if let result = model.lastMatchResult {
                VStack(spacing: 16) {
                    // Match Status Banner
                    HStack(spacing: 12) {
                        Image(systemName: result.isMatchFound ? "checkmark.seal.fill" : "questionmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(result.isMatchFound ? .green : .orange)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(result.isMatchFound ? (result.matchedCardLabel ?? "Closest Match Found") : "No Exact Match Found")
                                .font(.headline)
                            Text(result.matchReason)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if result.isMatchFound {
                            VStack {
                                Text("\(String(format: "%.0f%%", result.similarityScore * 100))")
                                    .font(.title3.bold())
                                    .foregroundStyle(.green)
                                Text("Score")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding()
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))

                    // Dual Image Display: Original Captured Image & Matched Card Image
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Visual Comparison")
                            .font(.headline)

                        HStack(spacing: 12) {
                            // Left: Captured Original Photo
                            VStack(spacing: 6) {
                                ZStack {
                                    if let originalImg = model.lastCapturedMatchImage {
                                        Image(uiImage: originalImg)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(maxHeight: 180)
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                    } else {
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(Color.secondary.opacity(0.1))
                                            .frame(height: 140)
                                            .overlay(Text("No Image").font(.caption).foregroundStyle(.secondary))
                                    }
                                }
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color.primary.opacity(0.15), lineWidth: 1)
                                )

                                Text("Captured Photo")
                                    .font(.caption.bold())
                                    .foregroundStyle(.blue)
                            }
                            .frame(maxWidth: .infinity)

                            // Right: Matched Card Image
                            VStack(spacing: 6) {
                                ZStack {
                                    if let matchJPEG = result.matchedImageJPEG, let matchImg = UIImage(data: matchJPEG) {
                                        Image(uiImage: matchImg)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(maxHeight: 180)
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                    } else {
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(Color.secondary.opacity(0.1))
                                            .frame(height: 140)
                                            .overlay(
                                                VStack(spacing: 4) {
                                                    Image(systemName: "photo.on.rectangle.angled")
                                                        .foregroundStyle(.secondary)
                                                    Text(result.isMatchFound ? "No Image Saved" : "No Match")
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                }
                                            )
                                    }
                                }
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(result.isMatchFound ? Color.green.opacity(0.5) : Color.primary.opacity(0.15), lineWidth: 1.5)
                                )

                                Text(result.matchedCardLabel ?? "Matched Card")
                                    .font(.caption.bold())
                                    .foregroundStyle(result.isMatchFound ? .green : .secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding()
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))

                    // Common / Matching Objects Section
                    if !result.commonObjects.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: "sparkle.magnifyingglass")
                                    .foregroundStyle(.purple)
                                Text("Shared Matching Objects (\(result.commonObjects.count))")
                                    .font(.headline)
                            }

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(Array(result.commonObjects.enumerated()), id: \.offset) { index, obj in
                                        HStack(spacing: 4) {
                                            Text("#\(index + 1)")
                                                .font(.caption2.bold())
                                                .foregroundStyle(.purple)
                                            Text(obj)
                                                .font(.subheadline.bold())
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Color.purple.opacity(0.15), in: Capsule())
                                        .overlay(
                                            Capsule()
                                                .stroke(Color.purple.opacity(0.3), lineWidth: 1)
                                        )
                                    }
                                }
                            }
                        }
                        .padding()
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    }

                    // Object Breakdown Lists
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Detected Objects Breakdown")
                            .font(.headline)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Objects on Scanned Photo (\(result.queryDetectedObjects.count)):")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)

                            TransmitterTagCloudView(tags: result.queryDetectedObjects, color: .blue)
                        }

                        if !result.matchedCardDetectedObjects.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Objects on Matched Card (\(result.matchedCardDetectedObjects.count)):")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)

                                TransmitterTagCloudView(tags: result.matchedCardDetectedObjects, color: .green)
                            }
                        }
                    }
                    .padding()
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))

                    // Scan Another Button
                    Button {
                        model.clearMatchResult()
                    } label: {
                        HStack {
                            Image(systemName: "arrow.counterclockwise")
                            Text("Scan Another Card")
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }
}

private struct TransmitterTagCloudView: View {
    let tags: [String]
    var color: Color = .blue

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tags, id: \.self) { tag in
                    Text(tag)
                        .font(.caption2.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(color.opacity(0.12), in: Capsule())
                        .foregroundStyle(color)
                }
            }
        }
    }
}

// MARK: - Image Classify View

private struct ImageClassifyView: View {
    @ObservedObject var model: TransmitterModel

    var isReadyToCapture: Bool {
        model.isConnected && model.capture.state.isActive && !model.isSending
    }

    var body: some View {
        VStack(spacing: 12) {
            Button("Capture & Send Image") {
                model.captureAndSendImage()
            }
            .buttonStyle(.borderedProminent)
            .disabled(!isReadyToCapture)

            if let result = model.lastClassification {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Result").font(.headline)
                    ForEach(Array(result.labels.enumerated()), id: \.offset) { _, label in
                        HStack {
                            Text(label.identifier)
                            Spacer()
                            Text(String(format: "%.0f%%", label.confidence * 100))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}

// MARK: - Video Navigate View

private struct VideoNavigateView: View {
    @ObservedObject var model: TransmitterModel

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button(model.isStreaming ? "Stop Stream" : "Start Stream") {
                    model.toggleStream()
                }
                .buttonStyle(.borderedProminent)
                .tint(model.isStreaming ? .red : .blue)
                .disabled(!model.isConnected || (!model.capture.state.isActive && !model.isStreaming))

                Spacer()

                Text("FPS sent: \(model.framesSent)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if let hint = model.lastNavigationHint {
                NavigationArrow(hint: hint)
                    .frame(height: 140)
            }
        }
    }
}

private struct NavigationArrow: View {
    let hint: NavigationHint

    var body: some View {
        VStack {
            Image(systemName: symbol)
                .font(.system(size: 80, weight: .bold))
            Text(hint.rawValue.uppercased())
                .font(.title3.bold())
        }
        .foregroundStyle(.tint)
    }

    private var symbol: String {
        switch hint {
        case .left: return "arrow.left"
        case .right: return "arrow.right"
        case .forward: return "arrow.up"
        case .back: return "arrow.down"
        }
    }
}
