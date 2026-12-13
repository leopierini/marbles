import XCTest
import NoiseKit

final class GeneratorFactoryTests: XCTestCase {
    /// Spec section 11: the speech-shaped spectrum follows the published one within a declared tolerance, 2 dB per
    /// one-third-octave band from 125 Hz to 8 kHz, both spectra aligned at the 500 Hz band.
    func testSpeechShapedFollowsPublishedSpectrum() {
        let i500 = speechAlignmentBand
        for r in rates {
            let x = render(.speechShaped, rate: r, seconds: 20).l
            let got = SpectrumAnalyzer.bandLevelsDB(x, sampleRate: r, centers: SpeechSpectrum.centers, fractionOfOctave: 1.0 / 3)
            for i in comparedBands {
                XCTAssertEqual(got[i] - got[i500], SpeechSpectrum.levelsDB[i] - SpeechSpectrum.levelsDB[i500], accuracy: 2,
                               "\(SpeechSpectrum.centers[i]) Hz band at \(r) Hz")
            }
        }
    }

    func testBinauralIsOneTonePerEar() {
        for r in rates {
            let x = render(.binaural, rate: r, seconds: 4)
            XCTAssertEqual(SpectrumAnalyzer.toneFrequency(x.l, sampleRate: r), 400, accuracy: 0.5, "left at \(r) Hz")
            XCTAssertEqual(SpectrumAnalyzer.toneFrequency(x.r, sampleRate: r), 416, accuracy: 0.5, "right at \(r) Hz")
        }
        XCTAssertEqual(BinauralGenerator.leftHz, 400)
        XCTAssertEqual(BinauralGenerator.rightHz, 416)
    }

    /// Spec section 11: no modulation within a single channel. The 16 Hz beat must exist only between the ears.
    func testBinauralChannelsHaveNoAmplitudeModulation() {
        for r in rates {
            let x = render(.binaural, rate: r, seconds: 4)
            XCTAssertLessThan(envelopeRipple(x.l), 0.01, "left at \(r) Hz")
            XCTAssertLessThan(envelopeRipple(x.r), 0.01, "right at \(r) Hz")
        }
    }

    /// Each ear gets its own noise. 60 s, because brown noise has most of its power below 40 Hz: over 20 s
    /// its chance correlation would have a standard deviation of about 0.02, too close to the threshold.
    func testNoisesAreDecorrelatedBetweenEars() {
        for id in [SoundID.speechShaped, .white, .pink, .brown] {
            let x = cachedRender(id, rate: 48_000, seconds: 60)
            XCTAssertLessThan(abs(correlation(x.l, x.r)), 0.05, "\(id)")
        }
    }

    func testAllSoundsSameAWeightedLevel() {
        for id in SoundID.allCases {
            let x = cachedRender(id, rate: 48_000, seconds: 20)
            XCTAssertEqual(SpectrumAnalyzer.aWeightedLevelDB(x.l, sampleRate: 48_000), GeneratorFactory.referenceLevelDBA, accuracy: 1, "\(id) left")
            XCTAssertEqual(SpectrumAnalyzer.aWeightedLevelDB(x.r, sampleRate: 48_000), GeneratorFactory.referenceLevelDBA, accuracy: 1, "\(id) right")
        }
    }

    /// The app seeds its generators differently on every launch, so the headroom must hold for any seed.
    /// Brown, the sound with the largest peaks for its level, is rendered with seeds 1-20; the other four with
    /// seeds 1-3, which keeps the suite's time reasonable in a debug build. Seed 1 comes from the shared cache, on
    /// the test's thread; the other renders are independent and run in parallel, each writing only its own slot.
    func testNoSoundClips() {
        let jobs = SoundID.allCases.flatMap { id in (1...(id == .brown ? 20 : 3)).map { (id: id, seed: UInt64($0)) } }
        var peaks = [Float](repeating: 0, count: jobs.count)
        for (i, job) in jobs.enumerated() where job.seed == 1 {
            let x = cachedRender(job.id, rate: 48_000, seconds: 60)
            peaks[i] = max(peak(x.l), peak(x.r))
        }
        peaks.withUnsafeMutableBufferPointer { out in
            let out = out
            DispatchQueue.concurrentPerform(iterations: jobs.count) { i in
                guard jobs[i].seed != 1 else { return }
                let x = render(jobs[i].id, rate: 48_000, seconds: 60, seed: jobs[i].seed)
                out[i] = max(peak(x.l), peak(x.r))
            }
        }
        for (job, p) in zip(jobs, peaks) {
            XCTAssertLessThan(p, 0.9, "\(job.id), seed \(job.seed): peak \(p)")
        }
    }

    func testSameSeedSameSoundDifferentSeedDifferentSound() {
        for id in SoundID.allCases where id != .binaural {
            XCTAssertEqual(render(id, rate: 48_000, seconds: 0.1, seed: 7).l, render(id, rate: 48_000, seconds: 0.1, seed: 7).l, "\(id)")
            XCTAssertNotEqual(render(id, rate: 48_000, seconds: 0.1, seed: 7).l, render(id, rate: 48_000, seconds: 0.1, seed: 8).l, "\(id)")
        }
    }

    /// The published table itself: one-third-octave bands covering at least 125 Hz to 8 kHz, a level for each, a citation.
    func testSpeechSpectrumTableIsComplete() {
        XCTAssertEqual(SpeechSpectrum.centers.count, SpeechSpectrum.levelsDB.count)
        XCTAssertLessThanOrEqual(SpeechSpectrum.centers.first!, 125)
        XCTAssertGreaterThanOrEqual(SpeechSpectrum.centers.last!, 8000)
        XCTAssertEqual(comparedBands.count, 19) // 125, 160, ... 8000: 19 one-third-octave bands
        XCTAssertTrue(SpeechSpectrum.citation.contains("Byrne"))
        XCTAssertTrue(SpeechSpectrum.citation.contains("10.1121/1.410152"))
    }
}
