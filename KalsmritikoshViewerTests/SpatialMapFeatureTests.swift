//
//  SpatialMapFeatureTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  3D kit (owner instructions 2026-12-15) §7 stage 1, release default changed in stage 7 (2026-12-16) — the local
//  `spatialMapEnabled` flag is ON unless this person turned it off on this device; with it off the map mode is always the
//  existing 2D map, whatever was remembered; with it on the map still opens in 2D until the person chooses 3D Orbit. Mode
//  and flag live in the person's preferences only (no case data).
//

import Foundation
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("3D map stage 1: the local feature flag")
struct SpatialMapFeatureTests {

    private func scratch() -> UserDefaults {
        let name = "spatial-flag-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test("On by default for the release, opening in 2D; turned off by the person: 2D only, even with 3D remembered")
    func onByDefaultOffBySetting() {
        let d = scratch()
        #expect(SpatialMapFeature.defaultEnabled && SpatialMapFeature.isEnabled(d))
        #expect(SpatialMapFeature.mode(d) == .flat, "the 2D map opens until the person chooses 3D Orbit")
        d.set(false, forKey: SpatialMapFeature.enabledKey)
        #expect(SpatialMapFeature.isEnabled(d) == false)
        d.set(SpatialMapFeature.Mode.orbit.rawValue, forKey: SpatialMapFeature.modeKey)
        #expect(SpatialMapFeature.mode(d) == .flat)
        d.set(true, forKey: SpatialMapFeature.enabledKey)
        #expect(SpatialMapFeature.mode(d) == .orbit)
    }

    @Test("The launch argument's string (-spatialMapEnabled NO / YES / 0 / 1) turns the feature off and on like a Bool")
    func launchArgumentString() {
        let d = scratch()
        // The argument domain hands UserDefaults a string, not a Bool (on-screen walk 2026-12-16: "NO" read as on).
        for off in ["NO", "false", "0"] {
            d.set(off, forKey: SpatialMapFeature.enabledKey)
            #expect(SpatialMapFeature.isEnabled(d) == false, "\(off) turns it off")
            d.set(SpatialMapFeature.Mode.orbit.rawValue, forKey: SpatialMapFeature.modeKey)
            #expect(SpatialMapFeature.mode(d) == .flat, "off: 2D only, whatever mode was remembered")
        }
        for on in ["YES", "true", "1"] {
            d.set(on, forKey: SpatialMapFeature.enabledKey)
            #expect(SpatialMapFeature.isEnabled(d), "\(on) turns it on")
        }
    }

    @Test("On: the remembered mode is used; an unknown value falls back to 2D")
    func onUsesRememberedMode() {
        let d = scratch()
        d.set(true, forKey: SpatialMapFeature.enabledKey)
        #expect(SpatialMapFeature.mode(d) == .flat)
        d.set(SpatialMapFeature.Mode.orbit.rawValue, forKey: SpatialMapFeature.modeKey)
        #expect(SpatialMapFeature.mode(d) == .orbit)
        d.set("vr", forKey: SpatialMapFeature.modeKey)
        #expect(SpatialMapFeature.mode(d) == .flat)
    }
}
