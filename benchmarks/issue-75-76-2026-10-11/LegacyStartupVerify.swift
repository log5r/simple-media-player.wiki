import Foundation

@main
struct LegacyStartupVerify {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let suite = CommandLine.arguments[2]
        let defaults = UserDefaults.standard
        print("Bundle identifier: \(Bundle.main.bundleIdentifier ?? "nil"); process name: \(ProcessInfo.processInfo.processName)")
        guard Bundle.main.bundleIdentifier == nil, ProcessInfo.processInfo.processName == suite,
              defaults.persistentDomain(forName: suite)?["audioLoudnessNormalizationCache.v1"] != nil,
              defaults.dictionary(forKey: AudioLoudnessCache.legacyDefaultsKey)?.count == 256 else {
            fatalError("Refusing migration: standard defaults must belong to the dedicated process domain")
        }
        var measurements = 0
        for index in 0..<256 {
            let url = root.appendingPathComponent("Café | track-\(index).caf")
            // First lookup invokes the real entryURL -> lazy legacyMigration -> .standard path.
            let gain = try AudioLoudnessNormalizer.cachedOrMeasuredGain(
                for: url, cacheDirectory: AudioLoudnessCache.defaultDirectory
            ) { _ in
                measurements += 1
                return 0
            }
            guard gain == Float(index % 25 - 12) else { fatalError("Wrong gain at \(index)") }
        }
        guard measurements == 0, defaults.object(forKey: AudioLoudnessCache.legacyDefaultsKey) == nil,
              try FileManager.default.contentsOfDirectory(atPath: AudioLoudnessCache.defaultDirectory!.path).count == 256 else {
            fatalError("Lazy startup migration did not finish without measurement")
        }
        defaults.removePersistentDomain(forName: suite)
        defaults.synchronize()
        print("Automatic first-lookup path: 256/256 values match, legacy key removed, 0 measurements; dedicated domain cleaned")
    }
}
