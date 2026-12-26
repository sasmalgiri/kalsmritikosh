//
//  AppTheme.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner 2026-12-20: "let whole app have different theme as per apple — for now only put 1 theme: blue and white and
//  creme and ocean". One app-wide theme, built from four colours, for the Mac app, the iPhone/iPad app, the 3D map and the
//  reports. It is structured as a theme so more can be added later; only `.oceanBlue` ships and there is no picker.
//
//  Apple HIG: the accent colour (primary, also the asset catalogue's AccentColor) marks interactive elements; text uses
//  the system's semantic colours (label / secondaryLabel), never a palette colour for body text; every token has a Light,
//  Dark, Light + Increase Contrast and Dark + Increase Contrast value; status colours (green, red, orange) are not part of
//  the palette and stay the system's.
//
//  The palette (sRGB) and its contrast (WCAG 2.x; AA = 4.5:1 for normal text, 3:1 for large text and graphics):
//
//    token          Light     Dark      Light+IC  Dark+IC   use
//    background     #FEF9EE   #1E1C19   #FEF9EE   #161412   window, sidebar, backdrops (CREAM)
//    surface        #FFFFFF   #2A2724   #FFFFFF   #24211E   content surfaces, cards (WHITE)
//    primary        #3B6BE6   #5B8BFF   #2F56C0   #8FB0FF   accent: controls, links, icons, selection (BLUE)
//    primaryText    #2F56C0   #7FA6FF   #234AA8   #9DBBFF   small accent text that must read on any surface
//    primaryFill    #3B6BE6   #3B6BE6   #2F56C0   #3B6BE6   fills that carry white text (chips, the selected row)
//    primaryDeep    #2F56C0   #2F56C0   #234AA8   #2F56C0   the far end of a fill gradient behind white body text
//    secondary      #0E7490   #22A3C4   #0B5F77   #5FC4DE   secondary accent (OCEAN)
//    secondaryFill  #0E7490   #0E7490   #0B5F77   #0E7490   ocean fills that carry white text
//    onPrimary      #FFFFFF   #FFFFFF   #FFFFFF   #FFFFFF   text on primaryFill / secondaryFill / primaryDeep
//
//  Light:  primary on surface 4.74 · primary on background 4.51 (the cream was chosen this light so the owner's blue stays
//          AA as text on it; the example #FAF6EE gave 4.40) · primaryText on surface 6.54, on background 6.22 ·
//          secondary on surface 5.36, on background 5.10 · onPrimary on primaryFill 4.74, on primaryDeep 6.54, on
//          secondaryFill 5.36 · near-black text (#1E1C19) on background 16.2.
//  Dark:   primary on background 5.33, on surface 4.65 · primaryText on background 7.12, on surface 6.22 · secondary on
//          background 5.75, on surface 5.02 · onPrimary on primaryFill 4.74 (the fill stays deep in Dark so white text
//          stays AA) · primaryFill against the dark background 3.59 (≥ 3 for a graphic) · white on the Dark primary itself
//          3.19 — like the system's own dark accent fills, used by system prominent buttons only (bold, ≥ 3:1).
//  Increase Contrast raises every pair: Light primary on surface 6.54, on background 6.22; Dark primary on background
//          8.59, on surface 7.49; secondary 7.20 / 6.85 (Light) and 9.13 / 7.96 (Dark); white on the Light fills 6.54 / 7.20.
//          In Dark + Increase Contrast the fills keep their standard values (white on them 4.74 / 5.36) because a deeper
//          fill would fall under 3:1 against the darker background (#2F56C0 on #161412 = 2.81); #3B6BE6 there is 3.88.
//
//  The tests (AppThemeTests) recompute every one of these pairs from the tokens, so a changed token that breaks AA fails.
//

import Foundation
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

public nonisolated struct AppTheme: Sendable, Equatable, Identifiable {

    /// An sRGB colour (8 bits a channel) with its hex spelling and its WCAG relative luminance.
    public struct RGB: Sendable, Equatable, Hashable {
        public let red: UInt8
        public let green: UInt8
        public let blue: UInt8
        public init(_ red: UInt8, _ green: UInt8, _ blue: UInt8) { self.red = red; self.green = green; self.blue = blue }
        public init(hex: UInt32) { self.init(UInt8((hex >> 16) & 0xff), UInt8((hex >> 8) & 0xff), UInt8(hex & 0xff)) }
        /// "3B6BE6".
        public var hex: String { String(format: "%02X%02X%02X", red, green, blue) }
        /// The packed value, 0x3B6BE6.
        public var packed: UInt32 { UInt32(red) << 16 | UInt32(green) << 8 | UInt32(blue) }
        /// Components 0…1 (sRGB).
        public var srgb: SIMD3<Double> { SIMD3(Double(red), Double(green), Double(blue)) / 255 }
        /// WCAG 2.x relative luminance.
        public var luminance: Double {
            func f(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            let s = srgb
            return 0.2126 * f(s.x) + 0.7152 * f(s.y) + 0.0722 * f(s.z)
        }
        /// WCAG 2.x contrast ratio with `other` (1…21).
        public func contrast(_ other: RGB) -> Double {
            let a = luminance, b = other.luminance
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }
    }

    /// One token in its four appearances.
    public struct Token: Sendable, Equatable {
        public let light: RGB
        public let dark: RGB
        public let lightHighContrast: RGB
        public let darkHighContrast: RGB
        public init(light: RGB, dark: RGB, lightHighContrast: RGB? = nil, darkHighContrast: RGB? = nil) {
            self.light = light; self.dark = dark
            self.lightHighContrast = lightHighContrast ?? light
            self.darkHighContrast = darkHighContrast ?? dark
        }
        public func value(dark isDark: Bool, highContrast: Bool = false) -> RGB {
            switch (isDark, highContrast) {
            case (false, false): light
            case (true, false): dark
            case (false, true): lightHighContrast
            case (true, true): darkHighContrast
            }
        }
    }

    /// The palette's tokens (see the table at the top of this file).
    public struct Palette: Sendable, Equatable {
        /// Window, sidebar and backdrop (cream).
        public let background: Token
        /// Content surfaces and cards (white).
        public let surface: Token
        /// The accent: interactive elements, links, icons, selection (blue).
        public let primary: Token
        /// Small accent text that must clear AA on the background and on surfaces.
        public let primaryText: Token
        /// A fill that carries white text (stays deep in Dark mode).
        public let primaryFill: Token
        /// The far end of a fill gradient behind white body text.
        public let primaryDeep: Token
        /// The secondary accent (ocean).
        public let secondary: Token
        /// An ocean fill that carries white text.
        public let secondaryFill: Token
        /// Text on the fills.
        public let onPrimary: Token
    }

    public let id: String
    /// The theme's name (not shown: there is no theme picker yet).
    public let name: String
    public let palette: Palette

    // MARK: The themes

    /// Blue, white, cream and ocean — the app's one theme (owner 2026-12-20).
    public static let oceanBlue = AppTheme(
        id: "oceanBlue", name: "Ocean Blue",
        palette: Palette(
            background: Token(light: RGB(hex: 0xFEF9EE), dark: RGB(hex: 0x1E1C19), darkHighContrast: RGB(hex: 0x161412)),
            surface: Token(light: RGB(hex: 0xFFFFFF), dark: RGB(hex: 0x2A2724), darkHighContrast: RGB(hex: 0x24211E)),
            primary: Token(light: RGB(hex: 0x3B6BE6), dark: RGB(hex: 0x5B8BFF),
                           lightHighContrast: RGB(hex: 0x2F56C0), darkHighContrast: RGB(hex: 0x8FB0FF)),
            primaryText: Token(light: RGB(hex: 0x2F56C0), dark: RGB(hex: 0x7FA6FF),
                               lightHighContrast: RGB(hex: 0x234AA8), darkHighContrast: RGB(hex: 0x9DBBFF)),
            primaryFill: Token(light: RGB(hex: 0x3B6BE6), dark: RGB(hex: 0x3B6BE6),
                               lightHighContrast: RGB(hex: 0x2F56C0), darkHighContrast: RGB(hex: 0x3B6BE6)),
            primaryDeep: Token(light: RGB(hex: 0x2F56C0), dark: RGB(hex: 0x2F56C0),
                               lightHighContrast: RGB(hex: 0x234AA8), darkHighContrast: RGB(hex: 0x2F56C0)),
            secondary: Token(light: RGB(hex: 0x0E7490), dark: RGB(hex: 0x22A3C4),
                             lightHighContrast: RGB(hex: 0x0B5F77), darkHighContrast: RGB(hex: 0x5FC4DE)),
            secondaryFill: Token(light: RGB(hex: 0x0E7490), dark: RGB(hex: 0x0E7490),
                                 lightHighContrast: RGB(hex: 0x0B5F77), darkHighContrast: RGB(hex: 0x0E7490)),
            onPrimary: Token(light: RGB(hex: 0xFFFFFF), dark: RGB(hex: 0xFFFFFF))))

    /// Every theme the app has (one for now).
    public static let all: [AppTheme] = [.oceanBlue]

    /// The theme in use. A constant until a picker exists.
    public static let current: AppTheme = .oceanBlue
}

// MARK: - SwiftUI colours (resolved by the system per appearance and Increase Contrast)

public extension AppTheme.Token {
    /// The token as a dynamic colour: Light/Dark from the appearance, the higher-contrast value under Increase Contrast.
    nonisolated var color: Color {
        let token = self
        #if os(macOS)
        return Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark,
                                                    .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
                                                    .accessibilityHighContrastVibrantLight, .accessibilityHighContrastVibrantDark])
            let dark = match == .darkAqua || match == .vibrantDark
                || match == .accessibilityHighContrastDarkAqua || match == .accessibilityHighContrastVibrantDark
            let high = match == .accessibilityHighContrastAqua || match == .accessibilityHighContrastDarkAqua
                || match == .accessibilityHighContrastVibrantLight || match == .accessibilityHighContrastVibrantDark
            let c = token.value(dark: dark, highContrast: high)
            return NSColor(srgbRed: CGFloat(c.red) / 255, green: CGFloat(c.green) / 255, blue: CGFloat(c.blue) / 255, alpha: 1)
        })
        #else
        return Color(uiColor: UIColor { traits in
            let c = token.value(dark: traits.userInterfaceStyle == .dark, highContrast: traits.accessibilityContrast == .high)
            return UIColor(red: CGFloat(c.red) / 255, green: CGFloat(c.green) / 255, blue: CGFloat(c.blue) / 255, alpha: 1)
        })
        #endif
    }
}

public extension AppTheme {
    // The current theme's tokens as SwiftUI colours.
    nonisolated static let background = current.palette.background.color
    nonisolated static let surface = current.palette.surface.color
    nonisolated static let primary = current.palette.primary.color
    nonisolated static let primaryText = current.palette.primaryText.color
    nonisolated static let primaryFill = current.palette.primaryFill.color
    nonisolated static let primaryDeep = current.palette.primaryDeep.color
    nonisolated static let secondary = current.palette.secondary.color
    nonisolated static let secondaryFill = current.palette.secondaryFill.color
    nonisolated static let onPrimary = current.palette.onPrimary.color
}
