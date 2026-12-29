import SwiftUI

enum ThemeID: String, Codable, CaseIterable, Identifiable {
    case lemon, ember, cobalt, sunset, mint, signal, mono, plain, gray
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

/// A set of colours, and whether it's shown light or dark.
struct Look: Codable, Hashable {
    var theme = ThemeID.lemon
    var dark = false
    /// Light or dark like the phone. `dark` doesn't count then.
    var auto: Bool? = nil

    func isDark(phone: Bool) -> Bool { auto == true ? phone : dark }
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
    /// The big card at the top of a screen. The bolder themes colour it in.
    var hero: Color
    var onHero: Color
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
    /// No borders anywhere, just shapes. Only the icons are drawn with lines.
    var flat = false
    /// A light theme whose big card is black.
    var darkHero = false
    /// A big card that's grey rather than black, so its buttons are lighter.
    var softHero = false

    /// A finished tick. Green in the plain theme, where colour is saved for things like this.
    var doneFill: Color { flat ? taken : action }
    /// The empty circle before a tick, and a switch that's off.
    var off: Color { flat ? notTaken : surface }
    var urgent: Color { flat ? Color(hex: isDark ? 0xFF5A52 : 0xDC2626) : accentText }

    var heroOutline: Color { isDark && hero != card ? hero : outline }

    /// Text that should stand out. Lemon on a light page can't be read, so light themes use ink.
    var accentText: Color { isDark ? action : ink }

    /// How the theme looks inside the big card. On a coloured card, buttons go dark like in the mockups.
    var insideHero: Theme {
        var t = self
        if flat || darkHero {
            // Black cards get dark grey buttons, white cards light grey ones.
            let onBlack = flat ? !isDark : true
            if flat { t.action = onHero; t.onAction = hero }
            t.surface = Color(hex: onBlack ? (softHero ? 0x626268 : 0x3A3A3D) : 0xDADADE)
            t.quietButton = Color(hex: onBlack ? (softHero ? 0x56565C : 0x2E2E31) : 0xE4E4E8)
            t.ink = onHero
            t.secondary = Color(hex: onBlack ? 0xC4C4C8 : 0x55555A)
            t.divider = t.surface
            t.isDark = onBlack
            return t
        }
        guard isDark, hero != card else { return self }
        t.action = onHero; t.onAction = ink; t.actionOutline = onHero
        t.quietButton = hero; t.outline = onHero
        t.ink = onHero; t.secondary = onHero
        t.isDark = false
        return t
    }

    /// `phone` is whether the phone itself is in dark mode.
    static func of(_ look: Look, phone: Bool) -> Theme { of(Look(theme: look.theme, dark: look.isDark(phone: phone))) }

    private static func of(_ look: Look) -> Theme {
        switch look.theme {
        case .lemon: return look.dark ? dark : lemon
        case .mono: return look.dark ? monoDark : mono
        case .plain: return look.dark ? plainDark : plain
        case .gray: return look.dark ? grayDark : gray
        case .ember: return look.dark ? ember : emberLight
        case .cobalt: return look.dark ? cobalt : cobaltLight
        case .sunset: return look.dark ? sunset : sunsetLight
        case .mint: return look.dark ? mint : mintLight
        case .signal: return look.dark ? signal : signalLight
        }
    }

    /// Water is the same soft blue everywhere, a little lighter on dark backgrounds.
    private static let waterOnLight = Color(hex: 0x3F97D3)
    private static let waterOnDark = Color(hex: 0x6DB9E8)

    static let lemon = Theme(
        background: Color(hex: 0xF4EFFF), surface: .white, ink: Color(hex: 0x211A33),
        secondary: Color(hex: 0x5F5578), divider: Color(hex: 0xD6CAEE), outline: Color(hex: 0x211A33),
        action: Color(hex: 0xD2FF52), onAction: Color(hex: 0x211A33), actionOutline: Color(hex: 0x211A33),
        card: Color(hex: 0xC9B3FF), hero: Color(hex: 0xC9B3FF), onHero: Color(hex: 0x211A33),
        highlight: Color(hex: 0xC9B3FF), onHighlight: Color(hex: 0x211A33),
        listIcon: Color(hex: 0x211A33), water: waterOnLight, taken: Color(hex: 0x17963A),
        notTaken: Color(hex: 0xC2B6DA), knob: .white, quietButton: .white,
        macros: [Color(hex: 0xFF9D8A), Color(hex: 0xFFCB8F), Color(hex: 0xC9B3FF)], isDark: false)

    static let mono = Theme(
        background: Color(hex: 0xF7F7F8), surface: .white, ink: Color(hex: 0x19191B),
        secondary: Color(hex: 0x5C5C63), divider: Color(hex: 0xDCDCE0), outline: Color(hex: 0x19191B),
        action: Color(hex: 0x19191B), onAction: .white, actionOutline: Color(hex: 0x19191B),
        card: Color(hex: 0xE6E6E9), hero: Color(hex: 0xE6E6E9), onHero: Color(hex: 0x19191B),
        highlight: Color(hex: 0xE6E6E9), onHighlight: Color(hex: 0x19191B),
        listIcon: Color(hex: 0x19191B), water: waterOnLight, taken: Color(hex: 0x19191B),
        notTaken: Color(hex: 0xC6C6CC), knob: .white, quietButton: .white,
        macros: [Color(hex: 0x19191B), Color(hex: 0x19191B), Color(hex: 0x19191B)], isDark: false)

    /// Black and white shapes without borders. The only colours are water, done and urgent.
    static let plain = Theme(
        background: .white, surface: Color(hex: 0xEEEEF0), ink: .black,
        secondary: Color(hex: 0x636367), divider: Color(hex: 0xECECEE), outline: .clear,
        action: .black, onAction: .white, actionOutline: .clear,
        card: Color(hex: 0xF3F3F4), hero: .black, onHero: .white,
        highlight: .black, onHighlight: .white,
        listIcon: .black, water: waterOnLight, taken: Color(hex: 0x16A34A),
        notTaken: Color(hex: 0xD3D3D7), knob: .white, quietButton: Color(hex: 0xEEEEF0),
        macros: [.black, .black, .black], isDark: false, flat: true)

    static let emberLight = Theme(
        background: Color(hex: 0xFFFFFF), surface: .white, ink: Color(hex: 0x1D1410),
        secondary: Color(hex: 0x665A51), divider: Color(hex: 0xEADFD6), outline: Color(hex: 0x1D1410),
        action: Color(hex: 0xFF7A1A), onAction: Color(hex: 0x1D1410), actionOutline: Color(hex: 0x1D1410),
        card: Color(hex: 0xFFD9BB), hero: Color(hex: 0xFFD9BB), onHero: Color(hex: 0x1D1410),
        highlight: Color(hex: 0xFFC08A), onHighlight: Color(hex: 0x1D1410),
        listIcon: Color(hex: 0x1D1410), water: waterOnLight, taken: Color(hex: 0xE5650A),
        notTaken: Color(hex: 0xD6CBC2), knob: .white, quietButton: .white,
        macros: [Color(hex: 0xFF7A1A), Color(hex: 0xFFC08A), Color(hex: 0xC9BDB3)], isDark: false)

    static let cobaltLight = Theme(
        background: Color(hex: 0xF4F7FF), surface: .white, ink: Color(hex: 0x0F1524),
        secondary: Color(hex: 0x4F586B), divider: Color(hex: 0xCFDAF0), outline: Color(hex: 0x0F1524),
        action: Color(hex: 0xFFD23F), onAction: Color(hex: 0x0F1524), actionOutline: Color(hex: 0x0F1524),
        card: Color(hex: 0xCBDAFF), hero: Color(hex: 0x8FB1FF), onHero: Color(hex: 0x0F1524),
        highlight: Color(hex: 0x9DBBFF), onHighlight: Color(hex: 0x0F1524),
        listIcon: Color(hex: 0x0F1524), water: waterOnLight, taken: Color(hex: 0x17963A),
        notTaken: Color(hex: 0xBDC8DE), knob: .white, quietButton: .white,
        macros: [Color(hex: 0xFFD23F), Color(hex: 0x5B8CFF), Color(hex: 0xB4BECF)], isDark: false)

    static let sunsetLight = Theme(
        background: Color(hex: 0xFFF7F0), surface: .white, ink: Color(hex: 0x1E130C),
        secondary: Color(hex: 0x6B584B), divider: Color(hex: 0xEED9C9), outline: Color(hex: 0x1E130C),
        action: Color(hex: 0x7CC7FF), onAction: Color(hex: 0x1E130C), actionOutline: Color(hex: 0x1E130C),
        card: Color(hex: 0xFFD5B8), hero: Color(hex: 0xFFA46E), onHero: Color(hex: 0x1E130C),
        highlight: Color(hex: 0xFFB787), onHighlight: Color(hex: 0x1E130C),
        listIcon: Color(hex: 0x1E130C), water: waterOnLight, taken: Color(hex: 0x17963A),
        notTaken: Color(hex: 0xDCC9BB), knob: .white, quietButton: .white,
        macros: [Color(hex: 0x7CC7FF), Color(hex: 0xFF8E4D), Color(hex: 0xCDBFB4)], isDark: false)

    static let mintLight = Theme(
        background: Color(hex: 0xF1FBF7), surface: .white, ink: Color(hex: 0x0D1B16),
        secondary: Color(hex: 0x4B6259), divider: Color(hex: 0xC9E5DB), outline: Color(hex: 0x0D1B16),
        action: Color(hex: 0xFF8A78), onAction: Color(hex: 0x0D1B16), actionOutline: Color(hex: 0x0D1B16),
        card: Color(hex: 0xBFF0E1), hero: Color(hex: 0x74E4C4), onHero: Color(hex: 0x0D1B16),
        highlight: Color(hex: 0x8AEACE), onHighlight: Color(hex: 0x0D1B16),
        listIcon: Color(hex: 0x0D1B16), water: waterOnLight, taken: Color(hex: 0x17963A),
        notTaken: Color(hex: 0xB9D3C9), knob: .white, quietButton: .white,
        macros: [Color(hex: 0xFF8A78), Color(hex: 0x2FD6A8), Color(hex: 0xB3C6BF)], isDark: false)

    static let signalLight = Theme(
        background: Color(hex: 0xFFFFFF), surface: .white, ink: Color(hex: 0x111113),
        secondary: Color(hex: 0x5E5E66), divider: Color(hex: 0xE2E2E6), outline: Color(hex: 0x111113),
        action: Color(hex: 0xFF4D2E), onAction: Color(hex: 0x111113), actionOutline: Color(hex: 0x111113),
        card: Color(hex: 0xE8E8EC), hero: Color(hex: 0x111113), onHero: .white,
        highlight: Color(hex: 0xD6D6DB), onHighlight: Color(hex: 0x111113),
        listIcon: Color(hex: 0x111113), water: waterOnLight, taken: Color(hex: 0x17963A),
        notTaken: Color(hex: 0xCBCBD1), knob: .white, quietButton: .white,
        macros: [Color(hex: 0xFF4D2E), Color(hex: 0x3A3A40), Color(hex: 0xB4B4BC)], isDark: false, darkHero: true)

    static let monoDark = Theme(
        background: Color(hex: 0x0E0E10), surface: Color(hex: 0x0E0E10), ink: Color(hex: 0xF5F5F6),
        secondary: Color(hex: 0xA9A9B2), divider: Color(hex: 0x2C2C31), outline: Color(hex: 0x8A8A93),
        action: Color(hex: 0xF5F5F6), onAction: Color(hex: 0x19191B), actionOutline: Color(hex: 0xF5F5F6),
        card: Color(hex: 0x232328), hero: Color(hex: 0x232328), onHero: Color(hex: 0xF5F5F6),
        highlight: Color(hex: 0xC9C9CF), onHighlight: Color(hex: 0x19191B),
        listIcon: Color(hex: 0xF5F5F6), water: waterOnDark, taken: Color(hex: 0xF5F5F6),
        notTaken: Color(hex: 0x5A5A64), knob: Color(hex: 0x19191B), quietButton: Color(hex: 0x3A3A42),
        macros: [Color(hex: 0xF5F5F6), Color(hex: 0xF5F5F6), Color(hex: 0xF5F5F6)], isDark: true)

    /// Like Plain, on grey instead of white or black.
    static let gray = Theme(
        background: Color(hex: 0xEAEAED), surface: Color(hex: 0xDADADF), ink: Color(hex: 0x1F1F22),
        secondary: Color(hex: 0x5A5A61), divider: Color(hex: 0xD9D9DE), outline: .clear,
        action: Color(hex: 0x3E3E43), onAction: .white, actionOutline: .clear,
        card: .white, hero: Color(hex: 0x3E3E43), onHero: .white,
        highlight: Color(hex: 0x3E3E43), onHighlight: .white,
        listIcon: Color(hex: 0x1F1F22), water: waterOnLight, taken: Color(hex: 0x16A34A),
        notTaken: Color(hex: 0xC2C2C9), knob: .white, quietButton: Color(hex: 0xDADADF),
        macros: [Color(hex: 0x3E3E43), Color(hex: 0x3E3E43), Color(hex: 0x3E3E43)], isDark: false, flat: true, softHero: true)

    static let grayDark = Theme(
        background: Color(hex: 0x29292C), surface: Color(hex: 0x3E3E43), ink: .white,
        secondary: Color(hex: 0xB9B9C0), divider: Color(hex: 0x3B3B40), outline: .clear,
        action: .white, onAction: Color(hex: 0x1F1F22), actionOutline: .clear,
        card: Color(hex: 0x36363A), hero: .white, onHero: Color(hex: 0x1F1F22),
        highlight: .white, onHighlight: Color(hex: 0x1F1F22),
        listIcon: .white, water: waterOnDark, taken: Color(hex: 0x34C464),
        notTaken: Color(hex: 0x626269), knob: Color(hex: 0x29292C), quietButton: Color(hex: 0x434348),
        macros: [.white, .white, .white], isDark: true, flat: true)

    /// Plain the other way round: white shapes on black.
    static let plainDark = Theme(
        background: .black, surface: Color(hex: 0x222225), ink: .white,
        secondary: Color(hex: 0xA6A6AC), divider: Color(hex: 0x232326), outline: .clear,
        action: .white, onAction: .black, actionOutline: .clear,
        card: Color(hex: 0x19191C), hero: .white, onHero: .black,
        highlight: .white, onHighlight: .black,
        listIcon: .white, water: waterOnDark, taken: Color(hex: 0x34C464),
        notTaken: Color(hex: 0x46464C), knob: .black, quietButton: Color(hex: 0x222225),
        macros: [.white, .white, .white], isDark: true, flat: true)

    static let dark = Theme(
        background: Color(hex: 0x0E0E10), surface: Color(hex: 0x0E0E10), ink: Color(hex: 0xF5F5F6),
        secondary: Color(hex: 0xA9A9B2), divider: Color(hex: 0x2C2C31), outline: Color(hex: 0x77777F),
        action: Color(hex: 0xD2FF52), onAction: Color(hex: 0x17170F), actionOutline: Color(hex: 0xD2FF52),
        card: Color(hex: 0x232328), hero: Color(hex: 0x232328), onHero: Color(hex: 0xF5F5F6),
        highlight: Color(hex: 0xC9B3FF), onHighlight: Color(hex: 0x19191B),
        listIcon: Color(hex: 0xA2A2AD), water: waterOnDark, taken: Color(hex: 0x3FCB6B),
        notTaken: Color(hex: 0x5A5A64), knob: Color(hex: 0x17170F), quietButton: Color(hex: 0x3A3A42),
        macros: [Color(hex: 0xD2FF52), Color(hex: 0xC9B3FF), Color(hex: 0x9A9AA5)], isDark: true)

    static let ember = Theme(
        background: Color(hex: 0x0B0A09), surface: Color(hex: 0x0B0A09), ink: Color(hex: 0xF7F4F1),
        secondary: Color(hex: 0xB3ABA4), divider: Color(hex: 0x2B2725), outline: Color(hex: 0x7D746C),
        action: Color(hex: 0xFF7A1A), onAction: Color(hex: 0x160A02), actionOutline: Color(hex: 0xFF7A1A),
        card: Color(hex: 0x221E1B), hero: Color(hex: 0x221E1B), onHero: Color(hex: 0xF7F4F1),
        highlight: Color(hex: 0xFFC08A), onHighlight: Color(hex: 0x160A02),
        listIcon: Color(hex: 0xB3ABA4), water: waterOnDark, taken: Color(hex: 0xFF7A1A),
        notTaken: Color(hex: 0x5F5750), knob: Color(hex: 0x160A02), quietButton: Color(hex: 0x3B3531),
        macros: [Color(hex: 0xFF7A1A), Color(hex: 0xFFC08A), Color(hex: 0xA0968D)], isDark: true)

    static let cobalt = Theme(
        background: Color(hex: 0x0A0D14), surface: Color(hex: 0x0A0D14), ink: Color(hex: 0xF6F8FC),
        secondary: Color(hex: 0xA9B2C3), divider: Color(hex: 0x232A38), outline: Color(hex: 0x70798C),
        action: Color(hex: 0xFFD23F), onAction: Color(hex: 0x0A0D14), actionOutline: Color(hex: 0xFFD23F),
        card: Color(hex: 0x1C2231), hero: Color(hex: 0x5B8CFF), onHero: Color(hex: 0x0A0D14),
        highlight: Color(hex: 0x9DBBFF), onHighlight: Color(hex: 0x0A0D14),
        listIcon: Color(hex: 0xA9B2C3), water: waterOnDark, taken: Color(hex: 0x3FCB6B),
        notTaken: Color(hex: 0x545D70), knob: Color(hex: 0x0A0D14), quietButton: Color(hex: 0x2E374A),
        macros: [Color(hex: 0xFFD23F), Color(hex: 0x5B8CFF), Color(hex: 0xA3ADBF)], isDark: true)

    static let sunset = Theme(
        background: Color(hex: 0x110C09), surface: Color(hex: 0x110C09), ink: Color(hex: 0xFBF6F2),
        secondary: Color(hex: 0xBCAFA6), divider: Color(hex: 0x2E231C), outline: Color(hex: 0x867669),
        action: Color(hex: 0x7CC7FF), onAction: Color(hex: 0x110C09), actionOutline: Color(hex: 0x7CC7FF),
        card: Color(hex: 0x251B15), hero: Color(hex: 0xFF7A2F), onHero: Color(hex: 0x110C09),
        highlight: Color(hex: 0xFFB07F), onHighlight: Color(hex: 0x110C09),
        listIcon: Color(hex: 0xBCAFA6), water: waterOnDark, taken: Color(hex: 0x3FCB6B),
        notTaken: Color(hex: 0x63554B), knob: Color(hex: 0x110C09), quietButton: Color(hex: 0x3A2C23),
        macros: [Color(hex: 0x7CC7FF), Color(hex: 0xFF7A2F), Color(hex: 0xB3A59B)], isDark: true)

    static let mint = Theme(
        background: Color(hex: 0x07100D), surface: Color(hex: 0x07100D), ink: Color(hex: 0xF2FAF7),
        secondary: Color(hex: 0xA3B8B0), divider: Color(hex: 0x1D2E28), outline: Color(hex: 0x6B8379),
        action: Color(hex: 0xFF7A66), onAction: Color(hex: 0x07100D), actionOutline: Color(hex: 0xFF7A66),
        card: Color(hex: 0x14231E), hero: Color(hex: 0x2FD6A8), onHero: Color(hex: 0x07100D),
        highlight: Color(hex: 0x8AEACE), onHighlight: Color(hex: 0x07100D),
        listIcon: Color(hex: 0xA3B8B0), water: waterOnDark, taken: Color(hex: 0x3FCB6B),
        notTaken: Color(hex: 0x4E635B), knob: Color(hex: 0x07100D), quietButton: Color(hex: 0x253A33),
        macros: [Color(hex: 0xFF7A66), Color(hex: 0x2FD6A8), Color(hex: 0x9DB2AA)], isDark: true)

    static let signal = Theme(
        background: Color(hex: 0x0B0B0C), surface: Color(hex: 0x0B0B0C), ink: Color(hex: 0xFAFAFA),
        secondary: Color(hex: 0xABABB3), divider: Color(hex: 0x2A2A2E), outline: Color(hex: 0x77777F),
        action: Color(hex: 0xFF4D2E), onAction: Color(hex: 0x0B0B0C), actionOutline: Color(hex: 0xFF4D2E),
        card: Color(hex: 0x212124), hero: Color(hex: 0xF4F4F5), onHero: Color(hex: 0x0B0B0C),
        highlight: Color(hex: 0xD1D1D6), onHighlight: Color(hex: 0x0B0B0C),
        listIcon: Color(hex: 0xABABB3), water: waterOnDark, taken: Color(hex: 0x3FCB6B),
        notTaken: Color(hex: 0x5A5A62), knob: Color(hex: 0x0B0B0C), quietButton: Color(hex: 0x37373C),
        macros: [Color(hex: 0xFF4D2E), Color(hex: 0xF4F4F5), Color(hex: 0x9A9AA3)], isDark: true)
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
