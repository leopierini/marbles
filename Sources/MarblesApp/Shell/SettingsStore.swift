import Foundation
import NoiseKit

/// The player's choices, kept in the user defaults between launches. A missing key reads as nil; setting nil
/// removes the key.
final class SettingsStore: SettingsStoring {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var lastSound: String? {
        get { defaults.string(forKey: Key.lastSound) }
        set { store(newValue, forKey: Key.lastSound) }
    }

    var volume: Double? {
        get { number(forKey: Key.volume)?.doubleValue }
        set { store(newValue, forKey: Key.volume) }
    }

    var autoStopMinutes: Int? {
        get {
            guard let minutes = number(forKey: Key.autoStopMinutes) else { return nil }
            return Int(exactly: minutes.doubleValue)
        }
        set { store(newValue, forKey: Key.autoStopMinutes) }
    }

    // UserDefaults bridges Bool to NSNumber. A corrupt true must never become maximum volume.
    private func number(forKey key: String) -> NSNumber? {
        guard let value = defaults.object(forKey: key) as? NSNumber,
              CFGetTypeID(value) != CFBooleanGetTypeID() else { return nil }
        return value
    }

    private func store(_ value: Any?, forKey key: String) {
        if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
    }

    private enum Key {
        static let lastSound = "lastSound"
        static let volume = "volume"
        static let autoStopMinutes = "autoStopMinutes"
    }
}
