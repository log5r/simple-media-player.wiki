import Foundation

// Harness adapter: WAV is already readable. The production analysis pipeline is compiled verbatim.
nonisolated enum ExtendedAudioCache {
    struct ReadableFile: Sendable {
        let url: URL
        func release() {}
    }
}

nonisolated enum ExtendedAudioSource {
    static func readableFile(for url: URL) throws -> ExtendedAudioCache.ReadableFile {
        .init(url: url)
    }

    static func withCancellableCacheWaits<Value: Sendable>(
        _ work: @Sendable () throws -> Value
    ) async rethrows -> Value {
        try work()
    }
}
