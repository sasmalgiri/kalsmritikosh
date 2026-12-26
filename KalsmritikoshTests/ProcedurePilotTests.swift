//
//  ProcedurePilotTests.swift
//  KalsmritikoshTests
//
//  CS4 (owner instructions 2026-12-10, Language and Country "Acceptance example" and §5.3; Deep Engineering §4 "Worked
//  change" and §5 investigator row) — the two pilot routes over a ledger in a file (so it can be reopened):
//    • the same Indian matter in Hindi and English keeps its matter id, CNR, event history, authority and workflow; an
//      England-and-Wales investigation beside it loads its enquiry vocabulary, action register and return-for-review alone;
//    • a jurisdiction switch explains its consequences before it is recorded; an issued report still verifies against its
//      receipt after language, country and pack changes;
//    • France + lawyer runs the general workflow, disclosed before the action; an outdated pack likewise; a cross-border
//      overlap needs a decision;
//    • supplied, calculated and confirmed dates stay apart and a correction is recorded with its reason;
//    • returning one action leaves its enquiry open; a partial return links to its request; map and register agree after a
//      restart; v234 → v235; sealing.
//  Synthetic throwaway ledgers only.
//

import Foundation
import Testing
@testable import Kalsmritikosh

private func pcount(_ db: Database, _ sql: String, _ binds: [SQLValue] = []) async throws -> Int {
    Int(try await db.query(sql, binds).first?.int(0) ?? -1)
}

@Suite("CS4 — pilot workflows: India court-linked matter, England and Wales investigation", .serialized)
struct ProcedurePilotTests {

    struct Rig {
        let db: Database
        let url: URL
        let workspaceID: UUID
        let cases: InvestigationCaseRepository
        let files: CaseFileService
        let contexts: CaseContextService
        let procedures: CaseProcedureService

        func fixture(_ caseID: UUID) -> CaseFileTests.Fixture {
            CaseFileTests.Fixture(db: db, cases: cases, workspaces: WorkspaceRepository(database: db), svc: files, workspaceID: workspaceID, caseID: caseID)
        }
    }

    static func rig(at url: URL? = nil, now: Date = ProcedurePackTests.today) async throws -> Rig {
        let url = url ?? FileManager.default.temporaryDirectory.appendingPathComponent("cs4-\(UUID().uuidString).sqlite")
        let fresh = !FileManager.default.fileExists(atPath: url.path)
        let db = fresh ? try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion, at: url) : try MigrationFixtureBuilder.reopen(at: url)
        let workspaces = WorkspaceRepository(database: db)
        let wsID: UUID
        if fresh { let ws = Workspace(title: "WS"); try await workspaces.upsert(ws); wsID = ws.id }
        else { wsID = try #require(try await db.query("SELECT id FROM workspaces LIMIT 1;").first?.uuid(0)) }
        let cases = InvestigationCaseRepository(database: db)
        let files = CaseFileService(database: db, cases: cases, workspaces: workspaces)
        let contexts = CaseContextService(database: db, book: CaseContextBook(), earlierChoice: { _ in nil })
        return Rig(db: db, url: url, workspaceID: wsID, cases: cases, files: files, contexts: contexts,
                   procedures: CaseProcedureService(caseFiles: files, contexts: contexts, now: { now }))
    }

    static func indianMatter(_ r: Rig) async throws -> UUID {
        let p = ProcedureLoader.pinned(ProcedurePackTests.india, at: ProcedurePackTests.today)
        return try await r.cases.createCase(workspaceID: r.workspaceID, title: "Harbour Traders v Wells Logistics", context: p, actor: "Adv. Rao", at: Date()).id
    }

    static func ewInvestigation(_ r: Rig, secondary: [CaseJurisdictionRef] = []) async throws -> UUID {
        let p = ProcedureLoader.pinned(ProcedurePackTests.ew("GB-ENG", secondary: secondary), at: ProcedurePackTests.today)
        return try await r.cases.createCase(workspaceID: r.workspaceID, title: "Invoice date dispute", context: p, actor: "DS Hart", at: Date()).id
    }

    static let order = ProcedurePack.day(2026, 12, 3)

    // MARK: Acceptance example

    @Test("Acceptance: the same Indian matter in Hindi and English keeps matter id, CNR, event history, authority and workflow; an England-and-Wales investigation beside it loads its enquiry vocabulary, action register and return-for-review independently")
    func acceptanceExample() async throws {
        let r = try await Self.rig()
        let matter = try await Self.indianMatter(r)
        let cnr = try await r.procedures.addMatterReference(caseID: matter, field: "cnr", value: "DLHC010012342019", actor: "Adv. Rao")
        #expect(cnr.formatHint == nil)
        _ = try await r.procedures.addMatterReference(caseID: matter, field: "courtCaseNumber", value: "CS(COMM) 412/2025", actor: "Adv. Rao")
        _ = try await r.procedures.addMatterReference(caseID: matter, field: "partyName", value: "Harbour Traders Pvt. Ltd.", actor: "Adv. Rao")
        let hearing = try await r.procedures.addHearing(caseID: matter, date: ProcedurePack.day(2026, 12, 3), dateText: "03.12.2026", source: "Cause list of 3 December 2026",
                                                        purpose: "Admission", actor: "Clerk Iyer")
        let order = try await r.procedures.addOrder(caseID: matter, hearingID: hearing, orderDate: Self.order, dateText: "03.12.2026", source: "Order of 3 December 2026, para 4",
                                                    summary: "Written statement within 30 days", actor: "Clerk Iyer")
        _ = try await r.procedures.calculateReminder(caseID: matter, orderID: order, days: 30, actor: "Clerk Iyer")
        _ = try await r.procedures.confirmDeadline(caseID: matter, subjectID: order, date: ProcedurePack.day(2027, 1, 2), authority: "Order of 3 December 2026, para 4", actor: "Adv. Rao")

        // The England-and-Wales investigation beside it.
        let inv = try await Self.ewInvestigation(r)
        let enquiry = try await r.procedures.openEnquiry(caseID: inv, question: "When was the invoice really issued?", whyItMatters: "The witness disputes the invoice date",
                                                         responsible: "DS Hart", actor: "DS Hart")
        let a1 = try await r.procedures.raiseAction(caseID: inv, enquiryID: enquiry, title: "Obtain the original invoice", purpose: "Check the date on the original",
                                                    expectedResult: "The original or its absence", allocateTo: "DC Patel", actor: "DS Hart")
        let res = try await r.procedures.returnAction(caseID: inv, actionID: a1, outcome: .successful, summary: "Original obtained, dated 4 March",
                                                      examined: [CaseExaminedInput(kind: "task", id: enquiry.uuidString)], actor: "DC Patel")
        try await r.procedures.reviewReturn(caseID: inv, actionID: a1, revision: res.revision, accept: false, rationale: "Say who supplied it", actor: "DS Hart")

        struct Snapshot: Equatable { let packID: String?; let version: String?; let revision: Int; let records: [UUID]; let fields: [[String: String]]; let dates: [String]; let authority: [String?] }
        func snap() async throws -> Snapshot {
            let s = try await r.procedures.state(caseID: matter)
            let recs = try await r.procedures.activeRecords(caseID: matter)
            let ds = try await r.procedures.dates(caseID: matter)
            return Snapshot(packID: s.resolution.pack?.packID, version: s.resolution.pack?.version, revision: s.contextRevision, records: recs.map(\.id),
                            fields: recs.map(\.fields), dates: ds.map { "\($0.kind.rawValue)|\($0.date.timeIntervalSince1970)|\($0.purpose)" }, authority: ds.map(\.authority))
        }
        let english = try await L10n.withLanguage(.en) { try await snap() }
        let hindi = try await L10n.withLanguage(.hi) { try await snap() }
        #expect(english == hindi, "Hindi changes the labels only")
        #expect(english.packID == ProcedurePacksBundled.indiaCourtLinkedID && english.records.contains(cnr.id))
        #expect(english.fields.contains { $0["field"] == "cnr" && $0["value"] == "DLHC010012342019" })
        #expect(english.authority.contains("Order of 3 December 2026, para 4"))
        let labelEN = L10n.withLanguage(.en) { ProcedurePacksBundled.indiaCourtLinkedMatter.spec("lawyer.litigation")?.field("cnr")?.label.text }
        let labelHI = L10n.withLanguage(.hi) { ProcedurePacksBundled.indiaCourtLinkedMatter.spec("lawyer.litigation")?.field("cnr")?.label.text }
        #expect(labelEN == "CNR (optional)" && labelHI != labelEN && labelHI?.contains("CNR") == true, "the label is translated, the official term kept: \(labelHI ?? "")")
        // The event history of the matter: the case log, unchanged by the language.
        let logEN = try await L10n.withLanguage(.en) { try await r.files.file.actions(caseID: matter).map(\.id) }
        let logHI = try await L10n.withLanguage(.hi) { try await r.files.file.actions(caseID: matter).map(\.id) }
        #expect(logEN == logHI && logEN.count >= 7)

        // The investigation loads its own procedure, vocabulary, register and review cycle — and nothing of the matter's.
        let sInv = try await r.procedures.state(caseID: inv)
        #expect(sInv.resolution.pack?.packID == ProcedurePacksBundled.englandWalesID)
        #expect(sInv.resolution.spec?.terms.first { $0.id == "enquiry" }?.official == "Line of enquiry")
        let reg = try await r.procedures.register(caseID: inv)
        #expect(reg.count == 1 && reg[0].actions.map(\.id) == [a1] && reg[0].actions[0].stage == .returnedForRevision)
        #expect(try await r.procedures.register(caseID: matter).isEmpty)
        #expect(try await r.procedures.activeRecords(caseID: inv).allSatisfy { $0.packID == ProcedurePacksBundled.englandWalesID })
        await #expect(throws: CaseProcedureError.self, "an England-and-Wales case has no CNR") {
            _ = try await r.procedures.addMatterReference(caseID: inv, field: "cnr", value: "DLHC010012342019", actor: "DS Hart")
        }
    }

    // MARK: Dates

    @Test("Supplied, calculated and confirmed dates stay distinct: the reminder shows its basis, a correction needs and keeps its reason, only a person confirms, and the ledger refuses edits and a basis-less reminder")
    func threeKindsOfDate() async throws {
        let r = try await Self.rigged()
        let matter = try await Self.indianMatter(r)
        let order = try await r.procedures.addOrder(caseID: matter, orderDate: Self.order, dateText: "03.12.2026", source: "Order, para 4",
                                                    summary: "Reply within 30 days", actor: "Clerk Iyer")
        let reminder = try await r.procedures.calculateReminder(caseID: matter, orderID: order, days: 30, actor: "Clerk Iyer")
        var set = try await r.procedures.dateSet(caseID: matter, subjectID: order)
        #expect(set.supplied.count == 1 && set.supplied[0].dateText == "03.12.2026" && set.supplied[0].sourceRef == "Order, para 4")
        let calc = try #require(set.currentReminder)
        #expect(calc.id == reminder && calc.ruleID == "in.cl.reminder" && calc.ruleVersion?.hasPrefix(ProcedurePacksBundled.indiaCourtLinkedMatter.version) == true)
        let basis = L10n.withLanguage(.en) { calc.basisText } ?? ""
        #expect(basis.contains("30 days after the order dated 03.12.2026") && basis.contains("A reminder only"), "\(basis)")
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Kolkata") ?? .gmt
        #expect(calc.date == cal.date(byAdding: .day, value: 30, to: Self.order))
        #expect(set.confirmed.isEmpty, "a calculated reminder is never a deadline")
        // A correction without a reason is refused; with one it is a new row naming the old; the old stays.
        await #expect(throws: CaseProcedureError.self) {
            _ = try await r.procedures.correctReminder(caseID: matter, reminderID: reminder, to: ProcedurePack.day(2027, 1, 9), basis: "Court vacation", reason: " ", actor: "Clerk Iyer")
        }
        let corrected = try await r.procedures.correctReminder(caseID: matter, reminderID: reminder, to: ProcedurePack.day(2027, 1, 9),
                                                               basis: "30 days, extended by the winter vacation notice", reason: "The court was closed 25 Dec – 1 Jan", actor: "Clerk Iyer")
        set = try await r.procedures.dateSet(caseID: matter, subjectID: order)
        #expect(set.calculatedHistory.map(\.id) == [reminder, corrected] && set.currentReminder?.id == corrected)
        #expect(set.calculatedHistory[1].correctsID == reminder && set.calculatedHistory[1].reason == "The court was closed 25 Dec – 1 Jan")
        #expect(try await r.files.file.actions(caseID: matter).contains { $0.action == "procedureDateCorrected" && $0.detail == "The court was closed 25 Dec – 1 Jan" })
        // Only a person confirms.
        await #expect(throws: CaseProcedureError.automatedConfirmation) {
            _ = try await r.procedures.confirmDeadline(caseID: matter, subjectID: order, date: ProcedurePack.day(2027, 1, 9), authority: "Order", actor: CaseMapRepository.appActor)
        }
        await #expect(throws: CaseProcedureError.self) {
            _ = try await r.procedures.confirmDeadline(caseID: matter, subjectID: order, date: ProcedurePack.day(2027, 1, 9), authority: "  ", actor: "Adv. Rao")
        }
        _ = try await r.procedures.confirmDeadline(caseID: matter, subjectID: order, date: ProcedurePack.day(2027, 1, 9), authority: "Order of 3 December 2026, para 4", actor: "Adv. Rao")
        set = try await r.procedures.dateSet(caseID: matter, subjectID: order)
        #expect(set.supplied.count == 1 && set.calculatedHistory.count == 2 && set.confirmed.count == 1)
        #expect(set.confirmed[0].confirmedBy == "Adv. Rao" && set.confirmed[0].authority == "Order of 3 December 2026, para 4")
        #expect(set.supplied[0].date == Self.order, "the supplied date is never moved")
        // The ledger itself: no edit, no basis-less reminder, no reasonless correction, no confirmation without a person.
        await #expect(throws: (any Error).self) { try await r.db.exec("UPDATE case_procedure_dates SET date_value = 0 WHERE id = ?;", [.uuid(reminder)]) }
        await #expect(throws: (any Error).self) { try await r.db.exec("DELETE FROM case_procedure_dates WHERE id = ?;", [.uuid(reminder)]) }
        let ins = "INSERT INTO case_procedure_dates (id, case_id, date_kind, purpose, date_value, basis, rule_id, corrects_id, reason, confirmed_by, source_ref, words_sha256, time_zone, actor, recorded_at) VALUES (?,?,?,?,1,?,?,?,?,?,?,?,'UTC','x',1);"
        let w = String(repeating: "0", count: 64)
        await #expect(throws: (any Error).self) { try await r.db.exec(ins, [.uuid(UUID()), .uuid(matter), .text("calculated"), .text("reminder"), .null, .text("r"), .null, .null, .null, .null, .text(w)]) }
        await #expect(throws: (any Error).self) { try await r.db.exec(ins, [.uuid(UUID()), .uuid(matter), .text("calculated"), .text("reminder"), .text("b"), .null, .uuid(reminder), .null, .null, .null, .text(w)]) }
        await #expect(throws: (any Error).self) { try await r.db.exec(ins, [.uuid(UUID()), .uuid(matter), .text("confirmed"), .text("deadline"), .null, .null, .null, .null, .text(" "), .null, .text(w)]) }
        await #expect(throws: (any Error).self) { try await r.db.exec(ins, [.uuid(UUID()), .uuid(matter), .text("supplied"), .text("orderDate"), .null, .null, .null, .null, .null, .null, .text(w)]) }
    }

    static func rigged() async throws -> Rig { try await rig() }

    // MARK: Enquiries and actions

    @Test("Returning one action leaves its enquiry open; only the responsible person (or their decision recorded with its source) disposes of it; open actions need an exception; a reopening keeps the earlier disposition; the decision log lists them")
    func enquiryStaysOpen() async throws {
        let r = try await Self.rig()
        let inv = try await Self.ewInvestigation(r)
        let e = try await r.procedures.openEnquiry(caseID: inv, question: "Who changed the delivery date?", whyItMatters: "Two accounts disagree",
                                                   competingAccount: "The driver says 5 March", responsible: "DS Hart", actor: "DS Hart")
        let a1 = try await r.procedures.raiseAction(caseID: inv, enquiryID: e, title: "Interview the driver", purpose: "Hear the account", expectedResult: "A statement", actor: "DS Hart")
        let a2 = try await r.procedures.raiseAction(caseID: inv, enquiryID: e, title: "Obtain the gate log", purpose: "Times at the gate", expectedResult: "The log", allocateTo: "DC Patel", actor: "DS Hart")
        var reg = try #require(try await r.procedures.register(caseID: inv).first)
        #expect(reg.actions.map(\.stage) == [.raised, .allocated])
        try await r.procedures.allocateAction(caseID: inv, actionID: a1, to: "DC Patel", actor: "DS Hart")
        let res = try await r.procedures.returnAction(caseID: inv, actionID: a1, outcome: .successful, summary: "Statement taken",
                                                      examined: [CaseExaminedInput(kind: "task", id: e.uuidString)], actor: "DC Patel")
        reg = try #require(try await r.procedures.register(caseID: inv).first)
        #expect(reg.actions.first { $0.id == a1 }?.stage == .returned && reg.isOpen, "returned, not closed")
        try await r.procedures.reviewReturn(caseID: inv, actionID: a1, revision: res.revision, accept: true, rationale: "Complete", actor: "DS Hart")
        reg = try #require(try await r.procedures.register(caseID: inv).first)
        #expect(reg.actions.first { $0.id == a1 }?.stage == .reviewed && reg.actions.first { $0.id == a1 }?.isOpen == false)
        #expect(reg.isOpen && reg.openActionCount == 1, "one action returned and reviewed: the enquiry stays open")
        // Not the responsible person, no source: refused. Responsible with an action still open: refused, naming it.
        await #expect(throws: CaseProcedureError.notResponsible("DS Hart")) {
            _ = try await r.procedures.recordDisposition(caseID: inv, enquiryID: e, outcome: .supports, rationale: "r", materialReviewed: "m", actor: "DC Patel")
        }
        await #expect(throws: CaseProcedureError.stillOpen(["Obtain the gate log"])) {
            _ = try await r.procedures.recordDisposition(caseID: inv, enquiryID: e, outcome: .supports, rationale: "r", materialReviewed: "m", actor: "DS Hart")
        }
        // A decision made elsewhere, recorded by someone else with its source and an exception for the open action.
        let d = try await r.procedures.recordDisposition(caseID: inv, enquiryID: e, outcome: .challenges, rationale: "The statement and the invoice disagree",
                                                         materialReviewed: "Driver's statement; invoice", remainingUncertainty: "Gate log not seen",
                                                         decisionSource: "Email from DS Hart, 9 Dec 2026", exceptions: [a2: "The gate log was overwritten"], actor: "DC Patel")
        reg = try #require(try await r.procedures.register(caseID: inv).first)
        #expect(!reg.isOpen && reg.disposition?.id == d && reg.disposition?.decidedBy == "DS Hart" && reg.disposition?.decisionSource == "Email from DS Hart, 9 Dec 2026")
        #expect(reg.disposition?.actor == "DC Patel", "the person who recorded it is kept apart from the decision-maker")
        await #expect(throws: CaseProcedureError.alreadyDisposed) {
            _ = try await r.procedures.recordDisposition(caseID: inv, enquiryID: e, outcome: .supports, rationale: "r", materialReviewed: "m", actor: "DS Hart")
        }
        // A new statement reopens it; the earlier disposition stays.
        _ = try await r.procedures.reopenEnquiry(caseID: inv, enquiryID: e, reason: "A new witness statement", actor: "DS Hart")
        reg = try #require(try await r.procedures.register(caseID: inv).first)
        #expect(reg.isOpen && reg.disposition == nil)
        let log = try await r.procedures.decisionLog(caseID: inv)
        #expect(log.map(\.kind) == ["enquiryDisposition", "enquiryReopened"] && log.first?.id == d)
        _ = try await r.procedures.recordDecision(caseID: inv, decision: "Do not arrest at this stage", reason: "No risk of flight", actor: "DS Hart")
        await #expect(throws: CaseProcedureError.self, "a decision by someone else needs its source") {
            _ = try await r.procedures.recordDecision(caseID: inv, decision: "x", reason: "y", decidedBy: "DCI Moss", actor: "DS Hart")
        }
        #expect(try await r.procedures.decisionLog(caseID: inv).count == 3)
    }

    @Test("A partial return stays linked to its existing evidence request and shows the expected item still missing; the enquiry stays open")
    func partialReturnLinksToRequest() async throws {
        let r = try await Self.rig()
        let inv = try await Self.ewInvestigation(r)
        let doc = try await CaseFileTestSources.seedPassage(r.db, cases: r.cases, caseID: inv, name: "statement-jan.pdf", text: "Statement for January 2026.")
        let analysis = InvestigationAnalysisRepository(database: r.db)
        let req = try await analysis.createRequest(caseID: inv, details: EvidenceRequestDetails(description: "Bank statements", custodian: "Northbank",
                                                   items: [EvidenceRequestItemSpec(label: "January 2026"), EvidenceRequestItemSpec(label: "February 2026")]),
                                                   actor: "DS Hart", at: Date())
        let items = try await analysis.items(requestID: req.id)
        _ = try await analysis.linkReceipt(requestID: req.id, itemID: items[0].id, sourceVersionID: doc.version, knowledgeObjectID: doc.object, origin: .manual,
                                           note: nil, actor: "DC Patel", at: Date())
        let e = try await r.procedures.openEnquiry(caseID: inv, question: "Where did the money go?", whyItMatters: "Payments", responsible: "DS Hart", actor: "DS Hart")
        let a = try await r.procedures.raiseAction(caseID: inv, enquiryID: e, title: "Obtain the statements", purpose: "Trace", expectedResult: "Two statements",
                                                   allocateTo: "DC Patel", actor: "DS Hart")
        try await r.procedures.linkRequest(caseID: inv, actionID: a, requestID: req.id, actor: "DS Hart")
        let res = try await r.procedures.returnAction(caseID: inv, actionID: a, outcome: .partial, summary: "January received; February outstanding",
                                                      examined: [.source(doc.version)], actor: "DC Patel")
        #expect(res.outcome == .partial && res.inputs.contains { $0.kind == "request" && $0.id.lowercased() == req.id.uuidString.lowercased() })
        let reg = try #require(try await r.procedures.register(caseID: inv).first)
        let row = try #require(reg.actions.first)
        #expect(row.requestIDs == [req.id] && row.missingItems == ["February 2026"] && row.latestOutcome == .partial && row.stage == .returned)
        #expect(reg.isOpen)
    }

    @Test("Map and register: the same enquiry and action ids and the same open-action counts, after a restart (the ledger reopened with new services)")
    func mapAndListAgreeAfterRestart() async throws {
        let first = try await Self.rig()
        let inv = try await Self.ewInvestigation(first)
        let e1 = try await first.procedures.openEnquiry(caseID: inv, question: "Q1", whyItMatters: "W1", responsible: "DS Hart", actor: "DS Hart")
        let e2 = try await first.procedures.openEnquiry(caseID: inv, question: "Q2", whyItMatters: "W2", responsible: "DS Hart", actor: "DS Hart")
        let a = try await first.procedures.raiseAction(caseID: inv, enquiryID: e1, title: "A1", purpose: "P", expectedResult: "R", allocateTo: "DC Patel", actor: "DS Hart")
        _ = try await first.procedures.raiseAction(caseID: inv, enquiryID: e1, title: "A2", purpose: "P", expectedResult: "R", actor: "DS Hart")
        _ = try await first.procedures.raiseAction(caseID: inv, enquiryID: e2, title: "A3", purpose: "P", expectedResult: "R", actor: "DS Hart")
        let res = try await first.procedures.returnAction(caseID: inv, actionID: a, outcome: .successful, summary: "Done",
                                                          examined: [CaseExaminedInput(kind: "task", id: e1.uuidString)], actor: "DC Patel")
        try await first.procedures.reviewReturn(caseID: inv, actionID: a, revision: res.revision, accept: true, rationale: "OK", actor: "DS Hart")
        // Restart: a new connection to the same file, new services.
        let r = try await Self.rig(at: first.url)
        let reg = try await r.procedures.register(caseID: inv)
        let load = await caseMapLoad(r.fixture(inv), caseID: inv)
        let projection = try #require(load.projection)
        let taskNodes = Dictionary(projection.nodes.filter { $0.id.kind == .task }.map { ($0.id.recordID, $0) }, uniquingKeysWith: { a, _ in a })
        for enquiry in reg {
            let key = enquiry.id.uuidString.lowercased()
            #expect(taskNodes[key] != nil, "the enquiry is on the map under its own id")
            #expect(taskNodes[key]?.workOpen == enquiry.isOpen)
            let children = projection.links.filter { $0.type == .derivedFrom && $0.to.kind == .task && $0.to.recordID == key }.map(\.from.recordID)
            #expect(Set(children) == Set(enquiry.actions.map { $0.id.uuidString.lowercased() }), "the same actions")
            let openOnMap = children.filter { taskNodes[$0]?.workOpen == true }.count
            #expect(openOnMap == enquiry.openActionCount, "\(enquiry.question): map \(openOnMap), register \(enquiry.openActionCount)")
        }
        #expect(reg.map(\.openActionCount).sorted() == [1, 1])
    }

    // MARK: Switching, general workflow, outdated, cross-border

    @Test("A jurisdiction switch on a live case explains the pack-specific consequences before it is recorded (fields, requirements, date rules, outputs; issued documents untouched), then records a versioned decision with the new pack pinned; earlier records stay")
    func switchExplainsBeforeCommitting() async throws {
        let r = try await Self.rig()
        let matter = try await Self.indianMatter(r)
        _ = try await r.procedures.addMatterReference(caseID: matter, field: "cnr", value: "DLHC010012342019", actor: "Adv. Rao")
        let to = ProcedureLoader.pinned(CaseContextProposal(personaID: "lawyer", assignmentID: "lawyer.litigation", country: "FR"), at: ProcedurePackTests.today)
        let preview = try await L10n.withLanguage(.en) { try await r.contexts.preview(caseID: matter, to: to) }
        let text = preview.lines.map(\.text).joined(separator: "\n")
        #expect(text.contains("Before: India — court-linked matter, edition 2026.12-pilot.1") && text.contains("After: General workflow — no country-specific procedure for France / Litigation."), "\(text)")
        #expect(text.contains("Fields that disappear") && text.contains("CNR (optional)"))
        #expect(text.contains("Requirements that stop applying") && text.contains("(Official requirement)"))
        #expect(text.contains("Date rules that stop applying") && text.contains("Procedure outputs no longer offered: Hearings and orders chronology"))
        #expect(preview.lines.contains { $0.area == CaseContextPreview.unchangedArea }, "evidence, scope and access are named as unchanged")
        #expect(try await r.contexts.history(caseID: matter).count == 1, "the preview records nothing")
        let changed = try await r.contexts.change(caseID: matter, expectedRevision: 1, to: to, reason: "The dispute moved to Paris", actor: "Adv. Rao")
        #expect(changed.revision == 2 && changed.packID == nil && changed.country == "FR")
        let s = try await r.procedures.state(caseID: matter)
        #expect(s.resolution.isGeneral && s.contextRevision == 2)
        #expect(try await r.procedures.activeRecords(caseID: matter).contains { $0.field("value") == "DLHC010012342019" && $0.packID == ProcedurePacksBundled.indiaCourtLinkedID },
                "records keep the pack they were made under")
        // Back to India: the preview names what appears.
        let back = ProcedureLoader.pinned(ProcedurePackTests.india, at: ProcedurePackTests.today)
        let p2 = try await L10n.withLanguage(.en) { try await r.contexts.preview(caseID: matter, to: back) }.lines.map(\.text).joined(separator: "\n")
        #expect(p2.contains("Fields that appear") && p2.contains("Requirements that start to apply") && p2.contains("Date rules that start to apply"))
    }

    @Test("A report issued earlier still verifies against its receipt after the interface language, the country and the pack change: the file's digest matches the recorded one, its procedure line is the one it was issued with, the chain verifies")
    func issuedReportStillVerifies() async throws {
        let r = try await Self.rig()
        let matter = try await Self.indianMatter(r)
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("cs4-out-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let outputs = CaseOutputService(database: r.db, caseFiles: r.files, custody: { _ in [] }, pendingDirectory: temp.appendingPathComponent("pending", isDirectory: true))
        let issuedLine = try await r.procedures.state(caseID: matter).englishStatement
        let pkg = try await outputs.prepare(caseID: matter, kind: .caseFileReport, route: .file, actor: "Adv. Rao") {
            CaseFileDocuments.caseFileReport($0, by: "Adv. Rao", procedure: issuedLine)
        }
        #expect(pkg.text.contains("Procedure: \(issuedLine)") && issuedLine.contains("India — court-linked matter"))
        let url = temp.appendingPathComponent("Matter report.md")
        let receipt = await outputs.write(pkg, to: url)
        #expect(receipt.status == .written && receipt.recorded)
        // Language, country and pack change afterwards.
        let to = ProcedureLoader.pinned(ProcedurePackTests.ew("GB-ENG", assignment: "investigator.internal"), at: ProcedurePackTests.today)
        let after = try await L10n.withLanguage(.hi) {
            try await r.contexts.change(caseID: matter, expectedRevision: 1, to: to, reason: "Moved to the London office", actor: "Adv. Rao")
        }
        #expect(after.packID == ProcedurePacksBundled.englandWalesID)
        #expect(try await r.procedures.state(caseID: matter).englishStatement != issuedLine)
        // Verify the bytes issued then: digest and recorded receipt; the text still carries the original line.
        let bytes = try Data(contentsOf: url)
        let record = try #require(try await outputs.outputs(caseID: matter).first)
        #expect(StudioRecordRepository.sha256(bytes) == record.fileSHA256 && record.fileSHA256 == receipt.fileSHA256)
        #expect(String(decoding: bytes, as: UTF8.self).contains("Procedure: \(issuedLine)"))
        let chain = AuditChainService(database: r.db, secret: Data("cs4-test".utf8), eventProvider: { try await CaseAuditSources.events(r.db) })
        #expect(try await chain.seal() > 0)
        #expect(try await chain.verify().isIntact)
    }

    @Test("An unimplemented jurisdiction (France + lawyer): created and shown as general; a hearing is refused until the limitation is seen, then recorded as general work; a calculated reminder is not offered")
    func unimplementedJurisdictionDisclosed() async throws {
        let r = try await Self.rig()
        let fr = ProcedureLoader.pinned(CaseContextProposal(personaID: "lawyer", assignmentID: "lawyer.litigation", country: "FR"), at: ProcedurePackTests.today)
        #expect(fr.packID == nil)
        let c = try await r.cases.createCase(workspaceID: r.workspaceID, title: "Dupont c. Martin", context: fr, actor: "Me Laurent", at: Date()).id
        let s = try await L10n.withLanguage(.en) { try await r.procedures.state(caseID: c) }
        #expect(s.statement.hasPrefix("General workflow — no country-specific procedure for France / Litigation."))
        #expect(try await r.procedures.disclosure(caseID: c, packID: ProcedurePacksBundled.indiaCourtLinkedID) == s.statement)
        do {
            _ = try await L10n.withLanguage(.en) {
                try await r.procedures.addHearing(caseID: c, date: Self.order, dateText: "3 décembre 2026", source: "Convocation", purpose: "Mise en état", actor: "Me Laurent")
            }
            Issue.record("the limitation must be disclosed before the action")
        } catch CaseProcedureError.disclosureRequired(let text) { #expect(text == s.statement) }
        #expect(try await pcount(r.db, "SELECT COUNT(*) FROM case_procedure_records WHERE case_id = ?;", [.uuid(c)]) == 0, "nothing recorded before the disclosure")
        let h = try await r.procedures.addHearing(caseID: c, date: Self.order, dateText: "3 décembre 2026", source: "Convocation", purpose: "Mise en état",
                                                  acknowledgedGeneral: true, actor: "Me Laurent")
        let rec = try #require(try await r.procedures.activeRecords(caseID: c).first { $0.id == h })
        #expect(rec.packID == nil && rec.packVersion == nil, "recorded as general work, no pack")
        await #expect(throws: CaseProcedureError.self) { _ = try await r.procedures.calculateReminder(caseID: c, orderID: h, days: 15, actor: "Me Laurent") }
    }

    @Test("An outdated pack (its review date passed) falls back to the general workflow and discloses the limitation before the affected action; nothing is recorded until acknowledged")
    func expiredPackDisclosedBeforeAction() async throws {
        let r0 = try await Self.rig()
        let matter = try await Self.indianMatter(r0)
        let r = try await Self.rig(at: r0.url, now: ProcedurePack.day(2027, 8, 1))
        let s = try await L10n.withLanguage(.en) { try await r.procedures.state(caseID: matter) }
        guard case .general(.outdated(_, _, .reviewOverdue)) = s.resolution else { Issue.record("\(s.resolution)"); return }
        #expect(s.statement.contains("its review was due on"))
        await #expect(throws: CaseProcedureError.disclosureRequired(s.statement)) {
            _ = try await L10n.withLanguage(.en) { try await r.procedures.addMatterReference(caseID: matter, field: "cnr", value: "DLHC010012342019", actor: "Adv. Rao") }
        }
        #expect(try await pcount(r.db, "SELECT COUNT(*) FROM case_procedure_records WHERE case_id = ?;", [.uuid(matter)]) == 0)
        await #expect(throws: CaseProcedureError.self) {
            _ = try await r.procedures.calculateReminder(caseID: matter, orderID: UUID(), days: 30, actor: "Adv. Rao")
        }
        let ack = try await r.procedures.addMatterReference(caseID: matter, field: "cnr", value: "DLHC010012342019", acknowledgedGeneral: true, actor: "Adv. Rao")
        #expect(try await r.procedures.activeRecords(caseID: matter).first { $0.id == ack.id }?.packID == nil)
        // The case keeps its pinned edition; only its use stopped.
        #expect(try await r.contexts.resolve(caseID: matter).context?.packVersion == ProcedurePacksBundled.indiaCourtLinkedMatter.version)
    }

    @Test("Cross-border: an England case with obligations in India shows the overlap and waits; a person's recorded decision (administer) lets the England pack apply with the overlap disclosed; a new context revision needs a new decision")
    func crossBorderRequiresDecision() async throws {
        let r = try await Self.rig()
        let inv = try await Self.ewInvestigation(r, secondary: [CaseJurisdictionRef(id: "iso3166-2:IN-MH", kind: "subdivision", secondary: true, label: "IN-MH")])
        var s = try await r.procedures.state(caseID: inv)
        #expect(s.resolution.undecidedOverlaps.map(\.jurisdiction) == ["IN-MH"])
        await #expect(throws: CaseProcedureError.self, "the enquiry structure waits for the decision") {
            _ = try await r.procedures.openEnquiry(caseID: inv, question: "Q", whyItMatters: "W", responsible: "DS Hart", actor: "DS Hart")
        }
        _ = try await r.procedures.decideOverlap(caseID: inv, choice: .followPrimaryPack, reason: "The Mumbai obligations are handled by our Indian counsel", actor: "DS Hart")
        s = try await L10n.withLanguage(.en) { try await r.procedures.state(caseID: inv) }
        #expect(s.resolution.pack?.packID == ProcedurePacksBundled.englandWalesID && s.statement.contains("Not covered, handled by hand: IN-MH"))
        _ = try await r.procedures.openEnquiry(caseID: inv, question: "Q", whyItMatters: "W", responsible: "DS Hart", actor: "DS Hart")
        #expect(try await r.procedures.decisionLog(caseID: inv).contains { $0.kind == "overlapDecision" && $0.decidedBy == "DS Hart" })
        // A new context revision (another secondary obligation) needs a new decision.
        var p = try #require(try await r.contexts.resolve(caseID: inv).context).proposal
        p.jurisdictions.append(CaseJurisdictionRef(id: "iso3166-2:FR-75", kind: "subdivision", secondary: true, label: "FR-75"))
        _ = try await r.contexts.change(caseID: inv, expectedRevision: 1, to: p, reason: "A Paris supplier", actor: "DS Hart")
        #expect(try await r.procedures.state(caseID: inv).resolution.undecidedOverlaps.count == 2)
    }

    // MARK: Schema, seal, erasure

    @Test("v234 → v235: the two tables, their guards and tombstone triggers, append-only registration and the inventory; existing cases untouched")
    func migrationV235() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 234)
        let ws = UUID(), old = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,1,1);", [.uuid(ws), .text("WS")])
        try await db.exec("INSERT INTO investigation_cases (id, workspace_id, title, status, revision, actor, created_at, updated_at) VALUES (?,?,'Old','open',1,'Ada',1,1);",
                          [.uuid(old), .uuid(ws)])
        try await SchemaMigrations.migrate(db)
        #expect(try await db.currentUserVersion() == SchemaMigrations.latestVersion)
        #expect(SchemaMigrations.createdTables(inMigration: 235) == ["case_procedure_records", "case_procedure_dates"])
        for t in ["case_procedure_records", "case_procedure_dates"] {
            #expect(try await pcount(db, "SELECT COUNT(*) FROM \(t);") == 0)
            #expect(try await pcount(db, "SELECT COUNT(*) FROM append_only_logs WHERE table_name = ?;", [.text(t)]) == 1)
            #expect(CaseDataInventory.entry(t)?.lifecycle == .caseID)
            #expect(try await pcount(db, "SELECT COUNT(*) FROM sqlite_master WHERE type = 'trigger' AND name = ?;", [.text("audit_seal_tombstone_\(t)")]) == 1)
        }
        #expect(try await db.withSavepoint("inv") { d in try CaseDataInventory.unregistered(d) }.isEmpty)
        let sha = String(repeating: "a", count: 64)
        await #expect(throws: (any Error).self, "the case must exist") {
            try await db.exec("INSERT INTO case_procedure_records (id, case_id, record_kind, fields_sha256, actor, recorded_at) VALUES (?,?,'decision',?,'x',1);",
                              [.uuid(UUID()), .uuid(UUID()), .text(sha)])
        }
        let id = UUID()
        try await db.exec("INSERT INTO case_procedure_records (id, case_id, record_kind, fields_sha256, actor, recorded_at) VALUES (?,?,'decision',?,'x',1);",
                          [.uuid(id), .uuid(old), .text(sha)])
        await #expect(throws: (any Error).self) { try await db.exec("UPDATE case_procedure_records SET record_kind = 'order' WHERE id = ?;", [.uuid(id)]) }
        await #expect(throws: (any Error).self) { try await db.exec("UPDATE case_procedure_records SET fields_json = '{}' WHERE id = ?;", [.uuid(id)]) }
        await #expect(throws: (any Error).self) { try await db.exec("DELETE FROM case_procedure_records WHERE id = ?;", [.uuid(id)]) }
        await #expect(throws: (any Error).self, "a withdrawal needs a reason") {
            try await db.exec("INSERT INTO case_procedure_records (id, case_id, record_kind, supersedes_id, fields_sha256, actor, recorded_at) VALUES (?,?,'withdrawal',?,?,'x',1);",
                              [.uuid(UUID()), .uuid(old), .uuid(id), .text(sha)])
        }
        #expect(try await MigrationFaultHarness.integrityOK(db))
    }

    @Test("Every record and date is in the case log, has its before/after copy and is sealed (as caseAction, with its words' digests): the chain verifies, the case's own check counts them, a tampered sealed field breaks it")
    func sealedAndErased() async throws {
        let r = try await Self.rig()
        let matter = try await Self.indianMatter(r)
        let party = try await r.procedures.addMatterReference(caseID: matter, field: "partyName", value: "Ravi Menon", actor: "Adv. Rao")
        let order = try await r.procedures.addOrder(caseID: matter, orderDate: Self.order, dateText: "03.12.2026", source: "Order", summary: "Notice to Ravi Menon", actor: "Adv. Rao")
        #expect(try await r.files.file.actions(caseID: matter).filter { $0.action == "procedureRecorded" }.count == 2)
        #expect(try await pcount(r.db, "SELECT COUNT(*) FROM case_record_revisions WHERE case_id = ? AND record_kind IN ('procedureRecord','procedureDate');", [.uuid(matter)]) >= 3)
        let chain = AuditChainService(database: r.db, secret: Data("cs4-seal".utf8), eventProvider: { try await CaseAuditSources.events(r.db) })
        #expect(try await chain.seal() > 0)
        #expect(try await chain.verify().isIntact)
        for id in [party.id, order] { #expect(try await pcount(r.db, "SELECT COUNT(*) FROM audit_chain WHERE source = 'caseAction' AND event_id IN (?, ?);", [.text(id.uuidString), .text(id.uuidString.lowercased())]) == 1) }
        let check = try await chain.checkCase { AuditChainService.names(case: matter, $0) }
        #expect(check.isIntact && check.waiting == 0)
        // Tamper with a sealed fixed field.
        try await r.db.exec("DROP TRIGGER IF EXISTS case_procedure_records_fixed;")
        try await r.db.exec("UPDATE case_procedure_records SET decided_by = 'Someone' WHERE id = ?;", [.uuid(order)])
        #expect(try await !chain.verify().isIntact)
    }
}
