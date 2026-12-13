import NoiseKit
import SwiftUI

/// Use the actual layout, including wrapped subtitles, for both animation and hit testing.
enum MarbleAnchors: PreferenceKey {
    enum Place: Hashable { case well, slot(SoundID) }
    static let defaultValue: [Place: Anchor<CGRect>] = [:]

    static func reduce(value: inout [Place: Anchor<CGRect>], nextValue: () -> [Place: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// Each sound keeps the same view as it travels between its slot and the well.
struct MarbleLayer: View {
    let anchors: [MarbleAnchors.Place: Anchor<CGRect>]
    let playing: SoundID?
    let content: EvidenceContent
    let reduced: Bool
    let onTap: (SoundID) -> Void

    @Namespace private var space

    var body: some View {
        GeometryReader { geometry in
            if let well = anchors[.well] {
                ForEach(SoundID.allCases, id: \.self) { sound in
                    if let slot = anchors[.slot(sound)] {
                        InteractiveMarble(sound: sound, name: content.content(for: sound).name,
                                          playing: playing == sound, well: geometry[well], slot: geometry[slot],
                                          space: space, reduced: reduced, action: { onTap(sound) })
                            .id(reduced && playing == sound)
                            .transition(.opacity)
                    }
                }
            }
        }
        .coordinateSpace(name: space)
        .animation(reduced ? Motion.fade : Motion.marble, value: playing)
    }
}

private struct InteractiveMarble: View {
    let sound: SoundID
    let name: String
    let playing: Bool
    let well: CGRect
    let slot: CGRect
    let space: Namespace.ID
    let reduced: Bool
    let action: () -> Void

    @GestureState private var translation: CGSize?

    var body: some View {
        let origin = playing ? well : slot
        let size = playing ? Theme.wellMarbleDiameter : Theme.trayMarbleDiameter
        let offset = translation ?? .zero
        MarbleView(sound: sound, diameter: Theme.wellMarbleDiameter)
            .scaleEffect(size / Theme.wellMarbleDiameter)
            .frame(width: size, height: size)
            .contentShape(Circle())
            // Like a button: the keyboard can reach it, a click does not leave a focus ring on it.
            .focusable(interactions: .activate)
            .onKeyPress(keys: [.space, .return], phases: .down) { _ in
                action()
                return .handled
            }
            .gesture(gesture)
            .accessibilityRepresentation {
                Button(Copy.marble(name, playing: playing), action: action)
                    .accessibilityHint(playing ? "Stop playback" : "Play this sound")
            }
            .help(playing ? "Stop \(name)" : "Play \(name)")
            .position(x: origin.midX + offset.width, y: origin.midY + offset.height)
            .animation(reduced ? nil : Motion.marble, value: translation == nil)
            .zIndex(translation != nil ? 2 : playing ? 1 : 0)
    }

    private var gesture: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(space))
            .updating($translation) { drag, state, transaction in
                transaction.animation = nil
                state = drag.translation
            }
            .exclusively(before: TapGesture())
            .onEnded { result in
                switch result {
                case .second:
                    action()
                case .first(let drag):
                    // A click that drifts a little is still a click.
                    let travel = hypot(drag.translation.width, drag.translation.height)
                    let distance = hypot(drag.location.x - well.midX, drag.location.y - well.midY)
                    if travel < Theme.trayMarbleDiameter / 2 || (distance <= well.width / 2) != playing { action() }
                }
            }
    }
}
