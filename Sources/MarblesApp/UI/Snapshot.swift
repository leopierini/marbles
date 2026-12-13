import AppKit
import MarblesContent
import NoiseKit
import SwiftUI

/// Renders the main screen and the evidence cards in their reference states to PNG files, at 2x, on the panel's own background with its
/// rounded corners. Each state is reached through the player's public API, on a player that makes no sound, never
/// fires a timer and keeps its settings in memory.
@MainActor enum Snapshot {
    private struct Shot {
        let file: String
        let scheme: ColorScheme
        let route: RouteState
        let taps: [SoundID]
        /// The sound whose evidence card is shown instead of the main screen.
        var card: SoundID?
        var failed = false
    }

    private static let speakers = RouteState(deviceUID: "snapshot-speakers", kind: .speakers, systemVolume: 0.5)
    private static let headphones = RouteState(deviceUID: "snapshot-headphones", kind: .headphones, systemVolume: 0.5)
    private static let loudHeadphones = RouteState(
        deviceUID: "snapshot-headphones", kind: .headphones, systemVolume: 0.7)

    private static let shots = [
        Shot(file: "playing-speech-light.png", scheme: .light, route: speakers, taps: [.speechShaped]),
        Shot(file: "stopped-light.png", scheme: .light, route: speakers, taps: []),
        Shot(file: "binaural-light.png", scheme: .light, route: headphones, taps: [.binaural]),
        Shot(file: "white-light.png", scheme: .light, route: speakers, taps: [.white]),
        Shot(file: "pink-dark.png", scheme: .dark, route: speakers, taps: [.pink]),
        Shot(file: "output-failed-light.png", scheme: .light, route: speakers, taps: [.pink], failed: true),
        Shot(file: "brown-light.png", scheme: .light, route: speakers, taps: [.brown]),
        Shot(file: "playing-speech-dark.png", scheme: .dark, route: speakers, taps: [.speechShaped]),
        Shot(file: "needs-headphones-light.png", scheme: .light, route: speakers, taps: [.white, .binaural]),
        Shot(file: "volume-warning-light.png", scheme: .light, route: loudHeadphones, taps: [.speechShaped]),
        Shot(file: "card-speech-light.png", scheme: .light, route: speakers, taps: [], card: .speechShaped),
        Shot(file: "card-white-light.png", scheme: .light, route: speakers, taps: [], card: .white),
        Shot(file: "card-binaural-light.png", scheme: .light, route: speakers, taps: [], card: .binaural),
        Shot(file: "card-brown-light.png", scheme: .light, route: speakers, taps: [], card: .brown),
        Shot(file: "card-speech-dark.png", scheme: .dark, route: speakers, taps: [], card: .speechShaped),
        Shot(file: "card-pink-light.png", scheme: .light, route: speakers, taps: [], card: .pink),
    ]

    /// Writes every state into `dir`, creating it if needed, and prints the path of each file written.
    static func renderAll(to dir: URL) throws {
        let content = try BundledContent.load()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for shot in shots {
            let player = Player(audio: SilentAudio(), clock: StoppedClock(), settings: MemorySettings(), route: shot.route)
            for sound in shot.taps { player.tap(sound) }
            if shot.failed { player.outputFailed() }
            let url = dir.appendingPathComponent(shot.file)
            try write(panel(screen(of: shot, player: player, content: content), scheme: shot.scheme), to: url)
            print(url.path)
        }
    }

    @ViewBuilder private static func screen(of shot: Shot, player: Player, content: EvidenceContent) -> some View {
        if let card = shot.card {
            let sound = content.content(for: card)
            EvidenceCardView(
                sound: sound, sources: sound.card.sources.map(content.source), onOpen: { _ in }, onDone: {})
        } else {
            MainView(player: player, content: content, reduced: true, onShowEvidence: { _ in })
        }
    }

    private static func panel(_ screen: some View, scheme: ColorScheme) -> some View {
        screen
            .clipShape(RoundedRectangle(cornerRadius: Theme.panelCornerRadius))
            .environment(\.colorScheme, scheme)
    }

    private static func write(_ view: some View, to url: URL) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        renderer.isOpaque = false
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw SnapshotError(description: "could not render \(url.lastPathComponent)") }
        try png.write(to: url)
    }
}

struct SnapshotError: Error, CustomStringConvertible {
    let description: String
}

private final class SilentAudio: AudioControlling {
    func play(_ id: SoundID) {}
    func stop(fade: TimeInterval) {}
    func setVolume(_ v: Double) {}
}

/// A clock whose timers never fire, so a snapshot's notice and countdown stay as they were set.
private struct StoppedClock: NoiseKit.Clock {
    var now: Date { Date(timeIntervalSinceReferenceDate: 0) }
    func after(_ s: TimeInterval, _ work: @escaping () -> Void) -> () -> Void { {} }
}

private final class MemorySettings: SettingsStoring {
    var lastSound: String?
    var volume: Double?
    var autoStopMinutes: Int?
}
