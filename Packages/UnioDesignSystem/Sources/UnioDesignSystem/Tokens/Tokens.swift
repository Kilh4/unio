import SwiftUI

/// Unio design tokens. Mirrors `UnioTokens.json` (kept in sync by hand; the JSON is the spec).
public enum UnioColor {
    public static let brand = Color(light: 0xA3123F, dark: 0xE2416F)
    public static let brandDeep = Color(light: 0x5E0A27, dark: 0x2A0614)
    public static let accent = Color(light: 0xB8892B, dark: 0xE0B65A)
    public static let violet = Color(light: 0x5B50FF, dark: 0x8C84FF)
    public static let background = Color(light: 0xF7F8FC, dark: 0x0B0B12)
    public static let surface = Color(light: 0xFFFFFF, dark: 0x16161F)
    public static let textPrimary = Color(light: 0x141A2B, dark: 0xF3F4F8)
    public static let textSecondary = Color(light: 0x5B6478, dark: 0xA3A9B8)
    public static let success = Color(light: 0x0A8F50, dark: 0x3DD68C)
    public static let warning = Color(light: 0xB26A00, dark: 0xF5B347)
    public static let danger = Color(light: 0xB42318, dark: 0xFF6B5E)

    /// Hero gradient for featured cards (next lecture, exam countdown).
    public static let heroGradient = LinearGradient(
        colors: [Color(light: 0xC2154A, dark: 0xD42A5C), Color(light: 0x8E0F37, dark: 0x8E0F37), Color(light: 0x4B0A22, dark: 0x3A0719)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    /// Stable, distinguishable colour per course (same course = same colour everywhere).
    public static func course(_ code: String) -> Color {
        let palette: [Color] = [
            Color(light: 0xC2154A, dark: 0xFF5C8A), Color(light: 0x5B50FF, dark: 0x8C84FF),
            Color(light: 0x0E8A7E, dark: 0x3DD6C4), Color(light: 0xB8892B, dark: 0xE0B65A),
            Color(light: 0x2D6CDF, dark: 0x6EA2FF), Color(light: 0x8A3FC7, dark: 0xC08CFF),
            Color(light: 0xD9622B, dark: 0xFF9A66), Color(light: 0x2F8F3A, dark: 0x6FD67C),
        ]
        let hash = code.unicodeScalars.reduce(5381) { ($0 &* 33) &+ Int($1.value) }
        return palette[abs(hash) % palette.count]
    }
}

public enum UnioRadius {
    public static let sm: CGFloat = 10
    public static let md: CGFloat = 16
    public static let lg: CGFloat = 24
    public static let xl: CGFloat = 32
}

public enum UnioSpacing {
    public static let xxs: CGFloat = 4
    public static let xs: CGFloat = 8
    public static let sm: CGFloat = 12
    public static let md: CGFloat = 16
    public static let lg: CGFloat = 24
    public static let xl: CGFloat = 32
}

public enum UnioMotion {
    public static let snappy = Animation.snappy(duration: 0.28)
    public static let smooth = Animation.smooth(duration: 0.45)
    public static let bouncy = Animation.bouncy(duration: 0.5, extraBounce: 0.05)
}

public enum UnioFont {
    /// SF Arabic / SF Pro are picked automatically by the system for each script; all styles scale with Dynamic Type.
    public static let hero = Font.system(.largeTitle, design: .rounded, weight: .bold)
    public static let title = Font.system(.title2, design: .rounded, weight: .bold)
    public static let headline = Font.system(.headline, design: .rounded, weight: .semibold)
    public static let body = Font.system(.body)
    public static let caption = Font.system(.caption, weight: .medium)
    public static let number = Font.system(.title, design: .rounded, weight: .heavy).monospacedDigit()
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        #if canImport(UIKit)
        self.init(uiColor: UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
        })
        #else
        self.init(nsColor: NSColor(name: nil) { appearance in
            NSColor(rgb: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light)
        })
        #endif
    }
}

#if canImport(UIKit)
import UIKit
extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
#else
import AppKit
extension NSColor {
    convenience init(rgb: UInt32) {
        self.init(srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
#endif
