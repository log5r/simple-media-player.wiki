import Foundation

@MainActor final class MediaItem {
    let id: UUID
    let bookmarkData: Data
    let fileName: String
    init(_ input: EmbeddedMetadataEditabilityChecker.Input) {
        id = input.id
        bookmarkData = input.bookmarkData
        fileName = input.fileName
    }
}

nonisolated final class ProbeMetrics: @unchecked Sendable {
    struct Counts: Codable {
        var bookmarkResolutionCalls = 0
        var metadataProbeCalls = 0
        var mainThreadBookmarkResolutionCalls = 0
        var mainThreadMetadataProbeCalls = 0
    }
    private let lock = NSLock()
    private var counts = Counts()
    let latencySeconds: Double
    init(latencySeconds: Double) { self.latencySeconds = latencySeconds }
    func recordResolution() {
        lock.lock()
        counts.bookmarkResolutionCalls += 1
        if Thread.isMainThread { counts.mainThreadBookmarkResolutionCalls += 1 }
        lock.unlock()
    }
    func recordProbe() {
        lock.lock()
        counts.metadataProbeCalls += 1
        if Thread.isMainThread { counts.mainThreadMetadataProbeCalls += 1 }
        lock.unlock()
        if latencySeconds > 0 { Thread.sleep(forTimeInterval: latencySeconds) }
    }
    func snapshot() -> Counts {
        lock.lock()
        defer { lock.unlock() }
        return counts
    }
}

@MainActor final class Heartbeat {
    private var task: Task<Void, Never>?
    private(set) var maxDelayMs: Double = 0
    private(set) var sampleCount = 0
    func start() {
        task = Task { @MainActor in
            var previous = DispatchTime.now().uptimeNanoseconds
            while Task.isCancelled == false {
                do { try await Task.sleep(nanoseconds: 1_000_000) } catch { return }
                let now = DispatchTime.now().uptimeNanoseconds
                maxDelayMs = max(maxDelayMs, Double(now - previous) / 1_000_000 - 1)
                sampleCount += 1
                previous = now
            }
        }
    }
    func reset() { maxDelayMs = 0; sampleCount = 0 }
    func stop() { task?.cancel(); task = nil }
}

struct Result: Codable {
    let scenario: String
    let iteration: Int
    let path: String
    let selectedFileCount: Int
    let editableFileCount: Int
    let totalDurationMs: Double
    let mainActorSnapshotDurationMs: Double?
    let mainActorHeartbeatMaxDelayMs: Double
    let mainActorHeartbeatSamples: Int
    let counts: ProbeMetrics.Counts
}

@main struct Benchmark {
    static let extensions = ["flac", "wav", "ogg", "opus"]
    nonisolated static func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
    nonisolated static func milliseconds(_ start: UInt64) -> Double { Double(now() - start) / 1_000_000 }

    nonisolated static func prepare(repo: URL, directory: URL) throws -> [EmbeddedMetadataEditabilityChecker.Input] {
        let manager = FileManager.default
        if manager.fileExists(atPath: directory.path) { try manager.removeItem(at: directory) }
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        var inputs: [EmbeddedMetadataEditabilityChecker.Input] = []
        var inodes: Set<UInt64> = []
        for index in 0..<3_000 {
            let ext = extensions[index % extensions.count]
            let url = directory.appendingPathComponent(String(format: "track-%04d.%@", index, ext))
            let source = repo.appendingPathComponent("SimpleMediaPlayerTests/Fixtures/tag-test.\(ext)")
            try manager.copyItem(at: source, to: url)
            let attributes = try manager.attributesOfItem(atPath: url.path)
            guard let number = attributes[.systemFileNumber] as? NSNumber else { fatalError("Missing inode") }
            inodes.insert(number.uint64Value)
            let bookmark = try url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
            let resolved = EmbeddedMetadataEditabilityChecker.resolve(bookmark, directory.appendingPathComponent("missing"))
            guard resolved.resolvingSymlinksInPath() == url.resolvingSymlinksInPath(), EmbeddedMetadataEditabilityChecker.canWrite(resolved) else { fatalError("Invalid fixture: \(url.path) => \(resolved.path)") }
            inputs.append(.init(id: UUID(), bookmarkData: bookmark, fileName: url.lastPathComponent))
        }
        precondition(inodes.count == inputs.count, "Each copied fixture must have a distinct filesystem inode")
        return inputs
    }

    @MainActor static func measure(
        path: String, scenario: String, iteration: Int, latencySeconds: Double,
        items: [MediaItem], directory: URL
    ) async throws -> Result {
        let metrics = ProbeMetrics(latencySeconds: latencySeconds)
        let heartbeat = Heartbeat()
        heartbeat.start()
        try await Task.sleep(nanoseconds: 20_000_000)
        heartbeat.reset()
        let start = now()
        let editable: Set<UUID>
        var snapshotDuration: Double?
        if path == "before" {
            let service = OldLibraryService(directory: directory)
            // The baseline bulk-sheet Set/filter/map expression; added counters only.
            editable = Set(items.filter {
                metrics.recordResolution()
                metrics.recordProbe()
                return service.canEditEmbeddedMetadata(for: $0)
            }.map(\.id))
        } else {
            let snapshotStart = now()
            let inputs = items.map {
                EmbeddedMetadataEditabilityChecker.Input(id: $0.id, bookmarkData: $0.bookmarkData, fileName: $0.fileName)
            }
            snapshotDuration = milliseconds(snapshotStart)
            let checker = EmbeddedMetadataEditabilityChecker(
                resolve: { data, fallback in
                    metrics.recordResolution()
                    return EmbeddedMetadataEditabilityChecker.resolve(data, fallback)
                },
                canWrite: { url in
                    metrics.recordProbe()
                    return EmbeddedMetadataEditabilityChecker.canWrite(url)
                }
            )
            editable = try await checker.editableIDs(for: inputs) { directory }
        }
        let duration = milliseconds(start)
        // Let the heartbeat awaiting the main actor record any baseline stall.
        try await Task.sleep(nanoseconds: 20_000_000)
        heartbeat.stop()
        let counts = metrics.snapshot()
        precondition(editable.count == items.count)
        precondition(counts.bookmarkResolutionCalls == items.count)
        precondition(counts.metadataProbeCalls == items.count)
        precondition(counts.mainThreadBookmarkResolutionCalls == (path == "before" ? items.count : 0))
        precondition(counts.mainThreadMetadataProbeCalls == (path == "before" ? items.count : 0))
        return Result(
            scenario: scenario, iteration: iteration, path: path, selectedFileCount: items.count,
            editableFileCount: editable.count, totalDurationMs: duration, mainActorSnapshotDurationMs: snapshotDuration,
            mainActorHeartbeatMaxDelayMs: heartbeat.maxDelayMs, mainActorHeartbeatSamples: heartbeat.sampleCount,
            counts: counts
        )
    }

    @MainActor static func main() async throws {
        guard CommandLine.arguments.count == 3 else { fatalError("Usage: benchmark REPO OUTPUT_DIRECTORY") }
        let repo = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let directory = output.appendingPathComponent("media", isDirectory: true)
        let inputs = try await Task.detached(priority: .utility) { try prepare(repo: repo, directory: directory) }.value
        let items = inputs.map(MediaItem.init)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var results: [Result] = []
        for (scenario, latency) in [("warm-local-files", 0.0), ("injected-1ms-per-probe", 0.001)] {
            for iteration in 1...3 {
                // Reverse the order each iteration to avoid always favoring the same path.
                let paths = iteration % 2 == 0 ? ["after", "before"] : ["before", "after"]
                for path in paths {
                    let result = try await measure(path: path, scenario: scenario, iteration: iteration,
                                                   latencySeconds: latency, items: items, directory: directory)
                    results.append(result)
                    print(String(decoding: try encoder.encode(result), as: UTF8.self))
                }
            }
        }
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(results).write(to: output.appendingPathComponent("results.json"))
    }
}
