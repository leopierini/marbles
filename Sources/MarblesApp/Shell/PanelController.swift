import AppKit
import QuartzCore

/// The panel that opens under the status item: a borderless window with rounded corners and a soft shadow, holding
/// `root`, centred under the icon and kept inside the visible frame of that icon's screen. Its height follows the
/// content, with the top edge fixed under the menu bar.
///
/// It becomes key as it opens, without a Dock presence, so the first click inside works. It closes on a click
/// outside it, on Escape, and when it stops being key (another app activates, or this one resigns). Closing only
/// hides it.
@MainActor final class PanelController: NSObject, NSWindowDelegate {
    /// Called just before the panel opens, so the content can start over.
    var onWillOpen: (() -> Void)?

    var isOpen: Bool { panel.isVisible && !closing }

    private var closing = false
    private var presentation = 0

    private let panel = Panel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    /// Where the panel hangs while open.
    private var anchor: Anchor?
    private var outsideClickMonitor: Any?
    /// The time stamp of the click on the icon that last closed the panel through the outside-click monitor.
    private var iconClickThatClosed: TimeInterval?
    private var resignActiveObserver: NSObjectProtocol?

    private struct Anchor {
        /// The icon, in screen coordinates; the panel's centre aims for the icon's.
        let icon: NSRect
        /// The y of the panel's top edge.
        let top: CGFloat
        /// The visible frame of the icon's screen.
        let screen: NSRect
    }

    init(root: NSView) {
        super.init()
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.close() }
        panel.place = { [weak self] frame in self?.placed(frame) ?? frame }

        // The rounded corners clip the content; the window's shadow follows them.
        let container = NSView()
        container.wantsLayer = true
        container.layer?.cornerRadius = Theme.panelCornerRadius
        container.layer?.cornerCurve = .continuous
        container.layer?.masksToBounds = true
        root.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(root)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: container.topAnchor),
            root.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            root.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])
        panel.contentView = container
    }

    /// Opens or closes the panel. Called for a click on the icon: if the outside-click monitor already closed the
    /// panel for that same click, it stays closed.
    func toggle(relativeTo button: NSStatusBarButton) {
        if isOpen {
            close()
        } else if let closed = iconClickThatClosed, let now = NSApp.currentEvent?.timestamp,
                  abs(now - closed) < Self.sameClick {
            iconClickThatClosed = nil
        } else {
            open(relativeTo: button)
        }
    }

    /// Two time stamps this close together are the same click, seen twice.
    private static let sameClick: TimeInterval = 0.2

    /// Opens the panel under `button`, showing the main screen. Does nothing if it is already open.
    func open(relativeTo button: NSStatusBarButton) {
        guard !isOpen, let buttonWindow = button.window, let screen = buttonWindow.screen ?? NSScreen.main else {
            return
        }
        let icon = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let visible = screen.visibleFrame
        anchor = Anchor(icon: icon, top: min(icon.minY, visible.maxY) - Theme.panelMenuBarGap, screen: visible)

        presentation += 1
        closing = false
        panel.ignoresMouseEvents = false
        onWillOpen?()
        panel.contentView?.layoutSubtreeIfNeeded()
        let size = panel.contentView?.fittingSize ?? .zero
        // `place` puts it under the icon.
        panel.setFrame(NSRect(origin: .zero, size: size), display: false)
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        animate(entering: true)
        watchOutside()
    }

    func close() {
        guard isOpen else { return }
        stopWatchingOutside()
        closing = true
        panel.ignoresMouseEvents = true
        animate(entering: false)
    }

    /// Keep the window's layout and hit targets fixed. Only its presentation layer scales,
    /// around the point directly below the icon even when the panel is against a screen edge.
    private func animate(entering: Bool) {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let duration = reduced ? 0.12 : entering ? Motion.panelIn : Motion.panelOut
        if let layer = panel.contentView?.layer, let anchor, !reduced {
            let x = anchor.icon.midX - panel.frame.midX
            let y = panel.frame.height / 2
            let scale: CGFloat = entering ? 0.9 : 0.96
            let small = CATransform3DScale(CATransform3DMakeTranslation(x * (1 - scale), y * (1 - scale), 0),
                                           scale, scale, 1)
            let animation = CABasicAnimation(keyPath: "transform")
            animation.fromValue = entering ? small : CATransform3DIdentity
            animation.toValue = entering ? CATransform3DIdentity : small
            animation.timingFunction = CAMediaTimingFunction(name: entering ? .easeOut : .easeIn)
            animation.duration = duration
            layer.add(animation, forKey: "panelMotion")
        }
        let generation = presentation
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            panel.animator().alphaValue = entering ? 1 : 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !entering, self.presentation == generation else { return }
                self.panel.orderOut(nil)
                self.closing = false
            }
        }
    }

    // MARK: - Placement

    /// `frame` moved so its top edge is at the anchor and it is centred under the icon, shifted sideways as needed
    /// to stay inside the screen's visible frame.
    private func placed(_ frame: NSRect) -> NSRect {
        guard let anchor else { return frame }
        var frame = frame
        frame.origin.y = anchor.top - frame.height
        let lowest = anchor.screen.minX + Theme.panelScreenMargin
        let highest = anchor.screen.maxX - Theme.panelScreenMargin - frame.width
        frame.origin.x = max(lowest, min(anchor.icon.midX - frame.width / 2, highest))
        return frame
    }

    func windowDidResize(_ notification: Notification) {
        panel.invalidateShadow()
    }

    // MARK: - Closing

    func windowDidResignKey(_ notification: Notification) {
        close()
    }

    /// Clicks in other apps, on the desktop or in the menu bar reach a global monitor; the app resigning active is
    /// watched too, in case it was active. The system may draw the icon in another process, so a click on it can
    /// reach the monitor as well as the icon, or only the monitor: either way it closes the panel, once.
    private func watchOutside() {
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return }
                // Without a window, the location is in screen coordinates.
                if event.window == nil, self.anchor?.icon.contains(event.locationInWindow) == true {
                    self.iconClickThatClosed = event.timestamp
                }
                self.close()
            }
        }
        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    private func stopWatchingOutside() {
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
        if let resignActiveObserver { NotificationCenter.default.removeObserver(resignActiveObserver) }
        resignActiveObserver = nil
    }
}

/// A borderless panel that can become key, closes on Escape, and passes every frame it is given (by the controller,
/// or by Auto Layout when the content's height changes) through `place`.
private final class Panel: NSPanel {
    var place: ((NSRect) -> NSRect)?
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        super.setFrame(place?(frameRect) ?? frameRect, display: flag)
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}
