import Foundation

public struct Envelope: Codable, Sendable, Equatable {
    public let protocolVersion: Int
    public let mode: Mode
    public let payload: Payload

    public init(mode: Mode, payload: Payload, protocolVersion: Int = RoboticsProtocolConstants.protocolVersion) {
        self.protocolVersion = protocolVersion
        self.mode = mode
        self.payload = payload
    }
}

public enum Payload: Codable, Sendable, Equatable {
    case imageJPEG(Data)
    case classification(ClassificationResult)
    case videoFrame(jpeg: Data, timestamp: TimeInterval)
    case navigation(NavigationHint)
    case catalogueResult(CatalogueResult)
    case itemResult(ItemDetectionResult)
    case matchResult(MatchCardResult)

    private enum CodingKeys: String, CodingKey {
        case kind
        case data
        case classification
        case timestamp
        case hint
        case catalogue
        case item
        case matchResult
    }

    private enum Kind: String, Codable {
        case imageJPEG
        case classification
        case videoFrame
        case navigation
        case catalogueResult
        case itemResult
        case matchResult
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .imageJPEG(let data):
            try c.encode(Kind.imageJPEG, forKey: .kind)
            try c.encode(data, forKey: .data)
        case .classification(let r):
            try c.encode(Kind.classification, forKey: .kind)
            try c.encode(r, forKey: .classification)
        case .videoFrame(let jpeg, let ts):
            try c.encode(Kind.videoFrame, forKey: .kind)
            try c.encode(jpeg, forKey: .data)
            try c.encode(ts, forKey: .timestamp)
        case .navigation(let hint):
            try c.encode(Kind.navigation, forKey: .kind)
            try c.encode(hint, forKey: .hint)
        case .catalogueResult(let res):
            try c.encode(Kind.catalogueResult, forKey: .kind)
            try c.encode(res, forKey: .catalogue)
        case .itemResult(let res):
            try c.encode(Kind.itemResult, forKey: .kind)
            try c.encode(res, forKey: .item)
        case .matchResult(let res):
            try c.encode(Kind.matchResult, forKey: .kind)
            try c.encode(res, forKey: .matchResult)
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decode(Kind.self, forKey: .kind)
        switch kind {
        case .imageJPEG:
            self = .imageJPEG(try c.decode(Data.self, forKey: .data))
        case .classification:
            self = .classification(try c.decode(ClassificationResult.self, forKey: .classification))
        case .videoFrame:
            self = .videoFrame(
                jpeg: try c.decode(Data.self, forKey: .data),
                timestamp: try c.decode(TimeInterval.self, forKey: .timestamp)
            )
        case .navigation:
            self = .navigation(try c.decode(NavigationHint.self, forKey: .hint))
        case .catalogueResult:
            self = .catalogueResult(try c.decode(CatalogueResult.self, forKey: .catalogue))
        case .itemResult:
            self = .itemResult(try c.decode(ItemDetectionResult.self, forKey: .item))
        case .matchResult:
            self = .matchResult(try c.decode(MatchCardResult.self, forKey: .matchResult))
        }
    }
}

public enum EnvelopeCoder {
    public static func encode(_ envelope: Envelope) throws -> Data {
        try JSONEncoder().encode(envelope)
    }

    public static func decode(_ data: Data) throws -> Envelope {
        try JSONDecoder().decode(Envelope.self, from: data)
    }
}
