import Foundation

/// A source of mono samples, one per call.
/// `next()` must be real-time safe: no allocation, no locks, no Objective-C, no I/O.
public protocol MonoGenerator {
    mutating func next() -> Float
}

/// Level convention shared by white, pink and brown noise. At 1 kHz each has the spectral density of
/// unit-variance white noise sampled at 48 kHz, whatever the actual sample rate, so the audible band
/// sounds the same on every device. Loudness between sounds is aligned later, by `GeneratorFactory`.
enum NoiseLevel {
    static let referenceSampleRate = 48_000.0
    static let referenceFrequency = 1000.0
}

/// Gaussian white noise: flat power spectral density (0 dB per octave) up to Nyquist.
public struct WhiteNoise: MonoGenerator {
    private var random: RandomSource
    private let scale: Float

    public init(sampleRate: Double, seed: UInt64) {
        random = RandomSource(seed: seed)
        // Density of white noise is variance / (sampleRate / 2): scale the variance with the rate to keep it fixed.
        scale = Float((sampleRate / NoiseLevel.referenceSampleRate).squareRoot())
    }

    public mutating func next() -> Float {
        random.gaussian() * scale
    }
}

/// Pink noise: power spectral density falls 3.01 dB per octave (1/f), from 5 Hz to Nyquist.
public struct PinkNoise: MonoGenerator {
    private var white: WhiteNoise
    private var slope: SlopeFilter

    public init(sampleRate: Double, seed: UInt64) {
        white = WhiteNoise(sampleRate: sampleRate, seed: seed)
        slope = SlopeFilter(sampleRate: sampleRate, exponent: 0.5, lowestCorner: 5, topCornerFraction: 0.55)
    }

    public mutating func next() -> Float {
        Float(slope.process(Double(white.next())))
    }
}

/// Brown noise: power spectral density falls 6.02 dB per octave (1/f²) above 20 Hz.
/// Below 20 Hz a second-order high-pass removes the infrasonic build-up that would only move speaker cones.
public struct BrownNoise: MonoGenerator {
    private var white: WhiteNoise
    private var slope: SlopeFilter
    private var highPass: Biquad
    /// The tuning's extra low-pass, if any.
    private var lowPass: Biquad?

    public init(sampleRate: Double, seed: UInt64) {
        self.init(sampleRate: sampleRate, seed: seed, highPassHz: 20, lowPassHz: nil, lowPassPoles: 2)
    }

    /// Brown noise shaped by a `BrownTuning`: the rumble filter's corner moved to `highPassHz`, and, with a
    /// `lowPassHz`, a Butterworth low-pass of `lowPassPoles` poles (1 or 2) after it. The low-pass corner is kept
    /// below 0.45 × the sample rate, where the bilinear transform still maps it.
    init(sampleRate: Double, seed: UInt64, highPassHz: Double, lowPassHz: Double?, lowPassPoles: Int) {
        white = WhiteNoise(sampleRate: sampleRate, seed: seed)
        slope = SlopeFilter(sampleRate: sampleRate, exponent: 1, lowestCorner: 2, topCornerFraction: 0.45)
        highPass = Biquad.butterworthHighPass(cutoff: highPassHz, sampleRate: sampleRate)
        lowPass = lowPassHz.map { corner in
            let cutoff = min(corner, 0.45 * sampleRate)
            return lowPassPoles == 1 ? Biquad.butterworthLowPass1(cutoff: cutoff, sampleRate: sampleRate)
                                     : Biquad.butterworthLowPass2(cutoff: cutoff, sampleRate: sampleRate)
        }
    }

    public mutating func next() -> Float {
        let y = highPass.process(slope.process(Double(white.next())))
        guard lowPass != nil else { return Float(y) }
        return Float(lowPass!.process(y))
    }
}

// MARK: - Filters

/// Turns white noise into noise whose amplitude spectrum falls as f^(-exponent), so its power spectral
/// density falls 6.02 × exponent dB per octave, from `lowestCorner` up to Nyquist; flat below `lowestCorner`.
///
/// It is a cascade of first-order shelving sections, about one per octave. Each section drops the level by
/// the same amount, so together they make a straight line on a log-frequency axis. Every corner is computed
/// from the sample rate: the poles are spaced geometrically from `lowestCorner` to `topCornerFraction` × Nyquist
/// and mapped with the bilinear transform (each pole pre-warped), and each zero sits r^exponent above its pole
/// on the warped axis, r being the pole spacing. Placing the top pole at a fixed fraction of Nyquist keeps the
/// error near Nyquist the same at every rate; the two fractions used here were found by scanning the exact
/// response at 44.1, 48, 96 and 192 kHz, and keep it within 0.35 dB of the ideal line from 40 Hz to 20 kHz.
/// The gain is normalised to 1 at 1 kHz, where all three noises share their level.
struct SlopeFilter {
    /// Fixed inline storage for the sections: enough for one per octave from 2 Hz to Nyquist at 384 kHz.
    /// A homogeneous tuple is laid out like a C array, so there is nothing to allocate or copy on write.
    typealias SectionStorage = (
        ShelfSection, ShelfSection, ShelfSection, ShelfSection, ShelfSection,
        ShelfSection, ShelfSection, ShelfSection, ShelfSection, ShelfSection,
        ShelfSection, ShelfSection, ShelfSection, ShelfSection, ShelfSection,
        ShelfSection, ShelfSection, ShelfSection, ShelfSection, ShelfSection
    )
    static let capacity = 20

    private var sections: SectionStorage
    private let count: Int
    private let gain: Double

    init(sampleRate: Double, exponent: Double, lowestCorner: Double, topCornerFraction: Double) {
        let topCorner = topCornerFraction * sampleRate / 2
        let n = Int(log2(topCorner / lowestCorner).rounded()) + 1
        precondition(n >= 2 && n <= Self.capacity, "SlopeFilter: sample rate \(sampleRate) Hz out of range")
        let spacing = pow(topCorner / lowestCorner, 1 / Double(n - 1))

        let identity = ShelfSection(pole: 1, zero: 1) // b0 = 1, b1 = a1 = 0: passes samples unchanged; slots past `count` never run
        sections = (identity, identity, identity, identity, identity, identity, identity, identity, identity, identity,
                    identity, identity, identity, identity, identity, identity, identity, identity, identity, identity)
        count = n

        let warpedReference = tan(Double.pi * NoiseLevel.referenceFrequency / sampleRate)
        var gainAtReference = 1.0
        for k in 0..<n {
            let pole = tan(Double.pi * lowestCorner * pow(spacing, Double(k)) / sampleRate)
            let zero = pole * pow(spacing, exponent)
            gainAtReference *= ShelfSection.magnitude(pole: pole, zero: zero, warpedFrequency: warpedReference)
            Self.withSections(&sections) { $0[k] = ShelfSection(pole: pole, zero: zero) }
        }
        gain = 1 / gainAtReference
    }

    mutating func process(_ x: Double) -> Double {
        let n = count
        return Self.withSections(&sections) { section in
            var y = x
            for k in 0..<n { y = section[k].process(y) }
            return y
        } * gain
    }

    private static func withSections<R>(_ sections: inout SectionStorage, _ body: (UnsafeMutablePointer<ShelfSection>) -> R) -> R {
        withUnsafeMutablePointer(to: &sections) { tuple in
            tuple.withMemoryRebound(to: ShelfSection.self, capacity: capacity) { body($0) }
        }
    }
}

/// First-order shelf (s + zero) / (s + pole) on the pre-warped axis Ω = tan(πf / sampleRate),
/// discretised with the bilinear transform; transposed direct form II.
struct ShelfSection {
    private var b0: Double
    private var b1: Double
    private var a1: Double
    private var state = 0.0

    init(pole: Double, zero: Double) {
        let norm = 1 / (1 + pole)
        b0 = (1 + zero) * norm
        b1 = (zero - 1) * norm
        a1 = (pole - 1) * norm
    }

    static func magnitude(pole: Double, zero: Double, warpedFrequency w: Double) -> Double {
        ((w * w + zero * zero) / (w * w + pole * pole)).squareRoot()
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + state
        state = b1 * x - a1 * y
        return y
    }
}

/// Second-order section, transposed direct form II.
struct Biquad {
    private let b0, b1, b2, a1, a2: Double
    private var z1 = 0.0
    private var z2 = 0.0

    /// Butterworth high-pass, bilinear transform with the cutoff pre-warped (-3 dB at `cutoff`, 12 dB per octave below).
    static func butterworthHighPass(cutoff: Double, sampleRate: Double) -> Biquad {
        let k = tan(Double.pi * cutoff / sampleRate)
        let norm = 1 / (1 + 2.0.squareRoot() * k + k * k)
        return Biquad(b0: norm, b1: -2 * norm, b2: norm,
                      a1: 2 * (k * k - 1) * norm, a2: (1 - 2.0.squareRoot() * k + k * k) * norm)
    }

    /// First-order Butterworth low-pass (-3 dB at `cutoff`, 6 dB per octave above), bilinear transform with the
    /// cutoff pre-warped; b2 and a2 are 0.
    static func butterworthLowPass1(cutoff: Double, sampleRate: Double) -> Biquad {
        let k = tan(Double.pi * cutoff / sampleRate)
        let norm = 1 / (1 + k)
        return Biquad(b0: k * norm, b1: k * norm, b2: 0, a1: (k - 1) * norm, a2: 0)
    }

    /// Second-order Butterworth low-pass (-3 dB at `cutoff`, 12 dB per octave above), bilinear transform with the
    /// cutoff pre-warped.
    static func butterworthLowPass2(cutoff: Double, sampleRate: Double) -> Biquad {
        let k = tan(Double.pi * cutoff / sampleRate)
        let norm = 1 / (1 + 2.0.squareRoot() * k + k * k)
        return Biquad(b0: k * k * norm, b1: 2 * k * k * norm, b2: k * k * norm,
                      a1: 2 * (k * k - 1) * norm, a2: (1 - 2.0.squareRoot() * k + k * k) * norm)
    }

    init(b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        (self.b0, self.b1, self.b2, self.a1, self.a2) = (b0, b1, b2, a1, a2)
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
}

// MARK: - Exact output spectra

/// One-sided power spectral density per hertz of a generator's output, computed from its filter coefficients.
/// `GeneratorFactory` integrates it under the A-weighting curve to align the sounds' levels; it is never
/// called while rendering.
protocol SpectralDensity {
    func powerSpectralDensity(at frequency: Double, sampleRate: Double) -> Double
}

extension WhiteNoise: SpectralDensity {
    /// Variance scale² spread evenly over 0 ... sampleRate / 2: 2 / 48 000 per hertz at every rate.
    func powerSpectralDensity(at frequency: Double, sampleRate: Double) -> Double {
        2 * Double(scale) * Double(scale) / sampleRate
    }
}

extension PinkNoise: SpectralDensity {
    func powerSpectralDensity(at frequency: Double, sampleRate: Double) -> Double {
        white.powerSpectralDensity(at: frequency, sampleRate: sampleRate) * slope.powerGain(at: frequency, sampleRate: sampleRate)
    }
}

extension BrownNoise: SpectralDensity {
    func powerSpectralDensity(at frequency: Double, sampleRate: Double) -> Double {
        let density = white.powerSpectralDensity(at: frequency, sampleRate: sampleRate)
            * slope.powerGain(at: frequency, sampleRate: sampleRate)
            * highPass.powerGain(at: frequency, sampleRate: sampleRate)
        guard let lowPass else { return density }
        return density * lowPass.powerGain(at: frequency, sampleRate: sampleRate)
    }
}

extension SlopeFilter {
    func powerGain(at frequency: Double, sampleRate: Double) -> Double {
        var sections = self.sections
        return Self.withSections(&sections) { section in
            (0..<count).reduce(1.0) { $0 * section[$1].powerGain(at: frequency, sampleRate: sampleRate) }
        } * gain * gain
    }
}

extension ShelfSection {
    /// |H(e^jω)|² of (b0 + b1 z⁻¹) / (1 + a1 z⁻¹).
    func powerGain(at frequency: Double, sampleRate: Double) -> Double {
        let w = 2 * Double.pi * frequency / sampleRate
        let (c, s) = (cos(w), sin(w))
        let numerator = (b0 + b1 * c) * (b0 + b1 * c) + (b1 * s) * (b1 * s)
        let denominator = (1 + a1 * c) * (1 + a1 * c) + (a1 * s) * (a1 * s)
        return numerator / denominator
    }
}

extension Biquad {
    /// |H(e^jω)|² of (b0 + b1 z⁻¹ + b2 z⁻²) / (1 + a1 z⁻¹ + a2 z⁻²).
    func powerGain(at frequency: Double, sampleRate: Double) -> Double {
        let w = 2 * Double.pi * frequency / sampleRate
        let (c1, s1, c2, s2) = (cos(w), sin(w), cos(2 * w), sin(2 * w))
        let numeratorRe = b0 + b1 * c1 + b2 * c2, numeratorIm = b1 * s1 + b2 * s2
        let denominatorRe = 1 + a1 * c1 + a2 * c2, denominatorIm = a1 * s1 + a2 * s2
        return (numeratorRe * numeratorRe + numeratorIm * numeratorIm)
            / (denominatorRe * denominatorRe + denominatorIm * denominatorIm)
    }
}
