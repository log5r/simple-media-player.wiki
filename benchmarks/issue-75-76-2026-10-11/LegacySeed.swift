import Foundation

@main
struct LegacySeed {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let suite = CommandLine.arguments[2]
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for index in 0..<256 {
            let url = root.appendingPathComponent("Café | track-\(index).caf")
            try Data(repeating: UInt8(index), count: index + 1).write(to: url)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 1_700_000_000 + Double(index))], ofItemAtPath: url.path
            )
            _ = try AudioLoudnessNormalizer.cachedOrMeasuredGain(for: url, defaults: defaults) { _ in
                Float(index % 25 - 12)
            }
        }
        defaults.synchronize()
        guard defaults.dictionary(forKey: "audioLoudnessNormalizationCache.v1")?.count == 256 else {
            fatalError("Legacy source must contain exactly 256 entries")
        }
        print("Legacy source revision 6889bd1: persisted 256 gains in isolated suite \(suite)")
    }
}
