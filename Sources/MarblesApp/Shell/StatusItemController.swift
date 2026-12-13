import AppKit
import Combine
import NoiseKit

/// The menu bar icon. A left click opens or closes the panel; a right click, or a Control-click, shows the menu.
/// The icon is an empty circle while nothing plays and a filled one while a sound plays.
@MainActor final class StatusItemController: NSObject {
    private let player: Player
    private let panel: PanelController
    private let content: EvidenceContent
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var playingObserver: AnyCancellable?

    init(player: Player, panel: PanelController, content: EvidenceContent, shortcutActive: Bool) {
        self.content = content
        self.player = player
        self.panel = panel
        super.init()
        guard let button = item.button else { return }
        button.setAccessibilityLabel(AppIdentity.name)
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])

        // `$playing` gives the new value before the property changes, and the current one on subscribing.
        playingObserver = player.$playing.sink { [weak button] playing in
            button?.image = playing == nil ? Icon.stopped : Icon.playing
            let state = playing.map { content.content(for: $0).name } ?? Copy.silence
            button?.setAccessibilityValue(state)
            let shortcut = shortcutActive ? "Press ⌃⌥N to play or stop" : "The ⌃⌥N shortcut is unavailable"
            button?.toolTip = "\(AppIdentity.name): \(state)\n\(shortcut)\nRight-click for options"
        }
        player.onWantsPanel = { [weak self] in self?.openPanel() }
    }

    private func openPanel() {
        guard let button = item.button else { return }
        panel.open(relativeTo: button)
    }

    @objc private func clicked() {
        guard let button = item.button else { return }
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true
        if wantsMenu {
            panel.close()
            showMenu()
        } else {
            panel.toggle(relativeTo: button)
        }
    }

    // MARK: - Menu

    /// Shows a menu built now, so it reflects the current choices and countdown, from the icon as menu bar menus
    /// open.
    private func showMenu() {
        item.menu = makeMenu()
        item.button?.performClick(nil)
        item.menu = nil
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()

        let stopAfter = NSMenuItem(
            title: MenuText.stopAfter(minutesLeft: player.autoStopRemainingMinutes), action: nil, keyEquivalent: "")
        let choices = NSMenu()
        for minutes in [nil] + Player.autoStopChoices.map(Optional.some) {
            let choice = NSMenuItem(
                title: MenuText.autoStop(minutes), action: #selector(chooseAutoStop), keyEquivalent: "")
            choice.target = self
            choice.representedObject = minutes
            choice.state = player.autoStopMinutes == minutes ? .on : .off
            choices.addItem(choice)
        }
        stopAfter.submenu = choices
        menu.addItem(stopAfter)

        let login = NSMenuItem(title: MenuText.launchAtLogin, action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)

        let sources = NSMenuItem(title: MenuText.sources, action: nil, keyEquivalent: "")
        let papers = NSMenu()
        for source in content.sources {
            let paper = NSMenuItem(title: "\(source.authors) (\(source.year))", action: #selector(openSource), keyEquivalent: "")
            paper.target = self
            paper.representedObject = source.url
            paper.toolTip = source.journal
            papers.addItem(paper)
        }
        sources.submenu = papers
        menu.addItem(sources)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: MenuText.quit, action: #selector(NSApplication.terminate), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
        return menu
    }

    @objc private func chooseAutoStop(_ sender: NSMenuItem) {
        player.setAutoStop(minutes: sender.representedObject as? Int)
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            try LoginItem.setEnabled(!LoginItem.isEnabled)
            if LoginItem.requiresApproval { LoginItem.openSettings() }
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "Couldn’t change Launch at login"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func openSource(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.open(url)
    }
}

/// The menu's words.
private enum MenuText {
    static let launchAtLogin = "Launch at login"
    static let sources = "Sources"
    static let quit = "Quit"

    static func stopAfter(minutesLeft: Int?) -> String {
        guard let minutesLeft else { return "Stop after" }
        return "Stop after (\(minutesLeft) min left)"
    }

    /// A choice of the Stop after submenu; nil is Never.
    static func autoStop(_ minutes: Int?) -> String {
        guard let minutes else { return "Never" }
        return "\(minutes) min"
    }
}

/// The two icons, drawn as template images so the menu bar tints them for its appearance and highlight.
private enum Icon {
    static let stopped = circle(filled: false)
    static let playing = circle(filled: true)

    private static func circle(filled: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let lineWidth: CGFloat = 1.5
            let inset: CGFloat = 3
            NSColor.black.set()
            if filled {
                NSBezierPath(ovalIn: rect.insetBy(dx: inset, dy: inset)).fill()
            } else {
                let path = NSBezierPath(ovalIn: rect.insetBy(dx: inset + lineWidth / 2, dy: inset + lineWidth / 2))
                path.lineWidth = lineWidth
                path.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
