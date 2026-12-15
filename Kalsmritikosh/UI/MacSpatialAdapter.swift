//
//  MacSpatialAdapter.swift
//  Kalsmritikosh
//
//  Owner instructions 2026-12-15, 3D kit §2/§7 stage 1 — the Mac's 2D / 3D Orbit switch INSIDE the existing map
//  presentation. Only the drawing region branches: the list, table, timeline, search, toolbar, inspector and saved
//  presentation values are untouched (the map's `Presentation` stays .map in both modes). Shown only with the local
//  `spatialMapEnabled` flag on; with it off the map is exactly the existing CaseMapCanvas. The chosen mode is remembered per
//  user on this Mac (SpatialMapFeature), never in the case. Stage 1 shows the empty native surface; the case's displayed
//  projection is connected in stage 4 (docs/3d/STATUS.md).
//

import SwiftUI

struct MacSpatialMapRegion<Canvas: View>: View {
    @AppStorage(SpatialMapFeature.modeKey) private var mode: String = SpatialMapFeature.Mode.flat.rawValue
    let canvas: Canvas

    init(@ViewBuilder canvas: () -> Canvas) { self.canvas = canvas() }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker(String(localized: "Map drawing", bundle: L10n.bundle, comment: "3D map: label of the 2D / 3D Orbit switch"),
                       selection: $mode) {
                    Text(String(localized: "2D", bundle: L10n.bundle, comment: "3D map: the flat map drawing")).tag(SpatialMapFeature.Mode.flat.rawValue)
                    Text(String(localized: "3D Orbit", bundle: L10n.bundle, comment: "3D map: the perspective map drawing you can orbit"))
                        .tag(SpatialMapFeature.Mode.orbit.rawValue)
                }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 180)
                Spacer()
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            if mode == SpatialMapFeature.Mode.orbit.rawValue {
                SpatialMapView(strings: Self.strings) { canvas }
            } else {
                canvas
            }
        }
    }

    static var strings: SpatialMapStrings {
        SpatialMapStrings(
            surfaceLabel: String(localized: "3D map of the case", bundle: L10n.bundle, comment: "3D map: accessibility label of the 3D drawing"),
            unavailable: String(localized: "The 3D map could not start on this Mac, so the 2D map is shown.", bundle: L10n.bundle,
                                comment: "3D map: shown above the 2D map when the graphics device or shaders are unavailable"),
            retry: String(localized: "Retry", bundle: L10n.bundle, comment: "A button that triggers a retry of a failed action."))
    }
}
