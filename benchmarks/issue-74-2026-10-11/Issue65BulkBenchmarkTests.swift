import Foundation
import SwiftData
import Testing
@testable import SimpleMediaPlayer

/// Temporary benchmark for issue #65. Never committed.
@MainActor
struct Issue65BulkBenchmarkTests {
    static let root = URL(fileURLWithPath: "__ROOT__")
    static let version = "__VERSION__"
    #if DEBUG
    static let configuration = "Debug"
    #else
    static let configuration = "Release"
    #endif

    @Test func bulkCommentEdit500() async throws {
        try await run(variant: "tagged")
    }

    /// Items show `Unknown Artist` / `Unknown Album` without stored edits (as when the file lacks those tags).
    @Test func bulkCommentEdit500Placeholders() async throws {
        try await run(variant: "placeholders")
    }

    /// Simulates batched saves with the injected save hook: the store is saved on every `batch`-th item and once
    /// after the loop. Product code is unchanged; only the hook skips saves.
    @Test(arguments: [10, 50, 500])
    func bulkCommentEdit500Batched(batch: Int) async throws {
        try await run(variant: "batch\(batch)", batch: batch)
    }

    private func run(variant: String, batch: Int = 1) async throws {
        let fileManager = FileManager.default
        let songs = Self.root.appendingPathComponent("songs")
        let work = Self.root.appendingPathComponent("work-\(UUID().uuidString)")
        let media = work.appendingPathComponent("media")
        try fileManager.createDirectory(at: media, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: work) }
        let names = try fileManager.contentsOfDirectory(atPath: songs.path).filter { $0.hasPrefix("song") }.sorted()
        #expect(names.count == 500)
        for name in names {
            try fileManager.copyItem(at: songs.appendingPathComponent(name), to: media.appendingPathComponent(name))
        }

        let schema = Schema([MediaItem.self, Playlist.self, PlaylistEntry.self])
        let configuration = ModelConfiguration(
            schema: schema, url: work.appendingPathComponent("Library.store")
        )
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = container.mainContext
        var items: [MediaItem] = []
        for name in names {
            let index = Int(name.dropFirst(4).prefix(3))!
            let number = String(format: "%03d", index)
            let item = MediaItem(
                title: "Song \(number)",
                artist: variant == "placeholders" ? "Unknown Artist" : "Artist \(index % 20)",
                album: variant == "placeholders" ? "Unknown Album" : "Album \(index % 40)",
                comment: "Original comment \(number)",
                duration: 30, isVideo: false, bookmarkData: Data([0xFF]), fileName: name
            )
            context.insert(item)
            items.append(item)
        }
        try context.save()

        let counters = Issue65Counters()
        let service = LibraryService(mediaDirectoryURL: media, saveContext: { context in
            counters.saveCalls += 1
            guard counters.saveCalls % batch == 0 else { return }
            let start = ContinuousClock.now
            try context.save()
            counters.saveDurations.append(ContinuousClock.now - start)
            counters.saveCount += 1
        })
        let observer = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: context, queue: nil
        ) { _ in MainActor.assumeIsolated { counters.didSaveNotifications += 1 } }
        defer { NotificationCenter.default.removeObserver(observer) }

        let patch = MediaMetadataEditPatch(
            fields: [.comment],
            draft: MediaMetadataEditDraft(title: "", artist: "", album: "", genre: "",
                                          comment: "Changed by the bulk edit for issue 65")
        )
        Issue65Probe.reset()
        let start = ContinuousClock.now
        // Same call as BulkMetadataEditView.save(): a Task on the main actor with a progress closure.
        let task = Task {
            await service.updateEmbeddedMetadata(for: items, patch: patch, in: context) { _ in
                counters.progressReports += 1
            }
        }
        let result = await task.value
        if context.hasChanges {
            let saveStart = ContinuousClock.now
            try context.save()
            counters.saveDurations.append(ContinuousClock.now - saveStart)
            counters.saveCount += 1
        }
        let elapsed = ContinuousClock.now - start
        let probes = Issue65Probe.snapshot()

        #expect(result.updatedCount == 500)
        #expect(result.failedCount == 0)
        let failures = result.failures.map { "\($0.fileName): \($0.message)" }

        // Spot-check the written comments.
        var verified = 0
        for name in names {
            let url = media.appendingPathComponent(name)
            let comment: String?
            switch url.pathExtension {
            case "mp3": comment = try ID3TagWriter.readMetadata(from: url)?.comment
            case "m4a": comment = try MP4MetadataReader.read(from: url)?.values.comment
            default: comment = try FLACMetadataWriter.read(from: url).values.comment
            }
            if comment == "Changed by the bulk edit for issue 65" { verified += 1 }
        }
        #expect(verified == 500)
        let persisted = try ModelContext(container).fetch(FetchDescriptor<MediaItem>())
        let persistedChanged = persisted.filter { $0.comment == "Changed by the bulk edit for issue 65" }.count

        func seconds(_ duration: Duration) -> Double {
            Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        }
        let saveSeconds = counters.saveDurations.map(seconds)
        let sortedSaves = saveSeconds.sorted()
        let report: [String: Any] = [
            "version": Self.version,
            "configuration": Self.configuration,
            "variant": variant,
            "elapsedSeconds": seconds(elapsed),
            "updated": result.updatedCount,
            "failed": result.failedCount,
            "unprocessed": result.unprocessedCount,
            "failures": Array(failures.prefix(5)),
            "progressReports": counters.progressReports,
            "saveCount": counters.saveCount,
            "saveHookCalls": counters.saveCalls,
            "didSaveNotifications": counters.didSaveNotifications,
            "saveTotalSeconds": saveSeconds.reduce(0, +),
            "saveMedianSeconds": sortedSaves.isEmpty ? 0 : sortedSaves[sortedSaves.count / 2],
            "saveMaxSeconds": sortedSaves.last ?? 0,
            "verifiedFiles": verified,
            "persistedChanged": persistedChanged,
            "probes": probes
        ]
        let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        let stamp = Int(Date().timeIntervalSince1970)
        try data.write(to: Self.root.appendingPathComponent(
            "results/\(Self.version)-\(Self.configuration)-\(variant)-\(stamp).json"
        ))
        print(String(decoding: data, as: UTF8.self))
    }
}

@MainActor
final class Issue65Counters {
    var saveCount = 0
    var saveCalls = 0
    var saveDurations: [Duration] = []
    var didSaveNotifications = 0
    var progressReports = 0
}
