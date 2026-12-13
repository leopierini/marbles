import XCTest
import NoiseKit

final class NoiseGeneratorsTests: XCTestCase {
    func testWhiteIsFlat() {
        for r in rates {
            let x = noiseSamples(.white, rate: r)
            XCTAssertEqual(SpectrumAnalyzer.slopeDBPerOctave(x, sampleRate: r, from: 125, to: 8000), 0, accuracy: 0.3, "at \(r) Hz")
        }
    }

    func testPinkFallsThreePerOctave() {
        for r in rates {
            let x = noiseSamples(.pink, rate: r)
            XCTAssertEqual(SpectrumAnalyzer.slopeDBPerOctave(x, sampleRate: r, from: 125, to: 8000), -3, accuracy: 0.5, "at \(r) Hz")
        }
    }

    func testBrownFallsSixPerOctave() {
        for r in rates {
            let x = noiseSamples(.brown, rate: r)
            XCTAssertEqual(SpectrumAnalyzer.slopeDBPerOctave(x, sampleRate: r, from: 125, to: 8000), -6, accuracy: 0.5, "at \(r) Hz")
        }
    }

    /// Spec: brown is high-passed below 20 Hz. Unfiltered brown noise (-6 dB per octave all the way down)
    /// would put about 9 dB more power in the 5 Hz octave band than in the 40 Hz one.
    /// 2^20 samples let the analyzer use bins of at most 0.44 Hz (about eight inside the 3.5-7.1 Hz band):
    /// 2^17-point segments at 44.1 and 48 kHz, averaging 15 of them, and 2^18 at 96 kHz, averaging 7.
    func testBrownHasNoEnergyBuildUpBelow20Hz() {
        for r in rates {
            let x = noiseSamples(.brown, rate: r)
            let l = SpectrumAnalyzer.bandLevelsDB(x, sampleRate: r, centers: [5, 40], fractionOfOctave: 1)
            XCTAssertLessThan(l[0], l[1], "at \(r) Hz")
        }
    }

    /// Spec: the slopes hold from 20 Hz to 20 kHz. The fit runs over the octave bands centred on 63, 126, ... 16 128 Hz,
    /// so it spans 44 Hz to 22.8 kHz, inside Nyquist at 48 and 96 kHz, the two rates it runs at.
    func testSlopesHoldOverWideRange() {
        for r in [48_000.0, 96_000] {
            let white = noiseSamples(.white, rate: r)
            let pink = noiseSamples(.pink, rate: r)
            let brown = noiseSamples(.brown, rate: r)
            XCTAssertEqual(SpectrumAnalyzer.slopeDBPerOctave(white, sampleRate: r, from: 63, to: 16200), 0, accuracy: 0.3, "white at \(r) Hz")
            XCTAssertEqual(SpectrumAnalyzer.slopeDBPerOctave(pink, sampleRate: r, from: 63, to: 16200), -3, accuracy: 0.5, "pink at \(r) Hz")
            XCTAssertEqual(SpectrumAnalyzer.slopeDBPerOctave(brown, sampleRate: r, from: 63, to: 16200), -6, accuracy: 0.5, "brown at \(r) Hz")
        }
    }

    /// Task 2's level convention: at 1 kHz white, pink and brown share their spectral density, whatever the rate.
    func testNoisesShareTheirLevelAt1kHz() {
        var whiteLevels: [Double] = []
        for r in rates {
            let level = { (x: [Float]) in
                SpectrumAnalyzer.bandLevelsDB(x, sampleRate: r, centers: [1000], fractionOfOctave: 1.0 / 3)[0]
            }
            let white = level(noiseSamples(.white, rate: r))
            XCTAssertEqual(level(noiseSamples(.pink, rate: r)), white, accuracy: 0.5, "pink at \(r) Hz")
            XCTAssertEqual(level(noiseSamples(.brown, rate: r)), white, accuracy: 0.5, "brown at \(r) Hz")
            whiteLevels.append(white)
        }
        XCTAssertLessThan(whiteLevels.max()! - whiteLevels.min()!, 0.5, "white at 1 kHz across rates: \(whiteLevels)")
    }

    func testSameSeedSameSamples() {
        for r in rates {
            XCTAssertEqual(samples(of: WhiteNoise(sampleRate: r, seed: 7), count: 1000),
                           samples(of: WhiteNoise(sampleRate: r, seed: 7), count: 1000))
            XCTAssertEqual(samples(of: PinkNoise(sampleRate: r, seed: 7), count: 1000),
                           samples(of: PinkNoise(sampleRate: r, seed: 7), count: 1000))
            XCTAssertEqual(samples(of: BrownNoise(sampleRate: r, seed: 7), count: 1000),
                           samples(of: BrownNoise(sampleRate: r, seed: 7), count: 1000))
        }
    }

    func testDifferentSeedsDiffer() {
        for r in rates {
            XCTAssertNotEqual(samples(of: WhiteNoise(sampleRate: r, seed: 7), count: 1000),
                              samples(of: WhiteNoise(sampleRate: r, seed: 8), count: 1000))
            XCTAssertNotEqual(samples(of: PinkNoise(sampleRate: r, seed: 7), count: 1000),
                              samples(of: PinkNoise(sampleRate: r, seed: 8), count: 1000))
            XCTAssertNotEqual(samples(of: BrownNoise(sampleRate: r, seed: 7), count: 1000),
                              samples(of: BrownNoise(sampleRate: r, seed: 8), count: 1000))
        }
    }
}
