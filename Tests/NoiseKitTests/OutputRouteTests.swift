import XCTest
@testable import NoiseKit

// Fixtures. Data sources are the four-character codes Core Audio reports for kAudioDevicePropertyDataSource.

/// Observed on this Mac (MacBook Air, Apple silicon, macOS 27.2) with a Core Audio probe on 2026-12-11: the built-in
/// speakers are their own device with built-in transport ('bltn') and the internal-speaker data source 'ispk'.
let fixtureInternalSpeakers = OutputDevice(
    uid: "BuiltInSpeakerDevice", name: "MacBook Air Speakers", transport: .builtIn, dataSource: "ispk")

/// Not observed on this machine: no wired headphones were plugged in during the probe. On Apple silicon the
/// headphone jack is a second built-in device; this UID and name are the values such Macs commonly report, and
/// 'hdpn' is Apple's headphone output code (kIOAudioOutputPortSubTypeHeadphones in IOAudioTypes.h).
let fixtureHeadphoneJack = OutputDevice(
    uid: "BuiltInHeadphoneOutputDevice", name: "External Headphones", transport: .builtIn, dataSource: "hdpn")

/// Not observed on this machine: the older shape, one built-in device whose data source switches to 'hdpn' when
/// headphones are plugged in. The UID is the form Intel Macs report for their built-in output.
let fixtureOlderMacJackByDataSource = OutputDevice(
    uid: "AppleHDAEngineOutput:1B,0,1,1:0", name: "Built-in Output", transport: .builtIn, dataSource: "hdpn")

/// Not observed on this machine: the same older device with the internal speakers selected.
let fixtureOlderMacSpeakersByDataSource = OutputDevice(
    uid: "AppleHDAEngineOutput:1B,0,1,1:0", name: "Built-in Output", transport: .builtIn, dataSource: "ispk")

/// Observed on this Mac: the default output during the probe, Bluetooth earbuds ('blue') with no data source. The
/// Bluetooth address in the UID and the owner's name in the device name are replaced.
let fixtureBluetoothEarbuds = OutputDevice(
    uid: "00-00-00-00-00-00:output", name: "AirPods Pro", transport: .bluetooth, dataSource: nil)

final class OutputRouteTests: XCTestCase {
    private func dev(_ t: Transport) -> OutputDevice {
        OutputDevice(uid: "Device", name: "Device", transport: t, dataSource: nil)
    }

    func testInternalSpeakersAreSpeakers() { XCTAssertEqual(classify(fixtureInternalSpeakers), .speakers) }

    func testHeadphoneJackIsHeadphones() { XCTAssertEqual(classify(fixtureHeadphoneJack), .headphones) }

    func testMonitorAndAirPlayAreSpeakers() {
        for t in [Transport.hdmi, .displayPort, .airPlay] { XCTAssertEqual(classify(dev(t)), .speakers) }
    }

    func testUSBAndBluetoothAreUnknown() {
        for t in [Transport.usb, .bluetooth, .virtual, .aggregate, .other] { XCTAssertEqual(classify(dev(t)), .unknown) }
    }

    func testOlderMacSingleDeviceFollowsDataSource() {
        XCTAssertEqual(classify(fixtureOlderMacJackByDataSource), .headphones)
        XCTAssertEqual(classify(fixtureOlderMacSpeakersByDataSource), .speakers)
    }

    func testHeadphoneJackWithoutDataSourceIsFoundByUID() {
        let jack = OutputDevice(uid: "BuiltInHeadphoneOutputDevice", name: "External Headphones", transport: .builtIn,
                                dataSource: nil)
        XCTAssertEqual(classify(jack), .headphones)
    }

    func testBuiltInWithoutDataSourceIsSpeakers() {
        let speakers = OutputDevice(uid: "BuiltInSpeakerDevice", name: "MacBook Air Speakers", transport: .builtIn,
                                    dataSource: nil)
        XCTAssertEqual(classify(speakers), .speakers)
    }

    func testBluetoothEarbudsAreUnknown() { XCTAssertEqual(classify(fixtureBluetoothEarbuds), .unknown) }
}
