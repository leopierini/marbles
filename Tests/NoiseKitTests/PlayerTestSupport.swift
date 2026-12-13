import Foundation
@testable import NoiseKit

/// Records every call the player makes to the audio side.
final class FakeAudio: AudioControlling {
    enum Call: Equatable {
        case play(SoundID)
        case stop(TimeInterval)
        case setVolume(Double)
    }

    private(set) var calls: [Call] = []
    var last: Call? { calls.last }

    func play(_ id: SoundID) { calls.append(.play(id)) }
    func stop(fade: TimeInterval) { calls.append(.stop(fade)) }
    func setVolume(_ v: Double) { calls.append(.setVolume(v)) }
}

/// A clock moved by hand. `advance` moves time and fires the timers that fall due, in order; `jump` moves time
/// without firing anything, as when the Mac sleeps.
final class FakeClock: Clock {
    private struct Timer {
        let id: Int
        let due: Date
        let work: () -> Void
    }

    private(set) var now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private var timers: [Timer] = []
    private var nextID = 0

    func after(_ s: TimeInterval, _ work: @escaping () -> Void) -> () -> Void {
        let id = nextID
        nextID += 1
        timers.append(Timer(id: id, due: now.addingTimeInterval(s), work: work))
        return { [weak self] in self?.timers.removeAll { $0.id == id } }
    }

    /// Moves `now` forward by `s` seconds, firing every timer due by then (including ones scheduled while firing),
    /// earliest first, with `now` set to each timer's due time as it fires.
    func advance(_ s: TimeInterval) {
        let target = now.addingTimeInterval(s)
        while let next = timers.filter({ $0.due <= target }).min(by: { ($0.due, $0.id) < ($1.due, $1.id) }) {
            timers.removeAll { $0.id == next.id }
            now = max(now, next.due)
            next.work()
        }
        now = target
    }

    /// Moves `now` forward by `s` seconds without firing any timer.
    func jump(by s: TimeInterval) { now = now.addingTimeInterval(s) }
}

/// Settings kept in memory.
final class FakeSettings: SettingsStoring {
    var lastSound: String?
    var volume: Double?
    var autoStopMinutes: Int?
}
