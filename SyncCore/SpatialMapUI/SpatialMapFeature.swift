//
//  SpatialMapFeature.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §2 and §7 stage 1 — the local release flag for 3D Orbit (`spatialMapEnabled`,
//  off by default) and the person's chosen map mode, both kept per user on this device (UserDefaults). Neither is case
//  data: no database row, migration, sync event or custody entry. With the flag off nothing changes — the existing map,
//  list, table and timeline, their routes and saved views are exactly as before.
//
//  Turning it on for a test run: `defaults write <bundle id> spatialMapEnabled -bool YES`, or the launch argument
//  `-spatialMapEnabled YES` (the argument domain), e.g. from a walk script.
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

    /// The feature flag (off unless set on this device for this user).
    public static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: enabledKey) }

    /// The remembered mode; 2D unless the person chose 3D Orbit (and always 2D with the feature off).
    public static func mode(_ defaults: UserDefaults = .standard) -> Mode {
        guard isEnabled(defaults) else { return .flat }
        return defaults.string(forKey: modeKey).flatMap(Mode.init(rawValue:)) ?? .flat
    }
}
