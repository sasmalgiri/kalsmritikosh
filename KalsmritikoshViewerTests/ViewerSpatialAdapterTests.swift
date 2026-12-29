//
//  ViewerSpatialAdapterTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  3D kit (owner instructions 2026-12-15) §2 KalsmritikoshViewer rows, §3 step 1, §5 iPad/iPhone, §7 stage 5 gate — the
//  live mobile map from the AUTHORISED board on the phone's real encrypted case store:
//    • typed board links at their creation sites (finding → evidence via citation, conflict → evidence via account,
//      enquiry → conflict, request → enquiry, request → evidence via received item, chronology → evidence via citation)
//      with relation, direction, basis, source version and status; two citations of one passage pair stay two links;
//      stable compound IDs; what is missing only with a basis (an outstanding request item);
//    • restricted evidence (the 2fc51349 rules) never appears — not as a record, a link end, a row, an ID, a count or a
//      restored selection — while a person allowed to open it sees it;
//    • role changes: losing the role makes the map unavailable; another role is another permission epoch; review actions
//      only for review/work roles; every action is a CaseDeepLink the store resolves with the role at that moment;
//    • unsupported record types become a neutral solid with their label; a link to a record not on the board is dropped;
//    • phone and iPad size classes at model level (inspector vs bottom panel; selection kept across widths).
//  Synthetic text only.
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Viewer's own tests; not run in the app's iOS test bundle
import Foundation
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("3D map on the iPhone and iPad — the adapter from the authorised board", .serialized)
struct ViewerSpatialAdapterTests {

    /// Every identifier and word a snapshot carries (to prove something is absent from all of it).
    static func everything(_ s: SpatialSnapshot) -> String {
        var out: [String] = []
        for n in s.nodes {
            out += [n.id.rawValue, n.title, n.subtitle, n.reason, n.sourceGroup ?? "", n.parent?.rawValue ?? ""]
            out += n.origins.flatMap { [$0.recordID, $0.version ?? "", $0.locator ?? ""] }
        }
        for l in s.links {
            out += [l.id.rawValue, l.from.rawValue, l.to.rawValue, l.relation, l.reason, l.basisText]
            out += l.basis.flatMap { [$0.recordID, $0.version ?? "", $0.locator ?? ""] }
        }
        return out.joined(separator: "\n").uppercased()
    }

    static func hr(_ f: PilotFixture) async throws -> StandaloneCase {
        try await f.openCase("Complaint about the shift manager", .compliance, country: "GB", assignment: "compliance.complaintInvestigation",
                             jurisdiction: nil, recipients: ["Head of People"])
    }

    @Test("Typed board links at their creation sites, with basis, version and status; two citations stay two links; stable IDs; a gap only with a basis; actions resolve as deep links")
    func typedLinks() async throws {
        let f = try await PilotFixture.make("map3d-typed"); defer { f.cleanUp() }
        let s = f.store
        let c = try await Self.hr(f)
        let a = try await f.source("Statement of A", ["A says the manager shouted at 9.", "A says nobody else was there."], in: c.id)
        let b = try await f.source("Statement of B", ["B says the manager was calm all morning."], in: c.id)
        let shouted = try await f.cite("shouted at 9", in: c.id), alone = try await f.cite("nobody else", in: c.id)
        let calm = try await f.cite("calm all morning", .contradicts, in: c.id)
        let finding = try #require(await s.draftFinding(question: "Did the manager shout?", text: "A says so; B disagrees.", limits: "Two accounts.",
                                                        citing: [shouted, alone, calm], in: c.id, as: f.worker).value)
        let conflict = try #require(await s.openConflict("Shouting or calm?", accountA: shouted.passageID, accountB: calm.passageID, in: c.id, as: f.worker).value)
        let enquiry = try #require(await s.assignEnquiry("Ask the floor supervisor", owner: "Joe", dueAt: nil, conflict: conflict, in: c.id, as: f.worker).value)
        let request = try #require(await s.createRequest("Rota for the morning", items: ["Rota", "CCTV log"], recipient: "Floor office", owner: "Joe",
                                                         dueAt: nil, enquiryID: enquiry, in: c.id, as: f.worker).value)
        let rota = try await f.source("Rota 6 March", ["Rota: A and B on the floor from 8."], in: c.id)
        _ = await s.recordRequestItemReceived(request.id, item: request.items[0].id, evidence: rota.id, as: f.worker)
        let entry = try #require(await s.addChronology("2026-03-06", "A's account of 9:00", citing: [shouted], to: c.id, as: f.worker).value)

        let m = try #require(await s.spatialMap(c.id, as: f.owner, focus: finding).value)
        let snap = m.snapshot
        func n(_ kind: CaseLinkKind, _ id: UUID) -> SpatialID { ViewerSpatialAdapter.nodeID(c.id, kind.rawValue, id) }
        func links(_ rel: String, from: UUID) -> [SpatialLink] { snap.links.filter { $0.id.rawValue.contains("link." + rel) && $0.from.rawValue.contains(from.uuidString) } }
        // finding → evidence via citation: two citations of A are two links between the same two records.
        let fl = links("findingCites", from: finding)
        #expect(fl.count == 3)
        #expect(fl.filter { $0.to == n(.evidence, a.id) }.count == 2, "two assertions, two links")
        #expect(fl.allSatisfy { $0.directed && $0.state == .established && $0.basis.first?.type == "citation" && $0.basis.first?.version == "v1" })
        #expect(fl.contains { $0.to == n(.evidence, b.id) && $0.relation == ViewerText.text("map3d.rel.contradicts", "Contradicted by") })
        // conflict → evidence via account; enquiry → conflict; request → enquiry; request → evidence via the received item.
        #expect(links("conflictAccount", from: conflict).map(\.basis.first?.type) == ["account", "account"])
        #expect(links("enquiryFollows", from: enquiry).first?.to == n(.conflict, conflict))
        #expect(links("requestServes", from: request.id).first?.to == n(.enquiry, enquiry))
        let received = try #require(links("requestReceived", from: request.id).first)
        #expect(received.to == n(.evidence, rota.id) && received.basis.first?.type == "item" && received.basis.first?.recordID == request.items[0].id.uuidString)
        // chronology → evidence via citation.
        #expect(links("chronologyCites", from: entry).first?.to == n(.evidence, a.id))
        // What is missing, only with its basis: the outstanding CCTV log item of the request.
        let gap = try #require(snap.node(ViewerSpatialAdapter.nodeID(c.id, CaseLinkKind.requestItem.rawValue, request.items[1].id)))
        #expect(gap.kind == .gap && gap.state == .missing && gap.title == "CCTV log")
        #expect(links("requestAsks", from: request.id).first?.state == .unresolved)
        // Stable compound IDs: the same board read again gives the same snapshot (IDs, placements, scope).
        let again = try #require(await s.spatialMap(c.id, as: f.owner, focus: finding).value)
        #expect(again.snapshot == snap)
        // Actions are deep links resolved by the store with the role at that moment.
        let open = try #require(m.actions(for: n(.finding, finding)).first { $0.kind == .openRecord })
        guard case .finding(let fr)? = await s.resolve(open.link, as: f.viewer).value?.target else { Issue.record("finding did not open"); return }
        #expect(fr.id == finding)
        let source = try #require(m.actions(for: received.id).first { $0.kind == .openSource })
        guard case .evidence(let ev)? = await s.resolve(source.link, as: f.viewer).value?.target else { Issue.record("source did not open"); return }
        #expect(ev.id == rota.id)
        #expect(m.actions(for: SpatialID("not/in/the/map")).isEmpty)
    }

    @Test("Restricted evidence never appears: no record, link end, row, ID, count or restored selection for a viewer; the investigator sees it")
    func restrictedEvidenceHidden() async throws {
        let f = try await PilotFixture.make("map3d-rstr"); defer { f.cleanUp() }
        let s = f.store
        let c = try await Self.hr(f)
        let witness = try await f.source("Witness note — confidential", ["Witness W1 heard the word useless shouted."], in: c.id)
        _ = try await f.source("Dignity at work policy", ["Shouting at colleagues is misconduct."], in: c.id)
        _ = try #require(await s.saveJobRecord("hr.evidence-custody", fields: ["item": witness.id.uuidString, "source": "W1 (identity withheld)",
            "receivedDay": "2026-03-06", "access": "Investigator and reviewer only"], restricted: true, in: c.id, as: f.owner).value)
        let w = try await f.cite("Witness W1", in: c.id), p = try await f.cite("misconduct", in: c.id)
        let finding = try #require(await s.draftFinding(question: "Was 'useless' shouted?", text: "W1 heard it.", limits: "One witness.",
                                                        citing: [w, p], in: c.id, as: f.worker).value)
        _ = await s.addChronology("2026-03-06", "W1 hears 'useless'", citing: [w], to: c.id, as: f.worker)

        let worker = try #require(await s.spatialMap(c.id, as: f.worker, focus: finding).value)
        let key = witness.id.uuidString.uppercased()
        #expect(Self.everything(worker.snapshot).contains(key), "the investigator sees the witness note")
        let witnessNode = ViewerSpatialAdapter.nodeID(c.id, CaseLinkKind.evidence.rawValue, witness.id)

        let viewer = try #require(await s.spatialMap(c.id, as: f.viewer, focus: finding, selected: witnessNode).value)
        #expect(!Self.everything(viewer.snapshot).contains(key), "no record, link end, basis or origin names it")
        #expect(!Self.everything(viewer.snapshot).contains("WITNESS NOTE"))
        #expect(viewer.snapshot.selected == nil, "a restored selection of the hidden item is dropped")
        #expect(viewer.actions(for: witnessNode).isEmpty, "a tap on it opens nothing")
        #expect(!SpatialNavigation.order(viewer.snapshot).contains(witnessNode), "not in the list or the VoiceOver rows")
        // The finding's connections: only the policy citation (no count of the hidden one).
        let fid = ViewerSpatialAdapter.nodeID(c.id, CaseLinkKind.finding.rawValue, finding)
        #expect(SpatialNavigation.related(to: fid, in: viewer.snapshot).count == 1)
        #expect(SpatialNavigation.related(to: fid, in: worker.snapshot).count == 2)
        // The board's own summary for the viewer carries no edge to it either (the 2D map and its list).
        let board = try #require(await s.board(c.id, as: f.viewer).value)
        #expect(!board.map.edges.contains { $0.to == witness.id } && !board.map.nodes.contains { $0.id == witness.id })
        // A deep link straight to it is refused for the viewer.
        let link = CaseDeepLink(caseID: c.id, kind: .evidence, recordID: witness.id, caseRevision: worker.caseRevision)
        #expect(await s.resolve(link, as: f.viewer).unavailable?.reason == .notPermitted)
        // Another permission epoch for another person's access.
        #expect(viewer.snapshot.scope.permissionEpoch != worker.snapshot.scope.permissionEpoch)
        var session = ViewerSpatialSession(selected: witnessNode, expanded: true)
        session.apply(viewer)
        #expect(session.selected == nil && !session.expanded)
    }

    @Test("Role changes: losing the role makes the map unavailable; a new role is a new permission epoch; review actions only for review/work roles")
    func roleChanges() async throws {
        let f = try await PilotFixture.make("map3d-role"); defer { f.cleanUp() }
        let s = f.store
        let c = try await Self.hr(f)
        let a = try await f.source("Statement of A", ["A says the manager shouted at 9."], in: c.id)
        let cite = try await f.cite("shouted at 9", in: c.id)
        let finding = try #require(await s.draftFinding(question: "Shouted?", text: "A says so.", limits: "One account.", citing: [cite], in: c.id, as: f.worker).value)
        // The cited passage changes in a new version: a review flag withdraws reliance on that citation.
        let revised = try await f.amend(a, ["A says the manager spoke loudly at 9."], reason: "Corrected statement")
        #expect(!revised.flagged.isEmpty)
        let fid = ViewerSpatialAdapter.nodeID(c.id, CaseLinkKind.finding.rawValue, finding)
        let asViewer = try #require(await s.spatialMap(c.id, as: f.viewer, focus: finding).value)
        let asReviewer = try #require(await s.spatialMap(c.id, as: f.reviewer, focus: finding).value)
        let edge = try #require(asViewer.snapshot.links.first { $0.from == fid })
        #expect(edge.state == .unresolved && edge.reason == ViewerSpatialWords.sourceChanged, "reliance withdrawn, said in words")
        #expect(!asViewer.actions(for: edge.id).contains { $0.kind == .reviewChange }, "a viewer cannot review")
        let review = try #require(asReviewer.actions(for: edge.id).first { $0.kind == .reviewChange })
        guard case .flag? = await s.resolve(review.link, as: f.reviewer).value?.target else { Issue.record("the flag did not open"); return }
        #expect(asViewer.snapshot.scope.permissionEpoch != asReviewer.snapshot.scope.permissionEpoch)
        // The viewer loses the role: nothing is drawn any more (the screen clears its frame and shows the reason).
        _ = await s.revokeRole(.viewer, from: f.viewer.name, in: c.id, as: f.owner)
        #expect(await s.spatialMap(c.id, as: f.viewer, focus: finding).unavailable?.reason == .notPermitted)
        // A contributor (no read right) has no map either.
        _ = await s.grantRole(.contributor, to: "Cal", in: c.id, as: f.owner)
        #expect(await s.spatialMap(c.id, as: CaseActor(name: "Cal"), focus: nil).unavailable?.reason == .notPermitted)
        // Given back as reviewer: a map again, under the reviewer's epoch.
        _ = await s.grantRole(.reviewer, to: f.viewer.name, in: c.id, as: f.owner)
        let back = try #require(await s.spatialMap(c.id, as: f.viewer, focus: finding).value)
        #expect(back.snapshot.scope.permissionEpoch == asReviewer.snapshot.scope.permissionEpoch && back.snapshot.scope != asViewer.snapshot.scope)
    }

    static func board(nodes: [BoardMapNode], edges: [BoardMapEdge], caseID: UUID = UUID(uuidString: "00000000-0000-0000-0000-0000000000C1")!) -> CaseBoard {
        let next = CaseNextAction(kind: .none, headline: "", reason: "", links: [], orderReason: nil)
        return CaseBoard(caseID: caseID, caseRevision: 3, question: "Q", position: "", missingProof: [], next: next, chronology: [], people: [],
                         possibleSamePeople: [], findings: [], conflicts: [], requests: [], enquiries: [], flags: [],
                         coverage: CaseCoverage(indexRevision: 0, entries: []), pageGaps: [], settlement: [],
                         map: CaseBoardMap(nodes: nodes, edges: edges))
    }

    @Test("Unsupported record types are a neutral solid with their label; a link to a record not on the board is dropped; no crash")
    func unsupportedKinds() throws {
        let flag = UUID(), item = UUID(), finding = UUID(), ghost = UUID()
        let b = Self.board(nodes: [BoardMapNode(id: flag, kind: .flag, label: "Flag 1"), BoardMapNode(id: item, kind: .requestItem, label: "Item"),
                                   BoardMapNode(id: finding, kind: .finding, label: "F")],
                           edges: [BoardMapEdge(from: finding, to: ghost, relation: .findingCites, basisKind: .citation, basisID: UUID()),
                                   BoardMapEdge(from: flag, to: finding, relation: .enquiryFollows, basisKind: .record, basisID: flag)])
        let m = try ViewerSpatialAdapter.mapping(b, role: .viewer, epoch: 1, focus: nil)
        let n = try #require(m.snapshot.node(ViewerSpatialAdapter.nodeID(b.caseID, "flag", flag)))
        #expect(n.kind == .unknown && n.subtitle == ViewerSpatialWords.kind(.flag))
        #expect(m.snapshot.node(ViewerSpatialAdapter.nodeID(b.caseID, "requestItem", item))?.kind == .unknown)
        #expect(m.snapshot.links.count == 1, "the link to a record not on the board is dropped, never dangling")
        #expect(m.snapshot.scope.revision == "r3")
    }

    @Test("iPhone and iPad size classes at model level: inspector beside the scene only when it leaves the map ≥ 620 pt; the selection survives width changes")
    func sizeClasses() throws {
        #expect(ViewerSpatialLayout.of(width: 390, regular: false) == .panel, "iPhone portrait")
        #expect(ViewerSpatialLayout.of(width: 844, regular: false) == .panel, "iPhone landscape (compact)")
        #expect(ViewerSpatialLayout.of(width: 932, regular: true) == .panel, "Max landscape: the map would be under 620 pt beside an inspector")
        #expect(ViewerSpatialLayout.of(width: 1024, regular: true) == .inspector, "iPad full screen")
        #expect(ViewerSpatialLayout.of(width: 694, regular: true) == .panel, "iPad half split")
        #expect(ViewerSpatialLayout.of(width: 507, regular: false) == .panel, "iPad narrow split")
        // The selection lives outside the layout: crossing 620 pt changes where details go, never what is selected.
        let fid = UUID()
        let b = Self.board(nodes: [BoardMapNode(id: fid, kind: .finding, label: "F")], edges: [])
        let m = try ViewerSpatialAdapter.mapping(b, role: .viewer, epoch: 1, focus: fid)
        var session = ViewerSpatialSession(selected: m.snapshot.nodes[0].id, expanded: false)
        for w in [1024.0, 507, 694, 1366] {
            _ = ViewerSpatialLayout.of(width: w, regular: w > 600)
            session.apply(m)
            #expect(session.selected == m.snapshot.nodes[0].id)
        }
        // The touch View menu's depth stops stay inside 0–165 %.
        #expect(SpatialMapChrome.depthStops.allSatisfy { SpatialViewState.spreadRange.contains($0) })
    }
}
#endif
