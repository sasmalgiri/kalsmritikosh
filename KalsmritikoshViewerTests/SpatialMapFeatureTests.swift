//
//  SpatialMapFeatureTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  3D kit (owner instructions 2026-12-15) §7 stage 1 — the local `spatialMapEnabled` flag is off unless set on this device,
//  and with it off the map mode is always the existing 2D map, whatever was remembered. Mode and flag live in the person's
//  preferences only (no case data).
//

import Foundation
import Testing
#if os(iOS)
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

    @Test("Off by default; the mode is 2D while off, even with 3D remembered")
    func offByDefault() {
        let d = scratch()
        #expect(SpatialMapFeature.isEnabled(d) == false)
        d.set(SpatialMapFeature.Mode.orbit.rawValue, forKey: SpatialMapFeature.modeKey)
        #expect(SpatialMapFeature.mode(d) == .flat)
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
