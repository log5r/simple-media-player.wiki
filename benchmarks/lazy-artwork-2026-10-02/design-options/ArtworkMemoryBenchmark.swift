import Foundation
import SwiftData
import Darwin

@Model final class InlineTrack {
    var id: UUID
    var title: String
    var artwork: Data?
    init(title: String, artwork: Data?) { id = UUID(); self.title = title; self.artwork = artwork }
}

@Model final class ExternalTrack {
    var id: UUID
    var title: String
    @Attribute(.externalStorage) var artwork: Data?
    init(title: String, artwork: Data?) { id = UUID(); self.title = title; self.artwork = artwork }
}

@Model final class KeyTrack {
    var id: UUID
    var title: String
    var artworkID: UUID?
    init(title: String, artworkID: UUID?) { id = UUID(); self.title = title; self.artworkID = artworkID }
}

@Model final class KeyArtwork {
    var id: UUID
    var data: Data
    init(id: UUID, data: Data) { self.id = id; self.data = data }
}

@Model final class RelationshipTrack {
    var id: UUID
    var title: String
    var artworkID: UUID?
    @Relationship(deleteRule: .cascade) var artwork: RelationshipArtwork?
    init(title: String, artwork: RelationshipArtwork?) {
        id = UUID(); self.title = title; self.artworkID = artwork?.id; self.artwork = artwork
    }
}

@Model final class RelationshipArtwork {
    var id: UUID
    var data: Data
    init(id: UUID, data: Data) { self.id = id; self.data = data }
}

func memory() -> [String: UInt64] {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size)
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
        }
    }
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    return ["resident_bytes": result == KERN_SUCCESS ? UInt64(info.resident_size) : 0,
            "peak_resident_bytes": UInt64(usage.ru_maxrss)]
}

@main @MainActor struct Benchmark {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 4 else { fatalError("Usage: benchmark seed|fetch inline|external|key|relationship store_directory") }
        let operation = args[1]
        let mode = args[2]
        let directory = URL(fileURLWithPath: args[3], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let schema: Schema
        switch mode {
        case "inline": schema = Schema([InlineTrack.self])
        case "external": schema = Schema([ExternalTrack.self])
        case "key": schema = Schema([KeyTrack.self, KeyArtwork.self])
        case "relationship": schema = Schema([RelationshipTrack.self, RelationshipArtwork.self])
        default: fatalError("Unknown mode")
        }
        var checkpoints: [String: [String: UInt64]] = ["before_open": memory()]
        let config = ModelConfiguration(schema: schema, url: directory.appendingPathComponent("store.sqlite"))
        let container = try ModelContainer(for: schema, configurations: config)
        checkpoints["after_open"] = memory()
        if operation == "seed" {
            // Pseudorandom bytes avoid an unrealistically compressible all-zero image payload.
            var state: UInt64 = 0x1234_5678_9ABC_DEF0
            let bytes = (0..<(100 * 1024)).map { _ -> UInt8 in
                state ^= state << 13; state ^= state >> 7; state ^= state << 17
                return UInt8(truncatingIfNeeded: state)
            }
            let data = Data(bytes)
            for batch in 0..<30 {
                try autoreleasepool {
                    let context = ModelContext(container)
                    for index in (batch * 100)..<((batch + 1) * 100) {
                        let title = "Track \(index)"
                        switch mode {
                        case "inline": context.insert(InlineTrack(title: title, artwork: data))
                        case "external": context.insert(ExternalTrack(title: title, artwork: data))
                        case "key":
                            let id = UUID()
                            context.insert(KeyTrack(title: title, artworkID: id))
                            context.insert(KeyArtwork(id: id, data: data))
                        case "relationship":
                            context.insert(RelationshipTrack(title: title, artwork: RelationshipArtwork(id: UUID(), data: data)))
                        default: fatalError()
                        }
                    }
                    try context.save()
                }
            }
            print("seeded \(mode): 3000 tracks, 102400 bytes/artwork")
            return
        }
        guard operation == "fetch" else { fatalError("Unknown operation") }
        let context = ModelContext(container)
        let started = ContinuousClock.now
        let titles: [String]
        switch mode {
        case "inline":
            let rows = try context.fetch(FetchDescriptor<InlineTrack>(sortBy: [SortDescriptor(\.title)]))
            checkpoints["after_fetch"] = memory()
            titles = rows.map(\.title)
            checkpoints["after_titles"] = memory()
            withExtendedLifetime(rows) {}
        case "external":
            let rows = try context.fetch(FetchDescriptor<ExternalTrack>(sortBy: [SortDescriptor(\.title)]))
            checkpoints["after_fetch"] = memory()
            titles = rows.map(\.title)
            checkpoints["after_titles"] = memory()
            withExtendedLifetime(rows) {}
        case "key":
            let rows = try context.fetch(FetchDescriptor<KeyTrack>(sortBy: [SortDescriptor(\.title)]))
            checkpoints["after_fetch"] = memory()
            titles = rows.map(\.title)
            checkpoints["after_titles"] = memory()
            withExtendedLifetime(rows) {}
        case "relationship":
            let rows = try context.fetch(FetchDescriptor<RelationshipTrack>(sortBy: [SortDescriptor(\.title)]))
            checkpoints["after_fetch"] = memory()
            titles = rows.map(\.title)
            checkpoints["after_titles"] = memory()
            withExtendedLifetime(rows) {}
        default: fatalError()
        }
        let result: [String: Any] = ["mode": mode, "count": titles.count,
            "title_checksum": titles.reduce(0) { $0 + $1.utf8.count },
            "elapsed": String(describing: started.duration(to: .now)), "checkpoints": checkpoints]
        let encoded = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
        print(String(decoding: encoded, as: UTF8.self))
    }
}
