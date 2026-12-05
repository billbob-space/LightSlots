import LightSlotsCore
import SwiftUI
import TC421Kit

struct CurveScene: View {
    @Environment(AppModel.self) private var model
    @AppStorage("steppedCurves") private var isStepped = false
    let editor: SlotEditor

    private let left: CGFloat = 42, right: CGFloat = 14, top: CGFloat = 20, bottom: CGFloat = 18

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(Channel.all, id: \.self) { chip($0) }
                Spacer(minLength: 0)
                Text(isStepped ? "30-minute steps · read only" : "Smooth · read only")
                    .font(.system(size: 11)).foregroundStyle(Theme.Scene.secondary).lineLimit(1)
            }
            Canvas { context, size in draw(&context, size) }
                .frame(minHeight: 110, idealHeight: 252, maxHeight: 252)
                .accessibilityElement()
                .accessibilityLabel(Text("Curves of the program, 5 channels over 24 hours. Selection: \(editor.selectionLabel)"))
            sky
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Theme.Scene.background, in: RoundedRectangle(cornerRadius: 12))
        .foregroundStyle(Theme.Scene.text)
        .overlay { if isEmpty { emptyNotice } }
    }

    private var isEmpty: Bool { editor.slots.allSatisfy { $0.levels.allSatisfy { $0 == 0 } } }

    private var emptyNotice: some View {
        VStack(spacing: 4) {
            Text("This program is empty").fontWeight(.semibold).foregroundStyle(Theme.Scene.text)
            Text("Every value is 0 %. Type them in the table, or paste rows copied from a spreadsheet (⌘V).")
                .font(.system(size: 12)).foregroundStyle(Color(hex: 0xB4BAC2))
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(width: 300)
        .background(Theme.Scene.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.14)) }
        .allowsHitTesting(false)
    }

    private func chip(_ index: Int) -> some View {
        let isOn = !model.hiddenChannels.contains(index)
        return Button {
            if isOn { model.hiddenChannels.insert(index) } else { model.hiddenChannels.remove(index) }
        } label: {
            HStack(spacing: 6) {
                ChannelKey(index: index, color: Channel.sceneColor(index), background: Theme.Scene.background)
                    .opacity(isOn ? 1 : 0.35)
                ChannelLabel(index: index).font(.system(size: 12))
                if !isOn { Image(systemName: "eye.slash").font(.system(size: 10)) }
            }
            .foregroundStyle(isOn ? Theme.Scene.text : Theme.Scene.secondary)
            .padding(.leading, 6).padding(.trailing, 10)
            .frame(height: 26)
            .background(.white.opacity(isOn ? 0.08 : 0), in: Capsule())
            .overlay {
                Capsule().strokeBorder(
                    .white.opacity(isOn ? 0.14 : 0.22), style: StrokeStyle(lineWidth: 1, dash: isOn ? [] : [3, 2]))
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(isOn ? Text("shown") : Text("hidden"))
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize) {
        let plot = CGRect(x: left, y: top, width: size.width - left - right, height: size.height - top - bottom)
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: plot.minX + plot.width * x / 48, y: plot.minY + plot.height * (1 - y / 100))
        }
        func label(_ text: String, at position: CGPoint, anchor: UnitPoint, weight: Font.Weight = .regular, color: Color) {
            let resolved = Text(verbatim: text).font(.system(size: 10, weight: weight).monospacedDigit()).foregroundStyle(color)
            context.draw(resolved, at: position, anchor: anchor)
        }

        let rows = editor.selectedRows
        let start = point(Double(rows.lowerBound), 100), end = point(Double(rows.upperBound + 1), 0)
        context.fill(
            Path(CGRect(x: start.x, y: plot.minY, width: end.x - start.x, height: plot.height)),
            with: .color(.white.opacity(0.08)))

        var grid = Path()
        for level in [0, 25, 50, 75, 100] {
            grid.move(to: point(0, Double(level)))
            grid.addLine(to: point(48, Double(level)))
            label(
                level == 0 || level == 100 ? "\(level) %" : "\(level)",
                at: CGPoint(x: plot.minX - 8, y: point(0, Double(level)).y), anchor: .trailing, color: Theme.Scene.secondary)
        }
        for hour in stride(from: 0, through: 24, by: 3) {
            let x = Double(hour * 2)
            grid.move(to: point(x, 0))
            grid.addLine(to: point(x, 100))
            label(
                "\(hour < 10 ? "0" : "")\(hour):00", at: CGPoint(x: point(x, 0).x, y: size.height),
                anchor: hour == 0 ? .bottomLeading : (hour == 24 ? .bottomTrailing : .bottom), color: Theme.Scene.secondary)
        }
        context.stroke(grid, with: .color(.white.opacity(0.07)))
        var axis = Path()
        axis.move(to: point(0, 0))
        axis.addLine(to: point(48, 0))
        context.stroke(axis, with: .color(.white.opacity(0.25)))

        for channel in Channel.all where !model.hiddenChannels.contains(channel) {
            let values = editor.slots.map { Int($0.levels[channel]) }
            var path = Path()
            if isStepped {
                path.addLines(Curve.stepped(values).map { point($0.x, $0.y) })
            } else {
                for (index, segment) in Curve.smooth(values).enumerated() {
                    if index == 0 { path.move(to: point(segment.start.x, segment.start.y)) }
                    path.addCurve(
                        to: point(segment.end.x, segment.end.y),
                        control1: point(segment.control1.x, segment.control1.y),
                        control2: point(segment.control2.x, segment.control2.y))
                }
            }
            let color = Channel.sceneColor(channel)
            context.stroke(path, with: .color(color), style: Channel.stroke(channel))
            var markers = Path()
            for index in stride(from: 2 + channel, to: 48, by: 8) {
                let x = Double(index) + (isStepped ? 0.5 : 0)
                markers.addPath(Channel.marker(channel, at: point(x, Double(values[index])), radius: 4))
            }
            Channel.drawMarkers(markers, channel, color: color, background: Theme.Scene.background, in: &context)
        }

        label(
            rows.count > 1 ? "\(Hours.text(rows.lowerBound)) – \(Hours.text(rows.upperBound))" : Hours.text(rows.lowerBound),
            at: CGPoint(x: min(max((start.x + end.x) / 2, plot.minX + 34), plot.maxX - 34), y: 9),
            anchor: .center, weight: .semibold, color: Theme.Scene.text)

        if let slot = model.previewSlot {
            var cursor = Path()
            cursor.move(to: point(Double(slot) + 0.5, 0))
            cursor.addLine(to: point(Double(slot) + 0.5, 100))
            context.stroke(cursor, with: .color(.white), lineWidth: 2)
        }
    }

    /// The brightest visible channel, slot by slot.
    private var sky: some View {
        HStack(spacing: 8) {
            Text("max").font(.system(size: 10)).foregroundStyle(Theme.Scene.secondary).frame(width: 34, alignment: .trailing)
            HStack(spacing: 1) {
                ForEach(0..<Limits.slotCount, id: \.self) { index in
                    let level = Channel.all.filter { !model.hiddenChannels.contains($0) }
                        .map { Double(editor.slots[index].levels[$0]) }.max() ?? 0
                    let light = (26 + 214 * level / 100) / 255
                    Color(red: light, green: light * 0.97, blue: light * 0.9)
                        .overlay(alignment: .bottom) {
                            if editor.selectedRows.contains(index) { Color.accentColor.frame(height: 3) }
                        }
                }
            }
            .frame(height: 12)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .padding(.trailing, right)
        }
        .accessibilityHidden(true)
    }
}
