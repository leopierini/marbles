import NoiseKit
import SwiftUI

/// A glass marble lit from the top left: the sound's material, a soft lit area at the lower right where light
/// passes through, one specular spot, a darker lower rim, a bright upper rim and a contact shadow beneath.
/// The layers and their geometry follow the reference's CSS `.mb` rule.
struct MarbleView: View {
    let sound: SoundID
    let diameter: CGFloat

    init(sound: SoundID, diameter: CGFloat) {
        self.sound = sound
        self.diameter = diameter
    }

    var body: some View {
        let material = Theme.material(sound)
        let shading = Theme.MarbleShading(diameter: diameter)
        let contact = shading.contact
        ZStack {
            materialBody(material.body)
            RadialGradient(
                colors: [material.lit, material.lit.opacity(0)],
                center: Theme.marbleLitCenter, startRadius: 0,
                endRadius: Theme.marbleLitStop * farthestCorner(Theme.marbleLitCenter))
            RadialGradient(
                stops: [
                    .init(color: Theme.marbleSpecular, location: 0),
                    .init(color: Theme.marbleSpecular, location: Theme.marbleSpecularCore / Theme.marbleSpecularStop),
                    .init(color: Theme.marbleSpecular.opacity(0), location: 1),
                ],
                center: Theme.marbleSpecularCenter, startRadius: 0,
                endRadius: Theme.marbleSpecularStop * farthestCorner(Theme.marbleSpecularCenter))
        }
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .insetShadow(Circle(), shading.upperRim)
        .insetShadow(Circle(), shading.lowerShade)
        .background(
            Circle()
                .fill(contact.color.opacity(contact.opacity))
                .frame(width: diameter + 2 * contact.spread, height: diameter + 2 * contact.spread)
                .offset(y: contact.y)
                .blur(radius: contact.blur / 2)
        )
    }

    @ViewBuilder private func materialBody(_ body: Theme.MarbleBody) -> some View {
        switch body {
        case let .radial(inner, outer, outerStop):
            RadialGradient(
                stops: [.init(color: inner, location: 0), .init(color: outer, location: outerStop)],
                center: Theme.marbleBodyCenter, startRadius: 0, endRadius: farthestCorner(Theme.marbleBodyCenter))
        case let .stripes(angle, bands):
            stripes(angle: angle, bands: bands)
        case let .split(left, right):
            LinearGradient(
                stops: [
                    .init(color: left, location: 0), .init(color: left, location: 0.5),
                    .init(color: right, location: 0.5), .init(color: right, location: 1),
                ],
                startPoint: .leading, endPoint: .trailing)
        }
    }

    /// A CSS repeating linear gradient: the bands repeat along a line through the centre at `angle` (CSS degrees,
    /// clockwise from up), whose length makes the corners land on its ends.
    private func stripes(angle: Double, bands: [(Color, CGFloat)]) -> some View {
        let radians = angle * .pi / 180
        let direction = CGPoint(x: sin(radians), y: -cos(radians))
        let length = abs(direction.x) + abs(direction.y)
        let start = UnitPoint(x: 0.5 - direction.x * length / 2, y: 0.5 - direction.y * length / 2)
        let end = UnitPoint(x: 0.5 + direction.x * length / 2, y: 0.5 + direction.y * length / 2)
        var stops: [Gradient.Stop] = []
        var position: CGFloat = 0
        repeatBands: while true {
            for (color, width) in bands {
                let bandEnd = min(position + width, 1)
                stops.append(.init(color: color, location: position))
                stops.append(.init(color: color, location: bandEnd))
                position += width
                if position >= 1 { break repeatBands }
            }
        }
        return LinearGradient(stops: stops, startPoint: start, endPoint: end)
    }

    /// The distance from `center` to the farthest corner of the marble's square: CSS's default circle size.
    private func farthestCorner(_ center: UnitPoint) -> CGFloat {
        let dx = max(center.x, 1 - center.x), dy = max(center.y, 1 - center.y)
        return diameter * (dx * dx + dy * dy).squareRoot()
    }
}

/// A button that shows its label as it is: a marble needs no pressed tint or bezel.
struct BareButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle())
    }
}
