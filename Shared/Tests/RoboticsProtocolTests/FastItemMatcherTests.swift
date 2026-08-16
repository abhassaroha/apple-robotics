import XCTest
@testable import RoboticsProtocol

final class FastItemMatcherTests: XCTestCase {

    func testExactMatchDetection() {
        let items: [SavedCardItem] = [
            SavedCardItem(label: "Card 1", detectedObjects: ["Apple", "Sun", "Tree"]),
            SavedCardItem(label: "Card 2", detectedObjects: ["Ghost", "Moon", "Cat"]),
            SavedCardItem(label: "Card 3", detectedObjects: ["Anchor", "Car", "Bomb"])
        ]

        let query = ["tree", "apple", "sun"] // Same as Card 1, different order and casing
        let match = FastItemMatcher.findBestMatch(queryObjects: query, existingItems: items)

        XCTAssertTrue(match.isMatchFound)
        XCTAssertEqual(match.matchedItemLabel, "Card 1")
        XCTAssertEqual(match.similarityScore, 1.0, accuracy: 0.01)
        XCTAssertEqual(match.topMatchingObjects.count, 2)
    }

    func testHighOverlapTop2MatchingObjects() {
        let items: [SavedCardItem] = [
            SavedCardItem(label: "Card 1", detectedObjects: ["Apple", "Sun", "Tree", "Heart"]),
            SavedCardItem(label: "Card 2", detectedObjects: ["Ghost", "Moon", "Cat"])
        ]

        // Query with 3 matching items out of 4 (Apple, Sun, Tree + Car)
        let query = ["Apple", "Sun", "Tree", "Car"]
        let match = FastItemMatcher.findBestMatch(queryObjects: query, existingItems: items)

        XCTAssertTrue(match.isMatchFound)
        XCTAssertEqual(match.matchedItemLabel, "Card 1")
        XCTAssertEqual(match.topMatchingObjects.count, 2)
        XCTAssertTrue(match.topMatchingObjects.contains("Apple") || match.topMatchingObjects.contains("Sun") || match.topMatchingObjects.contains("Tree"))
    }

    func testNoMatchBelowThreshold() {
        let items: [SavedCardItem] = [
            SavedCardItem(label: "Card 1", detectedObjects: ["Apple", "Sun", "Tree", "Heart"]),
            SavedCardItem(label: "Card 2", detectedObjects: ["Ghost", "Moon", "Cat", "Snowman"])
        ]

        // Query only shares 1 object with Card 1 (Apple), but 4 other new objects -> Jaccard = 1/8 = 12.5%
        let query = ["Apple", "Dragon", "Spider", "Lightning", "Clock"]
        let match = FastItemMatcher.findBestMatch(queryObjects: query, existingItems: items, matchThreshold: 0.60)

        XCTAssertFalse(match.isMatchFound)
    }

    func testEmptyItemsOrEmptyQuery() {
        let matchEmptyItems = FastItemMatcher.findBestMatch(queryObjects: ["Apple"], existingItems: [])
        XCTAssertFalse(matchEmptyItems.isMatchFound)

        let matchEmptyQuery = FastItemMatcher.findBestMatch(queryObjects: [], existingItems: [SavedCardItem(label: "C1", detectedObjects: ["Apple"])])
        XCTAssertFalse(matchEmptyQuery.isMatchFound)
    }
}
