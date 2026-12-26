//
//  NinePersonaD1D5Tests.swift
//  KalsmritikoshTests
//
//  Nine-persona live run 2026-12-19 (docs/evidence/nine-personas-2026-12-19/README.md), defects approved for fixing by the
//  owner on 2026-12-20:
//  D1 — "Look for conflicts with AI…" kept nothing in two cases whose planted conflict had one side on a scanned page a
//       person corrected and approved. The AI reads the approved transcription; the look's checks now read that same text
//       (not the uncorrected OCR the ledger still holds), the side still points at the original, a fabricated quote is still
//       rejected, and an empty list after rejected proposals no longer says "No conflict identified".
//  D5 — the first question in a new case waited 7–14 minutes behind the background "AI reading the case picture". The
//       question now goes first; the picture reads in the background (one reading per case, joined by Auto-fill).
//  Scripted readers only: no model, no network.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Nine-persona D1 — the AI conflict look checks the approved scan text it sent", .serialized)
struct NinePersonaD1Tests {
    typealias F = CaseContradictionFinder

    // A page scanned and read by OCR ("1" for "I", "l" for "1" in the report number), then corrected and approved by a person.
    static let ocrText = "Fire report no: 26-00l873\n1, R. K. Pillai, confirm the kitchen fire started on 30 January 2026 at 412 Larkspur Lane."
    static let approvedText = "Fire report no: 26-001873\nI, R. K. Pillai, confirm the kitchen fire started on 30 January 2026 at 412 Larkspur Lane."
    static let notice = "Fire report no: 26-001873\nThe insurer was told the kitchen fire started on 3 February 2026 at 412 Larkspur Lane, per R. K. Pillai."
    // An image-only page the Mac read as nothing; a person typed its transcription and approved it.
    static let typedText = "Adjuster note: R. K. Pillai said the kitchen fire started on 2 February 2026 at 412 Larkspur Lane."
    static let contents = "Contents list total for the kitchen fire claimed by R. K. Pillai: $17,950."

    struct Rig {
        let f: CaseFileTests.Fixture
        let desk: InvestigationContradictionGapService
        let log: AIConflictScaffoldingTests.Log
        let scan: (version: UUID, object: UUID)
        let typed: (version: UUID, object: UUID)
        let notice: (version: UUID, object: UUID)
        var caseID: UUID { f.caseID }
    }

    /// The source version's content hash (the original's digest an approval binds to).
    static func sha(_ db: Database, _ version: UUID) async throws -> String {
        try #require(try await db.query("SELECT lower(content_hash) FROM source_versions WHERE id = ?;", [.uuid(version)]).first?.string(0))
    }

    /// A person approves `text` as the transcription of page 1 of the object (after a machine reading `machine`).
    static func approve(_ db: Database, caseID: UUID, version: UUID, object: UUID, machine: String, text: String) async throws {
        let review = TranscriptionReviewRepository(database: db)
        let raw = try await review.recordRawReading(sourceVersionID: version, objectID: object, span: .page(1), method: .ocr,
                                                    engine: "test-ocr", origin: .ingest, text: machine)
        let original = try await sha(db, version)
        let (occ, _) = try await review.suggest(caseID: caseID, raw: raw, originalSHA256: original)
        let rev = try await review.saveRevision(caseID: caseID, occurrenceID: occ.id, text: text, pageChecked: true, actor: "Reviewer")
        _ = try await review.approve(TranscriptionApprovalRequest(operationID: UUID(), caseID: caseID, occurrenceID: occ.id, revisionID: rev.id,
                                                                  revisionSHA256: rev.textSHA256, sourceSHA256: original,
                                                                  baseGeneration: occ.generation, pageConfirmed: true, actor: "Reviewer", role: "owner"))
    }

    /// The case wired as the app wires it: the AI reads the case's readable text (AppState.caseReadableDocuments: born-digital
    /// text, approved transcriptions), the look's ledger pages are the ingest text (AppState.caseContradictionDocuments).
    static func rig(reply: @escaping AIConflictScaffoldingTests.Reply) async throws -> Rig {
        let f = try await CaseFileTests.fixture(title: "Kitchen fire claim")
        let db = f.db, caseID = f.caseID
        let n = try await CaseFileTestSources.seedPassage(db, cases: f.cases, caseID: caseID, name: "a-notice.txt", text: notice)
        _ = try await CaseFileTestSources.seedPassage(db, cases: f.cases, caseID: caseID, name: "c-contents.txt", text: contents)
        // The scanned page: its blocks are OCR on page 1; the ledger keeps the OCR text.
        let s = try await CaseFileTestSources.seedPassage(db, cases: f.cases, caseID: caseID, name: "b-scan.pdf", text: ocrText)
        for b in s.blocks {
            try await db.exec("UPDATE evidence_blocks SET extraction_method = 'ocr', locator = '{\"page\":1}' WHERE id = ?;", [.uuid(b)])
        }
        try await approve(db, caseID: caseID, version: s.version, object: s.object, machine: ocrText, text: approvedText)
        // The image-only page: no text at ingest, no blocks; a typed transcription approved.
        let t = try await CaseFileTestSources.seedPassage(db, cases: f.cases, caseID: caseID, name: "d-note.png", text: "")
        try await db.exec("UPDATE knowledge_objects SET source_type = 'png' WHERE id = ?;", [.uuid(t.object)])
        try await approve(db, caseID: caseID, version: t.version, object: t.object, machine: "", text: typedText)

        let objects = KnowledgeObjectRepository(database: db)
        let resolver = ApprovedTextResolver(database: db), review = TranscriptionReviewRepository(database: db)
        let log = AIConflictScaffoldingTests.Log()
        let permissions = CaseReadPermissionStore.inMemory()
        let binding = CloudScopeBinding(scopeID: caseID) {
            guard let record = try await InvestigationCaseRepository(database: db).fetch(caseID: caseID) else { throw CaseFileError.caseNotFound(caseID) }
            let now = try await CaseRetrievalScopeResolver(evidence: EvidenceStore(database: db)).scope(for: record).authorizedSourceVersionIDs
            return try await objects.sourceVersionsByObject(inSourceVersionIDs: now)
        }
        let gate = { CloudSourceGate(resolve: { _ in .resolved(ProtectionLabel(sensitivity: .internalLevel, privileged: false)) }, legacyPrivileged: { [] }) }
        var plan = CaseWholeReading(
            documents: { versions in
                try await AppState.caseReadableDocuments(caseID: nil, versions: versions, objects: objects, resolver: resolver, review: review)
            },
            gate: gate,
            reader: { CaseReader { send in log.send(send); return CaseReader.Reply(text: try await reply(send, db, caseID)) } },
            permissions: permissions,
            askConsent: { _ in log.consent(); return true },
            estimate: { tokens, _ in "About \(tokens.formatted()) tokens" })
        plan.documentsForCase = { id, versions in
            try await AppState.caseReadableDocuments(caseID: id, versions: versions, objects: objects, resolver: resolver, review: review)
        }
        var pass = CaseContradictionPass(
            documents: { versions in try await AppState.caseContradictionDocuments(objects: objects, versions: versions, from: 0) },
            gate: { _ in gate().bound(to: binding) },
            reader: { nil })
        pass.documentsFrom = { versions, from in try await AppState.caseContradictionDocuments(objects: objects, versions: versions, from: from) }
        pass.caseReading = plan
        pass.caseBinding = { _ in binding }
        pass.conflictDetails = CaseConflictDetailsRepository(database: db)
        let evidence = EvidenceStore(database: db)
        let desk = InvestigationContradictionGapService(cases: f.cases, resolver: CaseRetrievalScopeResolver(evidence: evidence), evidence: evidence,
                                                        contradictions: ContradictionsRepository(database: db), gaps: GapNodeRepository(database: db),
                                                        reviews: InvestigationDeskReviewRepository(database: db), pass: pass)
        return Rig(f: f, desk: desk, log: log, scan: (s.version, s.object), typed: (t.version, t.object), notice: (n.version, n.object))
    }

    static func run(_ r: Rig) async throws -> AIConflictScanRun {
        let preview = try await r.desk.aiConflictPreview(caseID: r.caseID)
        return try await r.desk.lookForConflictsWithAI(caseID: r.caseID, preview: preview, at: AIConflictScaffoldingTests.t0)
    }

    @Test("D1: quotes of an approved scan transcription verify (OCR '1, R. K. Pillai' / approved 'I, R. K. Pillai'); the side cites the original page; an image-only page's typed approval verifies; a fabricated quote is still rejected")
    func approvedScanQuotesVerify() async throws {
        let r = try await Self.rig { send, _, _ in
            let notice = AIConflictScaffoldingTests.number("insurer was told", in: send)
            let scan = AIConflictScaffoldingTests.number("confirm the kitchen fire", in: send)
            let note = AIConflictScaffoldingTests.number("Adjuster note", in: send)
            return AIConflictScaffoldingTests.json([
                ["kind": "date_time", "about": "the kitchen fire at 412 Larkspur Lane", "description": "Two dates for when the fire started.",
                 "sides": [AIConflictScaffoldingTests.side(scan, "I, R. K. Pillai, confirm the kitchen fire started on 30 January 2026", value: "30 January 2026"),
                           AIConflictScaffoldingTests.side(notice, "the kitchen fire started on 3 February 2026", value: "3 February 2026")]],
                ["kind": "date_time", "about": "the kitchen fire at 412 Larkspur Lane", "description": "The adjuster's note and the notice give different days.",
                 "sides": [AIConflictScaffoldingTests.side(note, "R. K. Pillai said the kitchen fire started on 2 February 2026", value: "2 February 2026"),
                           AIConflictScaffoldingTests.side(notice, "the kitchen fire started on 3 February 2026", value: "3 February 2026")]],
                ["kind": "date_time", "description": "Fabricated.",
                 "sides": [AIConflictScaffoldingTests.side(scan, "I, R. K. Pillai, confirm the kitchen fire started on 12 January 2026", value: "12 January 2026"),
                           AIConflictScaffoldingTests.side(notice, "the kitchen fire started on 3 February 2026", value: "3 February 2026")]],
            ])
        }
        let run = try await Self.run(r)
        // The AI was given the approved text, never the OCR misreading.
        let sent = try #require(r.log.sends.first).prefix.joined(separator: "\n")
        #expect(sent.contains("I, R. K. Pillai, confirm") && !sent.contains("1, R. K. Pillai") && !sent.contains("26-00l873"))
        #expect(sent.contains("Adjuster note: R. K. Pillai said"))
        #expect(run.outcome == .done && run.aiFindings == 2, "\(run.message) \(run.dropped)")
        #expect(run.dropped.count == 1 && run.dropped.first?.hasPrefix("quote not found word for word in document") == true, "\(run.dropped)")
        let details = try await r.desk.conflictDetails(caseID: r.caseID)
        let scanSide = try #require(details.values.flatMap(\.sides).first { $0.objectID == r.scan.object })
        #expect(scanSide.sourceVersionID == r.scan.version && scanSide.quote.hasPrefix("I, R. K. Pillai"), "the side cites the original page")
        #expect(details.values.flatMap(\.sides).contains { $0.objectID == r.typed.object && $0.sourceVersionID == r.typed.version })
    }

    @Test("D1 (p5 shape): a conflict about the insured or the address verifies when the fire report spells the surname differently ('Halverson') and abbreviates the street ('Ln'); another given name with the surname is still not the person")
    func scanSpellingOfTheSubject() {
        // The case's own texts (docs/evidence/nine-personas-2026-12-19/cases/p5-siu/01_first_notice_of_loss.txt, and the fire
        // report as the person approved it — typed as one line).
        let fnol = """
            BUCKEYE MUTUAL INSURANCE COMPANY — FIRST NOTICE OF LOSS

            Claim number: HO-26-004417
            Reported: 02/04/2026 09:26 a.m. by telephone (call center agent: R. Ostrowski)
            Policy number: HO-7781203
            Named insured: Gregory T. Halvorsen
            Risk address: 412 Larkspur Lane, Dayton, OH 45419
            Caller: Greg Halvorsen (named insured)

            Date of loss (per caller): 02/03/2026, approx. 7:40 p.m. (Tuesday)
            Description: Kitchen fire. Caller states a pan of oil caught fire while he was in the garage; fire spread to cabinets and ceiling. Fire department attended. No injuries.
            """
        let report = "DAYTON FIRE DEPARTMENT INCIDENT REPORT - SUMMARY Incident No.: 26-001873 Date of incident: 01/30/2026 Alarm time: 19:42 Arrival: 19:49 Address: 412 Larkspur Ln, Dayton OH 45419 Occupant: Greg Halverson Area of origin: kitchen, range top Cause: unattended cooking (oil in pan) Spread: cabinets and ceiling, kitchen only Est. property loss: $9,000 Est. contents loss: $2,500 Officer in charge: Lt. D. Okafor, Engine 11 Occupant states no insurance at this time COPY - RECORDS UNIT"
        let other = report.replacingOccurrences(of: "Greg Halverson", with: "Mark Halvorsen")
        func verify(_ docs: [String], about: String) -> AIConflictContract.Verification {
            let ids = docs.map { _ in UUID() }
            let batch = F.Batch(subject: nil, passages: zip(ids, docs).map { F.Passage(objectID: $0.0, sourceVersionID: UUID(), text: $0.1) })
            let all = zip(ids, docs).map { F.Document(objectID: $0.0, sourceVersionID: UUID(), text: $0.1) }
            let reply = AIConflictScaffoldingTests.json([
                ["kind": "date_time", "about": about, "description": "Two dates of loss.",
                 "sides": [AIConflictScaffoldingTests.side(1, "Date of loss (per caller): 02/03/2026", value: "02/03/2026"),
                           AIConflictScaffoldingTests.side(2, "Date of incident: 01/30/2026", value: "01/30/2026")]]])
            return AIConflictContract.verify(reply: reply, batch: batch, allDocuments: all)
        }
        for about in ["Greg Halvorsen", "Greg Halverson", "the kitchen fire at 412 Larkspur Lane"] {
            let v = verify([fnol, report], about: about)
            #expect(v.verified.count == 1 && v.dropped.isEmpty, "\(about): \(v.dropped)")
        }
        let wrong = verify([fnol, other], about: "Greg Halvorsen")
        #expect(wrong.verified.isEmpty && wrong.dropped.first?.hasPrefix("a passage does not name Greg Halvorsen") == true, "\(wrong.dropped)")
        #expect(AIConflictContract.editDistance("halverson", "halvorsen", cap: 2) == 2 && AIConflictContract.editDistance("halverson", "henderson", cap: 2) == 3)
    }

    @Test("D1: the look's documents for checking are the text sent (approved transcription), keeping object, version, name and date; an unsent document keeps its own text; a sent one the ledger page missed is added")
    func verificationDocuments() {
        let a = UUID(), b = UUID(), c = UUID(), va = UUID(), vc = UUID()
        let ledger = [F.Document(objectID: a, sourceVersionID: va, text: Self.ocrText, fileName: "scan.pdf", date: Date(timeIntervalSince1970: 5)),
                      F.Document(objectID: b, sourceVersionID: nil, text: "withheld memo", fileName: "memo.txt")]
        let sent = [CaseReader.Document(objectID: a, sourceVersionID: va, fileName: "scan.pdf", text: Self.approvedText),
                    CaseReader.Document(objectID: c, sourceVersionID: vc, fileName: "note.png", text: Self.typedText)]
        let out = InvestigationContradictionGapService.verificationDocuments(ledger, sent: sent)
        #expect(out.count == 3)
        #expect(out[0].text == Self.approvedText && out[0].sourceVersionID == va && out[0].fileName == "scan.pdf" && out[0].date == Date(timeIntervalSince1970: 5))
        #expect(out[1].text == "withheld memo")
        #expect(out[2].objectID == c && out[2].sourceVersionID == vc && out[2].text == Self.typedText)
    }

    @Test("D1: after a completed comparison that rejected every proposal the empty list says no conflict could be confirmed, never 'No conflict identified'")
    func emptyStateAfterRejections() {
        func record(_ reasons: [String: Int], stored: Int = 0) -> AIConflictCheckRecord {
            AIConflictCheckRecord(state: .completed, at: Date(), proposed: reasons.values.reduce(0, +) + stored, stored: stored,
                                  rejected: reasons.values.reduce(0, +), rejectionReasons: reasons)
        }
        let quotes = CaseContradictionReviewModel.unconfirmedText(record(["quote not found word for word in document 2": 4, "quote not found word for word in document 3": 1]))
        #expect(quotes?.hasPrefix("No conflict could be confirmed: 5 proposals did not match their documents word for word.") == true, "\(quotes ?? "nil")")
        let mixed = CaseContradictionReviewModel.unconfirmedText(record(["quote not found word for word in document 2": 2, "a passage does not name Greg Halverson": 3]))
        #expect(mixed?.hasPrefix("No conflict could be confirmed: 5 proposals did not pass the check against their documents") == true, "\(mixed ?? "nil")")
        #expect(CaseContradictionReviewModel.unconfirmedText(record(["quote not found word for word in document 1": 1]))?
            .hasPrefix("No conflict could be confirmed: the AI's one proposal did not match its documents word for word.") == true)
        #expect(CaseContradictionReviewModel.unconfirmedText(record([:])) == nil, "nothing rejected: the completed headline stands")
        #expect(CaseContradictionReviewModel.unconfirmedText(record(["quote not found word for word in document 2": 1], stored: 1)) == nil)
        for text in [quotes, mixed] { #expect(text?.contains("No conflict identified") == false) }
    }
}

@Suite("Nine-persona D5 — the first question is not held up by the case picture", .serialized)
struct NinePersonaD5Tests {

    /// A gate the scripted picture reader waits on (a batch read that takes minutes).
    nonisolated final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private var _open = false
        func open() { lock.withLock { _open = true } }
        var isOpen: Bool { lock.withLock { _open } }
    }

    /// The AgentSplitX2Tests case (two documents, the record store wired), with a picture reader that waits on `gate`.
    static func rig(gate: Gate) async throws -> AgentSplitX2Tests.Rig {
        let docs = AgentSplitX2Tests.docs()
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        let ws = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);", [.uuid(ws), .text("Matter"), .real(1), .real(1)])
        let cases = InvestigationCaseRepository(database: db)
        let evidence = EvidenceStore(database: db)
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        var c = try await cases.createCase(workspaceID: ws, title: "Kestrova", actor: "u", at: t0)
        for d in docs {
            c = try await cases.includeSource(caseID: c.id, expectedRevision: c.revision, sourceRef: d.version.uuidString,
                                              sourceKind: .sourceVersion, actor: "u", at: t0)
        }
        let byVersion = Dictionary(uniqueKeysWithValues: docs.map { ($0.version, $0) })
        let recorder = UnifiedPathCaseTests.Recorder()
        let repo = CaseAIRecordRepository(database: db)
        var plan = CaseWholeReading(
            documents: { versions in versions.compactMap { byVersion[$0] }.map {
                CaseReader.Document(objectID: $0.object, sourceVersionID: $0.version, fileName: $0.name, text: $0.text) } },
            gate: { CloudSourceGate(resolve: { _ in .resolved(ProtectionLabel(sensitivity: .internalLevel, privileged: false)) }, legacyPrivileged: { [] }) },
            reader: { CaseReader { send in
                recorder.add(send)
                if send.purpose == "case.picture" {
                    // Bounded (no .timeLimit: an expiry kills the whole test host): the gate opens within the test, or the read gives up.
                    var waited = 0
                    while !gate.isOpen && waited < 6_000 { try await Task.sleep(nanoseconds: 20_000_000); waited += 1 }
                    return CaseReader.Reply(text: AgentSplitX2Tests.pictureReply(send))
                }
                return CaseReader.Reply(text: AgentSplitX2Tests.questionReply(send))
            } },
            permissions: CaseReadPermissionStore.inMemory(),
            askConsent: { _ in true })
        plan.aiRecords = repo
        let service = InvestigationAnswerService(
            cases: cases, resolver: CaseRetrievalScopeResolver(evidence: evidence), baseRetriever: CaseWholeReadingTests.EmptyRetriever(),
            evidence: evidence, makeBrain: { MasterBrain(retriever: $0) },
            objectVersions: { versions in Dictionary(uniqueKeysWithValues: versions.compactMap { byVersion[$0] }.map { ($0.object, Set([$0.version])) }) },
            caseReading: plan)
        return AgentSplitX2Tests.Rig(service: service, caseID: c.id, recorder: recorder, plan: plan, db: db, repo: repo)
    }

    static func pictureSends(_ r: AgentSplitX2Tests.Rig) -> Int { r.recorder.requests.filter { $0.purpose == "case.picture" }.count }

    @Test("D5: the first question is answered while the case picture is still being read; Auto-fill joins that reading (no second one); the picture finishes in the background")
    func questionGoesFirst() async throws {
        let gate = Gate()
        let r = try await Self.rig(gate: gate)
        // The picture reading cannot finish until the gate opens; the question must not wait for it.
        let a = try await r.service.answer(caseID: r.caseID, question: "Was Kestrova Supplies paid twice for INV-104?", access: .testUnrestricted()).verified
        #expect(!gate.isOpen)
        #expect(a.body.contains("INV-109") || a.body.contains("INR 50,000"), "the question was answered: \(a.body)")
        #expect(r.recorder.requests.contains { $0.purpose == "case.question" })
        #expect(await r.service.pictureReadingRunning(caseID: r.caseID), "the picture is read in the background")
        #expect(try await r.repo.records(caseID: r.caseID).isEmpty, "nothing of the picture stored yet")
        // Auto-fill while the picture is in flight: joins the same reading.
        let autoFill = Task { await r.service.readCasePicture(caseID: r.caseID) }
        try await Task.sleep(nanoseconds: 300_000_000)
        #expect(Self.pictureSends(r) == 1, "one picture reading per case, not a second: \(Self.pictureSends(r))")
        // A second question is not held up either.
        _ = try await r.service.answer(caseID: r.caseID, question: "Who approved the amendment?", access: .testUnrestricted())
        #expect(!gate.isOpen)
        gate.open()
        let outcome = await autoFill.value
        await r.service.waitForBackgroundWork(caseID: r.caseID)
        guard case .read(let stored) = outcome else { Issue.record("auto-fill did not read: \(outcome)"); return }
        #expect(stored == 3, "the joined reading's records: \(stored)")
        #expect(Set(try await r.repo.records(caseID: r.caseID).map(\.kind)) == [.entity, .event, .fact])
        #expect(Self.pictureSends(r) == 3, "write, correct, done — read once: \(Self.pictureSends(r))")
        #expect(!(await r.service.pictureReadingRunning(caseID: r.caseID)))
        #expect(await r.service.backgroundWorkCount(caseID: r.caseID) == 0)
    }

    @Test("D5: cancelling the case's background work stops an in-flight picture reading")
    func pictureCancelledWithTheCase() async throws {
        let gate = Gate()
        let r = try await Self.rig(gate: gate)
        _ = try await r.service.answer(caseID: r.caseID, question: "Who approved the amendment?", access: .testUnrestricted())
        #expect(await r.service.pictureReadingRunning(caseID: r.caseID))
        await r.service.cancelBackgroundWorkAndWait(caseID: r.caseID, stopWait: .seconds(10))
        await r.service.erasureFinished(caseID: r.caseID)
        try await Task.sleep(nanoseconds: 200_000_000)
        #expect(!(await r.service.pictureReadingRunning(caseID: r.caseID)))
        #expect(try await r.repo.records(caseID: r.caseID).isEmpty, "a cancelled picture stores nothing")
    }
}
