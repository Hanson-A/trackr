import SwiftUI

enum ThemeID: String, Codable, CaseIterable, Identifiable {
    case lemon, mono, dark
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

struct Theme {
    var background: Color
    var surface: Color
    var ink: Color
    var secondary: Color
    var divider: Color
    var outline: Color
    /// Buttons, progress, anything that's on.
    var action: Color
    var onAction: Color
    /// Border around action-coloured shapes.
    var actionOutline: Color
    var card: Color
    var highlight: Color
    var onHighlight: Color
    var listIcon: Color
    var water: Color
    var taken: Color
    var notTaken: Color
    var knob: Color
    var quietButton: Color
    var macros: [Color]
    var isDark: Bool

    /// Text that should stand out. Lemon on a light page can't be read, so light themes use ink.
    var accentText: Color { isDark ? action : ink }

    static func of(_ id: ThemeID) -> Theme {
        switch id {
        case .lemon: return lemon
        case .mono: return mono
        case .dark: return dark
        }
    }

    static let lemon = Theme(
        background: Color(hex: 0xF4EFFF), surface: .white, ink: Color(hex: 0x211A33),
        secondary: Color(hex: 0x5F5578), divider: Color(hex: 0xD6CAEE), outline: Color(hex: 0x211A33),
        action: Color(hex: 0xD2FF52), onAction: Color(hex: 0x211A33), actionOutline: Color(hex: 0x211A33),
        card: Color(hex: 0xC9B3FF), highlight: Color(hex: 0xC9B3FF), onHighlight: Color(hex: 0x211A33),
        listIcon: Color(hex: 0x211A33), water: Color(hex: 0x211A33), taken: Color(hex: 0x17963A),
        notTaken: Color(hex: 0xC2B6DA), knob: .white, quietButton: .white,
        macros: [Color(hex: 0xFF9D8A), Color(hex: 0xFFCB8F), Color(hex: 0xC9B3FF)], isDark: false)

    static let mono = Theme(
        background: Color(hex: 0xF7F7F8), surface: .white, ink: Color(hex: 0x19191B),
        secondary: Color(hex: 0x5C5C63), divider: Color(hex: 0xDCDCE0), outline: Color(hex: 0x19191B),
        action: Color(hex: 0x19191B), onAction: .white, actionOutline: Color(hex: 0x19191B),
        card: Color(hex: 0xE6E6E9), highlight: Color(hex: 0xE6E6E9), onHighlight: Color(hex: 0x19191B),
        listIcon: Color(hex: 0x19191B), water: Color(hex: 0x19191B), taken: Color(hex: 0x19191B),
        notTaken: Color(hex: 0xC6C6CC), knob: .white, quietButton: .white,
        macros: [Color(hex: 0x19191B), Color(hex: 0x19191B), Color(hex: 0x19191B)], isDark: false)

    static let dark = Theme(
        background: Color(hex: 0x0E0E10), surface: Color(hex: 0x0E0E10), ink: Color(hex: 0xF5F5F6),
        secondary: Color(hex: 0xA9A9B2), divider: Color(hex: 0x2C2C31), outline: Color(hex: 0x77777F),
        action: Color(hex: 0xD2FF52), onAction: Color(hex: 0x17170F), actionOutline: Color(hex: 0xD2FF52),
        card: Color(hex: 0x232328), highlight: Color(hex: 0xC9B3FF), onHighlight: Color(hex: 0x19191B),
        listIcon: Color(hex: 0xA2A2AD), water: Color(hex: 0xC9B3FF), taken: Color(hex: 0x3FCB6B),
        notTaken: Color(hex: 0x5A5A64), knob: Color(hex: 0x17170F), quietButton: Color(hex: 0x3A3A42),
        macros: [Color(hex: 0xD2FF52), Color(hex: 0xC9B3FF), Color(hex: 0x9A9AA5)], isDark: true)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.lemon
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}
