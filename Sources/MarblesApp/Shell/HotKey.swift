import Carbon

/// One system-wide keyboard shortcut, registered with Carbon's hotkey API, which needs no Accessibility or Input
/// Monitoring permission. The handler is called on the main thread each time the combination is pressed. The
/// registration lasts as long as this object: deallocating it unregisters the hotkey and removes its event handler.
final class HotKey {
    /// The signature shared by this app's hotkeys ("MRBL"); the id tells them apart.
    private static let signature: OSType = 0x4D52_424C
    @MainActor private static var nextID: UInt32 = 1

    /// The status Carbon returned for the last registration attempt that failed, for diagnostics.
    @MainActor private(set) static var lastFailureStatus: OSStatus = noErr

    private let id: UInt32
    private let handler: () -> Void
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    /// Registers `keyCode` (a `kVK_…` virtual key code) with `modifiers` (Carbon flags such as `controlKey`).
    /// Returns nil when the system refuses, for example because another app holds the same combination.
    @MainActor init?(keyCode: UInt32, modifiers: UInt32, handler: @escaping () -> Void) {
        id = Self.nextID
        Self.nextID += 1
        self.handler = handler

        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        var status = InstallEventHandler(
            GetApplicationEventTarget(), hotKeyEventHandler, 1, &pressed,
            Unmanaged.passUnretained(self).toOpaque(), &eventHandlerRef)
        guard status == noErr else {
            Self.lastFailureStatus = status
            return nil
        }

        status = RegisterEventHotKey(
            keyCode, modifiers, EventHotKeyID(signature: Self.signature, id: id), GetApplicationEventTarget(), 0,
            &hotKeyRef)
        guard status == noErr else {
            Self.lastFailureStatus = status
            return nil
        }
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let eventHandlerRef { RemoveEventHandler(eventHandlerRef) }
    }

    /// Calls the handler if `event` is this hotkey's press; returns whether it did.
    fileprivate func handle(_ event: EventRef?) -> Bool {
        var pressedID = EventHotKeyID()
        let status = GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &pressedID)
        guard status == noErr, pressedID.signature == Self.signature, pressedID.id == id else { return false }
        handler()
        return true
    }
}

/// The Carbon callback: hands the event to the `HotKey` passed as user data, or lets other handlers see it.
private func hotKeyEventHandler(_: EventHandlerCallRef?, event: EventRef?, userData: UnsafeMutableRawPointer?)
    -> OSStatus
{
    guard let userData else { return OSStatus(eventNotHandledErr) }
    let hotKey = Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue()
    return hotKey.handle(event) ? noErr : OSStatus(eventNotHandledErr)
}
