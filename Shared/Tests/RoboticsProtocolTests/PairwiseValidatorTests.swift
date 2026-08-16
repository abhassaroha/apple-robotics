import XCTest
@testable import RoboticsProtocol

final class PairwiseValidatorTests: XCTestCase {

    func testEmptyAndSingleItemValidation() {
        let report0 = PairwiseValidator.validate(items: [])
        XCTAssertEqual(report0.totalItems, 0)
        XCTAssertEqual(report0.totalPairs, 0)
        XCTAssertFalse(report0.isValidSet)

        let item1 = SavedCardItem(label: "Card 1", detectedObjects: ["Apple", "Tree"])
        let report1 = PairwiseValidator.validate(items: [item1])
        XCTAssertEqual(report1.totalItems, 1)
        XCTAssertEqual(report1.totalPairs, 0)
        XCTAssertFalse(report1.isValidSet)
    }

    func testValidPairWithCaseAndWhitespaceTolerance() {
        let cardA = SavedCardItem(label: "Card A", detectedObjects: [" Apple ", "Tree", "CAT"])
        let cardB = SavedCardItem(label: "Card B", detectedObjects: ["dog", "apple", "SUN"])

        let report = PairwiseValidator.validate(items: [cardA, cardB])
        XCTAssertEqual(report.totalItems, 2)
        XCTAssertEqual(report.totalPairs, 1)
        XCTAssertEqual(report.validPairs.count, 1)
        XCTAssertEqual(report.invalidPairs.count, 0)
        XCTAssertTrue(report.isValidSet)
        XCTAssertEqual(report.validPairs.first?.commonObjects, [" Apple "])
    }

    func testInvalidPairWithNoCommonObject() {
        let cardA = SavedCardItem(label: "Card 1", detectedObjects: ["Apple", "Tree", "Cat"])
        let cardB = SavedCardItem(label: "Card 2", detectedObjects: ["Dog", "Sun", "Car"])

        let report = PairwiseValidator.validate(items: [cardA, cardB])
        XCTAssertEqual(report.totalItems, 2)
        XCTAssertEqual(report.totalPairs, 1)
        XCTAssertEqual(report.validPairs.count, 0)
        XCTAssertEqual(report.invalidPairs.count, 1)
        XCTAssertFalse(report.isValidSet)
        XCTAssertEqual(report.invalidPairs.first?.firstItemLabel, "Card 1")
        XCTAssertEqual(report.invalidPairs.first?.secondItemLabel, "Card 2")
        XCTAssertEqual(report.invalidPairs.first?.commonObjects.count, 0)
    }

    func testDobbleClassicCardSetValidation() {
        // Authentic Dobble / Spot It mini-projective plane configuration: Order q=2 (3 items per card, 7 cards total)
        // Symbols: 1: Anchor, 2: Apple, 3: Bomb, 4: Cactus, 5: Candle, 6: Car, 7: Carrot
        let cards: [SavedCardItem] = [
            SavedCardItem(label: "Card 1", detectedObjects: ["Anchor", "Apple", "Bomb"]),
            SavedCardItem(label: "Card 2", detectedObjects: ["Anchor", "Cactus", "Candle"]),
            SavedCardItem(label: "Card 3", detectedObjects: ["Anchor", "Car", "Carrot"]),
            SavedCardItem(label: "Card 4", detectedObjects: ["Apple", "Cactus", "Car"]),
            SavedCardItem(label: "Card 5", detectedObjects: ["Apple", "Candle", "Carrot"]),
            SavedCardItem(label: "Card 6", detectedObjects: ["Bomb", "Cactus", "Carrot"]),
            SavedCardItem(label: "Card 7", detectedObjects: ["Bomb", "Candle", "Car"])
        ]

        let report = PairwiseValidator.validate(items: cards)
        // 7 cards -> 7 * 6 / 2 = 21 pairs
        XCTAssertEqual(report.totalItems, 7)
        XCTAssertEqual(report.totalPairs, 21)
        XCTAssertEqual(report.validPairs.count, 21)
        XCTAssertEqual(report.invalidPairs.count, 0)
        XCTAssertTrue(report.isValidSet)

        // Verify each pair has exactly 1 common object
        for pair in report.validPairs {
            XCTAssertEqual(pair.commonObjects.count, 1, "Expected exactly 1 match for pair \(pair.firstItemLabel) - \(pair.secondItemLabel)")
        }
    }

    func testCorruptedDobbleCardSetValidation() {
        // Replace an item in Card 7 so it breaks intersection with Card 1
        let cards: [SavedCardItem] = [
            SavedCardItem(label: "Card 1", detectedObjects: ["Anchor", "Apple", "Bomb"]),
            SavedCardItem(label: "Card 2", detectedObjects: ["Anchor", "Cactus", "Candle"]),
            SavedCardItem(label: "Card 3", detectedObjects: ["Anchor", "Car", "Carrot"]),
            SavedCardItem(label: "Card 4", detectedObjects: ["Apple", "Cactus", "Car"]),
            SavedCardItem(label: "Card 5", detectedObjects: ["Apple", "Candle", "Carrot"]),
            SavedCardItem(label: "Card 6", detectedObjects: ["Bomb", "Cactus", "Carrot"]),
            SavedCardItem(label: "Card 7 (Corrupt)", detectedObjects: ["Ghost", "Candle", "Car"]) // Removed Bomb, added Ghost
        ]

        let report = PairwiseValidator.validate(items: cards)
        XCTAssertEqual(report.totalItems, 7)
        XCTAssertEqual(report.totalPairs, 21)
        XCTAssertEqual(report.validPairs.count, 19)
        XCTAssertEqual(report.invalidPairs.count, 2)
        XCTAssertFalse(report.isValidSet)
        XCTAssertEqual(report.invalidPairs.map(\.firstItemLabel), ["Card 1", "Card 6"])
        XCTAssertEqual(report.invalidPairs.map(\.secondItemLabel), ["Card 7 (Corrupt)", "Card 7 (Corrupt)"])
    }
}
