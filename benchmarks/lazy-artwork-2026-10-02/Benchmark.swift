import CoreGraphics
import Darwin
import Foundation
import ImageIO
import SwiftData

func currentMemory() -> [String: UInt64] {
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

func randomData(count: Int) -> Data {
    var state: UInt64 = 0x1234_5678_9ABC_DEF0
    return Data((0..<count).map { _ -> UInt8 in
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return UInt8(truncatingIfNeeded: state)
    })
}

func jpegData() throws -> Data {
    let bytes = randomData(count: 600 * 600 * 4)
    let provider = CGDataProvider(data: bytes as CFData)!
    let image = CGImage(width: 600, height: 600, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: 600 * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    let output = NSMutableData()
    let destination = CGImageDestinationCreateWithData(output, "public.jpeg" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.65] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return output as Data
}

@main @MainActor struct Benchmark {
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count >= 4 else { fatalError("Usage: benchmark seed|fetch|scroll|import store_dir random|jpeg [pixel_size]") }
        let operation = args[1]
        let directory = URL(fileURLWithPath: args[2], isDirectory: true)
        let format = args[3]
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #if AFTER
        let mode = "after"
        let schema = Schema([MediaItem.self, MediaArtwork.self, Playlist.self, PlaylistEntry.self])
        #else
        let mode = "before"
        let schema = Schema([MediaItem.self, Playlist.self, PlaylistEntry.self])
        #endif
        var checkpoints: [String: [String: UInt64]] = ["before_open": currentMemory()]
        let configuration = ModelConfiguration(schema: schema, url: directory.appendingPathComponent("store.sqlite"))
        let container = try ModelContainer(for: schema, configurations: configuration)
        checkpoints["after_open"] = currentMemory()
        if operation == "seed" {
            let data = try format == "jpeg" ? jpegData() : randomData(count: 100 * 1024)
            for batch in 0..<30 {
                try autoreleasepool {
                    let context = ModelContext(container)
                    context.autosaveEnabled = false
                    for index in (batch * 100)..<((batch + 1) * 100) {
                        context.insert(MediaItem(title: "Track \(index)", duration: 180, isVideo: false,
                            bookmarkData: Data(), artworkData: data, fileName: "track-\(index).mp3"))
                    }
                    try context.save()
                }
            }
            emit(["mode": mode, "operation": operation, "format": format, "count": 3000, "artwork_bytes": data.count])
            return
        }
        if operation == "import" {
            let context = container.mainContext
            context.autosaveEnabled = false
            var items: [MediaItem] = []
            for batch in 0..<30 {
                try autoreleasepool {
                    for index in (batch * 100)..<((batch + 1) * 100) {
                        // Independent Data allocations match separate files imported by the app.
                        let data = randomData(count: 100 * 1024)
                        let item = MediaItem(title: "Track \(index)", duration: 180, isVideo: false,
                            bookmarkData: Data(), artworkData: data, fileName: "track-\(index).mp3")
                        context.insert(item)
                        items.append(item)
                    }
                    try context.save()
                }
                if (batch + 1).isMultiple(of: 5) { checkpoints["after_import_\((batch + 1) * 100)"] = currentMemory() }
            }
            let checksum = items.reduce(0) { $0 + $1.title.utf8.count }
            #if AFTER
            let artworkCount = items.filter(\.hasArtwork).count
            let artworkKeyCount = items.compactMap(\.artworkID).count
            #else
            let artworkCount = -1
            let artworkKeyCount = -1
            #endif
            checkpoints["after_titles"] = currentMemory()
            emit(["mode": mode, "operation": operation, "count": items.count,
                "title_checksum": checksum, "artwork_presence_count": artworkCount,
                "artwork_key_count": artworkKeyCount, "checkpoints": checkpoints])
            withExtendedLifetime(items) {}
            return
        }
        let context = ModelContext(container)
        let started = ContinuousClock.now
        let items = try context.fetch(FetchDescriptor<MediaItem>(sortBy: [SortDescriptor(\.title)]))
        checkpoints["after_fetch"] = currentMemory()
        let checksum = items.reduce(0) { $0 + $1.title.utf8.count }
        #if AFTER
        let artworkCount = items.filter(\.hasArtwork).count
        let artworkIDs = items.compactMap(\.artworkID)
        let artworkKeyCount = artworkIDs.count
        #else
        let artworkCount = -1
        let artworkKeyCount = -1
        #endif
        checkpoints["after_titles_and_artwork_presence"] = currentMemory()
        if operation == "fetch" {
            emit(["mode": mode, "operation": operation, "format": format, "count": items.count,
                "title_checksum": checksum, "artwork_presence_count": artworkCount,
                "artwork_key_count": artworkKeyCount, "elapsed": String(describing: started.duration(to: .now)),
                "checkpoints": checkpoints])
            withExtendedLifetime(items) {}
            return
        }
        #if AFTER
        guard operation == "scroll" else { fatalError("Unknown operation") }
        let pixelSize = args.count > 4 ? Int(args[4])! : 60
        let loader = LibraryArtworkLoader()
        var decodedCount = 0
        var pixelChecksum = 0
        var cacheSnapshots: [[String: Int]] = []
        for (index, id) in artworkIDs.enumerated() {
            if let image = try await loader.image(for: id, in: container, maxPixelSize: pixelSize) {
                decodedCount += 1
                pixelChecksum += image.width * image.height
            }
            let cachedBytes = await loader.cachedByteCount
            precondition(cachedBytes <= 32 * 1024 * 1024, "Cache exceeded 32MiB")
            if (index + 1).isMultiple(of: 500) {
                checkpoints["after_scroll_\(index + 1)"] = currentMemory()
                cacheSnapshots.append(["decoded_count": decodedCount, "cached_bytes": cachedBytes,
                    "cached_image_count": await loader.cachedImageCount])
            }
        }
        emit(["mode": mode, "operation": operation, "format": format, "count": items.count,
            "pixel_size": pixelSize, "decoded_count": decodedCount, "pixel_checksum": pixelChecksum,
            "elapsed": String(describing: started.duration(to: .now)),
            "checkpoints": checkpoints, "cache_snapshots": cacheSnapshots])
        withExtendedLifetime(items) {}
        #else
        fatalError("scroll requires AFTER build")
        #endif
    }

    static func emit(_ value: [String: Any]) {
        let encoded = try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        print(String(decoding: encoded, as: UTF8.self))
    }
}
