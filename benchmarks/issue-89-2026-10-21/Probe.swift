import AVFoundation
import Foundation
import Darwin

@main
struct VideoTapProbe {
    @MainActor static func main() async throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let analyzer = SpectrumAnalyzer()
        let video = VideoPlayerService(analyzer: analyzer)
        let mode = VisualizerResponseMode(rawValue: CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "normal") ?? .normal
        var phase = "startup"
        var frames: [(String, AudioFrameData)] = []
        analyzer.setResponseMode(mode)
        analyzer.onFrame = { frame in
            frames.append((phase, frame))
        }
        video.onFormatLoaded = { format in
            print("ASSET_FORMAT sampleRate=\(format.sampleRateHz ?? 0) fps=\(format.videoFrameRateFps ?? 0)")
        }
        print("BEGIN mode=\(mode.rawValue)")
        await video.load(url: directory.appendingPathComponent("tones.mp4"))
        analyzer.setPlaybackActive(true, currentTime: 0)
        video.play()
        try await Task.sleep(for: .seconds(2))
        print("PLAYBACK clock=\(video.currentTime) status=\(video.player.timeControlStatus.rawValue) error=\(String(describing: video.player.error))")
        summarize(frames, phase: phase)

        phase = "pause"
        video.pause()
        analyzer.setPlaybackActive(false, currentTime: video.currentTime)
        try await Task.sleep(for: .milliseconds(350))
        summarize(frames, phase: phase)

        phase = "seek"
        video.seek(to: 4)
        analyzer.setPlaybackActive(true, currentTime: 4)
        video.play()
        try await Task.sleep(for: .milliseconds(1200))
        summarize(frames, phase: phase)

        phase = "source-reset"
        video.pause()
        analyzer.setPlaybackActive(false, currentTime: 0)
        await video.load(url: directory.appendingPathComponent("silence.mp4"))
        analyzer.setPlaybackActive(true, currentTime: 0)
        video.play()
        try await Task.sleep(for: .milliseconds(900))
        summarize(frames, phase: phase)
        video.close()
        analyzer.setPlaybackActive(false, currentTime: 0)
        print("END playingFrames=\(frames.filter { $0.1.isPlaying }.count)")
    }

    @MainActor static func summarize(_ frames: [(String, AudioFrameData)], phase: String) {
        let selected = frames.filter { $0.0 == phase }
        let playing = selected.filter { $0.1.isPlaying }
        print("PHASE \(phase) frames=\(selected.count) playing=\(playing.count) silentPlaying=\(playing.filter { $0.1.isSilent }.count)")
        let indices = Set(Array(playing.indices.prefix(5)) + Array(playing.indices.suffix(3))).sorted()
        for index in indices {
            let frame = playing[index].1
            func text(_ bands: [Float]) -> String { bands.map { String(format: "%.4f", $0) }.joined(separator: ",") }
            print("FRAME \(phase) index=\(index) time=\(String(format: "%.6f", frame.currentTime)) L=[\(text(frame.bandsL))] R=[\(text(frame.bandsR))] RMS=\(frame.rmsL),\(frame.rmsR) silent=\(frame.isSilent)")
        }
    }
}
