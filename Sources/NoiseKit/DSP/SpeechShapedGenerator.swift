import Foundation

/// Speech-shaped noise: white noise filtered so that its one-third-octave band levels follow the long-term
/// average speech spectrum in `SpeechSpectrum`.
///
/// Level convention, as for white, pink and brown: the 1 kHz band has the spectral density of unit-variance white
/// noise sampled at 48 kHz. Loudness between sounds is aligned by `GeneratorFactory`.
public struct SpeechShapedNoise: MonoGenerator {
    private var white: WhiteNoise
    private var equalizer: SpeechEqualizer

    public init(sampleRate: Double, seed: UInt64) {
        self.init(sampleRate: sampleRate, seed: seed, equalizer: SpeechEqualizer(sampleRate: sampleRate))
    }

    init(sampleRate: Double, seed: UInt64, equalizer: SpeechEqualizer) {
        white = WhiteNoise(sampleRate: sampleRate, seed: seed)
        self.equalizer = equalizer
    }

    public mutating func next() -> Float {
        Float(equalizer.process(Double(white.next())))
    }
}

extension SpeechShapedNoise: SpectralDensity {
    func powerSpectralDensity(at frequency: Double, sampleRate: Double) -> Double {
        white.powerSpectralDensity(at: frequency, sampleRate: sampleRate) * equalizer.powerGain(at: frequency, sampleRate: sampleRate)
    }
}

/// A graphic equalizer: one peaking biquad per band of `SpeechSpectrum`, in cascade.
///
/// The table gives power per one-third-octave band. A band is 0.23 × its centre wide, so the spectral density the
/// filter must give white noise in band k is level_k − 10 log10(centre_k), up to a constant. Outside the table's
/// range the cascade returns to its base gain, which is set to the density of the top (16 kHz) band: the spectrum
/// continues flat above it and falls back towards that level below 63 Hz.
///
/// Neighbouring peaking filters overlap, so their gains are not the band targets. They are found by iteration at
/// init: the exact response of the cascade is averaged over each band (power, over 17 log-spaced points weighted
/// by frequency, as a band measurement integrates it), and each gain is moved by half its band's error until the
/// largest error is under 0.005 dB. This takes 33 rounds and leaves the band levels, recomputed on a 129-point grid,
/// within 0.15 dB of the table at every rate from 16 kHz to 192 kHz. Bands whose upper edge is above 0.45 × the
/// sample rate are left out, so low device rates (16 or 24 kHz Bluetooth headsets) still work.
struct SpeechEqualizer {
    /// Fixed inline storage, one section per table band, so `process` cannot allocate.
    typealias SectionStorage = (
        Biquad, Biquad, Biquad, Biquad, Biquad, Biquad, Biquad, Biquad, Biquad, Biquad,
        Biquad, Biquad, Biquad, Biquad, Biquad, Biquad, Biquad, Biquad, Biquad, Biquad,
        Biquad, Biquad, Biquad, Biquad, Biquad
    )
    static let capacity = 25
    /// Q of each peaking filter: about half an octave wide at -3 dB from its peak, so neighbours overlap smoothly.
    static let q = 3.0

    private var sections: SectionStorage
    private let count: Int
    private var gain: Double

    init(sampleRate: Double) {
        precondition(SpeechSpectrum.centers.count == Self.capacity, "SpeechEqualizer: storage must match the table")
        let bands = SpeechSpectrum.centers.indices.filter { SpeechSpectrum.centers[$0] * pow(2, 1.0 / 6) < 0.45 * sampleRate }
        let centers = bands.map { SpeechSpectrum.centers[$0] }
        let density = bands.map { SpeechSpectrum.levelsDB[$0] - 10 * log10(SpeechSpectrum.centers[$0]) }
        let base = SpeechSpectrum.levelsDB.last! - 10 * log10(SpeechSpectrum.centers.last!)
        let gainsDB = Self.fitGains(centers: centers, targetsDB: density.map { $0 - base }, sampleRate: sampleRate)

        let identity = Biquad(b0: 1, b1: 0, b2: 0, a1: 0, a2: 0) // slots past `count` never run
        sections = (identity, identity, identity, identity, identity, identity, identity, identity, identity, identity,
                    identity, identity, identity, identity, identity, identity, identity, identity, identity, identity,
                    identity, identity, identity, identity, identity)
        count = centers.count
        for k in centers.indices {
            let section = Peaking(center: centers[k], gainDB: gainsDB[k], q: Self.q, sampleRate: sampleRate).biquad
            Self.withSections(&sections) { $0[k] = section }
        }
        gain = 1

        // Normalise: mean power gain 1 across the 1 kHz band, where all the noises share their density.
        let reference = Self.bandGrid(center: NoiseLevel.referenceFrequency, sampleRate: sampleRate)
        let meanPower = reference.reduce(0) { $0 + powerGain(at: $1.frequency, sampleRate: sampleRate) * $1.frequency }
            / reference.reduce(0) { $0 + $1.frequency }
        gain = 1 / meanPower.squareRoot()
    }

    mutating func process(_ x: Double) -> Double {
        let n = count
        return Self.withSections(&sections) { section in
            var y = x
            for k in 0..<n { y = section[k].process(y) }
            return y
        } * gain
    }

    func powerGain(at frequency: Double, sampleRate: Double) -> Double {
        var sections = self.sections
        return Self.withSections(&sections) { section in
            (0..<count).reduce(1.0) { $0 * section[$1].powerGain(at: frequency, sampleRate: sampleRate) }
        } * gain * gain
    }

    private static func withSections<R>(_ sections: inout SectionStorage, _ body: (UnsafeMutablePointer<Biquad>) -> R) -> R {
        withUnsafeMutablePointer(to: &sections) { tuple in
            tuple.withMemoryRebound(to: Biquad.self, capacity: capacity) { body($0) }
        }
    }

    // MARK: - Design

    /// A frequency inside a band, with the cosines and sines the response formula needs.
    private struct GridPoint {
        let frequency, cos1, sin1, cos2, sin2: Double
    }

    /// 17 log-spaced points from centre × 2^(-1/6) to centre × 2^(1/6).
    private static func bandGrid(center: Double, sampleRate: Double) -> [GridPoint] {
        let points = 17
        return (0..<points).map { i in
            let f = center * pow(2, (Double(i) / Double(points - 1) - 0.5) / 3)
            let w = 2 * Double.pi * f / sampleRate
            return GridPoint(frequency: f, cos1: cos(w), sin1: sin(w), cos2: cos(2 * w), sin2: sin(2 * w))
        }
    }

    /// Peaking gains (dB) that make the cascade's band-averaged power response equal `targetsDB`.
    private static func fitGains(centers: [Double], targetsDB: [Double], sampleRate: Double) -> [Double] {
        let grids = centers.map { bandGrid(center: $0, sampleRate: sampleRate) }
        var gains = targetsDB
        for _ in 0..<200 {
            let filters = zip(centers, gains).map { Peaking(center: $0, gainDB: $1, q: q, sampleRate: sampleRate) }
            var largestError = 0.0
            for k in centers.indices {
                var power = 0.0, weight = 0.0
                for p in grids[k] {
                    power += filters.reduce(1.0) { $0 * $1.powerGain(p) } * p.frequency
                    weight += p.frequency
                }
                let error = targetsDB[k] - 10 * log10(power / weight)
                gains[k] += 0.5 * error
                largestError = max(largestError, abs(error))
            }
            if largestError < 0.005 { break }
        }
        return gains
    }

    /// Peaking equalizer section from the Audio EQ Cookbook (R. Bristow-Johnson): unity far from the centre,
    /// `gainDB` at it. Its a1 equals b1. The coefficients are kept unnormalised (a0 ≠ 1) so the design loop can
    /// evaluate the response from the grid's precomputed cosines and sines.
    private struct Peaking {
        let b0, b1, b2, a0, a2: Double

        init(center: Double, gainDB: Double, q: Double, sampleRate: Double) {
            let a = pow(10, gainDB / 40)
            let w0 = 2 * Double.pi * center / sampleRate
            let alpha = sin(w0) / (2 * q)
            (b0, b1, b2) = (1 + alpha * a, -2 * cos(w0), 1 - alpha * a)
            (a0, a2) = (1 + alpha / a, 1 - alpha / a)
        }

        var biquad: Biquad {
            Biquad(b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: b1 / a0, a2: a2 / a0)
        }

        func powerGain(_ p: GridPoint) -> Double {
            let numeratorRe = b0 + b1 * p.cos1 + b2 * p.cos2, numeratorIm = b1 * p.sin1 + b2 * p.sin2
            let denominatorRe = a0 + b1 * p.cos1 + a2 * p.cos2, denominatorIm = b1 * p.sin1 + a2 * p.sin2
            return (numeratorRe * numeratorRe + numeratorIm * numeratorIm)
                / (denominatorRe * denominatorRe + denominatorIm * denominatorIm)
        }
    }
}
