import AVFoundation
import Foundation

nonisolated func writeAudio(to url: URL) throws {
    let format = AVAudioFormat(standardFormatWithSampleRate: 8_000, channels: 1)!
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512)!
    buffer.frameLength = buffer.frameCapacity
    buffer.floatChannelData![0].initialize(repeating: 0, count: Int(buffer.frameLength))
    let file = try AVAudioFile(forWriting: url, settings: format.settings)
    try file.write(from: buffer)
}

@main struct ReviewHarness {
    static func main() throws {
        #if ALIAS
        let baseDirectory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        #else
        let baseDirectory = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
        #endif
        let directory = baseDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let gapDirectory = directory.appendingPathComponent("gap")
        let orphanDirectory = directory.appendingPathComponent("orphan")
        for path in [gapDirectory, orphanDirectory] { try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true) }
        let firstURL = gapDirectory.appendingPathComponent("first.caf")
        let secondURL = gapDirectory.appendingPathComponent("second.caf")
        let cache = ExtendedAudioCache(maximumBytes: 1)
        #if AFTER
        let first = try cache.acquireReadableFile(at: firstURL, create: { temporary, _ in try writeAudio(to: temporary) }, isSourceCurrent: { true })
        defer { first.release() }
        guard FileManager.default.fileExists(atPath: first.url.path) else { throw CocoaError(.fileReadUnknown) }
        let second = try cache.acquireReadableFile(at: secondURL, create: { temporary, _ in try writeAudio(to: temporary) }, isSourceCurrent: { true })
        defer { second.release() }
        let opened = (try? AVAudioFile(forReading: first.url).length) == 512
        #else
        let first = try cache.readableURL(at: firstURL, create: { temporary, _ in try writeAudio(to: temporary) }, isSourceCurrent: { true })
        guard FileManager.default.fileExists(atPath: first.path) else { throw CocoaError(.fileReadUnknown) }
        _ = try cache.readableURL(at: secondURL, create: { temporary, _ in try writeAudio(to: temporary) }, isSourceCurrent: { true })
        let opened = (try? AVAudioFile(forReading: first).length) == 512
        #endif
        let cachedURL = orphanDirectory.appendingPathComponent("cached.caf")
        let orphanURL = orphanDirectory.appendingPathComponent(".abandoned.partial.caf")
        try writeAudio(to: cachedURL)
        try writeAudio(to: orphanURL)
        let cleanupCache = ExtendedAudioCache(maximumBytes: 1_000_000)
        #if AFTER
        let hit = try cleanupCache.acquireReadableFile(at: cachedURL, create: { _, _ in throw CocoaError(.fileReadUnknown) }, isSourceCurrent: { true })
        defer { hit.release() }
        #else
        _ = try cleanupCache.readableURL(at: cachedURL, create: { _, _ in throw CocoaError(.fileReadUnknown) }, isSourceCurrent: { true })
        #endif
        let orphanRemoved = !FileManager.default.fileExists(atPath: orphanURL.path)
        let result: [String: Any] = ["return_to_open_succeeded": opened, "abandoned_partial_removed_on_hit": orphanRemoved]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
        FileHandle.standardOutput.write(data + Data("\n".utf8))
        #if AFTER
        guard opened && orphanRemoved else { throw CocoaError(.fileReadUnknown) }
        #else
        guard !opened && !orphanRemoved else { throw CocoaError(.fileReadUnknown) }
        #endif
    }
}
