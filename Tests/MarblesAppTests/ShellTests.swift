import MarblesContent
import NoiseKit
import XCTest
@testable import MarblesApp

final class ShellTests: XCTestCase {
    func testPackageIncludesAllSounds() throws {
        XCTAssertEqual(try BundledContent.load().sounds.map(\.id), SoundID.allCases)
    }

    func testMalformedPreferencesStayOutOfControls() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "volume")
        defaults.set(25.5, forKey: "autoStopMinutes")
        let settings = SettingsStore(defaults: defaults)
        XCTAssertNil(settings.volume)
        XCTAssertNil(settings.autoStopMinutes)
        defaults.set(["cutAboveHz": -100, "width": 2, "rumbleHz": 1000, "loudnessDB": 80],
                     forKey: TuningValues.defaultsKey)
        XCTAssertEqual(TuningValues(loadingFrom: defaults), TuningValues())
    }

    func testSavedSettingsRoundTrip() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = SettingsStore(defaults: defaults)
        first.lastSound = "pink"
        first.volume = 0.4
        first.autoStopMinutes = 45
        let second = SettingsStore(defaults: defaults)
        XCTAssertEqual(second.lastSound, "pink")
        XCTAssertEqual(second.volume, 0.4)
        XCTAssertEqual(second.autoStopMinutes, 45)
        second.autoStopMinutes = nil
        XCTAssertNil(first.autoStopMinutes)
    }
}
