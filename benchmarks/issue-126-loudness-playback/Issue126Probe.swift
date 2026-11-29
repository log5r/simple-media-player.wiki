import AVFoundation
import Foundation
import SwiftUI

@main
struct Issue126AppLauncher {
    static func main() {
        guard CommandLine.arguments.count == 3 else {
            SimpleMediaPlayerApp.main()
            return
        }
        let input = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        Task { @MainActor in
            do {
                try await Issue126Probe.run(input: input, output: output)
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("Playback probe failed: \(error)\n".utf8))
                exit(1)
            }
        }
        dispatchMain()
    }
}

nonisolated enum Issue126Files {
    static var cacheRoot: URL? {
        guard CommandLine.arguments.count == 3 else { return nil }
        return URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
            .appendingPathComponent("cache", isDirectory: true)
    }
}

@MainActor
enum Issue126Probe {
    private enum Mode: String, CaseIterable {
        case off, cold, warm
    }

    private enum ProbeError: Error {
        case playbackDidNotAdvance(String)
        case invalidCapture(Int, Double)
    }

    static func run(input: URL, output: URL) async throws {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let runMedia = output.appendingPathComponent("media-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: runMedia, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: runMedia) }
        let previous = input.appendingPathComponent("previous.wav")

        for fileExtension in ["wav", "wv"] {
            for mode in Mode.allCases {
                let name = "\(fileExtension)-\(mode.rawValue)"
                let target = runMedia.appendingPathComponent("\(name).\(fileExtension)")
                try FileManager.default.copyItem(at: input.appendingPathComponent("target.\(fileExtension)"), to: target)
                // Keep decoded PCM warm on every WavPack trial and vary the gain cache independently.
                let readable = try ExtendedAudioSource.readableFile(for: target)
                readable.release()
                let warmGain = mode == .warm ? try AudioLoudnessNormalizer.cachedOrMeasuredGain(for: target) : nil
                try await record(previous: previous, target: target, mode: mode,
                                 output: output.appendingPathComponent(name), warmGain: warmGain)
                print("Recorded \(name)")
            }
        }
    }

    private static func record(
        previous: URL, target: URL, mode: Mode, output: URL, warmGain: Float?
    ) async throws {
        let engine = AudioEngineService(analyzer: SpectrumAnalyzer())
        engine.onError = { message in FileHandle.standardError.write(Data("Engine: \(message)\n".utf8)) }
        engine.setVolume(0.15)
        engine.setVolumeNormalizationEnabled(mode != .off)
        engine.load(url: previous)
        engine.play()
        defer { engine.suspend() }
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while engine.currentTime < 0.7 {
            guard ContinuousClock.now < deadline else { throw ProbeError.playbackDidNotAdvance("previous") }
            try await Task.sleep(for: .milliseconds(20))
        }

        let recorder = Issue126Recorder.shared
        recorder.begin()
        try await Task.sleep(for: .milliseconds(700))
        recorder.markSwitch()
        engine.load(url: target)
        engine.play()
        try await Task.sleep(for: .seconds(5))
        guard engine.currentTime > 2 else { throw ProbeError.playbackDidNotAdvance("target") }
        let clip = recorder.finish()
        guard clip.sampleRate > 0, Double(clip.frames) / clip.sampleRate > 4 else {
            throw ProbeError.invalidCapture(clip.frames, clip.sampleRate)
        }
        try clip.write(to: output, warmGain: warmGain)
        engine.suspend()
        try await Task.sleep(for: .milliseconds(250))
    }
}

nonisolated final class Issue126Recorder: @unchecked Sendable {
    struct Event: Codable {
        let label: String
        let hostTime: UInt64
        let decibels: Float?
    }

    struct Clip {
        let left: [Float]
        let right: [Float]
        let frames: Int
        let sampleRate: Double
        let firstHostTime: UInt64
        let capturedBuffers: Int
        let skippedBuffers: Int
        let events: [Event]

        func write(to output: URL, warmGain: Float?) throws {
            guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
                  let channels = buffer.floatChannelData else { throw CocoaError(.fileWriteUnknown) }
            buffer.frameLength = AVAudioFrameCount(frames)
            left.withUnsafeBufferPointer { channels[0].update(from: $0.baseAddress!, count: frames) }
            right.withUnsafeBufferPointer { channels[1].update(from: $0.baseAddress!, count: frames) }
            var settings = format.settings
            settings[AVLinearPCMIsNonInterleaved] = false
            let file = try AVAudioFile(forWriting: output.appendingPathExtension("wav"), settings: settings,
                                       commonFormat: .pcmFormatFloat32, interleaved: false)
            try file.write(from: buffer)

            let rows: [[String: Any]] = events.map { event in
                var row: [String: Any] = ["event": event.label,
                    "timeSeconds": Self.signedSeconds(from: firstHostTime, to: event.hostTime)]
                if let gain = event.decibels { row["decibels"] = gain }
                return row
            }
            var info: [String: Any] = ["frames": frames, "sampleRate": sampleRate,
                "capturedBuffers": capturedBuffers, "skippedBuffers": skippedBuffers, "events": rows]
            if let warmGain { info["premeasuredGainDecibels"] = warmGain }
            try JSONSerialization.data(withJSONObject: info, options: [.prettyPrinted, .sortedKeys])
                .write(to: output.appendingPathExtension("json"))
        }

        static func signedSeconds(from start: UInt64, to end: UInt64) -> Double {
            end >= start ? AVAudioTime.seconds(forHostTime: end - start) : -AVAudioTime.seconds(forHostTime: start - end)
        }
    }

    static let shared = Issue126Recorder()
    private let lock = NSLock()
    private var running = false
    private var left: [Float] = []
    private var right: [Float] = []
    private var frames = 0
    private var sampleRate: Double = 0
    private var firstHostTime: UInt64 = 0
    private var capturedBuffers = 0
    private var skippedBuffers = 0
    private var events: [Event] = []

    func begin() {
        lock.withLock {
            left = Array(repeating: 0, count: 1_600_000)
            right = Array(repeating: 0, count: left.count)
            frames = 0
            sampleRate = 0
            firstHostTime = 0
            capturedBuffers = 0
            skippedBuffers = 0
            events = []
            events.reserveCapacity(12)
            running = true
        }
    }

    func finish() -> Clip {
        lock.withLock {
            running = false
            return Clip(left: left, right: right, frames: frames, sampleRate: sampleRate,
                        firstHostTime: firstHostTime, capturedBuffers: capturedBuffers,
                        skippedBuffers: skippedBuffers, events: events)
        }
    }

    func markSwitch() { mark("switch") }
    func markPlay() { mark("play") }
    func markGain(_ decibels: Float) { mark("gain", decibels: decibels) }

    private func mark(_ label: String, decibels: Float? = nil) {
        lock.withLock {
            guard running else { return }
            events.append(Event(label: label, hostTime: mach_absolute_time(), decibels: decibels))
        }
    }

    func capture(_ buffer: AVAudioPCMBuffer, when: AVAudioTime) {
        guard buffer.stride == 1, let channels = buffer.floatChannelData else { return }
        capture(left: channels[0], right: channels[buffer.format.channelCount > 1 ? 1 : 0],
                count: Int(buffer.frameLength), rate: buffer.format.sampleRate, when: when)
    }

    @available(macOS 27.0, *)
    func capture(_ buffer: AVReadOnlyAudioPCMBuffer, when: AVAudioTime) {
        guard buffer.stride == 1, let frames = Int(exactly: buffer.frameLength), frames > 0,
              case let .float(left) = buffer.channelData(0),
              case let .float(right) = buffer.channelData(buffer.format.channelCount > 1 ? 1 : 0),
              left.count >= frames, right.count >= frames else { return }
        left.withUnsafeBufferPointer { leftSamples in
            right.withUnsafeBufferPointer { rightSamples in
                capture(left: leftSamples.baseAddress!, right: rightSamples.baseAddress!,
                        count: frames, rate: buffer.format.sampleRate, when: when)
            }
        }
    }

    private func capture(left inputLeft: UnsafePointer<Float>, right inputRight: UnsafePointer<Float>,
                         count: Int, rate: Double, when: AVAudioTime) {
        lock.withLock {
            guard running, count > 0 else { return }
            if firstHostTime == 0 {
                firstHostTime = when.hostTime
                sampleRate = rate
            }
            let offset = when.isHostTimeValid && firstHostTime > 0
                ? Int((Clip.signedSeconds(from: firstHostTime, to: when.hostTime) * rate).rounded()) : frames
            // Adjacent timestamps can round slightly apart. Preserve the buffer's real samples at that seam.
            let start = abs(offset - frames) < 5 ? frames : offset
            guard rate == sampleRate, start >= 0, start + count <= left.count else {
                skippedBuffers += 1
                return
            }
            left.withUnsafeMutableBufferPointer { $0.baseAddress!.advanced(by: start).update(from: inputLeft, count: count) }
            right.withUnsafeMutableBufferPointer { $0.baseAddress!.advanced(by: start).update(from: inputRight, count: count) }
            capturedBuffers += 1
            frames = max(frames, start + count)
        }
    }
}
