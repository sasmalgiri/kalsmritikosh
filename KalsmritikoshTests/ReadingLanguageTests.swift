//
//  ReadingLanguageTests.swift
//  KalsmritikoshTests
//
//  Format coverage D2 (owner 2026-12-21, "fix all") — scans and photos in Hindi, Arabic, Japanese and Chinese were read as
//  English. These tests hold: the case's country gives its reading languages (CLDR likely subtags), they come first in
//  Vision's list, a reading that looks read in the wrong language is recognised as such (script and symbols, weak score),
//  and on the corpus pictures (a) the case language reads the native words (also through "Add documents…" for a case whose
//  country is India) and (b) an English-only reading is found wrong (text areas left uncovered, too few characters), read
//  again in the other scripts Vision reads, and the languages kept are recorded; Latin pages are left alone.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
import CoreGraphics
import ImageIO
@testable import Kalsmritikosh

@Suite("D2 — reading languages: the case's country, the wrong-language check, the re-read")
struct ReadingLanguageTests {

    @Test("A country gives its written language; no country gives none")
    func countryLanguages() {
        #expect(ReadingLanguages.forCountry("IN").first.map(ReadingLanguages.base) == "hi")
        #expect(ReadingLanguages.forCountry("JP").first.map(ReadingLanguages.base) == "ja")
        #expect(ReadingLanguages.forCountry("SA").first.map(ReadingLanguages.base) == "ar")
        #expect(ReadingLanguages.forCountry("CN").first.map(ReadingLanguages.base) == "zh")
        #expect(ReadingLanguages.forCountry("DE").first.map(ReadingLanguages.base) == "de")
        #expect(ReadingLanguages.forCountry(CaseCountry.international).isEmpty)
        #expect(ReadingLanguages.forCountry(CaseCountry.unspecified).isEmpty)
        #expect(ReadingLanguages.forCountry(nil).isEmpty)
    }

    @Test("Vision codes: script for Chinese, the country's region otherwise")
    func visionCodes() {
        let supported: Set<String> = ["en-US", "hi-IN", "ja-JP", "zh-Hans", "zh-Hant", "ar-SA", "ars-SA", "de-DE", "pt-BR"]
        let code = { (c: String) in ReadingLanguages.forCountry(c).first.flatMap { ReadingLanguages.visionCode($0, supported: supported) } }
        #expect(code("IN") == "hi-IN")
        #expect(code("JP") == "ja-JP")
        #expect(code("CN") == "zh-Hans")
        #expect(code("TW") == "zh-Hant")
        #expect(code("SA") == "ar-SA")
        #expect(code("BR") == "pt-BR")
        #expect(ReadingLanguages.visionCode("ko", supported: supported) == nil)
        #expect(ReadingLanguages.speechLocaleIdentifier("hi-Deva-IN") == "hi-IN")
        #expect(ReadingLanguages.speechLocaleIdentifier("zh-Hans-CN") == "zh-CN")
    }

    @Test("The case's languages come first; without them the order is unchanged")
    func orderWithCaseLanguages() {
        let supported: Set<String> = ["en-US", "hi-IN", "ja-JP", "de-DE"]
        #expect(VisionOCR.languages(system: ["en-IN"], confirmed: [], supported: supported) == ["en-US"])
        #expect(VisionOCR.languages(system: ["en-IN", "de-DE"], confirmed: [], supported: supported, caseLanguages: ["hi-Deva-IN"])
                == ["hi-IN", "en-US", "de-DE"])
        #expect(VisionOCR.languages(system: [], confirmed: ["ja"], supported: supported, caseLanguages: ["ja-Jpan-JP"]) == ["ja-JP", "en-US"])
    }

    @Test("Wrong-language check: another script, symbols, a weak score; a good reading passes")
    func wrongLanguageCheck() {
        #expect(ReadingLanguages.looksWrong(lines: ["Payment receipt IN-4417", "Sunita Sharma", "Amount 12,500"], confidence: 0.9, languages: ["en-US"]) == false)
        #expect(ReadingLanguages.looksWrong(lines: ["IN-4417", "упан", "#*#"], confidence: 0.9, languages: ["en-US"]))
        #expect(ReadingLanguages.looksWrong(lines: ["IN-4417", "भुगतान", "सुनीता"], confidence: 0.9, languages: ["hi-IN", "en-US"]) == false)
        #expect(ReadingLanguages.looksWrong(lines: ["Invoice", "Total"], confidence: 0.3, languages: ["en-US"]))
        #expect(ReadingLanguages.looksWrong(lines: ["Invoice", "Total"], confidence: nil, languages: ["en-US"]) == false)
        #expect(ReadingLanguages.looksWrong(lines: [], confidence: 0.1, languages: ["en-US"]) == false)
        #expect(ReadingLanguages.scriptLanguage(of: "भुगतान रसीद") == "hi")
        #expect(ReadingLanguages.scriptLanguage(of: "ご請求書") == "ja")
        #expect(ReadingLanguages.scriptLanguage(of: "付款凭证") == "zh-Hans")
        #expect(ReadingLanguages.scriptLanguage(of: "إيصال دفع") == "ar")
        #expect(ReadingLanguages.scriptLanguage(of: "Payment") == nil)
    }

    @Test("The language report becomes block attributes; nothing read records nothing")
    func reportAttributes() {
        let r = OCRLanguageReport()
        #expect(r.attributes.isEmpty)
        r.note(languages: ["en-US"], retried: true, suspect: false)
        r.note(languages: ["auto"], retried: false, suspect: true)
        let a = r.attributes
        #expect(a[OCRLanguageReport.retriedKey] != nil)
        #expect(a[OCRLanguageReport.suspectKey] != nil)
        #expect(r.languages == ["en-US", "auto"])
    }

    // MARK: Vision on the corpus pictures

    static let pictures: [(file: String, country: String, keys: [String])] = [
        ("IN-page.png", "IN", ["IN-4417", "भुगतान", "सुनीता"]),
        ("JP-page.webp", "JP", ["JP-6613", "請求書", "佐藤花子"]),
        ("CN-page.gif", "CN", ["CN-8834", "付款凭证", "李娜"]),
        ("SA-page.png", "SA", ["SA-9241", "إيصال دفع", "العتيبي"]),
        ("JP-photo-rotated-lowcontrast.jpg", "JP", ["JP-6613", "請求書", "佐藤花子"]),
    ]

    static func read(_ file: String, ocr: VisionOCR, caseLanguages: [String]) async -> (text: String, report: OCRLanguageReport) {
        let report = OCRLanguageReport()
        let url = FormatCorpus.folder.appendingPathComponent(file)
        let reading = await ReadingLanguages.reading(in: caseLanguages) {
            await OCRLanguageReport.collecting(report) { await ocr.recognizeRegion(at: url) }
        }
        return (reading.lines.map(\.text).joined(separator: "\n"), report)
    }

    @Test("(a) Read in the case's country language, the native words are read", .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func caseLanguageReads() async {
        for p in Self.pictures {
            let (text, report) = await Self.read(p.file, ocr: VisionOCR(), caseLanguages: ReadingLanguages.forCountry(p.country))
            let found = p.keys.filter { FormatCorpus.contains(text, $0) }
            print("D2-CASE \(p.file) languages=\(report.languages) retried=\(report.retried) suspect=\(report.suspect) found=\(found.count)/\(p.keys.count) text=\(text.prefix(160).replacingOccurrences(of: "\n", with: " ⏎ "))")
            #expect(found.count == p.keys.count, "\(p.file): \(found) of \(p.keys)")
            #expect(report.languages.first.map(ReadingLanguages.base) == ReadingLanguages.forCountry(p.country).first.map(ReadingLanguages.base) || report.languages == ["auto"])
        }
    }

    @Test("(b) Read in English only, the reading is found wrong and read again", .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func englishOnlyIsCaught() async {
        for p in Self.pictures {
            let (text, report) = await Self.read(p.file, ocr: VisionOCR(recognitionLanguages: ["en-US"]), caseLanguages: [])
            let found = p.keys.filter { FormatCorpus.contains(text, $0) }
            print("D2-EN \(p.file) languages=\(report.languages) retried=\(report.retried) suspect=\(report.suspect) found=\(found.count)/\(p.keys.count) text=\(text.prefix(160).replacingOccurrences(of: "\n", with: " ⏎ "))")
            #expect(report.retried, "\(p.file): an English-only reading of a non-Latin page must be read again")
            #expect(found.count == p.keys.count, "\(p.file): the re-read kept \(found) of \(p.keys)")
            #expect(report.languages.first.map(ReadingLanguages.base) != "en", "\(p.file): the languages kept are recorded")
        }
        // A Latin page read in its own language is neither re-read nor suspect.
        for (file, langs) in [("DE-photo-rotated-lowcontrast.jpg", ["de-DE", "en-US"]), ("US-photo-rotated-lowcontrast.jpg", ["en-US"]),
                              ("BR-photo-rotated-lowcontrast.jpg", ["pt-BR", "en-US"])] {
            let (_, r) = await Self.read(file, ocr: VisionOCR(recognitionLanguages: langs), caseLanguages: [])
            print("D2-LATIN \(file) languages=\(r.languages) retried=\(r.retried) suspect=\(r.suspect)")
            #expect(!r.retried && !r.suspect, "\(file): a Latin page read in its language is left alone")
        }
    }

    // MARK: The Hindi scan PDF in a case with no country (2026-12-21)

    @Test("A turned reading's line boxes are measured on the upright page")
    func uprightBoxes() {
        // Measured on the corpus Hindi scan: one line read upright and read turned right.
        let upright = CGRect(x: 0.07201645, y: 0.70058140, width: 0.82304529, height: 0.02625946)
        let turned = CGRect(x: 0.70203486, y: 0.10677620, width: 0.02616284, height: 0.81930183)
        let back = VisionOCR.uprightBox(turned, readAt: .right)
        #expect(abs(back.minX - upright.minX) < 0.01 && abs(back.minY - upright.minY) < 0.01)
        #expect(abs(back.width - upright.width) < 0.01 && abs(back.height - upright.height) < 0.01)
        // Turned left is turned right and then upside down; upright stays as it is.
        let box = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.05)
        let down = VisionOCR.uprightBox(box, readAt: .down)
        let twice = VisionOCR.uprightBox(down, readAt: .down)
        #expect(abs(twice.minX - box.minX) < 1e-9 && abs(twice.minY - box.minY) < 1e-9)
        let viaRight = VisionOCR.uprightBox(VisionOCR.uprightBox(box, readAt: .down), readAt: .right)
        let left = VisionOCR.uprightBox(box, readAt: .left)
        #expect(abs(viaRight.minX - left.minX) < 1e-9 && abs(viaRight.minY - left.minY) < 1e-9)
        #expect(VisionOCR.uprightBox(box, readAt: .up).equalTo(box))
    }

    @Test("A reading taken from the content cache says the languages it was really read in")
    func cachedReadingLanguages() {
        let lines = [OCRLine(text: "भुगतान", confidence: 0.9, boundingBox: .zero)]
        let note = VisionOCR.LanguageNote(languages: ["hi-IN", "en-US"], retried: true, suspect: false)
        let payload = VisionOCR.encodeLines(lines, note: note)
        #expect(VisionOCR.decodeLines(payload) == lines)
        let ocr = VisionOCR(recognitionLanguages: ["en-US"])
        let cached = ocr.cachedNote(lines.map(\.text), payload: payload)
        #expect(cached.languages == ["hi-IN", "en-US"])
        #expect(cached.retried)
        #expect(!cached.suspect)
        // An entry cached before the note was kept: the pinned languages, and the check run again (Devanagari read
        // "in English" looks wrong).
        let old = ocr.cachedNote(lines.map(\.text), payload: VisionOCR.encodeLines(lines))
        #expect(old.languages == ["en-US"])
        #expect(old.suspect)
    }

    @Test("The Hindi scan PDF with no case language: the page reading is re-read in Hindi and says so",
          .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func hindiScanPDFNoCountry() async throws {
        let data = try Data(contentsOf: FormatCorpus.folder.appendingPathComponent("IN-scan.pdf"))
        let doc = try await ReadingLanguages.reading(in: []) {
            try await PDFStructuralParser(ocr: VisionOCR(recognitionLanguages: ["en-US"])).parse(
                data: data, filename: "IN-scan.pdf", type: .pdf, logicalSourceID: UUID(), sourceVersionID: UUID())
        }
        let ocrBlocks = doc.blocks.filter { $0.extractionMethod == .ocr }
        let text = ocrBlocks.map(\.rawText).joined(separator: "\n")
        let block = try #require(ocrBlocks.first { $0.attributes[OCRLanguageReport.languagesKey] != nil })
        var languages: [String] = []
        if case .array(let items)? = block.attributes[OCRLanguageReport.languagesKey]?.value {
            for case .string(let l) in items { languages.append(l) }
        }
        print("HINDI-PDF languages=\(languages) retried=\(block.attributes[OCRLanguageReport.retriedKey] != nil) text=\(text.prefix(200).replacingOccurrences(of: "\n", with: " ⏎ "))")
        #expect(["IN-4417", "भुगतान", "सुनीता"].allSatisfy { FormatCorpus.contains(text, $0) }, "the page's own reading holds the Hindi lines")
        #expect(languages.first.map(ReadingLanguages.base) == "hi", "the languages of the reading kept: \(languages)")
        #expect(block.attributes[OCRLanguageReport.retriedKey] != nil, "the re-read is recorded, so the review row warns")
    }
}

/// D2 (a) through "Add documents…": a case whose country is India reads its scanned PDF in Hindi, and the page's blocks
/// record the languages it was read in.
@MainActor
@Suite("D2 — Add documents reads a case's scans in its country's language", .serialized)
struct CaseReadingLanguageIntakeTests {
    @Test("An Indian case's Hindi scan is read in Hindi through Add documents", .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func indianScan() async throws {
        let r = try await FormatCorpusTests.rig()
        defer { try? FileManager.default.removeItem(at: r.dir) }
        var proposal = CaseContextTests.contextA
        proposal.country = "IN"
        _ = try await CaseContextService(database: r.db).confirmLegacy(caseID: r.caseID, proposal: proposal, actor: "Ada")
        #expect(await CaseDocumentAdder.readingLanguages(database: r.db, caseID: r.caseID).first.map(ReadingLanguages.base) == "hi")
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        let url = input.appendingPathComponent("IN-scan.pdf")
        try FileManager.default.copyItem(at: FormatCorpus.folder.appendingPathComponent("IN-scan.pdf"), to: url)
        let coordinator = r.coordinator
        _ = try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        let text = try await FormatCorpusTests.ledgerText(r.db)
        for key in ["IN-4417", "भुगतान", "सुनीता"] { #expect(FormatCorpus.contains(text, key), "\(key) read") }
        let langs = try await r.db.query("""
            SELECT json_extract(attributes, '$.ocrLanguages') FROM evidence_blocks WHERE extraction_method = 'ocr' AND superseded_by_run IS NULL LIMIT 1;
            """, []).first?.string(0) ?? ""
        #expect(langs.contains("hi-IN"), "the page records it was read in Hindi: \(langs)")
    }
}

/// D2 (c): the scan review row says "Possibly read in the wrong language" and "Read again in …" reads the page again in
/// that language, as a new draft of the same page.
@MainActor
@Suite("D2 — the review row: possibly wrong language, Read again in …", .serialized)
struct ScanReadingLanguageReviewTests {
    @Test("A Japanese page read without a case language is flagged; Read again in Japanese gives a Japanese draft of the same page",
          .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func readAgainInLanguage() async throws {
        let r = try await FormatCorpusTests.rig()
        defer { try? FileManager.default.removeItem(at: r.dir) }
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        let url = input.appendingPathComponent("JP-photo-rotated-lowcontrast.jpg")
        try FileManager.default.copyItem(at: FormatCorpus.folder.appendingPathComponent("JP-photo-rotated-lowcontrast.jpg"), to: url)
        let coordinator = r.coordinator
        // An English-only reader stands for a Mac whose languages are English and a case with no country.
        _ = try await ReadingLanguages.reading(in: []) {
            try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
                let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
                return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
            }
        }
        let record = try #require(try await r.cases.fetch(caseID: r.caseID))
        let scope = try await CaseRetrievalScopeResolver(evidence: EvidenceStore(database: r.db)).scope(for: record).authorizedSourceVersionIDs
        let calls = LockedCount()
        let model = ScanReadingReviewModel(caseID: r.caseID, actor: "Ada", database: r.db, scope: { _ in scope },
                                           caseLanguages: { _ in [] },
                                           readAgain: { version, language in
            calls.add()
            do {
                try await ReadingLanguages.reading(in: [language]) {
                    _ = try await coordinator.ensureUpgrade(sourceVersionID: version, goal: .evidenceReady, execution: .foreground)
                    _ = try await coordinator.reprocess(sourceVersionID: version, force: true)
                }
                return nil
            } catch { return "\(error)" }
        })
        await model.load()
        let row = try #require(model.rows.first)
        print("D2-ROW note=\(String(describing: row.languageNote)) text=\(row.revision?.text.prefix(80) ?? "")")
        #expect(row.languageNote != nil, "the languages the page was read in are recorded")
        #expect(row.possiblyWrongLanguage, "the review row says the reading may be in the wrong language")
        let offered = model.readAgainLanguages(row)
        #expect(offered.first == "ja", "the script of the text suggests Japanese first: \(offered)")
        await model.select(row.id)
        await model.readAgain(in: "ja")
        #expect(calls.value == 1)
        #expect(model.error == nil, "\(model.error ?? "")")
        let again = try #require(model.rows.first { $0.id == row.id }, "the same page, a new draft")
        print("D2-AGAIN note=\(String(describing: again.languageNote)) text=\(again.revision?.text.prefix(80) ?? "")")
        #expect(again.languageNote?.languages.first == "ja-JP")
        for key in ["JP-6613", "請求書", "佐藤花子"] { #expect(FormatCorpus.contains(again.revision?.text ?? "", key), "\(key)") }
        #expect(model.notice != nil)
    }
}

nonisolated final class LockedCount: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func add() { lock.lock(); n += 1; lock.unlock() }
    var value: Int { lock.lock(); defer { lock.unlock() }; return n }
}
#endif
