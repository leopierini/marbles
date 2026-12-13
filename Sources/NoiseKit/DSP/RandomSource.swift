import Foundation

/// Seeded pseudo-random source: xoshiro256** seeded through SplitMix64.
/// The same seed always gives the same sequence. No allocation, no locks: safe in a render callback.
public struct RandomSource {
    private var s0: UInt64
    private var s1: UInt64
    private var s2: UInt64
    private var s3: UInt64
    /// Box-Muller makes Gaussian samples in pairs; the second one waits here.
    private var spareGaussian: Double?

    public init(seed: UInt64) {
        var x = seed
        func splitMix() -> UInt64 {
            x &+= 0x9E37_79B9_7F4A_7C15
            var z = x
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        s0 = splitMix()
        s1 = splitMix()
        s2 = splitMix()
        s3 = splitMix()
    }

    private mutating func nextBits() -> UInt64 {
        let result = rotate(s1 &* 5, 7) &* 9
        let t = s1 << 17
        s2 ^= s0
        s3 ^= s1
        s1 ^= s2
        s0 ^= s3
        s2 ^= t
        s3 = rotate(s3, 45)
        return result
    }

    private func rotate(_ x: UInt64, _ k: UInt64) -> UInt64 {
        (x << k) | (x >> (64 - k))
    }

    /// Uniform in -1...1.
    public mutating func uniform() -> Float {
        Float(nextBits() >> 40) * 0x1p-23 - 1
    }

    /// Standard normal: mean 0, variance 1.
    public mutating func gaussian() -> Float {
        if let spare = spareGaussian {
            spareGaussian = nil
            return Float(spare)
        }
        let u1 = (Double(nextBits() >> 11) + 1) * 0x1p-53 // (0, 1], so the logarithm is finite
        let u2 = Double(nextBits() >> 11) * 0x1p-53
        let radius = (-2 * log(u1)).squareRoot()
        let angle = 2 * Double.pi * u2
        spareGaussian = radius * sin(angle)
        return Float(radius * cos(angle))
    }
}
