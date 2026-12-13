import XCTest
@testable import NoiseKit

@MainActor
final class PlayerTests: XCTestCase {
    private let audio = FakeAudio()
    private let clock = FakeClock()
    private let settings = FakeSettings()
    private lazy var p = make()

    private func make() -> Player {
        Player(audio: audio, clock: clock, settings: settings,
               route: RouteState(deviceUID: "dev", kind: .unknown, systemVolume: 0.3))
    }

    /// Reports a route to the player. Without `uid` the device stays the same one.
    private func route(_ kind: OutputKind, uid: String = "dev", vol: Double? = 0.3) {
        p.routeChanged(RouteState(deviceUID: uid, kind: kind, systemVolume: vol))
    }

    // MARK: Brief

    func testFirstLaunchDefaults() {
        XCTAssertNil(p.playing); XCTAssertEqual(p.selected, .speechShaped); XCTAssertEqual(p.volume, 0.33)
        XCTAssertNil(p.autoStopMinutes); XCTAssertEqual(audio.calls, [.setVolume(0.33)])
    }

    func testTapPlaysAndRemembers() {
        p.tap(.pink); XCTAssertEqual(p.playing, .pink); XCTAssertEqual(settings.lastSound, "pink")
        XCTAssertEqual(audio.last, .play(.pink))
    }

    func testTapAnotherSwitches() {
        p.tap(.pink); p.tap(.brown); XCTAssertEqual(p.playing, .brown); XCTAssertEqual(audio.last, .play(.brown))
    }

    func testTapPlayingStops() {
        p.tap(.pink); p.tap(.pink); XCTAssertNil(p.playing); XCTAssertEqual(audio.last, .stop(Fade.stop))
        XCTAssertEqual(p.selected, .pink)
    }

    func testNeverPlaysOnInit() {
        settings.lastSound = "brown"; let p2 = make(); XCTAssertNil(p2.playing); XCTAssertEqual(p2.selected, .brown)
        XCTAssertFalse(audio.calls.contains(.play(.brown)))
    }

    func testBinauralRefusedOnSpeakers() {
        route(.speakers); p.tap(.white); p.tap(.binaural)
        XCTAssertEqual(p.playing, .white); XCTAssertTrue(p.needsHeadphonesNotice); clock.advance(3)
        XCTAssertFalse(p.needsHeadphonesNotice)
    }

    func testBinauralPlaysOnHeadphonesAndUnknown() {
        for k in [OutputKind.headphones, .unknown] {
            route(k); p.tap(.binaural); XCTAssertEqual(p.playing, .binaural); p.tap(.binaural)
        }
    }

    func testNewDeviceThatIsSpeakersStops() {
        route(.headphones, uid: "A"); p.tap(.white)
        p.routeChanged(.init(deviceUID: "B", kind: .speakers, systemVolume: 0.3))
        XCTAssertNil(p.playing); XCTAssertEqual(audio.last, .stop(Fade.stop))
    }

    func testBluetoothDropToSpeakersStops() {
        route(.unknown, uid: "BT"); p.tap(.pink)
        p.routeChanged(.init(deviceUID: "SPK", kind: .speakers, systemVolume: 0.3)); XCTAssertNil(p.playing)
    }

    func testVolumeChangeOnSameDeviceKeepsPlaying() {
        route(.speakers, uid: "A"); p.tap(.white)
        p.routeChanged(.init(deviceUID: "A", kind: .speakers, systemVolume: 0.9)); XCTAssertEqual(p.playing, .white)
    }

    func testSwitchToHeadphonesKeepsPlaying() {
        route(.speakers, uid: "A"); p.tap(.white)
        p.routeChanged(.init(deviceUID: "B", kind: .headphones, systemVolume: 0.3)); XCTAssertEqual(p.playing, .white)
    }

    func testAutoStop() {
        p.setAutoStop(minutes: 25); p.tap(.white); XCTAssertEqual(p.autoStopRemainingMinutes, 25)
        clock.advance(60 * 24.5); XCTAssertEqual(p.autoStopRemainingMinutes, 1); clock.advance(60)
        XCTAssertEqual(audio.last, .stop(Fade.autoStop)); XCTAssertNil(p.playing); XCTAssertEqual(settings.autoStopMinutes, 25)
    }

    func testAutoStopSetWhilePlayingRestarts() {
        p.tap(.white); clock.advance(600); p.setAutoStop(minutes: 45); XCTAssertEqual(p.autoStopRemainingMinutes, 45)
    }

    func testAutoStopNeverCancels() {
        p.setAutoStop(minutes: 25); p.tap(.white); p.setAutoStop(minutes: nil); clock.advance(3600)
        XCTAssertEqual(p.playing, .white)
    }

    func testWakeAfterDeadlineStops() {
        p.setAutoStop(minutes: 25); p.tap(.white); clock.jump(by: 3600) /* no timers fire */; p.wake()
        XCTAssertNil(p.playing); XCTAssertEqual(audio.last, .stop(Fade.stop))
    }

    func testToggle() {
        p.tap(.pink); p.toggle(); XCTAssertNil(p.playing); p.toggle(); XCTAssertEqual(p.playing, .pink)
    }

    func testToggleBinauralOnSpeakersOpensPanel() {
        route(.headphones); p.tap(.binaural); p.tap(.binaural); route(.speakers)
        var opened = false; p.onWantsPanel = { opened = true }
        p.toggle(); XCTAssertNil(p.playing); XCTAssertTrue(opened); XCTAssertTrue(p.needsHeadphonesNotice)
    }

    /// Adapted from the brief: there, the second step moved the same device from headphones to speakers and
    /// expected playback to continue, but such a move now stops playback (`testSameDeviceSwitchingToSpeakersStops`).
    /// The speakers case is checked instead with a sound started on speakers.
    func testVolumeWarning() {
        route(.speakers, vol: 0.7); p.tap(.white); XCTAssertFalse(p.showsSystemVolumeWarning); p.tap(.white)
        route(.headphones, vol: 0.7); XCTAssertFalse(p.showsSystemVolumeWarning); p.tap(.white)
        XCTAssertTrue(p.showsSystemVolumeWarning)
        route(.unknown, vol: nil); XCTAssertFalse(p.showsSystemVolumeWarning)
        route(.unknown, vol: 0.6); XCTAssertFalse(p.showsSystemVolumeWarning)
        route(.unknown, vol: 0.61); XCTAssertTrue(p.showsSystemVolumeWarning)
    }

    func testVolumeIsClampedAndSaved() {
        p.setVolume(1.4); XCTAssertEqual(p.volume, 1); XCTAssertEqual(settings.volume, 1); p.setVolume(-1)
        XCTAssertEqual(p.volume, 0)
    }

    func testStaleSettingsFallBack() {
        settings.lastSound = "purple"; settings.volume = 7; settings.autoStopMinutes = 13; let p2 = make()
        XCTAssertEqual(p2.selected, .speechShaped); XCTAssertEqual(p2.volume, 0.33); XCTAssertNil(p2.autoStopMinutes)
    }

    func testShortcutRechecksRouteBeforePlayingBinaural() {
        route(.headphones)
        p.tap(.binaural)
        p.toggle()
        p.refreshRoute = { [weak self] in self?.route(.speakers) }
        p.toggle()
        XCTAssertNil(p.playing)
        XCTAssertTrue(p.needsHeadphonesNotice)
        XCTAssertEqual(audio.last, .stop(Fade.stop))
    }

    func testOutputFailurePreservesRetryChoiceAndCancelsDeadline() {
        var requests = 0
        p.onWantsPanel = { requests += 1 }
        p.setAutoStop(minutes: 25)
        p.tap(.brown)
        clock.advance(60)
        p.outputFailed()
        XCTAssertTrue(p.playbackFailed)
        XCTAssertNil(p.playing)
        XCTAssertNil(p.autoStopRemainingMinutes)
        XCTAssertEqual(p.selected, .brown)
        p.outputFailed()
        XCTAssertEqual(requests, 1)
        p.toggle()
        XCTAssertFalse(p.playbackFailed)
        XCTAssertEqual(p.playing, .brown)
        clock.advance(24 * 60)
        XCTAssertEqual(p.autoStopRemainingMinutes, 1)
    }

    func testChangingRouteOrStoppingDismissesRefusal() {
        route(.speakers)
        p.tap(.binaural)
        route(.headphones)
        XCTAssertFalse(p.needsHeadphonesNotice)
        route(.speakers)
        p.tap(.white)
        p.tap(.binaural)
        p.toggle()
        XCTAssertFalse(p.needsHeadphonesNotice)
    }

    func testInvalidAndDuplicateVolumeChangesAreIgnored() {
        p.setVolume(.nan)
        p.setVolume(.infinity)
        p.setVolume(-.infinity)
        p.setVolume(Player.defaultVolume)
        XCTAssertEqual(audio.calls, [.setVolume(Player.defaultVolume)])
        XCTAssertNil(settings.volume)
    }

    // MARK: Added

    func testSameDeviceSwitchingToSpeakersStops() {
        for from in [OutputKind.headphones, .unknown] {
            route(from, uid: "Built-in"); p.tap(.white)
            route(.speakers, uid: "Built-in")
            XCTAssertNil(p.playing); XCTAssertEqual(audio.last, .stop(Fade.stop))
        }
    }

    func testSecondRefusedTapRestartsNotice() {
        route(.speakers); p.tap(.binaural); clock.advance(2)
        p.tap(.binaural); clock.advance(2); XCTAssertTrue(p.needsHeadphonesNotice)
        clock.advance(1); XCTAssertFalse(p.needsHeadphonesNotice)
    }

    func testRefusedTapChangesNothingElse() {
        route(.speakers); p.tap(.binaural)
        XCTAssertNil(p.playing); XCTAssertEqual(p.selected, .speechShaped); XCTAssertNil(settings.lastSound)
        XCTAssertEqual(audio.calls, [.setVolume(0.33)])
    }

    func testPlayingClearsNotice() {
        route(.speakers); p.tap(.binaural); p.tap(.white)
        XCTAssertFalse(p.needsHeadphonesNotice); clock.advance(3); XCTAssertFalse(p.needsHeadphonesNotice)
    }

    func testSwitchingSoundsSendsOnlyPlay() {
        p.tap(.pink); p.tap(.brown)
        XCTAssertEqual(audio.calls, [.setVolume(0.33), .play(.pink), .play(.brown)])
    }

    func testStoppingCancelsCountdown() {
        p.setAutoStop(minutes: 25); p.tap(.white); p.tap(.white)
        XCTAssertNil(p.autoStopRemainingMinutes); XCTAssertEqual(p.autoStopMinutes, 25)
        clock.advance(3600); XCTAssertEqual(audio.last, .stop(Fade.stop))
        p.tap(.pink); XCTAssertEqual(p.autoStopRemainingMinutes, 25)
    }

    func testDeviceChangeStopCancelsCountdown() {
        p.setAutoStop(minutes: 25); route(.headphones, uid: "A"); p.tap(.white)
        route(.speakers, uid: "B"); XCTAssertNil(p.autoStopRemainingMinutes)
        clock.advance(3600); XCTAssertEqual(audio.last, .stop(Fade.stop))
    }

    func testAutoStopClearsRemainingAndKeepsSetting() {
        p.setAutoStop(minutes: 25); p.tap(.white); clock.advance(60 * 25)
        XCTAssertNil(p.autoStopRemainingMinutes); XCTAssertEqual(p.autoStopMinutes, 25)
    }

    func testSwitchingSoundsKeepsCountdown() {
        p.setAutoStop(minutes: 25); p.tap(.white); clock.advance(600); p.tap(.pink)
        XCTAssertEqual(p.autoStopRemainingMinutes, 15)
    }

    func testCountdownStartsWithPlaybackNotWithSetting() {
        p.setAutoStop(minutes: 25); XCTAssertNil(p.autoStopRemainingMinutes); clock.advance(600)
        p.tap(.white); XCTAssertEqual(p.autoStopRemainingMinutes, 25)
    }

    func testWakeBeforeDeadlineKeepsPlayingAndUpdatesRemaining() {
        p.setAutoStop(minutes: 25); p.tap(.white); clock.jump(by: 600); p.wake()
        XCTAssertEqual(p.playing, .white); XCTAssertEqual(p.autoStopRemainingMinutes, 15)
        clock.advance(60 * 15); XCTAssertNil(p.playing); XCTAssertEqual(audio.last, .stop(Fade.autoStop))
    }

    func testValidSettingsAreRestored() {
        settings.lastSound = "binaural"; settings.volume = 0.8; settings.autoStopMinutes = 45; let p2 = make()
        XCTAssertEqual(p2.selected, .binaural); XCTAssertEqual(p2.volume, 0.8); XCTAssertEqual(p2.autoStopMinutes, 45)
        XCTAssertNil(p2.autoStopRemainingMinutes); XCTAssertEqual(audio.last, .setVolume(0.8))
    }

    func testUnsupportedAutoStopIsIgnored() {
        p.setAutoStop(minutes: 25); p.setAutoStop(minutes: 13)
        XCTAssertEqual(p.autoStopMinutes, 25); XCTAssertEqual(settings.autoStopMinutes, 25)
    }
}
