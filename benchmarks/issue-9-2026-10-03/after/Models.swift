import SwiftUI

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

nonisolated enum LibraryFilterMatchMode: String, CaseIterable, Identifiable, Sendable {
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

nonisolated struct LibrarySearchFilter: Equatable, Sendable {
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

    func matches<Item: LibraryListItemValues>(_ item: Item, searchText: String = "") -> Bool {
        prepared(searchText: searchText).matches(item)
    }

    func prepared(searchText: String = "") -> Prepared {
        Prepared(searchQuery: normalized(searchText), criteria: activeCriteria, matchMode: matchMode)
    }

    nonisolated struct Prepared: Sendable {
        fileprivate let searchQuery: String
        fileprivate let criteria: [Criterion]
        fileprivate let matchMode: LibraryFilterMatchMode

        func matches<Item: LibraryListItemValues>(_ item: Item) -> Bool {
            if searchQuery.isEmpty == false {
                guard LibrarySearchFilter.contains(searchQuery, in: item.title)
                    || LibrarySearchFilter.contains(searchQuery, in: item.artist)
                    || LibrarySearchFilter.contains(searchQuery, in: item.album)
                    || LibrarySearchFilter.contains(searchQuery, in: item.albumArtist ?? "")
                    || LibrarySearchFilter.contains(searchQuery, in: item.composer ?? "")
                    || LibrarySearchFilter.contains(searchQuery, in: item.genre ?? "") else {
                    return false
                }
            }

            guard criteria.isEmpty == false else { return true }
            switch matchMode {
            case .all:
                return criteria.allSatisfy { LibrarySearchFilter.contains($0.query, in: $0.field.value(item)) }
            case .any:
                return criteria.contains { LibrarySearchFilter.contains($0.query, in: $0.field.value(item)) }
            }
        }
    }

    nonisolated fileprivate struct Criterion: Sendable {
        let query: String
        let field: Field
    }

    nonisolated fileprivate enum Field: Sendable {
        case title, album, artist, albumArtist, composer, genre

        func value<Item: LibraryListItemValues>(_ item: Item) -> String {
            switch self {
            case .title: item.title
            case .album: item.album
            case .artist: item.artist
            case .albumArtist: item.albumArtist ?? ""
            case .composer: item.composer ?? ""
            case .genre: item.genre ?? ""
            }
        }
    }

    private var activeCriteria: [Criterion] {
        [
            Criterion(query: normalized(title), field: .title),
            Criterion(query: normalized(album), field: .album),
            Criterion(query: normalized(artist), field: .artist),
            Criterion(query: normalized(albumArtist), field: .albumArtist),
            Criterion(query: normalized(composer), field: .composer),
            Criterion(query: normalized(genre), field: .genre)
        ].filter { $0.query.isEmpty == false }
    }

    private func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func contains(_ query: String, in value: String) -> Bool {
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

nonisolated enum LibrarySection: String, CaseIterable, Identifiable, Sendable {
    case allSongs
    case allVideos
    case albums
    case artists
    case genres

    var id: String { rawValue }

    var title: String {
        switch self {
        case .allSongs: L10n.string("All Songs")
        case .allVideos: L10n.string("All Videos")
        case .albums: L10n.string("Albums")
        case .artists: L10n.string("Artists")
        case .genres: L10n.string("Genres")
        }
    }

    var icon: String {
        switch self {
        case .allSongs: "music.note"
        case .allVideos: "film"
        case .albums: "opticaldisc"
        case .artists: "person"
        case .genres: "tag"
        }
    }
}

enum SidebarSelection: Hashable {
    case library(LibrarySection)
    case playlist(UUID)
}

nonisolated enum LibrarySortField: String, CaseIterable, Identifiable, Sendable {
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

    func sorted<Item: LibraryListItemValues>(_ items: [Item], direction: LibrarySortDirection) -> [Item] {
        items.sorted { lhs, rhs in
            isOrderedBefore(lhs, rhs, direction: direction)
        }
    }

    func sorted<Item: LibraryListItemValues>(
        _ items: [Item],
        direction: LibrarySortDirection,
        cancellationCheck: () -> Bool
    ) throws -> [Item] {
        if cancellationCheck() { throw CancellationError() }
        var comparisonsUntilCancellationCheck = 128
        let sorted = try items.sorted { lhs, rhs in
            comparisonsUntilCancellationCheck -= 1
            if comparisonsUntilCancellationCheck == 0 {
                if cancellationCheck() { throw CancellationError() }
                comparisonsUntilCancellationCheck = 128
            }
            return isOrderedBefore(lhs, rhs, direction: direction)
        }
        if cancellationCheck() { throw CancellationError() }
        return sorted
    }

    private func isOrderedBefore<Item: LibraryListItemValues>(
        _ lhs: Item, _ rhs: Item, direction: LibrarySortDirection
    ) -> Bool {
        let comparison = compare(lhs, rhs)
        if comparison != .orderedSame {
            return direction == .ascending ? comparison == .orderedAscending : comparison == .orderedDescending
        }
        return fallbackCompare(lhs, rhs) == .orderedAscending
    }

    private func compare<Item: LibraryListItemValues>(_ lhs: Item, _ rhs: Item) -> ComparisonResult {
        switch self {
        case .dateAdded:
            compare(lhs.addedAt, rhs.addedAt)
        case .duration:
            compare(lhs.duration, rhs.duration)
        case .title, .artist, .album, .genre, .albumArtist, .composer, .contentType, .fileName:
            compare(stringValue(in: lhs), stringValue(in: rhs))
        case .trackNumber, .year, .discNumber:
            compareNumberMetadata(numberMetadata(in: lhs), numberMetadata(in: rhs))
        case .kind:
            compare(
                lhs.isVideo ? L10n.string("Video") : L10n.string("Audio"),
                rhs.isVideo ? L10n.string("Video") : L10n.string("Audio")
            )
        }
    }

    private func stringValue<Item: LibraryListItemValues>(in item: Item) -> String {
        switch self {
        case .title: item.title
        case .artist: item.displayArtist
        case .album: item.displayAlbum
        case .genre: item.displayGenre
        case .albumArtist: normalizedMetadata(item.albumArtist)
        case .composer: normalizedMetadata(item.composer)
        case .contentType: item.displayContentType
        case .fileName: item.fileName
        default: ""
        }
    }

    private func numberMetadata<Item: LibraryListItemValues>(in item: Item) -> String? {
        switch self {
        case .trackNumber: item.trackNumber
        case .year: item.year
        case .discNumber: item.discNumber
        default: nil
        }
    }

    private func fallbackCompare<Item: LibraryListItemValues>(_ lhs: Item, _ rhs: Item) -> ComparisonResult {
        let titleComparison = compare(lhs.title, rhs.title)
        if titleComparison != .orderedSame { return titleComparison }
        let artistComparison = compare(lhs.displayArtist, rhs.displayArtist)
        if artistComparison != .orderedSame { return artistComparison }
        let albumComparison = compare(lhs.displayAlbum, rhs.displayAlbum)
        if albumComparison != .orderedSame { return albumComparison }
        let fileNameComparison = compare(lhs.fileName, rhs.fileName)
        if fileNameComparison != .orderedSame { return fileNameComparison }
        return compare(lhs.id.uuidString, rhs.id.uuidString)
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

nonisolated enum LibrarySortDirection: String, CaseIterable, Identifiable, Sendable {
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

extension Playlist {
    var orderedEntries: [PlaylistEntry] {
        entries.sorted { lhs, rhs in
            if lhs.sortIndex == rhs.sortIndex {
                return lhs.id.uuidString < rhs.id.uuidString
            }
            return lhs.sortIndex < rhs.sortIndex
        }
    }

    var orderedItems: [MediaItem] {
        orderedEntries.compactMap(\.item)
    }

    func moveItems(fromOffsets source: IndexSet, toOffset destination: Int) {
        let existingEntries = orderedEntries
        // UI offsets exclude entries left behind by deleted media items.
        var itemEntries = existingEntries.filter { $0.item != nil }
        guard source.isEmpty == false,
              source.allSatisfy({ itemEntries.indices.contains($0) }),
              (0...itemEntries.count).contains(destination) else { return }
        itemEntries.move(fromOffsets: source, toOffset: destination)
        let missingEntries = existingEntries.filter { $0.item == nil }
        for (index, entry) in (itemEntries + missingEntries).enumerated() {
            entry.sortIndex = index
        }
    }

    func moveItem(_ item: MediaItem, by offset: Int) {
        let items = orderedItems
        guard offset != 0, let sourceIndex = items.firstIndex(where: { $0.id == item.id }) else { return }
        let destinationIndex = sourceIndex + offset
        guard items.indices.contains(destinationIndex) else { return }
        moveItems(
            fromOffsets: IndexSet(integer: sourceIndex),
            toOffset: destinationIndex + (offset > 0 ? 1 : 0)
        )
    }

    func contains(_ item: MediaItem) -> Bool {
        entries.contains { $0.item?.id == item.id }
    }
}

private extension View {
    @ViewBuilder
    func minFrame() -> some View {
        #if os(macOS)
        self.frame(minWidth: 900, minHeight: 430)
        #else
        self
        #endif
    }
}
