import Foundation

public struct PairwiseValidator {
    public static func validate(items: [SavedCardItem]) -> ValidationReport {
        let startTime = Date()
        let count = items.count

        guard count >= 2 else {
            AppLogger.shared.log(.validator, "Cannot run pairwise validation; need at least 2 items (currently have \(count)).")
            return ValidationReport(totalItems: count, totalPairs: 0, validPairs: [], invalidPairs: [])
        }

        let totalPairs = (count * (count - 1)) / 2
        AppLogger.shared.log(.validator, "=== Starting Pairwise Validation ===")
        AppLogger.shared.log(.validator, "Total items: \(count), Total combinations to check: \(totalPairs)")

        var validPairs: [PairMatch] = []
        var invalidPairs: [PairMatch] = []

        for i in 0..<count {
            for j in (i + 1)..<count {
                let itemA = items[i]
                let itemB = items[j]

                let setA = Set(itemA.detectedObjects.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
                let setB = Set(itemB.detectedObjects.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })

                let commonLower = setA.intersection(setB)

                // Retrieve original casing for display
                let commonOriginal = itemA.detectedObjects.filter { obj in
                    commonLower.contains(obj.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
                }

                let match = PairMatch(
                    firstItemId: itemA.id,
                    firstItemLabel: itemA.label,
                    secondItemId: itemB.id,
                    secondItemLabel: itemB.label,
                    commonObjects: commonOriginal
                )

                if match.hasCommonObject {
                    validPairs.append(match)
                    AppLogger.shared.log(.validator, "✓ [VALID] '\(itemA.label)' & '\(itemB.label)': \(commonOriginal.count) common object(s) -> [\(commonOriginal.joined(separator: ", "))]")
                } else {
                    invalidPairs.append(match)
                    AppLogger.shared.log(.validator, "✗ [INVALID] '\(itemA.label)' & '\(itemB.label)': 0 COMMON OBJECTS FOUND!")
                }
            }
        }

        let duration = Date().timeIntervalSince(startTime)
        let isSetValid = invalidPairs.isEmpty

        AppLogger.shared.log(
            .validator,
            "=== Validation Summary ===\n" +
            "Result: \(isSetValid ? "PASS (All pairs share common object)" : "FAIL (\(invalidPairs.count) invalid pair(s) detected)")\n" +
            "Valid pairs: \(validPairs.count)/\(totalPairs)\n" +
            "Invalid pairs: \(invalidPairs.count)/\(totalPairs)\n" +
            "Elapsed time: \(String(format: "%.3f", duration * 1000))ms"
        )

        return ValidationReport(
            totalItems: count,
            totalPairs: totalPairs,
            validPairs: validPairs,
            invalidPairs: invalidPairs
        )
    }
}
