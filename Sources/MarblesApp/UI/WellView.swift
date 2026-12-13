import SwiftUI

/// The hollow stays put while the playing marble travels above it.
struct WellView: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Color.clear
            .frame(width: Theme.wellDiameter, height: Theme.wellDiameter)
            .recess(Circle(), Theme.well, palette: Theme.palette(scheme))
            .anchorPreference(key: MarbleAnchors.self, value: .bounds) { [.well: $0] }
            .accessibilityHidden(true)
    }
}
