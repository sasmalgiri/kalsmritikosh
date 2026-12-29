//
//  WorldCasesTests.swift
//  KalsmritikoshTests
//
//  Release list A6 (owner 2026-12-21: "recheck with different cases with all 9 domains … our app should be able to handle
//  any type of case in the world"). 36 cases — the nine persona domains × four countries each (India, Germany, Japan,
//  Brazil, Saudi Arabia, China; each country in six cases) — made by scripts/eval/world_cases.py into
//  /tmp/kals-world-cases. Each case holds the mix a real case has, in its country's language, script, date and money
//  formats: a Word letter, a scanned receipt, an e-mail with a statement PDF and a phone photo attached, a spreadsheet, a
//  lawyer's ZIP with a nested ZIP, a password-protected PDF, handwriting (Germany, Brazil) and a recorded interview
//  (journalist cases).
//
//  Each case END TO END, as a person works it: a case with the persona's assignment and the country is opened; every
//  file is added at once through "Add documents…" (CaseDocumentAdder → the production ingest stack over Apple Vision);
//  then what the person meets:
//    1. read     — every born-digital key (the case number, the payee inside a running sentence — CJK, Arabic, Devanagari
//                  included —, the statement attached to the e-mail, the ledger code, the lawyer's note and the annex in
//                  the nested ZIP) is found by keyword search;
//    2. locked   — the password-protected PDF is in Needs attention with "Enter password…";
//    3. check    — every scan, photo and handwritten page is in "Scan readings to check" and waits for a person (A3: no
//                  Online here, so no page is judged printed); its text is not in what the case reads;
//    4. approve  — the person checks the receipt scan against the original, types the reading right and approves it;
//    5. Ask      — what a question in the case sends to the AI (AppState.caseReadableDocuments, the case reader's input)
//                  holds the case number, the payee, the statement, the ledger code, the lawyer's note, the annex and the
//                  approved receipt — and not the unchecked photo or handwriting.
//  The answer and the report themselves need Online (the test host has no network): they are run live in the A10
//  persona re-run. A row per case is printed on a line starting "WORLDCASE " and written to /tmp/kals-world-cases/results.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
@testable import Kalsmritikosh

nonisolated struct WorldCaseFile: Codable, Sendable {
    let name: String
    let role: String
    let found: [String]
    let personChecks: Bool
    let reviewerText: String?
    let withheldUntilChecked: [String]
    let password: String?
}

nonisolated struct WorldCase: Codable, Sendable, CustomTestStringConvertible {
    let id: String
    let persona: String
    let assignment: String
    let country: String
    let language: String
    let title: String
    let payer: String
    let payee: String
    let amount: String
    let date: String
    let keys: [String: String]
    let files: [WorldCaseFile]
    var testDescription: String { "\(id) \(persona) \(country)" }
}

nonisolated struct WorldCaseRow: Codable, Sendable {
    var id: String
    var persona: String
    var country: String
    var notFound: [String] = []
    var lockedSaid = false
    var reviewRows = 0
    var waitingForPerson = 0
    var leakedBeforeCheck: [String] = []
    var approved = false
    var askMissing: [String] = []
    var askLeaked: [String] = []
    /// Keys a person had to check first (the page and the reasons), approved, then sent.
    var heldForPerson: [String] = []
    var recording: String?
    var failures: [String] = []
    var seconds = 0.0
}

@Suite("A6 world cases: nine domains × four countries, end to end", .serialized)
struct WorldCasesTests {

    static let folder = URL(fileURLWithPath: "/tmp/kals-world-cases")
    static let cases: [WorldCase] = {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("cases.json")) else { return [] }
        do { return try JSONDecoder().decode([WorldCase].self, from: data) } catch {
            print("WORLDCASE manifest unreadable: \(error)"); return []
        }
    }()
    static var ready: Bool { !cases.isEmpty && FormatCorpus.visionReady }

    @Test("The world-case set: 36 cases, nine domains, each country in six cases",
          .enabled(if: !cases.isEmpty, "run scripts/eval/world_cases.py first"))
    func manifest() {
        #expect(Self.cases.count == 36)
        #expect(Set(Self.cases.map(\.persona)).count == 9)
        let byCountry = Dictionary(grouping: Self.cases, by: \.country).mapValues(\.count)
        #expect(byCountry.values.allSatisfy { $0 == 6 } && byCountry.count == 6, "\(byCountry)")
    }

    static func text(_ docs: [CaseReader.Document]) -> String { docs.map(\.text).joined(separator: "\n") }

    @Test("A world case end to end: read, locked file said, scans wait for a person, approve, what Ask sends",
          .enabled(if: ready, "no world-case set, or Vision does not answer"), arguments: cases)
    @MainActor func worldCase(_ c: WorldCase) async throws {
        let started = Date()
        var row = WorldCaseRow(id: c.id, persona: c.persona, country: c.country)
        defer {
            row.seconds = Date().timeIntervalSince(started)
            Self.record(row)
        }
        let files = try c.files.map { f in (name: f.name, data: try Data(contentsOf: Self.folder.appendingPathComponent(c.id).appendingPathComponent(f.name))) }
        let run = try await EmailPersonaCasesTests.run(c.persona, c.assignment, country: c.country, files: files)
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        let db = run.rig.db

        // 1. Read: every born-digital key found by search.
        let chunks = ChunksRepository(database: db)
        for key in [c.id, c.payee] + c.files.flatMap(\.found) {
            if try await chunks.searchFTSPhrase(key, limit: 3).isEmpty { row.notFound.append(key) }
        }
        #expect(row.notFound.isEmpty, "\(c.id): not found by search: \(row.notFound)")

        // 2. The locked PDF: Needs attention, with "Enter password…".
        if let locked = c.files.first(where: { $0.password != nil }) {
            let failures = await IngestAttemptsRepository(database: db).recentFailures(limit: 50)
            if let f = failures.first(where: { URL(string: $0.url)?.lastPathComponent == locked.name || $0.url.hasSuffix(locked.name) }) {
                row.lockedSaid = SourcesView.remedies(f).contains(.enterPassword)
            }
            #expect(row.lockedSaid, "\(c.id): \(locked.name) is in Needs attention with Enter password…")
        }

        // 3. Scan readings to check: every picture page waits for a person; its text is not case text.
        let model = try await RecordingTranscriptReviewTests.model(run.rig)
        await model.load()
        row.reviewRows = model.rows.count
        row.waitingForPerson = model.rows.filter(\.needsPerson).count
        let pictureFiles = c.files.filter { $0.personChecks && $0.role != "recording" }
        #expect(row.reviewRows >= pictureFiles.count, "\(c.id): \(row.reviewRows) review rows for \(pictureFiles.count) picture files")
        #expect(model.rows.filter { $0.revision?.method != .asr }.allSatisfy { $0.needsPerson && $0.reasons.contains(.notClassified) },
                "\(c.id): every picture page waits for a person (not judged printed without Online)")
        let record = try #require(try await run.rig.cases.fetch(caseID: run.rig.caseID))
        let versions = try await CaseRetrievalScopeResolver(evidence: EvidenceStore(database: db)).scope(for: record).authorizedSourceVersionIDs
        let objects = KnowledgeObjectRepository(database: db)
        let resolver = ApprovedTextResolver(database: db)
        let review = TranscriptionReviewRepository(database: db)
        let before = Self.text(try await AppState.caseReadableDocuments(caseID: run.rig.caseID, versions: versions, objects: objects,
                                                                         resolver: resolver, review: review))
        for f in pictureFiles { for key in f.withheldUntilChecked where before.contains(key) { row.leakedBeforeCheck.append(key) } }
        #expect(row.leakedBeforeCheck.isEmpty, "\(c.id): unchecked readings reached the case: \(row.leakedBeforeCheck)")

        // 4. The person checks the receipt scan, types it right and approves it.
        let scan = try #require(c.files.first { $0.role == "scan" })
        let scanVersion = run.roots[scan.name] ?? nil
        if let scanRow = model.rows.first(where: { $0.occurrence.sourceVersionID == scanVersion }) {
            await model.select(scanRow.id)
            model.editorText = scan.reviewerText ?? ""
            if model.edited { model.editReason = "checked against the original scan" }
            model.confirmed = true
            await model.approve()
            row.approved = model.error == nil && model.selected?.state == .approved
            if let e = model.error { row.failures.append("approve: \(e)") }
        } else {
            row.failures.append("no review row for \(scan.name)")
        }
        #expect(row.approved, "\(c.id): the receipt scan approved — \(row.failures)")

        // 5. What a question in the case sends to the AI.
        var after = Self.text(try await AppState.caseReadableDocuments(caseID: run.rig.caseID, versions: versions, objects: objects,
                                                                        resolver: resolver, review: review))
        var wanted = [c.id, c.payee] + c.files.filter { $0.role != "scan" }.flatMap(\.found)
        if let r = c.keys["R"] { wanted.append(r) }
        // A born-digital page whose own text disagrees with what is recognised on it (a Devanagari or Arabic PDF made with a
        // broken text layer) is read from its picture and waits for a person (A3): its keys must be in a waiting review row,
        // and reach the case once the person approves the page.
        let held = wanted.filter { !FormatCorpus.contains(after, $0) }
        for key in held {
            guard let waiting = model.rows.first(where: { $0.needsPerson && $0.state != .approved && ($0.revision?.text ?? "").contains(key) }) else { continue }
            row.heldForPerson.append("\(key): \(waiting.reasons.map(\.rawValue).joined(separator: ","))")
            await model.select(waiting.id)
            model.confirmed = true
            await model.approve()
            if let e = model.error { row.failures.append("approve \(key): \(e)") }
        }
        if !held.isEmpty {
            after = Self.text(try await AppState.caseReadableDocuments(caseID: run.rig.caseID, versions: versions, objects: objects,
                                                                    resolver: resolver, review: review))
        }
        row.askMissing = wanted.filter { !FormatCorpus.contains(after, $0) }
        row.askLeaked = [c.keys["N"], c.keys["H"]].compactMap { $0 }.filter { k in
            c.files.contains { $0.withheldUntilChecked.contains(k) } && after.contains(k)
        }
        #expect(row.askMissing.isEmpty, "\(c.id): what Ask sends lacks \(row.askMissing)")
        #expect(row.askLeaked.isEmpty, "\(c.id): what Ask sends holds unchecked readings \(row.askLeaked)")

        // A recorded interview (journalist cases): transcribed and waiting for a person, or said as not transcribed.
        if let rec = c.files.first(where: { $0.role == "recording" }), let v = run.roots[rec.name] ?? nil {
            let lines = try await db.query("SELECT COUNT(*) FROM evidence_blocks WHERE source_version_id = ? AND extraction_method = 'asr';", [.uuid(v)])
                .first?.int(0) ?? 0
            let reading = try await EmailPersonaCasesTests.reading(run, rec.name)
            row.recording = lines > 0 ? "\(lines) transcript lines; review rows \(model.rows.filter { $0.revision?.method == .asr }.count)"
                                      : "not transcribed: \(reading.detail ?? reading.stage ?? "no detail")"
        }
    }

    static func record(_ row: WorldCaseRow) {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        guard let data = try? enc.encode(row), let line = String(data: data, encoding: .utf8) else { return }
        print("WORLDCASE \(line)")
        let dir = folder.appendingPathComponent("results", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: dir.appendingPathComponent("\(row.id).json"))
    }
}
#endif
