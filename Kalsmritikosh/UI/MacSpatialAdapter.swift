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
    @State private var viewState = SpatialViewState()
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
                SpatialMapView(strings: Self.strings, snapshot: nil, state: $viewState, onIntent: { _ in }) { canvas }
            } else {
                canvas
            }
        }
    }

    static var strings: SpatialMapStrings { MacSpatialText.strings }
}

/// The Mac's words for the shared 3D map: the Shell table's `map3d.*` keys (ten translations each, needs_review).
enum MacSpatialText {
    static func t(_ key: String, _ english: String) -> String {
        L10n.bundle.localizedString(forKey: key, value: english, table: "Shell")
    }

    static var strings: SpatialMapStrings {
        SpatialMapStrings(
            surfaceLabel: String(localized: "3D map of the case", bundle: L10n.bundle, comment: "3D map: accessibility label of the 3D drawing"),
            unavailable: String(localized: "The 3D map could not start on this Mac, so the 2D map is shown.", bundle: L10n.bundle,
                                comment: "3D map: shown above the 2D map when the graphics device or shaders are unavailable"),
            retry: String(localized: "Retry", bundle: L10n.bundle, comment: "A button that triggers a retry of a failed action."),
            fit: t("map3d.fit", "Fit"), focus: t("map3d.focus", "Focus"), back: t("map3d.back", "Back"),
            trace: t("map3d.trace", "Trace"), showAll: t("map3d.showAll", "Show all"), zoomIn: t("map3d.zoomIn", "Zoom in"),
            zoomOut: t("map3d.zoomOut", "Zoom out"), labels: t("map3d.labels", "Labels"), depth: t("map3d.depth", "Depth"),
            autoOrbit: t("map3d.autoOrbit", "Auto orbit"), pauseOrbit: t("map3d.pauseOrbit", "Pause orbit"),
            list: t("map3d.list", "List"), view3D: t("map3d.view3D", "3D view"), openSource: t("map3d.openSource", "Open source"),
            hint: t("map3d.hint.mac", "Drag to orbit · Scroll to zoom · Shift-drag or right-drag to pan"),
            depthNote: t("map3d.depthNote", "Depth separates objects for viewing only; it shows no time, distance, credibility or strength of evidence."),
            keyboardHelp: t("map3d.keys", "Arrow keys orbit · + and − zoom · ] and [ next and previous item · L connections · F Focus · H Fit · B Back · T trace · O open source · Esc cancel"),
            chooseTitle: t("map3d.choose", "Several items are here. Choose one:"), cancel: t("map3d.cancel", "Cancel"),
            from: t("map3d.from", "From"), relationship: t("map3d.relationship", "Relationship"), to: t("map3d.to", "To"),
            basis: t("map3d.basis", "Basis"), sourceVersion: t("map3d.sourceVersion", "Source version"),
            noVersion: t("map3d.notRecorded", "Not recorded"), status: t("map3d.status", "Status"), reason: t("map3d.reason", "Reason"),
            records: t("map3d.records", "Records"), connections: t("map3d.connections", "Connections"),
            nodeState: nodeState, linkState: linkState, traceScope: traceScope)
    }

    static func nodeState(_ s: SpatialNodeState) -> String {
        switch s {
        case .established: return t("map3d.state.established", "Established")
        case .missing: return t("map3d.state.missing", "Missing: expected but not in the case")
        case .held: return t("map3d.state.held", "On hold: its check failed or is pending")
        case .open: return t("map3d.state.open", "Open question: nothing is asserted")
        case .restricted: return t("map3d.state.restricted", "Restricted")
        }
    }

    static func linkState(_ s: SpatialLinkState) -> String {
        switch s {
        case .established: return t("map3d.state.established", "Established")
        case .unresolved: return t("map3d.state.unresolved", "Unresolved")
        case .failed: return t("map3d.state.failed", "Check failed")
        }
    }

    static func traceScope(_ title: String, _ records: Int, _ links: Int) -> String {
        t("map3d.traceScope", "Trace of %1$@ — records: %2$@, connections: %3$@")
            .replacingOccurrences(of: "%1$@", with: title)
            .replacingOccurrences(of: "%2$@", with: records.formatted())
            .replacingOccurrences(of: "%3$@", with: links.formatted())
    }
}
