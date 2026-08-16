import SwiftUI
import PhotosUI
import RoboticsProtocol

// MARK: - Main Root View

struct ReceiverRootView: View {
    @StateObject private var model = ReceiverModel()
    @State private var showingSettings = false

    var body: some View {
        TabView {
            NavigationStack {
                LiveStatusView(model: model)
                    .navigationTitle("Live Receiver")
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                showingSettings = true
                            } label: {
                                Image(systemName: "gearshape")
                            }
                        }
                    }
            }
            .tabItem {
                Label("Status", systemImage: "antenna.radiowaves.left.and.right")
            }

            NavigationStack {
                CatalogueView(model: model)
                    .navigationTitle("Catalogue")
            }
            .tabItem {
                Label("Catalogue", systemImage: "square.grid.2x2")
            }
            .badge(model.catalogueItems.count)

            NavigationStack {
                ItemsCollectionView(model: model)
                    .navigationTitle("Cards & Items")
            }
            .tabItem {
                Label("Items", systemImage: "photo.stack")
            }
            .badge(model.savedItems.count)

            NavigationStack {
                ValidationView(model: model)
                    .navigationTitle("Pairwise Check")
            }
            .tabItem {
                Label("Validate", systemImage: "checkmark.seal")
            }
            .badge(model.validationReport?.invalidPairs.count ?? 0 > 0 ? "!" : nil)

            NavigationStack {
                DebugLogConsoleView()
                    .navigationTitle("Debug Logs")
            }
            .tabItem {
                Label("Logs", systemImage: "terminal")
            }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .sheet(isPresented: $model.showingMatchModal) {
            if let match = model.activeMatchInfo {
                ReceiverDuplicateMatchModalView(
                    matchInfo: match,
                    onDismiss: { model.dismissMatchModal() }
                )
            }
        }
        .task {
            model.start()
        }
    }
}

// MARK: - Live Status View

struct LiveStatusView: View {
    @ObservedObject var model: ReceiverModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Connection Banner
                HStack(spacing: 12) {
                    Circle()
                        .fill(model.statusText.contains("Connected") ? Color.green : Color.orange)
                        .frame(width: 12, height: 12)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.statusText)
                            .font(.headline)
                        if let mode = model.currentMode {
                            Text("Mode: \(mode.rawValue)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))

                // Processing indicator
                if model.isProcessing {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text(model.processingStatus)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                }

                // Quick stats
                HStack(spacing: 12) {
                    StatCard(title: "Catalogue", value: "\(model.catalogueItems.count) icons", icon: "square.grid.2x2", color: .blue)
                    StatCard(title: "Cards", value: "\(model.savedItems.count) captured", icon: "photo.stack", color: .purple)
                }

                // Last received preview
                if let preview = model.lastPreview {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Latest Transmission Preview")
                            .font(.headline)
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
                    }
                }

                // Last classification result if applicable
                if let result = model.lastClassification {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Vision Classification").font(.headline)
                        ForEach(Array(result.labels.prefix(5).enumerated()), id: \.offset) { _, label in
                            HStack {
                                Text(label.identifier)
                                Spacer()
                                Text(String(format: "%.0f%%", label.confidence * 100))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                        }
                    }
                    .padding()
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                }

                Spacer()
            }
            .padding()
        }
    }
}

// MARK: - Catalogue View

struct CatalogueView: View {
    @ObservedObject var model: ReceiverModel
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var searchText = ""

    var filteredItems: [CatalogueItem] {
        if searchText.isEmpty { return model.catalogueItems }
        return model.catalogueItems.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.catalogueItems.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "square.dashed")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)
                    Text("No Catalogue Extracted Yet")
                        .font(.headline)
                    Text("Capture a legend/reference image with Transmitter in 'Generate Catalogue' mode, or import an image below.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("Import Reference Image", systemImage: "photo.badge.plus")
                            .font(.headline)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                List {
                    if let refImg = model.catalogueImage {
                        Section("Reference Legend") {
                            Image(uiImage: refImg)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 180)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }

                    Section("Extracted Objects (\(filteredItems.count))") {
                        ForEach(filteredItems) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name)
                                    .font(.headline)
                                if let desc = item.description, !desc.isEmpty {
                                    Text(desc)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                .searchable(text: $searchText, prompt: "Search catalogue objects")
            }
        }
        .toolbar {
            if !model.catalogueItems.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        model.clearCatalogue()
                    } label: {
                        Image(systemName: "trash")
                    }
                }
            }
            ToolbarItem(placement: .topBarLeading) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Image(systemName: "plus")
                }
            }
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            Task {
                if let data = try? await newItem?.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await model.processManualCatalogueImage(image)
                }
            }
        }
    }
}

// MARK: - Items Collection View

struct ItemsCollectionView: View {
    @ObservedObject var model: ReceiverModel
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedItem: SavedCardItem?

    var body: some View {
        VStack(spacing: 0) {
            if model.savedItems.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)
                    Text("No Card Items Yet")
                        .font(.headline)
                    Text("Capture cards 1-by-1 with Transmitter in 'Create Item' mode, or import photos below.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("Import Card Photo", systemImage: "photo.badge.plus")
                            .font(.headline)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                List {
                    Section {
                        ForEach(model.savedItems) { item in
                            ItemRowView(item: item) {
                                selectedItem = item
                            }
                        }
                        .onDelete { indexSet in
                            for index in indexSet {
                                let item = model.savedItems[index]
                                model.deleteItem(id: item.id)
                            }
                        }
                    } header: {
                        Text("Double-tap or press 'Show Details' on any item to view details.")
                            .font(.caption2)
                            .textCase(nil)
                            .foregroundStyle(.secondary)
                    }
                }
                .navigationDestination(item: $selectedItem) { item in
                    CardItemDetailView(item: item, model: model)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Image(systemName: "plus")
                }
            }
            if !model.savedItems.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        model.clearAllItems()
                    } label: {
                        Text("Clear All")
                    }
                }
            }
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            Task {
                if let data = try? await newItem?.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    await model.processManualCardImage(image)
                }
            }
        }
    }
}

// MARK: - Item Row View

struct ItemRowView: View {
    let item: SavedCardItem
    let onShowDetails: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if let fileName = item.imageFileName,
               let img = StorageService.shared.loadImage(fileName: fileName) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                    )
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.secondary.opacity(0.2))
                    .frame(width: 64, height: 64)
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundStyle(.secondary)
                    }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center) {
                    Text(item.label)
                        .font(.headline)
                    Spacer()
                    Button {
                        onShowDetails()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "info.circle.fill")
                                .font(.caption)
                            Text("Show Details")
                                .font(.caption.bold())
                            Image(systemName: "chevron.right")
                                .font(.caption2.bold())
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.blue.opacity(0.12), in: Capsule())
                        .foregroundStyle(Color.blue)
                    }
                    .buttonStyle(.borderless)
                }

                TagCloudView(tags: item.detectedObjects)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            onShowDetails()
        }
        .contextMenu {
            Button {
                onShowDetails()
            } label: {
                Label("Show Details", systemImage: "info.circle")
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                onShowDetails()
            } label: {
                Label("Show Details", systemImage: "info.circle")
            }
            .tint(.blue)
        }
    }
}

// MARK: - Card Item Detail View

struct CardItemDetailView: View {
    let item: SavedCardItem
    @ObservedObject var model: ReceiverModel
    @Environment(\.dismiss) private var dismiss
    @State private var showingDeleteAlert = false
    @State private var copiedId = false

    private var cardImage: UIImage? {
        guard let fileName = item.imageFileName else { return nil }
        return StorageService.shared.loadImage(fileName: fileName)
    }

    private var formattedDate: String {
        let date = Date(timeIntervalSince1970: item.timestamp)
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private var matchingCards: [(card: SavedCardItem, common: [String])] {
        let currentLower = Set(item.detectedObjects.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        return model.savedItems
            .filter { $0.id != item.id }
            .map { other in
                let otherLower = Set(other.detectedObjects.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
                let commonLower = currentLower.intersection(otherLower)
                let common = item.detectedObjects.filter { commonLower.contains($0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }
                return (card: other, common: common)
            }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Card Hero Image
                if let image = cardImage {
                    VStack(alignment: .center) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .frame(maxHeight: 280)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16)
                                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                            )
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.secondary.opacity(0.1))
                        .frame(height: 180)
                        .overlay {
                            VStack(spacing: 8) {
                                Image(systemName: "photo")
                                    .font(.system(size: 40))
                                    .foregroundStyle(.secondary)
                                Text("No Image Recorded")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                }

                // Header Info Card
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.label)
                                .font(.title2.bold())
                            Text("Captured: \(formattedDate)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("\(item.detectedObjects.count)")
                                .font(.title2.bold())
                                .foregroundStyle(.blue)
                            Text("Objects")
                                .font(.caption2.bold())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    }

                    Divider()

                    // ID row
                    HStack {
                        Text("Item ID:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(item.id)
                            .font(.caption.monospaced())
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button {
                            UIPasteboard.general.string = item.id
                            copiedId = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                                copiedId = false
                            }
                        } label: {
                            Image(systemName: copiedId ? "checkmark" : "doc.on.doc")
                                .font(.caption)
                                .foregroundStyle(copiedId ? .green : .blue)
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))

                // Detected Objects Section
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "sparkle.magnifyingglass")
                            .foregroundStyle(.blue)
                        Text("Detected Objects (\(item.detectedObjects.count))")
                            .font(.headline)
                    }

                    if item.detectedObjects.isEmpty {
                        Text("No objects were detected on this card.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(Array(item.detectedObjects.enumerated()), id: \.offset) { index, objectName in
                                let catDesc = model.catalogueItems.first(where: {
                                    $0.name.localizedCaseInsensitiveCompare(objectName) == .orderedSame
                                })?.description

                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("#\(index + 1)")
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.blue.opacity(0.15), in: Capsule())
                                            .foregroundStyle(.blue)
                                        Spacer()
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(.green)
                                    }

                                    Text(objectName)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.primary)

                                    if let desc = catDesc, !desc.isEmpty {
                                        Text(desc)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.blue.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color.blue.opacity(0.2), lineWidth: 1)
                                )
                            }
                        }
                    }
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))

                // Pairwise Match Relationships
                if !matchingCards.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "link")
                                .foregroundStyle(.purple)
                            Text("Pairwise Card Matches (\(matchingCards.count))")
                                .font(.headline)
                        }

                        ForEach(matchingCards, id: \.card.id) { match in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(match.card.label)
                                        .font(.subheadline.bold())
                                    Spacer()
                                    if match.common.isEmpty {
                                        Text("0 common")
                                            .font(.caption.bold())
                                            .foregroundStyle(.red)
                                    } else {
                                        Text("\(match.common.count) common")
                                            .font(.caption.bold())
                                            .foregroundStyle(.green)
                                    }
                                }

                                if match.common.isEmpty {
                                    Text("No common objects with this card")
                                        .font(.caption2)
                                        .foregroundStyle(.red.opacity(0.8))
                                } else {
                                    TagCloudView(tags: match.common, color: .green)
                                }
                            }
                            .padding(10)
                            .background(match.common.isEmpty ? Color.red.opacity(0.06) : Color.green.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(match.common.isEmpty ? Color.red.opacity(0.3) : Color.green.opacity(0.3), lineWidth: 1)
                            )
                        }
                    }
                    .padding()
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
                }

                // Delete Action Button
                Button(role: .destructive) {
                    showingDeleteAlert = true
                } label: {
                    HStack {
                        Image(systemName: "trash")
                        Text("Delete Card")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .padding(.top, 8)
            }
            .padding()
        }
        .navigationTitle(item.label)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete \(item.label)?", isPresented: $showingDeleteAlert) {
            Button("Delete", role: .destructive) {
                model.deleteItem(id: item.id)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently remove this card and its captured image.")
        }
    }
}

// MARK: - Validation View

struct ValidationView: View {
    @ObservedObject var model: ReceiverModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Action Header
                Button {
                    model.validatePairs()
                } label: {
                    HStack {
                        Image(systemName: "arrow.triangle.2.circlepath")
                        Text("Validate Pairwise Matches")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.savedItems.count < 2)

                if model.savedItems.count < 2 {
                    Text("Add at least 2 cards to run pairwise common-object validation.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let report = model.validationReport {
                    // Result Overview Banner
                    HStack(spacing: 12) {
                        Image(systemName: report.isValidSet ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(report.isValidSet ? Color.green : Color.red)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(report.isValidSet ? "All Pairs Have Common Objects" : "Missing Matches Found")
                                .font(.headline)
                            Text("\(report.validPairs.count) of \(report.totalPairs) pairs valid (\(report.invalidPairs.count) failed)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding()
                    .background(report.isValidSet ? Color.green.opacity(0.12) : Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

                    // Invalid Pairs Section
                    if !report.invalidPairs.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "xmark.octagon.fill")
                                    .foregroundStyle(.red)
                                Text("Pairs With NO Common Objects (\(report.invalidPairs.count))")
                                    .font(.headline)
                                    .foregroundStyle(.red)
                            }

                            ForEach(report.invalidPairs) { pair in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("\(pair.firstItemLabel) ⟷ \(pair.secondItemLabel)")
                                            .font(.subheadline.bold())
                                        Spacer()
                                        Text("0 Matches")
                                            .font(.caption.bold())
                                            .foregroundStyle(.red)
                                    }
                                    Text("These two cards do not share any common catalogue object.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding()
                                .background(Color.red.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.red.opacity(0.3), lineWidth: 1)
                                )
                            }
                        }
                    }

                    // Valid Pairs Section
                    if !report.validPairs.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                                Text("Valid Pairs (\(report.validPairs.count))")
                                    .font(.headline)
                            }

                            ForEach(report.validPairs) { pair in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("\(pair.firstItemLabel) ⟷ \(pair.secondItemLabel)")
                                            .font(.subheadline.bold())
                                        Spacer()
                                        Text("\(pair.commonObjects.count) common")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    TagCloudView(tags: pair.commonObjects, color: .green)
                                }
                                .padding()
                                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }

                Spacer()
            }
            .padding()
        }
    }
}

// MARK: - Debug Log Console View

struct DebugLogConsoleView: View {
    @State private var entries: [LogEntry] = []
    @State private var selectedCategory: LogCategory? = nil
    @State private var searchFilter = ""
    @State private var autoScroll = true

    var filteredEntries: [LogEntry] {
        entries.filter { entry in
            let matchesCategory = selectedCategory == nil || entry.category == selectedCategory
            let matchesSearch = searchFilter.isEmpty || entry.message.localizedCaseInsensitiveContains(searchFilter)
            return matchesCategory && matchesSearch
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            // Category Filter Scroll
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FilterChip(title: "ALL", isSelected: selectedCategory == nil) {
                        selectedCategory = nil
                    }
                    ForEach(LogCategory.allCases, id: \.self) { cat in
                        FilterChip(title: cat.rawValue, isSelected: selectedCategory == cat) {
                            selectedCategory = cat
                        }
                    }
                }
                .padding(.horizontal)
            }
            .padding(.top, 4)

            // Log Console
            ScrollViewReader { proxy in
                List {
                    ForEach(filteredEntries) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(entry.formattedTime)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                Text("[\(entry.category.rawValue)]")
                                    .font(.caption2.monospaced().bold())
                                    .foregroundStyle(categoryColor(entry.category))
                            }
                            Text(entry.message)
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                        }
                        .id(entry.id)
                        .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
                    }
                }
                .listStyle(.plain)
                .onChange(of: entries.count) { _, _ in
                    if autoScroll, let last = filteredEntries.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
            .searchable(text: $searchFilter, prompt: "Filter logs")
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Clear") {
                    AppLogger.shared.clear()
                    entries.removeAll()
                }
            }
            ToolbarItem(placement: .topBarLeading) {
                Toggle(isOn: $autoScroll) {
                    Image(systemName: "arrow.down.to.line")
                }
                .toggleStyle(.button)
            }
        }
        .onAppear {
            entries = AppLogger.shared.getEntries()
        }
        .onReceive(AppLogger.shared.entriesPublisher.receive(on: DispatchQueue.main)) { newEntries in
            self.entries = newEntries
        }
    }

    private func categoryColor(_ category: LogCategory) -> Color {
        switch category {
        case .network: return .blue
        case .vision: return .purple
        case .storage: return .orange
        case .validator: return .green
        case .receiver: return .teal
        case .transmitter: return .pink
        case .general: return .gray
        }
    }
}

// MARK: - Settings View

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var apiKeyInput = ""
    @State private var isMockMode = false
    @State private var isShowingKey = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Gemini Vision API Configuration") {
                    HStack {
                        if isShowingKey {
                            TextField("Gemini API Key", text: $apiKeyInput)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                        } else {
                            SecureField("Gemini API Key", text: $apiKeyInput)
                        }
                        Button {
                            isShowingKey.toggle()
                        } label: {
                            Image(systemName: isShowingKey ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Toggle("Mock / Offline Simulation Mode", isOn: $isMockMode)
                    Text("If API key is omitted or mock mode is enabled, standard simulated icon responses will be used for testing.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Instructions") {
                    Text("1. Capture the reference legend image with Transmitter in 'Generate Catalogue' mode.\n2. Capture card images 1-by-1 in 'Create Item' mode.\n3. Open the Validate tab to verify that all card pairs share common objects.")
                        .font(.caption)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        GeminiVisionService.shared.apiKey = apiKeyInput
                        GeminiVisionService.shared.isMockMode = isMockMode
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                apiKeyInput = GeminiVisionService.shared.apiKey
                isMockMode = GeminiVisionService.shared.isMockMode
            }
        }
    }
}

// MARK: - Helper UI Components

struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.subheadline.bold())
            }
            Spacer()
        }
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct TagCloudView: View {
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

struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isSelected ? Color.blue : Color.secondary.opacity(0.15), in: Capsule())
                .foregroundStyle(isSelected ? Color.white : Color.primary)
        }
    }
}

// MARK: - Receiver Match Modal View

struct ReceiverDuplicateMatchModalView: View {
    let matchInfo: ItemMatchInfo
    let onDismiss: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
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

                                        Text("Common object")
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

                    // Comparison breakdown
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Matched Item (\(matchInfo.matchedItemLabel ?? "Card")) Objects:")
                            .font(.headline)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(matchInfo.matchedItemDetectedObjects, id: \.self) { obj in
                                    let isTopMatch = matchInfo.topMatchingObjects.contains(obj)
                                    Text(obj)
                                        .font(.caption.bold())
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(isTopMatch ? Color.blue.opacity(0.2) : Color.gray.opacity(0.12), in: Capsule())
                                        .foregroundStyle(isTopMatch ? Color.blue : Color.primary)
                                }
                            }
                        }
                    }
                    .padding()
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))

                    Button {
                        onDismiss()
                    } label: {
                        Text("Dismiss")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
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
