//
//  MacSpatialAdapter.swift
//  Kalsmritikosh
//
//  Owner instructions 2026-12-15, 3D kit §2/§3 — the Mac's 2D / 3D Orbit switch INSIDE the existing map presentation, and
//  (stage 4) the live adapter from the case map's DISPLAYED state to the shared 3D snapshot. Only the drawing region
//  branches: the list, table, timeline, search, toolbar, inspector and saved presentation values are untouched (the map's
//  `Presentation` stays .map in both modes). Shown only with the local `spatialMapEnabled` flag on.
//
//  The live map (§2 table, §3 steps 1–5):
//    • One model update: the snapshot is built in one main-actor pass from `map.projection` (a recorded state while one is
//      open — never `liveProjection` over a history view), `map.result` (the shown IDs, links, folds and collapsed groups
//      of the current view, before any 2D viewport culling) and `map.displayPlacements` (the same positions 2D draws,
//      the history's own while one is open). Folded, hidden, filtered or unauthorised records are not in the result, so
//      orbiting cannot bring them back; a collapsed group is one group glyph; a folded anchor says what it holds.
//    • Typed identity: stable compound IDs (case / record kind / record ID; links by their stable digest ID; groups by
//      their group ID), review state and validity in the words, the original source locators (version, object, block)
//      as origin keys. Picks go back through `map.select(.node(…))` / `map.select(.link(…))`, so the existing inspector,
//      origins and Back history are reused; Open source goes through the workspace's existing cited-version opening.
//    • Placement: the displayed 2D positions normalised into the centred home-plane rectangle, depth lanes per source
//      document, a bounded collision pass — the same inputs give the same layout. Records without a 2D position (none in
//      normal use) are placed in stable ID order beside the rest.
//    • Scope token: case + revision (the live scope fingerprint or the recorded state's ID) + permission epoch (a stable
//      digest of the read scope) + filter generation (a stable digest of what the view shows). The shell drops a layout
//      whose token no longer matches; on a case switch or a scope change it clears the frame, labels, pick table,
//      candidates and isolation.
//    • Camera per window in memory (`CaseMapWorkspaceModel.spatialView`), the 2D / 3D choice per user on this Mac.
//  No new write path: the adapter reads the model and calls its existing selection and source-opening entry points only.
//

import os
import SwiftUI
import simd

struct MacSpatialMapRegion<Canvas: View>: View {
    @AppStorage(SpatialMapFeature.modeKey) private var mode: String = SpatialMapFeature.Mode.flat.rawValue
    let map: CaseMapWorkspaceModel
    let projection: CaseMapProjection
    let result: CaseMapViewResult
    /// The workspace's existing source navigation (the cited version, never a newer one).
    let openSource: (CaseMapSourceRef) -> Void
    let canvas: Canvas

    init(map: CaseMapWorkspaceModel, projection: CaseMapProjection, result: CaseMapViewResult,
         openSource: @escaping (CaseMapSourceRef) -> Void, @ViewBuilder canvas: () -> Canvas) {
        self.map = map; self.projection = projection; self.result = result; self.openSource = openSource
        self.canvas = canvas()
    }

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
                orbit
            } else {
                canvas
            }
        }
    }

    @ViewBuilder private var orbit: some View {
        // One model update: projection, result, placements and selection are read together, here, in this pass.
        let mapping = MacSpatialAdapter.mapping(MacSpatialAdapter.Input(map: map, projection: projection, result: result))
        let state = Binding(get: { map.spatialView }, set: { map.spatialView = $0 })
        SpatialMapView(strings: Self.strings, snapshot: mapping?.snapshot, state: state,
                       onIntent: { intent in handle(intent, mapping) }) { canvas }
            .onChange(of: mapping?.snapshot.scope, initial: true) { _, _ in
                // Live data: the camera's pan and zoom limits come from the shown scene's own bounds.
                if let m = mapping { map.spatialView.bounds = .scene(radius: SpatialLayout.sceneRadius(m.snapshot.nodes, spread: 1)) }
            }
    }

    /// Picks and actions go back through the model's own entry points (no new write path).
    private func handle(_ intent: SpatialIntent, _ mapping: MacSpatialMapping?) {
        guard let mapping else { return }
        switch intent {
        case .select(let id):
            guard let s = mapping.selection(for: id) else { return }
            map.select(s)
        case .clearSelection:
            map.select(nil)
        case .inspectSource(let key):
            guard let sel = map.selection, let ref = MacSpatialAdapter.source(for: key, selection: sel, in: projection) else { return }
            openSource(ref)
        case .trace, .restorePreviousView:
            break   // view state only (the shell isolates and restores; nothing in the case changes)
        }
    }

    static var strings: SpatialMapStrings { MacSpatialText.strings }
}

/// The snapshot and its reverse lookup for one displayed state of the Mac map.
struct MacSpatialMapping: Sendable {
    let snapshot: SpatialSnapshot
    let nodeOf: [SpatialID: CaseMapNodeID]
    let linkOf: [SpatialID: String]
    let groupOf: [SpatialID: String]

    /// The model's selection for a picked or listed 3D item (a collapsed group selects nothing).
    func selection(for id: SpatialID) -> CaseMapWorkspaceModel.Selection? {
        if let n = nodeOf[id] { return .node(n) }
        if let l = linkOf[id] { return .link(l) }
        return nil
    }
}

nonisolated enum MacSpatialAdapter {

    /// What one model update hands the adapter.
    struct Input: Sendable {
        let projection: CaseMapProjection
        let result: CaseMapViewResult
        let placements: [CaseMapNodeID: CaseMapPlacement]
        let selectedNode: CaseMapNodeID?
        let selectedLink: String?
        let historyID: String?
        let liveFingerprint: String?

        init(projection: CaseMapProjection, result: CaseMapViewResult, placements: [CaseMapNodeID: CaseMapPlacement],
             selectedNode: CaseMapNodeID?, selectedLink: String?, historyID: String?, liveFingerprint: String?) {
            self.projection = projection; self.result = result; self.placements = placements
            self.selectedNode = selectedNode; self.selectedLink = selectedLink
            self.historyID = historyID; self.liveFingerprint = liveFingerprint
        }

        /// Everything read from the model in the same main-actor pass.
        @MainActor init(map: CaseMapWorkspaceModel, projection: CaseMapProjection, result: CaseMapViewResult) {
            var node: CaseMapNodeID?, link: String?
            switch map.selection {
            case .node(let n)?: node = n
            case .link(let l)?: link = l
            case nil: break
            }
            self.init(projection: projection, result: result, placements: map.displayPlacements, selectedNode: node, selectedLink: link,
                      historyID: map.history.map { "\($0.summary.id)" }, liveFingerprint: map.liveScopeFingerprint)
        }
    }

    // MARK: Identity

    static func id(_ n: CaseMapNodeID) -> SpatialID {
        SpatialID(caseID: n.caseID.uuidString, originType: n.kind.rawValue, recordID: n.recordID)
    }
    static func id(link: String, caseID: UUID) -> SpatialID { SpatialID(caseID: caseID.uuidString, originType: "link", recordID: link) }
    static func id(group: String, caseID: UUID) -> SpatialID { SpatialID(caseID: caseID.uuidString, originType: "group", recordID: group) }

    /// A stable (not process-randomised) 63-bit FNV-1a digest.
    static func digest(_ parts: [String]) -> Int {
        var h: UInt64 = 0xcbf29ce484222325
        for p in parts {
            for b in p.utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
            h ^= 0x1f; h = h &* 0x100000001b3
        }
        return Int(h & 0x7fff_ffff_ffff_ffff)
    }

    /// `dependency`: the shared digest of every shown state, reason and basis (SpatialEvidenceRules.dependencyDigest), so a
    /// changed basis — a source check, a review state, a withdrawn reliance — invalidates the drawn scene like a filter does.
    static func scope(_ i: Input, dependency: Int = 0) -> ScopeToken {
        let revision = i.historyID.map { "history:" + $0 } ?? "live:" + (i.liveFingerprint ?? "")
        let r = i.result
        var shown = r.shown.map(\.key) + ["|"] + r.links + ["|"] + r.collapsedGroups.map(\.id)
        shown += r.folds.keys.map(\.key).sorted()
        shown.append(String(dependency))
        return ScopeToken(caseID: i.projection.caseID.uuidString, revision: revision,
                          permissionEpoch: digest([i.liveFingerprint ?? ""]), filterGeneration: digest(shown))
    }

    // MARK: Kinds and states

    static func kind(_ n: CaseMapNode) -> SpatialKind {
        switch n.kind {
        case .question, .hypothesis, .contradiction: return .question
        case .person: return .person
        case .organisation: return .organisation
        case .event, .approval, .action: return .event
        case .evidence: return .document
        case .statement, .finding: return .evidencePart
        case .note: return .document
        case .money:
            if n.id.kind == .moneyAccount { return .account }
            // The shared direction rule (the phone uses the same): a refund or reversal is a credit, never a debit glyph.
            return n.money?.kind.flatMap(SpatialEvidenceRules.moneyKind) ?? .debit
        case .group: return .unknown
        }
    }

    static func state(_ s: CaseMapStatus) -> SpatialNodeState {
        switch s.kind {
        case .recorded: return .established
        case .unassessed, .unsupported: return .open
        case .stale, .failed: return .held
        case .unavailable: return .missing
        case .restricted: return .restricted
        }
    }

    static func linkState(_ s: CaseMapStatus) -> SpatialLinkState {
        switch s.kind {
        case .recorded: return .established
        case .unassessed, .unsupported, .stale: return .unresolved
        case .failed, .unavailable, .restricted: return .failed
        }
    }

    static func radius(_ k: SpatialKind) -> Double {
        switch k {
        case .account: return 46
        case .question, .gap: return 37
        case .debit, .credit, .sourceSet: return 36
        default: return 34
        }
    }

    static func origins(_ sources: [CaseMapSourceRef]) -> [OriginKey] {
        sources.map { s in
            OriginKey(type: "source", recordID: s.objectID?.uuidString ?? "", version: s.sourceVersionID?.uuidString,
                      locator: s.blockID?.uuidString)
        }
    }

    // MARK: The snapshot

    /// Build the snapshot from one displayed state. Nil when the shown set cannot form a valid snapshot (a duplicate or
    /// dangling identity): the shell then shows nothing rather than a wrong map.
    static func mapping(_ i: Input) -> MacSpatialMapping? {
        let p = i.projection, r = i.result, c = p.caseID
        var nodeOf: [SpatialID: CaseMapNodeID] = [:], linkOf: [SpatialID: String] = [:], groupOf: [SpatialID: String] = [:]
        var planar: [SpatialID: SIMD2<Double>] = [:]
        var unplaced: [SpatialID] = []
        var drafts: [SpatialNode] = []
        for nid in r.shown {
            guard let n = p.node(nid) else { continue }
            let sid = id(nid)
            nodeOf[sid] = nid
            let k = kind(n)
            var reason = [n.status.text]
            if n.review.awaitingReview || n.review == .rejected || n.review == .withdrawn { reason.append(n.review.label) }
            if let w = n.changedSourceWarning { reason.append(w) }
            if let f = r.folds[nid] { reason.append(f.label) }
            var subtitle = [n.kind.label]
            if let m = n.money { subtitle.append(m.display) }
            if let d = n.dateLabel { subtitle.append(d) }
            drafts.append(SpatialNode(id: sid, kind: k, title: n.title, subtitle: subtitle.joined(separator: " · "), state: state(n.status),
                                      origins: origins(n.sources), placement: SpatialPlacement(u: 0, v: 0, depth: 0), radius: radius(k),
                                      sourceGroup: n.sources.first?.objectID?.uuidString, currency: n.money?.currency,
                                      reason: reason.filter { !$0.isEmpty }.joined(separator: " · ")))
            if let pt = i.placements[nid]?.point { planar[sid] = SIMD2(pt.x, pt.y) } else { unplaced.append(sid) }
        }
        // Collapsed groups: one group glyph each, where 2D puts its card.
        var occupied = r.shown.compactMap { i.placements[$0]?.point }
        for g in r.collapsedGroups {
            let sid = id(group: g.id, caseID: c)
            groupOf[sid] = g.id
            drafts.append(SpatialNode(id: sid, kind: .unknown, title: g.title, subtitle: g.kind?.plural ?? "", state: .established,
                                      origins: [], placement: SpatialPlacement(u: 0, v: 0, depth: 0), radius: 38,
                                      reason: g.members.count.formatted()))
            if let pt = CaseMapLayout.groupCardPoint(g.members.compactMap { i.placements[$0]?.point }, avoiding: occupied) {
                planar[sid] = SIMD2(pt.x, pt.y); occupied.append(pt)
            } else { unplaced.append(sid) }
        }
        var links: [SpatialLink] = []
        for lid in r.links {
            guard let l = p.link(lid), nodeOf[id(l.from)] != nil, nodeOf[id(l.to)] != nil else { continue }
            let sid = id(link: lid, caseID: c)
            linkOf[sid] = lid
            var basis = l.origins.map { OriginKey(type: $0.kind.rawValue, recordID: $0.recordID, version: $0.revision) }
            basis += origins(l.sources)
            var reason = [l.status.text]
            if l.certainty != .notStated { reason.append(l.certainty.label) }
            if let v = l.validity, v.isRecorded { reason.append(v.label) }
            if l.review != .notApplicable { reason.append(l.review.label) }
            links.append(SpatialLink(id: sid, from: id(l.from), to: id(l.to), relation: l.verb ?? l.type.label, directed: l.directed,
                                     state: linkState(l.status), basis: basis, reason: reason.filter { !$0.isEmpty }.joined(separator: " · "),
                                     basisText: l.basis))
        }
        let placed = place(drafts, planar: planar, unplaced: unplaced, links: links)
        let selected: SpatialID? = i.selectedNode.map(id) ?? i.selectedLink.map { id(link: $0, caseID: c) }
        let keep = selected.flatMap { s in nodeOf[s] != nil || linkOf[s] != nil ? s : nil }
        let dependency = SpatialEvidenceRules.dependencyDigest(nodes: placed, links: links)
        guard let snap = try? SpatialSnapshot(scope: scope(i, dependency: dependency), nodes: placed, links: links, selected: keep) else {
            KalsmritikoshLog.ui.error("3D map: the shown records did not form a valid snapshot; nothing is drawn")
            return nil
        }
        return MacSpatialMapping(snapshot: snap, nodeOf: nodeOf, linkOf: linkOf, groupOf: groupOf)
    }

    /// Deterministic placement: the displayed 2D positions normalised into the home-plane rectangle; records without one
    /// placed in stable ID order to the right; depth lanes per source document; a bounded collision pass.
    static func place(_ drafts: [SpatialNode], planar: [SpatialID: SIMD2<Double>], unplaced: [SpatialID], links: [SpatialLink]) -> [SpatialNode] {
        var plane = SpatialLayout.fromPlanar(planar)
        if !unplaced.isEmpty {
            let pairs = links.map { ($0.from, $0.to) }
            let extra = SpatialLayout.radial(nodes: unplaced, links: pairs, focus: nil)
            let right = (plane.values.map(\.x).max() ?? -150) + 150
            let minX = extra.values.map(\.x).min() ?? 0
            for (k, v) in extra { plane[k] = SIMD2(v.x - minX + right, v.y) }
        }
        let radii = Dictionary(uniqueKeysWithValues: drafts.map { ($0.id, $0.radius) })
        plane = SpatialLayout.separate(plane, radii: radii)
        let depth = SpatialLayout.depthLanes(drafts)
        return drafts.map { n in
            var m = n
            let q = plane[n.id] ?? .zero
            m.placement = SpatialPlacement(u: q.x, v: q.y, depth: depth[n.id] ?? 0)
            return m
        }
    }

    /// The selected item's source that an origin key names (its version, object and block), else its first openable one.
    static func source(for key: OriginKey, selection: CaseMapWorkspaceModel.Selection, in p: CaseMapProjection) -> CaseMapSourceRef? {
        let refs: [CaseMapSourceRef]
        switch selection {
        case .node(let n): refs = p.node(n)?.sources ?? []
        case .link(let l): refs = p.link(l)?.sources ?? []
        }
        let exact = refs.first { r in
            r.objectID?.uuidString == key.recordID && r.sourceVersionID?.uuidString == key.version && r.blockID?.uuidString == key.locator
        }
        return exact ?? refs.first { $0.objectID != nil }
    }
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
            nodeState: nodeState, linkState: linkState, traceScope: traceScope, subsetScope: subsetScope,
            showMore: t("map3d.showMore", "Show more"))
    }

    static func subsetScope(_ records: Int, _ total: Int, _ links: Int, _ totalLinks: Int) -> String {
        t("map3d.subset", "Showing %1$@ of %2$@ records and %3$@ of %4$@ connections")
            .replacingOccurrences(of: "%1$@", with: records.formatted())
            .replacingOccurrences(of: "%2$@", with: total.formatted())
            .replacingOccurrences(of: "%3$@", with: links.formatted())
            .replacingOccurrences(of: "%4$@", with: totalLinks.formatted())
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

/// Settings ▸ Modules: the 3D map switch (on for the release; off removes the 2D / 3D switch and the 3D map from this Mac,
/// leaving the 2D map exactly as before).
struct Map3DSettingToggle: View {
    @AppStorage(SpatialMapFeature.enabledKey) private var enabled = SpatialMapFeature.defaultEnabled

    var body: some View {
        Toggle(isOn: $enabled) {
            VStack(alignment: .leading, spacing: 2) {
                Text(MacSpatialText.t("map3d.setting.toggle", "3D map")).font(.callout.weight(.medium))
                Text(MacSpatialText.t("map3d.setting.note.mac", "Adds a 2D / 3D switch to the case map. The 2D map stays the default view and is always available. Turn this off to remove the 3D map from this Mac."))
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.switch)
    }
}
