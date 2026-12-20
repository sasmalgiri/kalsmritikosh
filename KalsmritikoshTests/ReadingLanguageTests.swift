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

import Foundation
import Testing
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
