import Foundation

public enum Mode: String, Codable, Sendable, CaseIterable {
    case imageClassify
    case videoNavigate
    case generateCatalogue
    case createItem
    case match
}

public enum RoboticsProtocolConstants {
    public static let serviceType = "ar-link"
    public static let protocolVersion = 2
    public static let maxImagePayloadBytes = 8 * 1024 * 1024
    public static let maxFramePayloadBytes = 512 * 1024
}
