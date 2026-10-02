import Foundation
import SwiftData

@Model
final class MediaItem {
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
    var artworkData: Data?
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
        self.artworkData = artworkData
        self.addedAt = addedAt
        self.fileName = fileName
        self.importFingerprint = importFingerprint
    }
}

@Model
final class Playlist {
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
final class PlaylistEntry {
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

import Darwin

@main
struct Probe {
    @MainActor static func main() throws {
        let args = CommandLine.arguments
        let mode = args[1]
        let target = URL(fileURLWithPath: args[2])
        let schema = Schema([MediaItem.self, Playlist.self, PlaylistEntry.self])
        let configuration = ModelConfiguration(schema: schema, url: target)
        let container = try ModelContainer(for: schema, configurations: configuration)
        let context = container.mainContext
        context.autosaveEnabled = false
        let start = Date()
        if mode == "create" {
            let bytes = Int(args[3])!
            for index in 0..<3000 {
                var artwork = Data(repeating: 42, count: bytes)
                if bytes > 0 { artwork[0] = UInt8(index % 255) }
                context.insert(MediaItem(title: "Track \(index)", duration: 240, isVideo: false,
                    bookmarkData: Data(), artworkData: bytes > 0 ? artwork : nil, fileName: "\(index).mp3"))
            }
            try context.save()
            print("create elapsed", Date().timeIntervalSince(start))
        } else {
            let items = try context.fetch(FetchDescriptor<MediaItem>())
            let fetchElapsed = Date().timeIntervalSince(start)
            let titleBytes = items.reduce(0) { $0 + $1.title.utf8.count }
            print("fetch elapsed", fetchElapsed, "total elapsed", Date().timeIntervalSince(start), "items", items.count, "titleBytes", titleBytes)
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            print("max RSS bytes", usage.ru_maxrss)
        }
    }
}
