import XCTest
@testable import NoiseKit

final class MixerTests: XCTestCase {
    private let rate = 48_000.0

    private func makeMixer() -> Mixer { Mixer(sampleRate: rate, seed: 1) }

    /// Step between two samples of a full-scale 400 Hz sine at its zero crossing, its steepest point.
    private var stepOfFullScale400HzSine: Float { Float(2 * sin(Double.pi * 400 / rate)) }

    /// Largest step and peak of the binaural tone in each ear once it plays steadily. 0.5 s holds every phase the
    /// two tones take (400 Hz repeats every 120 samples at 48 kHz, 416 Hz every 1500), so no fade or volume change
    /// can produce a larger step without a click.
    private func steadyBinaural() -> (step: (l: Float, r: Float), peak: (l: Float, r: Float)) {
        let m = makeMixer()
        m.play(.binaural)
        _ = pull(m, seconds: 1)
        let x = pull(m, seconds: 0.5)
        return ((maxStep(x.l), maxStep(x.r)), (peak(x.l), peak(x.r)))
    }

    /// 1.0052 s: a moment when neither tone is at a zero crossing (both are after exactly 1 s), so a command
    /// applied without a fade would make a visible step.
    private let offZeroCrossing = 1.0052

    func testSilentUntilPlay() {
        let m = makeMixer()
        XCTAssertTrue(m.isSilent)
        XCTAssertEqual(peak(pull(m, seconds: 0.1)), 0)
        XCTAssertTrue(m.isSilent)
    }

    func testFadesInWithoutStep() {
        let m = makeMixer()
        m.play(.binaural)
        let x = pull(m, seconds: 0.5)
        XCTAssertLessThan(abs(x.l[0]), 0.001)
        XCTAssertLessThan(abs(x.r[0]), 0.001)
        XCTAssertLessThan(maxStep(x), stepOfFullScale400HzSine * 1.05)
        // Stricter than the brief: never steeper than the tone itself, and the fade really lasts Fade.start.
        let steady = steadyBinaural()
        XCTAssertLessThanOrEqual(maxStep(x.l), steady.step.l)
        XCTAssertLessThanOrEqual(maxStep(x.r), steady.step.r)
        XCTAssertLessThan(peak(Array(x.l.prefix(frames(0.05)))), 0.5 * steady.peak.l, "still quiet after 50 ms")
        XCTAssertEqual(peak(Array(x.l[frames(Fade.start)...])), steady.peak.l, accuracy: 1e-6, "full level once faded in")
    }

    func testStopFadesToExactSilence() {
        let m = makeMixer()
        m.play(.white)
        _ = pull(m, seconds: 1)
        XCTAssertFalse(m.isSilent)
        m.stop(fade: Fade.stop)
        _ = pull(m, seconds: 0.4)
        XCTAssertTrue(m.isSilent)
        XCTAssertEqual(peak(pull(m, seconds: 0.1)), 0)
    }

    /// After stop, the largest step never exceeds the step of the steady tone, including across the moment of stop.
    func testStopOnBinauralHasNoClick() {
        let steady = steadyBinaural()
        let m = makeMixer()
        m.play(.binaural)
        let before = pull(m, seconds: offZeroCrossing)
        m.stop(fade: Fade.stop)
        let after = pull(m, seconds: 0.4)
        let x = lastSample(of: before) + after
        XCTAssertLessThanOrEqual(maxStep(x.l), steady.step.l)
        XCTAssertLessThanOrEqual(maxStep(x.r), steady.step.r)
        let middle = peak(Array(after.l[frames(0.1)..<frames(0.2)]))
        XCTAssertGreaterThan(middle, 0.3 * steady.peak.l, "the fade takes Fade.stop, not less")
        XCTAssertLessThan(middle, 0.95 * steady.peak.l, "the fade has started")
        XCTAssertEqual(peak(Array(after.l[frames(Fade.stop)...])), 0)
    }

    /// Equal-power crossfade between two sounds at the same A-weighted level: no dip, no bump.
    func testCrossfadeHoldsLevel() {
        let m = makeMixer()
        m.play(.white)
        _ = pull(m, seconds: 1)
        m.play(.brown)
        let x = pull(m, seconds: Fade.cross)
        let window = frames(0.1)
        for w in 0..<6 {
            for (name, channel) in [("left", x.l), ("right", x.r)] {
                let level = SpectrumAnalyzer.aWeightedLevelDB(Array(channel[(w * window)..<((w + 1) * window)]), sampleRate: rate)
                XCTAssertEqual(level, GeneratorFactory.referenceLevelDBA, accuracy: 3, "window \(w), \(name)")
            }
        }
    }

    /// Several taps within one fade: no level spike, and only the last sound remains, at its normal level.
    func testRapidRetargeting() {
        let m = makeMixer()
        m.play(.white)
        for id in [SoundID.pink, .brown, .binaural, .speechShaped, .white] {
            m.play(id)
            _ = pull(m, seconds: 0.05)
        }
        let x = pull(m, seconds: 1.5)
        XCTAssertLessThan(peak(x), 0.9)
        XCTAssertEqual(m.activeVoices, [.white], "no leftover voice")

        let fresh = makeMixer()
        fresh.play(.white)
        let alone = pull(fresh, seconds: 1.5)
        let tail = frames(1)...
        for (got, want) in [(x.l, alone.l), (x.r, alone.r)] {
            XCTAssertEqual(SpectrumAnalyzer.aWeightedLevelDB(Array(got[tail]), sampleRate: rate),
                           SpectrumAnalyzer.aWeightedLevelDB(Array(want[tail]), sampleRate: rate), accuracy: 1)
        }
    }

    func testVolumeMapping() {
        XCTAssertEqual(Volume.gain(0), 0)
        XCTAssertEqual(Volume.gain(1), 1, accuracy: 1e-6)
        XCTAssertEqual(20 * log10(Volume.gain(0.5)), -20, accuracy: 0.01)
        XCTAssertEqual(20 * log10(Volume.gain(0.25)), -30, accuracy: 0.01)
        XCTAssertEqual(Volume.gain(-1), 0, "out of range clamps")
        XCTAssertEqual(Volume.gain(2), 1, accuracy: 1e-6, "out of range clamps")
    }

    /// setVolume(1) -> setVolume(0.2) on binaural: the change is spread over 50 ms, so no step exceeds the tone's own.
    func testVolumeChangeIsSmoothed() {
        let steady = steadyBinaural()
        let m = makeMixer()
        m.setVolume(1)
        m.play(.binaural)
        let before = pull(m, seconds: offZeroCrossing)
        m.setVolume(0.2)
        let after = pull(m, seconds: 0.2)
        let x = lastSample(of: before) + after
        XCTAssertLessThanOrEqual(maxStep(x.l), steady.step.l)
        XCTAssertLessThanOrEqual(maxStep(x.r), steady.step.r)
        XCTAssertGreaterThan(peak(Array(after.l.prefix(frames(0.005)))), 0.8 * steady.peak.l, "not a jump")
        XCTAssertEqual(peak(Array(after.l[frames(0.06)...])), steady.peak.l * Volume.gain(0.2),
                       accuracy: 0.01 * steady.peak.l * Volume.gain(0.2), "reaches the new volume after 50 ms")
    }

    /// Playing the sound that is already playing changes nothing: the samples are the same as without the call.
    func testPlayingTheCurrentSoundAgainChangesNothing() {
        let a = makeMixer(), b = makeMixer()
        a.play(.pink)
        b.play(.pink)
        XCTAssertEqual(pull(a, seconds: 1).l, pull(b, seconds: 1).l)
        a.play(.pink)
        let x = pull(a, seconds: 0.5), y = pull(b, seconds: 0.5)
        XCTAssertEqual(x.l, y.l)
        XCTAssertEqual(x.r, y.r)
    }

    /// play during a stop fade brings the same sound back up without a click.
    func testPlayDuringStopFadeComesBackWithoutClick() {
        let steady = steadyBinaural()
        let m = makeMixer()
        m.play(.binaural)
        let playing = pull(m, seconds: offZeroCrossing)
        m.stop(fade: Fade.stop)
        let fading = pull(m, seconds: 0.1)
        m.play(.binaural)
        let back = pull(m, seconds: 1)
        let x = lastSample(of: playing) + fading + back
        XCTAssertLessThanOrEqual(maxStep(x.l), steady.step.l)
        XCTAssertLessThanOrEqual(maxStep(x.r), steady.step.r)
        XCTAssertFalse(m.isSilent)
        XCTAssertEqual(peak(Array(back.l[frames(0.5)...])), steady.peak.l, accuracy: 1e-6, "back at full level")
    }

    /// Fades are counted in frames, so the size of the blocks the audio thread asks for does not matter.
    func testBlockSizeDoesNotChangeOutput() {
        func scenario(blocks: [Int]) -> Stereo {
            let m = makeMixer()
            var out = Stereo(l: [], r: [])
            m.play(.binaural)
            out += pull(m, frames: frames(0.37), blocks: blocks)
            m.play(.brown)
            out += pull(m, frames: frames(0.41), blocks: blocks)
            m.setVolume(0.5)
            out += pull(m, frames: frames(0.23), blocks: blocks)
            m.stop(fade: Fade.stop)
            out += pull(m, frames: frames(0.15), blocks: blocks)
            // Binaural faded to silence mid-block above: it must resume from the same phase whatever the blocks.
            m.play(.binaural)
            out += pull(m, frames: frames(0.7), blocks: blocks)
            m.play(.speechShaped)
            out += pull(m, frames: frames(0.3), blocks: blocks)
            return out
        }
        let reference = scenario(blocks: [64])
        XCTAssertGreaterThan(peak(reference), 0)
        for blocks in [[4096], [1, 7, 513, 4096, 3]] {
            let x = scenario(blocks: blocks)
            XCTAssertEqual(x.l, reference.l, "blocks \(blocks)")
            XCTAssertEqual(x.r, reference.r, "blocks \(blocks)")
        }
    }

    /// Last-resort safety: whatever the voices sum to, no output sample leaves -1...1.
    func testOutputNeverExceedsFullScale() {
        let m = makeMixer()
        m.scaleVoice(.brown, by: 100)
        m.play(.brown)
        let x = pull(m, seconds: 0.5)
        XCTAssertLessThanOrEqual(peak(x), 1)
        XCTAssertEqual(peak(x), 1, "the scaled voice really went past full scale")
    }

    /// The main thread may ask before the audio thread has run: a pending play is never silent, and a stop from
    /// silence never makes it non-silent.
    func testIsSilentAccountsForPendingCommands() {
        let m = makeMixer()
        m.stop(fade: Fade.stop)
        XCTAssertTrue(m.isSilent)
        m.play(.white)
        XCTAssertFalse(m.isSilent)
        m.stop(fade: Fade.stop)
        XCTAssertTrue(m.isSilent, "the play never reached the audio thread, so nothing sounded")
        m.play(.white)
        _ = pull(m, seconds: 0.01)
        m.stop(fade: Fade.stop)
        XCTAssertFalse(m.isSilent, "fading out")
        _ = pull(m, seconds: 0.4)
        XCTAssertTrue(m.isSilent)
    }

    #if DEBUG
    /// Review finding: play and stop within one render callback. The audio thread has taken the play and is writing
    /// its fade-in when the stop arrives; isSilent must not say true then, nor go from true back to false.
    func testIsSilentIsFalseWhileATakenPlayIsUnreported() {
        let m = makeMixer()
        var seenDuringRender: [Bool] = []
        m.beforeReport = { [unowned m] in
            m.stop(fade: Fade.stop)
            seenDuringRender.append(m.isSilent)
        }
        m.play(.white)
        let block = pull(m, frames: 512, blocks: [512])
        m.beforeReport = nil
        XCTAssertGreaterThan(peak(block), 0, "the render took the play and wrote its fade-in")
        XCTAssertEqual(seenDuringRender, [false])
        XCTAssertFalse(m.isSilent)

        // From here on, once true it stays true: through the fade-out and through further stops.
        var history: [Bool] = []
        for _ in 0..<40 {
            _ = pull(m, frames: 512, blocks: [512])
            history.append(m.isSilent)
            m.stop(fade: Fade.stop)
            history.append(m.isSilent)
        }
        XCTAssertEqual(history.last, true)
        let firstTrue = history.firstIndex(of: true)!
        XCTAssertFalse(history[firstTrue...].contains(false), "\(history)")
    }

    #endif

    func testZeroFramesDoesNotConsumePlay() {
        let m = makeMixer()
        var left: Float = 11, right: Float = 12
        m.play(.white)
        m.render(left: &left, right: &right, frames: 0)
        XCTAssertEqual(left, 11)
        XCTAssertEqual(right, 12)
        m.stop(fade: Fade.stop)
        XCTAssertTrue(m.isSilent)
    }

    // MARK: - Helpers

    private func frames(_ seconds: Double) -> Int { Int(rate * seconds) }

    /// `seconds` of output, pulled as an audio callback would, in blocks of `block` frames.
    private func pull(_ m: Mixer, seconds: Double, block: Int = 512) -> Stereo {
        pull(m, frames: frames(seconds), blocks: [block])
    }

    /// Exactly `frames` frames of output, pulled in blocks whose sizes cycle through `blocks`.
    private func pull(_ m: Mixer, frames: Int, blocks: [Int]) -> Stereo {
        var l = [Float](repeating: .nan, count: frames)
        var r = [Float](repeating: .nan, count: frames)
        l.withUnsafeMutableBufferPointer { left in
            r.withUnsafeMutableBufferPointer { right in
                var done = 0, next = 0
                while done < frames {
                    let n = min(blocks[next % blocks.count], frames - done)
                    m.render(left: left.baseAddress! + done, right: right.baseAddress! + done, frames: n)
                    done += n
                    next += 1
                }
            }
        }
        return Stereo(l: l, r: r)
    }

    private func lastSample(of x: Stereo) -> Stereo { Stereo(l: [x.l.last!], r: [x.r.last!]) }
}

/// Both channels of a stretch of mixer output.
private struct Stereo {
    var l: [Float]
    var r: [Float]

    static func + (a: Stereo, b: Stereo) -> Stereo { Stereo(l: a.l + b.l, r: a.r + b.r) }
    static func += (a: inout Stereo, b: Stereo) { a = a + b }
}

private func peak(_ x: Stereo) -> Float { max(peak(x.l), peak(x.r)) }
private func maxStep(_ x: Stereo) -> Float { max(maxStep(x.l), maxStep(x.r)) }
