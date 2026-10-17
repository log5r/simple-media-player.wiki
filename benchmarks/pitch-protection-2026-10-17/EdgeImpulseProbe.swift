import AVFoundation
import Foundation

enum TransformedAudioExportError: Error { case invalidRenderFormat }

func probe(length: Int, overlap: Float?, fileMode: Bool, bypass: Bool) throws {
    let engine = AVAudioEngine()
    let player = AVAudioPlayerNode()
    let protection = AudioOutputProtection()
    let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
    engine.attach(player)
    protection.attach(to: engine)
    var timePitch: AVAudioUnitTimePitch?
    if let overlap {
        let pitch = AVAudioUnitTimePitch()
        pitch.overlap = overlap
        pitch.pitch = 0
        pitch.rate = 1
        pitch.bypass = bypass
        timePitch = pitch
        engine.attach(pitch)
        engine.connect(player, to: pitch, format: format)
        engine.connect(pitch, to: engine.mainMixerNode, format: format)
    } else {
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }
    try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
    print("format before", engine.outputNode.inputFormat(forBus: 0), engine.outputNode.outputFormat(forBus: 0))
    try protection.connect(to: engine)
    try engine.start()
    print("format after", engine.outputNode.inputFormat(forBus: 0), engine.outputNode.outputFormat(forBus: 0))
    defer { player.stop(); engine.stop(); engine.disableManualRenderingMode() }
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length + (fileMode ? 0 : 9600)))!
    buffer.frameLength = buffer.frameCapacity
    for ch in 0..<2 {
        buffer.floatChannelData![ch].update(repeating: 0, count: Int(buffer.frameLength))
        buffer.floatChannelData![ch][0] = 0.1
        buffer.floatChannelData![ch][length - 1] = -0.08
    }
    let name = "length\(length)-overlap\(overlap ?? -1)-file\(fileMode)-bypass\(bypass)"
    let root = URL(fileURLWithPath: ".build/pitch-limiter-audit")
    var sourceFile: AVAudioFile?
    if fileMode {
        let url = root.appendingPathComponent(name + ".caf")
        do { let writer = try AVAudioFile(forWriting: url, settings: format.settings); try writer.write(from: buffer) }
        let source = try AVAudioFile(forReading: url)
        sourceFile = source
        player.scheduleFile(source, at: nil)
        let padding = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 9600)!
        padding.frameLength = padding.frameCapacity
        for ch in 0..<2 { padding.floatChannelData![ch].update(repeating: 0, count: 9600) }
        player.scheduleBuffer(padding)
    } else {
        player.scheduleBuffer(buffer)
    }
    player.play()
    let rendered = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)!
    var output = [Float]()
    while output.count < length + 9600 {
        let count = AVAudioFrameCount(min(4096, length + 9600 - output.count))
        let status = try engine.renderOffline(count, to: rendered)
        guard status == .success else { fatalError("\(status)") }
        output += Array(UnsafeBufferPointer(start: rendered.floatChannelData![0], count: Int(rendered.frameLength)))
    }
    let indices = output.indices.filter { abs(output[$0]) > 0.00001 }
    print(name, "pitchLatency", timePitch?.latency ?? -1, "limLatency", protection.latency,
          "nonzeroCount", indices.count, "first", indices.first ?? -1, "last", indices.last ?? -1,
          "firstValues", indices.prefix(5).map { "\($0):\(output[$0])" }, "sourcefile", sourceFile?.length ?? -1)
    try output.withUnsafeBytes { try Data($0).write(to: root.appendingPathComponent(name + ".f32")) }
}

for length in [64,4800] {
    for bypass in [false,true] {
        try probe(length: length, overlap: 32, fileMode: true, bypass: bypass)
    }
}
