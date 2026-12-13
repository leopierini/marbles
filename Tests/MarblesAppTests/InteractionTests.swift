import AppKit
import MarblesContent
import NoiseKit
import SwiftUI
import XCTest
@testable import MarblesApp

/// Send local events only to a transparent test window. No system input, real audio or user preferences.
@MainActor
final class InteractionTests: XCTestCase {
    func testMarbleGestures() throws {
        try exercisePanel(reduced: false)
    }

    func testMarbleGesturesWithReducedMotion() throws {
        try exercisePanel(reduced: true)
    }

    private func exercisePanel(reduced: Bool) throws {
        _ = NSApplication.shared
        let content = try BundledContent.load()
        let player = Player(audio: SilentOutput(), clock: SystemClock(), settings: TestSettings(),
                            route: RouteState(deviceUID: "test", kind: .speakers, systemVolume: 0.4))
        var evidence: SoundID?
        let main = MainView(player: player, content: content, reduced: reduced) { evidence = $0 }
        let root = NSHostingView(rootView: main)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: root.fittingSize),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = root
        window.alphaValue = 0
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        root.layoutSubtreeIfNeeded()

        func send(_ type: NSEvent.EventType, _ location: CGPoint) throws {
            let point = CGPoint(x: location.x, y: root.bounds.height - location.y)
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                        timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: window.windowNumber, context: nil,
                                                        eventNumber: 1, clickCount: 1, pressure: 1))
            window.sendEvent(event)
        }
        func click(_ from: CGPoint, dragTo to: CGPoint? = nil) throws {
            try send(.leftMouseDown, from)
            if let to {
                try send(.leftMouseDragged, CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2))
                try send(.leftMouseDragged, to)
            }
            try send(.leftMouseUp, to ?? from)
            RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        }

        let center = root.bounds.midX
        let well = CGPoint(x: center, y: Theme.panelPadding + Theme.wellTop + Theme.wellDiameter / 2)
        let trayY = root.bounds.height - Theme.panelPadding - Theme.volumeRowHeight - Theme.volumeTop
            - Theme.trayLabelsHeight - Theme.trayLabelsTop - Theme.trayHeight / 2
        let pink = CGPoint(x: center, y: trayY)
        let between = CGPoint(x: center, y: trayY - 55)
        try click(pink, dragTo: between)
        XCTAssertNil(player.playing)
        try click(pink, dragTo: well)
        XCTAssertEqual(player.playing, .pink)
        try click(between)
        XCTAssertEqual(evidence, .pink)
        try click(well, dragTo: pink)
        XCTAssertNil(player.playing)
        try click(pink)
        XCTAssertEqual(player.playing, .pink)
        try click(well)
        XCTAssertNil(player.playing)
        // A click that drifts a few points still plays and stops.
        try click(pink, dragTo: CGPoint(x: pink.x + 6, y: pink.y + 3))
        XCTAssertEqual(player.playing, .pink)
        try click(well, dragTo: CGPoint(x: well.x - 5, y: well.y + 4))
        XCTAssertNil(player.playing)
        try click(CGPoint(x: center, y: root.bounds.height - Theme.panelPadding - Theme.volumeRowHeight / 2))
        XCTAssertEqual(player.volume, 0.5, accuracy: 0.03)
    }
}

private final class SilentOutput: AudioControlling {
    func play(_ id: SoundID) {}
    func stop(fade: TimeInterval) {}
    func setVolume(_ v: Double) {}
}

private final class TestSettings: SettingsStoring {
    var lastSound: String?
    var volume: Double?
    var autoStopMinutes: Int?
}
