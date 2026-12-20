//
//  AppThemeTests.swift
//  KalsmritikoshTests
//
//  App theme 2026-12-20 (owner: "blue and white and creme and ocean"): the one theme's contrast pairs are recomputed from
//  its tokens (WCAG 2.x), in Light, Dark and both Increase Contrast variants; the reports and the 3D map read the same
//  theme; the 3D label inks reach AA on white for every record colour.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("App theme: one theme, AA contrast, shared by reports and the 3D map")
struct AppThemeTests {

    let p = AppTheme.current.palette

    @Test("One theme ships, Ocean Blue, with the owner's blue as primary")
    func oneTheme() {
        #expect(AppTheme.all.map(\.id) == ["oceanBlue"])
        #expect(AppTheme.current == .oceanBlue)
        #expect(p.primary.light.hex == "3B6BE6")
        #expect(p.primaryDeep.light.hex == "2F56C0")
        #expect(p.surface.light.hex == "FFFFFF")
    }

    @Test("Accent text and icons reach AA (4.5:1) on the background and on surfaces, in every appearance")
    func accentContrast() {
        for dark in [false, true] {
            for high in [false, true] {
                let bg = p.background.value(dark: dark, highContrast: high), surface = p.surface.value(dark: dark, highContrast: high)
                for token in [p.primary, p.primaryText, p.secondary] {
                    let c = token.value(dark: dark, highContrast: high)
                    #expect(c.contrast(bg) >= 4.5, "\(c.hex) on \(bg.hex): \(c.contrast(bg)) (dark \(dark), high \(high))")
                    #expect(c.contrast(surface) >= 4.5, "\(c.hex) on \(surface.hex): \(c.contrast(surface)) (dark \(dark), high \(high))")
                }
                // Increase Contrast is never weaker than the standard value.
                if high {
                    for token in [p.primary, p.primaryText, p.secondary] {
                        #expect(token.value(dark: dark, highContrast: true).contrast(bg) >= token.value(dark: dark, highContrast: false).contrast(bg))
                    }
                }
            }
        }
    }

    @Test("White text on every fill reaches AA, and fills stand out (3:1) from the background, in every appearance")
    func fillContrast() {
        for dark in [false, true] {
            for high in [false, true] {
                let on = p.onPrimary.value(dark: dark, highContrast: high), bg = p.background.value(dark: dark, highContrast: high)
                for token in [p.primaryFill, p.primaryDeep, p.secondaryFill] {
                    let f = token.value(dark: dark, highContrast: high)
                    #expect(on.contrast(f) >= 4.5, "white on \(f.hex): \(on.contrast(f))")
                }
                #expect(p.primaryFill.value(dark: dark, highContrast: high).contrast(bg) >= 3)
            }
        }
    }

    @Test("Known pairs (the numbers in AppTheme.swift)")
    func knownPairs() {
        func r(_ a: AppTheme.RGB, _ b: AppTheme.RGB) -> Double { (a.contrast(b) * 100).rounded() / 100 }
        #expect(r(p.primary.light, p.surface.light) == 4.74)
        #expect(r(p.primary.light, p.background.light) == 4.51)
        #expect(r(p.secondary.light, p.surface.light) == 5.36)
        #expect(r(p.primary.dark, p.background.dark) == 5.33)
        #expect(r(p.secondary.dark, p.background.dark) == 5.75)
    }

    @Test("Reports read the theme: blue band, deep blue headers, ocean secondary; paper stays white")
    func reports() {
        #expect(ReportTheme.primary.hex == p.primary.light.hex)
        #expect(ReportTheme.primaryDark.hex == p.primaryDeep.light.hex)
        #expect(ReportTheme.secondary.hex == p.secondary.light.hex)
        #expect(ReportTheme.css().contains("h3{color:#0E7490}"))
        #expect(ReportTheme.css().contains("body{background:#fff"))
    }

    @Test("3D map: Light stage is the theme's cream, grid and accent the theme's blue; Dark stage kept; no violet hue left")
    func spatial() {
        #expect(SpatialBrand.stage(.light).base == p.background.light.srgb)
        #expect(SpatialBrand.grid(.light).color == p.primary.light.srgb)
        #expect(SpatialBrand.stage(.dark).base == SIMD3<Double>(8, 15, 30) / 255)
        #expect(SpatialBrand.accent.srgb == p.primary.light.srgb)
        let family = [SpatialBrand.accountBlue, SpatialBrand.moneyViolet, SpatialBrand.referenceLilac, SpatialBrand.evidencePeriwinkle,
                      SpatialBrand.personIris, SpatialBrand.organisationIndigo, SpatialBrand.eventViolet, SpatialBrand.placeBlue]
        for c in family {
            let hue = SpatialBrand.hsl(c.srgb).x * 360
            #expect((175...232).contains(hue), "hue \(hue) outside the blue/ocean family")
        }
        for c in family + [SpatialBrand.neutralLilac, SpatialBrand.attentionPink] {
            #expect(SpatialBrand.contrastOnWhite(SpatialBrand.lightInk(c)) >= 4.5)
        }
    }
}
