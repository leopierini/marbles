import Foundation

/// Brown noise in stereo, shaped by a `BrownTuning`. Each ear has its own generator; `width` then mixes them, and the
/// result is scaled to the level `GeneratorFactory.brownGain` gives, times the trim. With the textbook tuning it
/// renders exactly what `StereoNoise<BrownNoise>` did: no mixing, a trim of 1.
///
/// The ears are mixed as mid and side, M = (a + b)/√2 and S = (a − b)/√2, with L = cM + sS and R = cM − sS, c² = 1 − w/2
/// and s² = w/2. Since a and b are independent and equally loud, each ear keeps its level (c² + s² = 1) and the
/// correlation between the ears is c² − s² = 1 − w. Expanded: L = p·a + q·b and R = q·a + p·b, p = (c + s)/√2 and
/// q = (c − s)/√2. At width 0, p equals q and the ears are identical sample for sample.
struct TunedBrownNoise: StereoGenerator {
    private var left: BrownNoise
    private var right: BrownNoise
    private let mixes: Bool
    private let p: Float
    private let q: Float
    private let gain: Float

    init(sampleRate: Double, leftSeed: UInt64, rightSeed: UInt64, tuning: BrownTuning) {
        let t = tuning.clamped
        let ear = { (seed: UInt64) in
            BrownNoise(sampleRate: sampleRate, seed: seed, highPassHz: t.highPassHz, lowPassHz: t.lowPassHz,
                       lowPassPoles: t.lowPassPoles)
        }
        left = ear(leftSeed)
        right = ear(rightSeed)
        mixes = t.width < 1
        let c = (1 - t.width / 2).squareRoot(), s = (t.width / 2).squareRoot()
        p = Float((c + s) / 2.0.squareRoot())
        q = Float((c - s) / 2.0.squareRoot())
        gain = Float(GeneratorFactory.brownGain(for: left, sampleRate: sampleRate) * pow(10, t.trimDB / 20))
    }

    mutating func render(left leftOut: UnsafeMutablePointer<Float>, right rightOut: UnsafeMutablePointer<Float>, frames: Int) {
        if mixes {
            for i in 0..<frames {
                let a = left.next(), b = right.next()
                leftOut[i] = (p * a + q * b) * gain
                rightOut[i] = (q * a + p * b) * gain
            }
        } else {
            for i in 0..<frames {
                leftOut[i] = left.next() * gain
                rightOut[i] = right.next() * gain
            }
        }
    }
}
