import AVFoundation
import Foundation
import os

nonisolated enum Issue75Probe {
    struct State {
        var marks: [String: ContinuousClock.Instant] = [:]
        var outputPeaks: [Float] = []
    }
    static let lock = OSAllocatedUnfairLock(initialState: State())
    static func mark(_ name: String) { lock.withLock { $0.marks[name] = .now } }
    static func capture(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData else { return }
        var peak: Float = 0
        for channel in 0..<Int(buffer.format.channelCount) {
            for frame in 0..<Int(buffer.frameLength) { peak = max(peak, abs(channels[channel][frame])) }
        }
        let measuredPeak = peak
        lock.withLock { $0.outputPeaks.append(measuredPeak) }
    }
    static func reset() { lock.withLock { $0 = State() } }
    static func resetOutput() { lock.withLock { $0.outputPeaks = [] } }
    static func snapshot() -> State { lock.withLock { $0 } }
}

@main
struct Issue75Bench {
    @MainActor
    static func main() async throws {
        let arguments = CommandLine.arguments
        let root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SMP_MEDIA"]!)
        if arguments.count > 2, arguments[2] == "tail" {
            try await measureReverbTail(root: root, output: arguments[1])
            return
        }
        let engine = AudioEngineService(analyzer: SpectrumAnalyzer())
        engine.onError = { print("ENGINE ERROR \($0)") }
        engine.setVolume(0.15)
        defer { engine.suspend() }
        var rows: [[String: Any]] = []
        for file in ["track.wv", "track.wma", "track.ape", "track.mpc"] {
            let target = root.appendingPathComponent(file)
            for repetition in 0..<5 {
                Issue75Probe.reset()
                engine.load(url: root.appendingPathComponent("prev.m4a"))
                engine.play()
                try await waitForPlayed()
                try await Task.sleep(for: .milliseconds(500))
                ExtendedAudioSource.removeCache(for: target)
                try await Task.sleep(for: .milliseconds(100))
                Issue75Probe.reset()
                engine.load(url: target)
                engine.play()
                try await waitForPlayed()
                let marks = Issue75Probe.snapshot().marks
                func milliseconds(_ start: String, _ end: String) -> Double {
                    guard let from = marks[start], let to = marks[end] else { return -1 }
                    let duration = from.duration(to: to).components
                    return Double(duration.seconds) * 1_000 + Double(duration.attoseconds) / 1e15
                }
                rows.append([
                    "file": file, "repetition": repetition, "loadToPlayMs": milliseconds("load", "played"),
                    "prepareMs": milliseconds("prepare", "prepared"),
                    "engineStartMs": milliseconds("engineStart", "engineStarted"),
                    "loadToPauseMs": milliseconds("load", "paused")
                ])
                print(rows.last!)
            }
        }
        try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
            .write(to: URL(fileURLWithPath: arguments[1]))
        Issue75Probe.reset()
        engine.stop(reset: true)
        try await Task.sleep(for: .milliseconds(500))
        print("Idle pause observed: \(Issue75Probe.snapshot().marks["paused"] != nil)")
    }

    private static func waitForPlayed() async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(30))
        while Issue75Probe.snapshot().marks["played"] == nil {
            guard ContinuousClock.now < deadline else { throw CocoaError(.fileReadUnknown) }
            try await Task.sleep(for: .milliseconds(2))
        }
    }

    @MainActor
    private static func measureReverbTail(root: URL, output: String) async throws {
        let gate = DispatchSemaphore(value: 0)
        let silent = root.appendingPathComponent("silent.wav")
        let engine = AudioEngineService(analyzer: SpectrumAnalyzer(), openReadableFile: { url in
            if url == silent { _ = gate.wait(timeout: .now() + 10) }
            return try ExtendedAudioSource.readableFile(for: url)
        })
        defer { gate.signal(); engine.suspend() }
        var settings = EqualizerSettings.flat
        settings.isEnabled = true
        settings.reverbPreset = .largeHall
        settings.reverbWetDryMix = 100
        engine.setEqualizer(settings)
        engine.setVolume(0.15)
        engine.load(url: root.appendingPathComponent("prev.m4a"))
        engine.play()
        try await waitForPlayed()
        try await Task.sleep(for: .seconds(1))
        Issue75Probe.reset()
        engine.load(url: silent)
        engine.play()
        try await Task.sleep(for: .milliseconds(300))
        Issue75Probe.resetOutput()
        try await Task.sleep(for: .milliseconds(200))
        let tailPeak = Issue75Probe.snapshot().outputPeaks.max() ?? 0
        try await Task.sleep(for: .seconds(3))
        Issue75Probe.resetOutput()
        try await Task.sleep(for: .milliseconds(200))
        let retained = Issue75Probe.snapshot()
        gate.signal()
        try await waitForPlayed()
        Issue75Probe.resetOutput()
        try await Task.sleep(for: .milliseconds(300))
        let resumedPeak = Issue75Probe.snapshot().outputPeaks.max() ?? 0
        let record: [String: Any] = [
            "tailPeakAt300To500ms": tailPeak,
            "peakAfterDeadline": retained.outputPeaks.max() ?? 0,
            "outputBuffersAfterDeadline": retained.outputPeaks.count,
            "enginePausedDuringPreparation": retained.marks["paused"] != nil,
            "silentNextTrackPeak": resumedPeak
        ]
        print(record)
        try JSONSerialization.data(withJSONObject: record, options: [.prettyPrinted, .sortedKeys])
            .write(to: URL(fileURLWithPath: output))
    }
}
