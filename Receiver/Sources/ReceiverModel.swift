import Foundation
import Combine
import UIKit
import RoboticsProtocol

@MainActor
final class ReceiverModel: ObservableObject {
    @Published private(set) var statusText: String = "Idle"
    @Published private(set) var currentMode: Mode?
    @Published private(set) var lastClassification: ClassificationResult?
    @Published private(set) var lastNavigationHint: NavigationHint?
    @Published private(set) var lastPreview: UIImage?

    // Catalogue & Items state
    @Published private(set) var catalogueItems: [CatalogueItem] = []
    @Published private(set) var catalogueImage: UIImage?
    @Published private(set) var savedItems: [SavedCardItem] = []
    @Published private(set) var validationReport: ValidationReport?
    @Published private(set) var isProcessing: Bool = false
    @Published private(set) var processingStatus: String = ""
    @Published var activeMatchInfo: ItemMatchInfo?
    @Published var showingMatchModal: Bool = false

    private let peer: PeerService
    private let classifier = ImageClassifier()
    private let navigator = NavigationAnalyzer()
    private let vision = GeminiVisionService.shared
    private let storage = StorageService.shared
    private var eventsTask: Task<Void, Never>?

    init() {
        self.peer = PeerService(role: .receiver, displayName: UIDevice.current.name)
        loadPersistedData()
    }

    func start() {
        peer.start()
        statusText = "Advertising as \(UIDevice.current.name)"

        AppLogger.shared.log(.receiver, "═════════════════════════════════════════════════")
        AppLogger.shared.log(.receiver, "🚀 [STARTUP] Receiver App Initializing...")
        AppLogger.shared.log(.receiver, "• Device Name: '\(UIDevice.current.name)'")
        AppLogger.shared.log(.receiver, "• OS: \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
        AppLogger.shared.log(.receiver, "• Multipeer Connectivity: Advertising as '\(UIDevice.current.name)' (Service: '\(RoboticsProtocolConstants.serviceType)')")
        AppLogger.shared.log(.receiver, "• Storage State: \(catalogueItems.count) catalogue items, \(savedItems.count) saved cards loaded")
        
        // Log Vision Service configuration and mode diagnostics
        vision.logStartupConfiguration()

        AppLogger.shared.log(.receiver, "🚀 [STARTUP] Receiver App Ready & Awaiting Transmitter Connection")
        AppLogger.shared.log(.receiver, "═════════════════════════════════════════════════")

        eventsTask = Task { [weak self] in
            guard let self else { return }
            for await event in peer.events {
                await self.handle(event)
            }
        }
    }

    private func loadPersistedData() {
        let (loadedCat, loadedImg) = storage.loadCatalogue()
        self.catalogueItems = loadedCat
        self.catalogueImage = loadedImg
        self.savedItems = storage.loadItems()
        AppLogger.shared.log(.storage, "Initial load complete: \(catalogueItems.count) catalogue items, \(savedItems.count) saved cards.")
    }

    // MARK: - Event Handling

    private func handle(_ event: PeerEvent) async {
        switch event {
        case .peerConnected(let id):
            statusText = "Connected from \(id.displayName)"
            AppLogger.shared.log(.receiver, "Connected to transmitter '\(id.displayName)'")
        case .peerDisconnected(let id):
            statusText = "Disconnected from \(id.displayName)"
            AppLogger.shared.log(.receiver, "Disconnected from '\(id.displayName)'")
            currentMode = nil
        case .envelopeReceived(let env, let id):
            currentMode = env.mode
            AppLogger.shared.log(.receiver, "Received envelope: mode=\(env.mode.rawValue) from '\(id.displayName)'")
            await process(env)
        case .decodeFailed(let err, let id):
            statusText = "Decode failed from \(id.displayName): \(err.localizedDescription)"
            AppLogger.shared.log(.receiver, "Decode failed from '\(id.displayName)': \(err.localizedDescription)")
        case .peerDiscovered, .peerLost:
            break
        }
    }

    private func process(_ env: Envelope) async {
        switch env.payload {
        case .imageJPEG(let data):
            lastPreview = UIImage(data: data)
            switch env.mode {
            case .generateCatalogue:
                await handleGenerateCatalogue(imageJPEG: data)
            case .createItem:
                await handleCreateItem(imageJPEG: data)
            case .match:
                await handleMatchItem(imageJPEG: data)
            case .imageClassify:
                await handleClassify(imageJPEG: data)
            case .videoNavigate:
                break
            }

        case .videoFrame(let jpeg, _):
            if Float.random(in: 0...1) < 0.2 { lastPreview = UIImage(data: jpeg) }
            if let hint = await navigator.hint(forJPEG: jpeg) {
                lastNavigationHint = hint
                try? peer.send(Envelope(mode: .videoNavigate, payload: .navigation(hint)), reliability: .unreliable)
            }

        case .classification, .navigation, .catalogueResult, .itemResult, .matchResult:
            break
        }
    }

    // MARK: - Pipeline Handlers

    private func handleClassify(imageJPEG: Data) async {
        do {
            let result = try await classifier.classify(jpeg: imageJPEG)
            lastClassification = result
            try peer.send(Envelope(mode: .imageClassify, payload: .classification(result)))
            statusText = "Sent classification (\(result.labels.count) labels)"
            AppLogger.shared.log(.receiver, "Sent classification result to transmitter")
        } catch {
            statusText = "Classify failed: \(error.localizedDescription)"
            AppLogger.shared.log(.receiver, "Classification error: \(error.localizedDescription)")
        }
    }

    private func handleGenerateCatalogue(imageJPEG: Data) async {
        isProcessing = true
        processingStatus = "Extracting catalogue from reference image..."
        statusText = "Processing catalogue image..."

        do {
            let items = try await vision.extractCatalogue(from: imageJPEG)
            catalogueItems = items
            catalogueImage = UIImage(data: imageJPEG)
            storage.saveCatalogue(items: items, referenceImageJPEG: imageJPEG)

            let result = CatalogueResult(items: items)
            try peer.send(Envelope(mode: .generateCatalogue, payload: .catalogueResult(result)))
            statusText = "Catalogue created (\(items.count) items)"
            processingStatus = "Catalogue ready (\(items.count) items)"
            AppLogger.shared.log(.receiver, "Successfully processed and replied with catalogue result (\(items.count) items)")
        } catch {
            statusText = "Catalogue extraction failed: \(error.localizedDescription)"
            processingStatus = "Error: \(error.localizedDescription)"
            AppLogger.shared.log(.receiver, "Catalogue extraction failed: \(error.localizedDescription)")
        }

        isProcessing = false
    }

    private func handleCreateItem(imageJPEG: Data) async {
        isProcessing = true
        processingStatus = "Detecting objects on card image..."
        statusText = "Processing card item..."

        do {
            let detected = try await vision.detectObjects(in: imageJPEG, against: catalogueItems)
            let matchInfo = FastItemMatcher.findBestMatch(queryObjects: detected, existingItems: savedItems)

            if matchInfo.isMatchFound {
                activeMatchInfo = matchInfo
                showingMatchModal = true
                AppLogger.shared.log(.receiver, "⚠️ Matching existing item detected: \(matchInfo.matchReason). Top 2 matching objects: [\(matchInfo.topMatchingObjects.joined(separator: ", "))]")
            }

            let cardLabel = "Card \(savedItems.count + 1)"
            let saved = storage.saveCardItem(label: cardLabel, detectedObjects: detected, imageJPEG: imageJPEG)
            savedItems.append(saved)

            let itemResult = ItemDetectionResult(
                id: saved.id,
                detectedObjects: detected,
                confidence: 0.95,
                timestamp: saved.timestamp,
                matchInfo: matchInfo
            )
            try peer.send(Envelope(mode: .createItem, payload: .itemResult(itemResult)))
            statusText = "Created \(cardLabel) with \(detected.count) objects"
            processingStatus = "Card added (\(detected.count) objects: \(detected.joined(separator: ", ")))"
            AppLogger.shared.log(.receiver, "Added card '\(cardLabel)' and notified transmitter")
        } catch {
            statusText = "Item creation failed: \(error.localizedDescription)"
            processingStatus = "Error: \(error.localizedDescription)"
            AppLogger.shared.log(.receiver, "Item creation failed: \(error.localizedDescription)")
        }

        isProcessing = false
    }

    private func handleMatchItem(imageJPEG: Data) async {
        isProcessing = true
        processingStatus = "Matching card against catalogue and stored items..."
        statusText = "Matching card..."
        AppLogger.shared.log(.receiver, "Received match request from transmitter. Searching across \(savedItems.count) stored card(s)...")

        do {
            let detected = try await vision.detectObjects(in: imageJPEG, against: catalogueItems)
            AppLogger.shared.log(.receiver, "Detected \(detected.count) object(s) on query card: [\(detected.joined(separator: ", "))]")

            // Find best matching card (using 0.01 threshold to find any card sharing common objects)
            let matchInfo = FastItemMatcher.findBestMatch(queryObjects: detected, existingItems: savedItems, matchThreshold: 0.01)

            var matchedImageJPEG: Data? = nil
            if let matchedId = matchInfo.matchedItemId,
               let matchedItem = savedItems.first(where: { $0.id == matchedId }),
               let fileName = matchedItem.imageFileName {
                matchedImageJPEG = storage.loadImageData(fileName: fileName)
            }

            let matchResult = MatchCardResult(
                id: UUID().uuidString,
                queryDetectedObjects: detected,
                isMatchFound: matchInfo.isMatchFound,
                matchedCardId: matchInfo.matchedItemId,
                matchedCardLabel: matchInfo.matchedItemLabel,
                matchedCardDetectedObjects: matchInfo.matchedItemDetectedObjects,
                commonObjects: matchInfo.topMatchingObjects,
                similarityScore: matchInfo.similarityScore,
                matchedImageJPEG: matchedImageJPEG,
                matchReason: matchInfo.matchReason,
                timestamp: Date().timeIntervalSince1970
            )

            try peer.send(Envelope(mode: .match, payload: .matchResult(matchResult)))

            if matchResult.isMatchFound {
                statusText = "Match found: \(matchResult.matchedCardLabel ?? "Card") (\(String(format: "%.0f%%", matchResult.similarityScore * 100)))"
                processingStatus = "Matched with \(matchResult.matchedCardLabel ?? "Card") (\(String(format: "%.0f%%", matchResult.similarityScore * 100)))"
                AppLogger.shared.log(.receiver, "✅ Match sent to transmitter: \(matchResult.matchedCardLabel ?? "") with common objects: [\(matchResult.commonObjects.joined(separator: ", "))]")
            } else {
                statusText = "No close match found"
                processingStatus = "No matching card found among \(savedItems.count) card(s)"
                AppLogger.shared.log(.receiver, "ℹ️ No matching card found for query card")
            }
        } catch {
            statusText = "Match failed: \(error.localizedDescription)"
            processingStatus = "Error: \(error.localizedDescription)"
            AppLogger.shared.log(.receiver, "Match processing failed: \(error.localizedDescription)")
        }

        isProcessing = false
    }

    // MARK: - Direct / Manual Actions

    public func processManualCatalogueImage(_ image: UIImage) async {
        guard let jpeg = image.jpegData(compressionQuality: 0.85) else { return }
        await handleGenerateCatalogue(imageJPEG: jpeg)
    }

    public func processManualCardImage(_ image: UIImage, label: String = "") async {
        guard let jpeg = image.jpegData(compressionQuality: 0.85) else { return }
        isProcessing = true
        processingStatus = "Detecting objects on imported card image..."
        do {
            let detected = try await vision.detectObjects(in: jpeg, against: catalogueItems)
            let matchInfo = FastItemMatcher.findBestMatch(queryObjects: detected, existingItems: savedItems)
            if matchInfo.isMatchFound {
                activeMatchInfo = matchInfo
                showingMatchModal = true
                AppLogger.shared.log(.receiver, "⚠️ Manual card match detected: \(matchInfo.matchReason). Top 2 matching objects: [\(matchInfo.topMatchingObjects.joined(separator: ", "))]")
            }

            let cardLabel = label.isEmpty ? "Card \(savedItems.count + 1)" : label
            let saved = storage.saveCardItem(label: cardLabel, detectedObjects: detected, imageJPEG: jpeg)
            savedItems.append(saved)
            statusText = "Manually created \(cardLabel)"
            processingStatus = "Added \(cardLabel) (\(detected.count) objects)"
        } catch {
            statusText = "Manual detection failed: \(error.localizedDescription)"
            processingStatus = "Error: \(error.localizedDescription)"
        }
        isProcessing = false
    }

    public func reidentifyItem(id: String) async {
        guard let item = savedItems.first(where: { $0.id == id }),
              let fileName = item.imageFileName,
              let imageData = storage.loadImageData(fileName: fileName) else {
            AppLogger.shared.log(.receiver, "Cannot re-identify item \(id): missing image data or item not found")
            return
        }

        isProcessing = true
        processingStatus = "Re-identifying objects on \(item.label)..."
        statusText = "Re-identifying \(item.label)..."
        AppLogger.shared.log(.receiver, "🔄 Re-running vision object identification for '\(item.label)' (\(id))...")

        do {
            let detected = try await vision.detectObjects(in: imageData, against: catalogueItems)
            if let updated = storage.updateCardItem(id: id, detectedObjects: detected) {
                if let index = savedItems.firstIndex(where: { $0.id == id }) {
                    savedItems[index] = updated
                }
                statusText = "Re-identified \(updated.label) (\(detected.count) objects)"
                processingStatus = "Updated \(updated.label) with \(detected.count) objects"
                AppLogger.shared.log(.receiver, "✅ Successfully re-identified '\(updated.label)': [\(detected.joined(separator: ", "))]")
                if validationReport != nil {
                    validatePairs()
                }
            }
        } catch {
            statusText = "Re-identification failed: \(error.localizedDescription)"
            processingStatus = "Error: \(error.localizedDescription)"
            AppLogger.shared.log(.receiver, "❌ Re-identification failed for '\(item.label)': \(error.localizedDescription)")
        }

        isProcessing = false
    }

    public func removeObject(named objectName: String, fromItemId id: String) {
        guard let index = savedItems.firstIndex(where: { $0.id == id }) else { return }
        let currentItem = savedItems[index]
        let updatedObjects = currentItem.detectedObjects.filter {
            $0.caseInsensitiveCompare(objectName) != .orderedSame
        }
        if let updated = storage.updateCardItem(id: id, detectedObjects: updatedObjects) {
            savedItems[index] = updated
            AppLogger.shared.log(.receiver, "🗑️ Removed '\(objectName)' from item '\(updated.label)' (\(id)). Remaining: \(updated.detectedObjects.count)")
            if validationReport != nil {
                validatePairs()
            }
        }
    }

    public func addObject(named objectName: String, toItemId id: String) {
        guard let index = savedItems.firstIndex(where: { $0.id == id }) else { return }
        let currentItem = savedItems[index]
        let trimmed = objectName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // Check if already present
        if currentItem.detectedObjects.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return
        }
        var updatedObjects = currentItem.detectedObjects
        updatedObjects.append(trimmed)
        if let updated = storage.updateCardItem(id: id, detectedObjects: updatedObjects) {
            savedItems[index] = updated
            AppLogger.shared.log(.receiver, "➕ Added '\(trimmed)' to item '\(updated.label)' (\(id)). Total: \(updated.detectedObjects.count)")
            if validationReport != nil {
                validatePairs()
            }
        }
    }

    public func dismissMatchModal() {
        showingMatchModal = false
    }

    public func deleteItem(id: String) {
        storage.deleteItem(id: id)
        savedItems.removeAll { $0.id == id }
        if validationReport != nil {
            validatePairs()
        }
    }

    public func clearAllItems() {
        storage.clearAllItems()
        savedItems.removeAll()
        validationReport = nil
        AppLogger.shared.log(.receiver, "All items cleared by user")
    }

    public func clearCatalogue() {
        storage.clearCatalogue()
        catalogueItems.removeAll()
        catalogueImage = nil
        AppLogger.shared.log(.receiver, "Catalogue cleared by user")
    }

    public func validatePairs() {
        let report = PairwiseValidator.validate(items: savedItems)
        self.validationReport = report
    }
}
