import Foundation
import SwiftData

@Model
nonisolated final class MediaItem {
    var id: UUID
    var title: String
    var artist: String
    var album: String
    var genre: String?
    var year: String? = nil
    var trackNumber: String? = nil
    var comment: String? = nil
    var albumArtist: String? = nil
    var composer: String? = nil
    var discNumber: String? = nil
    var isCompilation: Bool = false
    var duration: TimeInterval
    var isVideo: Bool
    var lyricsRaw: String?
    var bookmarkData: Data
    var artworkID: UUID?
    @Relationship(deleteRule: .cascade)
    var artwork: MediaArtwork?
    // Retain the old column until its bytes have been moved to a separate entity.
    @Attribute(originalName: "artworkData")
    var legacyArtworkData: Data?
    var addedAt: Date
    var fileName: String
    // Keep the original import identity even when embedded metadata is edited later.
    var importFingerprint: String? = nil

    init(
        id: UUID = UUID(),
        title: String,
        artist: String = "Unknown Artist",
        album: String = "Unknown Album",
        genre: String? = nil,
        year: String? = nil,
        trackNumber: String? = nil,
        comment: String? = nil,
        albumArtist: String? = nil,
        composer: String? = nil,
        discNumber: String? = nil,
        isCompilation: Bool = false,
        duration: TimeInterval,
        isVideo: Bool,
        lyricsRaw: String? = nil,
        bookmarkData: Data,
        artworkData: Data? = nil,
        addedAt: Date = Date(),
        fileName: String,
        importFingerprint: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.genre = genre
        self.year = year
        self.trackNumber = trackNumber
        self.comment = comment
        self.albumArtist = albumArtist
        self.composer = composer
        self.discNumber = discNumber
        self.isCompilation = isCompilation
        self.duration = duration
        self.isVideo = isVideo
        self.lyricsRaw = lyricsRaw
        self.bookmarkData = bookmarkData
        let artwork = artworkData.map { MediaArtwork(data: $0) }
        self.artwork = artwork
        self.artworkID = artwork?.id
        self.legacyArtworkData = nil
        self.addedAt = addedAt
        self.fileName = fileName
        self.importFingerprint = importFingerprint
    }

    var hasArtwork: Bool { artworkID != nil }

    // Read only for compatibility with existing callers; list and playback UI use artworkID.
    var artworkData: Data? {
        get { artwork?.data ?? legacyArtworkData }
        set {
            let previousArtwork = artwork
            let replacement = newValue.map { MediaArtwork(data: $0) }
            if let replacement, let modelContext {
                modelContext.insert(replacement)
            }
            artwork = replacement
            artworkID = replacement?.id
            legacyArtworkData = nil
            if let previousArtwork, let modelContext {
                modelContext.delete(previousArtwork)
            }
        }
    }
}

@Model
nonisolated final class MediaArtwork {
    var id: UUID
    @Attribute(.externalStorage)
    var data: Data

    init(id: UUID = UUID(), data: Data) {
        self.id = id
        self.data = data
    }
}

@Model
nonisolated final class Playlist {
    var id: UUID
    var name: String
    var createdAt: Date
    @Relationship(deleteRule: .cascade, inverse: \PlaylistEntry.playlist)
    var entries: [PlaylistEntry]

    init(id: UUID = UUID(), name: String, createdAt: Date = Date(), entries: [PlaylistEntry] = []) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.entries = entries
    }
}

@Model
nonisolated final class PlaylistEntry {
    var id: UUID
    var sortIndex: Int
    var playlist: Playlist?
    var item: MediaItem?

    init(id: UUID = UUID(), sortIndex: Int, playlist: Playlist? = nil, item: MediaItem? = nil) {
        self.id = id
        self.sortIndex = sortIndex
        self.playlist = playlist
        self.item = item
    }
}

extension MediaItem {
    var displayContentType: String {
        let pathExtension = URL(fileURLWithPath: fileName).pathExtension
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return pathExtension.isEmpty ? "-" : pathExtension.uppercased()
    }

    var displayArtist: String {
        localizedMetadata(artist, fallbackKey: "Unknown Artist")
    }

    var displayAlbum: String {
        localizedMetadata(album, fallbackKey: "Unknown Album")
    }

    var displayGenre: String {
        localizedMetadata(genre ?? "", fallbackKey: "No Genre")
    }

    private func localizedMetadata(_ value: String, fallbackKey: String.LocalizationValue) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else {
            return L10n.string(fallbackKey)
        }

        switch trimmed {
        case "Unknown Artist":
            return L10n.string("Unknown Artist")
        case "Unknown Album":
            return L10n.string("Unknown Album")
        default:
            return trimmed
        }
    }
}

import Foundation

enum LibraryFilterMatchMode: String, CaseIterable, Identifiable {
    case all
    case any

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: L10n.string("All (AND)")
        case .any: L10n.string("Any (OR)")
        }
    }
}

struct LibrarySearchFilter: Equatable {
    var title = ""
    var album = ""
    var artist = ""
    var albumArtist = ""
    var composer = ""
    var genre = ""
    var matchMode: LibraryFilterMatchMode = .all

    var isActive: Bool {
        activeCriteria.isEmpty == false
    }

    var activeCriteriaCount: Int {
        activeCriteria.count
    }

    mutating func clear() {
        title = ""
        album = ""
        artist = ""
        albumArtist = ""
        composer = ""
        genre = ""
    }

    func matches(_ item: MediaItem, searchText: String = "") -> Bool {
        let searchQuery = normalized(searchText)
        if searchQuery.isEmpty == false {
            let searchableValues = [
                item.title,
                item.artist,
                item.album,
                item.albumArtist ?? "",
                item.composer ?? "",
                item.genre ?? ""
            ]
            guard searchableValues.contains(where: { contains(searchQuery, in: $0) }) else {
                return false
            }
        }

        let results = activeCriteria.map { criterion in
            contains(criterion.query, in: criterion.value(item))
        }

        guard results.isEmpty == false else { return true }
        switch matchMode {
        case .all:
            return results.allSatisfy { $0 }
        case .any:
            return results.contains(true)
        }
    }

    private var activeCriteria: [(query: String, value: (MediaItem) -> String)] {
        [
            (normalized(title), { $0.title }),
            (normalized(album), { $0.album }),
            (normalized(artist), { $0.artist }),
            (normalized(albumArtist), { $0.albumArtist ?? "" }),
            (normalized(composer), { $0.composer ?? "" }),
            (normalized(genre), { $0.genre ?? "" })
        ].filter { $0.query.isEmpty == false }
    }

    private func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func contains(_ query: String, in value: String) -> Bool {
        value.range(
            of: query,
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: .current
        ) != nil
    }
}

enum L10n {
    nonisolated static func string(_ key: String.LocalizationValue) -> String {
        String(localized: key)
    }

    nonisolated static func format(_ key: String.LocalizationValue, _ arguments: CVarArg...) -> String {
        String(format: String(localized: key), locale: .current, arguments: arguments)
    }
}

enum MediaListColumn { case index, artwork, title, artist, album, genre, duration, trackNumber, year, albumArtist, composer, discNumber, kind, contentType, dateAdded, fileName }

enum LibrarySortField: String, CaseIterable, Identifiable {
    case dateAdded
    case title
    case artist
    case album
    case genre
    case duration
    case trackNumber
    case year
    case albumArtist
    case composer
    case discNumber
    case kind
    case contentType
    case fileName

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dateAdded: L10n.string("Date Added")
        case .title: L10n.string("Title")
        case .artist: L10n.string("Artist")
        case .album: L10n.string("Album")
        case .genre: L10n.string("Genre")
        case .duration: L10n.string("Time")
        case .trackNumber: L10n.string("Track")
        case .year: L10n.string("Year")
        case .albumArtist: L10n.string("Album Artist")
        case .composer: L10n.string("Composer")
        case .discNumber: L10n.string("Disc")
        case .kind: L10n.string("Kind")
        case .contentType: L10n.string("Content Type")
        case .fileName: L10n.string("File Name")
        }
    }

    var icon: String {
        switch self {
        case .dateAdded: "calendar.badge.plus"
        case .title: "textformat"
        case .artist: "person"
        case .album: "opticaldisc"
        case .genre: "tag"
        case .duration: "clock"
        case .trackNumber: "list.number"
        case .year: "calendar"
        case .albumArtist: "person.2"
        case .composer: "pencil.and.list.clipboard"
        case .discNumber: "opticaldisc"
        case .kind: "waveform"
        case .contentType: "doc.richtext"
        case .fileName: "doc"
        }
    }

    init?(column: MediaListColumn) {
        switch column {
        case .title:
            self = .title
        case .artist:
            self = .artist
        case .album:
            self = .album
        case .genre:
            self = .genre
        case .duration:
            self = .duration
        case .trackNumber:
            self = .trackNumber
        case .year:
            self = .year
        case .albumArtist:
            self = .albumArtist
        case .composer:
            self = .composer
        case .discNumber:
            self = .discNumber
        case .kind:
            self = .kind
        case .contentType:
            self = .contentType
        case .dateAdded:
            self = .dateAdded
        case .fileName:
            self = .fileName
        case .index, .artwork:
            return nil
        }
    }

    func sorted(_ items: [MediaItem], direction: LibrarySortDirection) -> [MediaItem] {
        items.sorted { lhs, rhs in
            let comparison = compare(lhs, rhs)
            if comparison != .orderedSame {
                return direction == .ascending ? comparison == .orderedAscending : comparison == .orderedDescending
            }

            return fallbackCompare(lhs, rhs) == .orderedAscending
        }
    }

    private func compare(_ lhs: MediaItem, _ rhs: MediaItem) -> ComparisonResult {
        switch self {
        case .dateAdded:
            compare(lhs.addedAt, rhs.addedAt)
        case .title:
            compare(lhs.title, rhs.title)
        case .artist:
            compare(lhs.displayArtist, rhs.displayArtist)
        case .album:
            compare(lhs.displayAlbum, rhs.displayAlbum)
        case .genre:
            compare(lhs.displayGenre, rhs.displayGenre)
        case .duration:
            compare(lhs.duration, rhs.duration)
        case .trackNumber:
            compareNumberMetadata(lhs.trackNumber, rhs.trackNumber)
        case .year:
            compareNumberMetadata(lhs.year, rhs.year)
        case .albumArtist:
            compareMetadata(lhs.albumArtist, rhs.albumArtist)
        case .composer:
            compareMetadata(lhs.composer, rhs.composer)
        case .discNumber:
            compareNumberMetadata(lhs.discNumber, rhs.discNumber)
        case .kind:
            compare(
                lhs.isVideo ? L10n.string("Video") : L10n.string("Audio"),
                rhs.isVideo ? L10n.string("Video") : L10n.string("Audio")
            )
        case .contentType:
            compare(lhs.displayContentType, rhs.displayContentType)
        case .fileName:
            compare(lhs.fileName, rhs.fileName)
        }
    }

    private func fallbackCompare(_ lhs: MediaItem, _ rhs: MediaItem) -> ComparisonResult {
        for comparison in [
            compare(lhs.title, rhs.title),
            compare(lhs.displayArtist, rhs.displayArtist),
            compare(lhs.displayAlbum, rhs.displayAlbum),
            compare(lhs.fileName, rhs.fileName),
            compare(lhs.id.uuidString, rhs.id.uuidString)
        ] where comparison != .orderedSame {
            return comparison
        }

        return .orderedSame
    }

    private func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        lhs.localizedStandardCompare(rhs)
    }

    private func compare(_ lhs: TimeInterval, _ rhs: TimeInterval) -> ComparisonResult {
        if lhs < rhs { return .orderedAscending }
        if lhs > rhs { return .orderedDescending }
        return .orderedSame
    }

    private func compare(_ lhs: Date, _ rhs: Date) -> ComparisonResult {
        if lhs < rhs { return .orderedAscending }
        if lhs > rhs { return .orderedDescending }
        return .orderedSame
    }

    private func compareMetadata(_ lhs: String?, _ rhs: String?) -> ComparisonResult {
        compare(normalizedMetadata(lhs), normalizedMetadata(rhs))
    }

    private func compareNumberMetadata(_ lhs: String?, _ rhs: String?) -> ComparisonResult {
        let lhsNumber = leadingNumber(in: lhs)
        let rhsNumber = leadingNumber(in: rhs)

        switch (lhsNumber, rhsNumber) {
        case let (lhsNumber?, rhsNumber?) where lhsNumber != rhsNumber:
            return compare(TimeInterval(lhsNumber), TimeInterval(rhsNumber))
        case (_?, nil):
            return .orderedAscending
        case (nil, _?):
            return .orderedDescending
        default:
            return compareMetadata(lhs, rhs)
        }
    }

    private func normalizedMetadata(_ value: String?) -> String {
        value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func leadingNumber(in value: String?) -> Int? {
        let trimmed = normalizedMetadata(value)
        let prefix = trimmed.prefix { $0.isNumber }
        guard prefix.isEmpty == false else { return nil }
        return Int(prefix)
    }
}

enum LibrarySortDirection: String, CaseIterable, Identifiable {
    case ascending
    case descending

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ascending: L10n.string("Ascending")
        case .descending: L10n.string("Descending")
        }
    }

    var icon: String {
        switch self {
        case .ascending: "arrow.up"
        case .descending: "arrow.down"
        }
    }

    var sortOrder: SortOrder {
        switch self {
        case .ascending: .forward
        case .descending: .reverse
        }
    }

    init(sortOrder: SortOrder) {
        switch sortOrder {
        case .forward:
            self = .ascending
        case .reverse:
            self = .descending
        }
    }
}
