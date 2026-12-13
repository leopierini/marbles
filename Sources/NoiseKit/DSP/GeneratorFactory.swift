import Foundation

/// A source of stereo audio, rendered a block at a time.
/// `render` must be real-time safe: no allocation, no locks, no Objective-C, no I/O.
public protocol StereoGenerator {
    mutating func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int)
}

/// The one place the five sounds are made, all at the same A-weighted level.
///
/// Each sound's A-weighted level is computed exactly when it is made, from the power spectral density its filters
/// give (noise) or from its amplitude (tones), weighted by the IEC 61672 A curve and integrated up to 20 kHz or
/// Nyquist, whichever is lower: content above 20 kHz is inaudible and does not count. The sound is then scaled to
/// `referenceLevelDBA`. Levels are in dB relative to a mean square of 1, per channel.
public enum GeneratorFactory {
    /// The highest whole-decibel level at which no sound peaks above 0.9 over 60 s at 48 kHz, whatever the seed
    /// (tested with seeds 1-20 for brown, 1-3 for the others). Brown noise sets it: most of its power is below
    /// 100 Hz, where the A curve discounts it, so it needs the largest samples for a given A-weighted level.
    /// At -28 dB five of the 20 seeds took brown above 0.9 (up to 0.95); at -29 dB its largest peak is 0.85.
    public static let referenceLevelDBA = -29.0

    /// `brown` shapes the brown noise only; the shipped app always passes `BrownTuning.standard`.
    public static func make(_ id: SoundID, sampleRate: Double, seed: UInt64, brown: BrownTuning = .standard) -> any StereoGenerator {
        // One independent generator per ear. Seeds 2s and 2s + 1 differ, so RandomSource's SplitMix64 seeding
        // gives the two ears unrelated sequences.
        let (left, right) = (seed &* 2, seed &* 2 &+ 1)
        switch id {
        case .speechShaped:
            // Fit the filters once. Each channel gets a value copy with its own delay lines.
            let eq = SpeechEqualizer(sampleRate: sampleRate)
            return StereoNoise(left: SpeechShapedNoise(sampleRate: sampleRate, seed: left, equalizer: eq),
                               right: SpeechShapedNoise(sampleRate: sampleRate, seed: right, equalizer: eq),
                               sampleRate: sampleRate)
        case .white:
            return StereoNoise(left: WhiteNoise(sampleRate: sampleRate, seed: left),
                               right: WhiteNoise(sampleRate: sampleRate, seed: right), sampleRate: sampleRate)
        case .pink:
            return StereoNoise(left: PinkNoise(sampleRate: sampleRate, seed: left),
                               right: PinkNoise(sampleRate: sampleRate, seed: right), sampleRate: sampleRate)
        case .brown:
            return TunedBrownNoise(sampleRate: sampleRate, leftSeed: left, rightSeed: right, tuning: brown)
        case .binaural:
            // Both tones get the same amplitude, set so that the mean of the two ears' A-weighted powers is the
            // reference (the A curve differs by about 0.1 dB between 400 and 416 Hz).
            let weighting = (aWeighting(BinauralGenerator.leftHz) + aWeighting(BinauralGenerator.rightHz)) / 2
            let meanSquare = referencePower / weighting
            return BinauralGenerator(sampleRate: sampleRate, amplitude: (2 * meanSquare).squareRoot())
        }
    }

    private static var referencePower: Double { pow(10, referenceLevelDBA / 10) }

    private static func aWeighting(_ frequency: Double) -> Double {
        SpectrumAnalyzer.aWeightingPowerGain(frequency)
    }

    /// Gain that brings a noise generator to the reference level.
    fileprivate static func gain(for generator: some SpectralDensity, sampleRate: Double) -> Float {
        Float((referencePower / aWeightedPower(of: generator, sampleRate: sampleRate)).squareRoot())
    }

    /// The highest unweighted level, in dB relative to a mean square of 1, that the level alignment gives a brown
    /// noise. Textbook brown at the reference level sits at -15.85 dB (-15.82 at 96 kHz), under it, so it is aligned
    /// as before; the ceiling is that level rounded up to half a decibel. A tuned brown with its highs cut has less
    /// A-weighted power for the same samples, and aligning it in dB(A) would push its samples past full scale (with
    /// the low-pass at 400 Hz, to -10.3 dB unweighted): its gain stops at this ceiling instead, which leaves it
    /// quieter in dB(A) than the other sounds. Peaks follow the unweighted level, so they stay about where textbook
    /// brown's are. At 48 kHz, with the rumble filter at 20 Hz, the ceiling takes effect once a two-pole low-pass is
    /// below about 4 kHz (a one-pole one below about 5.3 kHz); with it at 40 Hz, below about 700 Hz; at 80 Hz, only a
    /// two-pole low-pass below about 300 Hz. At the far end (two poles at 200 Hz, rumble at 20 Hz) the brown is
    /// about 9 dB(A) under the reference.
    static let brownCeilingDB = -15.5

    /// Gain that brings a brown noise to the reference level, or to `brownCeilingDB` unweighted if that is lower.
    static func brownGain(for ear: BrownNoise, sampleRate: Double) -> Double {
        let aligned = (referencePower / aWeightedPower(of: ear, sampleRate: sampleRate)).squareRoot()
        let ceiling = (pow(10, brownCeilingDB / 10) / unweightedPower(of: ear, sampleRate: sampleRate)).squareRoot()
        return min(aligned, ceiling)
    }

    /// ∫ density df from 1 Hz to Nyquist, trapezoids on a log-spaced grid of 2000 points: the mean square.
    static func unweightedPower(of generator: some SpectralDensity, sampleRate: Double) -> Double {
        let lower = 1.0, upper = sampleRate / 2
        let points = 2000
        let ratio = pow(upper / lower, 1 / Double(points - 1))
        var power = 0.0
        var f = lower
        var previous = generator.powerSpectralDensity(at: f, sampleRate: sampleRate)
        for _ in 1..<points {
            let next = f * ratio
            let value = generator.powerSpectralDensity(at: next, sampleRate: sampleRate)
            power += (value + previous) / 2 * (next - f)
            (f, previous) = (next, value)
        }
        return power
    }

    /// ∫ density × A-weighting df from 10 Hz to min(20 kHz, Nyquist), trapezoids on a log-spaced grid of 2000 points.
    /// Below 10 Hz the A curve is under -70 dB, so nothing there counts.
    private static func aWeightedPower(of generator: some SpectralDensity, sampleRate: Double) -> Double {
        let lower = 10.0, upper = min(20_000, sampleRate / 2)
        let points = 2000
        let ratio = pow(upper / lower, 1 / Double(points - 1))
        var power = 0.0
        var f = lower
        var previous = generator.powerSpectralDensity(at: f, sampleRate: sampleRate) * aWeighting(f)
        for _ in 1..<points {
            let next = f * ratio
            let value = generator.powerSpectralDensity(at: next, sampleRate: sampleRate) * aWeighting(next)
            power += (value + previous) / 2 * (next - f)
            (f, previous) = (next, value)
        }
        return power
    }
}

/// Two independent noise generators, one per ear, scaled to the reference level.
struct StereoNoise<Noise: MonoGenerator & SpectralDensity>: StereoGenerator {
    private var left: Noise
    private var right: Noise
    private let gain: Float

    init(left: Noise, right: Noise, sampleRate: Double) {
        self.left = left
        self.right = right
        gain = GeneratorFactory.gain(for: left, sampleRate: sampleRate)
    }

    mutating func render(left leftOut: UnsafeMutablePointer<Float>, right rightOut: UnsafeMutablePointer<Float>, frames: Int) {
        for i in 0..<frames {
            leftOut[i] = left.next() * gain
            rightOut[i] = right.next() * gain
        }
    }
}
