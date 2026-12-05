import SwiftUI

struct PlainButton: ButtonStyle {
    enum Kind { case standard, prominent, danger, dangerProminent }
    var kind = Kind.standard
    var height: CGFloat = 28
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        configuration.label
            .font(.system(size: height < 28 ? 12 : 13, weight: kind == .prominent || kind == .dangerProminent ? .medium : .regular))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, height < 28 ? 10 : 12)
            .frame(height: height)
            .background(background, in: shape)
            .overlay { if kind == .standard || kind == .danger { shape.strokeBorder(Theme.controlBorder) } }
            .brightness(configuration.isPressed ? -0.08 : 0)
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(shape)
    }

    private var foreground: Color {
        switch kind {
        case .standard: Theme.text
        case .danger: Theme.danger
        case .prominent, .dangerProminent: .white
        }
    }

    private var background: Color {
        switch kind {
        case .standard, .danger: Theme.control
        case .prominent: .accentColor
        case .dangerProminent: Color(hex: 0xD70015)
        }
    }
}

struct IconButton: View {
    let label: LocalizedStringKey
    let symbol: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14)).frame(width: 30, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.text)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(Text(label))
        .help(Text(label))
    }
}

/// Text that fits in a number of bytes. What does not fit is refused whole, never cut.
struct ByteLimitedField: View {
    let label: LocalizedStringKey
    @Binding var text: String
    let limit: Int
    var isSecure = false
    /// Refuses anything but printable ASCII, as the controller's screen shows nothing else.
    var asciiOnly = false
    var note: LocalizedStringKey?
    var font = Font.system(size: 13)
    var height: CGFloat = 28
    var width: CGFloat?
    var onSubmit: () -> Void = {}
    @State private var draft = ""
    @State private var refused: String?
    @State private var refusedForCharacters = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Group {
                if isSecure { SecureField(label, text: $draft, prompt: Text(verbatim: "")) } else { TextField(label, text: $draft, prompt: Text(verbatim: "")) }
            }
            .labelsHidden()
            .textFieldStyle(.plain)
            .font(font)
            .foregroundStyle(Theme.text)
            .onSubmit(onSubmit)
            .onChange(of: draft) { accept(draft) }
            .onChange(of: text, initial: true) { if draft != text { draft = text } }
            .padding(.horizontal, 10)
            .frame(width: width, height: height)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7).strokeBorder(refused == nil ? Theme.controlBorder : Theme.danger)
            }
            .background {
                if refused != nil { RoundedRectangle(cornerRadius: 9).fill(Theme.dangerBackground).padding(-3) }
            }
            hint.font(.system(size: 11)).foregroundStyle(refused == nil ? Theme.secondary : Theme.danger)
        }
    }

    private var remaining: Int { limit - text.utf8.count }

    private var hint: Text {
        if let refused {
            if refusedForCharacters {
                return Text("“\(refused)” is not accepted: letters without accents, digits and punctuation only.")
            }
            if isSecure { return Text("Too long, bytes left: \(remaining); not accepted.") }
            return Text("“\(refused)” takes \(refused.utf8.count) bytes, \(remaining) left: not accepted.")
        }
        let left = Text("\(remaining) bytes left of \(limit)")
        guard let note else { return left }
        return Text("\(left) · \(Text(note))")
    }

    private func accept(_ new: String) {
        guard new != text else { return }
        let isASCII = new.unicodeScalars.allSatisfy { (0x20...0x7E).contains($0.value) }
        if new.utf8.count <= limit, isASCII || !asciiOnly {
            refused = nil
            text = new
        } else {
            refused = Self.inserted(in: new, from: text)
            refusedForCharacters = asciiOnly && !isASCII
            draft = text
        }
    }

    private static func inserted(in new: String, from old: String) -> String {
        let start = zip(old, new).prefix { $0 == $1 }.count
        let end = zip(old.dropFirst(start).reversed(), new.dropFirst(start).reversed()).prefix { $0 == $1 }.count
        let middle = String(new.dropFirst(start).dropLast(end))
        return middle.isEmpty ? new : middle
    }
}

struct IconPicker: View {
    let icons: [IconChoice]
    let selected: Int
    let pick: (Int) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(38), spacing: 6), count: 5), spacing: 6) {
            ForEach(icons.indices, id: \.self) { index in
                Button { pick(index) } label: {
                    Image(systemName: icons[index].symbol).font(.system(size: 17)).frame(width: 38, height: 40)
                        .background { if index == selected { SelectionBackground() } }
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay {
                            if index == selected {
                                RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: 2)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(icons[index].label))
                .accessibilityAddTraits(index == selected ? .isSelected : [])
            }
        }
        .padding(10)
        .foregroundStyle(Theme.text)
    }
}

@MainActor struct IconChoice {
    let symbol: String
    let label: LocalizedStringKey

    static let devices: [IconChoice] = [
        .init(symbol: "lightbulb", label: "Lamp"), .init(symbol: "fish", label: "Aquarium"),
        .init(symbol: "leaf", label: "Plants"), .init(symbol: "sofa", label: "Living room"),
        .init(symbol: "bed.double", label: "Bedroom"), .init(symbol: "display", label: "Office"),
        .init(symbol: "house", label: "House"), .init(symbol: "sun.max", label: "Sun"),
        .init(symbol: "star", label: "Star"), .init(symbol: "shippingbox", label: "Box"),
    ]
    static let programs: [IconChoice] = [
        .init(symbol: "sparkle", label: "Spark"), .init(symbol: "fish", label: "Aquarium"),
        .init(symbol: "leaf", label: "Plants"), .init(symbol: "moon", label: "Moon"),
        .init(symbol: "sun.max", label: "Sun"), .init(symbol: "sunrise", label: "Sunrise"),
        .init(symbol: "sunset", label: "Sunset"), .init(symbol: "cloud", label: "Cloud"),
        .init(symbol: "drop", label: "Drop"), .init(symbol: "star", label: "Star"),
    ]
}

/// The bar at the top of each main pane.
struct PaneHeader<Trailing: View>: View {
    let title: Text
    let subtitle: Text
    var symbol: String?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                title.font(.system(size: 15, weight: .semibold)).lineLimit(1)
                HStack(spacing: 4) {
                    if let symbol { Image(systemName: symbol).font(.system(size: 9, weight: .bold)) }
                    subtitle
                }
                .font(.system(size: 11)).foregroundStyle(Theme.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.leading, 24).padding(.trailing, 16)
        .frame(height: 52)
        .overlay(alignment: .bottom) { Theme.border.frame(height: 1) }
    }
}

struct AlertBox<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.danger)
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 12))
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Theme.dangerBackground, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }
}
