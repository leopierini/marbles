import XCTest
import NoiseKit

final class SpectrumAnalyzerTests: XCTestCase {
    private func sine(_ hz: Double, amplitude: Double = 1, rate: Double, count: Int) -> [Float] {
        (0..<count).map { Float(amplitude * sin(2 * .pi * hz * Double($0) / rate)) }
    }

    func testAnalyzerRecoversKnownTone() {
        let x = (0..<48_000).map { Float(sin(2 * .pi * 1000 * Double($0) / 48_000)) }
        XCTAssertEqual(SpectrumAnalyzer.toneFrequency(x, sampleRate: 48_000), 1000, accuracy: 1)
    }

    /// A sine of amplitude 0.5 has mean-square power 0.125, -9.03 dB; all of it lies in its own band, none in the next.
    func testBandLevelIsPowerInBand() {
        let x = sine(1000, amplitude: 0.5, rate: 48_000, count: 1 << 18)
        let l = SpectrumAnalyzer.bandLevelsDB(x, sampleRate: 48_000, centers: [1000, 2000], fractionOfOctave: 1.0 / 3)
        XCTAssertEqual(l[0], 10 * log10(0.125), accuracy: 0.1)
        XCTAssertLessThan(l[1], l[0] - 60)
    }

    /// IEC 61672 A-weighting: 0.0 dB at 1 kHz, -19.1 dB at 100 Hz. Level is relative to a mean square of 1.
    func testAWeightedLevelFollowsIECCurve() {
        let at1k = SpectrumAnalyzer.aWeightedLevelDB(sine(1000, rate: 48_000, count: 1 << 18), sampleRate: 48_000)
        let at100 = SpectrumAnalyzer.aWeightedLevelDB(sine(100, rate: 48_000, count: 1 << 18), sampleRate: 48_000)
        XCTAssertEqual(at1k, 10 * log10(0.5), accuracy: 0.1)
        XCTAssertEqual(at100 - at1k, -19.1, accuracy: 0.1)
    }
}
