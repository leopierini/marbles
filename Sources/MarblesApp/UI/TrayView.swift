import NoiseKit
import SwiftUI

/// The groove holding the marbles that are not playing, all the same size, each with its short name beneath. The
/// playing sound's place is an empty slot with no name. Tapping a marble plays its sound.
struct TrayView: View {
    let playing: SoundID?
    let content: EvidenceContent

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = Theme.palette(scheme)
        VStack(spacing: 0) {
            columns { sound in
                Circle()
                    .fill(palette.slot)
                    .insetShadow(Circle(), Theme.slotShadow)
                    .frame(width: Theme.trayMarbleDiameter, height: Theme.trayMarbleDiameter)
                    .opacity(sound == playing ? 1 : 0)
                    .anchorPreference(key: MarbleAnchors.self, value: .bounds) { [.slot(sound): $0] }
                    .accessibilityHidden(true)
            }
            .frame(height: Theme.trayHeight)
            .recess(Capsule(), Theme.tray, palette: palette)

            columns { sound in
                Text(sound == playing ? "" : content.content(for: sound).shortName)
                    .textStyle(Theme.trayLabel)
                    .foregroundStyle(palette.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .accessibilityHidden(true)
            }
            .frame(height: Theme.trayLabelsHeight, alignment: .top)
            .padding(.top, Theme.trayLabelsTop)
        }
    }

    /// Five equal columns, one per sound in tray order, inset like the reference's grid.
    private func columns<Cell: View>(@ViewBuilder _ cell: @escaping (SoundID) -> Cell) -> some View {
        HStack(spacing: 0) {
            ForEach(SoundID.allCases, id: \.self) { sound in
                cell(sound).frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Theme.trayHorizontalPadding)
    }
}
