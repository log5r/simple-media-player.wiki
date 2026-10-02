import Foundation
import SwiftData

enum AlbumBenchmark {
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

}

@main struct Benchmark {
    @MainActor static func main() throws {
        print("Exact LibraryAlbum.summarizedArtist algorithm, optimized, in-memory SwiftData; milliseconds")
        let schema = Schema([MediaItem.self, Playlist.self, PlaylistEntry.self])
        let n = 3000
        for distinctArtists in [1, 100, 1000, 3000] {
            let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
            let context = container.mainContext
            context.autosaveEnabled = false
            for i in 0..<n {
                let item = MediaItem(title: "Track \(i)", artist: "Artist \(i % distinctArtists)", duration: 180, isVideo: false, bookmarkData: Data(), fileName: "track-\(i).flac")
                context.insert(item)
            }
            try context.save()
            let items = try context.fetch(FetchDescriptor<MediaItem>())
            var timings = [Double]()
            var checksum = 0
            for _ in 0..<4 {
                let start = ContinuousClock.now
                let artist = AlbumBenchmark.summarizedArtist(in: items)
                checksum += artist.count
                let elapsed = start.duration(to: .now).components
                timings.append(Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15)
            }
            let warm = timings.dropFirst().sorted()
            print("n=\(n) distinctArtists=\(distinctArtists): first=\(String(format: "%.2f", timings[0])) warmMedian=\(String(format: "%.2f", warm[warm.count / 2])) checksum=\(checksum)")
        }
    }
}
