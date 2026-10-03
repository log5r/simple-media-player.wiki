import Foundation
import SwiftData

actor WorkerTimings {
    private var durations: [Double] = []
    func record(_ milliseconds: Double) { durations.append(milliseconds) }
    func latest() -> Double? { durations.last }
}

@main
struct ProjectionBenchmark {
    @MainActor static func main() async throws {
        let (container, items) = try makeFixture(count: 3000)
        let configurations: [(String, LibrarySortField, String)] = [
            ("empty/dateAdded", .dateAdded, ""), ("empty/title", .title, ""),
            ("empty/artist", .artist, ""), ("search-hit/title", .title, "Track")
        ]
        print("3000 records; exact current source; Swift6 MainActor default isolation -O; warm median of five after first")
        for (name, field, query) in configurations {
            var syncTimes: [Double] = []
            var totalTimes: [Double] = []
            var workerTimes: [Double] = []
            var publishTimes: [Double] = []
            var stableTimes: [Double] = []
            var sameSourceTimes: [Double] = []
            var lookupTimes: [Double] = []
            var repeatedReadTimes: [Double] = []
            var checksum = 0
            for _ in 0..<6 {
                let timings = WorkerTimings()
                let projection = LibraryListProjection(compute: { snapshot in
                    let start = ContinuousClock.now
                    let identifiers = snapshot.identifiers()
                    await timings.record(milliseconds(since: start))
                    return identifiers
                })
                let request = LibraryListRequest(section: .allSongs, searchText: query, sortField: field)
                PublicationTimings.reset()
                let start = ContinuousClock.now
                projection.update(items: items, playlist: nil, request: request)
                syncTimes.append(milliseconds(since: start))
                try await waitForCount(items.count, projection: projection)
                totalTimes.append(milliseconds(since: start))
                publishTimes.append(PublicationTimings.latest ?? -1)
                workerTimes.append(await timings.latest() ?? -1)
                let readStart = ContinuousClock.now
                for _ in 0..<1000 {
                    checksum += projection.items.count
                    checksum += projection.items.count
                    checksum += projection.selectedItem(id: items[1500].id) == nil ? 0 : 1
                    checksum += projection.items.count
                }
                repeatedReadTimes.append(milliseconds(since: readStart) / 1000)
                let lookupStart = ContinuousClock.now
                for item in items {
                    checksum += projection.selectedItem(id: item.id) == nil ? 0 : 1
                }
                lookupTimes.append(milliseconds(since: lookupStart) / Double(items.count))
                let unchangedStart = ContinuousClock.now
                for _ in 0..<1000 { projection.update(request: request) }
                stableTimes.append(milliseconds(since: unchangedStart) / 1000)
                let sameSourceStart = ContinuousClock.now
                for _ in 0..<1000 { projection.update(items: items, playlist: nil, request: request) }
                sameSourceTimes.append(milliseconds(since: sameSourceStart) / 1000)
                projection.cancel()
            }
            print("\(name): snapshotSync=\(format(median(Array(syncTimes.dropFirst()))))ms total=\(format(median(Array(totalTimes.dropFirst()))))ms mainPublish=\(format(median(Array(publishTimes.dropFirst()))))ms worker=\(format(median(Array(workerTimes.dropFirst()))))ms unchangedQuery=\(format(median(Array(stableTimes.dropFirst()))))ms unchangedSource=\(format(median(Array(sameSourceTimes.dropFirst()))))ms lookup=\(format(median(Array(lookupTimes.dropFirst()))))ms fourCachedReads=\(format(median(Array(repeatedReadTimes.dropFirst()))))ms checksum=\(checksum)")
        }
        for (name, field, query) in configurations + [("search-miss/title", .title, "NoSuchToken")] {
            var syncTimes: [Double] = []
            var totalTimes: [Double] = []
            var workerTimes: [Double] = []
            var publishTimes: [Double] = []
            for _ in 0..<6 {
                let timings = WorkerTimings()
                let projection = LibraryListProjection(compute: { snapshot in
                    let start = ContinuousClock.now
                    let identifiers = snapshot.identifiers()
                    await timings.record(milliseconds(since: start))
                    return identifiers
                })
                let seed = LibraryListRequest(section: .allSongs, searchText: "Artist 99", sortField: .duration)
                projection.update(items: items, playlist: nil, request: seed)
                try await waitForCount(30, projection: projection)
                let request = LibraryListRequest(section: .allSongs, searchText: query, sortField: field)
                let expectedCount = query == "NoSuchToken" ? 0 : items.count
                PublicationTimings.reset()
                let start = ContinuousClock.now
                projection.update(request: request)
                syncTimes.append(milliseconds(since: start))
                try await waitForCount(expectedCount, projection: projection)
                totalTimes.append(milliseconds(since: start))
                publishTimes.append(PublicationTimings.latest ?? -1)
                workerTimes.append(await timings.latest() ?? -1)
                projection.cancel()
            }
            print("queryChange \(name): mainSync=\(format(median(Array(syncTimes.dropFirst()))))ms total=\(format(median(Array(totalTimes.dropFirst()))))ms mainPublish=\(format(median(Array(publishTimes.dropFirst()))))ms worker=\(format(median(Array(workerTimes.dropFirst()))))ms")
        }
        withExtendedLifetime(container) {}
    }

    @MainActor private static func waitForCount(_ count: Int, projection: LibraryListProjection) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while projection.items.count != count {
            guard ContinuousClock.now < deadline else { throw BenchmarkFailure.timeout }
            await Task.yield()
        }
    }

    nonisolated private static func format(_ value: Double) -> String {
        String(format: "%.5f", value)
    }
}

nonisolated enum BenchmarkFailure: Error { case timeout }
