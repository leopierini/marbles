import NoiseKit
import SwiftUI

/// The evidence behind one sound, opened from its evidence row, top to bottom: the sound's marble and level, its
/// figures, the finding, what is not known, the tip if it has one, the sources, and two buttons. Every word and
/// number about the sound comes from its content; the layout follows the reference's card.
struct EvidenceCardView: View {
    private let sound: SoundContent
    private let sources: [Source]
    private let onOpen: (URL) -> Void
    private let onDone: () -> Void

    @Environment(\.colorScheme) private var scheme

    /// `sources` are the card's sources in display order; "Read the paper" opens the first.
    init(sound: SoundContent, sources: [Source], onOpen: @escaping (URL) -> Void, onDone: @escaping () -> Void) {
        self.sound = sound
        self.sources = sources
        self.onOpen = onOpen
        self.onDone = onDone
    }

    var body: some View {
        let palette = Theme.palette(scheme)
        let card = sound.card
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.cardMarbleToLevel) {
                MarbleView(sound: sound.id, diameter: Theme.cardMarbleDiameter)
                LevelLabel(level: sound.level, palette: palette)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(sound.name), \(sound.level.label)")

            figures(card.figures, palette: palette)
                .padding(.top, Theme.cardFiguresTop)

            twoTone(card.finding, then: card.findingDetail, palette: palette)
                .textStyle(Theme.cardFinding)
                .padding(.top, Theme.cardParagraphTop)

            twoTone(Copy.notKnown, then: card.notKnown, palette: palette)
                .textStyle(Theme.cardBody)
                .padding(.top, Theme.cardParagraphTop)

            if let tip = card.tip {
                Text(tip)
                    .textStyle(Theme.cardBody)
                    .foregroundStyle(palette.secondary)
                    .padding(.top, Theme.cardTipTop)
            }

            VStack(alignment: .leading, spacing: 0) {
                ForEach(sources, id: \.ref) { source in
                    Text(citation(source))
                        .textStyle(Theme.cardBody)
                        .foregroundStyle(palette.secondary)
                }
            }
            .padding(.top, Theme.cardParagraphTop)

            HStack(spacing: Theme.cardPillSpacing) {
                if let paper = sources.first {
                    pill(Copy.readThePaper, fill: palette.quietPill, text: palette.quietPillText,
                         shadow: palette.quietPillShadow) { onOpen(paper.url) }
                }
                Spacer(minLength: 0)
                pill(Copy.done, fill: palette.primary, text: palette.panel, shadow: nil, action: onDone)
            }
            .padding(.top, Theme.cardParagraphTop)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.panelPadding)
        .frame(width: Theme.panelWidth)
        .background(palette.panel)
    }

    /// One figure: the value large, with its caption beside it. Two: side by side, each value above its caption.
    @ViewBuilder private func figures(_ figures: [Figure], palette: Theme.Palette) -> some View {
        if figures.count == 1, let figure = figures.first {
            HStack(alignment: .bottom, spacing: Theme.cardFigureToCaption) {
                Text(figure.value)
                    .textStyle(Theme.cardFigure)
                    .foregroundStyle(palette.primary)
                    .fixedSize()
                caption(of: figure, palette: palette)
                    .padding(.bottom, Theme.cardFigureCaptionRaise)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken(figure))
        } else {
            HStack(alignment: .top, spacing: Theme.cardPairedFigureSpacing) {
                ForEach(Array(figures.enumerated()), id: \.offset) { _, figure in
                    VStack(alignment: .leading, spacing: Theme.cardPairedCaptionTop) {
                        Text(figure.value)
                            .textStyle(Theme.cardPairedFigure)
                            .foregroundStyle(palette.primary)
                            .fixedSize()
                        caption(of: figure, palette: palette)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken(figure))
                }
            }
        }
    }

    /// The caption, and under it the unit if the figure has one. The unit takes a line of its own, so it is never
    /// read as part of the caption ("without" followed by "effect size" would read as "without effect size").
    private func caption(of figure: Figure, palette: Theme.Palette) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(figure.caption)
                .textStyle(Theme.cardFigureCaption)
            if let unit = figure.unit {
                Text(unit)
                    .textStyle(Theme.cardFigureCaption)
            }
        }
        .foregroundStyle(palette.secondary)
    }

    /// "Authors, Journal, Year".
    private func citation(_ source: Source) -> String {
        "\(source.authors), \(source.journal), \(source.year)"
    }

    /// What VoiceOver reads for a figure: "14 lab studies, 34 tests", then its unit if it has one.
    private func spoken(_ figure: Figure) -> String {
        let text = "\(figure.value) \(figure.caption)"
        guard let unit = figure.unit else { return text }
        return "\(text), \(unit)"
    }

    /// A sentence in primary followed, on the same lines, by another in secondary.
    private func twoTone(_ first: String, then second: String?, palette: Theme.Palette) -> Text {
        let lead = Text(first).foregroundStyle(palette.primary)
        guard let second else { return lead }
        return Text("\(lead) \(Text(second).foregroundStyle(palette.secondary))")
    }

    private func pill(
        _ title: String, fill: Color, text: Color, shadow: DropShadow?, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .textStyle(Theme.cardPill)
                .foregroundStyle(text)
                .fixedSize()
                .padding(Theme.cardPillPadding)
                .background {
                    if let shadow {
                        Capsule().fill(fill)
                            .shadow(color: shadow.color.opacity(shadow.opacity), radius: shadow.blur / 2, x: 0, y: shadow.y)
                    } else {
                        Capsule().fill(fill)
                    }
                }
        }
        .buttonStyle(BareButtonStyle())
        .accessibilityLabel(title)
    }
}
