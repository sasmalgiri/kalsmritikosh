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
//  For the non-Latin scans and photos the same file is also read with the language confirmed (the remedy the app offers:
//  the evidence language), to tell a reader limit from a language setting.
//  The phone reader (KalsmritikoshViewer CaseLocalReader + VisionPageRecognizer, in this Mac host — not a device) reads
//  every file too.
//
//  This is a MEASUREMENT suite: nothing here asserts a product outcome (the findings are the deliverable,
//  docs/evidence/format-coverage-2026-12-21/RESULTS.md). Each row is written as JSON to build/format-corpus (or the host's
//  temporary folder) and printed on a line starting "FMTCORPUS ". Gated on Vision answering (Vision stalls CI runners).
//

import Foundation
import Testing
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
    // Remedy (evidence language confirmed) for non-Latin scans
    var remedyLanguages: [String]?
    var remedyKeyInText: [String: Bool]?
    var remedySample: String?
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

    /// Vision answers on this Mac (the OCR pack's probe: the shared probe, then one longer wait).
    static var visionReady: Bool { OCRPack.visionReady }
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

    /// A throwaway ledger with one workspace and one case, wired as AppState wires "Add documents…".
    static func rig(ocr: (any OCREngine)? = nil) async throws -> Rig {
        let f = try await CaseFileTests.fixture(title: "Format corpus case")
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
    static func measure(_ e: FormatCorpusEntry, ocr: (any OCREngine)? = nil, timeout: Double = 420) async throws -> FormatCorpusRow {
        let name = try #require(e.file)
        var row = FormatCorpusRow(file: name, format: e.format, country: e.countryCode, variant: e.variant,
                                  expectedOutcome: e.expectedOutcome, keys: e.expectedKeys)
        let r = try await rig(ocr: ocr)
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
        // Sources ▸ Needs attention (SourcesView.failedSection: recentFailures, the plain reason, Read again / Read with AI).
        let failures = await IngestAttemptsRepository(database: db).recentFailures(limit: 50)
        if let f = failures.first(where: { URL(string: $0.url)?.lastPathComponent == name || $0.url.hasSuffix(name) }) {
            row.needsAttention = true
            row.needsAttentionReason = UnreadSourceReason.failureReason(stage: f.stage, detail: f.detail)
            var actions = ["Add Folder…"]
            if let u = URL(string: f.url), u.isFileURL {
                actions.append("Read again")
                if ["pdf", "png", "jpg", "jpeg", "tif", "tiff", "heic", "gif", "bmp", "webp"].contains(u.pathExtension.lowercased()) { actions.append("Read with AI…") }
            }
            row.needsAttentionActions = actions
        } else if !failures.isEmpty {
            row.needsAttentionReason = "other failures listed: " + failures.map { URL(string: $0.url)?.lastPathComponent ?? $0.url }.joined(separator: ", ")
        }
        row.allFailures = failures.map { "\(URL(string: $0.url)?.lastPathComponent ?? $0.url): \(UnreadSourceReason.failureReason(stage: $0.stage, detail: $0.detail)) [\(($0.detail ?? "").prefix(160))]" }
        row.containerMembers = try await db.query("SELECT member_path, disposition, COALESCE(detail,'') FROM container_members ORDER BY ordinal;", [])
            .map { "\($0.string(0) ?? "?"): \($0.string(1) ?? "?") \($0.string(2) ?? "")" }
        // "Scan readings to check" — the review screen's own load (it registers the case's machine readings first).
        let record = try await r.cases.fetch(caseID: r.caseID)
        let scope: Set<UUID>
        if let record { scope = try await CaseRetrievalScopeResolver(evidence: EvidenceStore(database: db)).scope(for: record).authorizedSourceVersionIDs }
        else { scope = [] }
        let model = ScanReadingReviewModel(caseID: r.caseID, actor: "Ada", database: db, scope: { _ in scope })
        await model.load()
        row.reviewError = model.loadError
        row.reviewRows = model.rows.map { "\($0.documentName) \($0.pageLabel) \($0.methodLabel) \($0.state)" }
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
        var row = try await measure(e, timeout: e.file == "US-scan-62-pages.pdf" ? 900 : 420)
        await Self.phone(e, into: &row)
        // The remedy: the evidence language confirmed, for scans and photos in a non-Latin script (and German/Portuguese).
        let scanLike = ["images", "pdf"].contains(FormatCorpus.group(of: e)) && e.variant.range(of: "born-digital|password|cut|zero|PDF cut", options: .regularExpression) == nil
        if scanLike, e.countryCode != "US", e.countryCode != "MIX", let lang = FormatCorpus.visionLanguage[e.countryCode],
           row.keyInText.values.contains(false) {
            let langs = [lang, "en-US"]
            if let remedy = try? await measure(e, ocr: VisionOCR(recognitionLanguages: langs), timeout: 300) {
                row.remedyLanguages = langs
                row.remedyKeyInText = remedy.keyInText
                row.remedySample = remedy.textSample
            }
        }
        FormatCorpus.record(row)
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
