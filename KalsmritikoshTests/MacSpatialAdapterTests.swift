//
//  MacSpatialAdapterTests.swift
//  KalsmritikoshTests
//
//  3D kit (owner instructions 2026-12-15) §2/§3 and §7 stage 4 gate — the live Mac 3D map is built from the case map's
//  DISPLAYED state and compared with 2D: the same permitted IDs, folds, collapsed groups, links, source versions and
//  selection, for several views, with hidden, folded and excluded records, and for a recorded (history) state; relationship
//  paths, neighbours and highlights constrained to the view's records AND links (an excluded intermediary cannot make a
//  path or leak through a count); switching 2D ↔ 3D ↔ List keeps the case, source version, filters and selection;
//  the layout is deterministic and the scope token tracks case, revision and filters. No write path is exercised: the
//  adapter only reads the model and selects through it.
//

import Foundation
import simd
import Testing
@testable import Kalsmritikosh

private func spatialDefaults() -> UserDefaults {
    let name = "spatial.adapter.\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name) ?? .standard
    d.removePersistentDomain(forName: name)
    return d
}

@MainActor
private func spatialModel(_ p: CaseMapProjection, fingerprint: String? = "scope-1") -> CaseMapWorkspaceModel {
    let m = CaseMapWorkspaceModel(caseID: p.caseID, workspace: CaseWorkspaceHolder(caseID: p.caseID, defaults: spatialDefaults()))
    m.startOnOverview()
    let g = m.beginLoad()
    _ = m.apply(CaseMapLoad(caseID: p.caseID, generation: g, scopeFingerprint: fingerprint, fence: nil, projection: p,
                            placements: CaseMapLayout.placeNew(p, existing: [:]), views: [], state: .complete))
    return m
}

@MainActor
private func spatialMapping(_ m: CaseMapWorkspaceModel) throws -> MacSpatialMapping {
    let p = try #require(m.projection), r = try #require(m.result)
    return try #require(MacSpatialAdapter.mapping(MacSpatialAdapter.Input(map: m, projection: p, result: r)))
}

/// The Overview collapses evidence and statements into groups by default; open both (memory only, this view).
@MainActor
private func openGroups(_ m: CaseMapWorkspaceModel) async {
    for g in m.result?.collapsedGroups.map(\.id) ?? [] { await m.toggleCollapse(g, repository: nil, actor: "Ada") }
}

/// A small synthetic case: question ← person A —mentions→ person B —supports→ statement S; evidence E (two source
/// versions) supports S; two distinct assertions between A and B; a task T.
private struct SpatialCase {
    let c = UUID()
    let p: CaseMapProjection
    let q, a, b, s, e, t: CaseMapNode
    let v1 = UUID(), v2 = UUID(), obj = UUID(), block = UUID()

    init() {
        let c = self.c
        q = S3Synth.node(c, .caseFile, c.uuidString, .question, "Was the invoice paid twice?")
        a = S3Synth.node(c, .person, "pa", .person, "Asha")
        b = S3Synth.node(c, .person, "pb", .person, "Bala")
        s = S3Synth.node(c, .interview, "st", .statement, "Bala's statement")
        var ev = S3Synth.node(c, .document, "ev", .evidence, "Bank statement B-01")
        ev = CaseMapNode(id: ev.id, revision: "r1", kind: .evidence, title: ev.title, wording: nil, status: .recorded("Verified"),
                         review: .notApplicable,
                         sources: [CaseMapSourceRef(sourceVersionID: v1, objectID: obj, blockID: block, documentName: "b01.pdf", quote: nil),
                                   CaseMapSourceRef(sourceVersionID: v2, objectID: obj, documentName: "b01.pdf", quote: nil)],
                         author: nil, recordedAt: nil, eventDate: nil, history: [], changedSourceWarning: nil, isDocumentary: true)
        e = ev
        t = S3Synth.node(c, .task, "tk", .action, "Request page 3", workOpen: true)
        let links = [S3Synth.link(c, .mentions, a.id, b.id), S3Synth.link(c, .supports, b.id, s.id), S3Synth.link(c, .supports, e.id, s.id),
                     S3Synth.link(c, .attributedTo, a.id, q.id),
                     // A second, distinct assertion between A and B (its own origin) stays its own link.
                     CaseMapLink(id: CaseMapLink.makeID(type: .mentions, from: a.id, to: b.id, origins: [CaseMapOrigin(.journal, "second")]),
                                 caseID: c, from: a.id, to: b.id, type: .mentions, origins: [CaseMapOrigin(.journal, "second")], sources: [],
                                 assertedBy: .rule("test"), review: .unreviewed, status: .recorded("x"), basis: "A second email")]
        p = S3Synth.projection(c, [q, a, b, s, e, t], links)
    }
}

@MainActor
@Suite("3D map stage 4 — the live Mac adapter against 2D", .serialized)
struct MacSpatialAdapterTests {

    /// The 3D snapshot's records, groups and links, translated back to the 2D identities.
    static func compare(_ m: CaseMapWorkspaceModel, _ map: MacSpatialMapping, _ label: String) throws {
        let r = try #require(m.result)
        let nodes = Set(map.snapshot.nodes.compactMap { map.nodeOf[$0.id] })
        let groups = Set(map.snapshot.nodes.compactMap { map.groupOf[$0.id] })
        let links = Set(map.snapshot.links.compactMap { map.linkOf[$0.id] })
        #expect(nodes == Set(r.shown), "\(label): records")
        #expect(groups == Set(r.collapsedGroups.map(\.id)), "\(label): collapsed groups")
        #expect(links == Set(r.links), "\(label): links")
        #expect(map.snapshot.nodes.count == r.shown.count + r.collapsedGroups.count, "\(label): nothing else drawn")
        // Folded anchors say what they hold, in the 2D summary's words.
        for (anchor, f) in r.folds {
            let n = try #require(map.snapshot.node(MacSpatialAdapter.id(anchor)))
            #expect(n.reason.contains(f.label), "\(label): fold of \(anchor)")
        }
    }

    @Test("Several views: the same shown records, collapsed groups, folds and links as 2D; hidden and folded records stay out")
    func sameAsTwoD() async throws {
        let k = SpatialCase()
        let m = spatialModel(k.p)
        for view in [CaseMapViewKind.overview, .questions, .people, .evidence] {
            m.go(to: .builtIn(view))
            try Self.compare(m, try spatialMapping(m), "\(view)")
        }
        m.go(to: .builtIn(.overview))
        try Self.compare(m, try spatialMapping(m), "groups collapsed")
        await openGroups(m)
        // Hide B (this view only): B and every link touching it leave the 3D map as they leave 2D.
        await m.hide(k.b.id, repository: nil, actor: "Ada")
        let hidden = try spatialMapping(m)
        try Self.compare(m, hidden, "hidden")
        #expect(hidden.snapshot.node(MacSpatialAdapter.id(k.b.id)) == nil)
        #expect(!hidden.snapshot.links.contains { $0.from == MacSpatialAdapter.id(k.b.id) || $0.to == MacSpatialAdapter.id(k.b.id) })
        await m.showHidden(repository: nil, actor: "Ada")
        // Fold the question's branch: what it holds is counted on the anchor, never drawn.
        await m.toggleFold(k.q.id, repository: nil, actor: "Ada")
        let folded = try spatialMapping(m)
        try Self.compare(m, folded, "folded")
        #expect(!(m.result?.folds.isEmpty ?? true), "the fold took effect")
    }

    @Test("Two assertions between the same records stay two links; source versions and locators carried exactly")
    func identityAndSources() async throws {
        let k = SpatialCase()
        let m = spatialModel(k.p)
        m.go(to: .builtIn(.overview))
        await openGroups(m)
        let map = try spatialMapping(m)
        let ab = map.snapshot.links.filter { $0.from == MacSpatialAdapter.id(k.a.id) && $0.to == MacSpatialAdapter.id(k.b.id) }
        #expect(ab.count == 2 && Set(ab.map(\.id)).count == 2)
        #expect(ab.contains { $0.basisText == "A second email" })
        let e = try #require(map.snapshot.node(MacSpatialAdapter.id(k.e.id)))
        #expect(Set(e.origins.compactMap(\.version)) == Set([k.v1.uuidString, k.v2.uuidString]))
        #expect(e.origins.contains { $0.locator == k.block.uuidString && $0.recordID == k.obj.uuidString })
        // Open source resolves the exact version and block the key names, through the 2D source references.
        let key = try #require(e.origins.first { $0.version == k.v2.uuidString })
        let ref = MacSpatialAdapter.source(for: key, selection: .node(k.e.id), in: k.p)
        #expect(ref?.sourceVersionID == k.v2 && ref?.blockID == nil)
    }

    @Test("Selection round-trips through the model; 2D ↔ 3D ↔ List keeps the case, revision, filters and selection")
    func selectionAndSwitching() async throws {
        let k = SpatialCase()
        let m = spatialModel(k.p)
        m.go(to: .builtIn(.overview))
        await openGroups(m)
        let first = try spatialMapping(m)
        // A 3D pick of a link goes back through map.select(.link(…)); the inspector and list read the same selection.
        let link = try #require(first.snapshot.links.first)
        m.select(try #require(first.selection(for: link.id)))
        let linkID = try #require(first.linkOf[link.id])
        #expect(m.selection == .link(linkID))
        let node = try #require(first.snapshot.node(MacSpatialAdapter.id(k.b.id)))
        m.select(try #require(first.selection(for: node.id)))
        m.search = "Bala"
        let picked = try spatialMapping(m)
        #expect(picked.snapshot.selected == node.id)
        let scope = picked.snapshot.scope
        // List and back to the map (and the 2D / 3D switch is the drawing region only): nothing about the case changes.
        m.presentation = .list
        m.presentation = .map
        let again = try spatialMapping(m)
        #expect(again.snapshot == picked.snapshot && again.snapshot.scope == scope)
        let nodeID = try #require(picked.nodeOf[node.id])
        #expect(m.search == "Bala" && m.selection == .node(nodeID))
        // Camera motion never changes a finding: the snapshot does not depend on the camera.
        m.spatialView.apply(.orbit(dx: 400, dy: 60), viewport: SpatialViewport(width: 1036, height: 615))
        m.spatialView.focus(on: SIMD3(10, 0, 0), now: 0)
        let moved = try spatialMapping(m)
        #expect(moved.snapshot == again.snapshot)
        // A collapsed group selects nothing in the model.
        #expect(first.selection(for: MacSpatialAdapter.id(group: "group:x", caseID: k.c)) == nil)
    }

    @Test("Deterministic layout from the displayed 2D positions; the scope token tracks case, revision and filters")
    func layoutAndScope() throws {
        let k = SpatialCase()
        let m = spatialModel(k.p)
        m.go(to: .builtIn(.overview))
        let one = try spatialMapping(m), two = try spatialMapping(m)
        #expect(one.snapshot == two.snapshot)
        #expect(one.snapshot.nodes.allSatisfy { abs($0.placement.depth) <= 0.24 })
        // The arrangement follows 2D: a record further right in 2D is further right in 3D.
        let p = try #require(m.projection), r = try #require(m.result)
        let shown = r.shown.filter { m.displayPlacements[$0] != nil }
        if shown.count >= 2 {
            let sorted2D = shown.sorted { x, y in (m.displayPlacements[x]?.point.x ?? 0) < (m.displayPlacements[y]?.point.x ?? 0) }
            let first = try #require(sorted2D.first), last = try #require(sorted2D.last)
            let lo = try #require(one.snapshot.node(MacSpatialAdapter.id(first)))
            let hi = try #require(one.snapshot.node(MacSpatialAdapter.id(last)))
            #expect(lo.placement.u <= hi.placement.u)
        }
        #expect(one.snapshot.scope.caseID == p.caseID.uuidString && one.snapshot.scope.revision == "live:scope-1")
        m.search = "Asha"
        let searched = try spatialMapping(m)
        #expect(searched.snapshot.scope.filterGeneration != one.snapshot.scope.filterGeneration)
        let other = spatialModel(k.p, fingerprint: "scope-2")
        other.go(to: .builtIn(.overview))
        let otherMap = try spatialMapping(other)
        #expect(otherMap.snapshot.scope.permissionEpoch != one.snapshot.scope.permissionEpoch)
    }

    @Test("Paths, neighbours and highlights use only the view's records AND links: an excluded intermediary makes no path and no count")
    func pathScope() async throws {
        let k = SpatialCase()
        let m = spatialModel(k.p)
        m.go(to: .builtIn(.overview))
        await openGroups(m)
        let whole = try #require(m.result)
        let full = CaseMapPathScope(whole)
        guard case .success(let before) = CaseMapPathSearch.run(CaseMapPathQuery(from: k.a.id, to: k.s.id), in: k.p, scope: full) else {
            Issue.record("not run"); return
        }
        #expect(before.paths.contains { $0.nodes == [k.a.id, k.b.id, k.s.id] })
        // Hide the intermediary B: no path, and nothing about B is reached, examined or counted.
        await m.hide(k.b.id, repository: nil, actor: "Ada")
        let scope = CaseMapPathScope(try #require(m.result))
        guard case .success(let after) = CaseMapPathSearch.run(CaseMapPathQuery(from: k.a.id, to: k.s.id), in: k.p, scope: scope) else {
            Issue.record("not run"); return
        }
        #expect(after.paths.isEmpty)
        let viaB = Set(k.p.links(of: k.b.id).map(\.id))
        // Reached: A and the question only (through the in-view A → question link); examined: that one link.
        #expect(after.recordsReached == 2, "B is never reached")
        #expect(after.linksExamined == 1, "no link to or from B is examined or counted")
        guard case .success(let unscoped) = CaseMapPathSearch.run(CaseMapPathQuery(from: k.a.id, to: k.s.id), in: k.p) else {
            Issue.record("not run"); return
        }
        #expect(after.linksExamined < unscoped.linksExamined && !viaB.isEmpty)
        // A hidden end is not in the view: nothing is searched.
        if case .failure(.notInMap) = CaseMapPathSearch.run(CaseMapPathQuery(from: k.a.id, to: k.b.id), in: k.p, scope: scope) {} else {
            Issue.record("a hidden end record must not be searched")
        }
        #expect(!scope.neighbours(of: k.a.id, in: k.p).contains(k.b.id))
        #expect(scope.highlighted(for: k.a.id, in: k.p).isDisjoint(with: viaB))
        #expect(scope.neighbours(of: k.b.id, in: k.p).isEmpty && scope.highlighted(for: k.b.id, in: k.p).isEmpty)
        // The 3D snapshot's own neighbourhood agrees with the scope's.
        let snap = try spatialMapping(m).snapshot
        let n3 = SpatialNavigation.neighbourhood(of: MacSpatialAdapter.id(k.a.id), in: snap)
        let n2 = Set(scope.neighbours(of: k.a.id, in: k.p).map(MacSpatialAdapter.id)).union([MacSpatialAdapter.id(k.a.id)])
        #expect(n3 == n2)
    }

    @Test("A recorded state is drawn from its own revision, never from the live case; Return to current shows the live case")
    func historyRevision() async throws {
        let rig = try await CaseMapRig.make()
        let f = rig.f
        let service = CaseMapService(sources: caseMapSources(f))
        let history = CaseHistoryService(database: f.db, map: service)
        let cp = try await history.record(caseID: f.caseID, kind: .manual, actor: "Ada")
        // After the recorded state: a new person in the live case.
        let later = try await f.file.addPerson(caseID: f.caseID, name: "Later Person", role: .witness, entityID: nil, contact: nil, notes: nil, actor: "Ada")
        let model = CaseMapWorkspaceModel(caseID: f.caseID, workspace: CaseWorkspaceHolder(caseID: f.caseID, defaults: spatialDefaults()))
        model.startOnOverview()
        await model.refresh(service)
        let live = try spatialMapping(model)
        let laterID = MacSpatialAdapter.id(rig.node(.person, later))
        #expect(live.snapshot.node(laterID) != nil && live.snapshot.scope.revision.hasPrefix("live:"))
        model.openHistory(try await history.open(id: cp.id, caseID: f.caseID))
        let past = try spatialMapping(model)
        try Self.compare(model, past, "history")
        #expect(past.snapshot.node(laterID) == nil, "the recorded state does not hold the later record")
        #expect(past.snapshot.scope.revision == "history:\(cp.id)")
        let pastResult = try #require(model.result)
        #expect(Set(past.nodeOf.values) == Set(pastResult.shown))
        model.returnToCurrent()
        let current = try spatialMapping(model)
        #expect(current.snapshot.node(laterID) != nil)
    }

    // MARK: Stage 6 — the shared rules on the Mac map

    @Test("Mac money records through the shared direction rule: a refund is a credit, a payment a debit, an invoice a document; a refund linked to an invoice draws no reversal or settlement link")
    func moneyByTheSharedRule() async throws {
        let f = try await CaseFileTests.fixture(title: "3D money")
        let x = try await f.file.addMoneyAccount(caseID: f.caseID, identifier: "7718", actor: "Ada")
        let y = try await f.file.addMoneyAccount(caseID: f.caseID, identifier: "2001", actor: "Ada")
        func input(_ kind: CaseMoneyKind, _ amount: String, _ ref: String, settles: UUID?) -> CaseMoneyRecordInput {
            var i = CaseMoneyRecordInput(kind: kind, amountText: amount)
            i.date = "2026-03-12"; i.reference = ref; i.payerAccountID = kind == .refund ? y : x; i.payeeAccountID = kind == .refund ? x : y
            i.settlesRecordID = settles
            return i
        }
        let invoice = try await f.file.recordMoney(caseID: f.caseID, input(.invoice, "INR 10,000", "INV-2041", settles: nil), actor: "Ada")
        let payment = try await f.file.recordMoney(caseID: f.caseID, input(.payment, "INR 10,000", "P-42", settles: invoice), actor: "Ada")
        let refund = try await f.file.recordMoney(caseID: f.caseID, input(.refund, "INR 10,000", "R-19", settles: invoice), actor: "Ada")
        let model = CaseMapWorkspaceModel(caseID: f.caseID, workspace: CaseWorkspaceHolder(caseID: f.caseID, defaults: spatialDefaults()))
        model.startOnOverview()
        await model.refresh(CaseMapService(sources: caseMapSources(f)))
        await openGroups(model)
        let m = try spatialMapping(model)
        func kind(_ id: UUID) -> SpatialKind? {
            m.snapshot.node(MacSpatialAdapter.id(CaseMapNodeID(caseID: f.caseID, kind: .moneyRecord, recordID: id.uuidString)))?.kind
        }
        let shown = m.snapshot.nodes.filter { $0.id.rawValue.contains(CaseMapRecordKind.moneyRecord.rawValue) }
        #expect(!shown.isEmpty, "the money records are on the map")
        #expect(kind(refund) == .credit && kind(payment) == .debit && kind(invoice) == .document)
        // Nothing asserts that the refund reverses or settles anything: no link joins the two money records.
        let ids = Set([payment, refund, invoice].map { MacSpatialAdapter.id(CaseMapNodeID(caseID: f.caseID, kind: .moneyRecord, recordID: $0.uuidString)) })
        #expect(!m.snapshot.links.contains { ids.contains($0.from) && ids.contains($0.to) })
    }

    @Test("A changed basis (a record's status) with the same shown IDs changes the scope token: the scene, labels and picks are rebuilt")
    func dependencyInvalidates() async throws {
        let c = UUID()
        let a = S3Synth.node(c, .person, "pa", .person, "Asha")
        let b = S3Synth.node(c, .person, "pb", .person, "Bala")
        let stale = S3Synth.node(c, .person, "pb", .person, "Bala", status: CaseMapStatus(.stale, "Source changed"))
        let l = S3Synth.link(c, .mentions, a.id, b.id)
        let one = try spatialMapping(spatialModel(S3Synth.projection(c, [a, b], [l])))
        let two = try spatialMapping(spatialModel(S3Synth.projection(c, [a, stale], [l])))
        #expect(Set(one.snapshot.nodes.map(\.id)) == Set(two.snapshot.nodes.map(\.id)))
        #expect(one.snapshot.scope.filterGeneration != two.snapshot.scope.filterGeneration)
        #expect(SpatialScopeChange.of(one.snapshot.scope, two.snapshot.scope) == .rebuild)
    }

    // MARK: Review 2026-12-18 §1.3 — typed record hints and Open source on the Mac

    /// INV-2041 as the Mac's money ledger records it: the statement document (versions 2 and 3 of one file), P-42 debited
    /// from page 2's passage, R-19 credited from page 3's — each money record with its own version and block.
    struct MoneyCase {
        let c = UUID()
        let obj = UUID(), v2 = UUID(), v3 = UUID(), b2 = UUID(), b3 = UUID()
        let doc: CaseMapNode
        let p42Source: CaseMapSourceRef, r19Source: CaseMapSourceRef

        init() {
            let c = self.c
            p42Source = CaseMapSourceRef(sourceVersionID: v2, objectID: obj, blockID: b2, documentName: "Bank statement B-01.pdf",
                                         quote: "2026-03-12 Account 7718 Debit INR 10,000 P-42 INV-2041 Posted")
            r19Source = CaseMapSourceRef(sourceVersionID: v3, objectID: obj, blockID: b3, documentName: "Bank statement B-01.pdf",
                                         quote: "2026-03-13 Account 7718 Credit INR 10,000 R-19 Reverses P-42 INV-2041")
            // Named like a bank statement; nothing in the projection types it as one.
            doc = CaseMapNode(id: CaseMapNodeID(caseID: c, kind: .document, recordID: "b01"), revision: v3.uuidString.lowercased(), kind: .evidence,
                              title: "Bank statement B-01.pdf", wording: nil, status: .recorded("In the case"), review: .notApplicable,
                              sources: [CaseMapSourceRef(sourceVersionID: v3, objectID: obj, documentName: "Bank statement B-01.pdf", quote: nil),
                                        CaseMapSourceRef(sourceVersionID: v2, objectID: obj, documentName: "Bank statement B-01.pdf", quote: nil)],
                              author: nil, recordedAt: nil, eventDate: nil, history: [], changedSourceWarning: nil, isDocumentary: false)
        }

        func money(_ rid: String, _ kind: FAKind, _ source: CaseMapSourceRef, status: CaseMapStatus = .recorded("Recorded movement")) -> CaseMapNode {
            var n = CaseMapNode(id: CaseMapNodeID(caseID: c, kind: .moneyRecord, recordID: rid), revision: nil, kind: .money,
                                title: "INR 10,000 — \(rid)", wording: nil, status: status, review: .notApplicable, sources: [source],
                                author: .investigator("Ada"), recordedAt: nil, eventDate: nil, history: [], changedSourceWarning: nil,
                                isDocumentary: false)
            n.money = CaseMapMoney(amount: 10_000, currency: "INR", kind: kind)
            return n
        }

        /// The model's 3D mapping of these money records (each recorded from the statement document), groups opened.
        @MainActor func mapping(_ records: [CaseMapNode]) async throws -> (CaseMapWorkspaceModel, MacSpatialMapping) {
            let links = records.map { S3Synth.link(c, .derivedFrom, $0.id, doc.id) }
            let m = spatialModel(S3Synth.projection(c, [doc] + records, links))
            m.go(to: .builtIn(.overview))
            await openGroups(m)
            return (m, try spatialMapping(m))
        }
    }

    @Test("Mac typed hints are conservative: no credit wears the reversal model — the projection names no original transaction, so the settlement rule finds no full reversal; a refund the same")
    func noReversalWithoutTheRule() async throws {
        let k = MoneyCase()
        let p42 = k.money("p42", .payment, k.p42Source), r19 = k.money("r19", .reversal, k.r19Source), refund = k.money("rf1", .refund, k.r19Source)
        let (_, map) = try await k.mapping([p42, r19, refund])
        let debit = try #require(map.snapshot.node(MacSpatialAdapter.id(p42.id)))
        #expect(debit.kind == .debit && debit.state == .established && SpatialStudioAsset.of(debit) == .debitINR)
        for credit in [r19, refund] {
            let n = try #require(map.snapshot.node(MacSpatialAdapter.id(credit.id)))
            #expect(n.kind == .credit && n.state == .established)
            #expect(n.detail == nil && SpatialStudioAsset.of(n) == nil, "\(credit.id.recordID): its own glyph, never a model from the amount")
            #expect(!SpatialStudioAsset.needsCaution(n))
        }
        // The shared rule agrees: a reversal recorded without its explicit original is unresolved, a refund unlinked.
        let obs = [CaseLedgerObservation(id: "p42", account: "7718", transactionID: "P-42", day: "2026-03-12", kind: .payment, amount: 10_000, currency: "INR"),
                   CaseLedgerObservation(id: "r19", account: "7718", transactionID: "R-19", day: "2026-03-13", kind: .reversal, amount: 10_000, currency: "INR")]
        let r = try #require(CaseSettlementRule.resolve(obs, statementComplete: true).credit("r19"))
        #expect(r.state == .unresolved && r.reason == .noExplicitOriginal && SpatialEvidenceRules.creditLink(r) == nil)
        // Nothing joins the credit to the debit on the map.
        #expect(!map.snapshot.links.contains { $0.from == MacSpatialAdapter.id(r19.id) && $0.to == MacSpatialAdapter.id(p42.id) })
    }

    @Test("Mac: a money record whose source changed or is missing wears no model and carries the caution marker; its reason stays in the words")
    func changedOrMissingSourceCaution() async throws {
        let k = MoneyCase()
        let replaced = k.money("r19", .reversal, k.r19Source, status: CaseMapStatus(.stale, "Replaced by an amendment — kept, not counted"))
        let gone = k.money("p42", .payment, k.p42Source, status: CaseMapStatus(.unavailable, "Page 3 is not in the case"))
        let (_, map) = try await k.mapping([replaced, gone])
        let held = try #require(map.snapshot.node(MacSpatialAdapter.id(replaced.id)))
        #expect(held.kind == .credit && held.state == .held && held.detail == nil && SpatialStudioAsset.of(held) == nil)
        #expect(SpatialStudioAsset.needsCaution(held) && held.reason.contains("Replaced by an amendment"))
        let missing = try #require(map.snapshot.node(MacSpatialAdapter.id(gone.id)))
        #expect(missing.kind == .debit && missing.state == .missing && SpatialStudioAsset.of(missing) == nil, "no rupee coins without a current source")
        #expect(SpatialStudioAsset.needsCaution(missing) && missing.reason.contains("Page 3 is not in the case"))
    }

    @Test("Mac: no statement page or statement set is typed from a file name — a document named 'Bank statement' and an interview statement keep their glyphs")
    func noStatementTypingFromNames() async throws {
        let k = MoneyCase()
        let interview = S3Synth.node(k.c, .interview, "st", .statement, "Statement of the bank's branch manager")
        let (_, map) = try await k.mapping([k.money("p42", .payment, k.p42Source)])
        let doc = try #require(map.snapshot.node(MacSpatialAdapter.id(k.doc.id)))
        #expect(doc.kind == .document && doc.detail == nil && SpatialStudioAsset.of(doc) == nil)
        #expect(!map.snapshot.nodes.contains { $0.detail == .statementPage || $0.detail == .statementSet || $0.kind == .sourceSet })
        let m2 = spatialModel(S3Synth.projection(k.c, [k.doc, interview], [S3Synth.link(k.c, .mentions, interview.id, k.doc.id)]))
        m2.go(to: .builtIn(.overview))
        await openGroups(m2)
        let st = try #require(try spatialMapping(m2).snapshot.node(MacSpatialAdapter.id(interview.id)))
        #expect(st.kind == .evidencePart && st.detail == nil && SpatialStudioAsset.of(st) == nil)
    }

    @Test("Mac Open source from the 3D map: P-42 opens page 2's passage at its version, R-19 page 3's — through the model's selection; another record's key never opens that record's source")
    func openSourceLandsOnTheRecordsOwnSource() async throws {
        let k = MoneyCase()
        let p42 = k.money("p42", .payment, k.p42Source), r19 = k.money("r19", .reversal, k.r19Source)
        let (m, map) = try await k.mapping([p42, r19])
        let p = try #require(m.projection)
        var keys: [String: OriginKey] = [:]
        for (record, expected) in [(p42, k.p42Source), (r19, k.r19Source)] {
            let sid = MacSpatialAdapter.id(record.id)
            let n = try #require(map.snapshot.node(sid))
            let key = try #require(n.origins.first)
            #expect(key.recordID == k.obj.uuidString && key.version == expected.sourceVersionID?.uuidString && key.locator == expected.blockID?.uuidString)
            keys[record.id.recordID] = key
            // The pick selects through the model (the 2D map's path); Open source then resolves against that selection.
            m.select(try #require(map.selection(for: sid)))
            let sel = try #require(m.selection)
            #expect(sel == .node(record.id))
            let ref = try #require(MacSpatialAdapter.source(for: key, selection: sel, in: p))
            #expect(ref == expected, "\(record.id.recordID) opens its own version and passage")
        }
        // A stale key (P-42's) while R-19 is selected opens R-19's own source, never P-42's.
        let crossed = MacSpatialAdapter.source(for: try #require(keys["p42"]), selection: .node(r19.id), in: p)
        #expect(crossed == k.r19Source)
    }
}

