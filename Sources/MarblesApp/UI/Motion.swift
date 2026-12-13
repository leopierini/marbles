import SwiftUI

enum Motion {
    static let marble = Animation.spring(duration: 0.28, bounce: 0.03)
    static let fade = Animation.easeInOut(duration: 0.12)
    static let card = Animation.spring(duration: 0.25, bounce: 0)
    static let panelIn = 0.2
    static let panelOut = 0.115

    static func caption(reduced: Bool) -> AnyTransition {
        guard !reduced else { return .opacity.animation(fade) }
        let blur = AnyTransition.modifier(active: CaptionBlur(radius: 4), identity: CaptionBlur(radius: 0))
            .combined(with: .opacity)
        return .asymmetric(insertion: blur.animation(.easeOut(duration: 0.12).delay(0.06)),
                           removal: blur.animation(.easeIn(duration: 0.06)))
    }

    private struct CaptionBlur: ViewModifier {
        let radius: CGFloat
        func body(content: Content) -> some View { content.blur(radius: radius) }
    }
}
