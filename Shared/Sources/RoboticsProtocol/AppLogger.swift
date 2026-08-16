import Foundation
import OSLog
import Combine

public enum LogCategory: String, Codable, Sendable, CaseIterable {
    case general = "GENERAL"
    case network = "NETWORK"
    case vision = "VISION"
    case storage = "STORAGE"
    case validator = "VALIDATOR"
    case receiver = "RECEIVER"
    case transmitter = "TRANSMITTER"
}

public struct LogEntry: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let category: LogCategory
    public let message: String

    public init(id: UUID = UUID(), timestamp: Date = Date(), category: LogCategory, message: String) {
        self.id = id
        self.timestamp = timestamp
        self.category = category
        self.message = message
    }

    public var formattedTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter.string(from: timestamp)
    }
}

public final class AppLogger: @unchecked Sendable {
    public static let shared = AppLogger()

    private let maxEntries = 500
    private let queue = DispatchQueue(label: "com.appleRobotics.logger", qos: .utility)
    private var _entries: [LogEntry] = []

    public let entriesPublisher = PassthroughSubject<[LogEntry], Never>()

    private init() {}

    public func log(_ category: LogCategory, _ message: String) {
        let entry = LogEntry(category: category, message: message)

        // Print to console / OSLog
        let osLog = Logger(subsystem: "com.appleRobotics", category: category.rawValue)
        osLog.info("[\(category.rawValue)] \(message, privacy: .public)")
        print("[\(entry.formattedTime)] [\(category.rawValue)] \(message)")

        queue.async { [weak self] in
            guard let self = self else { return }
            self._entries.append(entry)
            if self._entries.count > self.maxEntries {
                self._entries.removeFirst(self._entries.count - self.maxEntries)
            }
            let snapshot = self._entries
            self.entriesPublisher.send(snapshot)
        }
    }

    public func getEntries() -> [LogEntry] {
        queue.sync { _entries }
    }

    public func clear() {
        queue.async { [weak self] in
            guard let self = self else { return }
            self._entries.removeAll()
            self.entriesPublisher.send([])
        }
    }
}
