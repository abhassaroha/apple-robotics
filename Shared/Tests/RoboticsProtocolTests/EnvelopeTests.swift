import XCTest
@testable import RoboticsProtocol

final class EnvelopeTests: XCTestCase {
    func testImageJPEGRoundTrip() throws {
        let bytes = Data((0..<64).map { UInt8($0) })
        let env = Envelope(mode: .imageClassify, payload: .imageJPEG(bytes))
        let encoded = try EnvelopeCoder.encode(env)
        let decoded = try EnvelopeCoder.decode(encoded)
        XCTAssertEqual(decoded, env)
    }

    func testClassificationRoundTrip() throws {
        let result = ClassificationResult(labels: [
            .init(identifier: "cat", confidence: 0.91),
            .init(identifier: "dog", confidence: 0.06)
        ])
        let env = Envelope(mode: .imageClassify, payload: .classification(result))
        let decoded = try EnvelopeCoder.decode(EnvelopeCoder.encode(env))
        XCTAssertEqual(decoded, env)
    }

    func testNavigationRoundTrip() throws {
        for hint in NavigationHint.allCases {
            let env = Envelope(mode: .videoNavigate, payload: .navigation(hint))
            let decoded = try EnvelopeCoder.decode(EnvelopeCoder.encode(env))
            XCTAssertEqual(decoded, env)
        }
    }

    func testVideoFrameRoundTrip() throws {
        let env = Envelope(mode: .videoNavigate, payload: .videoFrame(jpeg: Data([0xFF, 0xD8, 0xFF]), timestamp: 1234.5))
        let decoded = try EnvelopeCoder.decode(EnvelopeCoder.encode(env))
        XCTAssertEqual(decoded, env)
    }

    func testCatalogueRoundTrip() throws {
        let cat = CatalogueResult(items: [
            .init(id: "1", name: "Apple", description: "Red fruit"),
            .init(id: "2", name: "Tree", description: "Green plant")
        ], rawResponse: "{\"items\": []}")
        let env = Envelope(mode: .generateCatalogue, payload: .catalogueResult(cat))
        let decoded = try EnvelopeCoder.decode(EnvelopeCoder.encode(env))
        XCTAssertEqual(decoded, env)
    }

    func testItemDetectionRoundTrip() throws {
        let item = ItemDetectionResult(
            id: "card-1",
            detectedObjects: ["Apple", "Tree", "Sun"],
            confidence: 0.95,
            timestamp: 1000.0
        )
        let env = Envelope(mode: .createItem, payload: .itemResult(item))
        let decoded = try EnvelopeCoder.decode(EnvelopeCoder.encode(env))
        XCTAssertEqual(decoded, env)
    }

    func testMatchCardRoundTrip() throws {
        let result = MatchCardResult(
            id: "match-1",
            queryDetectedObjects: ["Apple", "Tree", "Bomb"],
            isMatchFound: true,
            matchedCardId: "card-1",
            matchedCardLabel: "Card 1",
            matchedCardDetectedObjects: ["Apple", "Tree", "Ghost"],
            commonObjects: ["Apple", "Tree"],
            similarityScore: 0.5,
            matchedImageJPEG: Data([0xDE, 0xAD, 0xBE, 0xEF]),
            matchReason: "Match with Card 1 (50% similarity)",
            timestamp: 1000.0
        )
        let env = Envelope(mode: .match, payload: .matchResult(result))
        let decoded = try EnvelopeCoder.decode(EnvelopeCoder.encode(env))
        XCTAssertEqual(decoded, env)
    }

    func testProtocolVersionIsEncoded() throws {
        let env = Envelope(mode: .imageClassify, payload: .imageJPEG(Data()))
        let encoded = try EnvelopeCoder.encode(env)
        let json = try XCTUnwrap(String(data: encoded, encoding: .utf8))
        XCTAssertTrue(json.contains("\"protocolVersion\":\(RoboticsProtocolConstants.protocolVersion)"), "expected protocolVersion in: \(json)")
    }
}
