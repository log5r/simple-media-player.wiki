import Foundation

@main
struct LegacyVerify {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let suite = CommandLine.arguments[2]
        let defaults = UserDefaults(suiteName: suite)!
        let cache = root.appendingPathComponent("cache", isDirectory: true)
        guard defaults.dictionary(forKey: AudioLoudnessCache.legacyDefaultsKey)?.count == 256 else {
            fatalError("New process did not receive the 256 legacy entries")
        }
        AudioLoudnessCache.migrateLegacyEntries(from: defaults, into: cache)
        var measurements = 0
        for index in 0..<256 {
            let url = root.appendingPathComponent("Café | track-\(index).caf")
            let gain = try AudioLoudnessNormalizer.cachedOrMeasuredGain(for: url, cacheDirectory: cache) { _ in
                measurements += 1
                return 0
            }
            guard gain == Float(index % 25 - 12) else { fatalError("Wrong gain at \(index)") }
        }
        guard measurements == 0, defaults.object(forKey: AudioLoudnessCache.legacyDefaultsKey) == nil,
              try FileManager.default.contentsOfDirectory(atPath: cache.path).count == 256 else {
            fatalError("Migration did not finish without measurement")
        }
        defaults.removePersistentDomain(forName: suite)
        defaults.synchronize()
        print("New production sources: 256/256 gains match, legacy key removed, 0 remeasurements; isolated suite cleaned")
    }
}
