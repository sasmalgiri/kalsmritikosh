//
//  GapReviewDailyViewTests.swift
//  KalsmritikoshTests
//
//  Gap review 2026-12-12 §3 — the four lines where a person starts or resumes a case: What am I trying to establish? What can
//  I show? What could change the answer? What should I do next? Each is read from what the case already holds (its question,
//  its cited entries, its missing items, contradictions and unread documents, its next step) and opens the record it names.
//  When a requested item arrives it is named against its request with the checks it may change; nothing is sent and no
//  finding or request is decided by the app.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Gap review §3 — the four lines at the start of a case")
struct GapReviewDailyViewTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    static func request(_ caseID: UUID, _ description: String, items: [String], received: [String: Date], allegation: UUID? = nil) -> EvidenceRequestFile {
        let rid = UUID()
        let r = EvidenceRequest(id: rid, caseID: caseID, hypothesisID: nil, description: description, status: .open, revision: 1, actor: "Ada",
                                createdAt: now.addingTimeInterval(-30 * 86_400), updatedAt: now, allegationID: allegation, custodian: "Accounts",
                                dueAt: now.addingTimeInterval(10 * 86_400))
        let its = items.enumerated().map { EvidenceRequestItem(id: UUID(), requestID: rid, ordinal: $0.offset, label: $0.element, periodStart: nil, periodEnd: nil) }
        let receipts = its.compactMap { item in received[item.label].map {
            EvidenceRequestReceipt(id: UUID(), requestID: rid, itemID: item.id, sourceVersionID: UUID(), knowledgeObjectID: nil, contentHash: nil,
                                   duplicateOf: nil, origin: .manual, note: nil, linkedBy: "Ada", linkedAt: $0, withdrawnBy: nil, withdrawnAt: nil, withdrawnReason: nil)
        } }
        return EvidenceRequestFile(request: r, items: its, receipts: receipts, events: [])
    }

    @Test("The four lines come from the case: its question, its cited entries, what is missing or disputed, and the next step")
    func fourLines() async throws {
        let f = try await CaseFileTests.fixture(title: "INV-2041")
        var profile = try await f.file.profile(caseID: f.caseID)
        profile.intake.allegationSummary = "Was invoice INV-2041 paid twice?"
        try await f.file.saveProfile(profile, actor: "Ada")
        let source = try await CaseFileTestSources.seedPassage(f.db, cases: f.cases, caseID: f.caseID, name: "statement-5150.txt",
                                                               text: "03/03/2026 Dalvoria Traders debit EUR 12,400.")
        let cited = try await f.file.addJournal(caseID: f.caseID, kind: .chronology, text: "One bank debit of EUR 12,400 to Dalvoria Traders on 3 March.",
                                                 eventDate: Self.now, evidenceRef: source.version.uuidString, actor: "Ada")
        let snap = try #require(try await f.svc.snapshot(caseID: f.caseID, custody: []))
        let files = [Self.request(f.caseID, "Bank statements, account 5150", items: ["Statement — February 2026", "Statement — March 2026 (page 3)"],
                                  received: ["Statement — February 2026": Self.now.addingTimeInterval(-86_400)])]
        let glance = CaseGlance.compute(snap, contradictions: [], requests: files, resultRowsUndecided: 0, aiPermittedDocuments: nil,
                                        unresolvedReferences: 0, custodyReadFailed: false, now: Self.now)
        let lines = CaseDailyView.lines(glance: glance, snapshot: snap, requests: files, coverage: nil, now: Self.now)
        #expect(lines.map(\.prompt) == ["What am I trying to establish?", "What can I show?", "What could change the answer?", "What should I do next?"])
        #expect(lines[0].text == "Was invoice INV-2041 paid twice?")
        #expect(lines[1].text.contains("1") && lines[1].text.contains("Dalvoria"))
        #expect(lines[1].action == .openEntry(cited))
        #expect(lines[2].text.contains("March 2026 (page 3)"), "the missing page is not named")
        #expect(lines[2].action == .openRequest(files[0].id))
        #expect(lines[3].action == glance.nextStep.map { CaseDailyView.Action.openStep($0) })
    }

    @Test("When the requested item arrives it is named against its request with the check it may change; nothing is decided")
    func arrival() async throws {
        let f = try await CaseFileTests.fixture(title: "INV-2041")
        let snap0 = try #require(try await f.svc.snapshot(caseID: f.caseID, custody: []))
        let files = [Self.request(f.caseID, "Bank statements, account 5150", items: ["Statement — March 2026 (page 3)"],
                                  received: ["Statement — March 2026 (page 3)": Self.now.addingTimeInterval(-3_600)])]
        let lines = CaseDailyView.lines(glance: nil, snapshot: snap0, requests: files, coverage: nil, now: Self.now)
        #expect(lines[2].text.contains("Arrived") && lines[2].text.contains("March 2026 (page 3)"))
        #expect(lines[2].action == .openRequest(files[0].id))
        // The request's status is untouched: an arrival never fulfils it.
        #expect(files[0].request.status == .open)
        let views = (try? String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Kalsmritikosh/UI/CaseDailyLinesView.swift"), encoding: .utf8)) ?? ""
        #expect(!views.contains("decideRequest") && !views.contains("recordDisposition") && !views.contains("send("))
        #expect(views.contains("openChecked") && views.contains("CaseNextTarget.anchor"))
    }

    @Test("An empty case says what to do, not a false all-clear")
    func emptyCase() async throws {
        let f = try await CaseFileTests.fixture()
        let snap = try #require(try await f.svc.snapshot(caseID: f.caseID, custody: []))
        let lines = CaseDailyView.lines(glance: nil, snapshot: snap, requests: [], coverage: nil, now: Self.now)
        #expect(lines[0].text.contains("No question"))
        #expect(lines[1].text.contains("Nothing cited"))
        #expect(lines[2].text.contains("Nothing recorded"))
    }

    @Test("Shown where a case starts or resumes: the overview and the map's header")
    func placement() {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        func src(_ p: String) -> String { (try? String(contentsOf: root.appendingPathComponent(p), encoding: .utf8)) ?? "" }
        #expect(src("Kalsmritikosh/UI/CaseFileView.swift").contains("CaseDailyLinesView("))
        #expect(src("Kalsmritikosh/UI/CaseMapBriefPanel.swift").contains("CaseDailyLinesView("))
    }
}
