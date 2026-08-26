import Foundation
import UIKit
import RoboticsProtocol

public final class StorageService: @unchecked Sendable {
    public static let shared = StorageService()

    private let fileManager = FileManager.default
    private let queue = DispatchQueue(label: "com.appleRobotics.storage", qos: .utility)

    private var documentsURL: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var catalogueJSONURL: URL {
        documentsURL.appendingPathComponent("catalogue.json")
    }

    private var catalogueImageURL: URL {
        documentsURL.appendingPathComponent("catalogue_reference.jpg")
    }

    private var itemsJSONURL: URL {
        documentsURL.appendingPathComponent("items.json")
    }

    private var cardImagesDirURL: URL {
        documentsURL.appendingPathComponent("card_images", isDirectory: true)
    }

    private init() {
        createDirectoriesIfNeeded()
    }

    private func createDirectoriesIfNeeded() {
        try? fileManager.createDirectory(at: cardImagesDirURL, withIntermediateDirectories: true)
    }

    // MARK: - Catalogue Persistence

    public func saveCatalogue(items: [CatalogueItem], referenceImageJPEG: Data?) {
        queue.sync {
            do {
                let data = try JSONEncoder().encode(items)
                try data.write(to: catalogueJSONURL, options: .atomic)
                AppLogger.shared.log(.storage, "Saved catalogue with \(items.count) item(s) to \(catalogueJSONURL.lastPathComponent)")

                if let refData = referenceImageJPEG {
                    try refData.write(to: catalogueImageURL, options: .atomic)
                    AppLogger.shared.log(.storage, "Saved reference image (\(refData.count / 1024) KB)")
                }
            } catch {
                AppLogger.shared.log(.storage, "Error saving catalogue: \(error.localizedDescription)")
            }
        }
    }

    public func loadCatalogue() -> (items: [CatalogueItem], referenceImage: UIImage?) {
        queue.sync {
            var items: [CatalogueItem] = []
            var image: UIImage? = nil

            if fileManager.fileExists(atPath: catalogueJSONURL.path) {
                do {
                    let data = try Data(contentsOf: catalogueJSONURL)
                    items = try JSONDecoder().decode([CatalogueItem].self, from: data)
                    AppLogger.shared.log(.storage, "Loaded \(items.count) item(s) from catalogue.json")
                } catch {
                    AppLogger.shared.log(.storage, "Failed to load catalogue.json: \(error.localizedDescription)")
                }
            }

            if fileManager.fileExists(atPath: catalogueImageURL.path) {
                if let data = try? Data(contentsOf: catalogueImageURL) {
                    image = UIImage(data: data)
                }
            }

            return (items, image)
        }
    }

    public func clearCatalogue() {
        queue.sync {
            try? fileManager.removeItem(at: catalogueJSONURL)
            try? fileManager.removeItem(at: catalogueImageURL)
            AppLogger.shared.log(.storage, "Cleared catalogue and reference image")
        }
    }

    // MARK: - Items Persistence

    public func saveCardItem(label: String, detectedObjects: [String], imageJPEG: Data?) -> SavedCardItem {
        queue.sync {
            var items = internalLoadItems()
            let id = UUID().uuidString
            var imageFileName: String? = nil

            if let imgData = imageJPEG {
                let fileName = "\(id).jpg"
                let fileURL = cardImagesDirURL.appendingPathComponent(fileName)
                do {
                    try imgData.write(to: fileURL, options: .atomic)
                    imageFileName = fileName
                    AppLogger.shared.log(.storage, "Saved card image (\(imgData.count / 1024) KB) as \(fileName)")
                } catch {
                    AppLogger.shared.log(.storage, "Failed to save card image: \(error.localizedDescription)")
                }
            }

            let newItem = SavedCardItem(
                id: id,
                label: label.isEmpty ? "Card \(items.count + 1)" : label,
                detectedObjects: detectedObjects,
                timestamp: Date().timeIntervalSince1970,
                imageFileName: imageFileName
            )

            items.append(newItem)
            internalSaveItems(items)
            AppLogger.shared.log(.storage, "Added item '\(newItem.label)' with \(detectedObjects.count) object(s). Total items: \(items.count)")
            return newItem
        }
    }

    public func loadItems() -> [SavedCardItem] {
        queue.sync {
            internalLoadItems()
        }
    }

    public func updateCardItem(id: String, detectedObjects: [String]) -> SavedCardItem? {
        queue.sync {
            var items = internalLoadItems()
            guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
            let existing = items[index]
            let updated = SavedCardItem(
                id: existing.id,
                label: existing.label,
                detectedObjects: detectedObjects,
                timestamp: existing.timestamp,
                imageFileName: existing.imageFileName
            )
            items[index] = updated
            internalSaveItems(items)
            AppLogger.shared.log(.storage, "Updated item '\(updated.label)' (\(id)) with \(detectedObjects.count) object(s)")
            return updated
        }
    }

    public func deleteItem(id: String) {
        queue.sync {
            var items = internalLoadItems()
            if let index = items.firstIndex(where: { $0.id == id }) {
                let item = items.remove(at: index)
                if let fileName = item.imageFileName {
                    let fileURL = cardImagesDirURL.appendingPathComponent(fileName)
                    try? fileManager.removeItem(at: fileURL)
                }
                internalSaveItems(items)
                AppLogger.shared.log(.storage, "Deleted item '\(item.label)' (\(id)). Remaining: \(items.count)")
            }
        }
    }

    public func clearAllItems() {
        queue.sync {
            internalSaveItems([])
            try? fileManager.removeItem(at: cardImagesDirURL)
            createDirectoriesIfNeeded()
            AppLogger.shared.log(.storage, "Cleared all saved card items")
        }
    }

    public func loadImage(fileName: String) -> UIImage? {
        queue.sync {
            let fileURL = cardImagesDirURL.appendingPathComponent(fileName)
            guard let data = try? Data(contentsOf: fileURL) else { return nil }
            return UIImage(data: data)
        }
    }

    public func loadImageData(fileName: String) -> Data? {
        queue.sync {
            let fileURL = cardImagesDirURL.appendingPathComponent(fileName)
            return try? Data(contentsOf: fileURL)
        }
    }

    // MARK: - Private Helpers

    private func internalLoadItems() -> [SavedCardItem] {
        guard fileManager.fileExists(atPath: itemsJSONURL.path) else { return [] }
        do {
            let data = try Data(contentsOf: itemsJSONURL)
            return try JSONDecoder().decode([SavedCardItem].self, from: data)
        } catch {
            AppLogger.shared.log(.storage, "Failed to decode items.json: \(error.localizedDescription)")
            return []
        }
    }

    private func internalSaveItems(_ items: [SavedCardItem]) {
        do {
            let data = try JSONEncoder().encode(items)
            try data.write(to: itemsJSONURL, options: .atomic)
        } catch {
            AppLogger.shared.log(.storage, "Failed to save items.json: \(error.localizedDescription)")
        }
    }
}
