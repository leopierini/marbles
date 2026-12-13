import Combine
import Foundation

/// The audio side the player drives.
@MainActor public protocol AudioControlling: AnyObject {
    /// Plays `id`; from another sound the audio crossfades by itself.
    func play(_ id: SoundID)
    func stop(fade: TimeInterval)
    func setVolume(_ v: Double)
}

/// Wall-clock time and one-shot timers. `after` returns a function that cancels the timer.
public protocol Clock {
    var now: Date { get }
    func after(_ s: TimeInterval, _ work: @escaping () -> Void) -> () -> Void
}

/// Choices kept between launches. Values may be missing or stale; the player checks them.
public protocol SettingsStoring: AnyObject {
    var lastSound: String? { get set }
    var volume: Double? { get set }
    var autoStopMinutes: Int? { get set }
}

/// The app's behaviour: what plays, what is remembered, and when playback is refused or stopped. Every UI element
/// and the global shortcut drive it; it never starts playing by itself.
@MainActor public final class Player: ObservableObject {
    public static let defaultSound = SoundID.speechShaped
    public static let defaultVolume = 0.33
    public static let autoStopChoices = [25, 45, 90]
    /// How long the "needs headphones" notice stays up after a refused binaural tap.
    public static let noticeDuration: TimeInterval = 3
    /// Above this system volume, on an output that may be headphones, the app suggests lowering it.
    public static let systemVolumeWarningThreshold = 0.6

    @Published public private(set) var playing: SoundID?
    /// The last sound played; `defaultSound` on first launch.
    @Published public private(set) var selected: SoundID
    @Published public private(set) var volume: Double
    /// nil means Never.
    @Published public private(set) var autoStopMinutes: Int?
    /// Whole minutes left before auto-stop, rounded up; nil when no countdown runs.
    @Published public private(set) var autoStopRemainingMinutes: Int?
    @Published public private(set) var needsHeadphonesNotice = false
    @Published public private(set) var playbackFailed = false
    @Published public private(set) var route: RouteState

    /// Reveal a refused shortcut or an output failure even when the panel was closed.
    public var onWantsPanel: (() -> Void)?
    /// Ask the host for any route change still waiting in the system event queue before starting.
    public var refreshRoute: (() -> Void)?

    public var showsSystemVolumeWarning: Bool {
        guard playing != nil, route.kind != .speakers, let v = route.systemVolume else { return false }
        return v > Self.systemVolumeWarningThreshold
    }

    private let audio: AudioControlling
    private let clock: Clock
    private let settings: SettingsStoring
    private var autoStopDeadline: Date?
    private var cancelAutoStopTimer: (() -> Void)?
    private var cancelNoticeTimer: (() -> Void)?

    public init(audio: AudioControlling, clock: Clock, settings: SettingsStoring, route: RouteState) {
        self.audio = audio
        self.clock = clock
        self.settings = settings
        self.route = route
        selected = settings.lastSound.flatMap(SoundID.init(rawValue:)) ?? Self.defaultSound
        if let v = settings.volume, (0...1).contains(v) { volume = v } else { volume = Self.defaultVolume }
        if let m = settings.autoStopMinutes, Self.autoStopChoices.contains(m) { autoStopMinutes = m }
        audio.setVolume(volume)
    }

    /// A tray marble plays its sound; the playing marble stops it.
    public func tap(_ id: SoundID) {
        if playing == id { stop(fade: Fade.stop) } else { start(id) }
    }

    /// The global shortcut: stops what plays, or plays the last sound.
    public func toggle() {
        if playing != nil {
            stop(fade: Fade.stop)
        } else if !start(selected) {
            onWantsPanel?()
        }
    }

    public func setVolume(_ v: Double) {
        guard v.isFinite else { return }
        let clamped = min(max(v, 0), 1)
        guard clamped != volume else { return }
        volume = clamped
        settings.volume = volume
        audio.setVolume(volume)
    }

    /// Sets the auto-stop time (25, 45 or 90 minutes, or nil for Never). While playing, the countdown starts over.
    public func setAutoStop(minutes: Int?) {
        if let m = minutes, !Self.autoStopChoices.contains(m) { return }
        autoStopMinutes = minutes
        settings.autoStopMinutes = minutes
        if playing != nil { startCountdown() }
    }

    /// Stops playback when the output becomes speakers: a new device that is speakers (headphones unplugged, a
    /// Bluetooth headset dropped), or the same device switching to speakers. A volume change keeps playing.
    public func routeChanged(_ r: RouteState) {
        let old = route
        guard old != r else { return }
        route = r
        if r.kind != .speakers { hideHeadphonesNotice() }
        guard playing != nil, r.kind == .speakers else { return }
        if r.deviceUID != old.deviceUID || old.kind != .speakers { stop(fade: Fade.stop) }
    }

    /// The output has exhausted its retries and released the engine. Keep the selection for a retry.
    public func outputFailed() {
        guard playing != nil else { return }
        playing = nil
        endCountdown()
        hideHeadphonesNotice()
        playbackFailed = true
        onWantsPanel?()
    }

    /// Call after the Mac wakes: timers do not run during sleep, so a deadline may have passed.
    public func wake() {
        guard autoStopDeadline != nil else { return }
        cancelAutoStopTimer?()
        countdownTick()
    }

    // MARK: Private

    /// Plays `id`, or refuses binaural beats on speakers and shows the notice. Returns whether it plays.
    @discardableResult private func start(_ id: SoundID) -> Bool {
        refreshRoute?()
        if playbackFailed { playbackFailed = false }
        if id == .binaural && route.kind == .speakers {
            showHeadphonesNotice()
            return false
        }
        let wasPlaying = playing != nil
        audio.play(id)
        playing = id
        selected = id
        settings.lastSound = id.rawValue
        hideHeadphonesNotice()
        if !wasPlaying { startCountdown() }
        return true
    }

    private func stop(fade: TimeInterval) {
        hideHeadphonesNotice()
        audio.stop(fade: fade)
        playing = nil
        endCountdown()
    }

    private func startCountdown() {
        endCountdown()
        guard let m = autoStopMinutes else { return }
        autoStopDeadline = clock.now.addingTimeInterval(TimeInterval(m) * 60)
        countdownTick()
    }

    private func endCountdown() {
        cancelAutoStopTimer?()
        cancelAutoStopTimer = nil
        autoStopDeadline = nil
        autoStopRemainingMinutes = nil
    }

    /// Updates the minutes left and sets a timer for the moment they next change, or stops when the deadline has
    /// passed.
    private func countdownTick() {
        guard let deadline = autoStopDeadline else { return }
        let left = deadline.timeIntervalSince(clock.now)
        // A small tolerance keeps rounding in Date arithmetic from showing one minute too many.
        let minutes = Int((left / 60 - 1e-9).rounded(.up))
        guard minutes > 0 else {
            // A deadline that passed during sleep stops at once, with no long fade on whatever output is current.
            stop(fade: left < -1 ? Fade.stop : Fade.autoStop)
            return
        }
        autoStopRemainingMinutes = minutes
        let untilNextMinute = left - TimeInterval(minutes - 1) * 60
        cancelAutoStopTimer = clock.after(untilNextMinute) { [weak self] in self?.countdownTick() }
    }

    private func showHeadphonesNotice() {
        cancelNoticeTimer?()
        needsHeadphonesNotice = true
        cancelNoticeTimer = clock.after(Self.noticeDuration) { [weak self] in self?.hideHeadphonesNotice() }
    }

    private func hideHeadphonesNotice() {
        guard needsHeadphonesNotice else { return }
        cancelNoticeTimer?()
        cancelNoticeTimer = nil
        needsHeadphonesNotice = false
    }
}
