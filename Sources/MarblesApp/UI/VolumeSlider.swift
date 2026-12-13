import SwiftUI

/// The app volume: a groove that fills with the primary text colour up to a flat white disc, between a quiet
/// speaker on the left and a loud one on the right. Dragging or clicking anywhere along the groove sets the volume;
/// the player clamps it to 0...1.
struct VolumeSlider: View {
    let value: Double
    let onChange: (Double) -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = Theme.palette(scheme)
        HStack(spacing: Theme.volumeIconSpacing) {
            SpeakerIcon(loud: false).frame(width: 16, height: 16)
            groove(palette)
            SpeakerIcon(loud: true).frame(width: 20, height: 16)
        }
        .foregroundStyle(palette.secondary)
        .frame(height: Theme.volumeRowHeight)
        .focusable(interactions: .activate)
        .onKeyPress(keys: [.leftArrow, .downArrow, .rightArrow, .upArrow]) { press in
            let lower = press.key == .leftArrow || press.key == .downArrow
            onChange(value + (lower ? -Theme.volumeStep : Theme.volumeStep))
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Copy.volume)
        .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(value + Theme.volumeStep)
            case .decrement: onChange(value - Theme.volumeStep)
            @unknown default: break
            }
        }
    }

    private func groove(_ palette: Theme.Palette) -> some View {
        GeometryReader { geometry in
            let handle = Theme.volumeHandleDiameter
            // The handle's centre travels between the groove's rounded ends, so the disc never leaves the groove.
            let travel = max(geometry.size.width - handle, 1)
            let x = handle / 2 + travel * min(max(value, 0), 1)
            let shadow = Theme.volumeHandleShadow
            Capsule()
                .fill(palette.primary)
                .frame(width: x)
                .frame(maxWidth: .infinity, alignment: .leading)
                .recess(Capsule(), Theme.volumeTrack, palette: palette)
                .frame(height: Theme.volumeTrackHeight)
                .overlay(alignment: .leading) {
                    Circle()
                        .fill(Theme.volumeHandle)
                        .background(
                            Circle()
                                .fill(Theme.volumeHandleEdge)
                                .padding(-Theme.volumeHandleEdgeWidth))
                        .shadow(
                            color: shadow.color.opacity(shadow.opacity), radius: shadow.blur / 2, x: 0, y: shadow.y)
                        .frame(width: handle, height: handle)
                        .offset(x: x - handle / 2)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { drag in
                        onChange(Double((drag.location.x - handle / 2) / travel))
                    })
        }
    }
}

/// The reference's speaker glyph, with two sound waves when `loud`. Drawn on a 16 by 16 grid (20 by 16 when loud).
private struct SpeakerIcon: View {
    let loud: Bool

    var body: some View {
        ZStack {
            Path { p in
                p.move(to: CGPoint(x: 3, y: 6))
                p.addLine(to: CGPoint(x: 5.5, y: 6))
                p.addLine(to: CGPoint(x: 9, y: 3))
                p.addLine(to: CGPoint(x: 9, y: 13))
                p.addLine(to: CGPoint(x: 5.5, y: 10))
                p.addLine(to: CGPoint(x: 3, y: 10))
                p.closeSubpath()
            }
            .fill(.foreground)
            if loud {
                Path { p in
                    wave(&p, from: CGPoint(x: 11.5, y: 5.5), chord: 5, radius: 3.5)
                    wave(&p, from: CGPoint(x: 13.8, y: 3.2), chord: 9.6, radius: 6.8)
                }
                .stroke(.foreground, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        }
    }

    /// An arc bulging right, from `from` straight down by `chord`, as SVG `a r r 0 0 1 0 chord`.
    private func wave(_ p: inout Path, from start: CGPoint, chord: CGFloat, radius: CGFloat) {
        let half = chord / 2
        let center = CGPoint(x: start.x - (radius * radius - half * half).squareRoot(), y: start.y + half)
        let angle = Angle(radians: asin(Double(half / radius)))
        p.move(to: start)
        p.addRelativeArc(center: center, radius: radius, startAngle: -angle, delta: angle * 2)
    }
}
