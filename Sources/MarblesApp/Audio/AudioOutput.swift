import AVFoundation
import Foundation
import NoiseKit

/// Plays the mixer through the default output: an `AVAudioEngine` with one source node whose render block calls
/// `Mixer.render`. The engine runs only while something sounds: it is built and started on `play`, and stopped
/// and released once a stop has faded to silence, so the app uses no audio resources when silent.
///
/// It remembers what it was last told (the sound playing, if any, and the volume). When the output device or its
/// format changes, the engine stops itself; this rebuilds it, with a new mixer at the new sample rate, and resumes
/// that sound from silence. Whether a stop arrives before or after the change, the end state is the last command.
///
/// An engine that is not running is never restarted: every start builds a new engine and mixer. While the device
/// settles a start can fail (the output reports no sample rate, or the engine will not start); it is then retried
/// after `retryDelays`, as long as a sound is still wanted. If every retry fails, the sound is dropped and
/// `onPlaybackFailed` is called, so the owner can show it as stopped.
///
/// Call it from the main thread.
@MainActor final class AudioOutput: AudioControlling {
    /// Called with a line describing each engine event (built, started, stopped, rebuilt, failed).
    var log: ((String) -> Void)?
    /// Called when the wanted sound could not be started after every retry; it is no longer wanted.
    var onPlaybackFailed: (() -> Void)?
    /// May synchronously stop playback if the new route or deadline rules out resuming.
    var beforeResume: (() -> Void)?
    /// How brown noise is shaped in every mixer this builds. Change it with `applyBrownTuning`.
    private(set) var brownTuning = BrownTuning.standard

    /// The sound playing, as last told; nil after a stop.
    private var wanted: SoundID?
    private var volume = 1.0

    private var engine: AVAudioEngine?
    private var mixer: Mixer?
    /// The sample rate `mixer` was made for.
    private var mixerSampleRate = 0.0
    private var mixerTuning = BrownTuning.standard
    private var configurationObserver: NSObjectProtocol?
    private var silenceTimer: Timer?
    private var retry: DispatchWorkItem?
    /// Failed start attempts since the last `play` or configuration change.
    private var failedStarts = 0
    /// The rebuild that will put a new brown tuning into effect, once the old mixer has faded out.
    private var tuningRebuild: DispatchWorkItem?

    /// How often a fading-out engine is checked for silence.
    private static let silenceCheckInterval: TimeInterval = 0.1
    /// Waits before each retry of a failed start, 3 s in all.
    private static let retryDelays: [TimeInterval] = [0.2, 0.4, 0.8, 1.6]
    /// Fade out before a tuning change rebuilds the mixer, and the wait before the rebuild, which leaves a few render
    /// blocks to spare.
    private static let tuningFade: TimeInterval = 0.1
    private static let tuningRebuildDelay: TimeInterval = 0.15

    deinit {
        // The app delegate owns and releases this output on the main thread.
        MainActor.assumeIsolated {
            cancelRetry()
            cancelTuningRebuild()
            tearDown()
        }
    }

    // MARK: - AudioControlling

    func play(_ id: SoundID) {
        wanted = id
        cancelSilenceCheck()
        if let engine, let mixer, engine.isRunning, matchesHardware, mixerTuning == brownTuning {
            // Crossfades, or brings a fading-out sound back up.
            mixer.play(id)
        } else {
            startWanted(firstAttempt: true)
        }
    }

    func stop(fade: TimeInterval) {
        wanted = nil
        cancelTuningRebuild()
        cancelRetry()
        guard let mixer else { return }
        mixer.stop(fade: fade)
        scheduleSilenceCheck()
    }

    func setVolume(_ v: Double) {
        volume = v
        mixer?.setVolume(v)
    }

    // MARK: - Brown tuning

    /// Uses `tuning` for brown noise from now on. A mixer cannot change a running generator, so if a sound is playing
    /// the mixer fades out over `tuningFade` and is then rebuilt, through the same path as after a device change, and
    /// the sound fades back in. When silent, the tuning is only stored, for the next start.
    func applyBrownTuning(_ tuning: BrownTuning) {
        guard tuning != brownTuning else { return }
        brownTuning = tuning
        cancelTuningRebuild()
        guard wanted != nil, let engine, let mixer, engine.isRunning else { return }
        mixer.stop(fade: Self.tuningFade)
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            tuningRebuild = nil
            // A stop in the meantime is left to its own fade and silence check.
            guard wanted != nil else { return }
            tearDown()
            log?("engine released for a new brown tuning")
            beforeResume?()
            startWanted(firstAttempt: true)
        }
        tuningRebuild = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.tuningRebuildDelay, execute: item)
    }

    private func cancelTuningRebuild() {
        tuningRebuild?.cancel()
        tuningRebuild = nil
    }

    // MARK: - Engine

    private func build() {
        tearDown()
        let engine = AVAudioEngine()
        let hardware = engine.outputNode.outputFormat(forBus: 0)
        let sampleRate = hardware.sampleRate
        guard hardware.channelCount > 0, (8_000...384_000).contains(sampleRate),
              let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            log?("no output device to play on")
            return
        }
        let mixer = Mixer(sampleRate: sampleRate, seed: UInt64.random(in: .min ... .max), brown: brownTuning)
        mixer.setVolume(volume)

        let source = AVAudioSourceNode(format: format, renderBlock: Self.renderBlock(for: mixer))
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.prepare()

        // An engine must not be released inside its own notification, so the change is handled on the next turn of
        // the main queue.
        let identity = ObjectIdentifier(engine)
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, let current = self.engine, ObjectIdentifier(current) == identity else { return }
                    self.configurationChanged()
                }
            }
        }
        self.engine = engine
        self.mixer = mixer
        mixerSampleRate = sampleRate
        mixerTuning = brownTuning
        log?("engine built at \(Int(sampleRate)) Hz")
    }

    /// The render block captures only the mixer and does nothing but render into the two channel buffers: no
    /// locks, no allocation, no Objective-C messaging, no logging.
    nonisolated static func renderBlock(for mixer: Mixer) -> AVAudioSourceNodeRenderBlock {
        { _, _, frameCount, bufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            let bytes = Int(frameCount) * MemoryLayout<Float>.stride
            guard buffers.count == 2,
                  buffers[0].mNumberChannels == 1, buffers[1].mNumberChannels == 1,
                  buffers[0].mDataByteSize >= bytes, buffers[1].mDataByteSize >= bytes,
                  let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = buffers[1].mData?.assumingMemoryBound(to: Float.self)
            else { return kAudio_ParamError }
            mixer.render(left: left, right: right, frames: Int(frameCount))
            return noErr
        }
    }

    /// Builds a new engine and mixer and starts the wanted sound from silence. On failure, retries after the next
    /// delay in `retryDelays`; when none is left, gives the sound up and calls `onPlaybackFailed`.
    private func startWanted(firstAttempt: Bool) {
        cancelRetry()
        // Any start builds a new mixer with the current tuning, so a pending tuning rebuild has nothing left to do.
        cancelTuningRebuild()
        if firstAttempt { failedStarts = 0 }
        guard let id = wanted else { return }
        if startEngine(playing: id) {
            failedStarts = 0
            return
        }
        guard failedStarts < Self.retryDelays.count else {
            log?("could not start after \(failedStarts + 1) attempts; giving up")
            wanted = nil
            failedStarts = 0
            onPlaybackFailed?()
            return
        }
        let delay = Self.retryDelays[failedStarts]
        failedStarts += 1
        log?(String(format: "start failed; retry %d in %.1f s", failedStarts, delay))
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            retry = nil
            // Nothing to do if the sound was stopped, or a play brought the engine up, in the meantime.
            guard wanted != nil, !(engine?.isRunning ?? false) else { return }
            beforeResume?()
            startWanted(firstAttempt: false)
        }
        retry = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func cancelRetry() {
        retry?.cancel()
        retry = nil
    }

    /// One attempt: returns whether the engine is running with `id` fading in. On failure nothing is left behind.
    private func startEngine(playing id: SoundID) -> Bool {
        build()
        guard let engine, let mixer else { return false }
        mixer.play(id)
        do {
            try engine.start()
            log?("engine started")
            return true
        } catch {
            log?("engine failed to start: \(error.localizedDescription)")
            tearDown()
            return false
        }
    }

    /// Stops and releases the engine and its mixer.
    private func tearDown() {
        cancelSilenceCheck()
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
        configurationObserver = nil
        engine?.stop()
        engine = nil
        mixer = nil
    }

    /// Whether the mixer was made for the sample rate the output runs at now.
    private var matchesHardware: Bool {
        guard let engine, mixer != nil else { return false }
        return engine.outputNode.outputFormat(forBus: 0).sampleRate == mixerSampleRate
    }

    /// The device or its format changed and the engine has stopped itself. Resumes the wanted sound, if any, on a
    /// new engine and mixer; with nothing wanted the engine is simply released.
    private func configurationChanged() {
        if let engine, engine.isRunning, matchesHardware { return }
        tearDown()
        log?("engine released after a configuration change")
        beforeResume?()
        guard wanted != nil else { return }
        startWanted(firstAttempt: true)
    }

    // MARK: - Stopping once silent

    private func scheduleSilenceCheck() {
        cancelSilenceCheck()
        let timer = Timer(timeInterval: Self.silenceCheckInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkSilence() }
        }
        RunLoop.main.add(timer, forMode: .common)
        silenceTimer = timer
    }

    private func cancelSilenceCheck() {
        silenceTimer?.invalidate()
        silenceTimer = nil
    }

    private func checkSilence() {
        guard wanted == nil else { return cancelSilenceCheck() }
        if let engine, let mixer, engine.isRunning, !mixer.isSilent { return }
        let reachedSilence = mixer?.isSilent ?? true
        tearDown()
        log?(reachedSilence ? "mixer silent; engine stopped" : "engine stopped before reaching silence")
    }
}
