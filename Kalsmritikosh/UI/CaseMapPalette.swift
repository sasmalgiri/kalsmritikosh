//
//  CaseMapPalette.swift
//  Kalsmritikosh
//
//  Map story P1 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.1): the map's colour tokens as adaptive colours — one value for
//  light and one for dark, each at least 3:1 against the card it is drawn on (a 12 % tint of itself over the control
//  background), checked by CaseMapPaletteTests. Colour is never the only signal (CaseMapStyle repeats every kind in a shape,
//  an icon and words).
//

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import SwiftUI

nonisolated enum CaseMapPalette {
    struct RGB: Equatable, Sendable {
        let r: Double, g: Double, b: Double
        init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
        func mixed(over base: RGB, amount t: Double) -> RGB { RGB(base.r * (1 - t) + r * t, base.g * (1 - t) + g * t, base.b * (1 - t) + b * t) }
        /// Relative luminance (WCAG 2.1).
        var luminance: Double {
            func lin(_ c: Double) -> Double { let c = c / 255; return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
        }
    }

    /// The card fill's tint of its kind colour.
    static let cardTint = 0.12
    /// The control background the card is drawn over, light and dark (sRGB, as macOS draws it).
    static let lightBackground = RGB(255, 255, 255)
    static let darkBackground = RGB(30, 30, 30)

    static func rgb(_ t: CaseMapColorToken, dark: Bool) -> RGB {
        switch (t, dark) {
        case (.indigo, false): return RGB(79, 70, 229)
        case (.indigo, true): return RGB(150, 140, 255)
        case (.teal, false): return RGB(13, 128, 128)
        case (.teal, true): return RGB(64, 200, 200)
        case (.orange, false): return RGB(194, 84, 0)
        case (.orange, true): return RGB(255, 159, 64)
        case (.gray, false): return RGB(99, 99, 106)
        case (.gray, true): return RGB(170, 170, 178)
        case (.cyan, false): return RGB(8, 122, 150)
        case (.cyan, true): return RGB(90, 200, 230)
        case (.yellow, false): return RGB(153, 107, 0)
        case (.yellow, true): return RGB(240, 200, 60)
        case (.red, false): return RGB(206, 32, 41)
        case (.red, true): return RGB(255, 105, 97)
        case (.blue, false): return RGB(20, 99, 214)
        case (.blue, true): return RGB(100, 160, 255)
        case (.green, false): return RGB(30, 128, 56)
        case (.green, true): return RGB(80, 200, 110)
        case (.brown, false): return RGB(130, 88, 50)
        case (.brown, true): return RGB(200, 160, 120)
        case (.mint, false): return RGB(0, 122, 99)
        case (.mint, true): return RGB(80, 210, 180)
        case (.purple, false): return RGB(140, 58, 190)
        case (.purple, true): return RGB(200, 140, 255)
        case (.secondary, false): return RGB(110, 110, 115)
        case (.secondary, true): return RGB(160, 160, 166)
        case (.violet, false): return RGB(120, 80, 220)
        case (.violet, true): return RGB(180, 150, 255)
        }
    }

    /// The card fill for a kind colour.
    static func fill(_ t: CaseMapColorToken, dark: Bool) -> RGB { rgb(t, dark: dark).mixed(over: dark ? darkBackground : lightBackground, amount: cardTint) }

    /// WCAG contrast ratio of two colours.
    static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let la = a.luminance, lb = b.luminance
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private static func ns(_ t: CaseMapColorToken, fill: Bool) -> NSColor {
        #if os(macOS)
        NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let c = fill ? Self.fill(t, dark: dark) : rgb(t, dark: dark)
            return NSColor(srgbRed: c.r / 255, green: c.g / 255, blue: c.b / 255, alpha: 1)
        }
        #else
        // iPhone and iPad: the same light and dark colours, chosen by the trait collection.
        UIColor { traits in
            let dark = traits.userInterfaceStyle == .dark
            let c = fill ? Self.fill(t, dark: dark) : rgb(t, dark: dark)
            return UIColor(red: c.r / 255, green: c.g / 255, blue: c.b / 255, alpha: 1)
        }
        #endif
    }

    /// The kind colour (lines, borders, icons).
    static func color(_ t: CaseMapColorToken) -> Color { Color(nsColor: ns(t, fill: false)) }
    /// The card fill (a 12 % tint of the kind colour over the control background).
    static func cardFill(_ t: CaseMapColorToken) -> Color { Color(nsColor: ns(t, fill: true)) }
}
