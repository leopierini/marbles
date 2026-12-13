import XCTest
import NoiseKit

final class BrownTuningTests: XCTestCase {
    private let rate = 48_000.0

    /// A tuning that differs from the textbook one only where given.
    private func tuning(lowPassHz: Double? = nil, poles: Int = 2, highPassHz: Double = 20, width: Double = 1,
                        trimDB: Double = 0) -> BrownTuning {
        BrownTuning(lowPassHz: lowPassHz, lowPassPoles: poles, highPassHz: highPassHz, width: width, trimDB: trimDB)
    }

    /// One-third-octave band levels of the left ear, in dB.
    private func bands(_ x: [Float], _ centers: [Double], rate: Double = 48_000) -> [Double] {
        SpectrumAnalyzer.bandLevelsDB(x, sampleRate: rate, centers: centers, fractionOfOctave: 1.0 / 3)
    }

    /// FNV-1a over the bit patterns of both ears, frame by frame, left first, each sample's bytes low to high.
    private func fingerprint(_ x: (l: [Float], r: [Float])) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for i in x.l.indices {
            for bits in [x.l[i].bitPattern, x.r[i].bitPattern] {
                for shift in stride(from: 0, to: 32, by: 8) {
                    hash = (hash ^ UInt64((bits >> UInt32(shift)) & 0xFF)) &* 0x100_0000_01b3
                }
            }
        }
        return String(hash, radix: 16)
    }

    /// Nothing changes for the shipped app. The fingerprints are of 1 s of brown, seed 7, from
    /// `GeneratorFactory.make(.brown, …)` at commit 3d00fec, before tuning existed: the textbook tuning must give the
    /// same samples, bit for bit, and so must the factory's default.
    func testTextbookTuningIsTodaysBrown() {
        XCTAssertEqual(BrownTuning.standard, BrownTuning.textbook)
        let recorded: [Double: String] = [44_100: "937bd417cb1146d8", 48_000: "6a3257720152efbe", 96_000: "7a6dbd9455f37450"]
        for (r, expected) in recorded {
            let textbook = render(.brown, rate: r, seconds: 1, seed: 7, brown: .textbook)
            XCTAssertEqual(fingerprint(textbook), expected, "textbook at \(r) Hz")
            let byDefault = render(.brown, rate: r, seconds: 1, seed: 7)
            XCTAssertEqual(byDefault.l, textbook.l, "default, left, at \(r) Hz")
            XCTAssertEqual(byDefault.r, textbook.r, "default, right, at \(r) Hz")
        }
    }

    func testTextbookSlopeStillSixPerOctave() {
        for r in [48_000.0, 96_000] {
            let x = render(.brown, rate: r, seconds: 10, brown: .textbook).l
            XCTAssertEqual(SpectrumAnalyzer.slopeDBPerOctave(x, sampleRate: r, from: 63, to: 16_200), -6, accuracy: 0.5, "at \(r) Hz")
        }
    }

    func testLowPassKeepsTheBassAndRemovesTheTop() {
        let centers = [125.0, 250, 4000, 8000]
        let plain = bands(render(.brown, rate: rate, seconds: 10, brown: .textbook).l, centers)
        let cut = bands(render(.brown, rate: rate, seconds: 10, brown: tuning(lowPassHz: 1000, poles: 2)).l, centers)
        // Both aligned at the 250 Hz band.
        let change = zip(cut, plain).map { ($0 - cut[1]) - ($1 - plain[1]) }
        XCTAssertLessThan(abs(change[0]), 1, "125 Hz: \(change)")
        XCTAssertGreaterThanOrEqual(-change[2], 20, "4 kHz: \(change)")
        XCTAssertLessThanOrEqual(-change[2], 28, "4 kHz: \(change)")
        XCTAssertLessThan(change[3], change[2], "8 kHz: \(change)")
    }

    func testOnePoleIsGentlerThanTwo() {
        let centers = [250.0, 4000]
        let plain = bands(render(.brown, rate: rate, seconds: 10, brown: .textbook).l, centers)
        func removedAt4k(_ poles: Int) -> Double {
            let cut = bands(render(.brown, rate: rate, seconds: 10, brown: tuning(lowPassHz: 1000, poles: poles)).l, centers)
            return (plain[1] - plain[0]) - (cut[1] - cut[0])
        }
        let one = removedAt4k(1), two = removedAt4k(2)
        XCTAssertTrue((9...15).contains(one), "one pole removes \(one) dB")
        XCTAssertTrue((20...28).contains(two), "two poles remove \(two) dB")
    }

    /// The 31.5 Hz octave band, measured against the 1 kHz one so that the level alignment does not count.
    func testHighPassCornerMoves() {
        func rumble(_ highPassHz: Double) -> Double {
            let x = render(.brown, rate: rate, seconds: 10, brown: tuning(highPassHz: highPassHz)).l
            let l = SpectrumAnalyzer.bandLevelsDB(x, sampleRate: rate, centers: [31.5, 1000], fractionOfOctave: 1)
            return l[0] - l[1]
        }
        let at20 = rumble(20), at60 = rumble(60)
        XCTAssertGreaterThanOrEqual(at20 - at60, 6, "20 Hz: \(at20) dB, 60 Hz: \(at60) dB")
    }

    /// 60 s for the independent ears, as in `testNoisesAreDecorrelatedBetweenEars`: brown's power sits so low that a
    /// shorter stretch has too few independent samples for a correlation near 0 to be measured reliably. Width 1 is
    /// the textbook tuning, whose samples are the factory default's (`testTextbookTuningIsTodaysBrown`), so it reads
    /// the shared 60 s render that the factory tests use too, rather than making another.
    func testWidthControlsCorrelationBetweenEars() {
        let same = render(.brown, rate: rate, seconds: 1, brown: tuning(width: 0))
        XCTAssertEqual(same.l, same.r)
        XCTAssertEqual(tuning(width: 1), .textbook)
        let independent = cachedRender(.brown, rate: rate, seconds: 60)
        XCTAssertLessThan(abs(correlation(independent.l, independent.r)), 0.05)
        let half = render(.brown, rate: rate, seconds: 10, brown: tuning(width: 0.5))
        let c = correlation(half.l, half.r)
        XCTAssertTrue((0.3...0.9).contains(c), "width 0.5: correlation \(c)")
    }

    func testWidthKeepsEachEarsLevel() {
        let levels = [0, 0.5, 1].map { width in
            SpectrumAnalyzer.aWeightedLevelDB(render(.brown, rate: rate, seconds: 10, brown: tuning(width: width)).l, sampleRate: rate)
        }
        XCTAssertLessThan(levels.max()! - levels.min()!, 0.5, "left ear at widths 0, 0.5, 1: \(levels)")
    }

    func testTrimMovesTheLevel() {
        let level = { (trim: Double) in
            SpectrumAnalyzer.aWeightedLevelDB(render(.brown, rate: self.rate, seconds: 2, brown: self.tuning(trimDB: trim)).l,
                                              sampleRate: self.rate)
        }
        XCTAssertEqual(level(6) - level(0), 6, accuracy: 0.3)
    }

    /// As in `testNoSoundClips`: the renders are independent and run in parallel, each writing only its own slot.
    func testNoTuningClipsAtZeroTrim() {
        let tunings = [BrownTuning.textbook, tuning(lowPassHz: 2000), tuning(lowPassHz: 800),
                       tuning(lowPassHz: 400, highPassHz: 40, width: 0)]
        let jobs = tunings.flatMap { t in (1...5).map { (tuning: t, seed: UInt64($0)) } }
        var peaks = [Float](repeating: 0, count: jobs.count)
        peaks.withUnsafeMutableBufferPointer { out in
            let out = out
            DispatchQueue.concurrentPerform(iterations: jobs.count) { i in
                let x = render(.brown, rate: rate, seconds: 60, seed: jobs[i].seed, brown: jobs[i].tuning)
                out[i] = max(peak(x.l), peak(x.r))
            }
        }
        for (job, p) in zip(jobs, peaks) {
            XCTAssertLessThan(p, 0.9, "\(job.tuning.summary), seed \(job.seed): peak \(p)")
        }
    }

    func testOutOfRangeValuesAreClamped() {
        let high = BrownTuning(lowPassHz: 5, lowPassPoles: 7, highPassHz: 500, width: 3, trimDB: 99)
        XCTAssertEqual(high.lowPassHz, 200)
        XCTAssertEqual(high.lowPassPoles, 2)
        XCTAssertEqual(high.highPassHz, 80)
        XCTAssertEqual(high.width, 1)
        XCTAssertEqual(high.trimDB, 12)
        let low = BrownTuning(lowPassHz: 99_999, lowPassPoles: 0, highPassHz: 1, width: -3, trimDB: -99)
        XCTAssertEqual(low.lowPassHz, 20_000)
        XCTAssertEqual(low.lowPassPoles, 1)
        XCTAssertEqual(low.highPassHz, 20)
        XCTAssertEqual(low.width, 0)
        XCTAssertEqual(low.trimDB, -12)
    }

    func testNonFiniteValuesDoNotPoisonSamplesOrCrashSummary() {
        var invalid = BrownTuning(lowPassHz: .nan, lowPassPoles: 2, highPassHz: .nan, width: .nan, trimDB: .nan)
        XCTAssertEqual(invalid, .textbook)
        invalid.lowPassHz = .infinity
        invalid.highPassHz = .nan
        invalid.trimDB = .nan
        XCTAssertTrue(invalid.summary.contains("lowPass=20000Hz"))
        let x = render(.brown, rate: rate, seconds: 0.1, brown: invalid)
        XCTAssertTrue(x.l.allSatisfy(\.isFinite))
        XCTAssertTrue(x.r.allSatisfy(\.isFinite))
    }

    func testSummaryIsStable() {
        XCTAssertEqual(BrownTuning(lowPassHz: 1200, lowPassPoles: 2, highPassHz: 30, width: 0.6, trimDB: 3).summary,
                       "lowPass=1200Hz poles=2 highPass=30Hz width=0.60 trim=+3.0dB")
        XCTAssertEqual(BrownTuning.textbook.summary, "lowPass=off poles=2 highPass=20Hz width=1.00 trim=+0.0dB")
    }
}
