import AppKit
import NoiseKit
import SwiftUI

/// The panel's content: the main screen, or the evidence card of one sound, never both. Tapping a sound's evidence
/// row opens its card; "Done" returns to the main screen.
struct RootView: View {
    @ObservedObject private var player: Player
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private let content: EvidenceContent

    @State private var card: SoundID?

    init(player: Player, content: EvidenceContent) {
        self.player = player
        self.content = content
    }

    var body: some View {
        ZStack(alignment: .top) {
            if let card {
                let sound = content.content(for: card)
                EvidenceCardView(
                    sound: sound,
                    sources: sound.card.sources.map(content.source),
                    onOpen: { NSWorkspace.shared.open($0) },
                    onDone: { self.card = nil })
                    .transition(reduced ? .opacity : .scale(scale: 0.74, anchor: UnitPoint(x: 0.5, y: 0.62))
                        .combined(with: .opacity))
                    .zIndex(1)
            } else {
                MainView(player: player, content: content, reduced: reduced, onShowEvidence: { card = $0 })
                    .transition(.opacity)
            }
        }
        .background(Theme.palette(scheme).panel)
        .animation(reduced ? Motion.fade : Motion.card, value: card)
        .onChange(of: player.playbackFailed || player.needsHeadphonesNotice) { _, showNotice in
            if showNotice { card = nil }
        }
    }
}
