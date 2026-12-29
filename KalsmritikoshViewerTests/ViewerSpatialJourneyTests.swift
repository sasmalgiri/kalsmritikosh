//
//  ViewerSpatialJourneyTests.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  3D kit (owner instructions 2026-12-15) §6 and §7 stage 6 gate at the ADAPTER level on the phone's real encrypted case
//  store — the INV-2041 journey as a person records it on the iPhone/iPad (the statement's pages, the chronology lines,
//  the request for page 3, the received page, the altered copy), read back through CaseStore.spatialMap:
//    • missing: page 3 expected from the pages' own numbering (unresolved, no arrowhead), the request asks for it,
//      gross debits stated, no net, no credit;
//    • received: no gap, the request's received item, R-19 recorded in page 3, net ₹10,000 over the three lines (the
//      shared rule's own figure); R-19 → P-42 supported — the person records the line's account, its own transaction ID
//      and the original it names (schema v5), and the shared rule confirms it from the cited page-3 passage that names
//      P-42 (same account, currency, amount within the original); a credit recorded without an original says why;
//    • altered copy: R-19's citation flagged, reliance withdrawn (no R-19 → P-42 any more), the net invalidated, no link to P-41, both versions
//      kept; re-reading, switching views and relaunching never upgrade it;
//    • denied access (the statement restricted): nothing of it for a viewer; ambiguous (an unclassified credit): no link;
//    • source failures: pending (a page not read), superseded (a changed passage), denied, unavailable (requested, not
//      received, a missing record) and recovered (through the existing review gate), each with its words and action.
//  Synthetic text only; no simulation control is involved (the store's ordinary write paths, as a person would).
//

#if !(os(iOS) && KALS_APP_TESTS)   // the Viewer's own tests; not run in the app's iOS test bundle
import Foundation
import Testing
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

@Suite("3D map evidence rules — the INV-2041 journey on the phone's case store", .serialized)
struct ViewerSpatialJourneyTests {

    static let p1 = "Page 1 of 3\n2026-03-05 Account 7718 Debit INR 10,000 P-41 INV-2041 Posted"
    static let p2 = "Page 2 of 3\n2026-03-12 Account 7718 Debit INR 10,000 P-42 INV-2041 Posted"
    static let p3 = "Page 3 of 3\n2026-03-13 Account 7718 Credit INR 10,000 R-19 Reverses P-42 INV-2041"
    static let p3altered = "Page 3 of 3\n2026-03-13 Account 7718 Credit INR 10,000 R-19 Reverses P-41 INV-2041"

    struct Journey {
        let f: PilotFixture
        let c: StandaloneCase
        let statement: EvidenceRecord
        let request: CaseRequestRecord
        let debits: [UUID]
    }

    static func hit(_ f: PilotFixture, _ words: String, part: Int, in caseID: UUID) async throws -> CasePassageHit {
        try #require(await f.store.findPassages(words, in: caseID, as: f.owner).value?.hits.first { $0.part == part })
    }

    /// The statement with pages 1 and 2, the two debits recorded from them, and the request for page 3.
    static func missing(_ label: String) async throws -> Journey {
        let f = try await PilotFixture.make(label)
        let c = try await ViewerSpatialAdapterTests.hr(f)
        var input = CaseStoreFixture.input(.scan, "Bank scan B01", parts: try [p1, p2].map { try SliceFixture.text($0, f.dir) })
        input.pageCount = 2
        let statement = try #require(try await f.store.admit(input, to: c.id, as: f.owner).value)
        _ = await f.store.readEvidence(statement.id, with: CaseLocalReader(), as: f.owner)
        var debits: [UUID] = []
        for (part, tx, day) in [(1, "P-41", "2026-03-05"), (2, "P-42", "2026-03-12")] {
            let h = try await hit(f, "Debit", part: part, in: c.id)
            debits.append(try #require(await f.store.addChronology(day, tx + " debit", kind: .payment, amount: "INR 10,000", reference: "INV-2041",
                                                                   money: .init(account: "7718", transactionID: tx),
                                                                   citing: [.init(passageID: h.id, stance: .supports)], to: c.id, as: f.owner).value))
        }
        let request = try #require(await f.store.createRequest("Statement B-01 page 3", items: ["Page 3 of statement B-01"], recipient: "Bank",
                                                               owner: "Asha", dueAt: nil, in: c.id, as: f.owner).value)
        return Journey(f: f, c: c, statement: statement, request: request, debits: debits)
    }

    /// Page 3 arrives (a new version of the statement), the request's item is received, R-19 is recorded from it.
    static func receive(_ j: Journey, page3: String = p3, original: String = "P-42") async throws -> UUID {
        let s = j.f.store
        let file = try SliceFixture.text(page3, j.f.dir)
        _ = try #require(await s.reviseSource(j.statement.id, [.keep(part: 1), .keep(part: 2), .add(file)], reason: "Bank sent page 3", as: j.f.owner).value)
        _ = await s.readEvidence(j.statement.id, with: CaseLocalReader(), as: j.f.owner)
        _ = await s.recordRequestItemReceived(j.request.id, item: j.request.items[0].id, evidence: j.statement.id, as: j.f.owner)
        _ = await s.closeRequest(j.request.id, fulfilled: true, note: "Page 3 received", as: j.f.owner)
        let h = try await hit(j.f, "Credit", part: 3, in: j.c.id)
        return try #require(await s.addChronology("2026-03-13", "R-19 credit", kind: .reversal, amount: "INR 10,000", reference: "INV-2041",
                                                  money: .init(account: "7718", transactionID: "R-19", originalTransactionID: original),
                                                  citing: [.init(passageID: h.id, stance: .supports)], to: j.c.id, as: j.f.owner).value)
    }

    static func node(_ j: Journey, _ kind: CaseLinkKind, _ id: UUID) -> SpatialID { ViewerSpatialAdapter.nodeID(j.c.id, kind.rawValue, id) }

    /// The shared rule's movement for this board (the same call the adapter makes).
    static func movement(_ b: CaseBoard) -> CaseMoneyMovement? {
        let flagged = Set(b.flags.filter { !$0.closed }.map(\.citationID))
        let obs = CaseSettlementCheck.observations(b.chronology, flagged: flagged)
        return CaseSettlementRule.resolve(obs, statementComplete: b.pageGaps.isEmpty && b.coverage.isComplete).movements.first
    }

    /// The shared rule's answer for one credit on this board.
    static func resolution(_ b: CaseBoard, _ credit: UUID) -> CaseCreditResolution? {
        let flagged = Set(b.flags.filter { !$0.closed }.map(\.citationID))
        let obs = CaseSettlementCheck.observations(b.chronology, flagged: flagged)
        return CaseSettlementRule.resolve(obs, statementComplete: b.pageGaps.isEmpty && b.coverage.isComplete).credit(credit.uuidString)
    }

    func arrows(_ s: SpatialSnapshot) -> Set<UInt32> {
        let scene = SpatialScene.build(s, compact: true, spread: 1, generation: 1)
        var out = Set<UInt32>()
        for b in scene.batches where b.mesh == .cone(segments: 10) { for i in b.range { out.insert(scene.instances[i].pick) } }
        return out
    }

    @Test("Missing page 3 → received → altered copy, through the store and the adapter; nothing upgrades on re-read or relaunch")
    func journey() async throws {
        let j = try await Self.missing("map3d-journey"); defer { j.f.cleanUp() }
        let s = j.f.store
        // Missing.
        var m = try #require(await s.spatialMap(j.c.id, as: j.f.owner, focus: j.debits[1]).value)
        let gapID = ViewerSpatialAdapter.nodeID(j.c.id, "pageGap", j.statement.id, sub: "3of3")
        let gap = try #require(m.snapshot.node(gapID))
        #expect(gap.state == .missing && gap.kind == .gap && gap.parent == Self.node(j, .evidence, j.statement.id))
        let expects = try #require(m.snapshot.links.first { $0.to == gapID })
        #expect(expects.state == .unresolved && expects.basis.first?.type == "pageSequence")
        let scene = SpatialScene.build(m.snapshot, compact: true, spread: 1, generation: 1)
        let expectsPick = try #require(scene.pick(for: expects.id))
        #expect(!arrows(m.snapshot).contains(expectsPick), "no arrowhead on an unresolved link")
        #expect(m.snapshot.links.contains { $0.id.rawValue.contains("requestAsks") && $0.state == .unresolved }, "the request asks for it")
        let ref = SpatialID(caseID: j.c.id.uuidString, originType: "reference", recordID: "INV-2041")
        #expect(m.snapshot.node(ref)?.kind == .invoiceReference && m.snapshot.links.filter { $0.to == ref }.count == 2)
        let p42 = try #require(m.snapshot.node(Self.node(j, .chronology, j.debits[1])))
        #expect(p42.kind == .debit && p42.currency == "INR")
        let board1 = try #require(await s.board(j.c.id, as: j.f.owner).value)
        let mv1 = try #require(Self.movement(board1))
        #expect(mv1.grossDebit == 20_000 && mv1.netDebit == nil && p42.reason.contains(ViewerSpatialWords.movement(mv1)))
        #expect(!m.snapshot.nodes.contains { $0.kind == .credit }, "no credit invented")

        // Received.
        let r19 = try await Self.receive(j)
        m = try #require(await s.spatialMap(j.c.id, as: j.f.owner, focus: j.debits[1]).value)
        #expect(m.snapshot.node(gapID) == nil, "the gap is gone once the page is in the case")
        let r = try #require(m.snapshot.node(Self.node(j, .chronology, r19)))
        #expect(r.kind == .credit && r.state == .established)
        // The high-detail path's typed hint comes only from the rule's full reversal (owner 2026-12-17).
        #expect(r.detail == .supportedReversal && SpatialStudioAsset.of(r) == .reversal)
        let records = try #require(m.snapshot.links.first { $0.from == r.id && $0.to == Self.node(j, .evidence, j.statement.id) })
        #expect(records.state == .established && records.basis.first?.version == "v2" && records.basis.first?.locator == "part 3")
        #expect(m.snapshot.links.contains { $0.id.rawValue.contains("requestReceived") && $0.state == .established })
        // Open source from the 3D map (review 2026-12-18 §1.3): R-19's and P-42's own citations open the statement they are
        // recorded in (the link's basis names page 3 and page 2), resolved with the person's role — never another record.
        for (record, part) in [(r.id, 3), (p42.id, 2)] {
            let cites = try #require(m.snapshot.links.first { $0.from == record && $0.id.rawValue.contains("chronologyCites") })
            #expect(cites.basis.first?.locator == "part \(part)")
            let open = try #require(m.actions(for: cites.id).first { $0.kind == .openSource })
            #expect(open.link.kind == .evidence && open.link.recordID == j.statement.id)
            #expect(m.source(for: try #require(cites.basis.first), selected: cites.id) == open.link)
            guard case .evidence(let ev)? = await s.resolve(open.link, as: j.f.owner).value?.target else {
                Issue.record("Open source did not open the statement for part \(part)"); continue
            }
            #expect(ev.id == j.statement.id)
        }
        let board2 = try #require(await s.board(j.c.id, as: j.f.owner).value)
        let mv2 = try #require(Self.movement(board2))
        #expect(mv2.netDebit == 10_000 && mv2.population.count == 3, "net ₹10,000 over the three lines (the shared rule's figure)")
        #expect(r.reason.contains(ViewerSpatialWords.movement(mv2)))
        // R-19 → P-42 supported: the cited page-3 passage names P-42, same account 7718 and INR, within P-42's amount.
        let settles = try #require(m.snapshot.links.first { $0.from == r.id && $0.to == p42.id })
        #expect(settles.state == .established && settles.directed && settles.featured)
        #expect(settles.relation == ViewerSpatialWords.credit(.reverses))
        let resolution = try #require(Self.resolution(board2, r19))
        #expect(resolution.state == .fullReversal && resolution.reason == .explicitOriginal && resolution.originalTransactionID == "P-42")
        #expect(resolution.originalObservationID == j.debits[1].uuidString, "the unique debit P-42 in account 7718 — never P-41")
        #expect(!m.snapshot.links.contains { $0.from == r.id && $0.to == Self.node(j, .chronology, j.debits[0]) })
        #expect(settles.basis.map(\.recordID).contains(j.debits[1].uuidString) && settles.basis.allSatisfy { $0.version == "rule v\(CaseSettlementRule.version)" })
        let settlement = board2.settlement.first { $0.reference == "INV-2041" }
        #expect(settlement?.reversals == 1 && settlement?.conclusion == .secondDebitReversed, "the board reads the same rule: settled once")

        // Altered copy: page 3 replaced with "Reverses P-41".
        let file = try SliceFixture.text(Self.p3altered, j.f.dir)
        let revised = try #require(await s.reviseSource(j.statement.id, [.keep(part: 1), .keep(part: 2), .add(file)], reason: "Copy differs", as: j.f.owner).value)
        _ = await s.readEvidence(j.statement.id, with: CaseLocalReader(), as: j.f.owner)
        #expect(!revised.flagged.isEmpty && revised.version == 3)
        for pass in 0..<3 {
            // Re-read (switching views), again, and after a relaunch: reliance stays withdrawn — nothing upgrades it.
            let store: CaseStore
            if pass == 2 { store = await j.f.relaunch() } else { store = s }
            let a = try #require(await store.spatialMap(j.c.id, as: j.f.owner, focus: j.debits[1]).value)
            let held = try #require(a.snapshot.node(Self.node(j, .chronology, r19)))
            #expect(held.state == .held && held.reason.contains(ViewerSpatialWords.sourceChanged))
            #expect(held.detail == nil && SpatialStudioAsset.of(held) == nil && SpatialStudioAsset.needsCaution(held),
                    "no reversal model once reliance is withdrawn; the caution marker instead")
            let link = try #require(a.snapshot.links.first { $0.from == held.id && $0.id.rawValue.contains("chronologyCites") })
            #expect(link.state == .unresolved && !arrows(a.snapshot).contains(SpatialScene.build(a.snapshot, compact: true, spread: 1, generation: 1).pick(for: link.id) ?? 0))
            let p41 = Self.node(j, .chronology, j.debits[0])
            #expect(!a.snapshot.links.contains { $0.from == held.id && $0.to == p41 }, "never reassigned to P-41")
            #expect(!a.snapshot.links.contains { $0.from == held.id && $0.to == p42.id }, "reliance on R-19 → P-42 withdrawn")
            let b0 = try #require(await store.board(j.c.id, as: j.f.owner).value)
            #expect(Self.resolution(b0, r19)?.reason == .sourceNotCurrent && Self.resolution(b0, r19)?.originalObservationID == nil)
            let b = try #require(await store.board(j.c.id, as: j.f.owner).value)
            let mv = try #require(Self.movement(b))
            #expect(mv.netDebit == nil && mv.blockers.contains { if case .sourceNotCurrent = $0 { return true }; return false }, "calculations invalidated")
            // Both versions kept: the flag holds the earlier passage and the new one.
            let flag = try #require(b.flags.first { !$0.closed })
            #expect(flag.oldText.contains("Reverses P-42") && (flag.newText ?? "").contains("Reverses P-41") && flag.oldVersion == 2 && flag.newVersion == 3)
            if pass == 2 { await store.close() }
        }
    }

    @Test("Denied access: a restricted statement leaves nothing of itself for a viewer; ambiguous: an unclassified credit draws no link")
    func deniedAndAmbiguous() async throws {
        let j = try await Self.missing("map3d-denied"); defer { j.f.cleanUp() }
        let s = j.f.store
        _ = try #require(await s.saveJobRecord("hr.evidence-custody", fields: ["item": j.statement.id.uuidString, "source": "Bank (restricted)",
            "receivedDay": "2026-03-14", "access": "Investigator and reviewer only"], restricted: true, in: j.c.id, as: j.f.owner).value)
        let v = try #require(await s.spatialMap(j.c.id, as: j.f.viewer, focus: j.debits[1]).value)
        let key = j.statement.id.uuidString.uppercased()
        #expect(!ViewerSpatialAdapterTests.everything(v.snapshot).contains(key) && !ViewerSpatialAdapterTests.everything(v.snapshot).contains("BANK SCAN B01"))
        #expect(!v.snapshot.links.contains { $0.id.rawValue.contains("chronologyCites") }, "no citation of it is shown")
        let w = try #require(await s.spatialMap(j.c.id, as: j.f.worker, focus: j.debits[1]).value)
        #expect(ViewerSpatialAdapterTests.everything(w.snapshot).contains(key))
        // Ambiguous: a credit whose purpose is not classified — said in words, no link to either debit.
        let h = try await Self.hit(j.f, "Debit", part: 2, in: j.c.id)
        let credit = try #require(await s.addChronology("2026-03-13", "Credit of INR 10,000", kind: .unclassified, amount: "INR 10,000", reference: "INV-2041",
                                                        citing: [.init(passageID: h.id, stance: .context)], to: j.c.id, as: j.f.owner).value)
        let a = try #require(await s.spatialMap(j.c.id, as: j.f.owner, focus: credit).value)
        let n = try #require(a.snapshot.node(Self.node(j, .chronology, credit)))
        #expect(n.kind == .question && n.reason.contains(ViewerText.text("map3d.reason.creditUnclassified", "Not classified yet: its purpose is unresolved.")))
        #expect(!a.snapshot.links.contains { $0.from == n.id && $0.id.rawValue.contains("settlement") })
    }

    @Test("Source failures: pending, superseded, denied, unavailable and recovered — each with its words and the permitted next action; a recheck never replaces the original")
    func sourceFailures() async throws {
        let f = try await PilotFixture.make("map3d-failures"); defer { f.cleanUp() }
        let s = f.store
        let c = try await ViewerSpatialAdapterTests.hr(f)
        // Pending: a two-page scan whose second page could not be read on the device.
        let pages = try (1...2).map(P0Fixture.page)
        let ocr = ScriptedPages(lines: [SyncCrypto.sha256Hex(pages[0]): ["Rota page 1: A on the floor from 8."]])
        var scan = CaseStoreFixture.input(.scan, "Rota scan", parts: try pages.map { try SliceFixture.data($0, f.dir, "jpg") })
        scan.pageCount = 2
        let rota = try #require(try await s.admit(scan, to: c.id, as: f.owner).value)
        _ = await s.readEvidence(rota.id, with: CaseLocalReader(pages: ocr, speech: nil), as: f.owner)
        // Superseded: a cited statement corrected in a new version.
        let a = try await f.source("Statement of A", ["A says the manager shouted at 9."], in: c.id)
        let cite = try await f.cite("shouted at 9", in: c.id)
        let finding = try #require(await s.draftFinding(question: "Shouted?", text: "A says so.", limits: "One account.", citing: [cite], in: c.id, as: f.worker).value)
        _ = try await f.amend(a, ["A says the manager spoke loudly at 9."], reason: "Corrected statement")
        // Unavailable: requested, not received.
        let request = try #require(await s.createRequest("CCTV", items: ["CCTV log 9:00"], recipient: "Facilities", owner: "Joe", dueAt: nil, in: c.id, as: f.worker).value)

        let m = try #require(await s.spatialMap(c.id, as: f.reviewer, focus: finding).value)
        let pending = try #require(m.snapshot.node(ViewerSpatialAdapter.nodeID(c.id, "evidence", rota.id)))
        #expect(pending.state == .held && [ViewerSpatialWords.coverage(.partlyRead), ViewerSpatialWords.coverage(.inaccessible)].contains(pending.reason))
        #expect(m.actions(for: pending.id).contains { $0.kind == .openRecord }, "next action: open it and read or type the page")
        let fid = ViewerSpatialAdapter.nodeID(c.id, "finding", finding)
        let superseded = try #require(m.snapshot.links.first { $0.from == fid })
        #expect(superseded.state == .unresolved && superseded.reason == ViewerSpatialWords.sourceChanged)
        #expect(m.actions(for: superseded.id).contains { $0.kind == .reviewChange }, "next action: review the change")
        let unavailable = try #require(m.snapshot.node(ViewerSpatialAdapter.nodeID(c.id, CaseLinkKind.requestItem.rawValue, request.items[0].id)))
        #expect(unavailable.state == .missing && unavailable.reason == ViewerSpatialWords.requested)
        guard case .request(_, let item)? = await s.resolve(try #require(m.actions(for: unavailable.id).first).link, as: f.reviewer).value?.target else {
            Issue.record("the request item did not open"); return
        }
        #expect(item?.id == request.items[0].id)
        // A record that is gone opens nothing in its place.
        let gone = CaseDeepLink(caseID: c.id, kind: .finding, recordID: UUID(), caseRevision: m.caseRevision)
        #expect(await s.resolve(gone, as: f.reviewer).unavailable?.reason == .recordMissing)
        // Denied: a stale link from this read, after the reviewer's role is revoked, is not permitted by a fresh read.
        let open = try #require(m.actions(for: fid).first { $0.kind == .openRecord })
        _ = await s.revokeRole(.reviewer, from: f.reviewer.name, in: c.id, as: f.owner)
        #expect(await s.spatialMap(c.id, as: f.reviewer, focus: finding).value == nil)
        #expect(await s.resolve(open.link, as: f.reviewer).unavailable?.reason == .notPermitted)
        _ = await s.grantRole(.reviewer, to: f.reviewer.name, in: c.id, as: f.owner)
        // Recovered: only through the existing review gate (a person with work rights closes the flag) — never by re-reading.
        let again = try #require(await s.spatialMap(c.id, as: f.worker, focus: finding).value)
        #expect(again.snapshot.links.first { $0.from == fid }?.state == .unresolved)
        let flag = try #require(await s.reviewFlags(in: c.id, as: f.worker).value?.first)
        #expect(await s.closeReviewFlag(flag.id, outcome: "stillHolds", note: "Loudly is shouting for this purpose", as: f.worker).value != nil)
        let recovered = try #require(await s.spatialMap(c.id, as: f.worker, focus: finding).value)
        #expect(recovered.snapshot.links.first { $0.from == fid }?.state == .established)
        #expect(recovered.snapshot.scope.filterGeneration != again.snapshot.scope.filterGeneration, "the changed basis invalidates the earlier scene")
        // The recheck replaced nothing: the earlier passage is still in the flag's record.
        let closed = try #require(await s.reviewFlags(in: c.id, includeClosed: true, as: f.worker).value?.first { $0.id == flag.id })
        #expect(closed.oldText.contains("shouted at 9") && closed.closed)
        // A fresh read refuses a link the earlier read offered for an item no longer there.
        #expect(!recovered.permits(open.link, for: SpatialID("not/there")))
        #expect(recovered.permits(open.link, for: fid))
    }
}
#endif
