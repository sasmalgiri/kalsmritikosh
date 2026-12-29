//
//  FormatCorpusTests.swift
//  KalsmritikoshTests
//
//  Owner 2026-12-21 — "take more different types of cases in different countries and find out if all formats are able to
//  read; is it really asking a human for checking or not in case of parse fail or complex, scan image or handwriting? Put
//  all types of files to it for ingest and check if it is able to read."
//
//  Every file of Fixtures/FormatCorpus (scripts/eval/format_corpus.py: seven countries — India Hindi+English, Germany,
//  Japan, Brazil, China, Saudi Arabia/UAE Arabic, US/UK — and every format the app claims, with scans, phone photos,
//  handwriting, password-protected, damaged, empty and unknown files) is taken into a case exactly as "Add documents…"
//  does (CaseDocumentAdder: the ingest run that is the import receipt, the workspace, the case's intake decision) over the
//  production ingest stack (IngestStackBuilder: the app's parser registry over Apple Vision, the app's media transcription
//  setting, extractors, readiness, custody, container expansion) on a throwaway ledger per file. Then, per file, what the
//  app shows a person:
//    • read? — processing status, chunks, each expected key in the stored text and findable by keyword search (FTS);
//    • page account — SourcePageReadingService (Page n · no text / recognised, check), the import receipt's outcome;
//    • Sources ▸ Needs attention — listed? with which plain-words reason and which buttons (SourcesView rules);
//    • the case intake list's stage and the unread reason (UnreadSourceReason);
//    • the review prompt — "Scan readings to check" (ScanReadingReviewModel.load, which registers the case's machine
//      readings exactly as the Mac review screen does).
//  The phone reader (KalsmritikoshViewer CaseLocalReader + VisionPageRecognizer, in this Mac host — not a device) reads
//  every file too.
//
//  This is a MEASUREMENT suite first (the findings are the deliverable, docs/evidence/format-coverage-2026-12-21/RESULTS.md).
//  Each row is written as JSON to build/format-corpus (or the host's temporary folder) and printed on a line starting
//  "FMTCORPUS ". Gated on Vision answering (Vision stalls CI runners).
//  After the fixes of 2026-12-21 (D1–D16) each file goes into a case whose country is the file's country (the case's
//  reading languages, D2 / D8); the non-Latin scans and photos are read a second time in a case with no country (an
//  English Mac: the wrong-language re-read, D2 b). `FormatCorpusExpectations` then holds each fix where it is expected to
//  hold, so a regression fails the group, while every row is still recorded first.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
#if canImport(Speech)
import Speech
#endif
@testable import Kalsmritikosh

/// One file of the corpus manifest.
nonisolated struct FormatCorpusEntry: Codable, Sendable, CustomTestStringConvertible {
    let file: String?
    let format: String
    let country: String
    let countryCode: String
    let language: String
    let variant: String
    let expectedKeys: [String]
    let expectedOutcome: String
    let humanCheckExpected: Bool
    let generated: Bool
    let note: String
    let phoneKind: String?
    var testDescription: String { file ?? format }
}

/// What the app did with one file (the RESULTS.md columns and the evidence behind them).
nonisolated struct FormatCorpusRow: Codable, Sendable {
    var file: String
    var format: String
    var country: String
    var variant: String
    var expectedOutcome: String
    var keys: [String]
    // Reading
    var seconds: Double = 0
    var timedOut = false
    var thrown: String?
    var status: String?
    var stage: String?
    var detail: String?
    var chunks = 0
    var objects = 0
    var versions = 0
    var blockMethods: [String: Int] = [:]
    var keyInText: [String: Bool] = [:]
    var keyFTS: [String: Bool] = [:]
    var textSample = ""
    // Page account and states
    var pageCount: Int?
    var pageOutcomes: [String] = []
    var readingLimit: String?
    var disclosure: String?
    var textExtraction: String?
    var ocrState: String?
    var transcriptionState: String?
    var completion: String?
    var intakeStage: String?
    var unreadReason: String?
    // Prompts to a person
    var needsAttention = false
    var needsAttentionReason: String?
    var needsAttentionActions: [String] = []
    var receiptOutcome: String?
    var receiptReason: String?
    var receiptAttentionPages: [String] = []
    var addReceipt: String = ""
    var reviewRows: [String] = []
    var reviewError: String?
    var containerMembers: [String] = []
    var allFailures: [String] = []
    // After the fixes (2026-12-21): the case's country, how a failure is classified, the parts read as their own
    // documents, the languages a reading was made in.
    var caseCountry: String?
    var failureKind: String?
    var intakeRemedies: [String] = []
    var protectedMembers: [String] = []
    var children: [String] = []
    var ocrLanguages: [String] = []
    var ocrRetried = 0
    var ocrSuspect = 0
    var readingRoles: [String: Int] = [:]
    var asrLanguages: [String] = []
    var reviewWrongLanguage = 0
    // The same file in a case with no country (an English-only Mac), for non-Latin scans and photos (D2 b)
    var noCountryKeyInText: [String: Bool]?
    var noCountryReviewRows: [String]?
    var noCountrySample: String?
    // Phone reader
    var phoneKind: String?
    var phoneResults: [String] = []
    var phoneKeyInText: [String: Bool] = [:]
}

nonisolated enum FormatCorpus {
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/FormatCorpus", isDirectory: true)

    struct Manifest: Codable { let files: [FormatCorpusEntry] }

    static let entries: [FormatCorpusEntry] = {
        do {
            let data = try Data(contentsOf: folder.appendingPathComponent("manifest.json"))
            return try JSONDecoder().decode(Manifest.self, from: data).files.filter { $0.file != nil }
        } catch {
            print("FMTCORPUS-MANIFEST unreadable: \(error)")
            return []
        }
    }()

    static func group(_ g: String) -> [FormatCorpusEntry] {
        entries.filter { Self.group(of: $0) == g }
    }

    static func group(of e: FormatCorpusEntry) -> String {
        switch e.format {
        case "m4a", "wav", "aiff", "caf", "flac", "aac", "threegp", "mov", "mp4", "avi", "mkv", "webm": return "media"
        case "jpg", "png", "webp", "gif", "bmp", "heic", "tiff": return "images"
        case "pdf": return "pdf"
        case "docx", "xlsx", "xls", "pptx", "ppt", "doc", "odt", "ods", "rtf", "epub": return "office"
        case "eml", "mbox", "appleMail", "msg", "zip", "sevenZip": return "mail"
        default: return "text"
        }
    }

    /// Vision's language for each country (the evidence language a person would confirm).
    static let visionLanguage: [String: String] = ["IN": "hi-IN", "DE": "de-DE", "JP": "ja-JP", "BR": "pt-BR", "CN": "zh-Hans", "SA": "ar-SA", "US": "en-US"]
    /// The phone's evidence-language code for each country.
    static let phoneLanguage: [String: String] = ["IN": "hi", "DE": "de", "JP": "ja", "BR": "pt", "CN": "zh-Hans", "SA": "ar", "US": "en"]

    static let outputFolder: URL = {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for c in [repo.appendingPathComponent("build/format-corpus", isDirectory: true),
                  FileManager.default.temporaryDirectory.appendingPathComponent("FormatCorpus", isDirectory: true)] {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                try Data("ok".utf8).write(to: c.appendingPathComponent(".probe"))
                print("FMTCORPUS-FOLDER \(c.path)")
                return c
            } catch { continue }
        }
        return FileManager.default.temporaryDirectory
    }()

    static func record(_ row: FormatCorpusRow, suffix: String = "") {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let json = try? encoder.encode(row) else { return }
        let safe = row.file.replacingOccurrences(of: "/", with: "_")
        try? json.write(to: outputFolder.appendingPathComponent("\(safe)\(suffix).json"))
        encoder.outputFormatting = [.sortedKeys]
        if let line = try? encoder.encode(row) { print("FMTCORPUS " + String(decoding: line, as: UTF8.self)) }
    }

    /// Lower-cased, NFKC, all white space removed (OCR of CJK and Arabic puts spaces in different places).
    static func squash(_ s: String) -> String {
        s.precomposedStringWithCompatibilityMapping.lowercased().unicodeScalars
            .filter { !CharacterSet.whitespacesAndNewlines.contains($0) }.map(String.init).joined()
    }

    static func contains(_ text: String, _ key: String) -> Bool { squash(text).contains(squash(key)) }

    /// Run `body`, giving up (the work keeps running in the background) after `seconds`.
    static func withTimeout<T: Sendable>(_ seconds: Double, _ body: @escaping @Sendable () async throws -> T) async -> Result<T, Error>? {
        await withTaskGroup(of: Result<T, Error>?.self) { group in
            group.addTask {
                do { return .success(try await body()) } catch { return .failure(error) }
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    /// Vision answers on this Mac (the OCR pack's probe: the shared probe, then one longer wait). Not on a hosted CI runner
    /// (KALS_HOSTED_CI): this measurement suite reads ~130 files through Vision for many minutes, and the hosted runner
    /// stalled in it on its first CI run (2026-12-22, batch 8 sampled in FormatCorpusTests.measure); its findings are
    /// recorded in docs/evidence/format-coverage-2026-12-21/RESULTS.md and it is run on this Mac before a candidate.
    static var visionReady: Bool { ProcessInfo.processInfo.environment["KALS_HOSTED_CI"] == nil && OCRPack.visionReady }
}

/// The captured ingest results of one "Add documents…" (the adder sees only the file and version ids).
private actor ResultBox {
    var results: [String: IngestCoordinator.Result] = [:]
    var errors: [String: String] = [:]
    func put(_ name: String, _ r: IngestCoordinator.Result) { results[name] = r }
    func fail(_ name: String, _ e: String) { errors[name] = e }
}

@MainActor
@Suite("Format corpus 2026-12-21 — every format, seven countries, through Add documents and the review prompts", .serialized)
struct FormatCorpusTests {

    struct Rig {
        let db: Database
        let dir: URL
        let caseID: UUID
        let cases: InvestigationCaseRepository
        let adder: CaseDocumentAdder
        let coordinator: IngestCoordinator
    }

    /// A throwaway ledger with one workspace and one case, wired as AppState wires "Add documents…". `country`, when
    /// given, is recorded as the case's country (its reading languages come from it, D2 / D8).
    static func rig(ocr: (any OCREngine)? = nil, country: String? = nil) async throws -> Rig {
        let f = try await CaseFileTests.fixture(title: "Format corpus case")
        if let country {
            _ = try await CaseContextService(database: f.db).confirmLegacy(
                caseID: f.caseID, proposal: CaseContextProposal(personaID: "lawyer", assignmentID: "lawyer.litigation", country: country), actor: "Ada")
        }
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("fmtcorpus-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let vault = EvidenceVault(root: dir.appendingPathComponent("vault", isDirectory: true))
        let coordinator: IngestCoordinator
        if let ocr {
            // The remedy pass: the same registry over a reader pinned to the confirmed evidence language.
            coordinator = IngestCoordinator(
                universalRegistry: try UniversalParserRegistryBuilder.standard(ocr: ocr),
                entityExtractor: NLEntityExtractor(), entityLinker: EntityLinker(), eventExtractor: RuleEventExtractor(),
                files: FilesRepository(database: f.db), objects: KnowledgeObjectRepository(database: f.db),
                chunks: ChunksRepository(database: f.db), evidenceStore: EvidenceStore(database: f.db),
                ingestAttempts: IngestAttemptsRepository(database: f.db), sourceRelations: SourceRelationsRepository(database: f.db),
                readiness: SourceReadinessRepository(database: f.db),
                intakeCoordinator: UniversalSourceIntakeCoordinator(repository: CanonicalSourceIntakeRepository(database: f.db, vault: vault)))
        } else {
            coordinator = try await IngestStackBuilder.makeConfiguredCoordinator(database: f.db, vault: vault, chunker: Chunker())
        }
        let files = FilesRepository(database: f.db), objects = KnowledgeObjectRepository(database: f.db)
        let gf = GenericFactRepository(database: f.db), asrt = AssertionsRepository(database: f.db), tcs = TemporalClaimRepository(database: f.db)
        let events = EventsRepository(database: f.db), claims = ClaimRepository(database: f.db), store = EvidenceStore(database: f.db)
        let membership = WorkspaceMembershipDeriver(database: f.db, workspaces: f.workspaces)
        let producer = ClaimProducer(genericFacts: gf, assertions: asrt, temporalClaims: tcs, events: events, claims: claims, evidence: store)
        let projection = ClaimProjectionBackfill(producer: producer, progress: ClaimProjectionProgressRepository(database: f.db), membership: membership,
                                                 genericFacts: gf, temporalClaims: tcs, assertions: asrt, events: events)
        let wsc = WorkspaceSourceCoordinator(files: files, objects: objects, workspaces: f.workspaces, membership: membership, projection: projection, database: f.db)
        let intake = InvestigationWorkspaceIntake(cases: f.cases, workspaces: f.workspaces, coverage: CaseCoverageRepository(database: f.db))
        let adder = CaseDocumentAdder(database: f.db, cases: f.cases, intake: intake, coordinator: wsc, runs: IngestRunRepository(database: f.db))
        return Rig(db: f.db, dir: dir, caseID: f.caseID, cases: f.cases, adder: adder, coordinator: coordinator)
    }

    /// All text the ledger holds after the add (objects and evidence blocks — attachments and members included).
    static func ledgerText(_ db: Database) async throws -> String {
        let objects = try await db.query("SELECT content FROM knowledge_objects;", []).compactMap { $0.string(0) }
        let blocks = try await db.query("SELECT raw_text FROM evidence_blocks WHERE superseded_by_run IS NULL;", []).compactMap { $0.string(0) }
        return (objects + blocks).joined(separator: "\n")
    }

    /// Take one corpus file into a case and record everything a person would be shown.
    static func measure(_ e: FormatCorpusEntry, ocr: (any OCREngine)? = nil, country: String? = nil, timeout: Double = 420) async throws -> FormatCorpusRow {
        let name = try #require(e.file)
        var row = FormatCorpusRow(file: name, format: e.format, country: e.countryCode, variant: e.variant,
                                  expectedOutcome: e.expectedOutcome, keys: e.expectedKeys)
        row.caseCountry = country
        let r = try await rig(ocr: ocr, country: country)
        defer { try? FileManager.default.removeItem(at: r.dir) }
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        let url = input.appendingPathComponent(name)
        try FileManager.default.copyItem(at: FormatCorpus.folder.appendingPathComponent(name), to: url)

        let box = ResultBox()
        let coordinator = r.coordinator, adder = r.adder, caseID = r.caseID
        let started = Date()
        let outcome = await FormatCorpus.withTimeout(timeout) {
            try await adder.add(caseID: caseID, urls: [url], actor: "Ada", at: Date()) { u in
                do {
                    let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
                    await box.put(u.lastPathComponent, res)
                    return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
                } catch {
                    await box.fail(u.lastPathComponent, String(describing: error))
                    throw error
                }
            }
        }
        row.seconds = Date().timeIntervalSince(started)
        var addReceipt: CaseDocumentsAddReceipt?
        switch outcome {
        case nil: row.timedOut = true
        case .failure(let error)?: row.thrown = "add failed: \(error)"
        case .success(let receipt)?: addReceipt = receipt; row.addReceipt = receipt.summary
        }
        if row.timedOut { return row }
        if let res = await box.results[name] {
            row.status = res.processingStatus?.rawValue
            row.stage = res.processingStage
            row.detail = res.processingDetail
        }
        if let err = await box.errors[name] { row.thrown = err }
        let db = r.db
        row.chunks = Int(try await db.query("SELECT COUNT(*) FROM chunks WHERE superseded_by_run IS NULL;", []).first?.int(0) ?? 0)
        row.objects = Int(try await db.query("SELECT COUNT(*) FROM knowledge_objects;", []).first?.int(0) ?? 0)
        row.versions = Int(try await db.query("SELECT COUNT(*) FROM source_versions;", []).first?.int(0) ?? 0)
        for m in try await db.query("SELECT extraction_method, COUNT(*) FROM evidence_blocks WHERE superseded_by_run IS NULL GROUP BY 1;", []) {
            row.blockMethods[m.string(0) ?? "?"] = Int(m.int(1) ?? 0)
        }
        // D2 / D3 / D8 — what each reading was made in, re-read for a wrong language, still suspect, a broken text layer.
        for m in try await db.query("""
            SELECT json_extract(attributes, '$.ocrLanguages'), json_extract(attributes, '$.ocrLanguageRetried'),
                   json_extract(attributes, '$.ocrLanguageSuspect'), json_extract(attributes, '$.readingRole'),
                   json_extract(attributes, '$.asrLanguage')
              FROM evidence_blocks WHERE superseded_by_run IS NULL;
            """, []) {
            if let l = m.string(0), !row.ocrLanguages.contains(l) { row.ocrLanguages.append(l) }
            if (m.int(1) ?? 0) != 0 { row.ocrRetried += 1 }
            if (m.int(2) ?? 0) != 0 { row.ocrSuspect += 1 }
            if let role = m.string(3) { row.readingRoles[role, default: 0] += 1 }
            if let l = m.string(4), !row.asrLanguages.contains(l) { row.asrLanguages.append(l) }
        }
        // D11 / D12 — the parts read as their own documents (an Office file's pictures, a message's attachments).
        row.children = try await db.query("""
            SELECT sv.filename, r.relation FROM source_version_relations r
              JOIN source_versions sv ON upper(sv.id) = upper(r.child_source_version_id) ORDER BY sv.filename;
            """, []).map { "\($0.string(0) ?? "?") (\($0.string(1) ?? "?"))" }
        let text = try await ledgerText(db)
        row.textSample = String(text.replacingOccurrences(of: "\n", with: " ⏎ ").prefix(420))
        let chunks = ChunksRepository(database: db)
        for key in e.expectedKeys {
            row.keyInText[key] = FormatCorpus.contains(text, key)
            let hits = (try? await chunks.searchFTSPhrase(key, limit: 3)) ?? []
            row.keyFTS[key] = !hits.isEmpty
        }

        // The root version (the file itself).
        let root = try await db.query("""
            SELECT sv.id FROM source_versions sv WHERE sv.filename = ? ORDER BY sv.created_at LIMIT 1;
            """, [.text(name)]).first?.uuid(0)
        if let root {
            if let report = try? await SourcePageReadingService(database: db).report(sourceVersionID: root) {
                row.pageCount = report.pageCount
                row.pageOutcomes = report.pages.map { "p\($0.page):\($0.outcome.map { "\($0)" } ?? "\($0.state)")" }
                row.readingLimit = report.limit.map { "\($0)" }
                row.disclosure = report.disclosure
            }
            let snapshot = try? await SourceReadinessRepository(database: db).snapshot(sourceVersionID: root)
            if let s = snapshot {
                func d(_ x: SourceReadinessDimension) -> String? {
                    s.dimension(x).map { "\($0.state)" + ($0.detail.map { " (\($0))" } ?? "") }
                }
                row.textExtraction = d(.textExtraction); row.ocrState = d(.ocr); row.transcriptionState = d(.transcription)
                row.completion = "\(s.completionState) searchReady=\(s.isSearchReady) evidenceReady=\(s.isEvidenceReady)"
            }
            let hasText = row.chunks > 0
            let (stage, detail) = CaseIntakeStages.stage(snapshot: snapshot, hasLedgerText: hasText)
            row.intakeStage = stage.label + (detail.map { " — \($0)" } ?? "")
            // The case list's own line (it adds what became of the files inside an archive, D13).
            let intake = InvestigationWorkspaceIntake(cases: r.cases, workspaces: WorkspaceRepository(database: db), coverage: CaseCoverageRepository(database: db))
            if let entry = try? await intake.intakeList(caseID: r.caseID).first(where: { $0.sourceVersionID == root }) {
                row.intakeStage = entry.stage.label + (entry.stageDetail.map { " — \($0)" } ?? "")
                row.intakeRemedies = entry.remedies.map { "\($0)" }
            }
            if !hasText { row.unreadReason = UnreadSourceReason.text(snapshot: snapshot) }
            if let reading = await ImportReceiptLoader(database: db).versionReading(root) {
                let line = IntakeBatchLine(path: url.path, state: "done", outcome: .received, channel: nil, sourceVersionID: root, intakeOutcome: nil, error: nil)
                let item = ImportReceipt.classify(line, reading: reading, active: false)
                row.receiptOutcome = item.outcome.rawValue
                row.receiptReason = item.reason
                row.receiptAttentionPages = item.attentionPages.map { "p\($0.page):\($0.finding.rawValue)" }
            }
        }
        // The import receipt as the sidebar builds it from the run (covers a file that failed before a version existed).
        if let run = addReceipt?.runID, let receipt = try? await ImportReceiptLoader(database: db).receipt(run: run),
           let item = receipt.items.first, row.receiptOutcome == nil || item.outcome == .failed {
            row.receiptOutcome = item.outcome.rawValue
            row.receiptReason = item.reason
            row.receiptAttentionPages = item.attentionPages.map { "p\($0.page):\($0.finding.rawValue)" }
        }
        // Sources ▸ Needs attention (SourcesView.failedSection: recentFailures, the plain reason, and the remedies the view
        // shows — SourcesView.remedies: Enter password…, Request a copy, Read again, Read with AI…).
        let failures = await IngestAttemptsRepository(database: db).recentFailures(limit: 50)
        if let f = failures.first(where: { URL(string: $0.url)?.lastPathComponent == name || $0.url.hasSuffix(name) }) {
            row.needsAttention = true
            row.needsAttentionReason = UnreadSourceReason.failureReason(stage: f.stage, detail: f.detail)
            row.failureKind = UnreadSourceReason.failureKind(stage: f.stage, detail: f.detail).map { "\($0)" }
            let remedies = SourcesView.remedies(f)
            var actions = ["Add Folder…"]
            if remedies.contains(.enterPassword), f.sourceVersionID != nil { actions.append("Enter password…") }
            if remedies.contains(.requestCopy) { actions.append("Request a copy") }
            if let u = URL(string: f.url), u.isFileURL, remedies.contains(.readAgain) {
                actions.append("Read again")
                if remedies.contains(.readWithAI) { actions.append("Read with AI…") }
            }
            row.needsAttentionActions = actions
        } else if !failures.isEmpty {
            row.needsAttentionReason = "other failures listed: " + failures.map { URL(string: $0.url)?.lastPathComponent ?? $0.url }.joined(separator: ", ")
        }
        row.allFailures = failures.map { "\(URL(string: $0.url)?.lastPathComponent ?? $0.url): \(UnreadSourceReason.failureReason(stage: $0.stage, detail: $0.detail)) [\(($0.detail ?? "").prefix(160))]" }
        row.containerMembers = try await db.query("SELECT member_path, disposition, COALESCE(detail,'') FROM container_members ORDER BY ordinal;", [])
            .map { "\($0.string(0) ?? "?"): \($0.string(1) ?? "?") \($0.string(2) ?? "")" }
        // D13 — the password-protected files inside an archive that Needs attention lists.
        row.protectedMembers = await ContainerReadingSummary.protectedMembers(database: db).map { "\($0.containerName): \($0.memberName)" }
        // "Scan readings to check" — the review screen's own load (it registers the case's machine readings first).
        let record = try await r.cases.fetch(caseID: r.caseID)
        let scope: Set<UUID>
        if let record { scope = try await CaseRetrievalScopeResolver(evidence: EvidenceStore(database: db)).scope(for: record).authorizedSourceVersionIDs }
        else { scope = [] }
        let model = ScanReadingReviewModel(caseID: r.caseID, actor: "Ada", database: db, scope: { _ in scope })
        await model.load()
        row.reviewError = model.loadError
        row.reviewRows = model.rows.map { r in
            var line = "\(r.documentName) \(r.pageLabel) \(r.methodLabel) \(r.state)"
            if let note = r.languageNote { line += " [\(note.languages.joined(separator: ","))\(note.retried ? " re-read" : "")]" }
            if r.possiblyWrongLanguage { line += " possibly-wrong-language" }
            return line
        }
        row.reviewWrongLanguage = model.rows.filter(\.possiblyWrongLanguage).count
        return row
    }

    /// The phone reader on the same file (CaseLocalReader with Vision; no speech reader on a Mac host).
    nonisolated static func phone(_ e: FormatCorpusEntry, into row: inout FormatCorpusRow) async {
        guard let name = e.file else { return }
        let kind: EvidenceKind
        switch e.phoneKind ?? (FormatCorpus.group(of: e) == "images" ? "photo" : FormatCorpus.group(of: e) == "media" ? (["mov", "mp4", "avi", "mkv", "webm"].contains(e.format) ? "video" : "audio") : "file") {
        case "scan": kind = .scan
        case "photo": kind = .photo
        case "audio": kind = .audio
        case "video": kind = .video
        default: kind = .file
        }
        row.phoneKind = kind.rawValue
        let lang = FormatCorpus.phoneLanguage[e.countryCode] ?? "und"
        let results = await CaseLocalReader(pages: VisionPageRecognizer(), speech: nil)
            .readings(FormatCorpus.folder.appendingPathComponent(name), kind: kind, language: lang, pages: nil)
        var text = ""
        for r in results {
            var line: String = "\(r.method)/\(r.status.rawValue)"
            if let reason = r.reason { line += "/\(reason.rawValue)" }
            line += " segs=\(r.segments.count)"
            if r.needsReview { line += " needsReview" }
            if !r.unreadPages.isEmpty { line += " unread=\(r.unreadPages)" }
            if !r.unexaminedPictures.isEmpty { line += " pictures=\(r.unexaminedPictures.count)" }
            row.phoneResults.append(line)
            let parts: [String] = r.segments.map { (s: CaseReadSegment) -> String in s.text }
            text += parts.joined(separator: "\n") + "\n"
        }
        for key in e.expectedKeys { row.phoneKeyInText[key] = FormatCorpus.contains(text, key) }
    }

    static func run(_ e: FormatCorpusEntry) async throws {
        // The case's country is the file's country (an Indian case's documents, a Japanese case's …).
        let country = FormatCorpus.visionLanguage[e.countryCode] == nil ? nil : e.countryCode
        var row = try await measure(e, country: country, timeout: e.file == "US-scan-62-pages.pdf" ? 900 : 420)
        await Self.phone(e, into: &row)
        // D2 (b): a non-Latin scan or photo in a case with no country, read by an English-only Mac (the wrong-language
        // check and re-read).
        if FormatCorpusExpectations.nonLatinScan(e) {
            if let bare = try? await measure(e, timeout: 300) {
                row.noCountryKeyInText = bare.keyInText
                row.noCountryReviewRows = bare.reviewRows
                row.noCountrySample = bare.textSample
            }
        }
        FormatCorpus.record(row)
        let speech = FormatCorpus.group(of: e) == "media" ? await FormatCorpusExpectations.newerRecogniserSupports(e.countryCode) : false
        FormatCorpusExpectations.check(e, row, newerRecogniserSupportsCaseLanguage: speech)
    }

    static func runGroup(_ g: String) async throws {
        print("FMTCORPUS-ENV visionDefault=\(VisionOCR.defaultLanguages) system=\(InterfaceLanguage.systemLanguages) visionSupported=\(VisionOCR.supportedLanguages.sorted()) speech=\(SpeechTranscriber.languageCode) media=\(KnowledgeModuleFlags.isEnabled(.mediaTranscription))")
        for e in FormatCorpus.group(g) {
            do { try await run(e) } catch {
                FormatCorpus.record(FormatCorpusRow(file: e.file ?? e.format, format: e.format, country: e.countryCode, variant: e.variant,
                                                    expectedOutcome: e.expectedOutcome, keys: e.expectedKeys, thrown: "suite error: \(error)"))
            }
        }
    }

    @Test("Manifest: every generated file is present")
    func manifestComplete() {
        #expect(FormatCorpus.entries.count >= 120)
        for e in FormatCorpus.entries {
            #expect(FileManager.default.fileExists(atPath: FormatCorpus.folder.appendingPathComponent(e.file!).path), "\(e.file!)")
        }
    }

    @Test("Text, data, chat and database files", .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func text() async throws { try await Self.runGroup("text") }

    @Test("Office, OpenDocument, RTF and EPUB files", .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func office() async throws { try await Self.runGroup("office") }

    @Test("E-mail and archives (attachments and members)", .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func mail() async throws { try await Self.runGroup("mail") }

    @Test("PDFs: born-digital, scanned, handwriting, mixed, password, 62 pages, damaged, empty", .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func pdf() async throws { try await Self.runGroup("pdf") }

    @Test("Pictures: photos, handwriting, every picture format, TIFF frames, strip, blank, damaged", .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func images() async throws { try await Self.runGroup("images") }

    @Test("Audio and video in seven languages", .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func media() async throws { try await Self.runGroup("media") }
}

/// The fixes of 2026-12-21 (RESULTS.md D1–D16), held per corpus file where each is expected to hold. Called after the row
/// is recorded, so a failure still leaves the measurement behind it. Each message names the defect.
@MainActor
enum FormatCorpusExpectations {
    static let nonLatinCountries: Set<String> = ["IN", "JP", "CN", "SA"]

    /// A scan, photo or page picture whose key words are in a non-Latin script (D2).
    nonisolated static func nonLatinScan(_ e: FormatCorpusEntry) -> Bool {
        ["images", "pdf"].contains(FormatCorpus.group(of: e)) && nonLatinCountries.contains(e.countryCode)
            && e.variant.range(of: "born-digital|password|cut|zero|mixed|page 1 born", options: .regularExpression) == nil
            && !e.expectedKeys.isEmpty
    }

    static let internalNames = ["metadataExtraction", "textExtraction", "notStarted", "parsing blocked", "parsing partial",
                                "transcription blocked", "transcription partial", "rawValue"]

    /// D17 — this Mac's newer speech recogniser can transcribe the country's first reading language.
    nonisolated static func newerRecogniserSupports(_ country: String) async -> Bool {
        #if canImport(Speech)
        guard #available(macOS 26, *), let first = ReadingLanguages.forCountry(country).first else { return false }
        let id = ReadingLanguages.speechLocaleIdentifier(first)
        guard let l = await Speech.SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: id)) else { return false }
        return ReadingLanguages.base(l.identifier(.bcp47)) == ReadingLanguages.base(id)
        #else
        return false
        #endif
    }

    static func check(_ e: FormatCorpusEntry, _ row: FormatCorpusRow, newerRecogniserSupportsCaseLanguage: Bool = false) {
        let name = row.file
        let group = FormatCorpus.group(of: e)
        let all = { (d: [String: Bool], keys: [String]) in keys.allSatisfy { d[$0] == true } }
        let keysIn = all(row.keyInText, e.expectedKeys)
        let ctx = "\(name): text=\(row.textSample.prefix(160)) stage=\(row.intakeStage ?? "nil") receipt=\(row.receiptOutcome ?? "nil") \(row.receiptReason ?? "")"

        // D1 / D10 — WhatsApp / Signal / Slack exports read, also with one or two messages, loose or in a ZIP.
        if ["WhatsApp Chat - Ravi Menon.txt", "_chat.txt", "BR-WhatsApp-export.zip"].contains(name) {
            #expect(row.status != "failed" && row.thrown == nil, "D1/D10 \(ctx) thrown=\(row.thrown ?? "nil")")
            #expect(keysIn, "D1/D10 every key read: \(ctx)")
        }
        // D2 (a) — a non-Latin scan or photo in a case of its country is read in its language; (b) in a case with no country
        // the English-only reading is caught and read again.
        if nonLatinScan(e) {
            #expect(keysIn, "D2 (a) read in the case's language: \(row.keyInText) \(ctx)")
            let lang = ReadingLanguages.forCountry(e.countryCode).first.map(ReadingLanguages.base) ?? "?"
            #expect(row.ocrLanguages.contains { $0.contains("\"\(lang)") }, "D2 (a) the page records it was read in \(lang): \(row.ocrLanguages)")
            if let bare = row.noCountryKeyInText {
                #expect(all(bare, e.expectedKeys), "D2 (b) no country: the wrong-language reading is read again: \(bare) \(row.noCountrySample?.prefix(160) ?? "")")
            }
        }
        // D3 — born-digital Hindi and Arabic PDFs with a broken text layer are read from the page picture and go to review.
        if ["IN-native.pdf", "SA-native.pdf"].contains(name) {
            #expect(keysIn, "D3 read from the page picture: \(row.keyInText) \(ctx)")
            #expect(row.readingRoles["brokenTextLayer", default: 0] > 0, "D3 the native layer is marked broken: \(row.readingRoles)")
            #expect(!row.reviewRows.isEmpty, "D3 the page reading goes to review")
        }
        // D4 (and D9 for UTF-16) — every key the app stored is found by keyword search, CJK words inside a sentence included.
        for key in e.expectedKeys where row.keyInText[key] == true {
            #expect(row.keyFTS[key] == true, "D4 stored but not found by search: \(key) in \(name)")
        }
        // D5 — a failure is told apart, with the remedy that can help.
        let kinds: [String: String] = [
            "DE-password.pdf": "passwordNeeded", "US-password.pdf": "passwordNeeded",
            "US-password.docx": "protectedCannotOpen", "BR-password.xlsx": "protectedCannotOpen",
            "US-truncated.pdf": "damaged", "DE-truncated.docx": "damaged", "BR-garbage.xlsx": "damaged",
            "EMPTY-zero.pdf": "empty", "EMPTY-zero.docx": "empty", "EMPTY-zero.txt": "empty", "EMPTY-zero.jpg": "empty",
            "MIX-unknown.xyz": "unsupported",
        ]
        if let kind = kinds[name] {
            #expect(row.needsAttention, "D5/D7 listed under Needs attention: \(ctx)")
            #expect(row.failureKind == kind, "D5/D7 \(name) is \(kind), not \(row.failureKind ?? "an ordinary failure"): \(row.needsAttentionReason ?? "")")
            if kind == "passwordNeeded" {
                #expect(row.needsAttentionActions.contains("Enter password…"), "D5 Enter password…: \(row.needsAttentionActions)")
            } else {
                #expect(row.needsAttentionActions.contains("Request a copy"), "D5 Request a copy: \(row.needsAttentionActions)")
            }
            #expect(!row.needsAttentionActions.contains("Read again") && !row.needsAttentionActions.contains("Read with AI…"),
                    "D5 reading again cannot help: \(row.needsAttentionActions)")
        }
        // D6 — a file that was read is never "unreadable — no text was read".
        let isMedia = group == "media" && !["mkv", "webm"].contains(e.format)
        if ["MIX-nested.zip", "JP-archive.7z", "BR-WhatsApp-export.zip", "US-legacy.ppt", "US-events.jsonl"].contains(name) || (isMedia && row.chunks > 0) {
            #expect(row.receiptOutcome != ImportItemOutcome.unreadable.rawValue && row.receiptOutcome != ImportItemOutcome.failed.rawValue,
                    "D6 read, not unreadable: \(ctx)")
        }
        // Case list vs receipt (2026-12-21): read without located blocks is "Read" on the case list, as on the receipt.
        if ["MIX-nested.zip", "JP-archive.7z", "BR-WhatsApp-export.zip", "US-legacy.ppt", "US-events.jsonl"].contains(name) {
            #expect(row.intakeStage == "Read", "case list agrees with the receipt: \(ctx)")
        }
        // D7 — no picture waits to be read forever; a picture skipped for its size offers Read anyway.
        if ["US-narrow-strip.png", "US-blank-page.png"].contains(name) {
            #expect(!(row.intakeStage ?? "").contains("waiting to be read"), "D7 a final state: \(ctx)")
        }
        if name == "US-narrow-strip.png" {
            #expect(row.pageOutcomes.joined().contains("recognitionSkipped"), "D7 skipped, not 'no text': \(row.pageOutcomes)")
            #expect((row.intakeStage ?? "").contains("Read anyway"), "D7 Read anyway: \(ctx)")
        }
        // D8 — a recording is transcribed in the case's language, its transcript is `asr` blocks that go to review, and
        // transcription is no longer left blocked.
        if isMedia && row.chunks > 0 {
            #expect(row.blockMethods["asr", default: 0] > 0, "D8 transcript blocks: \(row.blockMethods)")
            #expect(!row.reviewRows.isEmpty, "D8 the transcript goes to review: \(ctx)")
            #expect((row.transcriptionState ?? "").hasPrefix("ready") || (row.transcriptionState ?? "").hasPrefix("partial"),
                    "D8 transcription advanced: \(row.transcriptionState ?? "nil")")
            let lang = ReadingLanguages.forCountry(e.countryCode).first.map(ReadingLanguages.base) ?? "?"
            // D17 (fixed 2026-12-21): the newer recogniser refused a sixth language for the app ("Too many allocated
            // locales, 5 maximum") and the older one's transcript in this Mac's language kept the case's label. Now a
            // reservation the app no longer needs is released first, so every case language this Mac's newer recogniser
            // supports is transcribed in it; and the label is the language the transcript was really made in.
            if newerRecogniserSupportsCaseLanguage {
                #expect(row.asrLanguages.contains { ReadingLanguages.base($0) == lang }, "D8/D17 transcribed in the case's language \(lang): \(row.asrLanguages)")
            }
            if !row.asrLanguages.contains(where: { ReadingLanguages.base($0) == lang }) {
                #expect(row.reviewWrongLanguage > 0, "D8 a transcript not made in the case's language is flagged on the review row: \(row.reviewRows)")
            }
        }
        if isMedia && e.countryCode == "US" {
            #expect(keysIn, "D8 English speech still transcribed: \(ctx)")
        }
        // D9 — legacy encodings decoded.
        if ["JP-register-shiftjis.csv", "DE-buchung-cp1252.csv", "SA-note-utf16.txt"].contains(name) {
            #expect(keysIn, "D9 decoded: \(ctx)")
            #expect(all(row.keyFTS, e.expectedKeys), "D9 found by search: \(row.keyFTS)")
        }
        // XML attribute values (2026-12-21): the names and the case number held in attributes are read and found.
        if name == "DE-akte.xml" {
            #expect(keysIn, "XML attributes read: \(ctx)")
            #expect(all(row.keyFTS, e.expectedKeys), "XML attributes found by search: \(row.keyFTS)")
        }
        // D11 — the picture inside a Word, Excel or PowerPoint file is read as its own document and offered for review.
        if ["DE-word-with-picture.docx", "DE-sheet-with-picture.xlsx", "JP-slides-with-picture.pptx"].contains(name) {
            #expect(row.keyInText["PIC-4040"] == true, "D11 the picture's text: \(ctx)")
            #expect(row.children.contains { $0.hasSuffix("(embedded)") }, "D11 the picture is a child document: \(row.children)")
            #expect(row.reviewRows.contains { $0.contains("picture 1") }, "D11 offered for review: \(row.reviewRows)")
        }
        // D12 — an Outlook .msg's attachment is read.
        if name == "US-outlook.msg" {
            #expect(row.keyInText["Penhallow"] == true && row.keyFTS["Penhallow"] == true, "D12 the attachment is read: \(ctx)")
            #expect(row.children.contains { $0.hasSuffix("(attachment)") }, "D12 the attachment is a child document: \(row.children)")
        }
        // D13 — a password-protected file inside a ZIP is shown to a person.
        if name == "US-encrypted-member.zip" {
            #expect(row.receiptOutcome == ImportItemOutcome.needsReview.rawValue && (row.receiptReason ?? "").contains("secret.txt"), "D13 receipt: \(ctx)")
            #expect((row.intakeStage ?? "").contains("secret.txt"), "D13 case list: \(ctx)")
            #expect(row.protectedMembers.contains { $0.hasSuffix("secret.txt") }, "D13 Needs attention: \(row.protectedMembers)")
        }
        // D14 — no internal step names on the case list.
        for internalName in internalNames {
            #expect(!(row.intakeStage ?? "").contains(internalName), "D14 internal name on the case list: \(ctx)")
        }
        // D16 — no raw reader error or staging path in a reason a person reads.
        for reason in [row.receiptReason, row.needsAttentionReason].compactMap({ $0 }) {
            #expect(!reason.contains("file://") && !reason.contains("/Users/") && !reason.contains("loaderFailure(") && !reason.contains("pluginID"),
                    "D16 raw detail in a reason: \(name): \(reason)")
        }
        // D15 — the phone reader (iPhone code in this Mac host).
        let phoneKeys = e.expectedKeys.filter { $0 != "PIC-4040" && $0 != "15550.5" }
        let phoneText = row.phoneResults.joined(separator: " | ")
        if ["BR-page.bmp", "CN-page.gif", "JP-page.webp", "JP-register-shiftjis.csv", "DE-buchung-cp1252.csv", "SA-note-utf16.txt",
            "DE-textutil.rtf", "JP-textutil.rtf", "BR-ledger-formulas.xlsx", "DE-sheet-with-picture.xlsx", "JP-slides.pptx", "SA-slides.pptx"].contains(name)
            || (e.format == "eml") {
            #expect(all(row.phoneKeyInText, phoneKeys), "D15 phone reads \(name): \(row.phoneKeyInText) \(phoneText)")
        }
        if ["doc", "xls", "ppt", "msg", "odt", "ods", "epub", "zip", "sevenZip", "sqlite"].contains(e.format) {
            #expect(phoneText.contains("readOnMac"), "D15 the phone says it is read on the Mac: \(name): \(phoneText)")
        }
        if group == "images", row.phoneResults.contains(where: { !$0.contains("segs=0") }) {
            #expect(phoneText.contains("needsReview"), "D15 a phone photo's reading needs review: \(name): \(phoneText)")
        }
    }
}
#endif
