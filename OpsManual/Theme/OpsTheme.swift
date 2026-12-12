import SwiftUI
import AppKit

enum OpsTheme {
    /// The Design Ops Manual's default theme, Linen & Ink, light and dark (Kika, 2026-12-12:
    /// "the theme to use the default light and dark from design ops"). Six colors per side;
    /// the rest is the ink over the paper at the manual's mixes.
    private static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
    private static func pair(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { isDark($0) ? NSColor(hex: dark) : NSColor(hex: light) })
    }
    /// The ink over the paper at `amount`, as one solid color (the manual's mixes).
    private static func mix(_ amount: CGFloat) -> NSColor {
        NSColor(name: nil) { appearance in
            let dark = isDark(appearance)
            let paper = NSColor(hex: dark ? 0x1E1F22 : 0xF0EEE9)
            let ink = NSColor(hex: dark ? 0xE6E4DF : 0x2B2B2E)
            return paper.blended(withFraction: amount, of: ink) ?? paper
        }
    }

    static let paper = pair(light: 0xF0EEE9, dark: 0x1E1F22)
    static let ink = pair(light: 0x2B2B2E, dark: 0xE6E4DF)
    /// Bars, rings, filled marks.
    static let accent = pair(light: 0x7FA8C9, dark: 0x9CC1DC)
    /// Text in the accent, readable on the paper: links, the open row.
    static let link = pair(light: 0x3A6A91, dark: 0x9CC1DC)
    static let nsPaper = NSColor(name: nil) { isDark($0) ? NSColor(hex: 0x1E1F22) : NSColor(hex: 0xF0EEE9) }

    /// The window's surface: the paper.
    static let canvas = paper
    /// The sidebar: the ink over the paper at 0.04.
    static let sidebarCanvas = Color(nsColor: mix(0.04))
    /// Every divider and hairline: the ink at 0.14.
    static let separator = Color(nsColor: mix(0.14))
    /// Body and row text: the ink at 0.85, as the system's own label (never pure white).
    static let text = ink.opacity(0.85)
    static let muted = ink.opacity(0.74)
    /// The quietest text; a step stronger on light paper, where 0.46 is too weak to read.
    static let faint = Color(nsColor: NSColor(name: nil) { appearance in
        let dark = isDark(appearance)
        return NSColor(hex: dark ? 0xE6E4DF : 0x2B2B2E).withAlphaComponent(dark ? 0.46 : 0.54)
    })
    /// Soft fills: a row under the pointer, a code block.
    static let soft = ink.opacity(0.06)
    static let selection = accent.opacity(0.18)

    /// Drift's two pastels (the third color is the accent): peach = drifted, sage = holds.
    static let peach = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.941, green: 0.765, blue: 0.675, alpha: 1)   // #F0C3AC
            : NSColor(srgbRed: 0.604, green: 0.353, blue: 0.235, alpha: 1)   // #9A5A3C, readable on light
    })
    static let peachFill = Color(.sRGB, red: 0.922, green: 0.710, blue: 0.604).opacity(0.26)   // #EBB59A
    static let peachMark = Color(.sRGB, red: 0.922, green: 0.710, blue: 0.604)
    static let sage = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.710, green: 0.863, blue: 0.765, alpha: 1)   // #B5DCC3
            : NSColor(srgbRed: 0.243, green: 0.478, blue: 0.333, alpha: 1)   // #3E7A55
    })
    static let sageFill = Color(.sRGB, red: 0.624, green: 0.812, blue: 0.690).opacity(0.24)   // #9FCFB0
    static let sageMark = Color(.sRGB, red: 0.624, green: 0.812, blue: 0.690)
    static let cardStroke = separator
    static let codeBackground = soft

    /// Type from the manual's list (Spacing and type): title 22 semibold, body and rows 12.5,
    /// values 12, notes 11, labels 10.5 semibold in capitals.
    static let titleFont = Font.system(size: 22, weight: .semibold)
    static let subtitleFont = Font.system(size: 12.5)
    static let rowTitleFont = Font.system(size: 12.5, weight: .semibold)
    static let rowFont = Font.system(size: 12.5)
    static let excerptFont = Font.system(size: 12)
    static let metaFont = Font.system(size: 11)
    static let sectionLabelFont = Font.system(size: 10.5, weight: .semibold)
    /// Row icons: 14.5, light.
    static let sidebarIcon = Font.system(size: 14.5, weight: .light)
    static let iconSize: CGFloat = 14.5
    /// A smaller heading inside a column (a card's name): 15 semibold, as before.
    static let headingFont = Font.system(size: 15, weight: .semibold)

    static let readerMaxWidth: CGFloat = 760
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
