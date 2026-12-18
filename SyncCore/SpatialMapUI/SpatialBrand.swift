//
//  SpatialBrand.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner 2026-12-18: "put the same color and other combinations in our 3d map also in both enhance and default version" —
//  the owner chose: the 3D map follows the app's Light/Dark appearance, and every record shape (the glyphs and the
//  high-detail models) takes the app's violet/blue family. Kinds keep their own shade within the family and their own
//  shape and words; anything that needs attention (missing, held, an open question, an unresolved link, the caution
//  marker) is the app's pink, so it still stands out. Shading inside a shape (rims, faces, highlights) is kept: each part
//  keeps its own lightness and only takes the record's hue.
//

import Foundation
import simd

/// The appearance the map is drawn for (the app's own Light or Dark mode).
public nonisolated enum SpatialAppearance: String, Sendable, Hashable {
    case light, dark
}

public nonisolated enum SpatialBrand {

    // MARK: The family (sRGB), matching the app's Theme: brand violet #664CEB, brandAlt blue #3B6BE6, brandPink #D16BDB.

    static let accountBlue = SpatialColor(hex: 0x6f9bff)
    static let moneyViolet = SpatialColor(hex: 0x9c7bff)
    static let referenceLilac = SpatialColor(hex: 0xb48cff)
    static let evidencePeriwinkle = SpatialColor(hex: 0x8193ff)
    static let personIris = SpatialColor(hex: 0xa48fff)
    static let organisationIndigo = SpatialColor(hex: 0x7a80ff)
    static let eventViolet = SpatialColor(hex: 0x8e6bff)
    static let placeBlue = SpatialColor(hex: 0x5e8bff)
    static let neutralLilac = SpatialColor(hex: 0x9aa3c7)
    /// Attention: missing, held, open, unresolved, caution.
    static let attentionPink = SpatialColor(hex: 0xe07be6)

    /// The app's violet, for selection and controls drawn by the map itself.
    public static let accent = SpatialColor(hex: 0x664ceb)

    // MARK: The stage

    /// The stage's base colour and soft glow (sRGB) — midnight navy in Dark, lilac white in Light.
    public static func stage(_ a: SpatialAppearance) -> (base: SIMD3<Double>, glow: SIMD3<Double>) {
        switch a {
        case .dark: return (SIMD3(8, 15, 30) / 255, SIMD3(25, 52, 88) / 255)
        case .light: return (SIMD3(244, 242, 252) / 255, SIMD3(226, 220, 251) / 255)
        }
    }

    /// The floor grid's colour (sRGB) and its alpha multiplier.
    public static func grid(_ a: SpatialAppearance) -> (color: SIMD3<Double>, alpha: Double) {
        switch a {
        case .dark: return (SIMD3(82, 154, 212) / 255, 1)
        case .light: return (SIMD3(102, 76, 235) / 255, 0.75)
        }
    }

    // MARK: Recolouring a part

    /// `part` in the hue of `record`, keeping the part's own lightness (its shading); in Light mode no part is paler than
    /// the stage can carry.
    public static func tone(_ part: SpatialColor, like record: SpatialColor, appearance: SpatialAppearance) -> SpatialColor {
        let p = hsl(part.srgb), r = hsl(record.srgb)
        let saturation = min(0.92, max(0.38, (p.y + r.y) / 2))
        var lightness = p.z
        if appearance == .light { lightness = min(lightness, 0.70) }
        return SpatialColor(srgb: rgb(SIMD3(r.x, saturation, lightness)))
    }

    /// A linear-light material colour (the high-detail models) in the hue of `record`, keeping its lightness.
    public static func toneLinear(_ linear: SIMD3<Double>, like record: SpatialColor, appearance: SpatialAppearance) -> SIMD3<Double> {
        let srgb = SIMD3(encode(linear.x), encode(linear.y), encode(linear.z))
        let toned = tone(SpatialColor(srgb: srgb), like: record, appearance: appearance)
        return toned.linear
    }

    // MARK: HSL (sRGB, all components 0…1; hue as a fraction of a turn)

    static func hsl(_ c: SIMD3<Double>) -> SIMD3<Double> {
        let mx = max(c.x, c.y, c.z), mn = min(c.x, c.y, c.z)
        let l = (mx + mn) / 2
        guard mx - mn > 1e-9 else { return SIMD3(0, 0, l) }
        let d = mx - mn
        let s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
        var h: Double
        if mx == c.x { h = (c.y - c.z) / d + (c.y < c.z ? 6 : 0) }
        else if mx == c.y { h = (c.z - c.x) / d + 2 }
        else { h = (c.x - c.y) / d + 4 }
        h /= 6
        return SIMD3(h, s, l)
    }

    static func rgb(_ c: SIMD3<Double>) -> SIMD3<Double> {
        let (h, s, l) = (c.x, c.y, c.z)
        guard s > 1e-9 else { return SIMD3(repeating: l) }
        func f(_ p: Double, _ q: Double, _ t0: Double) -> Double {
            var t = t0
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1.0 / 6 { return p + (q - p) * 6 * t }
            if t < 0.5 { return q }
            if t < 2.0 / 3 { return p + (q - p) * (2.0 / 3 - t) * 6 }
            return p
        }
        let q = l < 0.5 ? l * (1 + s) : l + s - l * s
        let p = 2 * l - q
        return SIMD3(f(p, q, h + 1.0 / 3), f(p, q, h), f(p, q, h - 1.0 / 3))
    }

    static func encode(_ v: Double) -> Double {
        let c = min(max(v, 0), 1)
        return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
    }
}
