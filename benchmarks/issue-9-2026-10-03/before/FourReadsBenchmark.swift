import Foundation
import SwiftData

@main struct Benchmark {
    @MainActor static func main() throws {
        print("SwiftData in-memory, exact MediaItem / LibrarySearchFilter / LibrarySortField source, optimized; milliseconds per four filteredItems reads (desktop body)")
        let schema = Schema([MediaItem.self, Playlist.self, PlaylistEntry.self])
        for n in [3000] {
            let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
            let context = container.mainContext
            context.autosaveEnabled = false
            for i in 0..<n {
                let key = (i * 7919) % n
                let item = MediaItem(title: "Track \(key) — 夜の音楽", artist: "Artist \(key % 100)", album: "Album \(key % 250)", genre: "Genre \(key % 10)", albumArtist: "Artist \(key % 100)", composer: "Composer \(key % 50)", duration: Double(100 + key % 300), isVideo: false, bookmarkData: Data(), addedAt: Date(timeIntervalSince1970: Double(i)), fileName: "track-\(key).flac")
                context.insert(item)
            }
            try context.save()
            let items = try context.fetch(FetchDescriptor<MediaItem>(sortBy: [SortDescriptor(\.addedAt)]))
            for (name, field, query) in [("empty/dateAdded", LibrarySortField.dateAdded, ""), ("empty/title", .title, ""), ("empty/artist", .artist, ""), ("search-hit/title", .title, "Track"), ("search-miss/title", .title, "NoSuchToken") ] {
                let filter = LibrarySearchFilter()
                var timings = [Double]()
                var checksum = 0
                for _ in 0..<6 {
                    let start = ContinuousClock.now
                    let base = items.filter { !$0.isVideo }
                    let filtered = base.filter { filter.matches($0, searchText: query) }
                    let sorted = field.sorted(filtered, direction: .ascending)
                    checksum += sorted.count
                    for _ in 0..<3 {
                        let repeatedBase = items.filter { !$0.isVideo }
                        let repeatedFiltered = repeatedBase.filter { filter.matches($0, searchText: query) }
                        checksum += field.sorted(repeatedFiltered, direction: .ascending).count
                    }
                    let elapsed = start.duration(to: .now).components
                    timings.append(Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15)
                }
                let warm = timings.dropFirst().sorted()
                print("n=\(n) \(name): first=\(String(format: "%.2f", timings[0])) warmMedian=\(String(format: "%.2f", warm[warm.count / 2])) checksum=\(checksum)")
            }
        }
    }
}
