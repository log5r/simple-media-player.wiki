import AVFoundation
import AudioToolbox
import Foundation

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
let duration = 6.0
let playerVolume = CommandLine.arguments.count > 2 ? Float(CommandLine.arguments[2])! : 1

func emit(_ record: [String: Any]) {
    let data = try! JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
    print(String(decoding: data, as: UTF8.self))
}

func samples(kind: String, sampleRate: Double) -> [Float] {
    var result = (0..<Int(duration * sampleRate)).map { frame -> Float in
        let t = Double(frame) / sampleRate
        let fade = min(1, t / 0.03, (duration - t) / 0.03)
        var value = 0.0
        switch kind {
        case "sine": value = sin(2 * .pi * 1000 * t)
        case "saw":
            for harmonic in 1...60 {
                value += sin(2 * .pi * 110 * Double(harmonic) * t) / Double(harmonic)
            }
        case "chord":
            for frequency in [110.0, 138.59131548843604, 164.81377845643496] {
                for harmonic in 1...12 {
                    value += sin(2 * .pi * frequency * Double(harmonic) * t) / Double(harmonic)
                }
            }
        default:
            let phase = t.truncatingRemainder(dividingBy: 0.25)
            value = exp(-phase * 55) * (sin(2 * .pi * 190 * t) + sin(2 * .pi * 1730 * t))
        }
        return Float(value * fade)
    }
    let scale = Float(0.95) / result.map { abs($0) }.max()!
    for i in result.indices { result[i] *= scale }
    return result
}

func render(kind: String, sampleRate: Double, pitch: Float, overlap: Float, source: AVAudioFile) throws {
    let engine = AVAudioEngine()
    let player = AVAudioPlayerNode()
    let unit = AVAudioUnitTimePitch()
    let gain = AVAudioUnitEQ(numberOfBands: 0)
    let eq = AVAudioUnitEQ(numberOfBands: 10)
    let reverb = AVAudioUnitReverb()
    unit.pitch = pitch
    unit.rate = 1
    unit.overlap = overlap
    player.volume = playerVolume
    gain.bypass = true
    eq.bypass = true
    reverb.bypass = true
    let format = source.processingFormat
    for node in [player, unit, gain, eq, reverb] as [AVAudioNode] { engine.attach(node) }
    engine.connect(player, to: unit, format: format)
    engine.connect(unit, to: gain, format: format)
    engine.connect(gain, to: eq, format: format)
    engine.connect(eq, to: reverb, format: format)
    engine.connect(reverb, to: engine.mainMixerNode, format: format)
    try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
    try engine.start()
    defer { player.stop(); engine.stop(); engine.disableManualRenderingMode() }
    source.framePosition = 0
    player.scheduleFile(source, at: nil)
    player.play()
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)!
    var output = [Float]()
    var retries = 0
    let started = ProcessInfo.processInfo.systemUptime
    while output.count < Int(source.length) {
        let frames = AVAudioFrameCount(min(4096, Int(source.length) - output.count))
        let status = try engine.renderOffline(frames, to: buffer)
        guard status == .success, buffer.frameLength > 0 else {
            retries += 1
            if retries > 20 { throw NSError(domain: "render", code: Int(status.rawValue)) }
            continue
        }
        output.append(contentsOf: UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    }
    let elapsed = ProcessInfo.processInfo.systemUptime - started
    let name = "\(kind)-\(Int(sampleRate))-p\(Int(pitch))-o\(Int(overlap))"
    try output.withUnsafeBytes { try Data($0).write(to: root.appendingPathComponent(name + ".f32")) }
    var coherence: Float = -1
    var transient: Float = -1
    let coherenceStatus = AudioUnitGetParameter(unit.audioUnit, 6, kAudioUnitScope_Global, 0, &coherence)
    let transientStatus = AudioUnitGetParameter(unit.audioUnit, 7, kAudioUnitScope_Global, 0, &transient)
    let peak = output.map { abs($0) }.max()!
    emit(["name": name, "sample_rate": sampleRate, "pitch": pitch, "overlap": unit.overlap,
          "frames": output.count, "peak": peak, "over_1_samples": output.filter { abs($0) > 1 }.count,
          "over_1_at_volume_075": output.filter { abs($0) * 0.75 > 1 }.count,
          "render_seconds": elapsed, "player_volume": playerVolume, "render_quality": unit.auAudioUnit.renderQuality,
          "coherence": coherence, "coherence_status": coherenceStatus,
          "transient": transient, "transient_status": transientStatus])
}

emit(["os": ProcessInfo.processInfo.operatingSystemVersionString,
      "default_overlap": AVAudioUnitTimePitch().overlap])
for sampleRate in [44100.0, 48000.0] {
    for kind in ["sine", "saw", "chord", "transient"] {
        let input = samples(kind: kind, sampleRate: sampleRate)
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(input.count))!
        buffer.frameLength = buffer.frameCapacity
        for channel in 0..<2 {
            input.withUnsafeBufferPointer { buffer.floatChannelData![channel].update(from: $0.baseAddress!, count: input.count) }
        }
        let url = root.appendingPathComponent("input-\(kind)-\(Int(sampleRate)).caf")
        do { let writer = try AVAudioFile(forWriting: url, settings: format.settings); try writer.write(from: buffer) }
        let source = try AVAudioFile(forReading: url)
        for pitch: Float in [0, -300, 300] {
            for overlap: Float in (pitch == 0 ? [8] : [8, 16, 32]) {
                try render(kind: kind, sampleRate: sampleRate, pitch: pitch, overlap: overlap, source: source)
            }
        }
    }
}
