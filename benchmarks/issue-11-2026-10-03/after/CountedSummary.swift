import Foundation

enum CountedSummary {
    static var comparisonCount = 0

    private static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        comparisonCount += 1
        return lhs.localizedStandardCompare(rhs)
    }

    static func countedSummary(in items: [MediaItem]) -> String {
        comparisonCount = 0
        guard let firstArtist = items.first?.displayArtist else { return L10n.string("Various Artists") }
        for item in items.dropFirst() where compare(firstArtist, item.displayArtist) != .orderedSame {
            return L10n.string("Various Artists")
        }
        return firstArtist
    }

}
