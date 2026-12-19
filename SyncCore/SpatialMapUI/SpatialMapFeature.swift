//
//  SpatialMapFeature.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §2 and §7 stage 1 — the local release flag for 3D Orbit (`spatialMapEnabled`)
//  and the person's chosen map mode, both kept per user on this device (UserDefaults). Neither is case data: no database
//  row, migration, sync event or custody entry. With the flag off nothing changes — the existing map, list, table and
//  timeline, their routes and saved views are exactly as before.
//
//  Release default (owner 2026-12-15, "the release ships with the 3D map"; stage 7, 2026-12-16): ON unless this person
//  turned it off on this device. The 2D map stays available through the 2D / 3D switch and opens by default (the mode
//  stays 2D until the person chooses 3D Orbit); a graphics failure falls back to the 2D map or the list with Retry; the
//  setting (Mac: Settings; iPhone/iPad: Settings ▸ 3D map) turns the whole feature off. Rollback: docs/3d/ROLLBACK.md.
//
//  Turning it off for a run: `defaults write <bundle id> spatialMapEnabled -bool NO`, or the launch argument
//  `-spatialMapEnabled NO` (the argument domain).
//

import Foundation

public nonisolated enum SpatialMapFeature {

    public static let enabledKey = "spatialMapEnabled"
    public static let modeKey = "spatialMapMode"
    /// The first-use opening sweep has been shown on this device (a local preference; never case data).
    public static let previewShownKey = "spatialMapPreviewShown"

    /// How the map's drawing region is shown when the feature is on.
    public enum Mode: String, Sendable, CaseIterable, Identifiable {
        case flat = "2d"
        case orbit = "3d"
        public var id: String { rawValue }
    }

    /// The release default when this person has not set the flag on this device.
    public static let defaultEnabled = true

    /// The feature flag: on unless this person turned it off on this device.
    public static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        guard let value = defaults.object(forKey: enabledKey) else { return defaultEnabled }
        if let b = value as? Bool { return b }
        // The launch argument `-spatialMapEnabled NO` arrives as the string "NO" (the argument domain), not a Bool;
        // UserDefaults reads YES/NO, true/false and 1/0 strings as booleans (on-screen check 2026-12-16).
        return defaults.bool(forKey: enabledKey)
    }

    /// Owner 2026-12-17 (Kalsmritikosh_Adaptive_3D_Agent.md): the high-detail path — studio models with detail levels,
    /// studio materials and adaptive quality. OFF by default until the device rows of docs/3d/Device_results.csv are
    /// measured on real devices (the instruction holds the rollout until then); turning it off gives exactly the existing
    /// glyphs. Mac: Settings; iPhone/iPad: Settings ▸ 3D map; for a run: `-spatialMapEnhanced YES`.
    public static let enhancedKey = "spatialMapEnhanced"
    public static let defaultEnhanced = false

    public static func isEnhanced(_ defaults: UserDefaults = .standard) -> Bool {
        guard defaults.object(forKey: enhancedKey) != nil else { return defaultEnhanced }
        return defaults.bool(forKey: enhancedKey)
    }

    /// The remembered mode; 2D unless the person chose 3D Orbit (and always 2D with the feature off).
    public static func mode(_ defaults: UserDefaults = .standard) -> Mode {
        guard isEnabled(defaults) else { return .flat }
        return defaults.string(forKey: modeKey).flatMap(Mode.init(rawValue:)) ?? .flat
    }
}
