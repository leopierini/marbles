import AppKit
import Carbon
import MarblesContent
import NoiseKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var player: Player?
    private var audio: AudioOutput?
    private var routeMonitor: RouteMonitor?
    private var wakeObserver: NSObjectProtocol?
    private var panel: PanelController?
    private var statusItem: StatusItemController?
    private var shortcut: HotKey?
    /// Set by `main.swift` when the app is launched with `--tune`.
    var showsTuningWindow = false // Temporary: brown tuning
    private var tuningWindow: TuningWindowController? // Temporary: brown tuning

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let content = BundledContent.loadOrExit()
        let player = startPlayer(settings: SettingsStore())

        let root = NSHostingView(rootView: PanelContent(player: player, content: content, generation: 0))
        let panel = PanelController(root: root)
        // A new identity drops any card left open, so each opening shows the main screen.
        panel.onWillOpen = {
            root.rootView = PanelContent(player: player, content: content, generation: root.rootView.generation + 1)
        }
        self.panel = panel
        shortcut = registerShortcut(player: player)
        statusItem = StatusItemController(player: player, panel: panel, content: content, shortcutActive: shortcut != nil)
        if showsTuningWindow, let audio { tuningWindow = TuningWindowController(player: player, audio: audio) } // Temporary: brown tuning
    }

    /// Control-Option-N plays or stops the last sound from anywhere. If the system refuses the combination, the app
    /// carries on without it.
    @MainActor private func registerShortcut(player: Player) -> HotKey? {
        let hotKey = HotKey(keyCode: UInt32(kVK_ANSI_N), modifiers: UInt32(controlKey | optionKey)) { [weak player] in
            MainActor.assumeIsolated { player?.toggle() }
        }
        if hotKey == nil {
            FileHandle.standardError.write(
                Data("[hotkey] could not register Control-Option-N: status \(HotKey.lastFailureStatus)\n".utf8))
        }
        return hotKey
    }

    /// Builds the player on the real audio output, clock and output-device monitor.
    @MainActor private func startPlayer(settings: SettingsStoring) -> Player {
        let audio = AudioOutput()
        audio.log = { FileHandle.standardError.write(Data("[audio] \($0)\n".utf8)) }
        let monitor = RouteMonitor { [weak self] route in
            MainActor.assumeIsolated { self?.player?.routeChanged(route) }
        }
        let player = Player(audio: audio, clock: SystemClock(), settings: settings, route: monitor.current)
        player.refreshRoute = { [weak monitor] in monitor?.refresh() }
        // A device-change notification can reach the engine before Core Audio's route listener.
        // Recheck the route and deadline before resuming on a potentially different output.
        audio.beforeResume = { [weak monitor, weak player] in
            MainActor.assumeIsolated {
                monitor?.refresh()
                player?.wake()
            }
        }
        audio.onPlaybackFailed = { [weak player] in
            MainActor.assumeIsolated { player?.outputFailed() }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak monitor, weak player] _ in
            MainActor.assumeIsolated {
                monitor?.refresh()
                player?.wake()
            }
        }
        self.audio = audio
        self.routeMonitor = monitor
        self.player = player
        return player
    }
}

/// The panel's content, under an identity that changes each time the panel opens.
private struct PanelContent: View {
    let player: Player
    let content: EvidenceContent
    let generation: Int

    var body: some View {
        RootView(player: player, content: content).id(generation)
    }
}

/// Wall-clock time and one-shot timers on the main queue. Cancelling is idempotent and harmless after the timer
/// has fired.
struct SystemClock: NoiseKit.Clock {
    var now: Date { Date() }

    func after(_ s: TimeInterval, _ work: @escaping () -> Void) -> () -> Void {
        let item = DispatchWorkItem(block: work)
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: item)
        return { item.cancel() }
    }
}
