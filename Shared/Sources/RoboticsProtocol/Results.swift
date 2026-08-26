import Foundation

public struct ClassificationResult: Codable, Sendable, Equatable {
    public struct Label: Codable, Sendable, Equatable {
        public let identifier: String
        public let confidence: Float

        public init(identifier: String, confidence: Float) {
            self.identifier = identifier
            self.confidence = confidence
        }
    }

    public let labels: [Label]

    public init(labels: [Label]) {
        self.labels = labels
    }
}

public enum NavigationHint: String, Codable, Sendable, Equatable, CaseIterable {
    case left
    case right
    case forward
    case back
}

public struct CatalogueItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let description: String?

    public init(id: String = UUID().uuidString, name: String, description: String? = nil) {
        self.id = id
        self.name = name
        self.description = description
    }
}

public struct CatalogueResult: Codable, Sendable, Equatable {
    public let items: [CatalogueItem]
    public let rawResponse: String?

    public init(items: [CatalogueItem], rawResponse: String? = nil) {
        self.items = items
        self.rawResponse = rawResponse
    }
}

/// Encapsulates match analysis results when comparing a captured photo against the existing card repository.
public struct ItemMatchInfo: Codable, Sendable, Equatable {
    /// Indicates whether a match meeting or exceeding the similarity threshold was detected.
    public let isMatchFound: Bool

    /// The unique identifier of the closest matching saved item.
    public let matchedItemId: String?

    /// The human-readable label of the closest matching saved item (e.g., "Card 1").
    public let matchedItemLabel: String?

    /// The Jaccard similarity coefficient (0.0 to 1.0) between the photo and the matched item.
    public let similarityScore: Double

    /// The top 2 closest matching objects shared between the query photo and the matched item.
    public let topMatchingObjects: [String]

    /// The full list of detected objects belonging to the matched existing item.
    public let matchedItemDetectedObjects: [String]

    /// Human-readable explanation of the match (e.g., "Exact duplicate of Card 1 (100% object match)").
    public let matchReason: String

    public init(
        isMatchFound: Bool,
        matchedItemId: String? = nil,
        matchedItemLabel: String? = nil,
        similarityScore: Double = 0.0,
        topMatchingObjects: [String] = [],
        matchedItemDetectedObjects: [String] = [],
        matchReason: String = ""
    ) {
        self.isMatchFound = isMatchFound
        self.matchedItemId = matchedItemId
        self.matchedItemLabel = matchedItemLabel
        self.similarityScore = similarityScore
        self.topMatchingObjects = topMatchingObjects
        self.matchedItemDetectedObjects = matchedItemDetectedObjects
        self.matchReason = matchReason
    }
}

/// The result of visual object extraction for a single card or photo.
public struct ItemDetectionResult: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let detectedObjects: [String]
    public let confidence: Float?
    public let timestamp: TimeInterval

    /// Optional match analysis against previously registered items in the repository.
    public let matchInfo: ItemMatchInfo?

    public init(
        id: String = UUID().uuidString,
        detectedObjects: [String],
        confidence: Float? = nil,
        timestamp: TimeInterval = Date().timeIntervalSince1970,
        matchInfo: ItemMatchInfo? = nil
    ) {
        self.id = id
        self.detectedObjects = detectedObjects
        self.confidence = confidence
        self.timestamp = timestamp
        self.matchInfo = matchInfo
    }
}

public struct SavedCardItem: Codable, Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let label: String
    public let detectedObjects: [String]
    public let timestamp: TimeInterval
    public let imageFileName: String?

    public init(
        id: String = UUID().uuidString,
        label: String,
        detectedObjects: [String],
        timestamp: TimeInterval = Date().timeIntervalSince1970,
        imageFileName: String? = nil
    ) {
        self.id = id
        self.label = label
        self.detectedObjects = detectedObjects
        self.timestamp = timestamp
        self.imageFileName = imageFileName
    }
}

public struct PairMatch: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String { "\(firstItemId)-\(secondItemId)" }
    public let firstItemId: String
    public let firstItemLabel: String
    public let secondItemId: String
    public let secondItemLabel: String
    public let commonObjects: [String]
    public var hasCommonObject: Bool { !commonObjects.isEmpty }

    public init(
        firstItemId: String,
        firstItemLabel: String,
        secondItemId: String,
        secondItemLabel: String,
        commonObjects: [String]
    ) {
        self.firstItemId = firstItemId
        self.firstItemLabel = firstItemLabel
        self.secondItemId = secondItemId
        self.secondItemLabel = secondItemLabel
        self.commonObjects = commonObjects
    }
}

public struct ValidationReport: Codable, Sendable, Equatable {
    public let totalItems: Int
    public let totalPairs: Int
    public let validPairs: [PairMatch]
    public let invalidPairs: [PairMatch]
    public var isValidSet: Bool { invalidPairs.isEmpty && totalPairs > 0 }

    public init(
        totalItems: Int,
        totalPairs: Int,
        validPairs: [PairMatch],
        invalidPairs: [PairMatch]
    ) {
        self.totalItems = totalItems
        self.totalPairs = totalPairs
        self.validPairs = validPairs
        self.invalidPairs = invalidPairs
    }
}

/// The result of comparing a captured photo against the entire catalogue & card repository in Match mode.
public struct MatchCardResult: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let queryDetectedObjects: [String]
    public let isMatchFound: Bool
    public let matchedCardId: String?
    public let matchedCardLabel: String?
    public let matchedCardDetectedObjects: [String]
    public let commonObjects: [String]
    public let similarityScore: Double
    public let matchedImageJPEG: Data?
    public let matchReason: String
    public let timestamp: TimeInterval

    public init(
        id: String = UUID().uuidString,
        queryDetectedObjects: [String],
        isMatchFound: Bool,
        matchedCardId: String? = nil,
        matchedCardLabel: String? = nil,
        matchedCardDetectedObjects: [String] = [],
        commonObjects: [String] = [],
        similarityScore: Double = 0.0,
        matchedImageJPEG: Data? = nil,
        matchReason: String = "",
        timestamp: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.id = id
        self.queryDetectedObjects = queryDetectedObjects
        self.isMatchFound = isMatchFound
        self.matchedCardId = matchedCardId
        self.matchedCardLabel = matchedCardLabel
        self.matchedCardDetectedObjects = matchedCardDetectedObjects
        self.commonObjects = commonObjects
        self.similarityScore = similarityScore
        self.matchedImageJPEG = matchedImageJPEG
        self.matchReason = matchReason
        self.timestamp = timestamp
    }
}
