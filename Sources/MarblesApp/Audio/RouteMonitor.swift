import AudioToolbox
import CoreAudio
import Foundation
import NoiseKit

/// Watches the default output device: which device it is, how it is connected, its selected data source and its
/// system volume. Delivers a `RouteState` on the main queue once at start and again whenever any of them changes.
/// Create, use and release it on the main thread.
@MainActor final class RouteMonitor {
    private(set) var current: RouteState
    private let onChange: (RouteState) -> Void

    /// The one block registered for every property watched, so that each registration can be removed with it.
    private var listener: AudioObjectPropertyListenerBlock?
    /// Every registration made with `listener`, to remove when the device changes or the monitor goes away.
    private var registrations: [(object: AudioObjectID, address: AudioObjectPropertyAddress)] = []
    private var device: AudioObjectID

    init(onChange: @escaping (RouteState) -> Void) {
        self.onChange = onChange
        device = Self.defaultOutputDevice()
        current = Self.state(of: device)

        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        self.listener = listener
        listen(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        listenToDevice()

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // Cover a route change between the initial read and listener registration.
            let initial = current
            refresh()
            if initial == current { onChange(current) }
        }
    }

    deinit {
        MainActor.assumeIsolated { removeListeners { _ in true } }
    }

    // MARK: - Changes

    func refresh() {
        let newDevice = Self.defaultOutputDevice()
        if newDevice != device {
            removeListeners { $0 == device }
            device = newDevice
            listenToDevice()
        }
        let state = Self.state(of: device)
        guard state != current else { return }
        current = state
        onChange(state)
    }

    private func listenToDevice() {
        guard device != kAudioObjectUnknown else { return }
        listen(device, kAudioDevicePropertyDataSource, scope: kAudioDevicePropertyScopeOutput)
        listen(device, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput)
    }

    /// Registers `listener` for one property, if the object has it.
    private func listen(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope) {
        guard let listener else { return }
        var address = Self.address(selector, scope: scope)
        guard AudioObjectHasProperty(object, &address),
              AudioObjectAddPropertyListenerBlock(object, &address, DispatchQueue.main, listener) == noErr
        else { return }
        registrations.append((object, address))
    }

    private func removeListeners(where matches: (AudioObjectID) -> Bool) {
        guard let listener else { return }
        registrations.removeAll { registration in
            guard matches(registration.object) else { return false }
            var address = registration.address
            AudioObjectRemovePropertyListenerBlock(registration.object, &address, DispatchQueue.main, listener)
            return true
        }
    }

    // MARK: - Reading Core Audio

    private static func state(of device: AudioObjectID) -> RouteState {
        let output = OutputDevice(
            uid: string(device, kAudioDevicePropertyDeviceUID) ?? "",
            name: string(device, kAudioObjectPropertyName) ?? "",
            transport: transport(read(device, kAudioDevicePropertyTransportType, as: UInt32.self) ?? 0),
            dataSource: read(device, kAudioDevicePropertyDataSource, scope: kAudioDevicePropertyScopeOutput, as: UInt32.self)
                .map(fourCharacterCode)
        )
        let volume = read(device, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput, as: Float32.self)
        return RouteState(deviceUID: output.uid, kind: classify(output), systemVolume: volume.map(Double.init))
    }

    private static func defaultOutputDevice() -> AudioObjectID {
        read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, as: AudioObjectID.self)
            ?? AudioObjectID(kAudioObjectUnknown)
    }

    private static func transport(_ code: UInt32) -> Transport {
        switch code {
        case kAudioDeviceTransportTypeBuiltIn: .builtIn
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: .bluetooth
        case kAudioDeviceTransportTypeUSB: .usb
        case kAudioDeviceTransportTypeHDMI: .hdmi
        case kAudioDeviceTransportTypeDisplayPort: .displayPort
        case kAudioDeviceTransportTypeAirPlay: .airPlay
        case kAudioDeviceTransportTypeVirtual: .virtual
        case kAudioDeviceTransportTypeAggregate, kAudioDeviceTransportTypeAutoAggregate: .aggregate
        default: .other
        }
    }

    /// "ispk" for 0x6973706B.
    private static func fourCharacterCode(_ code: UInt32) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func address(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    /// A fixed-size property value, or nil when the object does not have the property or it cannot be read.
    private static func read<T>(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, as type: T.Type
    ) -> T? {
        guard object != kAudioObjectUnknown else { return nil }
        var address = address(selector, scope: scope)
        guard AudioObjectHasProperty(object, &address) else { return nil }
        var size = UInt32(MemoryLayout<T>.size)
        let value = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { value.deallocate() }
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, value) == noErr,
              size == MemoryLayout<T>.size
        else { return nil }
        return value.pointee
    }

    /// A string property. Core Audio hands over a retained CFString.
    private static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        read(object, selector, as: Unmanaged<CFString>.self).map { $0.takeRetainedValue() as String }
    }
}
