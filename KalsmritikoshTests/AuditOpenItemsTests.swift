//
//  AuditOpenItemsTests.swift
//  KalsmritikoshTests
//
//  Owner instructions found open in the audit of 2026-12-08:
//  • A6 — who approved a payment or a decision, with its source: recorded (words checked in the document, the passage kept
//    for its page), shown on the payment in the map, printed in the case report, withdrawn (kept) — never edited;
//  • page numbers on citation chips ("p. 4"; "page not recorded" stays out of the chip);
//  • the built-but-unreachable rows now with a screen: REASON-15 (Merge into…), MONEY-13 (Open source on a money entry),
//    REASON-13 (Request evidence from the Reasoning Studio), CHANGE-11 (a result arriving for a closed case is queued),
//    ACTION-08 / ACTION-13 (result versions and the versioned review, already on the map — pinned here).
//  Throwaway ledgers; AI off; no network.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Audit 2026-12-08 — who approved, chip pages, reachable rows", .serialized)
struct AuditOpenItemsTests {

    // MARK: - A6 who approved

    private static func outputs(_ f: CaseFileTests.Fixture) throws -> (CaseOutputService, URL) {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("audit-a6-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let db = f.db
        let svc = CaseOutputService(database: f.db, caseFiles: f.svc, custody: { caseID in
            try await db.query("SELECT source_ref FROM investigation_case_sources WHERE case_id = ? AND in_scope = 1 AND source_kind = 'sourceVersion';", [.uuid(caseID)])
                .compactMap { $0.uuid(0) }.map { CustodyManifestEntry(sourceVersionID: $0, contentHash: nil, custodyEvents: []) }
        }, pendingDirectory: temp.appendingPathComponent("pending", isDirectory: true))
        return (svc, temp)
    }

    @Test("A6: who approved a payment is recorded with the words checked in its document; the map and the report state it, with the page")
    func approvalOfAPayment() async throws {
        let f = try await CaseFileTests.fixture(title: "Was the supplier paid twice?")
        let doc = try await CaseFileTestSources.seedPassage(f.db, cases: f.cases, caseID: f.caseID, name: "approval-memo.txt",
                                                            text: "Second payment of 4,000 approved by Arjun Mehta, director, on 12 March. Paid on 14 March")
        let json = String(decoding: try JSONEncoder().encode(SourceLocator(page: 4)), as: UTF8.self)
        try await f.db.exec("UPDATE evidence_blocks SET locator = ? WHERE id = ?;", [.text(json), .uuid(doc.blocks[0])])
        var m = CaseMoneyRecordInput(kind: .payment, amountText: "USD 4000"); m.date = "2026-03-14"; m.payeeName = "Dalmia Traders"
        let pay = try await f.file.recordMoney(caseID: f.caseID, m, actor: "Ada")

        var a = CaseApprovalInput(subjectKind: .payment, moneyRecordID: pay, subject: "Second payment to Dalmia Traders", approver: "Arjun Mehta")
        a.approverRole = "director"; a.approvedText = "12 March"
        a.sourceVersionID = doc.version; a.sourceName = "approval-memo.txt"; a.quote = "approved by  Arjun Mehta, director"
        let id = try await f.file.recordApproval(caseID: f.caseID, a, actor: "Ada")

        let l = try await f.file.moneyLedger(caseID: f.caseID)
        let rec = try #require(l.approvals.first)
        #expect(rec.id == id && rec.blockID == doc.blocks[0], "the passage holding the words is kept")
        #expect(rec.approvedBy == "Approved by Arjun Mehta (director), 12 March")
        #expect(l.approvalPlaces[doc.blocks[0]] == "p. 4")
        // The map: on the payment itself.
        let p = try #require(await caseMapLoad(f).projection)
        let node = try #require(p.nodes.first { $0.id.kind == .moneyRecord && $0.id.recordID.lowercased() == pay.uuidString.lowercased() })
        #expect(node.wording?.contains("Approved by Arjun Mehta (director), 12 March — approval-memo.txt") == true, "\(node.wording ?? "")")
        // The report: a "Who approved" table with the payment, the approver, the document and its page.
        let (out, temp) = try Self.outputs(f)
        defer { try? FileManager.default.removeItem(at: temp) }
        let pkg = try await out.prepare(caseID: f.caseID, kind: .caseFileReport, route: .file, actor: "Ada",
                                        render: { CaseFileDocuments.caseFileReport($0, money: l, by: "Ada") })
        let body = CaseCitationText.visibleBody(pkg.text)
        #expect(body.contains("## Who approved"), "\(body.suffix(800))")
        #expect(body.contains("Payment: Second payment to Dalmia Traders") && body.contains("Arjun Mehta (director), 12 March"))
        #expect(body.contains("approval-memo.txt, p. 4 — “approved by  Arjun Mehta, director”"), "\(body.suffix(800))")

        // Withdrawn: kept, gone from the map lines and the report section.
        try await f.file.withdrawApproval(caseID: f.caseID, id: id, reason: "Recorded against the wrong payment", actor: "Ada")
        await #expect(throws: CaseApprovalError.alreadyWithdrawn) {
            try await f.file.withdrawApproval(caseID: f.caseID, id: id, reason: "again", actor: "Ada")
        }
        let after = try await f.file.moneyLedger(caseID: f.caseID)
        #expect(after.approvals.count == 1 && after.approvals[0].withdrawReason == "Recorded against the wrong payment")
        #expect(CaseApprovals.mapLines(after.approvals, record: pay).isEmpty && CaseApprovals.reportSection(after).isEmpty)
    }

    @Test("A6: words not in the document, a quote without a document, a payment without its record are refused; a decision without a source says so")
    func approvalRefusalsAndDecisions() async throws {
        let f = try await CaseFileTests.fixture(title: "Who moved the delivery date?")
        let doc = try await CaseFileTestSources.seedPassage(f.db, cases: f.cases, caseID: f.caseID, name: "minutes.txt",
                                                            text: "The board approved the new delivery date. Priya Nair signed the minutes")
        var wrong = CaseApprovalInput(subjectKind: .decision, subject: "New delivery date", approver: "Priya Nair")
        wrong.sourceVersionID = doc.version; wrong.quote = "Priya Nair approved the old date"
        await #expect(throws: CaseApprovalError.quoteNotFound) { _ = try await f.file.recordApproval(caseID: f.caseID, wrong, actor: "Ada") }
        var noDoc = CaseApprovalInput(subjectKind: .decision, subject: "New delivery date", approver: "Priya Nair")
        noDoc.quote = "The board approved the new delivery date."
        await #expect(throws: CaseApprovalError.quoteNeedsDocument) { _ = try await f.file.recordApproval(caseID: f.caseID, noDoc, actor: "Ada") }
        await #expect(throws: CaseApprovalError.paymentNeedsRecord) {
            _ = try await f.file.recordApproval(caseID: f.caseID, CaseApprovalInput(subjectKind: .payment, subject: "x", approver: "y"), actor: "Ada")
        }
        await #expect(throws: CaseFileError.self) {
            _ = try await f.file.recordApproval(caseID: f.caseID, CaseApprovalInput(subjectKind: .decision, subject: "x", approver: "  "), actor: "Ada")
        }
        // Words that run across two passages still count as in the document (no single passage, so no page).
        var across = CaseApprovalInput(subjectKind: .decision, subject: "New delivery date", approver: "The board")
        across.sourceVersionID = doc.version; across.sourceName = "minutes.txt"; across.quote = "new delivery date. Priya Nair signed"
        _ = try await f.file.recordApproval(caseID: f.caseID, across, actor: "Ada")
        _ = try await f.file.recordApproval(caseID: f.caseID, CaseApprovalInput(subjectKind: .decision, subject: "Supplier change", approver: "Ben Ito"), actor: "Ada")
        let l = try await f.file.moneyLedger(caseID: f.caseID)
        #expect(l.approvals.count == 2 && l.approvals[0].blockID == nil)
        let section = CaseApprovals.reportSection(l, places: l.approvalPlaces)
        #expect(section.contains("| Decision: New delivery date | The board | minutes.txt — “new delivery date. Priya Nair signed” |"), "\(section)")
        #expect(section.contains("| Decision: Supplier change | Ben Ito | \(CaseApprovals.noSource) |"), "\(section)")
        // A closed case takes no new approval.
        try await f.file.markClosed(caseID: f.caseID, reopened: false, actor: "Ada")
        await #expect(throws: CaseFileError.caseClosed) {
            _ = try await f.file.recordApproval(caseID: f.caseID, CaseApprovalInput(subjectKind: .decision, subject: "x", approver: "y"), actor: "Ada")
        }
    }

    @Test("A6: the money tool and People in the case show the approvals, with help on every new control")
    func approvalScreens() {
        let ui = HelpRegistryTests.uiSources
        for c in ["file.recordApproval(caseID: caseID, input, actor: actor)", "file.withdrawApproval(caseID: caseID, id: a.id",
                  "CaseApprovalsBlock(caseID: caseID, actor: actor, ledger: l)", "CaseApprovalsBlock(caseID: caseID, actor: actor)",
                  "approving = CaseApprovalDraft(kind: .payment, record: r)"] {
            #expect(ui.contains(c), "no screen calls \(c)")
        }
        for c in ["Who approved it…", "Record who approved a decision…", "Record approval", "Withdraw…", "Where it is said", "Open source", "Merge into…"] {
            #expect(CaseMapControlHelp.entry(c) != nil, "no help for \(c)")
        }
        let report = (try? String(contentsOf: HelpRegistryTests.repoRoot.appendingPathComponent("Kalsmritikosh/Investigate/CaseFile/CaseFileDocuments.swift"),
                                  encoding: .utf8)) ?? ""
        #expect(report.contains("CaseApprovals.reportSection(money, places: money.approvalPlaces)"))
    }

    // MARK: - Page numbers on citation chips

    @Test("Chips: “p. 4” when the quoted passage has a page; nothing (not “page not recorded”) when it has none")
    func chipPages() async throws {
        #expect(CitationChips.pageLabel(SourceLocator(page: 4)) == "p. 4")
        #expect(CitationChips.pageLabel(SourceLocator(line: 10)) == nil)
        #expect(CitationChips.pageLabel(nil) == nil)
        #expect(CitationChips.chipTitle(name: "invoice.pdf", page: "p. 4") == "invoice.pdf · p. 4")
        #expect(CitationChips.chipTitle(name: "invoice.pdf", page: nil) == "invoice.pdf")
        let rig = try await CaseMapRig.make()
        let json = String(decoding: try JSONEncoder().encode(SourceLocator(page: 4)), as: UTF8.self)
        try await rig.f.db.exec("UPDATE evidence_blocks SET locator = ? WHERE id = ?;", [.text(json), .uuid(rig.a.blocks[1])])
        let store = EvidenceStore(database: rig.f.db)
        let pages = await AppState.citationChipPages([VerifiedAnswer.Citation(objectID: rig.a.object, snippet: "It was paid in March."),
                                                      VerifiedAnswer.Citation(objectID: rig.b.object, snippet: "The invoice total was 650 dollars.")],
                                                     store: store)
        #expect(pages[rig.a.object] == "p. 4", "the page of the passage holding the quote")
        #expect(pages[rig.b.object] == nil, "no page recorded: the chip shows the name only")
        let ui = HelpRegistryTests.uiSources
        #expect(ui.contains("pages = await appState.citationChipPages(sources)") && ui.contains("Text(title)"))
        #expect(!ui.contains("Self.chipTitle(name: name, page: CaseCitationText.pageNotRecorded"))
    }

    // MARK: - MONEY-13 Open source on a money entry

    @Test("MONEY-13: a money entry's document resolves for “Open source”; a version outside the case does not")
    func moneyOpenSource() async throws {
        let f = try await CaseFileTests.fixture(title: "Payments")
        let doc = try await CaseFileTestSources.seedPassage(f.db, cases: f.cases, caseID: f.caseID, name: "statement.txt", text: "Debit 4,000 to Dalmia Traders")
        #expect(try await f.file.moneySourceObjectID(caseID: f.caseID, sourceVersionID: doc.version) == doc.object)
        #expect(try await f.file.moneySourceObjectID(caseID: f.caseID, sourceVersionID: UUID()) == nil)
        let ui = HelpRegistryTests.uiSources
        #expect(ui.contains("file.moneySourceObjectID(caseID: caseID, sourceVersionID: v)"))
        #expect(ui.contains("CaseMoneyEntryLine(record: r) { openSource($0) }") && ui.contains("PinnedSourceView(objectID: target.objectID"))
    }

    // MARK: - REASON-15 Merge into…

    @Test("REASON-15: “Merge into…” records a merge into another line of the case; Reopen undoes it")
    func mergeLine() async throws {
        let f = try await CaseFileTests.fixture(title: "Why did the scale drift?")
        func hypothesis(_ statement: String) async throws -> UUID {
            let id = UUID()
            try await f.db.exec("""
                INSERT INTO investigation_hypotheses (id, case_id, kind, statement, status, revision, actor, created_at, updated_at)
                VALUES (?,?,'hypothesis',?,'proposed',1,'Ada',1,1);
                """, [.uuid(id), .uuid(f.caseID), .text(statement)])
            return id
        }
        let drift = try await hypothesis("The scale drifted")
        let supplier = try await hypothesis("The supplier sent short weight")
        _ = try await f.file.decideInquiry(caseID: f.caseID, hypothesisID: drift, decision: .merged, mergedInto: supplier, reason: "Same observation",
                                           basisFingerprint: nil, actor: "Ada")
        var d = try await f.file.inquiryDecisions(caseID: f.caseID)
        #expect(CaseInquiryState.current(d, line: drift)?.decision == .merged && CaseInquiryState.current(d, line: drift)?.mergedInto == supplier)
        _ = try await f.file.decideInquiry(caseID: f.caseID, hypothesisID: drift, decision: .reopened, reason: "Not the same after all",
                                           basisFingerprint: nil, actor: "Ada")
        d = try await f.file.inquiryDecisions(caseID: f.caseID)
        #expect(CaseInquiryState.current(d, line: drift)?.decision == .reopened)
        let ui = HelpRegistryTests.uiSources
        #expect(ui.contains("Menu(\"Merge into…\")") && ui.contains("decision: k, mergedInto: target, reason: decisionReason"))
        #expect(ui.contains("await decide(a, .merged, into: o.id)"))
    }

    // MARK: - REASON-13 Request evidence from the Studio

    @Test("REASON-13: the Reasoning Studio's “Request evidence…” adds a request to the analysis's case, with the problem as its question")
    func studioRequest() async throws {
        let f = try await CaseFileTests.fixture(title: "Night-shift complaint")
        let evidence = EvidenceStore(database: f.db)
        let repo = InvestigationAnalysisRepository(database: f.db)
        let service = InvestigationAnalysisService(cases: f.cases, resolver: CaseRetrievalScopeResolver(evidence: evidence), evidence: evidence, analysis: repo)
        var rca = RootCauseAnalysis(title: "Missed handover", now: Date())
        rca.problemStatement = "The 9 March handover was not recorded."
        #expect(StudioEvidenceRequest.details(asking: "  ", analysis: rca) == nil)
        let req = try await StudioEvidenceRequest.raise(service, caseID: f.caseID, asking: "The shift log for 9 March", analysis: rca, actor: "Ada")
        let listed = try await repo.requests(caseID: f.caseID)
        #expect(listed.contains { $0.id == req.id && $0.description == "The shift log for 9 March" })
        #expect(StudioEvidenceRequest.details(asking: "x", analysis: rca)?.question == "The 9 March handover was not recorded.")
        let ui = HelpRegistryTests.uiSources
        #expect(ui.contains("StudioEvidenceRequest.raise(service, caseID: caseID, asking: asking, analysis: rca") && ui.contains("Button(\"Request evidence…\")"))
    }

    // MARK: - CHANGE-11 / ACTION-08 / ACTION-13

    @Test("CHANGE-11: a result recorded from the map after the case was closed is queued as late material, not lost; on an open case it is recorded and bound")
    func resultQueuedWhenClosed() async throws {
        let f = try await CaseFileTests.fixture(title: "Was the seal intact?")
        let v = try await CaseFileTestSources.seedPassage(f.db, cases: f.cases, caseID: f.caseID, name: "lab-note.txt", text: "The seal was intact.").version
        let t = try await f.svc.createAction(caseID: f.caseID, .init(title: "Check the seal", purpose: "p", deliverable: "d"), actor: "Ada")
        let p = try #require(await caseMapLoad(f).projection)
        let open = try await f.svc.recordBoundResultOrQueue(caseID: f.caseID, taskID: t, kind: .report, outcome: .successful, summary: "Seal intact",
                                                            inputs: [.source(v, "lab note")], reportTitle: nil, projection: p, actor: "Ada")
        #expect(open.outcome == .applied && open.notice == nil, "\(open.notice ?? "")")
        #expect(try await f.file.actionResults(caseID: f.caseID, taskID: t).count == 1)
        #expect(try await f.file.derivationBindings(caseID: f.caseID).contains { $0.derivedKind == .actionResult })
        try await f.file.markClosed(caseID: f.caseID, reopened: false, actor: "Ada")
        let late = try await f.svc.recordBoundResultOrQueue(caseID: f.caseID, taskID: t, kind: .report, outcome: .successful, summary: "Second photo",
                                                            inputs: [.source(v, "lab note")], reportTitle: "Seal report", projection: p, actor: "Ada")
        guard case .queued = late.outcome else { Issue.record("expected the result to be queued"); return }
        #expect(late.notice?.contains("Closing and reopening") == true)
        #expect(try await f.file.actionResults(caseID: f.caseID, taskID: t).count == 1, "the closed case was not changed")
        let queued = try await f.file.lateContributions(caseID: f.caseID)
        #expect(queued.count == 1 && queued[0].kind == .result && queued[0].description.hasPrefix("Result of an action: Second photo"))
        #expect(HelpRegistryTests.uiSources.contains("svc.recordBoundResultOrQueue(caseID: caseID, taskID: t"))
    }

    @Test("ACTION-08 / ACTION-13: the map records result versions and reviews the exact version; an accepted result revises the brief")
    func resultScreensPinned() {
        let ui = HelpRegistryTests.uiSources
        for c in ["CaseMapResultSheet(projection: projection)", "svc.file.reviewActionResult(caseID: caseID, taskID: taskID, revision: latest",
                  "Button(\"Add to a revised brief…\")", "svc.file.reviseBrief(caseID: caseID, citingResultOf: t", "file.applyGeneratedBrief(fence"] {
            #expect(ui.contains(c), "no screen calls \(c)")
        }
    }
}
