import AVFoundation
import Foundation
import SwiftUI
import Synchronization
import UIKit

@main
struct MeasurementUI: App {
  var body: some Scene {
    WindowGroup {
      Text("Measuring audio playback…").onAppear {
        UIApplication.shared.isIdleTimerDisabled = true
        DispatchQueue.main.async { Measurement().start() }
      }
    }
  }
}
@MainActor final class Measurement {
  func start() {
    let timing = CommandLine.arguments.contains("time")
    let path = URL.documentsDirectory.appending(path: timing ? "time.txt" : "alloc.txt").path
    _ = freopen(path, "w", stdout)
    setbuf(stdout, nil)
    Task { @MainActor in
      do { try await runBenchmark() } catch {
        print("ERROR", error)
        exit(3)
      }
    }
  }
  func runBenchmark() async throws {
    let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
    let engine = AVAudioEngine()
    let player = AVAudioPlayerNode()
    engine.attach(player)
    let meter = AVAudioMixerNode()
    engine.attach(meter)
    engine.connect(player, to: meter, format: format)
    engine.connect(meter, to: engine.mainMixerNode, format: format)
    engine.mainMixerNode.outputVolume = 0
    let manual = CommandLine.arguments.contains("manual")
    if manual {
      try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 512)
    }
    let sound = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000)!
    sound.frameLength = sound.frameCapacity
    for frame in 0..<Int(sound.frameLength) {
      sound.floatChannelData![0][frame] =
        Float(sin(2 * Double.pi * 220 * Double(frame) / 48_000)) * 0.1
      sound.floatChannelData![1][frame] =
        Float(sin(2 * Double.pi * 880 * Double(frame) / 48_000)) * 0.1
    }
    let analyzer = SpectrumAnalyzer()
    analyzer.setPlaybackActive(true, currentTime: 0)
    let delivered = Atomic<Int>(0)
    analyzer.onFrame = { frame in
      if !frame.isSilent { delivered.wrappingAdd(1, ordering: .relaxed) }
    }
    let alloc = !CommandLine.arguments.contains("time")
    if alloc { print("LOGGER", install_probe()) }
    let clock = BenchClock(analyzer: analyzer, outputNode: meter)
    try clock.installTap()
    player.scheduleBuffer(sound, at: nil, options: .loops, completionHandler: nil)
    engine.prepare()
    try engine.start()
    player.play()
    let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512)!
    let start = ProcessInfo.processInfo.systemUptime
    let target = 100
    while probe_count() < target && ProcessInfo.processInfo.systemUptime - start < 25 {
      if manual, try engine.renderOffline(512, to: output) != .success {
        fatalError("render failed")
      }
      try await Task.sleep(for: .milliseconds(10))
    }
    player.stop()
    engine.stop()
    meter.removeTap(onBus: 0)
    try await Task.sleep(for: .milliseconds(150))
    print("OUT frames=\(delivered.load(ordering: .relaxed)) taps=\(probe_count())")
    withExtendedLifetime(clock) { report_probe() }
    fflush(nil)
    exit(probe_count() >= target && delivered.load(ordering: .relaxed) > 0 ? 0 : 2)

  }
}
