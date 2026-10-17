import AVFoundation
import Foundation

enum TransformedAudioExportError: Error { case invalidRenderFormat }

func inspect(manual: Bool) throws {
    let engine = AVAudioEngine()
    let source = AVAudioPlayerNode()
    let protection = AudioOutputProtection()
    let input = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
    if manual {
        let output = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        try engine.enableManualRenderingMode(.offline, format: output, maximumFrameCount: 256)
    }
    engine.attach(source)
    protection.attach(to: engine)
    engine.connect(source, to: engine.mainMixerNode, format: input)
    if manual { engine.connect(engine.mainMixerNode, to: engine.outputNode, format: input) }
    print(manual ? "manual" : "live", "BEFORE", "input", engine.outputNode.inputFormat(forBus: 0),
          "output", engine.outputNode.outputFormat(forBus: 0))
    try protection.connect(to: engine)
    try engine.start()
    print(manual ? "manual" : "live", "STARTED", "input", engine.outputNode.inputFormat(forBus: 0),
          "output", engine.outputNode.outputFormat(forBus: 0), "postgain", protection.outputNode.outputFormat(forBus: 0))
    if manual {
        let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 256)!
        print("manual render", try engine.renderOffline(256, to: buffer).rawValue, buffer.frameLength)
    }
    engine.stop()
    if manual { engine.disableManualRenderingMode() }
}

try inspect(manual: true)
try inspect(manual: false)
