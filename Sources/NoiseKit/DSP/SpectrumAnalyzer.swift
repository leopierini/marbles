import Accelerate
import Foundation

/// Measures signals: power spectral density by Welch's method (Hann window, 50 % overlap, averaged
/// periodograms), band levels, spectral slope, A-weighted level and the frequency of a pure tone.
/// Levels are in dB relative to a mean square of 1, so a full-scale sine is -3.01 dB.
/// Analysis tool for tests and verification; not for the render path.
public enum SpectrumAnalyzer {
    /// Power in each band, in dB. Band `i` spans `centers[i]` × 2^(±fractionOfOctave / 2).
    /// The analysis resolution follows the narrowest band: bins at most an eighth of its width,
    /// as long as the signal is long enough.
    public static func bandLevelsDB(_ x: [Float], sampleRate: Double, centers: [Double], fractionOfOctave: Double) -> [Double] {
        let edges = centers.map { ($0 * pow(2, -fractionOfOctave / 2), $0 * pow(2, fractionOfOctave / 2)) }
        let narrowest = edges.map { $0.1 - $0.0 }.min() ?? sampleRate
        let psd = powerSpectralDensity(x, sampleRate: sampleRate, binWidthAtMost: narrowest / 8)
        return edges.map { lower, upper in
            10 * log10(bandPower(psd, from: lower, to: upper))
        }
    }

    /// Slope of the power spectral density (per hertz) in dB per octave, fitted by least squares to the
    /// octave bands centred on `from`, 2 × `from`, ... up to `to`. White noise gives 0, pink -3.01, brown -6.02.
    public static func slopeDBPerOctave(_ x: [Float], sampleRate: Double, from: Double, to: Double) -> Double {
        precondition(from > 0 && to > from, "slopeDBPerOctave needs 0 < from < to")
        var centers: [Double] = []
        var c = from
        while c <= to * (1 + 1e-9) {
            centers.append(c)
            c *= 2
        }
        precondition(centers.count >= 2, "slopeDBPerOctave needs at least two octave bands")
        let levels = bandLevelsDB(x, sampleRate: sampleRate, centers: centers, fractionOfOctave: 1)
        // Band power / bandwidth = density per hertz; an octave band is centre × (√2 - 1/√2) = centre / √2 wide.
        let octaves = centers.map { log2($0) }
        let densities = zip(levels, centers).map { level, center in level - 10 * log10(center / 2.0.squareRoot()) }
        let meanX = octaves.reduce(0, +) / Double(octaves.count)
        let meanY = densities.reduce(0, +) / Double(densities.count)
        let covariance = zip(octaves, densities).reduce(0) { $0 + ($1.0 - meanX) * ($1.1 - meanY) }
        let variance = octaves.reduce(0) { $0 + ($1 - meanX) * ($1 - meanX) }
        return covariance / variance
    }

    /// A-weighted level in dB (IEC 61672 curve, 0 dB at 1 kHz), relative to a mean square of 1.
    public static func aWeightedLevelDB(_ x: [Float], sampleRate: Double) -> Double {
        let psd = powerSpectralDensity(x, sampleRate: sampleRate, binWidthAtMost: 4)
        var power = 0.0
        for (k, density) in psd.density.enumerated() {
            power += density * psd.binWidth * aWeightingPowerGain(Double(k) * psd.binWidth)
        }
        return 10 * log10(power)
    }

    /// Frequency of the strongest spectral peak: Hann window over the whole signal, zero-padded to at least
    /// twice its length, peak bin refined by a parabola through the log magnitudes of it and its neighbours.
    public static func toneFrequency(_ x: [Float], sampleRate: Double) -> Double {
        precondition(x.count >= 4, "toneFrequency needs at least four samples")
        let n = nextPowerOfTwo(2 * x.count)
        var frame = [Double](repeating: 0, count: n)
        let window = hannWindow(x.count)
        frame.withUnsafeMutableBufferPointer { out in
            vDSP_vspdp(x, 1, out.baseAddress!, 1, vDSP_Length(x.count))
            vDSP_vmulD(out.baseAddress!, 1, window, 1, out.baseAddress!, 1, vDSP_Length(x.count))
        }
        let power = FFT(length: n).powerSpectrum(frame)
        var peak = 1
        for k in 1..<(n / 2) where power[k] > power[peak] { peak = k }
        let (a, b, c) = (log(power[peak - 1]), log(power[peak]), log(power[peak + 1]))
        let denominator = a - 2 * b + c
        let offset = denominator == 0 ? 0 : 0.5 * (a - c) / denominator
        return (Double(peak) + offset) * sampleRate / Double(n)
    }

    // MARK: - Power spectral density

    struct Spectrum {
        /// One-sided density per hertz, bins 0 ... length / 2.
        var density: [Double]
        var binWidth: Double
    }

    /// Welch estimate with the shortest power-of-two segment whose bins are at most `binWidthAtMost` wide,
    /// shortened to the largest power of two that fits in the signal if the signal is shorter.
    static func powerSpectralDensity(_ x: [Float], sampleRate: Double, binWidthAtMost: Double) -> Spectrum {
        let wanted = nextPowerOfTwo(Int((sampleRate / binWidthAtMost).rounded(.up)))
        let available = x.count >= 2 ? 1 << (Int.bitWidth - 1 - x.count.leadingZeroBitCount) : 2
        let n = min(wanted, available)
        precondition(x.count >= n, "signal too short to analyse")
        let hop = n / 2
        let segments = (x.count - n) / hop + 1
        let window = hannWindow(n)
        var windowPower = 0.0
        vDSP_svesqD(window, 1, &windowPower, vDSP_Length(n))

        let fft = FFT(length: n)
        var sum = [Double](repeating: 0, count: n / 2 + 1)
        var frame = [Double](repeating: 0, count: n)
        for s in 0..<segments {
            x.withUnsafeBufferPointer { input in
                frame.withUnsafeMutableBufferPointer { out in
                    vDSP_vspdp(input.baseAddress! + s * hop, 1, out.baseAddress!, 1, vDSP_Length(n))
                    vDSP_vmulD(out.baseAddress!, 1, window, 1, out.baseAddress!, 1, vDSP_Length(n))
                }
            }
            vDSP_vaddD(sum, 1, fft.powerSpectrum(frame), 1, &sum, 1, vDSP_Length(sum.count))
        }

        // |X_k|² / (fs × Σw²) is the two-sided density; fold the negative frequencies onto the positive ones.
        var scale = 1 / (sampleRate * windowPower * Double(segments))
        var density = [Double](repeating: 0, count: sum.count)
        vDSP_vsmulD(sum, 1, &scale, &density, 1, vDSP_Length(sum.count))
        for k in 1..<(n / 2) { density[k] *= 2 }
        return Spectrum(density: density, binWidth: sampleRate / Double(n))
    }

    /// Power between two frequencies: each bin counts for the share of its width that falls inside.
    static func bandPower(_ psd: Spectrum, from lower: Double, to upper: Double) -> Double {
        let df = psd.binWidth
        let first = max(0, Int((lower / df - 0.5).rounded(.down)))
        let last = min(psd.density.count - 1, Int((upper / df + 0.5).rounded(.up)))
        guard first <= last else { return 0 }
        var power = 0.0
        for k in first...last {
            let binLow = (Double(k) - 0.5) * df
            let binHigh = (Double(k) + 0.5) * df
            let overlap = min(binHigh, upper) - max(binLow, lower)
            if overlap > 0 { power += psd.density[k] * overlap }
        }
        return power
    }

    /// IEC 61672-1 A-weighting as a power gain (normalised to 1 at 1 kHz by the +2.00 dB term).
    static func aWeightingPowerGain(_ f: Double) -> Double {
        let f2 = f * f
        let ra = (12_194.0 * 12_194.0 * f2 * f2)
            / ((f2 + 20.6 * 20.6) * ((f2 + 107.7 * 107.7) * (f2 + 737.9 * 737.9)).squareRoot() * (f2 + 12_194.0 * 12_194.0))
        return ra * ra * pow(10, 2.0 / 10)
    }

    private static func hannWindow(_ n: Int) -> [Double] {
        var window = [Double](repeating: 0, count: n)
        vDSP_hann_windowD(&window, vDSP_Length(n), Int32(vDSP_HANN_DENORM))
        return window
    }

    private static func nextPowerOfTwo(_ n: Int) -> Int {
        n <= 1 ? 1 : 1 << (Int.bitWidth - (n - 1).leadingZeroBitCount)
    }
}

/// Real FFT of a power-of-two length through vDSP, returning |X_k|² for k = 0 ... length / 2.
private final class FFT {
    let length: Int
    private let log2n: vDSP_Length
    private let setup: FFTSetupD

    init(length: Int) {
        self.length = length
        log2n = vDSP_Length(length.trailingZeroBitCount)
        setup = vDSP_create_fftsetupD(log2n, FFTRadix(kFFTRadix2))!
    }

    deinit {
        vDSP_destroy_fftsetupD(setup)
    }

    func powerSpectrum(_ frame: [Double]) -> [Double] {
        let half = length / 2
        var real = [Double](repeating: 0, count: half)
        var imag = [Double](repeating: 0, count: half)
        var power = [Double](repeating: 0, count: half + 1)
        real.withUnsafeMutableBufferPointer { re in
            imag.withUnsafeMutableBufferPointer { im in
                var split = DSPDoubleSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
                frame.withUnsafeBufferPointer { input in
                    input.baseAddress!.withMemoryRebound(to: DSPDoubleComplex.self, capacity: half) {
                        vDSP_ctozD($0, 2, &split, 1, vDSP_Length(half))
                    }
                }
                vDSP_fft_zripD(setup, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))
                // zrip returns twice the DFT and packs the real Nyquist bin into imagp[0].
                let dc = re[0], nyquist = im[0]
                power.withUnsafeMutableBufferPointer { out in
                    var bins = DSPDoubleSplitComplex(realp: re.baseAddress! + 1, imagp: im.baseAddress! + 1)
                    vDSP_zvmagsD(&bins, 1, out.baseAddress! + 1, 1, vDSP_Length(half - 1))
                    out[0] = dc * dc
                    out[half] = nyquist * nyquist
                    var quarter = 0.25
                    vDSP_vsmulD(out.baseAddress!, 1, &quarter, out.baseAddress!, 1, vDSP_Length(half + 1))
                }
            }
        }
        return power
    }
}
