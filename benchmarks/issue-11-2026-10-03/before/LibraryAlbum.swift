import Foundation

struct LibraryAlbum: Identifiable {
    let id: String
    let title: String
    let artist: String
    let artworkID: UUID?
    let metadataSummary: String
    let tracks: [MediaItem]

    static func grouped(_ items: [MediaItem]) -> [LibraryAlbum] {
        Dictionary(grouping: items, by: \.displayAlbum)
            .map { title, albumItems in
                let tracks = albumItems.sorted(by: trackComesBefore)
                let firstTrack = tracks[0]
                let artist = firstNonBlankAlbumArtist(in: tracks) ?? summarizedArtist(in: tracks)
                let metadataSummary = [firstTrack.year, firstTrack.genre]
                    .compactMap(normalized)
                    .joined(separator: " • ")

                return LibraryAlbum(
                    id: title,
                    title: title,
                    artist: artist,
                    artworkID: tracks.lazy.compactMap(\.artworkID).first,
                    metadataSummary: metadataSummary,
                    tracks: tracks
                )
            }
            .sorted { lhs, rhs in
                lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
    }

    private static func firstNonBlankAlbumArtist(in items: [MediaItem]) -> String? {
        items.lazy.compactMap { normalized($0.albumArtist) }.first
    }

    static func summarizedArtist(in items: [MediaItem]) -> String {
        let artists = items.map(\.displayArtist).reduce(into: [String]()) { result, artist in
            if result.contains(where: { $0.localizedStandardCompare(artist) == .orderedSame }) == false {
                result.append(artist)
            }
        }

        if artists.count == 1 {
            return artists[0]
        }
        return L10n.string("Various Artists")
    }

    private static func trackComesBefore(_ lhs: MediaItem, _ rhs: MediaItem) -> Bool {
        let lhsKey = (metadataNumber(lhs.discNumber), metadataNumber(lhs.trackNumber))
        let rhsKey = (metadataNumber(rhs.discNumber), metadataNumber(rhs.trackNumber))

        if lhsKey.0 != rhsKey.0 { return lhsKey.0 < rhsKey.0 }
        if lhsKey.1 != rhsKey.1 { return lhsKey.1 < rhsKey.1 }

        let titleComparison = lhs.title.localizedStandardCompare(rhs.title)
        if titleComparison != .orderedSame { return titleComparison == .orderedAscending }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    private static func metadataNumber(_ value: String?) -> Int {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let prefix = trimmed.prefix { $0.isNumber }
        return Int(prefix) ?? .max
    }

    private static func normalized(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}
