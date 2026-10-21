#!/usr/bin/env python3
# Diagnostic-only logging in isolated copies, never production sources.
from pathlib import Path
import sys

for directory in sys.argv[1:]:
    root = Path(directory)
    p = root / "VideoPlayerService.swift"
    s = p.read_text()
    assert "probeProcessCount" not in s
    prepare_log = '        print("TAP_FORMAT sampleRate=\\(format.sampleRate) channels=\\(format.channelCount) interleaved=\\(format.isInterleaved) commonFormat=\\(format.commonFormat.rawValue) maxFrames=\\(maxFrames)")\n'
    s = s.replace("        processor.equalizer.prepare(format: format)", prepare_log + '        processor.equalizer.prepare(format: format)')
    s = s.replace("    private var supportsFloat32 = false", "    private var supportsFloat32 = false\n    private var probeProcessCount = 0")
    batch_log = '        if processor.probeProcessCount < 16 {\n            print("TAP_BATCH frames=\\(numberFramesOut.pointee) time=\\(timeRange.start.seconds) duration=\\(timeRange.duration.seconds) flags=\\(flagsOut.pointee) sourceEpoch=\\(sourceEpoch) generation=\\(analysisGeneration)")\n            processor.probeProcessCount += 1\n        }\n'
    s = s.replace("        let startsStream = flagsOut.pointee", batch_log + "        let startsStream = flagsOut.pointee")
    p.write_text(s)
    p = root / "VideoSpectrumAccumulator.swift"
    s = p.read_text()
    expected = "expectedSourceTime" if "private var expectedSourceTime:" in s else "expectedTime"
    s = s.replace("    private var left: [Float] = []", "    private var probeResetCount = 0\n    private var left: [Float] = []")
    reset_log = '        if didReset {\n            if probeResetCount < 32 { print("ACCUM_RESET batchTime=\\(batch.time) expected=\\(String(describing: EXPECTED)) frames=\\(batch.left.count) startsStream=\\(batch.startsStream) sampleRate=\\(batch.sampleRate)"); probeResetCount += 1 }\n            reset()\n        }'
    s = s.replace("        if didReset { reset() }", reset_log.replace("EXPECTED", expected))
    p.write_text(s)
    p = root / "VideoAudioSampleRing.swift"
    s = p.read_text().replace("            needsDiscontinuity = true", '            print("RING_DROP frames=\\(frameCount) time=\\(stamp.time)")\n            needsDiscontinuity = true')
    p.write_text(s)
