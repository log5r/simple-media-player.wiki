import Foundation

enum CountedSummary {
    static var comparisonCount = 0

    private static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        comparisonCount += 1
        return lhs.localizedStandardCompare(rhs)
    }

    static func countedSummary(in items: [MediaItem]) -> String {
        comparisonCount = 0
        let artists = items.map(\.displayArtist).reduce(into: [String]()) { result, artist in
            if result.contains(where: { compare($0, artist) == .orderedSame }) == false {
                result.append(artist)
            }
        }

        if artists.count == 1 {
            return artists[0]
        }
        return L10n.string("Various Artists")
    }

}
