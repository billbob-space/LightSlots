import AppKit
import SwiftUI

extension Color {
    init(light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light, alpha: isDark ? darkAlpha : lightAlpha)
        })
    }

    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex, alpha: 1)) }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: Double) {
        self.init(
            srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255, alpha: alpha)
    }
}

enum Theme {
    static let window = Color(light: 0xFFFFFF, dark: 0x171717)
    static let sidebar = Color(light: 0xF4F4F5, dark: 0x1F1F1F)
    static let list = Color(light: 0xFAFAFA, dark: 0x1B1B1B)
    static let card = Color(light: 0xFFFFFF, dark: 0x202020)
    static let text = Color(light: 0x0A0A0A, dark: 0xFAFAFA)
    static let secondary = Color(light: 0x6B6B6B, dark: 0xA1A1A1)
    static let border = Color(light: 0xE5E5E5, dark: 0xFFFFFF, darkAlpha: 0.10)
    static let field = Color(light: 0xFFFFFF, dark: 0x262626)
    static let control = Color(light: 0xFFFFFF, dark: 0x2A2A2A)
    static let controlBorder = Color(light: 0xD9D9D9, dark: 0xFFFFFF, darkAlpha: 0.15)
    static let muted = Color(light: 0xF2F2F2, dark: 0xFFFFFF, darkAlpha: 0.07)
    static let danger = Color(light: 0xD70015, dark: 0xFF6467)
    static let dangerBackground = Color(light: 0xD70015, dark: 0xFF6467, lightAlpha: 0.07, darkAlpha: 0.14)
    static let success = Color(light: 0x1E7B34, dark: 0x4ADE80)
    static let zebra = Color(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.018, darkAlpha: 0.025)

    /// The curve scene stays dark in both themes.
    enum Scene {
        static let background = Color(hex: 0x0E1116)
        static let text = Color(hex: 0xECEDEF)
        static let secondary = Color(hex: 0x9BA1A9)
        static let card = Color(hex: 0x1A1F27)
    }

    static let mono = Font.system(size: 11, design: .monospaced)
}

struct SelectionBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View { Color.accentColor.opacity(scheme == .dark ? 0.28 : 0.14) }
}
