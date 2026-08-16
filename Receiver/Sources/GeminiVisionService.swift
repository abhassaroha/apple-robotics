import Foundation
import UIKit
import RoboticsProtocol

public enum GeminiError: LocalizedError {
    case missingAPIKey
    case invalidURL
    case invalidHTTPResponse(statusCode: Int, body: String)
    case invalidJSONResponse(String)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Gemini API key is not configured. Please set it in Settings."
        case .invalidURL:
            return "Invalid Gemini API URL."
        case .invalidHTTPResponse(let statusCode, let body):
            return "Gemini API HTTP \(statusCode): \(body)"
        case .invalidJSONResponse(let details):
            return "Failed to parse Gemini JSON: \(details)"
        }
    }
}

public final class GeminiVisionService: @unchecked Sendable {
    public static let shared = GeminiVisionService()

    private let userDefaultsKey = "gemini_api_key"
    private let mockModeKey = "gemini_mock_mode"
    private let modelName = "gemini-2.5-flash"

    private init() {}

    public var apiKey: String {
        get {
            if let key = UserDefaults.standard.string(forKey: userDefaultsKey), !key.isEmpty {
                return key
            }
            if let envKey = ProcessInfo.processInfo.environment["GEMINI_API_KEY"], !envKey.isEmpty {
                return envKey
            }
            return ""
        }
        set {
            UserDefaults.standard.set(newValue, forKey: userDefaultsKey)
            AppLogger.shared.log(.vision, "Updated Gemini API Key (length: \(newValue.count))")
        }
    }

    public var isMockMode: Bool {
        get {
            UserDefaults.standard.bool(forKey: mockModeKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: mockModeKey)
            AppLogger.shared.log(.vision, "Gemini Mock Mode set to: \(newValue)")
        }
    }

    // MARK: - Catalogue Extraction

    public func extractCatalogue(from imageJPEG: Data) async throws -> [CatalogueItem] {
        let startTime = Date()
        AppLogger.shared.log(.vision, "Extracting catalogue from image (\(imageJPEG.count / 1024) KB)...")

        if isMockMode || apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if apiKey.isEmpty && !isMockMode {
                AppLogger.shared.log(.vision, "No API key found; falling back to simulated extraction for testing.")
            }
            try await Task.sleep(nanoseconds: 800_000_000) // Simulate network latency
            let mockItems: [CatalogueItem] = [
                .init(name: "Ghost", description: "White ghost icon"),
                .init(name: "Apple", description: "Red apple with leaf"),
                .init(name: "Sun", description: "Yellow smiling sun"),
                .init(name: "Tree", description: "Green evergreen tree"),
                .init(name: "Moon", description: "Crescent moon"),
                .init(name: "Cat", description: "Black cat silhouette"),
                .init(name: "Heart", description: "Red heart"),
                .init(name: "Snowman", description: "White snowman with carrot nose"),
                .init(name: "Bomb", description: "Black round bomb with lit fuse"),
                .init(name: "Car", description: "Red sports car"),
                .init(name: "Spider", description: "Black spider"),
                .init(name: "Lightning", description: "Yellow lightning bolt"),
                .init(name: "Dragon", description: "Green winged dragon")
            ]
            let duration = Date().timeIntervalSince(startTime)
            AppLogger.shared.log(.vision, "[MOCK] Extracted \(mockItems.count) catalogue items in \(String(format: "%.2f", duration))s: [\(mockItems.map(\.name).joined(separator: ", "))]")
            return mockItems
        }

        let prompt = """
        Analyze this reference image which contains a legend or collection of icons with their text names/labels.
        Extract every unique icon name and its short description from the image.
        Output ONLY a JSON object strictly adhering to this structure:
        {
          "items": [
            {
              "name": "Icon Name",
              "description": "Short visual description"
            }
          ]
        }
        """

        let rawJSON = try await callGeminiVision(prompt: prompt, imageJPEG: imageJPEG)
        let items = try parseCatalogueResponse(rawJSON)
        let duration = Date().timeIntervalSince(startTime)
        AppLogger.shared.log(.vision, "Successfully extracted \(items.count) catalogue item(s) in \(String(format: "%.2f", duration))s: [\(items.map(\.name).joined(separator: ", "))]")
        return items
    }

    // MARK: - Object Detection in Card

    public func detectObjects(in imageJPEG: Data, against catalogue: [CatalogueItem]) async throws -> [String] {
        let startTime = Date()
        let catalogueNames = catalogue.map { $0.name }
        AppLogger.shared.log(.vision, "Detecting objects in card image (\(imageJPEG.count / 1024) KB) against \(catalogue.count) catalogue item(s)...")

        if isMockMode || apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if apiKey.isEmpty && !isMockMode {
                AppLogger.shared.log(.vision, "No API key found; falling back to simulated card detection.")
            }
            try await Task.sleep(nanoseconds: 700_000_000)

            // Select 4-6 random objects from catalogue for simulation
            let pool = catalogueNames.isEmpty ? ["Apple", "Sun", "Ghost", "Tree", "Heart", "Car"] : catalogueNames
            let sampleCount = min(max(3, pool.count / 3), pool.count)
            let detected = Array(pool.shuffled().prefix(sampleCount))

            let duration = Date().timeIntervalSince(startTime)
            AppLogger.shared.log(.vision, "[MOCK] Detected \(detected.count) object(s) in \(String(format: "%.2f", duration))s: [\(detected.joined(separator: ", "))]")
            return detected
        }

        let catalogueListString = catalogueNames.joined(separator: ", ")
        let prompt = """
        You are an expert visual object identifier.
        Here is the known catalogue of valid object names:
        [\(catalogueListString)]

        Inspect this card/image carefully. Identify all objects from the known catalogue that appear in the image (they may be rotated, scaled, or in different orientations).
        Output ONLY a JSON object strictly adhering to this structure:
        {
          "detectedObjects": [
            "Exact Match Name From Catalogue"
          ]
        }
        """

        let rawJSON = try await callGeminiVision(prompt: prompt, imageJPEG: imageJPEG)
        let detected = try parseItemDetectionResponse(rawJSON, validCatalogueNames: catalogueNames)
        let duration = Date().timeIntervalSince(startTime)
        AppLogger.shared.log(.vision, "Successfully detected \(detected.count) object(s) in \(String(format: "%.2f", duration))s: [\(detected.joined(separator: ", "))]")
        return detected
    }

    // MARK: - Gemini REST API Call

    private func callGeminiVision(prompt: String, imageJPEG: Data) async throws -> String {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw GeminiError.missingAPIKey }

        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(modelName):generateContent?key=\(key)") else {
            throw GeminiError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let base64Image = imageJPEG.base64EncodedString()
        let requestBody: [String: Any] = [
            "contents": [
                [
                    "parts": [
                        ["text": prompt],
                        [
                            "inline_data": [
                                "mime_type": "image/jpeg",
                                "data": base64Image
                            ]
                        ]
                    ]
                ]
            ],
            "generationConfig": [
                "temperature": 0.1,
                "response_mime_type": "application/json"
            ]
        ]

        let httpBodyData = try JSONSerialization.data(withJSONObject: requestBody, options: [])
        request.httpBody = httpBodyData

        AppLogger.shared.log(.vision, "Sending POST request to Gemini API (\(modelName))...")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw GeminiError.invalidHTTPResponse(statusCode: 0, body: "Non-HTTP response")
        }

        let responseText = String(data: data, encoding: .utf8) ?? ""
        guard (200...299).contains(httpResponse.statusCode) else {
            AppLogger.shared.log(.vision, "Gemini API HTTP Error \(httpResponse.statusCode): \(responseText)")
            throw GeminiError.invalidHTTPResponse(statusCode: httpResponse.statusCode, body: responseText)
        }

        // Parse candidate text from Gemini response structure
        guard let jsonObject = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = jsonObject["candidates"] as? [[String: Any]],
              let firstCandidate = candidates.first,
              let content = firstCandidate["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let firstPart = parts.first,
              let text = firstPart["text"] as? String else {
            AppLogger.shared.log(.vision, "Failed to extract text from Gemini response payload")
            throw GeminiError.invalidJSONResponse("Malformed Gemini API envelope")
        }

        return text
    }

    // MARK: - Response Parsing Helpers

    private func cleanJSONString(_ text: String) -> String {
        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.hasPrefix("```json") {
            clean = String(clean.dropFirst(7))
        } else if clean.hasPrefix("```") {
            clean = String(clean.dropFirst(3))
        }
        if clean.hasSuffix("```") {
            clean = String(clean.dropLast(3))
        }
        return clean.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func parseCatalogueResponse(_ text: String) throws -> [CatalogueItem] {
        let clean = cleanJSONString(text)
        guard let data = clean.data(using: .utf8) else {
            throw GeminiError.invalidJSONResponse("Could not convert text to UTF-8 data")
        }

        struct CatalogueWrapper: Codable {
            struct RawItem: Codable {
                let name: String
                let description: String?
            }
            let items: [RawItem]
        }

        do {
            let wrapper = try JSONDecoder().decode(CatalogueWrapper.self, from: data)
            return wrapper.items.map {
                CatalogueItem(name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines), description: $0.description)
            }
        } catch {
            // Fallback: try decoding raw array of strings or items
            if let stringArray = try? JSONDecoder().decode([String].self, from: data) {
                return stringArray.map { CatalogueItem(name: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            }
            AppLogger.shared.log(.vision, "Failed to decode catalogue JSON: \(error.localizedDescription)\nRaw: \(clean)")
            throw GeminiError.invalidJSONResponse(error.localizedDescription)
        }
    }

    private func parseItemDetectionResponse(_ text: String, validCatalogueNames: [String]) throws -> [String] {
        let clean = cleanJSONString(text)
        guard let data = clean.data(using: .utf8) else {
            throw GeminiError.invalidJSONResponse("Could not convert text to UTF-8 data")
        }

        struct DetectionWrapper: Codable {
            let detectedObjects: [String]?
            let objects: [String]?
            let items: [String]?
        }

        do {
            let wrapper = try JSONDecoder().decode(DetectionWrapper.self, from: data)
            let detected = wrapper.detectedObjects ?? wrapper.objects ?? wrapper.items ?? []
            return matchToCatalogue(detected, catalogue: validCatalogueNames)
        } catch {
            if let stringArray = try? JSONDecoder().decode([String].self, from: data) {
                return matchToCatalogue(stringArray, catalogue: validCatalogueNames)
            }
            AppLogger.shared.log(.vision, "Failed to decode detection JSON: \(error.localizedDescription)\nRaw: \(clean)")
            throw GeminiError.invalidJSONResponse(error.localizedDescription)
        }
    }

    private func matchToCatalogue(_ rawItems: [String], catalogue: [String]) -> [String] {
        guard !catalogue.isEmpty else { return rawItems }
        var result: [String] = []
        for raw in rawItems {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if let exact = catalogue.first(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                result.append(exact)
            } else if let partial = catalogue.first(where: { $0.localizedCaseInsensitiveContains(trimmed) || trimmed.localizedCaseInsensitiveContains($0) }) {
                result.append(partial)
            } else {
                result.append(trimmed)
            }
        }
        return Array(Set(result)).sorted()
    }
}
