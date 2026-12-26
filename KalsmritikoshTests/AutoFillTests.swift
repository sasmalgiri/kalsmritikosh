//
//  AutoFillTests.swift
//  KalsmritikoshTests
//
//  Owner 2026-12-06 — "Auto-fill this case": one press puts what was found in the case's documents into the chronology and
//  Money, each item marked until accepted; a run is undone through the records' own withdraw; nothing is added twice.
//  Runs the real app (booted on a temporary ledger) without AI, so the app's own rules are what is found.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Auto-fill this case", .serialized)
struct AutoFillTests {

    @Test("One press fills the chronology and Money from the case's documents, marked not reviewed; a second press adds nothing twice; accept keeps an item through undo; undo withdraws the rest; the report prints the mark", .timeLimit(.minutes(10)))
    func autoFillAcceptUndo() async throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("autofill-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let state = await AppState(bookmarks: BookmarkStore(ephemeral: true))
        await state.boot(databaseURL: temp.appendingPathComponent("af.sqlite"))
        guard case .ready = await state.phase, let ingest = await state.ingest, let db = await state.database,
              let sources = await state.workspaceSourceCoordinator, let cases = await state.investigationCases,
              let intake = await state.investigationWorkspaceIntake, let files = await state.caseFiles else {
            Issue.record("AppState did not boot"); await state.shutdown(); return
        }
        let doc = temp.appendingPathComponent("payments-memo.txt")
        try """
        Payments memo

        On 4 March 2026 Harbour Supplies Ltd paid Northside Roofing Ltd USD 1,000 for invoice INV-77.
        On 9 March 2026 Harbour Supplies Ltd paid Northside Roofing Ltd USD 1,000 again for invoice INV-77.
        On 12 March 2026 the finance team noticed the second payment.
        """.write(to: doc, atomically: true, encoding: .utf8)
        let file = try await ingest.ingest(fileAt: doc).fileRecord.id
        let now = Date(), ws = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);",
                          [.uuid(ws), .text("Paid twice"), .real(now.timeIntervalSince1970), .real(now.timeIntervalSince1970)])
        try await sources.addSources([file], to: ws, at: now)
        let c = try await cases.createCase(workspaceID: ws, title: "Paid twice", actor: "Ada", at: now)
        _ = try await intake.includeWorkspaceSources(caseID: c.id, actor: "Ada", at: now)

        // The AI's case picture, as its write tools store it (quote-checked records of the case's document). Without AI the
        // app finds no events, people or amounts by itself (owner 2026-11-18, AI-first), so the picture is what auto-fill uses.
        let object = try #require(try await db.query("SELECT id FROM knowledge_objects WHERE file_id = ?;", [.uuid(file)]).first?.uuid(0))
        let ai = CaseAIRecordRepository(database: db)
        try await ai.record(caseID: c.id, [
            CaseAIRecord(kind: .event, text: "Harbour Supplies paid Northside Roofing USD 1,000 for invoice INV-77", dateText: "4 March 2026",
                         quote: "On 4 March 2026 Harbour Supplies Ltd paid Northside Roofing Ltd USD 1,000 for invoice INV-77.", document: object, origin: "picture"),
            CaseAIRecord(kind: .event, text: "The finance team noticed the second payment", dateText: "12 March 2026",
                         quote: "On 12 March 2026 the finance team noticed the second payment.", document: object, origin: "picture"),
            CaseAIRecord(kind: .entity, text: "Northside Roofing Ltd", entityType: "person", role: "supplier paid twice",
                         quote: "Northside Roofing Ltd USD 1,000", document: object, origin: "picture"),
            CaseAIRecord(kind: .fact, text: "Harbour Supplies paid Northside Roofing USD 1,000", entityType: CaseAIRecord.moneyType, role: "payment",
                         dateText: "2026-03-09", from: "Harbour Supplies Ltd", to: "Northside Roofing Ltd", relation: "USD 1,000",
                         quote: "On 9 March 2026 Harbour Supplies Ltd paid Northside Roofing Ltd USD 1,000 again for invoice INV-77.", document: object, origin: "picture"),
            CaseAIRecord(kind: .task, text: "Get the bank's record of both INV-77 payments", origin: "picture"),
            CaseAIRecord(kind: .question, text: "Who approved the second payment on 9 March?", origin: "picture"),
            CaseAIRecord(kind: .task, text: CaseAIRecord.missingPrefix + "the finance team's note of 12 March 2026",
                         quote: "On 12 March 2026 the finance team noticed the second payment.", document: object, origin: "picture")])
        // One press.
        let first = try await state.autoFillCase(caseID: c.id, actor: "Ada").get()
        #expect(first.chronology == 2 && first.people == 1 && first.money == 1 && first.tasks == 3, "\(first.summary)")
        let tasks = try await files.caseTasks(caseID: c.id).map(\.task.title)
        #expect(tasks.contains("Get the bank's record of both INV-77 payments") && tasks.contains("Ask: Who approved the second payment on 9 March?"))
        let request = try #require(try await files.caseTasks(caseID: c.id).first { $0.task.title.hasPrefix(CaseAIRecord.missingPrefix) })
        #expect(request.task.type == .evidenceRequest)
        #expect(first.aiNote?.contains("AI is not set up") == true, "the notice says no new AI reading was made: \(first.summary)")
        let repo = CaseAutoFillRepository(database: db)
        let items = try await repo.items(caseID: c.id)
        #expect(items.count == first.added && items.allSatisfy { !$0.isAccepted })
        let journal = try await files.file.journal(caseID: c.id, kind: .chronology)
        #expect(journal.count == first.chronology)

        // The report marks every auto-filled chronology entry until it is accepted.
        let snapshot = try #require(try await files.snapshot(caseID: c.id, custody: []))
        #expect(snapshot.autoFilledPending == Set(items.map(\.recordID)))
        let report = CaseFileDocuments.caseFileReport(snapshot, by: "Ada")
        #expect(report.contains(CaseAutoFillMark.pending))
        #expect(report.contains("added by “Auto-fill this case” and not yet reviewed"))

        // A second press adds nothing twice.
        let second = try await state.autoFillCase(caseID: c.id, actor: "Ada").get()
        #expect(second.added == 0, "\(second.summary)")

        // Accept one item; undo the first run: the accepted item stays, the rest are withdrawn.
        let kept = try #require(items.first)
        try await repo.accept(caseID: c.id, itemIDs: [kept.id], by: "Ada")
        let runID = try #require(first.runID)
        let withdrawn = try await state.undoAutoFill(caseID: c.id, runID: runID, actor: "Ada").get()
        #expect(withdrawn == items.count - 1)
        #expect(try await repo.items(caseID: c.id).isEmpty, "an undone run's items are no longer listed")
        #expect(try await repo.runs(caseID: c.id).first { $0.id == runID }?.isUndone == true)
        let after = try await files.file.journal(caseID: c.id, kind: .chronology)
        let people = try await files.file.people(caseID: c.id)
        let money = try await files.file.moneyLedger(caseID: c.id).records.filter(\.isActive)
        let openTasks = try await files.caseTasks(caseID: c.id).filter { $0.task.status != .cancelled }
        let left = Set(after.map(\.id) + people.map(\.id) + money.map(\.id) + openTasks.map(\.task.id))
        #expect(left == [kept.recordID], "only the accepted item stays after the undo: \(after.count) entries, \(people.count) people, \(money.count) money")
        await state.shutdown()
    }

    @Test("The per-case switch is off by default and remembered per case")
    func switchPerCase() {
        let d = UserDefaults(suiteName: "autofill-\(UUID().uuidString)") ?? .standard
        let a = UUID(), b = UUID()
        #expect(!AppState.autoFillsOnNewDocuments(caseID: a, defaults: d))
        AppState.setAutoFillOnNewDocuments(true, caseID: a, defaults: d)
        #expect(AppState.autoFillsOnNewDocuments(caseID: a, defaults: d) && !AppState.autoFillsOnNewDocuments(caseID: b, defaults: d))
        AppState.setAutoFillOnNewDocuments(false, caseID: a, defaults: d)
        #expect(!AppState.autoFillsOnNewDocuments(caseID: a, defaults: d))
    }

    @Test("A lawyer's matter: auto-fill also numbers each case document as an exhibit with its SHA-256, marked not reviewed; undo withdraws them", .timeLimit(.minutes(10)))
    func lawyerNumbersExhibits() async throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("autofill-law-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let state = await AppState(bookmarks: BookmarkStore(ephemeral: true))
        await state.boot(databaseURL: temp.appendingPathComponent("law.sqlite"))
        guard case .ready = await state.phase, let ingest = await state.ingest, let db = await state.database,
              let sources = await state.workspaceSourceCoordinator, let cases = await state.investigationCases,
              let intake = await state.investigationWorkspaceIntake, let files = await state.caseFiles else {
            Issue.record("AppState did not boot"); await state.shutdown(); return
        }
        let doc = temp.appendingPathComponent("engagement-letter.txt")
        try "PRIVILEGED AND CONFIDENTIAL. Engagement letter dated 2 February 2026 between Harbour Supplies Ltd and Wells & Co.".write(to: doc, atomically: true, encoding: .utf8)
        let file = try await ingest.ingest(fileAt: doc).fileRecord.id
        let now = Date(), ws = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);",
                          [.uuid(ws), .text("Matter"), .real(now.timeIntervalSince1970), .real(now.timeIntervalSince1970)])
        try await sources.addSources([file], to: ws, at: now)
        let c = try await cases.createCase(workspaceID: ws, title: "Harbour v Wells", actor: "Ada", at: now)
        _ = try await intake.includeWorkspaceSources(caseID: c.id, actor: "Ada", at: now)
        await MainActor.run { PersonaJobsModel.rememberPersona(WorkPersona.lawyer.applicationID, for: c.id) }
        defer {
            var map = AppDefaults.store.dictionary(forKey: "kalsmritikosh.matterPersona") as? [String: String] ?? [:]
            map[c.id.uuidString] = nil
            AppDefaults.store.set(map, forKey: "kalsmritikosh.matterPersona")
        }
        let r = try await state.autoFillCase(caseID: c.id, actor: "Ada").get()
        #expect(r.exhibits == 1 && r.privilegeChecks == 1, "\(r.summary)")
        let check = try #require(try await files.caseTasks(caseID: c.id).first { $0.task.title == "Check for privilege: engagement-letter.txt" })
        #expect(check.task.type == .review && check.task.detail?.contains("nothing has been marked or sent") == true)
        let exhibits = try await files.file.exhibits(caseID: c.id)
        #expect(exhibits.count == 1 && exhibits.first?.description == "engagement-letter.txt" && exhibits.first?.sha256?.count == 64)
        let snapshot = try #require(try await files.snapshot(caseID: c.id, custody: []))
        #expect(CaseFileDocuments.caseFileReport(snapshot, by: "Ada").contains("EX-001: engagement-letter.txt"))
        #expect(try await state.autoFillCase(caseID: c.id, actor: "Ada").get().exhibits == 0, "a numbered document is not numbered twice")
        _ = try await state.undoAutoFill(caseID: c.id, runID: try #require(r.runID), actor: "Ada").get()
        #expect(try await files.file.exhibits(caseID: c.id).isEmpty)
        await state.shutdown()
    }

    @Test("A forensic accountant's case: a bank statement already in the case is imported whole under the account and currency it states, tied to its document; one that names no account becomes a task saying why; nothing twice; undo withdraws the statement and its rows; Money shows who paid whom", .timeLimit(.minutes(10)))
    func statementsImportThemselves() async throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("autofill-stmt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let state = await AppState(bookmarks: BookmarkStore(ephemeral: true))
        await state.boot(databaseURL: temp.appendingPathComponent("stmt.sqlite"))
        guard case .ready = await state.phase, let ingest = await state.ingest, let db = await state.database,
              let sources = await state.workspaceSourceCoordinator, let cases = await state.investigationCases,
              let intake = await state.investigationWorkspaceIntake, let files = await state.caseFiles else {
            Issue.record("AppState did not boot"); await state.shutdown(); return
        }
        let table = """
        Date        Description                     Reference      Debit        Credit
        02/04/2026  Transfer to Kestrova Supplies    UTR-1          50000.00
        15/04/2026  Refund from Kestrova Supplies    UTR-2                       5000.00
        """
        let named = temp.appendingPathComponent("statement-april.txt")
        try "Harbour Bank — statement of account\nAccount number: 0042 2210\nCurrency: INR\n\n\(table)\n".write(to: named, atomically: true, encoding: .utf8)
        let unnamed = temp.appendingPathComponent("statement-copy.txt")
        try "Statement extract\n\n\(table)\n".write(to: unnamed, atomically: true, encoding: .utf8)
        let ids = [try await ingest.ingest(fileAt: named).fileRecord.id, try await ingest.ingest(fileAt: unnamed).fileRecord.id]
        let now = Date(), ws = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);",
                          [.uuid(ws), .text("Engagement"), .real(now.timeIntervalSince1970), .real(now.timeIntervalSince1970)])
        try await sources.addSources(Set(ids), to: ws, at: now)
        let c = try await cases.createCase(workspaceID: ws, title: "Kestrova payments", actor: "Ada", at: now)
        _ = try await intake.includeWorkspaceSources(caseID: c.id, actor: "Ada", at: now)
        await MainActor.run { PersonaJobsModel.rememberPersona(WorkPersona.forensicAccountant.applicationID, for: c.id) }
        defer {
            var map = AppDefaults.store.dictionary(forKey: "kalsmritikosh.matterPersona") as? [String: String] ?? [:]
            map[c.id.uuidString] = nil
            AppDefaults.store.set(map, forKey: "kalsmritikosh.matterPersona")
        }
        let r = try await state.autoFillCase(caseID: c.id, actor: "Ada").get()
        #expect(r.statements == 1 && r.money == 2 && r.tasks == 1, "\(r.summary)")
        let ledger = try await files.file.moneyLedger(caseID: c.id)
        let active = ledger.statements.first { $0.isActive }
        let statement = try #require(active)
        #expect(ledger.accounts.first?.identifier == "0042 2210" && statement.currency == "INR"
                && statement.periodStart == "2026-04-02" && statement.periodEnd == "2026-04-15" && statement.sourceVersionID != nil)
        #expect(ledger.records.filter(\.isActive).count == 2, "the statement's amounts are not also brought in loose")
        // Who paid whom: the account paid Kestrova, Kestrova refunded the account — two flows, each payment once.
        let flows = ledger.flows()
        #expect(flows.count == 2, "\(flows.map(\.line))")
        let out = flows.first { $0.payer.contains("0042 2210") }
        #expect(out?.payee.contains("Kestrova Supplies") == true && out?.total == 50000 && out?.payments == 1 && out?.currency == "INR", "\(flows.map(\.line))")
        let back = flows.first { $0.payee.contains("0042 2210") }
        #expect(back?.payer.contains("Kestrova Supplies") == true && back?.total == 5000, "\(flows.map(\.line))")
        let task = try #require(try await files.caseTasks(caseID: c.id).first { $0.task.title == "Import the statement: statement-copy.txt" })
        #expect(task.task.detail?.contains("does not state its account number") == true)
        let again = try await state.autoFillCase(caseID: c.id, actor: "Ada").get()
        #expect(again.statements == 0 && again.added == 0, "\(again.summary)")
        let runID = try #require(r.runID)
        _ = try await state.undoAutoFill(caseID: c.id, runID: runID, actor: "Ada").get()
        let after = try await files.file.moneyLedger(caseID: c.id)
        #expect(after.statements.allSatisfy { !$0.isActive } && after.records.allSatisfy { !$0.isActive })
        await state.shutdown()
    }

    @Test("A statement states its own account number and currency; nothing else counts as one")
    func statedAccountAndCurrency() {
        #expect(CaseMoneyStatementParser.statedAccount("Account number: 0042 2210\nBranch: Fort") == "0042 2210")
        #expect(CaseMoneyStatementParser.statedAccount("A/c No. XXXX8804 — savings") == "XXXX8804")
        #expect(CaseMoneyStatementParser.statedAccount("Payment to the account of Kestrova") == nil)
        #expect(CaseMoneyStatementParser.statedCurrency("Currency: inr") == "INR")
        #expect(CaseMoneyStatementParser.statedCurrency("Amounts in USD") == "USD")
        #expect(CaseMoneyStatementParser.statedCurrency("USD and EUR accounts") == nil, "two currencies: not guessed")
    }
}

@Suite("The UI tests' disposable acceptance ledger")
struct AcceptanceLedgerBootTests {
    @Test("A fresh acceptance-case ledger (the UI tests' launch) boots to ready — the window is not an upgrade error", .timeLimit(.minutes(5)))
    @MainActor
    func acceptanceLedgerBoots() async throws {
        let state = AppState(bookmarks: BookmarkStore(ephemeral: true))
        await AcceptanceCaseGUIFixture.boot(state)
        guard case .ready = state.phase else {
            Issue.record("The acceptance ledger did not boot: \(state.phase)")
            await state.shutdown()
            return
        }
        await state.shutdown()
    }
}

@Suite("Your work: one persona and one subject")
struct WorkProfileTests {
    private func defaults() -> UserDefaults { UserDefaults(suiteName: "workprofile-\(UUID().uuidString)") ?? .standard }

    @Test("An earlier choice is kept: the profession, else the sidebar focus, becomes the persona; nothing chosen is nil")
    func olderSettingsMapAcross() {
        let d = defaults()
        #expect(WorkProfile.persona(d) == nil && WorkProfile.subject(d) == nil)
        d.set("legal", forKey: "kalsmritikosh.persona")
        #expect(WorkProfile.persona(d) == .lawyer && WorkProfile.subject(d) == "litigation")
        d.set(SIUPersonaPackage.applicationID.rawValue, forKey: "kalsmritikosh.investigationPersona")
        #expect(WorkProfile.persona(d) == .siu, "the profession wins over the broader focus")
    }

    @Test("Choosing writes the persona and subject and the older settings every screen reads")
    func chooseWritesEverything() {
        let d = defaults()
        WorkProfile.choose(persona: .forensicAccountant, subject: "financial", d)
        #expect(WorkProfile.persona(d) == .forensicAccountant && WorkProfile.subject(d) == "financial")
        #expect(d.string(forKey: "kalsmritikosh.persona") == "investigation")
        #expect(d.string(forKey: "kalsmritikosh.investigationPersona") == ForensicAccountantPersonaPackage.applicationID.rawValue)
        #expect(d.string(forKey: "kalsmritikosh.jobs.lastPersona") == ForensicAccountantPersonaPackage.applicationID.rawValue)
        WorkProfile.choose(persona: .journalist, subject: "no-such-subject", d)
        #expect(WorkProfile.subject(d) == "story", "an unknown subject falls back to the persona's usual one")
    }

    @Test("Every persona has its profession, words, outputs, a real default subject and its own everyday tools; nothing is removed")
    func everyPersonaHasAPath() {
        #expect(CaseTemplate.all.count == 11)
        for p in WorkPersona.allCases {
            #expect(WorkPersona(applicationID: p.applicationID) == p)
            #expect(CaseTemplate.template(id: p.defaultSubject) != nil, "\(p)")
            #expect(!p.caseWord.isEmpty && !p.outputs.isEmpty && p.everyday.count > 30)
            let tools = CaseMapTool.everyday(for: p)
            #expect(tools.first == .found, "auto-fill is first for every persona")
            #expect(Set(tools + CaseMapTool.more(for: p)) == Set(CaseMapTool.listed) && Set(tools).isDisjoint(with: CaseMapTool.more(for: p)))
        }
        #expect(CaseMapTool.everyday(for: .lawyer).contains(.history) && CaseMapTool.everyday(for: .forensicAccountant).contains(.money))
        for p in WorkPersona.allCases { #expect(p.outputs.first == .caseReport && p.outputs.allSatisfy { !$0.label(for: p).isEmpty }) }
        #expect(WorkPersona.lawyer.outputs.contains(.privilegeLog) && WorkPersona.lawyer.reportName == "Matter report")
        #expect(AppState.privilegeWording(in: "This memo is Attorney-Client privileged") == "attorney-client")
        #expect(AppState.privilegeWording(in: "Invoice 77, paid on 4 March") == nil)
        #expect(WorkProfile.offered(contentCreator: false).count == 9 && WorkProfile.offered(contentCreator: true).count == 10)
        // The first case opens under the chosen persona's profession for the chosen subject.
        let k = InvestigationKindChoice.choice(subject: "financial", persona: .lawyer)
        #expect(k?.applicationID == LawyerPersonaPackage.applicationID && k?.id == "financial" && k?.guidePersona == "legal")
    }

    @Test("record_missing: a document the case's documents refer to is a checked write (quote copied exactly, its date in the quote); auto-fill makes it an evidence-request task")
    func missingDocumentIsChecked() throws {
        let doc = CaseReader.Document(objectID: UUID(), fileName: "email.txt",
                                      text: "Please send the March 2026 bank statement for account 4471 before the hearing.")
        let tools = CaseAgentTools(documents: [doc], origin: "picture")
        let good = CaseAgent.Call(tool: "record_missing", fields: ["what": .string("the March 2026 bank statement for account 4471"),
                                                                    "quote": .string("send the March 2026 bank statement for account 4471"), "document": .number(1)])
        let r = try tools.verify(good).get()
        #expect(r.kind == .task && r.text == CaseAIRecord.missingPrefix + "the March 2026 bank statement for account 4471" && r.document == doc.objectID)
        let invented = CaseAgent.Call(tool: "record_missing", fields: ["what": .string("the April 2026 payroll file"),
                                                                        "quote": .string("send the April 2026 payroll file"), "document": .number(1)])
        guard case .failure = tools.verify(invented) else { Issue.record("a quote not in the document must be refused"); return }
        #expect(CaseAgent.guide(write: true).contains("record_missing"))
    }

    @Test("Issue links: the AI names records by number only; unknown records, unknown issues, other stances and repeats are dropped; the task lists issues and checked quotes")
    func issueLinksParsed() {
        let doc = UUID()
        let r1 = CaseAIRecord(kind: .event, text: "Second payment of USD 1,000", dateText: "9 March 2026", quote: "paid Northside Roofing Ltd USD 1,000 again", document: doc, origin: "picture")
        let r2 = CaseAIRecord(kind: .fact, text: "The finance team noticed it", quote: "the finance team noticed the second payment", document: doc, origin: "picture")
        let issues = [(label: "A1", text: "The supplier was paid twice"), (label: "A2", text: "The approver ignored the policy")]
        let task = InvestigationAnswerService.issueTask(issues: issues, records: [r1, r2])
        #expect(task.contains("- A1: The supplier was paid twice") && task.contains("- R2: The finance team noticed it — \u{201C}the finance team noticed the second payment\u{201D}"))
        let reply = """
        Here you go: {"links": [{"record": "R1", "issue": "A1", "stance": "supports"},
          {"record": "R1", "issue": "A1", "stance": "supports"},
          {"record": "R2", "issue": "A1", "stance": "Contradicts"},
          {"record": "R3", "issue": "A1", "stance": "supports"},
          {"record": "R1", "issue": "A9", "stance": "supports"},
          {"record": "R2", "issue": "A2", "stance": "neutral"}]}
        """
        let links = InvestigationAnswerService.issueLinks(reply, issues: issues.map(\.label), records: [r1, r2])
        #expect(links == [.init(recordID: r1.id, issue: "A1", supports: true), .init(recordID: r2.id, issue: "A1", supports: false)])
        #expect(InvestigationAnswerService.issueLinks("no JSON at all", issues: ["A1"], records: [r1]).isEmpty)
    }

    @Test("Persona language: the same case reads as claims and verdicts for a journalist, issues for a lawyer, a plain file for a person; the investigator report is unchanged; the claim table lists verdicts")
    func personaLanguageInTheReport() async throws {
        let f = try await CaseFileTests.fixture(title: "Budget claim check")
        let a = try await f.svc.file.addAllegation(caseID: f.caseID, text: "The budget rose 40 % in 2025", actor: "Ada")
        try await f.svc.file.decide(allegationID: a, caseID: f.caseID, disposition: .inconclusive, rationale: "No primary source yet", actor: "Ada")
        let snap = try #require(try await f.svc.snapshot(caseID: f.caseID, custody: []))
        let investigator = CaseFileDocuments.caseFileReport(snap, by: "Ada")
        #expect(investigator.contains("## Allegations and findings") && investigator.contains("**Inconclusive**")
                && investigator.contains("Investigator's declaration") && investigator.contains("# Appendix A"))
        let journalist = CaseFileDocuments.caseFileReport(snap, by: "Ada", persona: .journalist)
        #expect(journalist.contains("**Story verification file**") && journalist.contains("## Claims and verdicts")
                && journalist.contains("**Unverifiable**") && journalist.contains("## Checked by"))
        #expect(!journalist.contains("Allegations and findings") && !journalist.contains("# Appendix A") && !journalist.contains("Complainant"))
        let lawyer = CaseFileDocuments.caseFileReport(snap, by: "Ada", persona: .lawyer)
        #expect(lawyer.contains("## Issues and findings") && lawyer.contains("**Not decided**") && lawyer.contains("- Client:"))
        let person = CaseFileDocuments.caseFileReport(snap, by: "Ada", persona: .individual)
        #expect(person.contains("## What I say happened, and the proof") && !person.contains("declaration") && !person.contains("## Intake")
                && !person.contains("# Appendix A") && !person.contains("Triage"))
        let table = CaseFileDocuments.claimTableCSV(snap)
        #expect(table.hasPrefix("\"Claims\",\"Wording\",\"Verdict\"") && table.contains("The budget rose 40 % in 2025") && table.contains("Unverifiable"))
        // Exhibit numbering follows the outputs; privilege review tasks are legal work only.
        for p in WorkPersona.allCases {
            #expect(p.autoFillNumbersExhibits == p.outputs.contains(.exhibitList))
            #expect(p.autoFillChecksPrivilege == (p == .lawyer))
        }
        #expect(WorkPersona.journalist.outputs == [.caseReport, .claimTable, .factCheckMemo])
        #expect(!CaseMapTool.everyday(for: .journalist).contains(.enrichment), "a sanctions-list check is not a journalist's everyday tool")
    }

    @Test("References: an SIU claim's numbers are saved with the case profile (v227), read back in order, printed in the report; specialist screens are each persona's outputs")
    func caseReferences() async throws {
        let f = try await CaseFileTests.fixture(title: "Claim 4471 — vehicle theft")
        var profile = try await f.svc.file.profile(caseID: f.caseID)
        profile.intake.references = [CaseReference(label: "Claim number", value: "CL-4471"), CaseReference(label: "Policy number", value: "PX-88"),
                                     CaseReference(label: "Amount claimed", value: "USD 18,500")]
        try await f.svc.file.saveProfile(profile, actor: "Ada")
        let back = try await f.svc.file.profile(caseID: f.caseID)
        #expect(back.intake.references.map(\.value) == ["CL-4471", "PX-88", "USD 18,500"])
        let snap = try #require(try await f.svc.snapshot(caseID: f.caseID, custody: []))
        let report = CaseFileDocuments.caseFileReport(snap, by: "Ada", persona: .siu)
        #expect(report.contains("- Claim number: CL-4471") && report.contains("- Amount claimed: USD 18,500") && report.contains("**Claim file report**"))
        #expect(WorkPersona.siu.referenceLabels.first == "Claim number" && WorkPersona.journalist.referenceLabels.isEmpty)
        #expect(WorkPersona.siu.outputs.contains(.siuReferral) && WorkPersona.compliance.outputs.contains(.hrReport)
                && WorkPersona.lawyer.outputs.contains(.production) && WorkPersona.genealogist.outputs.contains(.proofArgument)
                && WorkPersona.individual.outputs.contains(.disputeFile))
    }
}
