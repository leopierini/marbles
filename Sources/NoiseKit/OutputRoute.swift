import Foundation

/// How an output device is connected, as Core Audio reports it.
public enum Transport: Sendable { case builtIn, bluetooth, usb, hdmi, displayPort, airPlay, virtual, aggregate, other }

/// What the sound comes out of, as far as macOS lets the app know.
public enum OutputKind: Sendable { case speakers, headphones, unknown }

/// The current default output device.
public struct OutputDevice: Equatable, Sendable {
    public let uid, name: String
    public let transport: Transport
    /// The four-character code of the device's selected output data source, such as "ispk" (internal speakers) or
    /// "hdpn" (headphones), when the device has one.
    public let dataSource: String?

    public init(uid: String, name: String, transport: Transport, dataSource: String?) {
        self.uid = uid
        self.name = name
        self.transport = transport
        self.dataSource = dataSource
    }
}

/// What the player needs to know about the output: which device, what kind, and the system volume when the device
/// exposes one (0...1).
public struct RouteState: Equatable, Sendable {
    public let deviceUID: String
    public let kind: OutputKind
    public let systemVolume: Double?

    public init(deviceUID: String, kind: OutputKind, systemVolume: Double?) {
        self.deviceUID = deviceUID
        self.kind = kind
        self.systemVolume = systemVolume
    }
}

/// Built-in output is headphones when its data source is the headphone output (older Macs: one device whose data
/// source switches) or its UID names one (Apple silicon: the jack is a separate device, often without a data
/// source); otherwise it is the internal speakers. Monitors and AirPlay are speakers. USB, Bluetooth and the rest
/// cannot be told apart, so they are unknown.
public func classify(_ d: OutputDevice) -> OutputKind {
    switch d.transport {
    case .builtIn:
        let headphones = d.dataSource == "hdpn" || d.uid.range(of: "headphone", options: .caseInsensitive) != nil
        return headphones ? .headphones : .speakers
    case .hdmi, .displayPort, .airPlay:
        return .speakers
    case .usb, .bluetooth, .virtual, .aggregate, .other:
        return .unknown
    }
}
