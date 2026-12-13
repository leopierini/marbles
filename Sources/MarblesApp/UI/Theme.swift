import AppKit
import NoiseKit
import SwiftUI

/// Every size and colour of the interface, taken from the design's HTML reference. Shadows are given as the
/// reference's CSS values: a CSS blur of B is a Gaussian of standard deviation B / 2, which is what `InsetShadow`
/// and `DropShadow` draw.
enum Theme {
    // MARK: Colours

    struct Palette {
        let panel, recess, primary, secondary, emptyDot: Color
        /// The thin light edge along the bottom inside of every recess.
        let lip: Color
        /// The empty slot of the playing sound, laid over the tray's recess colour.
        let slot: Color
        /// The evidence card's quieter pill, "Read the paper". In the dark it cannot be white like the reference's
        /// light one, since the other pill is white there: it is the recess colour with white text instead.
        let quietPill, quietPillText: Color
        let quietPillShadow: DropShadow?
    }

    static func palette(_ scheme: ColorScheme) -> Palette {
        switch scheme {
        case .dark:
            return Palette(
                panel: Color(hex: 0x212124), recess: Color(hex: 0x17171A), primary: .white,
                secondary: Color(hex: 0xA6A8B0), emptyDot: Color(hex: 0x4A4B52),
                lip: .white.opacity(0.07), slot: .black.opacity(0.35),
                quietPill: Color(hex: 0x17171A), quietPillText: .white, quietPillShadow: nil)
        default:
            return Palette(
                panel: Color(hex: 0xECEDF0), recess: Color(hex: 0xDFE0E5), primary: .black,
                secondary: Color(hex: 0x64666E), emptyDot: Color(hex: 0xCDCED5),
                lip: .white.opacity(0.9), slot: .black.opacity(0.06),
                quietPill: .white, quietPillText: .black,
                quietPillShadow: DropShadow(opacity: 0.12, blur: 2, y: 1, spread: 0))
        }
    }

    // MARK: Panel

    static let panelWidth: CGFloat = 288
    static let panelPadding: CGFloat = 20
    static let panelCornerRadius: CGFloat = 26
    /// The space between the menu bar and the open panel's top edge.
    static let panelMenuBarGap: CGFloat = 4
    /// The least space between the open panel and the side edges of the screen.
    static let panelScreenMargin: CGFloat = 8

    // MARK: Text

    static let name = TextStyle(size: 19, lineHeight: 25, tracking: -0.3)
    static let subtitle = TextStyle(size: 13, lineHeight: 19)
    static let evidence = TextStyle(size: 13, lineHeight: 20)
    static let trayLabel = TextStyle(size: 10.5, lineHeight: 13)
    static let warning = TextStyle(size: 12, lineHeight: 17)

    // MARK: Vertical rhythm, top to bottom

    static let wellTop: CGFloat = 4
    static let nameTop: CGFloat = 16
    static let subtitleTop: CGFloat = 2
    static let evidenceTop: CGFloat = 8
    static let trayTop: CGFloat = 20
    static let trayLabelsTop: CGFloat = 6
    /// Room for two lines of tray label, so the volume does not move when a label wraps.
    static let trayLabelsHeight: CGFloat = 26
    static let volumeTop: CGFloat = 16
    static let warningTop: CGFloat = 12

    // MARK: Well

    static let wellDiameter: CGFloat = 148
    static let wellMarbleDiameter: CGFloat = 118
    static let well = Recess(shadow: InsetShadow(opacity: 0.22, blur: 14, y: 6), lipY: -2)

    // MARK: Evidence row

    static let dotDiameter: CGFloat = 6
    static let dotSpacing: CGFloat = 3
    static let dotsToLabel: CGFloat = 8
    static let dotCount = 4

    // MARK: Tray

    static let trayHeight: CGFloat = 60
    static let trayHorizontalPadding: CGFloat = 8
    static let trayMarbleDiameter: CGFloat = 40
    static let tray = Recess(shadow: InsetShadow(opacity: 0.20, blur: 10, y: 4), lipY: -2)
    static let slotShadow = InsetShadow(opacity: 0.25, blur: 5, y: 2)

    // MARK: Volume

    static let volumeTrackHeight: CGFloat = 10
    static let volumeTrack = Recess(shadow: InsetShadow(opacity: 0.24, blur: 4, y: 2), lipY: -1)
    static let volumeHandleDiameter: CGFloat = 20
    /// The handle is white in both appearances, flat, with only a soft shadow and a hairline edge.
    static let volumeHandle = Color.white
    static let volumeHandleShadow = DropShadow(opacity: 0.35, blur: 3, y: 1, spread: 0)
    static let volumeHandleEdge = Color.black.opacity(0.10)
    static let volumeHandleEdgeWidth: CGFloat = 0.5
    static let volumeIconSpacing: CGFloat = 10
    static let volumeRowHeight: CGFloat = 24
    static let volumeStep = 0.05

    // MARK: Evidence card, top to bottom

    /// The marble beside the evidence row, and the space between them.
    static let cardMarbleDiameter: CGFloat = 34
    static let cardMarbleToLevel: CGFloat = 10
    static let cardFiguresTop: CGFloat = 28
    /// One figure: its value, with the caption beside it, bottoms aligned and the caption raised a little.
    static let cardFigure = TextStyle(size: 60, lineHeight: 56, tracking: -2.5, weight: .light)
    static let cardFigureToCaption: CGFloat = 10
    static let cardFigureCaptionRaise: CGFloat = 4
    /// Two figures: side by side, each value above its caption.
    static let cardPairedFigure = TextStyle(size: 38, lineHeight: 36, tracking: -1.5, weight: .light)
    static let cardPairedFigureSpacing: CGFloat = 20
    static let cardPairedCaptionTop: CGFloat = 4
    static let cardFigureCaption = TextStyle(size: 13, lineHeight: 18)
    static let cardFinding = TextStyle(size: 17, lineHeight: 23, tracking: -0.2)
    static let cardBody = TextStyle(size: 13, lineHeight: 20)
    /// The space above the finding, "Not known.", the sources and the footer.
    static let cardParagraphTop: CGFloat = 20
    /// The space above the tip, which belongs with the paragraph before it.
    static let cardTipTop: CGFloat = 8
    static let cardPill = TextStyle(size: 14, lineHeight: 20)
    static let cardPillPadding = EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20)
    static let cardPillSpacing: CGFloat = 12

    // MARK: Marbles

    /// The glass recipe: a body, a soft lit area at the lower right, one specular spot at the top left, and the
    /// shading of the shadow specs below.
    struct MarbleMaterial {
        let body: MarbleBody
        /// The colour of the light passing through the glass, at the lower right.
        let lit: Color
    }

    enum MarbleBody {
        /// A CSS `radial-gradient(circle at <center>, <inner> 0, <outer> <outerStop>)`, sized to the farthest corner.
        case radial(inner: Color, outer: Color, outerStop: CGFloat)
        /// A CSS `repeating-linear-gradient(<angle>, ...)` with hard-edged bands, each `(colour, width)` as a
        /// fraction of the gradient line.
        case stripes(angle: Double, bands: [(Color, CGFloat)])
        /// Two halves split vertically, left then right.
        case split(Color, Color)
    }

    static func material(_ sound: SoundID) -> MarbleMaterial {
        switch sound {
        case .speechShaped:
            return MarbleMaterial(
                body: .stripes(angle: 118, bands: [
                    (Color(hex: 0xD9566F), 0.09), (Color(hex: 0xF08A7B), 0.06), (Color(hex: 0xC2405F), 0.08),
                ]),
                lit: Color(hex: 0xFFD3C2))
        case .white:
            return MarbleMaterial(
                body: .radial(inner: Color(hex: 0xFDFDFE), outer: Color(hex: 0xC9CCD6), outerStop: 0.80),
                lit: Color(hex: 0xFFFFFF))
        case .pink:
            return MarbleMaterial(
                body: .radial(inner: Color(hex: 0xFFA9C6), outer: Color(hex: 0xE0558C), outerStop: 0.80),
                lit: Color(hex: 0xFFE1EC))
        case .binaural:
            return MarbleMaterial(body: .split(Color(hex: 0x4C6BF0), Color(hex: 0x8A4CE8)), lit: Color(hex: 0xD6E4FF))
        case .brown:
            return MarbleMaterial(
                body: .radial(inner: Color(hex: 0x9A6238), outer: Color(hex: 0x3F2413), outerStop: 0.82),
                lit: Color(hex: 0xE7B07A))
        }
    }

    /// Centre of the body's radial gradient.
    static let marbleBodyCenter = UnitPoint(x: 0.40, y: 0.35)
    /// The lit area: centre, and where it has faded out, as a fraction of the farthest-corner radius.
    static let marbleLitCenter = UnitPoint(x: 0.64, y: 0.80)
    static let marbleLitStop: CGFloat = 0.48
    /// The specular spot: solid to `marbleSpecularCore`, gone at `marbleSpecularStop` (farthest-corner fractions).
    static let marbleSpecularCenter = UnitPoint(x: 0.31, y: 0.25)
    static let marbleSpecular = Color.white.opacity(0.96)
    static let marbleSpecularCore: CGFloat = 0.05
    static let marbleSpecularStop: CGFloat = 0.21

    /// The shading of a marble of a given diameter. The reference gives it for the 118 pt and the 40 pt marble;
    /// other sizes interpolate between the two.
    struct MarbleShading {
        /// Darkening along the lower inside edge.
        let lowerShade: InsetShadow
        /// The bright rim along the upper inside edge.
        let upperRim: InsetShadow
        /// The contact shadow beneath.
        let contact: DropShadow

        init(diameter: CGFloat) {
            let t = (diameter - 40) / (118 - 40)
            func mix(_ small: CGFloat, _ large: CGFloat) -> CGFloat { small + (large - small) * t }
            lowerShade = InsetShadow(opacity: 0.20, blur: mix(7, 14), y: mix(-4, -8))
            upperRim = InsetShadow(color: .white, opacity: 0.55, blur: mix(2, 3), y: mix(1, 2))
            contact = DropShadow(opacity: 0.45, blur: mix(8, 12), y: mix(6, 9), spread: mix(-4, -6))
        }
    }
}

// MARK: - Building blocks

/// A font size with the CSS line height the reference uses: the extra space is split above and below each line.
/// A line height below the font's own, as on the card's large figures, takes the difference off above and below,
/// as CSS does; such a style is for a single line.
struct TextStyle {
    let size: CGFloat
    let lineHeight: CGFloat
    var tracking: CGFloat = 0
    var weight: Font.Weight = .regular

    var font: Font { .system(size: size, weight: weight) }

    /// Space per line beyond the font's own line height, which SwiftUI rounds up to a whole point. Negative when
    /// the line height is smaller than the font's.
    var leading: CGFloat {
        let f = NSFont.systemFont(ofSize: size)
        return lineHeight - (f.ascender - f.descender + f.leading).rounded(.up)
    }
}

extension View {
    func textStyle(_ style: TextStyle) -> some View {
        font(style.font)
            .kerning(style.tracking)
            .lineSpacing(max(0, style.leading))
            .padding(.vertical, style.leading / 2)
    }
}

/// A shadow cast inside a shape, as CSS `box-shadow: inset 0 <y> <blur> <color>`.
struct InsetShadow {
    var color: Color = .black
    var opacity: Double
    var blur: CGFloat
    var y: CGFloat
}

/// A shadow outside a shape, as CSS `box-shadow: 0 <y> <blur> <spread> <color>`.
struct DropShadow {
    var color: Color = .black
    var opacity: Double
    var blur: CGFloat
    var y: CGFloat
    var spread: CGFloat
}

/// A hollow pressed into the panel: its fill, a shadow from the upper edge, and a light lip along the lower edge.
struct Recess {
    let shadow: InsetShadow
    let lipY: CGFloat
}

extension View {
    /// Draws `shadow` inside `shape`, over this view.
    func insetShadow<S: Shape>(_ shape: S, _ shadow: InsetShadow) -> some View {
        overlay(
            GeometryReader { geometry in
                let bounds = CGRect(origin: .zero, size: geometry.size)
                let margin = shadow.blur * 2 + abs(shadow.y) + 2
                // Everything around the shape, shifted and blurred, then kept only inside the shape.
                Path { path in
                    path.addRect(bounds.insetBy(dx: -margin, dy: -margin))
                    path.addPath(shape.path(in: bounds))
                }
                .fill(shadow.color.opacity(shadow.opacity), style: FillStyle(eoFill: true))
                .offset(y: shadow.y)
                .blur(radius: shadow.blur / 2)
            }
            .clipShape(shape)
            .allowsHitTesting(false)
        )
    }

    /// Fills `shape` as a recess of the panel, behind this view.
    func recess<S: Shape>(_ shape: S, _ recess: Recess, palette: Theme.Palette, fill: Color? = nil) -> some View {
        background(
            shape.fill(fill ?? palette.recess)
                .insetShadow(shape, InsetShadow(color: palette.lip, opacity: 1, blur: 0, y: recess.lipY))
                .insetShadow(shape, recess.shadow)
        )
    }
}

extension Color {
    /// An sRGB colour from a 0xRRGGBB literal, as written in the reference's CSS.
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}
