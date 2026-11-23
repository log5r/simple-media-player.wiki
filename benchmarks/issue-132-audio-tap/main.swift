import AVFoundation
import Foundation
import Synchronization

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
if manual { try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 512) }
let sound = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000)!
sound.frameLength = sound.frameCapacity
for frame in 0..<Int(sound.frameLength) {
    sound.floatChannelData![0][frame] = Float(sin(2 * Double.pi * 220 * Double(frame)/48_000)) * 0.1
    sound.floatChannelData![1][frame] = Float(sin(2 * Double.pi * 880 * Double(frame)/48_000)) * 0.1
}
let analyzer = SpectrumAnalyzer()
analyzer.setPlaybackActive(true, currentTime: 0)
let delivered = Atomic<Int>(0)
analyzer.onFrame = { frame in
    if !frame.isSilent { delivered.wrappingAdd(1, ordering: .relaxed) }
}
let alloc = !CommandLine.arguments.contains("time")
if alloc { guard install_probe() == 0 else { fatalError("malloc logging unavailable") } }
let clock = BenchClock(analyzer: analyzer, outputNode: meter)
try clock.installTap()
player.scheduleBuffer(sound, at: nil, options: .loops)
engine.prepare()
try engine.start()
player.play()
let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512)!
let start = ProcessInfo.processInfo.systemUptime
let target = 100
while probe_count() < target && ProcessInfo.processInfo.systemUptime - start < 25 {
    if manual, try engine.renderOffline(512, to: output) != .success { fatalError("render failed") }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 512.0/48_000))
}
player.stop()
engine.stop()
meter.removeTap(onBus: 0)
RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
print("OUT frames=\(delivered.load(ordering: .relaxed)) taps=\(probe_count())")
withExtendedLifetime(clock) { report_probe() }
guard probe_count() >= target && delivered.load(ordering: .relaxed) > 0 else { exit(2) }
