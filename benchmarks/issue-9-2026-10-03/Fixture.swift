import Foundation
import SwiftData

@MainActor
func makeFixture(count: Int) throws -> (ModelContainer, [MediaItem]) {
    let schema = Schema([MediaItem.self, Playlist.self, PlaylistEntry.self])
    let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
    let context = container.mainContext
    context.autosaveEnabled = false
    for index in 0..<count {
        let key = (index * 7919) % count
        context.insert(MediaItem(
            title: "Track \(key) — 夜の音楽", artist: "Artist \(key % 100)",
            album: "Album \(key % 250)", genre: "Genre \(key % 10)",
            albumArtist: "Artist \(key % 100)", composer: "Composer \(key % 50)",
            duration: Double(100 + key % 300), isVideo: false, bookmarkData: Data(),
            addedAt: Date(timeIntervalSince1970: Double(index)), fileName: "track-\(key).flac"
        ))
    }
    try context.save()
    return (container, try context.fetch(FetchDescriptor<MediaItem>(sortBy: [SortDescriptor(\.addedAt)])))
}

nonisolated func milliseconds(since start: ContinuousClock.Instant) -> Double {
    let elapsed = start.duration(to: .now).components
    return Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15
}

nonisolated func median(_ values: [Double]) -> Double {
    let ordered = values.sorted()
    return ordered[ordered.count / 2]
}
