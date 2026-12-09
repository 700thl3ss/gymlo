import SwiftUI

enum AppTheme: String, CaseIterable, Codable, Identifiable {
    case marlo
    case dark
    case light
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .marlo: return "Marlo Mode (Default)"
        case .dark: return "Dark Mode"
        case .light: return "Light Mode"
        case .system: return "System"
        }
    }

    var subtitle: String {
        switch self {
        case .marlo: return "Warm espresso, creamy parchment & corgi tan"
        case .dark: return "Deep zinc dark interface"
        case .light: return "Clean high-contrast light theme"
        case .system: return "Automatically follows device appearance"
        }
    }

    var iconName: String {
        switch self {
        case .marlo: return "dumbbell.fill"
        case .dark: return "moon.fill"
        case .light: return "sun.max.fill"
        case .system: return "iphone"
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .marlo, .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}

struct ThemePalette: Equatable {
    let background: Color
    let foreground: Color
    let card: Color
    let secondary: Color
    let muted: Color
    let mutedForeground: Color
    let accent: Color
    let accentForeground: Color
    let destructive: Color
    let destructiveForeground: Color
    let border: Color
    let input: Color
    let amber: Color
    let emerald: Color
    let sky: Color
    let purple: Color
    let isDark: Bool

    static let marlo = ThemePalette(
        background: Color(hex: 0x24201E),
        foreground: Color(hex: 0xFDFBF7),
        card: Color(hex: 0x2C2725),
        secondary: Color(hex: 0x352F2C),
        muted: Color(hex: 0x38322E),
        mutedForeground: Color(hex: 0xA89E94),
        accent: Color(hex: 0x976232),
        accentForeground: Color(hex: 0xFDFBF7),
        destructive: Color(hex: 0xB9423C),
        destructiveForeground: Color(hex: 0xFDFBF7),
        border: Color(hex: 0x3F3834),
        input: Color(hex: 0x24201E),
        amber: Color(hex: 0xF59E0B),
        emerald: Color(hex: 0x10B981),
        sky: Color(hex: 0x38BDF8),
        purple: Color(hex: 0xA855F7),
        isDark: true
    )

    static let dark = ThemePalette(
        background: Color(hex: 0x09090B),
        foreground: Color(hex: 0xFAFAFA),
        card: Color(hex: 0x18181B),
        secondary: Color(hex: 0x27272A),
        muted: Color(hex: 0x27272A),
        mutedForeground: Color(hex: 0xA1A1AA),
        accent: Color(hex: 0x3B82F6),
        accentForeground: Color(hex: 0xFFFFFF),
        destructive: Color(hex: 0xEF4444),
        destructiveForeground: Color(hex: 0xFAFAFA),
        border: Color(hex: 0x3F3F46),
        input: Color(hex: 0x121215),
        amber: Color(hex: 0xF59E0B),
        emerald: Color(hex: 0x10B981),
        sky: Color(hex: 0x38BDF8),
        purple: Color(hex: 0xA855F7),
        isDark: true
    )

    static let light = ThemePalette(
        background: Color(hex: 0xF8FAFC),
        foreground: Color(hex: 0x0F172A),
        card: Color(hex: 0xFFFFFF),
        secondary: Color(hex: 0xF1F5F9),
        muted: Color(hex: 0xF1F5F9),
        mutedForeground: Color(hex: 0x64748B),
        accent: Color(hex: 0x0284C7),
        accentForeground: Color(hex: 0xFFFFFF),
        destructive: Color(hex: 0xDC2626),
        destructiveForeground: Color(hex: 0xFFFFFF),
        border: Color(hex: 0xE2E8F0),
        input: Color(hex: 0xFFFFFF),
        amber: Color(hex: 0xD97706),
        emerald: Color(hex: 0x059669),
        sky: Color(hex: 0x0284C7),
        purple: Color(hex: 0x9333EA),
        isDark: false
    )

    static func resolve(theme: AppTheme, systemColorScheme: ColorScheme) -> ThemePalette {
        switch theme {
        case .marlo: return .marlo
        case .dark: return .dark
        case .light: return .light
        case .system: return systemColorScheme == .dark ? .dark : .light
        }
    }
}

private struct ThemePaletteKey: EnvironmentKey {
    static let defaultValue: ThemePalette = .marlo
}

extension EnvironmentValues {
    var palette: ThemePalette {
        get { self[ThemePaletteKey.self] }
        set { self[ThemePaletteKey.self] = newValue }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

struct GymloCardModifier: ViewModifier {
    @Environment(\.palette) private var palette
    var cornerRadius: CGFloat = 14
    var padding: CGFloat = 16
    var borderColor: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(palette.card)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(borderColor ?? palette.border, lineWidth: 1)
            )
    }
}

extension View {
    func gymloCard(cornerRadius: CGFloat = 14, padding: CGFloat = 16, borderColor: Color? = nil) -> some View {
        modifier(GymloCardModifier(cornerRadius: cornerRadius, padding: padding, borderColor: borderColor))
    }
}
