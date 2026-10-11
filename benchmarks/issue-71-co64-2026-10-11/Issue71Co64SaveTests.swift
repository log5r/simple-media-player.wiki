// swiftlint:disable function_body_length
import Darwin
import Foundation
import SwiftData
import Testing
@testable import SimpleMediaPlayer

@MainActor
struct Issue71Co64SaveTests {
    @Test func saveRealCo64ThroughLibrary() async throws {
        let root = URL(fileURLWithPath: "/private/tmp/smp-issues-71")
        let media = root.appendingPathComponent("media")
        let file = media.appendingPathComponent("saved-real-co64.m4v")
        let beforeMetadata = try MP4MetadataReader.read(from: file)
        let before = try #require(beforeMetadata).values
        #expect(before.title == "Original co64 fixture")
        let schema = Schema([MediaItem.self, Playlist.self, PlaylistEntry.self])
        let config = ModelConfiguration(schema: schema, url: root.appendingPathComponent("Save.store"))
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = container.mainContext
        let item = MediaItem(title: before.title ?? "", artist: before.artist ?? "", album: before.album ?? "",
                             comment: before.comment, duration: 192, isVideo: true,
                             bookmarkData: Data([0xff]), fileName: file.lastPathComponent)
        context.insert(item)
        try context.save()
        let service = LibraryService(mediaDirectoryURL: media)
        var draft = MediaMetadataEditDraft(item: item)
        draft.title = "Changed co64 title through LibraryService 2026-10-11"
        draft.textFields = [.title]
        let beforeStat = try FileManager.default.attributesOfItem(atPath: file.path)
        let beforeUsage = usage()
        let start = ContinuousClock.now
        try await service.updateEmbeddedMetadata(for: item, draft: draft, in: context)
        let elapsed = ContinuousClock.now - start
        let afterUsage = usage()
        let afterStat = try FileManager.default.attributesOfItem(atPath: file.path)
        let afterMetadata = try MP4MetadataReader.read(from: file)
        let after = try #require(afterMetadata).values
        #expect(after.title == draft.title)
        #expect(after.artist == before.artist)
        #expect(after.album == before.album)
        #expect(after.comment == before.comment)
        #expect(afterStat[.systemFileNumber] as? UInt64 == beforeStat[.systemFileNumber] as? UInt64)
        let persisted = try ModelContext(container).fetch(FetchDescriptor<MediaItem>())
        #expect(persisted.count == 1)
        #expect(persisted.first?.editedTitle == draft.title)
        let report: [String: Any] = [
            "entry": "LibraryService.updateEmbeddedMetadata(for:draft:in:)",
            "configuration": "Release", "oldTitle": before.title ?? "", "newTitle": after.title ?? "",
            "beforeInode": beforeStat[.systemFileNumber] as? UInt64 ?? 0,
            "afterInode": afterStat[.systemFileNumber] as? UInt64 ?? 0,
            "beforeSize": beforeStat[.size] as? UInt64 ?? 0,
            "afterSize": afterStat[.size] as? UInt64 ?? 0,
            "elapsedSeconds": Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18,
            "processDiskBytesWritten": afterUsage.ri_diskio_byteswritten - beforeUsage.ri_diskio_byteswritten,
            "processLogicalWrites": afterUsage.ri_logical_writes - beforeUsage.ri_logical_writes,
            "processDiskBytesRead": afterUsage.ri_diskio_bytesread - beforeUsage.ri_diskio_bytesread,
            "unchangedArtist": after.artist ?? "", "unchangedAlbum": after.album ?? "",
            "unchangedComment": after.comment ?? "", "persistedEditedTitle": persisted.first?.editedTitle ?? ""
        ]
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
            .write(to: root.appendingPathComponent("results/save-real-co64.json"))
        print("ISSUE71_CO64_SAVE " + String(describing: report))
    }

    private func usage() -> rusage_info_v4 {
        var value = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &value) { pointer in
            proc_pid_rusage(getpid(), RUSAGE_INFO_V4,
                UnsafeMutableRawPointer(pointer).assumingMemoryBound(to: rusage_info_t?.self))
        }
        precondition(result == 0)
        return value
    }
}
