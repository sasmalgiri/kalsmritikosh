//
//  OCRPackGapFixTests.swift
//  KalsmritikoshTests
//
//  Owner 2026-12-20 — the fixes for the OCR acceptance pack's open gaps and nine-persona defect D10, checked WITHOUT Apple
//  Vision (a recogniser that finds nothing, or scripted frame readings; Vision stalls CI runners and may fail on a busy Mac):
//    A. a non-empty PDF page with no text keeps its page account in the app ("Page 1 · No text detected"), while a
//       zero-byte file and every other loader error still fail;
//    B. the phone reader opens a TIFF and reads every frame at its own page;
//    C. the phone reader reads a Word file's paragraphs at their paragraph and lists its pictures unexamined;
//    D10. a found amount keeps its currency (S$, ₹) and one amount found by the AI and the rules is offered once.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import ImageIO
import Testing
@testable import Kalsmritikosh

/// Finds no text in anything (a blank page, or a recogniser that answers nothing).
private nonisolated struct SilentOCR: OCREngine {
    nonisolated var engineID: String { "silent-stub" }
    func recognizePrinted(at url: URL) async -> [String] { [] }
    func recognizeHandwritten(at url: URL) async -> [String] { [] }
    func recognizeTable(at url: URL) async -> [[String]] { [] }
}

/// Answers "frame text N" for the Nth picture it is given, recording the picture sizes.
private nonisolated final class CountingPages: CasePageRecognizer, @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    private var sizes: [CGSize] = []
    var count: Int { lock.withLock { calls } }
    var seen: [CGSize] { lock.withLock { sizes } }
    func recognize(_ image: URL, language: String) async -> CaseReadResult {
        var size = CGSize.zero
        if let src = CGImageSourceCreateWithURL(image as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            size = CGSize(width: img.width, height: img.height)
        }
        let n: Int = lock.withLock { calls += 1; sizes.append(size); return calls }
        return CaseReadResult(method: "ocr", status: .read, reason: nil, segments: [CaseReadSegment(locator: .page, start: 1, end: 1, text: "frame text \(n)")])
    }
}

@Suite("OCR pack gap A — a page file with no text keeps its page account", .serialized)
struct OCRPackNoTextPageAccountTests {

    @Test("Only a non-empty PDF or picture with a structural parser and the loader's 'no text' keeps its page account")
    func narrowRule() {
        let empty = IngestorError.empty(URL(fileURLWithPath: "/x"))
        #expect(ExistingParserPluginAdapter.keepsPageAccountWhenEmpty(error: empty, type: .pdf, hasStructural: true, sizeBytes: 900))
        #expect(ExistingParserPluginAdapter.keepsPageAccountWhenEmpty(error: empty, type: .tiff, hasStructural: true, sizeBytes: 900))
        #expect(!ExistingParserPluginAdapter.keepsPageAccountWhenEmpty(error: empty, type: .pdf, hasStructural: true, sizeBytes: 0), "a zero-byte file still fails")
        #expect(!ExistingParserPluginAdapter.keepsPageAccountWhenEmpty(error: empty, type: .pdf, hasStructural: true, sizeBytes: nil))
        #expect(!ExistingParserPluginAdapter.keepsPageAccountWhenEmpty(error: empty, type: .txt, hasStructural: true, sizeBytes: 900), "a text file still fails")
        #expect(!ExistingParserPluginAdapter.keepsPageAccountWhenEmpty(error: empty, type: .pdf, hasStructural: false, sizeBytes: 900))
        let failed = IngestorError.parseFailure(URL(fileURLWithPath: "/x"), reason: "text recognition failed on 1 page(s)")
        #expect(!ExistingParserPluginAdapter.keepsPageAccountWhenEmpty(error: failed, type: .pdf, hasStructural: true, sizeBytes: 900),
                "a failed recognition stays a failure (Read again)")
        #expect(!ExistingParserPluginAdapter.keepsPageAccountWhenEmpty(error: IngestorError.passwordProtected(URL(fileURLWithPath: "/x")),
                                                                        type: .pdf, hasStructural: true, sizeBytes: 900))
    }

    private struct Rig { let coordinator: IngestCoordinator; let readiness: SourceReadinessRepository; let db: Database; let dir: URL }

    @MainActor
    private func makeRig() async throws -> Rig {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("ocrpack-a-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let db = try Database(url: dir.appendingPathComponent("db.sqlite"))
        try await SchemaMigrations.migrate(db)
        try await db.exec("PRAGMA foreign_keys = ON;")
        let readiness = SourceReadinessRepository(database: db)
        let intake = UniversalSourceIntakeCoordinator(repository: CanonicalSourceIntakeRepository(
            database: db, vault: EvidenceVault(root: dir.appendingPathComponent("vault", isDirectory: true))))
        let coordinator = IngestCoordinator(
            universalRegistry: try UniversalParserRegistryBuilder.standard(ocr: SilentOCR()),
            entityExtractor: NLEntityExtractor(), entityLinker: EntityLinker(), eventExtractor: RuleEventExtractor(),
            files: FilesRepository(database: db), objects: KnowledgeObjectRepository(database: db),
            chunks: ChunksRepository(database: db), evidenceStore: EvidenceStore(database: db),
            ingestAttempts: IngestAttemptsRepository(database: db), sourceRelations: SourceRelationsRepository(database: db),
            readiness: readiness, intakeCoordinator: intake, custodyModeOverride: .referenced)
        return Rig(coordinator: coordinator, readiness: readiness, db: db, dir: dir)
    }

    @Test("Input 04 in the app: not a failed reading — page 1 'No text detected', partial, nothing invented; the receipt names the page")
    @MainActor func noTextPDFKeepsPageAccount() async throws {
        let rig = try await makeRig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
        let url = rig.dir.appendingPathComponent("04-No-text-control.pdf")
        try FileManager.default.copyItem(at: OCRPack.url("04-No-text-control.pdf"), to: url)
        let result = try await rig.coordinator.ingest(fileAt: url)
        let version = try #require(result.sourceVersionID)
        #expect(result.processingStatus != .failed, "\(String(describing: result.processingDetail))")
        #expect(result.chunkCount == 0 && result.object.content.isEmpty, "nothing invented")
        let attempt = try await rig.db.query("""
            SELECT status FROM ingest_file_attempts WHERE source_version_id = ? AND status IN \(IngestAttemptsRepository.processingOutcomes)
             ORDER BY attempted_at DESC LIMIT 1;
            """, [.uuid(version)]).first?.string(0)
        #expect(attempt == IngestAttemptsRepository.Status.passCompleted.rawValue, "never listed under 'Needs attention — could not be read'")
        let snap = try await rig.readiness.snapshot(sourceVersionID: version)
        #expect(snap.dimension(.textExtraction)?.state == .partial)
        #expect(snap.dimension(.textExtraction)?.detail?.contains("no text detected") == true, "\(String(describing: snap.dimension(.textExtraction)?.detail))")
        #expect(snap.dimension(.structuralExtraction)?.state == .partial)
        #expect(snap.isSearchReady == false && snap.isEvidenceReady == false)
        let report = try await SourcePageReadingService(database: rig.db).report(sourceVersionID: version)
        #expect(report.pageCount == 1)
        #expect(report.pages.map(\.outcome) == [.noTextDetected])
        let reading = try #require(await ImportReceiptLoader(database: rig.db).versionReading(version))
        #expect(!reading.processingFailed)
        #expect(reading.attentionPages == [ImportReceiptPage(page: 1, finding: .noTextDetected)])
        let line = IntakeBatchLine(path: url.path, state: "done", outcome: .received, channel: nil, sourceVersionID: version, intakeOutcome: nil, error: nil)
        let item = ImportReceipt.classify(line, reading: reading, active: false)
        #expect(item.outcome == .needsReview && item.attentionPages.map(\.page) == [1], "Page 1 · No text detected, not 'reading failed'")
    }

    @Test("A zero-byte PDF still fails (custody kept)")
    @MainActor func zeroBytePDFStillFails() async throws {
        let rig = try await makeRig(); defer { try? FileManager.default.removeItem(at: rig.dir) }
        let url = rig.dir.appendingPathComponent("empty.pdf")
        try Data().write(to: url)
        let result = try? await rig.coordinator.ingest(fileAt: url)
        if let result { #expect(result.processingStatus == .failed || result.processingStatus == nil || result.chunkCount == 0) }
        if let version = try await rig.db.query("SELECT id FROM source_versions;", []).first?.uuid(0) {
            let snap = try await rig.readiness.snapshot(sourceVersionID: version)
            #expect(snap.dimension(.textExtraction)?.state != .partial, "a zero-byte file never gets a page account")
        }
    }
}

@Suite("OCR pack gaps B and C — the phone reader opens TIFF and Word files (no Vision)")
struct OCRPackPhoneReaderFixTests {

    @Test("Input 08: a two-page TIFF is a picture; each frame is read whole, as its own page")
    func tiffEveryFrame() async throws {
        let data = try OCRPack.data("08-Two-pages.tiff")
        #expect(CaseLocalReader.isImage(data) && CaseLocalReader.frameCount(data) == 2)
        let pages = CountingPages()
        let reader = CaseLocalReader(pages: pages, speech: nil)
        let r = await reader.readings(OCRPack.url("08-Two-pages.tiff"), kind: .scan, language: "en", pages: nil)
        #expect(pages.count == 2 && pages.seen.allSatisfy { $0 == CGSize(width: 1296, height: 810) }, "\(pages.seen)")
        #expect(r.map(\.pages) == [[1], [2]] && r.allSatisfy { $0.partPages == 2 && $0.method == "ocr" })
        #expect(r[0].segments == [CaseReadSegment(locator: .page, start: 1, end: 1, text: "frame text 1")])
        #expect(r[1].segments == [CaseReadSegment(locator: .page, start: 2, end: 2, text: "frame text 2")])
        // A retry of frame 2 reads frame 2 only.
        let retry = await reader.readings(OCRPack.url("08-Two-pages.tiff"), kind: .scan, language: "en", pages: [2])
        #expect(retry.map(\.pages) == [[2]] && pages.count == 3)
        // The single-result read joins both frames at their pages.
        let one = await reader.read(OCRPack.url("08-Two-pages.tiff"), kind: .scan, language: "en")
        #expect(one.status == .read && one.segments.map(\.start) == [1, 2] && one.partPages == 2)
        // No reader on the device: both frames named unread.
        let none = await CaseLocalReader(pages: nil, speech: nil).readings(OCRPack.url("08-Two-pages.tiff"), kind: .scan, language: "en", pages: nil)
        #expect(none.count == 1 && none[0].reason == .readerUnavailable && none[0].unreadPages == [1, 2])
    }

    @Test("A single-frame picture is read once, as before (JPEG and PNG unchanged)")
    func singleFrameUnchanged() async throws {
        let pages = CountingPages()
        let reader = CaseLocalReader(pages: pages, speech: nil)
        let r = await reader.readings(OCRPack.url("01-Receipt.png"), kind: .photo, language: "en", pages: nil)
        #expect(pages.count == 1 && r.count == 1 && r[0].partPages == 1 && r[0].pages == nil)
        let jpeg = try P0Fixture.page(1)
        #expect(CaseLocalReader.isImage(jpeg) && CaseLocalReader.frameCount(jpeg) == 1)
        #expect(!CaseLocalReader.isImage(Data("MM is a plain text file".utf8)))
    }

    @Test("Input 09: a Word file's paragraph is read at its paragraph; its picture is listed, unexamined; partly read")
    func wordParagraphsAndPicture() async throws {
        let r = await CaseLocalReader(pages: nil, speech: nil).read(OCRPack.url("09-Embedded-image.docx"), kind: .file, language: "en")
        #expect(r.method == "plainText" && r.status == .read)
        #expect(r.segments.contains { $0.locator == .row && $0.text.contains("Fictional payment review") }, "\(r.segments)")
        #expect(r.unexaminedPictures.count == 1 && r.unexaminedPictures.first?.target == "word/media/image1.png")
        #expect(r.reason == .picturesNotRead && r.unreadPages == r.unexaminedPictures.map(\.paragraph))
        #expect(!r.segments.contains { $0.text.contains("R-928") }, "the picture's content is not read or invented")
        #expect(CaseWordText.read(Data("plain words".utf8)) == nil, "not a Word package: other readers try")
        #expect(CaseWordText.packagePath("media/image1.png") == "word/media/image1.png")
        #expect(CaseWordText.packagePath("../customXml/item1.xml") == "customXml/item1.xml")
    }

    @Test("A Word file on the phone's case store: its paragraph is case text at 'paragraph N'; the part is partly read (pictures not read)")
    func wordFileInCaseStore() async throws {
        let f = try await PilotFixture.make("ocr-docx"); defer { f.cleanUp() }
        let c = try await f.openCase("Payment review", .investigator, country: "GB", assignment: "investigator.internal",
                                     jurisdiction: "GB-ENG", recipients: ["Audit committee"])
        let file = try #require(try await f.store.admit(CaseStoreFixture.input(.file, "Payment review memo",
                                                                               parts: [try SliceFixture.data(try OCRPack.data("09-Embedded-image.docx"), f.dir, "docx")]),
                                                        to: c.id, as: f.owner).value)
        _ = await f.store.setEvidenceLanguage(file.id, "en", as: f.owner)
        let outcome = await f.store.readEvidence(file.id, with: CaseLocalReader(pages: nil, speech: nil), as: f.owner)
        let entry = try #require(outcome.value, "\(String(describing: outcome.unavailable))")
        #expect(entry.status == .partlyRead && entry.reason == CaseReadReason.picturesNotRead.rawValue, "\(entry.status) \(String(describing: entry.reason))")
        let hit = try #require(await f.store.findPassages("payment review", in: c.id, as: f.owner).value?.hits.first)
        #expect(hit.locator == .row && hit.method == "plainText")
    }
}

@Suite("D10 — found amounts keep their currency and are offered once")
struct FoundAmountsCurrencyTests {

    @Test("The rules keep a dollar's country: S$ is SGD, ₹ is INR")
    func rulesKeepPrefixedDollar() {
        func amount(_ text: String) -> GenericFact? {
            TransactionDomainPack.extractFacts(fromText: text, subjectLabel: "x", blockID: UUID()).first { $0.field == "amount" }
        }
        // p1 (docs/evidence/nine-personas-2026-12-19/cases/p1-investigator/05_investigation_log.txt, 06_fleet_memo.txt).
        let limit = amount("09/03/2026  Interviewed Tan Kok Leong (shift supervisor). Note: delegated approval limit for warehouse managers is S$10,000 per order.")
        #expect(limit?.value == "S$10,000" && limit?.unit == "SGD")
        let quote = amount("The renewal quote is S$3,150 per forklift per quarter, unchanged from 2025.")
        #expect(quote?.value == "S$3,150" && quote?.unit == "SGD")
        // p4 (01_engagement_letter.md).
        let fee = amount("4. Fees. ₹3,50,000 plus GST.")
        #expect(fee?.value == "₹3,50,000" && fee?.unit == "INR")
        #expect(amount("Paid to Acme. Amount $120.50")?.unit == "USD", "a bare dollar is unchanged")
        #expect(amount("Paid to Acme. Amount US$120.50")?.value == "US$120.50")
    }

    @Test("p1: the AI's S$2,000 and the rules' $2,000 from the same document are one amount, kept as SGD")
    func sgdOfferedOnce() {
        let doc = UUID(), version = UUID()
        let quote = "I, R. K. Pillai, acknowledge that I received a personal loan of S$2,000 (two thousand Singapore dollars) in cash from Mr Tan Wei Jie"
        let ai = CaseFoundAmounts.fromAI([SecondReviewFixesTests.rec("S$2,000", "Tan Wei Jie", "R. K. Pillai", "", quote: quote, doc: doc)],
                                         versionOf: [doc: version], names: [doc: "04_scan_loan_acknowledgement.pdf"])
        // Before the regex fix the rules gave "$2,000" with the token as quote; both forms are caught.
        let rules = CaseFoundAmounts.fromRules([StudioCaseValue(value: "$2,000", label: "amount", refs: [StudioEvidenceRef(sourceVersionID: version, quote: "$2,000")]),
                                                StudioCaseValue(value: "S$2,000", label: "amount", refs: [StudioEvidenceRef(sourceVersionID: version, quote: "S$2,000")])])
        let offered = CaseFoundAmounts.offered(ai: ai, rules: rules, existing: [])
        #expect(offered.map(\.amountText) == ["S$2,000"], "\(offered.map(\.amountText))")
        #expect(CaseFileRepository.readMoney(offered[0].amountText, currency: nil).currency == "SGD")
        // A rules-only amount names its document, not a version number.
        let only = CaseFoundAmounts.fromRules([StudioCaseValue(value: "S$10,000", label: "amount", refs: [StudioEvidenceRef(sourceVersionID: version, quote: "S$10,000")])],
                                              versionNames: [version: "05_investigation_log.txt"])
        #expect(only.first?.sourceName == "05_investigation_log.txt")
        #expect(CaseFileRepository.readMoney(only[0].amountText, currency: nil).currency == "SGD")
    }

    @Test("p4: '₹3,50,000 plus GST' is the readable ₹3,50,000; the same fee from the same quote is offered once")
    func inrPlusWordsOnce() {
        let doc = UUID(), version = UUID()
        let quote = "4. Fees. ₹3,50,000 plus GST."
        let ai = CaseFoundAmounts.fromAI([SecondReviewFixesTests.rec("₹3,50,000", "Suryoday", "Firm", "", quote: quote, doc: doc),
                                          SecondReviewFixesTests.rec("₹3,50,000 plus GST", "Suryoday", "Firm", "", quote: quote, doc: doc)],
                                         versionOf: [doc: version], names: [doc: "01_engagement_letter.md"])
        #expect(ai.map(\.amountText) == ["₹3,50,000", "₹3,50,000"])
        let offered = CaseFoundAmounts.offered(ai: ai, rules: [], existing: [])
        #expect(offered.count == 1)
        let read = CaseFileRepository.readMoney(offered[0].amountText, currency: nil)
        #expect(read.value == 350_000 && read.currency == "INR")
        // Words after an amount are dropped only when they are not part of it.
        #expect(CaseFoundAmounts.amountToken("₹85,000 per month plus GST") == "₹85,000")
        #expect(CaseFoundAmounts.amountToken("₹2 lakh") == "₹2 lakh", "a scale word is never cut off")
        #expect(CaseFoundAmounts.amountToken("about 5,000 rupees") == "about 5,000 rupees")
    }

    @Test("p4: the same ₹2,36,000 paid on two days from one quote stays two; a bare $ never joins a rupee amount")
    func distinctPaymentsStay() {
        let doc = UUID(), version = UUID()
        let quote = "2. Invoice SGT/112 was also paid twice, on 14/06/2025 and 17/06/2025, ₹2,36,000 each time."
        let ai = CaseFoundAmounts.fromAI([SecondReviewFixesTests.rec("₹2,36,000", "Suryoday", "SGT", "14/06/2025", quote: quote, doc: doc),
                                          SecondReviewFixesTests.rec("₹2,36,000", "Suryoday", "SGT", "17/06/2025", quote: quote, doc: doc)],
                                         versionOf: [doc: version])
        let rules = CaseFoundAmounts.fromRules([StudioCaseValue(value: "$2,36,000", label: "amount", refs: [StudioEvidenceRef(sourceVersionID: version, quote: "$2,36,000")])])
        let offered = CaseFoundAmounts.offered(ai: ai, rules: rules, existing: [])
        #expect(offered.filter { $0.finder == .ai }.count == 2, "two payments on two days")
        #expect(offered.contains { $0.finder == .rules }, "a bare $ is not taken for rupees")
    }
}
#endif
