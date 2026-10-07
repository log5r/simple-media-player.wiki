import AVFoundation
import Foundation

@main
struct Probe {
    @MainActor static func main() async throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let eq = VideoEqualizerProcessor()
        eq.prepare(format: format)
        for index in 0..<10_000 {
            eq.setSettings(EqualizerSettings(
                isEnabled: true, preampDecibels: Float(index % 13),
                bandGains: Array(repeating: 0, count: EqualizerSettings.bandCount)
            ))
        }
        print("retainedSnapshotsAfter10000Updates=\(eq.retainedConfigurationCount)")
        let analyzer = SpectrumAnalyzer()
        var count = 0
        analyzer.onFrame = { _ in count += 1 }
        analyzer.setResponseMode(.slow)
        analyzer.setPlaybackActive(true, currentTime: 0)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1_024)!
        buffer.frameLength = 1_024
        for index in 0..<1_024 {
            buffer.floatChannelData![0][index] = Float(sin(Double(index) * 2 * .pi * 440 / 48_000)) * 0.4
            buffer.floatChannelData![1][index] = buffer.floatChannelData![0][index]
        }
        #if BASELINE
        #else
        let state = VideoAudioTapState()
        let epoch = state.setActive(true)
        let ring = VideoAudioSampleRing(maxFrames: 1_024, format: format, state: state)
        ring.start(analyzer: analyzer)
        defer { ring.stop() }
        #endif
        for index in 0..<47 {
            let time = Double(index * 1_024) / 48_000
            #if BASELINE
            analyzer.analyze(buffer, currentTime: time, isPlaying: true)
            #else
            ring.enqueue(buffer.mutableAudioBufferList, frameCount: 1_024, stamp: .init(
                time: time, analysisGeneration: analyzer.realtimeVideoGeneration,
                sourceEpoch: epoch, startsStream: index == 0
            ))
            #endif
            try await Task.sleep(for: .milliseconds(22))
        }
        try await Task.sleep(for: .milliseconds(100))
        print("slowModeFramesFor1SecondOf1024FrameTaps=\(count)")
    }
}
