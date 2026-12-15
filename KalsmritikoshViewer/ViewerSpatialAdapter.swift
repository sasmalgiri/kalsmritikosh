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
    /// The camera and view settings of this screen, in memory only (never case data).
    @State private var viewState = SpatialViewState()

    var body: some View {
        SpatialMapView(strings: Self.strings, snapshot: nil, state: $viewState, onIntent: { _ in }) { CaseMapList(map: map) }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(ViewerText.text("map3d.title", "3D map"))
            .navigationBarTitleDisplayMode(.inline)
    }

    static var strings: SpatialMapStrings {
        SpatialMapStrings(
            surfaceLabel: ViewerText.text("map3d.a11y", "3D map of the case"),
            unavailable: ViewerText.text("map3d.unavailable", "The 3D map could not start on this device, so the list is shown."),
            retry: ViewerText.text("map3d.retry", "Retry"),
            fit: ViewerText.text("map3d.fit", "Fit"), focus: ViewerText.text("map3d.focus", "Focus"), back: ViewerText.text("map3d.back", "Back"),
            trace: ViewerText.text("map3d.trace", "Trace"), showAll: ViewerText.text("map3d.showAll", "Show all"),
            zoomIn: ViewerText.text("map3d.zoomIn", "Zoom in"), zoomOut: ViewerText.text("map3d.zoomOut", "Zoom out"),
            labels: ViewerText.text("map3d.labels", "Labels"), depth: ViewerText.text("map3d.depth", "Depth"),
            autoOrbit: ViewerText.text("map3d.autoOrbit", "Auto orbit"), pauseOrbit: ViewerText.text("map3d.pauseOrbit", "Pause orbit"),
            list: ViewerText.text("map3d.list", "List"), view3D: ViewerText.text("map3d.view3D", "3D view"),
            openSource: ViewerText.text("map3d.openSource", "Open source"),
            hint: ViewerText.text("map3d.hint.touch", "Drag to orbit · Pinch to zoom · Two fingers to pan"),
            depthNote: ViewerText.text("map3d.depthNote", "Depth separates objects for viewing only; it shows no time, distance, credibility or strength of evidence."),
            keyboardHelp: ViewerText.text("map3d.keys", "Arrow keys orbit · + and − zoom · ] and [ next and previous item · L connections · F Focus · H Fit · B Back · T trace · O open source · Esc cancel"),
            chooseTitle: ViewerText.text("map3d.choose", "Several items are here. Choose one:"), cancel: ViewerText.text("map3d.cancel", "Cancel"),
            from: ViewerText.text("map3d.from", "From"), relationship: ViewerText.text("map3d.relationship", "Relationship"),
            to: ViewerText.text("map3d.to", "To"), basis: ViewerText.text("map3d.basis", "Basis"),
            sourceVersion: ViewerText.text("map3d.sourceVersion", "Source version"), noVersion: ViewerText.text("map3d.notRecorded", "Not recorded"),
            status: ViewerText.text("map3d.status", "Status"), reason: ViewerText.text("map3d.reason", "Reason"),
            records: ViewerText.text("map3d.records", "Records"), connections: ViewerText.text("map3d.connections", "Connections"),
            nodeState: nodeState, linkState: linkState, traceScope: traceScope)
    }

    static func nodeState(_ s: SpatialNodeState) -> String {
        switch s {
        case .established: return ViewerText.text("map3d.state.established", "Established")
        case .missing: return ViewerText.text("map3d.state.missing", "Missing: expected but not in the case")
        case .held: return ViewerText.text("map3d.state.held", "On hold: its check failed or is pending")
        case .open: return ViewerText.text("map3d.state.open", "Open question: nothing is asserted")
        case .restricted: return ViewerText.text("map3d.state.restricted", "Restricted")
        }
    }

    static func linkState(_ s: SpatialLinkState) -> String {
        switch s {
        case .established: return ViewerText.text("map3d.state.established", "Established")
        case .unresolved: return ViewerText.text("map3d.state.unresolved", "Unresolved")
        case .failed: return ViewerText.text("map3d.state.failed", "Check failed")
        }
    }

    static func traceScope(_ title: String, _ records: Int, _ links: Int) -> String {
        ViewerText.format("map3d.traceScope", "Trace of %1$@ — records: %2$@, connections: %3$@", title, records.formatted(), links.formatted())
    }
}
#endif
