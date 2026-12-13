import NoiseKit
import SwiftUI

/// The words of the main screen and the evidence card that are not about a sound. Everything about the sounds comes
/// from the content file.
enum Copy {
    static let silence = "Silence"
    static let silenceSubtitle = "In a quiet room, probably the best choice"
    static let tapToPlay = "Tap a marble to play it"
    static let outputFailed = "Audio unavailable"
    static let retryOutput = "Check your output and try again"
    static let needsHeadphones = "Needs headphones"
    static let systemVolumeWarning = "Mac volume is high. Lower it, raise this"
    static let volume = "Volume"
    static let notKnown = "Not known."
    static let readThePaper = "Read the paper"
    static let done = "Done"

    /// The accessibility label of a marble.
    static func marble(_ name: String, playing: Bool) -> String {
        playing ? "\(name), playing" : "\(name), not playing"
    }
}

/// The panel's one screen, top to bottom: the well, the sound's name and subtitle, its evidence level, the tray
/// and the volume.
struct MainView: View {
    @ObservedObject private var player: Player
    private let content: EvidenceContent
    private let onShowEvidence: (SoundID) -> Void

    @Environment(\.colorScheme) private var scheme
    private let reduced: Bool

    init(player: Player, content: EvidenceContent, reduced: Bool, onShowEvidence: @escaping (SoundID) -> Void) {
        self.reduced = reduced
        self.player = player
        self.content = content
        self.onShowEvidence = onShowEvidence
    }

    var body: some View {
        let palette = Theme.palette(scheme)
        let caption = caption
        VStack(spacing: 0) {
            WellView()
                .padding(.top, Theme.wellTop)

            VStack(spacing: 0) {
                Text(caption.name)
                    .textStyle(Theme.name)
                    .foregroundStyle(palette.primary)
                Text(caption.subtitle)
                    .textStyle(Theme.subtitle)
                    .foregroundStyle(palette.secondary)
                    .padding(.top, Theme.subtitleTop)
                evidenceRow(caption.evidence, palette: palette)
                    .frame(minHeight: Theme.evidence.lineHeight)
                    .padding(.top, Theme.evidenceTop)
            }
            .id(caption.name + caption.subtitle)
            .transition(Motion.caption(reduced: reduced))
            .padding(.top, Theme.nameTop)

            TrayView(playing: player.playing, content: content)
                .padding(.top, Theme.trayTop)

            VolumeSlider(value: player.volume) { player.setVolume($0) }
                .padding(.top, Theme.volumeTop)

            if player.showsSystemVolumeWarning {
                Text(Copy.systemVolumeWarning)
                    .textStyle(Theme.warning)
                    .foregroundStyle(palette.secondary)
                    .padding(.top, Theme.warningTop)
            }
        }
        .animation(Motion.fade, value: caption.name + caption.subtitle)
        .overlayPreferenceValue(MarbleAnchors.self) { anchors in
            MarbleLayer(anchors: anchors, playing: player.playing, content: content, reduced: reduced) { player.tap($0) }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(Theme.panelPadding)
        .frame(width: Theme.panelWidth)
        .background(palette.panel)
    }

    /// What the line under the subtitle shows.
    private enum EvidenceLine {
        /// The sound's evidence row, which opens its card.
        case level(SoundID)
        case tapToPlay
        /// Nothing, keeping the line's height.
        case empty
    }

    /// What the text under the well says: the refused binaural sound while its notice is up, else the playing
    /// sound, else silence. During the notice the well may hold another sound's marble, so no evidence row is
    /// shown: it would open a card for a sound that is not playing.
    private var caption: (name: String, subtitle: String, evidence: EvidenceLine) {
        if player.playbackFailed {
            return (Copy.outputFailed, Copy.retryOutput, .tapToPlay)
        }
        if player.needsHeadphonesNotice {
            return (content.content(for: .binaural).name, Copy.needsHeadphones, .empty)
        }
        guard let playing = player.playing else {
            return (Copy.silence, Copy.silenceSubtitle, .tapToPlay)
        }
        let sound = content.content(for: playing)
        return (sound.name, subtitle(of: sound), .level(playing))
    }

    /// Binaural beats say whether the output is surely headphones or may not be.
    private func subtitle(of sound: SoundContent) -> String {
        guard sound.id == .binaural else { return sound.subtitle }
        switch player.route.kind {
        case .headphones: return sound.subtitleHeadphones ?? sound.subtitle
        case .unknown: return sound.subtitleUnknownOutput ?? sound.subtitle
        case .speakers: return sound.subtitle
        }
    }

    @ViewBuilder private func evidenceRow(_ line: EvidenceLine, palette: Theme.Palette) -> some View {
        switch line {
        case .level(let sound):
            let level = content.content(for: sound).level
            Button { onShowEvidence(sound) } label: {
                LevelLabel(level: level, palette: palette)
            }
            .buttonStyle(BareButtonStyle())
            .accessibilityLabel(level.label)
            .accessibilityHint("Show the research behind this sound")
            .help("Show evidence")
        case .tapToPlay:
            Text(Copy.tapToPlay)
                .textStyle(Theme.evidence)
                .foregroundStyle(palette.secondary)
        case .empty:
            Color.clear
                .frame(height: Theme.evidence.lineHeight)
                .accessibilityHidden(true)
        }
    }
}

/// A sound's evidence level: four dots, some filled, and the level's words.
struct LevelLabel: View {
    let level: EvidenceLevel
    let palette: Theme.Palette

    var body: some View {
        HStack(spacing: Theme.dotsToLabel) {
            HStack(spacing: Theme.dotSpacing) {
                ForEach(0..<Theme.dotCount, id: \.self) { index in
                    Circle()
                        .fill(index < level.filledDots ? palette.primary : palette.emptyDot)
                        .frame(width: Theme.dotDiameter, height: Theme.dotDiameter)
                }
            }
            Text(level.label)
                .textStyle(Theme.evidence)
                .foregroundStyle(palette.primary)
        }
    }
}
