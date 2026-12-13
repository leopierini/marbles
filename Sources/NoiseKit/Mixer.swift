import Foundation
import Synchronization

/// Fade lengths, in seconds.
public enum Fade {
    /// From silence to a sound.
    public static let start = 0.3
    /// From a sound to silence, when the user stops it.
    public static let stop = 0.3
    /// From one sound to another.
    public static let cross = 0.6
    /// From a sound to silence, when the auto-stop time runs out.
    public static let autoStop = 10.0
}

/// The app's volume control.
public enum Volume {
    /// The bottom of the control, just above silence, is 40 dB below the top.
    static let rangeDB = 40.0
    /// Time over which a volume change is spread, in seconds.
    static let smoothing = 0.05

    /// Gain for a control position `v` in 0...1: 0 is silence, otherwise decibels are linear in `v`, from -40 dB
    /// to 0 dB. Positions outside 0...1 are clamped.
    public static func gain(_ v: Double) -> Float {
        guard v > 0 else { return 0 }
        return Float(pow(10, -rangeDB * (1 - min(v, 1)) / 20))
    }
}

/// The five sounds, faded in, out and into each other, at the app's volume.
///
/// `play`, `stop` and `setVolume` are called from the main thread; `render` from the real-time audio thread. They
/// meet only in three atomics: the latest command, the volume, and the audio thread's report of what it has done.
/// Commands take effect at the start of the next `render` call; a command sent before the previous one was seen
/// replaces it, so a burst of taps moves straight to the last one. Fades are counted in frames, so the output does
/// not depend on how many frames each `render` call asks for.
///
/// Each sound has a fade position from 0 (silent) to 1 (full); its gain is sin(π/2 × position), so a sound fading
/// out and one fading in at the same speed keep their summed power constant (equal-power crossfade).
public final class Mixer: @unchecked Sendable {
    /// One per sound, in `SoundID.allCases` order. Every generator is made here, in `init`: making one allocates.
    private let voices: [Voice]
    private let startFrames: Int
    private let crossFrames: Int
    private let sampleRate: Double

    // Shared between the threads.
    private let command = Atomic<UInt64>(Command(sequence: 0, kind: .stop, sound: 0, fadeFrames: 1).raw)
    private let volumeTarget = Atomic<UInt32>(Float(1).bitPattern)
    private let report = Atomic<UInt64>(Report(sequence: 0, silent: true).raw)

    // Audio thread only.
    private var appliedSequence: UInt32 = 0
    private var volume: Float = 1
    private var volumeGoal: Float = 1
    private var volumeStep: Float = 0
    private var volumeRampLeft = 0
    private let volumeRampFrames: Int
    /// Preallocated working memory: one voice's samples and gains for one chunk of up to `chunkFrames` frames.
    private static let chunkFrames = 1024
    private let scratchLeft = UnsafeMutablePointer<Float>.allocate(capacity: chunkFrames)
    private let scratchRight = UnsafeMutablePointer<Float>.allocate(capacity: chunkFrames)
    private let gains = UnsafeMutablePointer<Float>.allocate(capacity: chunkFrames)

    /// Starts silent, at full volume. Each sound gets its own seed, derived from `seed`, so no two share a noise
    /// sequence. `brown` shapes the brown noise (see `GeneratorFactory.make`); to change it, make a new mixer.
    public init(sampleRate: Double, seed: UInt64, brown: BrownTuning = .standard) {
        self.sampleRate = sampleRate
        voices = SoundID.allCases.enumerated().map { index, id in
            makeVoice(GeneratorFactory.make(id, sampleRate: sampleRate, seed: seed &* UInt64(SoundID.allCases.count) &+ UInt64(index),
                                            brown: brown))
        }
        startFrames = max(1, Int((Fade.start * sampleRate).rounded()))
        crossFrames = max(1, Int((Fade.cross * sampleRate).rounded()))
        volumeRampFrames = max(1, Int((Volume.smoothing * sampleRate).rounded()))
    }

    deinit {
        scratchLeft.deallocate()
        scratchRight.deallocate()
        gains.deallocate()
    }

    // MARK: - Main thread

    /// From silence, fades `id` in over `Fade.start`; otherwise crossfades to it over `Fade.cross`. If `id` is
    /// already playing, nothing changes; if it is fading out, it comes back up from where it is.
    public func play(_ id: SoundID) {
        send(.play, sound: SoundID.allCases.firstIndex(of: id)!, fadeFrames: 0)
    }

    /// Fades every sound out over `fade` seconds, counted from full level.
    public func stop(fade: TimeInterval) {
        let frames = fade > 0 ? min((fade * sampleRate).rounded(), Double(UInt32.max)) : 1
        send(.stop, sound: 0, fadeFrames: UInt32(max(1, frames)))
    }

    /// Sets the volume control position, 0...1 (see `Volume.gain`). The change is spread over 50 ms.
    public func setVolume(_ v: Double) {
        volumeTarget.store(Volume.gain(v).bitPattern, ordering: .relaxed)
    }

    /// True once every sound has faded out and the audio thread has rendered a whole block of exact zeros, and no
    /// play is waiting for it or being rendered. Once true it stays true until the next `play`. The audio engine
    /// can be stopped then without cutting off any sound.
    public var isSilent: Bool {
        let latest = Command(raw: command.load(ordering: .acquiring))
        let done = Report(raw: report.load(ordering: .acquiring))
        if done.sequence == latest.sequence { return done.silent }
        // The audio thread has not reported the latest command. A play will sound. So may a play the audio thread
        // took before this command replaced it: its render may still be writing the fade-in, unreported, and
        // `send` then marks the replacement `playInFlight`. Otherwise the latest is a stop, taken or not, and no
        // play has been taken since the report, so the voices are as the report left them and a stop keeps them
        // so.
        if latest.kind == .play || latest.playInFlight { return false }
        return done.silent
    }

    private func send(_ kind: Command.Kind, sound: Int, fadeFrames: UInt32) {
        var current = command.load(ordering: .relaxed)
        while true {
            let replaced = Command(raw: current)
            var next = Command(sequence: replaced.sequence &+ 1, kind: kind, sound: sound, fadeFrames: fadeFrames)
            // A taken command's render ends, and reports, before the audio thread takes another. So a play is in
            // flight only if the command replaced here is that play, taken, or carries the mark from one and has
            // not been taken itself.
            next.playInFlight = replaced.taken ? replaced.kind == .play : replaced.playInFlight
            let (exchanged, original) = command.compareExchange(expected: current, desired: next.raw, ordering: .acquiringAndReleasing)
            if exchanged { return }
            current = original
        }
    }

    // MARK: - Audio thread

    /// Writes `frames` frames of output. Real-time safe: no locks, no allocation, no Objective-C, no I/O.
    public func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        guard frames > 0 else { return }
        let wasSilent = !anyVoiceActive
        applyLatestCommand()
        applyVolumeTarget(jump: wasSilent)
        let silent = !anyVoiceActive
        if silent {
            left.update(repeating: 0, count: frames)
            right.update(repeating: 0, count: frames)
        } else {
            var done = 0
            while done < frames {
                let n = min(Self.chunkFrames, frames - done)
                renderChunk(left: left + done, right: right + done, frames: n)
                done += n
            }
        }
        #if DEBUG
        beforeReport?()
        #endif
        report.store(Report(sequence: appliedSequence, silent: silent).raw, ordering: .releasing)
    }

    private var anyVoiceActive: Bool {
        for voice in voices where voice.isActive { return true }
        return false
    }

    private func applyLatestCommand() {
        // Taking the command marks it taken in the same atomic step, so the main thread can never replace it
        // without knowing that this render is using it (see `isSilent`).
        let latest = Command(raw: command.bitwiseOr(Command.takenBit, ordering: .acquiringAndReleasing).oldValue)
        guard latest.sequence != appliedSequence else { return }
        appliedSequence = latest.sequence
        switch latest.kind {
        case .play:
            let speed = 1 / Double(anyVoiceActive ? crossFrames : startFrames)
            for (index, voice) in voices.enumerated() {
                voice.speed = index == latest.sound ? speed : -speed
            }
        case .stop:
            let speed = 1 / Double(latest.fadeFrames)
            for voice in voices { voice.speed = -speed }
        }
    }

    /// Picks up a new volume. While nothing sounds the volume is set at once, so the next sound starts at it.
    private func applyVolumeTarget(jump: Bool) {
        let target = Float(bitPattern: volumeTarget.load(ordering: .relaxed))
        if jump {
            volume = target
            volumeGoal = target
            volumeRampLeft = 0
        } else if target != volumeGoal {
            volumeGoal = target
            volumeStep = (target - volume) / Float(volumeRampFrames)
            volumeRampLeft = volumeRampFrames
        }
    }

    private func renderChunk(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        // Most blocks have one fully faded-in voice. Render it straight into the output,
        // skipping the gain envelope, scratch copies and summation for the entire steady state.
        if let voice = steadyVoice {
            voice.render(left: left, right: right, frames: frames)
            if voice.scale != 1 {
                for i in 0..<frames {
                    left[i] *= voice.scale
                    right[i] *= voice.scale
                }
            }
        } else {
            mixFadingVoices(left: left, right: right, frames: frames)
        }
        applyVolume(left: left, right: right, frames: frames)
    }

    private var steadyVoice: Voice? {
        var active: Voice?
        for voice in voices where voice.isActive {
            guard active == nil, voice.position == 1, voice.speed == 0 else { return nil }
            active = voice
        }
        return active
    }

    private func mixFadingVoices(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        left.update(repeating: 0, count: frames)
        right.update(repeating: 0, count: frames)
        for voice in voices where voice.isActive {
            // Only the frames the voice is audible in: its generator then advances by the same amount whatever
            // the block sizes, which keeps the output independent of them.
            let audible = voice.advance(gains: gains, frames: frames)
            voice.render(left: scratchLeft, right: scratchRight, frames: audible)
            let scale = voice.scale
            for i in 0..<audible {
                let gain = gains[i] * scale
                left[i] += scratchLeft[i] * gain
                right[i] += scratchRight[i] * gain
            }
        }
    }

    private func applyVolume(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        var volume = self.volume, rampLeft = volumeRampLeft
        let step = volumeStep, goal = volumeGoal
        for i in 0..<frames {
            if rampLeft > 0 {
                rampLeft -= 1
                volume = rampLeft == 0 ? goal : volume + step
            }
            // Last-resort safety: a rare noise peak or the sum of two sounds in a crossfade must never leave -1...1.
            left[i] = min(max(left[i] * volume, -1), 1)
            right[i] = min(max(right[i] * volume, -1), 1)
        }
        self.volume = volume
        volumeRampLeft = rampLeft
    }

    // MARK: - Testing

    #if DEBUG
    /// Test only: run inside `render`, after it has taken the latest command and rendered, before it reports. Lets a
    /// test act as the main thread at the worst moment. Compiled out of release builds.
    var beforeReport: (() -> Void)?
    #endif

    /// Test only: multiplies a sound's samples by `factor`, to drive the output past full scale. Not synchronised
    /// with `render`; call it before rendering starts.
    func scaleVoice(_ id: SoundID, by factor: Float) {
        voices[SoundID.allCases.firstIndex(of: id)!].scale = factor
    }

    /// Test only: the sounds that are audible or fading in. Audio thread state: read it only between renders.
    var activeVoices: [SoundID] {
        zip(SoundID.allCases, voices).filter { $0.1.isActive }.map(\.0)
    }
}

// MARK: - Voices

/// One sound's generator and fade state. Subclassed per generator type, so the generator is stored and rendered
/// in place: no existential container to open or copy on the audio thread.
private class Voice {
    /// 0 is silent, 1 full.
    var position = 0.0
    /// Change of `position` per frame: positive fading in, negative fading out, 0 holding.
    var speed = 0.0
    /// Test-only extra gain; 1 in the app.
    var scale: Float = 1

    var isActive: Bool { position > 0 || speed > 0 }

    func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        fatalError("subclass")
    }

    /// Writes the equal-power gain of up to `frames` frames into `gains`, moving the fade on by one step per frame.
    /// Returns how many frames the voice is audible for: fewer than `frames` if it reaches silence, whose last
    /// gain is then the one before 0.
    func advance(gains: UnsafeMutablePointer<Float>, frames: Int) -> Int {
        var position = self.position, speed = self.speed
        defer { (self.position, self.speed) = (position, speed) }
        for i in 0..<frames {
            gains[i] = Float(sin(Double.pi / 2 * position))
            position += speed
            if position >= 1 {
                position = 1
                speed = min(speed, 0)
            } else if position <= 0 {
                position = 0
                speed = 0
                return i + 1
            }
        }
        return frames
    }
}

private final class GeneratorVoice<Generator: StereoGenerator>: Voice {
    private var generator: Generator

    init(_ generator: Generator) {
        self.generator = generator
    }

    override func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int) {
        generator.render(left: left, right: right, frames: frames)
    }
}

/// Opens the factory's existential once, at construction.
private func makeVoice(_ generator: some StereoGenerator) -> Voice {
    GeneratorVoice(generator)
}

// MARK: - Messages between the threads

/// The latest play or stop, packed into one word: sequence (24 bits), play in flight (1), taken (1), kind (2),
/// sound index (4), fade frames (32).
private struct Command {
    enum Kind: UInt64 { case stop = 0, play = 1 }

    static let takenBit: UInt64 = 1 << 38
    static let playInFlightBit: UInt64 = 1 << 39

    var sequence: UInt32
    var kind: Kind
    var sound: Int
    var fadeFrames: UInt32
    /// Set by the audio thread when a render takes this command.
    var taken = false
    /// Set by `send`: a play this command replaced had been taken by a render that may not have reported yet.
    var playInFlight = false

    init(sequence: UInt32, kind: Kind, sound: Int, fadeFrames: UInt32) {
        self.sequence = sequence & 0xFF_FFFF
        self.kind = kind
        self.sound = sound
        self.fadeFrames = fadeFrames
    }

    init(raw: UInt64) {
        sequence = UInt32(raw >> 40)
        kind = Kind(rawValue: (raw >> 36) & 0x3) ?? .stop
        sound = Int((raw >> 32) & 0xF)
        fadeFrames = UInt32(truncatingIfNeeded: raw)
        taken = raw & Self.takenBit != 0
        playInFlight = raw & Self.playInFlightBit != 0
    }

    var raw: UInt64 {
        UInt64(sequence) << 40 | (playInFlight ? Self.playInFlightBit : 0) | (taken ? Self.takenBit : 0)
            | kind.rawValue << 36 | UInt64(sound) << 32 | UInt64(fadeFrames)
    }
}

/// What the audio thread has done: the last command it applied (24-bit sequence) and whether its last block was
/// all zeros.
private struct Report {
    var sequence: UInt32
    var silent: Bool

    init(sequence: UInt32, silent: Bool) {
        self.sequence = sequence & 0xFF_FFFF
        self.silent = silent
    }

    init(raw: UInt64) {
        sequence = UInt32(raw & 0xFF_FFFF)
        silent = raw >> 32 & 1 == 1
    }

    var raw: UInt64 { UInt64(sequence) | (silent ? 1 << 32 : 0) }
}
