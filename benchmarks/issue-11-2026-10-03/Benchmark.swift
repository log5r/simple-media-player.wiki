import Foundation
import SwiftData

@main struct Benchmark {
    @MainActor static func main() throws {
        MainActor.assertIsolated()
        print("Actual LibraryAlbum + MediaItem + L10n; -O; Swift 6; default isolation MainActor")
        print("MainActor=true mainThread=\(Thread.isMainThread) locale=\(Locale.current.identifier)")
        print("One warm-up then three timed calls; median milliseconds. Setup/fetch/counting excluded.")
        let schema = Schema([MediaItem.self, MediaArtwork.self, Playlist.self, PlaylistEntry.self])
        let n = 3000
        for distinctArtists in [1, 100, 1000, 3000] {
            let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
            let container = try ModelContainer(for: schema, configurations: [configuration])
            let context = container.mainContext
            context.autosaveEnabled = false
            for i in 0..<n {
                let item = MediaItem(
                    title: "Track \(i)",
                    artist: "Artist \(i % distinctArtists)",
                    album: "Unknown Album",
                    albumArtist: nil,
                    duration: 180,
                    isVideo: false,
                    bookmarkData: Data(),
                    fileName: "track-\(i).flac"
                )
                context.insert(item)
            }
            try context.save()
            let items = try context.fetch(FetchDescriptor<MediaItem>()).sorted {
                $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
            let artist = CountedSummary.countedSummary(in: items)
            let comparisons = CountedSummary.comparisonCount
            var checksum = 0
            let summary = measure {
                checksum += LibraryAlbum.summarizedArtist(in: items).count
            }
            let grouped1 = measure {
                let albums = LibraryAlbum.grouped(items)
                checksum += albums[0].artist.count + albums[0].tracks.count
            }
            let grouped2 = measure {
                // AlbumBrowserView's grid and onChange both read its computed albums.
                let gridAlbums = LibraryAlbum.grouped(items)
                let changedIDs = LibraryAlbum.grouped(items).map(\.id)
                checksum += gridAlbums[0].tracks.count + changedIDs[0].count
            }
            print("n=\(n) distinctArtists=\(distinctArtists) comparisons=\(comparisons) artist=\(artist) checksum=\(checksum)")
            printSamples("summary", summary)
            printSamples("grouped1_mainActor", grouped1)
            printSamples("grouped2_mainActor", grouped2)
        }
    }

    @MainActor private static func measure(_ body: () -> Void) -> [Double] {
        var timings: [Double] = []
        for _ in 0..<4 {
            let start = ContinuousClock.now
            body()
            let elapsed = start.duration(to: .now).components
            timings.append(Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15)
        }
        return timings
    }

    @MainActor private static func printSamples(_ name: String, _ timings: [Double]) {
        let warm = timings.dropFirst().sorted()
        print("\(name) first_ms=\(String(format: "%.4f", timings[0])) warm_ms=\(timings.dropFirst().map { String(format: "%.4f", $0) }.joined(separator: ",")) median_ms=\(String(format: "%.4f", warm[warm.count / 2]))")
    }
}
