import SwiftUI
import TC421Kit

/// A channel is told apart by its colour, its marker and its stroke.
enum Channel {
    static let all = Array(0..<Limits.channelCount)
    private static let light: [UInt32] = [0x1F5FD1, 0xC2470A, 0x0E8074, 0x8B3FD0, 0x9A6200]
    private static let dark: [UInt32] = [0x6AA6FF, 0xFF8C4A, 0x38CDB9, 0xC38BFF, 0xF0C14A]
    private static let dashes: [[CGFloat]] = [[], [8, 4], [1, 4], [10, 3, 2, 3], [4, 4]]

    static func name(_ index: Int) -> LocalizedStringKey { "Channel \(index + 1)" }
    static func spokenName(_ index: Int) -> String { String(localized: "Channel \(index + 1)") }
    static func color(_ index: Int) -> Color { Color(light: light[index], dark: dark[index]) }
    static func sceneColor(_ index: Int) -> Color { Color(hex: dark[index]) }
    static func stroke(_ index: Int) -> StrokeStyle {
        StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: dashes[index])
    }

    static func marker(_ index: Int, at center: CGPoint, radius r: CGFloat) -> Path {
        var path = Path()
        let x = center.x, y = center.y
        switch index {
        case 1:
            let s = r * 0.85
            path.addRect(CGRect(x: x - s, y: y - s, width: 2 * s, height: 2 * s))
        case 2:
            path.addLines([
                CGPoint(x: x, y: y - r * 1.15), CGPoint(x: x + r * 1.1, y: y + r * 0.8),
                CGPoint(x: x - r * 1.1, y: y + r * 0.8),
            ])
            path.closeSubpath()
        case 3:
            path.addLines([
                CGPoint(x: x, y: y - r * 1.25), CGPoint(x: x + r * 1.1, y: y),
                CGPoint(x: x, y: y + r * 1.25), CGPoint(x: x - r * 1.1, y: y),
            ])
            path.closeSubpath()
        default:
            path.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
        }
        return path
    }

    static func drawMarkers(
        _ path: Path, _ index: Int, color: Color, background: Color, in context: inout GraphicsContext
    ) {
        let isRing = index == 4
        context.fill(path, with: .color(isRing ? background : color))
        context.stroke(path, with: .color(isRing ? color : background), lineWidth: isRing ? 2 : 1.5)
    }
}

/// Falls back to the number when the name does not fit.
struct ChannelLabel: View {
    let index: Int
    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(Channel.name(index)).fixedSize()
            Text(verbatim: "\(index + 1)")
        }
        .lineLimit(1)
        .accessibilityLabel(Text(Channel.name(index)))
    }
}

/// Line and marker, as in the legend.
struct ChannelKey: View {
    let index: Int
    let color: Color
    let background: Color
    var showsLine = true

    var body: some View {
        Canvas { context, size in
            if showsLine {
                var line = Path()
                line.move(to: CGPoint(x: 2, y: size.height / 2))
                line.addLine(to: CGPoint(x: size.width - 2, y: size.height / 2))
                context.stroke(line, with: .color(color), style: Channel.stroke(index))
            }
            let path = Channel.marker(index, at: CGPoint(x: size.width / 2, y: size.height / 2), radius: 3.6)
            Channel.drawMarkers(path, index, color: color, background: background, in: &context)
        }
        .frame(width: showsLine ? 34 : 12, height: 14)
        .accessibilityHidden(true)
    }
}
