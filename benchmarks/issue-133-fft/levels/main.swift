import Foundation

let reference = ReferenceFFT()
let updated = SpectrumFFT()
let lengths = [512, 800, 1_600, 4_800, 8_192, 16_384, 16_384, 65_536, 131_072, 1_024]
var generator: UInt64 = 1
var compared = 0
var differing = 0
var worst = Float.zero
for rate: Float in [44_100, 48_000, 96_000, 192_000] {
    for bands in [8, 16, 32] {
        for length in lengths {
            let left: [Float] = (0..<length).map { sample in
                let time = Double(sample) / Double(rate)
                return Float(0.09 * sin(2 * .pi * 27 * time) + 0.18 * cos(2 * .pi * 650 * time))
            }
            let right: [Float] = (0..<length).map { _ in
                generator = generator &* 6364136223846793005 &+ 1
                return Float(Int32(truncatingIfNeeded: generator >> 32)) / Float(Int32.max) * 0.3
            }
            for input in [left, right, [Float](repeating: 0, count: length)] {
                let before = reference.bandLevels(for: input, sampleRate: rate, bandCount: bands)
                let after = updated.bandLevels(for: input, sampleRate: rate, bandCount: bands)
                precondition(before.count == bands && after.count == bands)
                for (a, b) in zip(before, after) {
                    precondition(a.isFinite && b.isFinite)
                    worst = max(worst, abs(a - b))
                    compared += 1
                    if a.bitPattern != b.bitPattern { differing += 1 }
                }
            }
        }
    }
}
print("Compared", compared, "band levels. Bitwise differences:", differing, "maximum absolute difference:", worst)
precondition(worst < 0.000001)
