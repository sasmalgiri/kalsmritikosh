//
//  ViewerSpatialAdapter.swift
//  KalsmritikoshViewer
//
//  Owner instructions 2026-12-15, 3D kit §2/§7 stage 1 — on the iPhone and iPad, "Open 3D map" beside the small one-hop
//  (iPhone) and two-hop (iPad) summary, shown only with the local `spatialMapEnabled` flag on. It opens a dedicated screen
//  for the case's map around the current focus; the summary, its list and ordinary deep linking are unchanged. Stage 1
//  shows the empty native surface; the authorised board's typed links are connected in stage 5 (docs/3d/STATUS.md).
//

#if os(iOS)
import SwiftUI

struct ViewerSpatialMapLink: View {
    let map: CaseBoardMap
    let focus: UUID

    var body: some View {
        if SpatialMapFeature.isEnabled() {
            NavigationLink(ViewerText.text("map3d.open", "Open 3D map")) {
                ViewerSpatialMapScreen(map: map, focus: focus)
            }
        }
    }
}

struct ViewerSpatialMapScreen: View {
    let map: CaseBoardMap
    let focus: UUID

    var body: some View {
        SpatialMapView(strings: Self.strings) { CaseMapList(map: map) }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(ViewerText.text("map3d.title", "3D map"))
            .navigationBarTitleDisplayMode(.inline)
    }

    static var strings: SpatialMapStrings {
        SpatialMapStrings(surfaceLabel: ViewerText.text("map3d.a11y", "3D map of the case"),
                          unavailable: ViewerText.text("map3d.unavailable", "The 3D map could not start on this device, so the list is shown."),
                          retry: ViewerText.text("map3d.retry", "Retry"))
    }
}
#endif
