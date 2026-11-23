import AVFoundation
import Foundation

@main struct Runner {
    @MainActor static func main() async throws {
        let mode = VisualizerResponseMode(rawValue: CommandLine.arguments[1])!
        let useAllocations = CommandLine.arguments[2] == "alloc"
        let seconds = Int(CommandLine.arguments[3])!
        let slot = AudioTapSamples(capacity: 4_800)
        let queue = DispatchQueue(label: "SimpleMediaPlayer.SpectrumAnalyzer", qos: .userInitiated)
        let analyzer = SpectrumAnalyzer(queue: queue)
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_800)!
        buffer.frameLength = 4_800
        for index in 0..<4_800 {
            let phase = Double(index) * 2 * Double.pi / 48_000
            buffer.floatChannelData![0][index] = Float(0.3 * sin(phase * 40) + 0.15 * sin(phase * 440))
            buffer.floatChannelData![1][index] = Float(0.2 * sin(phase * 70) + 0.1 * sin(phase * 2_000))
        }
        let input = AVReadOnlyAudioPCMBuffer(copying: buffer)
        var frames = 0
        var digest: UInt64 = 14_695_981_039_346_656_037
        analyzer.onFrame = { frame in
            guard frame.currentTime >= 1 else { return }
            frames += 1
            let rms = [frame.rmsL, frame.rmsR, frame.peakRmsL, frame.peakRmsR]
            for channel in [frame.bandsL, frame.bandsR, frame.peaksL, frame.peaksR, rms] {
                for value in channel {
                    digest ^= UInt64(value.bitPattern)
                    digest = digest &* 1_099_511_628_211
                }
            }
        }
        analyzer.setResponseMode(mode)
        analyzer.setPlaybackActive(true, currentTime: 0)
        bench_init(useAllocations ? 1 : 0)
        let start = ContinuousClock.now
        var processStart: UInt64 = 0
        for index in 0..<((seconds + 1) * 10) {
            try await Task.sleep(until: start.advanced(by: .milliseconds(100 * index)), clock: .continuous)
            if index == 10 { processStart = bench_process_ns() }
            analyzer.analyze(
                input, using: slot, currentTime: Double(index) / 10,
                generation: analyzer.realtimeAnalysisGeneration
            )
        }
        try await Task.sleep(until: start.advanced(by: .seconds(seconds + 1)), clock: .continuous)
        let processCPU = bench_process_ns() - processStart
        let (pairs, count, bytes, fftCPU) = queue.sync {
            (bench_frames(), bench_alloc_count(), bench_alloc_bytes(), bench_fft_ns())
        }
        print(mode.rawValue, seconds, frames, pairs, count, bytes, fftCPU, processCPU, digest)
    }
}
