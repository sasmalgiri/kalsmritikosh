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
    @Environment(AppState.self) private var appState
    let map: CaseMapWorkspaceModel
    let projection: CaseMapProjection
    let result: CaseMapViewResult
    let repository: CaseMapRepository?
    let actor: String
    /// The workspace's existing source navigation (the cited version, never a newer one).
    let openSource: (CaseMapSourceRef) -> Void
    /// Reads the case again after a note, a dispute or a revised line (the workspace's own reload).
    let reload: () async -> Void
    /// Owner 2026-12-17: drawn in its own full-screen window (no 2D / 3D switch there; Esc leaves).
    var fullScreen = false
    let canvas: Canvas
    @State private var edit: MacSpatialEdit?

    init(map: CaseMapWorkspaceModel, projection: CaseMapProjection, result: CaseMapViewResult, repository: CaseMapRepository?,
         actor: String, openSource: @escaping (CaseMapSourceRef) -> Void, reload: @escaping () async -> Void,
         fullScreen: Bool = false, @ViewBuilder canvas: () -> Canvas) {
        self.map = map; self.projection = projection; self.result = result; self.repository = repository; self.actor = actor
        self.openSource = openSource; self.reload = reload; self.fullScreen = fullScreen
        self.canvas = canvas()
    }

    var body: some View {
        VStack(spacing: 0) {
            if !fullScreen {
                HStack {
                    Picker(String(localized: "Map drawing", bundle: L10n.bundle, comment: "3D map: label of the 2D / 3D Orbit switch"),
                           selection: $mode) {
                        Text(String(localized: "2D", bundle: L10n.bundle, comment: "3D map: the flat map drawing")).tag(SpatialMapFeature.Mode.flat.rawValue)
                        Text(String(localized: "3D Orbit", bundle: L10n.bundle, comment: "3D map: the perspective map drawing you can orbit"))
                            .tag(SpatialMapFeature.Mode.orbit.rawValue)
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 180)
                    Spacer()
                    if mode == SpatialMapFeature.Mode.orbit.rawValue {
                        Button { openFullScreen() } label: {
                            Label(MacSpatialText.t("map3d.fullScreen", "Full screen"), systemImage: "arrow.up.left.and.arrow.down.right")
                        }
                        .help(MacSpatialText.t("map3d.fullScreen.help", "Open the 3D map in its own full-screen window (Esc to leave)"))
                        .accessibilityIdentifier("map3d.fullScreen")
                        .disabled(map.spatialFullScreen)
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 4)
            }
            if fullScreen || mode == SpatialMapFeature.Mode.orbit.rawValue {
                if map.spatialFullScreen && !fullScreen {
                    // The 3D map is in its own window: one live stage at a time; this pane offers the way back.
                    VStack(spacing: 10) {
                        Text(MacSpatialText.t("map3d.fullScreen.elsewhere", "The 3D map is open in full screen.")).foregroundStyle(.secondary)
                        Button(MacSpatialText.t("map3d.fullScreen.exit", "Exit full screen")) { MacSpatialFullScreen.close(map) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    orbit
                }
            } else {
                canvas
            }
        }
        .sheet(item: $edit) { e in
            MacSpatialEditSheet(edit: e, save: { text in await save(e, text) }, cancel: { edit = nil })
        }
    }

    @ViewBuilder private var orbit: some View {
        // One model update: projection, result, placements and selection are read together, here, in this pass.
        let mapping = MacSpatialAdapter.mapping(MacSpatialAdapter.Input(map: map, projection: projection, result: result))
        let state = Binding(get: { map.spatialView }, set: { map.spatialView = $0 })
        let arranging = MacSpatialMenu.readOnlyReason(map: map, projection: projection) == nil
        SpatialMapView(strings: Self.strings, snapshot: mapping?.snapshot, state: state,
                       menuItems: { id in mapping.map { MacSpatialMenu.items(for: id, mapping: $0, map: map, projection: projection) } ?? [] },
                       arranging: arranging, fullWindow: fullScreen,
                       // The case window's details column shows the selection; the full-screen window has none.
                       hostShowsSelection: !fullScreen,
                       onIntent: { intent in handle(intent, mapping) }) { canvas }
            .onChange(of: mapping?.snapshot.scope, initial: true) { _, _ in
                // Live data: the camera's pan and zoom limits come from the shown scene's own bounds.
                if let m = mapping { map.spatialView.bounds = .scene(radius: SpatialLayout.sceneRadius(m.snapshot.nodes, spread: 1)) }
            }
    }

    /// Picks and actions go back through the model's own entry points (the 2D map's audited paths).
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
        case .move(let id, let placement):
            guard let nid = mapping.nodeOf[id], let point = MacSpatialAdapter.planarPoint(placement, mapping: mapping) else { return }
            Task { await map.move(nid, to: point, repository: repository) }
        case .link(let from, let to):
            guard let a = mapping.nodeOf[from], let b = mapping.nodeOf[to] else { return }
            if !map.startLinkFrom3D(from: a, to: b) {
                map.notice = MacSpatialText.t("map3d.edit.linkRefused", "A line cannot be drawn between these two items here.")
            }
        case .menu(let id, let item):
            menu(item, id, mapping)
        }
    }

    private func menu(_ item: String, _ id: SpatialID, _ mapping: MacSpatialMapping) {
        let title = mapping.snapshot.node(id)?.title ?? mapping.snapshot.link(id)?.relation ?? ""
        if let nid = mapping.nodeOf[id] {
            switch item {
            case MacSpatialMenu.pin: Task { await map.togglePin(nid, repository: repository) }
            case MacSpatialMenu.hide: Task { await map.hide(nid, repository: repository, actor: actor) }
            case MacSpatialMenu.note: edit = MacSpatialEdit(kind: .note(nid), title: title)
            case MacSpatialMenu.dispute: edit = MacSpatialEdit(kind: .disputeRecord(nid), title: title)
            case MacSpatialMenu.link: map.startLinkFromCommand(nid)
            default: break
            }
        } else if let lid = mapping.linkOf[id], item == MacSpatialMenu.dispute {
            edit = MacSpatialEdit(kind: .disputeLine(lid), title: title)
        }
    }

    /// Writes the note, the dispute note or the revised line; nil on success, else what went wrong (shown in the sheet).
    private func save(_ e: MacSpatialEdit, _ text: String) async -> String? {
        let caseID = projection.caseID
        do {
            switch e.kind {
            case .note(let nid), .disputeRecord(let nid):
                guard let file = appState.caseFiles?.file else {
                    return String(localized: "The library isn't open yet.", bundle: L10n.bundle)
                }
                var disputed = false
                if case .disputeRecord = e.kind { disputed = true }
                _ = try await file.addJournal(caseID: caseID, kind: .note, text: text, eventDate: nil,
                                              evidenceRef: CaseEvidenceReference.mapRecord(nid.key, disputed: disputed), actor: actor)
            case .disputeLine(let lid):
                guard let repository, let l = projection.link(lid), let o = l.origins.first, o.kind == .investigatorLink,
                      let old = UUID(uuidString: o.recordID) else {
                    return MacSpatialText.t("map3d.edit.disputeOwnOnly", "Only a line drawn by hand can be marked doubtful; add a note to a record instead")
                }
                let revision = try await repository.reviseLink(caseID: caseID, id: old, type: l.type, rationale: l.basis, certainty: .doubtful,
                                                               validity: l.validity, reason: text, actor: actor)
                map.noteLinkRevised(revision)
            }
        } catch {
            KalsmritikoshLog.ui.error("3D map edit failed: \(String(describing: error), privacy: .public)")
            return error.localizedDescription
        }
        edit = nil
        await reload()
        return nil
    }

    private func openFullScreen() {
        let map = map, repository = repository, actor = actor, openSource = openSource, reload = reload, appState = appState
        MacSpatialFullScreen.show(map: map, title: projection.title) {
            MacSpatialFullScreenContent(map: map, repository: repository, actor: actor, openSource: openSource, reload: reload)
                .environment(appState)
        }
    }

    static var strings: SpatialMapStrings { MacSpatialText.strings }
}

/// The full-screen window's content: the live projection and view result of the same case map, Exit, and the link editor
/// (the main window does not present it while this window is open).
struct MacSpatialFullScreenContent: View {
    let map: CaseMapWorkspaceModel
    let repository: CaseMapRepository?
    let actor: String
    let openSource: (CaseMapSourceRef) -> Void
    let reload: () async -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(map.projection?.title ?? "").font(.headline).lineLimit(1)
                Spacer()
                Button { MacSpatialFullScreen.close(map) } label: {
                    Label(MacSpatialText.t("map3d.fullScreen.exit", "Exit full screen"), systemImage: "arrow.down.right.and.arrow.up.left")
                }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("map3d.fullScreen.exit")
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.bar)
            Divider()
            if let p = map.projection, let r = map.result {
                MacSpatialMapRegion(map: map, projection: p, result: r, repository: repository, actor: actor,
                                    openSource: openSource, reload: reload, fullScreen: true) {
                    Text(MacSpatialText.t("map3d.fullScreen.no3D", "The 3D map could not start here; use the case window's 2D map."))
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let n = map.notice {
                Text(n).font(.caption).foregroundStyle(.secondary).padding(6)
            }
        }
        .sheet(item: Binding(get: { map.linkEditor }, set: { map.linkEditor = $0 })) { request in
            if let p = map.projection {
                CaseMapLinkEditor(projection: p, caseID: p.caseID, request: request) { draft in
                    let mode = request.mode
                    Task {
                        await map.saveFromEditor(draft, mode: mode, repository: repository, actor: actor)
                        await reload()
                    }
                } cancel: { map.linkEditor = nil }
            }
        }
    }
}

/// The snapshot and its reverse lookup for one displayed state of the Mac map.
struct MacSpatialMapping: Sendable {
    let snapshot: SpatialSnapshot
    let nodeOf: [SpatialID: CaseMapNodeID]
    let linkOf: [SpatialID: String]
    let groupOf: [SpatialID: String]
    /// How the 2D positions were fitted into the home plane (its inverse places a record carried in 3D back in 2D).
    var fit: SpatialLayout.PlanarFit? = nil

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
        let disputed = disputedRecords(p)
        for nid in r.shown {
            guard let n = p.node(nid) else { continue }
            let sid = id(nid)
            nodeOf[sid] = nid
            let k = kind(n)
            var reason = [n.status.text]
            if disputed.contains(nid) { reason.insert(MacSpatialText.t("map3d.disputed", "Disputed"), at: 0) }
            if n.review.awaitingReview || n.review == .rejected || n.review == .withdrawn { reason.append(n.review.label) }
            if let w = n.changedSourceWarning { reason.append(w) }
            if let f = r.folds[nid] { reason.append(f.label) }
            var subtitle = [n.kind.label]
            if let m = n.money { subtitle.append(m.display) }
            if let d = n.dateLabel { subtitle.append(d) }
            // No typed `detail` (review 2026-12-18 §1.3): the projection records no credit's explicit original transaction
            // (`settlesRecordID` names an invoice or claim, never a returned payment), so CaseSettlementRule cannot find a
            // full reversal here; and it types no document as a bank statement or a page (a recorded statement's source
            // version stays in the money ledger, a document is one whole-file record). A reversal or a statement therefore
            // keeps its own glyph — never a model guessed from an amount, a name or a file name.
            drafts.append(SpatialNode(id: sid, kind: k, title: n.title, subtitle: subtitle.joined(separator: " · "), state: state(n.status),
                                      origins: origins(n.sources), placement: SpatialPlacement(u: 0, v: 0, depth: 0), radius: radius(k),
                                      sourceGroup: n.sources.first?.objectID?.uuidString, currency: n.money?.currency,
                                      reason: reason.filter { !$0.isEmpty }.joined(separator: " · "), disputed: disputed.contains(nid)))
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
        let fit = SpatialLayout.planarFit(planar)
        let selected: SpatialID? = i.selectedNode.map(id) ?? i.selectedLink.map { id(link: $0, caseID: c) }
        let keep = selected.flatMap { s in nodeOf[s] != nil || linkOf[s] != nil ? s : nil }
        let dependency = SpatialEvidenceRules.dependencyDigest(nodes: placed, links: links)
        guard let snap = try? SpatialSnapshot(scope: scope(i, dependency: dependency), nodes: placed, links: links, selected: keep) else {
            KalsmritikoshLog.ui.error("3D map: the shown records did not form a valid snapshot; nothing is drawn")
            return nil
        }
        return MacSpatialMapping(snapshot: snap, nodeOf: nodeOf, linkOf: linkOf, groupOf: groupOf, fit: fit)
    }

    /// Records a case note marks as disputed (owner 2026-12-17): the target of a "challenges" line from a note.
    static func disputedRecords(_ p: CaseMapProjection) -> Set<CaseMapNodeID> {
        Set(p.links.filter { $0.type == .challenges && $0.from.kind == .journal && p.node($0.from)?.kind == .note }.map(\.to))
    }

    /// A placement carried in 3D as the 2D position it means (the inverse of the fit the 3D map was drawn from), rounded
    /// like a 2D drag. Nil when nothing was fitted.
    static func planarPoint(_ placement: SpatialPlacement, mapping: MacSpatialMapping) -> CaseMapPoint? {
        guard let fit = mapping.fit else { return nil }
        let q = fit.planar(u: placement.u, v: placement.v)
        guard q.x.isFinite, q.y.isFinite else { return nil }
        return CaseMapPoint(x: q.x.rounded(), y: q.y.rounded())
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
        var s = SpatialMapStrings(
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
            showMore: t("map3d.showMore", "Show more"),
            // Case map UI 2026-12-20: the command strip's popover (depth, labels, high detail, rotation, how-to).
            viewMenu: t("map3d.viewMenu", "View options"))
        s.arrange = SpatialArrangeStrings(
            menu: t("map3d.menu", "Actions"), moveHere: t("map3d.moveHere", "Move here"),
            linkTo: { t("map3d.linkTo", "Link to %@").replacingOccurrences(of: "%@", with: $0) },
            hint: t("map3d.hint.arrange", "Right-click or hold a record for its menu · hold and drag to move it · drop it on another to link"),
            close: t("map3d.close", "Close"))
        s.highDetail = t("map3d.highDetail", "High detail")
        s.viewMenu = t("map3d.viewMenu", "View options")
        s.highDetailHelp = t("map3d.highDetail.help", "Detailed models for accounts, rupee debits, statement pages, references and supported reversals, with a caution marker beside missing, held or disputed records")
        return s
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
    @AppStorage(SpatialMapFeature.enhancedKey) private var enhanced = SpatialMapFeature.defaultEnhanced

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
        if enabled {
            Toggle(isOn: $enhanced) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(MacSpatialText.t("map3d.setting.enhanced", "High-detail 3D models")).font(.callout.weight(.medium))
                    Text(MacSpatialText.t("map3d.setting.enhanced.note", "Draws accounts, rupee debits, statement pages, references and supported reversals as detailed models, with a caution marker beside missing, held or disputed records. Off by default until it has been measured on every supported device."))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
        }
    }
}
