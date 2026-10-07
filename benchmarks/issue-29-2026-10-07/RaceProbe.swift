import AVFoundation
import Foundation
import Synchronization

nonisolated final class BufferOwner: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
    init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }
}

@main
struct RaceProbe {
    static func main() {
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 64)!
        buffer.frameLength = 64
        let eq = VideoEqualizerProcessor()
        eq.prepare(format: format)
        let writer = DispatchGroup()
        writer.enter()
        DispatchQueue.global().async {
            for index in 0..<20_000 {
                eq.setSettings(EqualizerSettings(
                    isEnabled: true, preampDecibels: Float(index % 13),
                    bandGains: Array(repeating: 0, count: EqualizerSettings.bandCount)
                ))
                precondition(eq.retainedConfigurationCount <= 2)
            }
            writer.leave()
        }
        for _ in 0..<20_000 {
            for channel in 0..<2 { buffer.floatChannelData![channel].update(repeating: 0.1, count: 64) }
            eq.process(buffer.mutableAudioBufferList, frameCount: 64)
        }
        writer.wait()
        print("concurrentEQUpdates=20000; retainedSnapshots=\(eq.retainedConfigurationCount)")
        let owner = BufferOwner(buffer)
        let state = VideoAudioTapState()
        let epoch = state.setActive(true)
        let ring = VideoAudioSampleRing(maxFrames: 64, format: format, state: state, slotCount: 3)
        let done = Atomic<Bool>(false)
        writer.enter()
        DispatchQueue.global().async {
            for index in 1...20_000 {
                for channel in 0..<2 {
                    owner.buffer.floatChannelData![channel].update(repeating: Float(index), count: 64)
                }
                ring.enqueue(owner.buffer.mutableAudioBufferList, frameCount: 64, stamp: .init(
                    time: Double(index), analysisGeneration: 1, sourceEpoch: epoch, startsStream: false
                ))
            }
            done.store(true, ordering: .releasing)
            writer.leave()
        }
        var last = Float(0)
        var accepted = 0
        func consume(_ batch: VideoAudioSampleRing.Batch) {
            precondition(batch.left[0] > last)
            precondition(batch.left.allSatisfy { $0 == batch.left[0] })
            precondition(batch.right == batch.left)
            last = batch.left[0]
            accepted += 1
        }
        while !done.load(ordering: .acquiring) { ring.drain(consume) }
        writer.wait()
        ring.drain(consume)
        precondition(accepted > 0)
        print("ringInputs=20000; acceptedWholeSlots=\(accepted)")
    }
}
