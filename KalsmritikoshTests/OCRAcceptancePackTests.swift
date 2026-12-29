//
//  OCRAcceptancePackTests.swift
//  KalsmritikoshTests
//
//  Owner 2026-12-20 — the OCR acceptance pack (docs/owner-instructions-2026-12-20/ocr-tests, inputs 01–10, §5 of
//  Kalsmritikosh_OCR_and_Astra.md) run through the REAL Mac reading path: the structural parser of each type and its
//  content loader, both over Apple Vision (VisionOCR, the engine the ingest registry uses), on the owner's own files
//  (copied byte-for-byte into Fixtures/OCRAcceptance, SHA-256 checked). The phone reader (KalsmritikoshViewer
//  CaseLocalReader with VisionPageRecognizer, compiled into this target) is run on the same files in this Mac host —
//  iPhone reader code, not a device. The AI rescue plan for the 61-page scan is a plan only (no provider, no network).
//
//  Each test records one result row (native text, recognised text, locators, outcome per page, reason for missing
//  text, retry result, word match against the Tesseract control) as JSON (<platform>-<input>.json in build/ocr-acceptance-pack
//  when the host may write there, else in its temporary folder) and prints it on a line starting "OCRPACK ".
//  Tests that need Vision are gated on OCRPack.visionReady (TextRecognitionProbe plus one longer wait; Vision stalls
//  hosted CI runners, so these skip there).
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import CryptoKit
import ImageIO
import PDFKit
import Testing
@testable import Kalsmritikosh

/// One result row of the pack (the Device-results.csv columns plus the checks behind the verdict).
nonisolated struct OCRPackRow: Codable, Sendable {
    var platform: String
    var file: String
    var outcome: String = "NOT RUN"
    var nativeText: String = ""
    var ocrText: String = ""
    var locators: String = ""
    var pageOutcomes: String = ""
    var reason: String = ""
    var retry: String = ""
    var wordMatch: String = ""
    var checks: [String] = []
    var notes: String = ""
}

/// The pack's files, the Tesseract control text (diagnostic only — never an input) and the row recorder.
nonisolated enum OCRPack {
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/OCRAcceptance", isDirectory: true)

    static func url(_ name: String) -> URL { folder.appendingPathComponent(name) }

    /// A compiled-model cache an earlier run marked broken is removed BEFORE this process recognises anything (the probe
    /// is the first recognition), then the machine is asked whether text recognition answers.
    static let visionReady: Bool = {
        let rebuilt = VisionPerform.rebuildCompiledModelCacheIfMarked()
        var works = TextRecognitionProbe.works
        // The shared probe allows 20 s; on this Mac the first recognition in a process compiles Vision's models into the
        // host's cache (no prebuilt E5 bundle for this chip in TextRecognition.framework), which can take longer while
        // other test hosts run. One longer wait before giving up.
        if !works, let ctx = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
           let image = ctx.makeImage() {
            works = PDFRedactionService.recognizedTermRects(in: image, terms: ["x"], caseSensitive: false, deadline: 120) != nil
        }
        print("OCRPACK-VISION rebuiltCache=\(rebuilt) works=\(works)")
        return works
    }()
    static func data(_ name: String) throws -> Data { try Data(contentsOf: url(name)) }

    static let receipt731 = "SYNTHETIC TEST / PAYMENT RECORD\nReceipt R-731\nPayment date 12 March 2026\nAmount INR 12450.00\nFictional data for reader testing only"
    static let receipt928 = "SYNTHETIC TEST / PAYMENT RECORD\nReceipt R-928\nPayment date 13 March 2026\nAmount INR 9876.00\nFictional data for reader testing only"
    static func register(_ n: Int) -> String { "SYNTHETIC ARCHIVE\nRegister entry \(81000 + n)" }

    /// Lower-cased words, outer punctuation trimmed; "/" alone is not a word.
    static func words(_ s: String) -> [String] {
        s.lowercased().components(separatedBy: .whitespacesAndNewlines)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "/,:;|")) }
            .filter { !$0.isEmpty }
    }

    /// "n/m words" of the control found in `actual`, with the missing words named.
    static func match(expected: String, actual: String) -> String {
        let have = Set(words(actual))
        let want = words(expected)
        let missing = want.filter { !have.contains($0) }
        return "\(want.count - missing.count)/\(want.count) words" + (missing.isEmpty ? "" : " (missing: \(missing.joined(separator: " ")))")
    }

    static func contains(_ text: String, _ needle: String) -> Bool {
        PDFPageInspector.comparable(text).contains(PDFPageInspector.comparable(needle))
    }

    /// Where the rows are written: the repository's build/ folder when the host can write it (as the agent evaluations
    /// do), else the host's temporary folder.
    static let outputFolder: URL = {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        for c in [repo.appendingPathComponent("build/ocr-acceptance-pack", isDirectory: true),
                  FileManager.default.temporaryDirectory.appendingPathComponent("OCRAcceptancePack", isDirectory: true)] {
            do {
                try FileManager.default.createDirectory(at: c, withIntermediateDirectories: true)
                try Data("ok".utf8).write(to: c.appendingPathComponent(".probe"))
                print("OCRPACK-FOLDER \(c.path)")
                return c
            } catch { continue }
        }
        return FileManager.default.temporaryDirectory
    }()

    static func record(_ row: OCRPackRow) {
        let dir = outputFolder
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let json = try? encoder.encode(row) else { return }
        try? json.write(to: dir.appendingPathComponent("\(row.platform)-\(row.file).json"))
        encoder.outputFormatting = [.sortedKeys]
        if let line = try? encoder.encode(row) { print("OCRPACK " + String(decoding: line, as: UTF8.self)) }
    }

    /// PASS when every check holds, FAIL when none does, else PARTIAL. Each check is also an expectation.
    /// `knownGap` names a defect outside this pack's fix scope: the unmet checks are recorded as a known issue (the test
    /// fails again, telling you to remove the mark, once the gap is closed).
    static func verdict(_ checks: [(String, Bool)], into row: inout OCRPackRow, knownGap: String? = nil,
                        sourceLocation: SourceLocation = #_sourceLocation) {
        for (name, ok) in checks {
            row.checks.append((ok ? "ok: " : "NOT MET: ") + name)
        }
        let comment = Comment(rawValue: "\(row.platform) \(row.file): " + checks.filter { !$0.1 }.map(\.0).joined(separator: "; "))
        if let knownGap {
            let allMet = !checks.contains { !$0.1 }
            withKnownIssue(Comment(rawValue: knownGap)) {
                #expect(allMet, comment, sourceLocation: sourceLocation)
            }
        } else {
            for (name, ok) in checks {
                #expect(ok, Comment(rawValue: "\(row.platform) \(row.file): \(name)"), sourceLocation: sourceLocation)
            }
        }
        _ = comment
        let met = checks.filter(\.1).count
        row.outcome = met == checks.count ? "PASS" : (met == 0 ? "FAIL" : "PARTIAL")
    }

    // MARK: Mac structural document summaries

    static func outcomes(_ doc: ParsedDocument) -> [PageOutcomeRecord] { PageOutcomeLedger.records(fromMetadata: doc.metadata) }

    static func outcomeText(_ records: [PageOutcomeRecord], only: Set<Int>? = nil) -> String {
        let shown = records.filter { only?.contains($0.page) ?? true }
        var text = shown.map { r in
            "p\(r.page) \(r.outcome.rawValue)" + (r.methods.isEmpty ? "" : " [\(r.methods.joined(separator: "+"))]") + (r.detail.map { " (\($0))" } ?? "")
        }.joined(separator: "; ")
        if let only, records.count > shown.count {
            let tally = Dictionary(grouping: records, by: \.outcome.rawValue).map { "\($0.key) ×\($0.value.count)" }.sorted().joined(separator: ", ")
            text += " … all \(records.count) pages: \(tally)"
            _ = only
        }
        return text
    }

    static func text(_ doc: ParsedDocument, method: ExtractionMethod, pages: Set<Int>? = nil) -> String {
        let blocks = doc.blocks.filter { $0.extractionMethod == method && !$0.rawText.isEmpty && $0.kind != .table && $0.kind != .tableRow }
        let grouped = Dictionary(grouping: blocks) { $0.locator.page ?? 0 }
        return grouped.keys.sorted().filter { pages?.contains($0) ?? true }.map { page in
            let body = grouped[page]!.map { $0.rawText.replacingOccurrences(of: "\n", with: " / ") }.joined(separator: " / ")
            return page == 0 ? body : "p\(page): \(body)"
        }.joined(separator: " | ")
    }

    static func locators(_ doc: ParsedDocument, pages: Set<Int>? = nil) -> String {
        let blocks = doc.blocks.filter { !$0.rawText.isEmpty || $0.kind == .image }
        let grouped = Dictionary(grouping: blocks) { $0.locator.page ?? 0 }
        return grouped.keys.sorted().filter { pages?.contains($0) ?? true }.map { page in
            let parts = Dictionary(grouping: grouped[page]!) { "\($0.kind.rawValue)/\($0.extractionMethod.rawValue)" }
            let described = parts.keys.sorted().map { key -> String in
                let list = parts[key]!
                let boxed = list.filter { $0.locator.boundingBox != nil }.count
                let lines = list.compactMap { $0.locator.line ?? $0.locator.paragraphIndex }
                let span = lines.isEmpty ? "" : " #\(lines.min()!)–\(lines.max()!)"
                return "\(key) ×\(list.count)\(span)" + (boxed > 0 ? " (\(boxed) with page box)" : "")
            }.joined(separator: ", ")
            return (page == 0 ? "whole image: " : "page \(page): ") + described
        }.joined(separator: "; ")
    }

    static func reasons(_ doc: ParsedDocument) -> String {
        doc.warnings.map { "\($0.code): \($0.message)" }.joined(separator: " ")
    }

    static func parsePDF(_ data: Data, name: String) async throws -> ParsedDocument {
        try await PDFStructuralParser(ocr: VisionOCR()).parse(data: data, filename: name, type: .pdf,
                                                            logicalSourceID: UUID(), sourceVersionID: UUID())
    }

    static func parseImage(_ data: Data, name: String, type: SourceType, forceRead: Bool = false) async throws -> ParsedDocument {
        try await ImageStructuralParser(ocr: VisionOCR(), forceRead: forceRead).parse(
            data: data, filename: name, type: type, logicalSourceID: UUID(), sourceVersionID: UUID())
    }

    /// The page account the AI page-reading plan works from, built from the recorded outcomes.
    static func report(_ doc: ParsedDocument, name: String) -> SourceReadingReport {
        let records = outcomes(doc)
        let pages = records.map { r -> PageReadingStatus in
            let state: PageReadingState
            switch r.outcome {
            case .nativeText, .emptyPage: state = r.outcome == .emptyPage ? .noTextFound : .read
            case .nativeAndRecognized, .recognized: state = .recognizedUncertain
            case .garbledUnresolved: state = .garbledText
            default: state = .noTextFound
            }
            let count = doc.blocks.filter { $0.locator.page == r.page && !$0.rawText.isEmpty }.count
            return PageReadingStatus(page: r.page, state: state, blockCount: count, lowestConfidence: nil, outcome: r.outcome)
        }
        return SourceReadingReport(sourceVersionID: doc.sourceVersionID, filename: name, pageCount: records.count,
                                   pages: pages, limit: nil, structuralState: nil)
    }

    // MARK: Phone reader summaries

    static func phoneText(_ results: [CaseReadResult]) -> (native: String, ocr: String) {
        func join(_ r: [CaseReadResult]) -> String {
            r.flatMap { res in res.segments.map { ($0.locator == .page ? "p\(Int($0.start)): " : "") + $0.text } }.joined(separator: " / ")
        }
        return (join(results.filter { $0.method != "ocr" }), join(results.filter { $0.method == "ocr" }))
    }

    static func phoneOutcomes(_ results: [CaseReadResult]) -> String {
        results.map { r in
            "\(r.method) \(r.status.rawValue)" + (r.reason.map { " (\($0.rawValue))" } ?? "")
                + (r.pages.map { " pages \($0.map(String.init).joined(separator: ","))" } ?? "")
                + (r.unreadPages.isEmpty ? "" : " unread \(AIPageReadingPlan.rangeText(r.unreadPages))")
                + (r.partPages.map { " of \($0)" } ?? "")
                + (r.needsReview ? " needs review" : "")
        }.joined(separator: "; ")
    }
}

@Suite("Owner OCR acceptance pack 2026-12-20 — Mac reader", .serialized)
struct OCRAcceptancePackTests {
    @Test("The pack's inputs are the owner's files, unchanged (SHA-256)")
    func inputsUnchanged() throws {
        let sums = try String(contentsOf: OCRPack.url("SHA256SUMS.txt"), encoding: .utf8)
        var checked = 0
        for line in sums.split(separator: "\n") {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            guard parts.count == 2 else { continue }
            let name = (String(parts[1]) as NSString).lastPathComponent
            let digest = SHA256.hash(data: try OCRPack.data(name)).map { String(format: "%02x", $0) }.joined()
            #expect(digest == String(parts[0]), "\(name) differs from the owner's file")
            checked += 1
        }
        #expect(checked == 10)
    }

    // MARK: 01 · 02 — the same receipt as a picture and as a scanned PDF

    @Test(.enabled(if: OCRPack.visionReady, "text recognition does not answer on this machine"))
    func mac01ReceiptPNG() async throws {
        let name = "01-Receipt.png"
        let doc = try await OCRPack.parseImage(try OCRPack.data(name), name: name, type: .png)
        let ko = try await ImageLoader(ocr: VisionOCR()).ingest(fileAt: OCRPack.url(name), type: .png)
        var row = OCRPackRow(platform: "Mac", file: name)
        let ocr = OCRPack.text(doc, method: .ocr)
        row.ocrText = ocr
        row.nativeText = "(a picture has no text layer)"
        row.locators = OCRPack.locators(doc)
        row.pageOutcomes = OCRPack.outcomeText(OCRPack.outcomes(doc)) + " · status \(doc.extractionStatus.rawValue)"
        row.reason = OCRPack.reasons(doc)
        row.wordMatch = "structural: " + OCRPack.match(expected: OCRPack.receipt731, actual: ocr)
            + " · loader: " + OCRPack.match(expected: OCRPack.receipt731, actual: ko.content)
        OCRPack.verdict([
            ("R-731 read", OCRPack.contains(ocr, "R-731")),
            ("12 March 2026 read", OCRPack.contains(ocr, "12 March 2026")),
            ("INR 12450.00 read", OCRPack.contains(ocr, "12450.00")),
            ("outcome recognised", OCRPack.outcomes(doc).map(\.outcome) == [.recognized]),
            ("loader text holds the amount", OCRPack.contains(ko.content, "12450.00"))
        ], into: &row)
        OCRPack.record(row)
    }

    @Test(.enabled(if: OCRPack.visionReady, "text recognition does not answer on this machine"))
    func mac02ReceiptScanPDF() async throws {
        let name = "02-Same-receipt-scan.pdf"
        let doc = try await OCRPack.parsePDF(try OCRPack.data(name), name: name)
        let ko = try await PDFLoader(ocr: VisionOCR()).ingest(fileAt: OCRPack.url(name), type: .pdf)
        var row = OCRPackRow(platform: "Mac", file: name)
        let ocr = OCRPack.text(doc, method: .ocr)
        row.nativeText = OCRPack.text(doc, method: .native).isEmpty ? "(none — image-only page)" : OCRPack.text(doc, method: .native)
        row.ocrText = ocr
        row.locators = OCRPack.locators(doc)
        row.pageOutcomes = OCRPack.outcomeText(OCRPack.outcomes(doc)) + " · status \(doc.extractionStatus.rawValue)"
        row.reason = OCRPack.reasons(doc)
        row.wordMatch = "structural: " + OCRPack.match(expected: OCRPack.receipt731, actual: ocr)
            + " · loader: " + OCRPack.match(expected: OCRPack.receipt731, actual: ko.content)
        OCRPack.verdict([
            ("R-731 read on page 1", doc.blocks.contains { $0.locator.page == 1 && OCRPack.contains($0.rawText, "R-731") }),
            ("12 March 2026 read", OCRPack.contains(ocr, "12 March 2026")),
            ("INR 12450.00 read", OCRPack.contains(ocr, "12450.00")),
            ("page 1 recognised", OCRPack.outcomes(doc).map(\.outcome) == [.recognized]),
            ("loader text holds the amount", OCRPack.contains(ko.content, "12450.00"))
        ], into: &row)
        row.notes = "Same receipt as 01 — a copy of the same evidence, not independent corroboration."
        OCRPack.record(row)
    }

    // MARK: 03 — native heading over a scanned body

    @Test(.enabled(if: OCRPack.visionReady, "text recognition does not answer on this machine"))
    func mac03HeadingAndScan() async throws {
        let name = "03-Header-and-scan.pdf"
        let doc = try await OCRPack.parsePDF(try OCRPack.data(name), name: name)
        let ko = try await PDFLoader(ocr: VisionOCR()).ingest(fileAt: OCRPack.url(name), type: .pdf)
        var row = OCRPackRow(platform: "Mac", file: name)
        let native = OCRPack.text(doc, method: .native), ocr = OCRPack.text(doc, method: .ocr)
        row.nativeText = native
        row.ocrText = ocr
        row.locators = OCRPack.locators(doc)
        let records = OCRPack.outcomes(doc)
        row.pageOutcomes = OCRPack.outcomeText(records) + " · status \(doc.extractionStatus.rawValue)"
        row.reason = OCRPack.reasons(doc)
        row.wordMatch = "native: " + OCRPack.match(expected: "Exhibit A", actual: native)
            + " · structural OCR: " + OCRPack.match(expected: OCRPack.receipt731, actual: ocr)
            + " · loader: " + OCRPack.match(expected: "Exhibit A\n" + OCRPack.receipt731, actual: ko.content)
        let amountBlocks = doc.blocks.filter { OCRPack.contains($0.rawText, "12450.00") }.count
        OCRPack.verdict([
            ("heading 'Exhibit A' read from the native text", OCRPack.contains(native, "Exhibit A")),
            ("scanned body R-731 recognised", OCRPack.contains(ocr, "R-731")),
            ("INR 12450.00 recognised once", amountBlocks == 1),
            ("not 'complete from the heading' (page is native + recognised)", records.first?.outcome == .nativeAndRecognized),
            ("loader text holds the heading and the receipt", OCRPack.contains(ko.content, "Exhibit A") && OCRPack.contains(ko.content, "R-731"))
        ], into: &row)
        OCRPack.record(row)
    }

    // MARK: 04 — the negative control

    @Test(.enabled(if: OCRPack.visionReady, "text recognition does not answer on this machine"))
    func mac04NoTextControl() async throws {
        let name = "04-No-text-control.pdf"
        let doc = try await OCRPack.parsePDF(try OCRPack.data(name), name: name)
        // The content loader runs first in the ingest plugin; its "empty" error fails the whole plugin, so the structural
        // reading (with its page outcome) is never stored for this file in the app.
        var loaderContent = ""
        var loaderError: String?
        do { loaderContent = try await PDFLoader(ocr: VisionOCR()).ingest(fileAt: OCRPack.url(name), type: .pdf).content }
        catch { loaderError = String(describing: error) }
        var row = OCRPackRow(platform: "Mac", file: name)
        let all = doc.blocks.map(\.rawText).joined(separator: " ")
        row.nativeText = OCRPack.text(doc, method: .native).isEmpty ? "(none)" : OCRPack.text(doc, method: .native)
        row.ocrText = OCRPack.text(doc, method: .ocr).isEmpty ? "(none)" : OCRPack.text(doc, method: .ocr)
        row.locators = OCRPack.locators(doc).isEmpty ? "page 1 (no text blocks)" : OCRPack.locators(doc)
        let records = OCRPack.outcomes(doc)
        row.pageOutcomes = OCRPack.outcomeText(records) + " · status \(doc.extractionStatus.rawValue)"
        row.reason = OCRPack.reasons(doc)
        row.wordMatch = "control has no text; reader text: \(all.isEmpty ? "none" : all) · loader: \(loaderContent.isEmpty ? "none" : loaderContent)"
        if let loaderError {
            let shown = UnreadSourceReason.failureReason(stage: "parser", detail: "loaderFailure(\"format.pdf\", \"\(loaderError.prefix(120))\")")
            row.retry = "In the app the content loader stops with \(loaderError.components(separatedBy: "(").first ?? loaderError); the plugin fails, the file is listed as \"\(shown)\" and the structural page outcome above is not stored."
        }
        OCRPack.verdict([
            ("page 1 'no text detected' (structural reader)", records.map(\.outcome) == [.noTextDetected]),
            ("nothing invented (no digits, no names)", !all.contains { $0.isNumber || $0.isLetter }),
            ("loader invents nothing", !loaderContent.contains { $0.isNumber }),
            ("document not 'complete'", doc.extractionStatus != .complete),
            ("not called a blank page", !doc.warnings.contains { $0.code == "pdf.empty_page" })
        ], into: &row)
        // The app path (gap A, fixed 2026-12-20): the ingest plugin keeps the structural page account when the content
        // loader finds no text in this non-empty PDF — no knowledge object, status not complete, page 1 "no text detected".
        let plugin = try await UniversalParserRegistryBuilder.standard(ocr: VisionOCR()).resolve(.pdf)
        let bytes = try OCRPack.data(name)
        let request = UniversalParserRequest(
            originalURL: OCRPack.url(name), processingSnapshotURL: OCRPack.url(name), logicalSourceID: UUID(), sourceVersionID: UUID(),
            sourceType: .pdf, contentHash: StructuralDigest.sha256(bytes), sizeBytes: Int64(bytes.count), intent: .fullAvailable)
        var pluginError: String?
        var result: UniversalParserResult?
        do { result = try await plugin.execute(request) } catch { pluginError = String(describing: error) }
        let appOutcomes = result?.parsedDocument.map(OCRPack.outcomes) ?? []
        row.retry = pluginError.map { "In the app the ingest plugin fails: \($0.prefix(160))" }
            ?? "In the app the plugin keeps the page account: \(OCRPack.outcomeText(appOutcomes)) · status \(result?.extractionStatus.rawValue ?? "?") · \(result?.knowledgeObjects.count ?? 0) knowledge objects"
        OCRPack.verdict([
            ("app path: the plugin does not fail", pluginError == nil),
            ("app path keeps page 1 'no text detected'", appOutcomes.map(\.outcome) == [.noTextDetected]),
            ("app path: no knowledge object, nothing invented", result?.knowledgeObjects.isEmpty == true),
            ("app path: not complete", result.map { $0.extractionStatus != .complete } == true)
        ], into: &row)
        if loaderError != nil { row.notes = "The content loader alone still reports 'no text'; the plugin keeps the page account instead of failing." }
        OCRPack.record(row)
    }

    // MARK: 05 — native page then scanned page

    @Test(.enabled(if: OCRPack.visionReady, "text recognition does not answer on this machine"))
    func mac05NativeThenScan() async throws {
        let name = "05-Native-then-scan.pdf"
        let doc = try await OCRPack.parsePDF(try OCRPack.data(name), name: name)
        let ko = try await PDFLoader(ocr: VisionOCR()).ingest(fileAt: OCRPack.url(name), type: .pdf)
        var row = OCRPackRow(platform: "Mac", file: name)
        let native = OCRPack.text(doc, method: .native), ocr = OCRPack.text(doc, method: .ocr)
        row.nativeText = native
        row.ocrText = ocr
        row.locators = OCRPack.locators(doc)
        let records = OCRPack.outcomes(doc)
        row.pageOutcomes = OCRPack.outcomeText(records) + " · status \(doc.extractionStatus.rawValue)"
        row.reason = OCRPack.reasons(doc)
        let p1 = doc.blocks.filter { $0.locator.page == 1 }.map(\.rawText).joined(separator: "\n")
        let p2 = doc.blocks.filter { $0.locator.page == 2 }.map(\.rawText).joined(separator: "\n")
        row.wordMatch = "page 1: " + OCRPack.match(expected: OCRPack.receipt731, actual: p1)
            + " · page 2: " + OCRPack.match(expected: OCRPack.receipt928, actual: p2)
            + " · loader: " + OCRPack.match(expected: OCRPack.receipt731 + "\n" + OCRPack.receipt928, actual: ko.content)
        // The retry of just the page that may hold unread material: the Standard AI plan and a chosen page.
        let report = OCRPack.report(doc, name: name)
        let standard = AIPageReadingPlan.select(report: report, level: .standard, alreadyRead: [])
        let chosen = AIPageReadingPlan.select(report: report, level: .full, alreadyRead: [], range: 2...2)
        row.retry = "Standard page-reading plan sends \(AIPageReadingPlan.rangeText(standard.pages)); omitted: \(standard.omissionSummary.joined(separator: "; ")). Chosen page 2 sends \(AIPageReadingPlan.rangeText(chosen.pages)). (Plan only — no provider called.)"
        let count12450 = doc.blocks.filter { OCRPack.contains($0.rawText, "12450.00") }.count
        let count9876 = doc.blocks.filter { OCRPack.contains($0.rawText, "9876.00") }.count
        let koCount12450 = ko.content.components(separatedBy: "12450.00").count - 1
        OCRPack.verdict([
            ("page 1 R-731 from native text", doc.blocks.contains { $0.locator.page == 1 && $0.extractionMethod == .native && OCRPack.contains($0.rawText, "R-731") }),
            ("page 2 R-928 recognised at page 2", doc.blocks.contains { $0.locator.page == 2 && $0.extractionMethod == .ocr && OCRPack.contains($0.rawText, "R-928") }),
            ("INR 12450.00 once (no duplicate)", count12450 == 1),
            ("INR 9876.00 once", count9876 == 1),
            ("loader has 12450.00 once", koCount12450 == 1),
            ("separate page outcomes", records.count == 2 && records[0].outcome.needsReview == false && records[1].outcome == .recognized),
            ("retry sends page 2 only", standard.pages == [2] && chosen.pages == [2])
        ], into: &row)
        OCRPack.record(row)
    }

    // MARK: 06 — password-protected PDF

    @Test(.enabled(if: OCRPack.visionReady, "text recognition does not answer on this machine"))
    func mac06Password() async throws {
        let name = "06-Password.pdf"
        let bytes = try OCRPack.data(name)
        var row = OCRPackRow(platform: "Mac", file: name)
        let probe = ProtectedSourceProbe.classify(data: bytes, type: .pdf)
        let locked = try await OCRPack.parsePDF(bytes, name: name)
        var loaderLocked = "loader: "
        do {
            let ko = try await PDFLoader(ocr: VisionOCR()).ingest(fileAt: OCRPack.url(name), type: .pdf)
            loaderLocked += "returned \(ko.content.count) characters"
        } catch {
            loaderLocked += "stopped — \(error)"
        }
        // The investigator's password (the pack's fictional test password), used for this call only — never logged.
        let opened = ProtectedSourceProbe.open(pdf: bytes, password: "Sample731")
        let wrong = ProtectedSourceProbe.open(pdf: bytes, password: "wrong")
        var unlockedDoc: ParsedDocument?
        if let copy = opened.copy { unlockedDoc = try await OCRPack.parsePDF(copy, name: name) }
        row.nativeText = "locked: \(locked.blocks.isEmpty ? "nothing read" : "\(locked.blocks.count) blocks") · after authorised opening: "
            + (unlockedDoc.map { OCRPack.text($0, method: .native) } ?? "(not opened)")
        row.ocrText = unlockedDoc.map { OCRPack.text($0, method: .ocr) }.flatMap { $0.isEmpty ? nil : $0 } ?? "(none)"
        row.locators = unlockedDoc.map { OCRPack.locators($0) } ?? ""
        row.pageOutcomes = "locked: status \(locked.extractionStatus.rawValue), probe \(probe.state.rawValue) (\(probe.detail ?? "")) · "
            + (unlockedDoc.map { OCRPack.outcomeText(OCRPack.outcomes($0)) + " · status \($0.extractionStatus.rawValue)" } ?? "")
        row.reason = OCRPack.reasons(locked) + " " + loaderLocked
        row.retry = "Open with password: \(opened.state.rawValue) (\(opened.detail ?? "")); a wrong password: \(wrong.state.rawValue)."
        let unlockedText = unlockedDoc.map { $0.blocks.map(\.rawText).joined(separator: "\n") } ?? ""
        row.wordMatch = "after opening: " + OCRPack.match(expected: OCRPack.receipt731, actual: unlockedText)
        let passwordInRecord = [row.nativeText, row.ocrText, row.reason, row.retry, row.pageOutcomes].contains { $0.contains("Sample731") }
        OCRPack.verdict([
            ("locked state identified before extraction", probe.state == .passwordNeeded && locked.extractionStatus == .encrypted),
            ("stated as protected", locked.warnings.contains { $0.code == "pdf.password_required" }),
            ("nothing read while locked", locked.blocks.isEmpty),
            ("a wrong password does not open it", wrong.state == .wrongPassword),
            ("after authorised opening R-731 recovered", OCRPack.contains(unlockedText, "R-731") && OCRPack.contains(unlockedText, "12450.00")),
            ("password not in the result record", !passwordInRecord)
        ], into: &row)
        OCRPack.record(row)
    }

    // MARK: 07 — narrow strip (600 × 60)

    @Test(.enabled(if: OCRPack.visionReady, "text recognition does not answer on this machine"))
    func mac07NarrowStrip() async throws {
        let name = "07-Narrow-strip.png"
        let bytes = try OCRPack.data(name)
        var row = OCRPackRow(platform: "Mac", file: name)
        let skipped = try await OCRPack.parseImage(bytes, name: name, type: .png)
        let forced = try await OCRPack.parseImage(bytes, name: name, type: .png, forceRead: true)
        // Format coverage D7: the content loader reports a skipped picture as holding no text (IngestorError.empty), so the
        // plugin keeps the structural page account ("skipped by policy — use Read anyway") instead of a placeholder.
        let koDefault = try? await ImageLoader(ocr: VisionOCR()).ingest(fileAt: OCRPack.url(name), type: .png)
        // Read anyway as the app records it (by content hash), then withdrawn so no other test sees it.
        let hash = StructuralDigest.sha256(bytes)
        ImageOCRForceRead.request(contentHash: hash)
        defer { ImageOCRForceRead.withdraw(contentHash: hash) }
        let koForced = try await ImageLoader(ocr: VisionOCR()).ingest(fileAt: OCRPack.url(name), type: .png)
        let record = OCRPack.outcomes(skipped).first
        row.nativeText = "(a picture has no text layer)"
        row.ocrText = "default: \(OCRPack.text(skipped, method: .ocr).isEmpty ? "(not read)" : OCRPack.text(skipped, method: .ocr)) · Read anyway: \(OCRPack.text(forced, method: .ocr))"
        row.locators = "Read anyway: " + OCRPack.locators(forced)
        row.pageOutcomes = "default: " + OCRPack.outcomeText(OCRPack.outcomes(skipped)) + " · status \(skipped.extractionStatus.rawValue)"
            + " · Read anyway: " + OCRPack.outcomeText(OCRPack.outcomes(forced)) + " · status \(forced.extractionStatus.rawValue)"
        row.reason = OCRPack.reasons(skipped)
        row.retry = "Read anyway (structural): \(OCRPack.text(forced, method: .ocr)) · Read anyway (loader): \(koForced.content)"
        row.wordMatch = "Read anyway: " + OCRPack.match(expected: "Dispatch code 873142", actual: OCRPack.text(forced, method: .ocr))
            + " · loader default: \(koDefault?.content ?? "(no text — the page account is kept)")"
        OCRPack.verdict([
            ("default filter skipped it, reported as skipped by policy", record?.outcome == .recognitionSkipped && record?.detail == ImageOCRPolicy.belowSizeThreshold),
            ("skip is not reported as 'no text'", !skipped.warnings.contains { $0.code == "image.no_text_detected" }),
            ("Read anyway reads 873142", OCRPack.contains(OCRPack.text(forced, method: .ocr), "873142")),
            ("loader Read anyway reads 873142", OCRPack.contains(koForced.content, "873142")),
            ("loader default does not invent text", koDefault == nil || koDefault?.content.contains("873142") == false)
        ], into: &row)
        OCRPack.record(row)
    }

    // MARK: 08 — two-page TIFF

    @Test(.enabled(if: OCRPack.visionReady, "text recognition does not answer on this machine"))
    func mac08TwoPageTIFF() async throws {
        let name = "08-Two-pages.tiff"
        let doc = try await OCRPack.parseImage(try OCRPack.data(name), name: name, type: .tiff)
        let ko = try await ImageLoader(ocr: VisionOCR()).ingest(fileAt: OCRPack.url(name), type: .tiff)
        var row = OCRPackRow(platform: "Mac", file: name)
        row.nativeText = "(a picture has no text layer)"
        row.ocrText = OCRPack.text(doc, method: .ocr)
        row.locators = OCRPack.locators(doc)
        let records = OCRPack.outcomes(doc)
        row.pageOutcomes = OCRPack.outcomeText(records) + " · status \(doc.extractionStatus.rawValue)"
        row.reason = OCRPack.reasons(doc)
        let f1 = doc.blocks.filter { $0.locator.page == 1 }.map(\.rawText).joined(separator: "\n")
        let f2 = doc.blocks.filter { $0.locator.page == 2 }.map(\.rawText).joined(separator: "\n")
        row.wordMatch = "frame 1: " + OCRPack.match(expected: OCRPack.receipt731, actual: f1)
            + " · frame 2: " + OCRPack.match(expected: OCRPack.receipt928, actual: f2)
            + " · loader: " + OCRPack.match(expected: OCRPack.receipt731 + "\n" + OCRPack.receipt928, actual: ko.content)
        OCRPack.verdict([
            ("two frames accounted for", records.map(\.page) == [1, 2]),
            ("frame 1 R-731 at frame 1", OCRPack.contains(f1, "R-731") && OCRPack.contains(f1, "12450.00")),
            ("frame 2 R-928 at frame 2", OCRPack.contains(f2, "R-928") && OCRPack.contains(f2, "9876.00")),
            ("loader text holds both frames", OCRPack.contains(ko.content, "R-731") && OCRPack.contains(ko.content, "R-928"))
        ], into: &row)
        OCRPack.record(row)
    }

    // MARK: 09 — Word file with an embedded picture

    @Test(.enabled(if: OCRPack.visionReady, "text recognition does not answer on this machine"))
    func mac09EmbeddedImageDOCX() async throws {
        let name = "09-Embedded-image.docx"
        let bytes = try OCRPack.data(name)
        let doc = try await DocxStructuralParser().parse(data: bytes, filename: name, type: .docx,
                                                         logicalSourceID: UUID(), sourceVersionID: UUID())
        let ko = try await DocxLoader().ingest(fileAt: OCRPack.url(name), type: .docx)
        var row = OCRPackRow(platform: "Mac", file: name)
        let images = doc.blocks.filter { $0.kind == .image }
        func attr(_ b: EvidenceBlock, _ k: String) -> String? { if case .string(let s)? = b.attributes[k]?.value { return s }; return nil }
        row.nativeText = doc.blocks.filter { $0.kind != .image && !$0.rawText.isEmpty }.map(\.rawText).joined(separator: " / ")
        // Diagnostic only: what the picture holds when read as a picture (the Word reader does not read it).
        let media = try ZIPReader(data: bytes).read("word/media/image1.png")
        let pictureRead = try await OCRPack.parseImage(media, name: "image1.png", type: .png)
        row.ocrText = "(the Word reader does not read pictures) · diagnostic read of word/media/image1.png as a picture: " + OCRPack.text(pictureRead, method: .ocr)
        row.locators = images.map { b in
            "picture: paragraph \(b.locator.paragraphIndex.map(String.init) ?? "?"), target \(attr(b, "target") ?? "?"), \(attr(b, "examination") ?? "?")"
        }.joined(separator: "; ")
        row.pageOutcomes = "status \(doc.extractionStatus.rawValue); \(images.count) picture(s) listed"
        row.reason = OCRPack.reasons(doc)
        row.wordMatch = "paragraph: " + OCRPack.match(expected: "Fictional payment review", actual: row.nativeText)
            + " · picture (diagnostic): " + OCRPack.match(expected: OCRPack.receipt928, actual: OCRPack.text(pictureRead, method: .ocr))
            + " · loader: \(ko.content.replacingOccurrences(of: "\n", with: " / "))"
        OCRPack.verdict([
            ("paragraph 'Fictional payment review' read", OCRPack.contains(row.nativeText, "Fictional payment review")),
            ("embedded picture listed with its place", images.count == 1 && images.first?.locator.paragraphIndex != nil && attr(images[0], "target") == "word/media/image1.png"),
            // Format coverage D11 (2026-12-21): the picture is taken out by the loader and read as its own document.
            ("picture read as its own document", images.first.flatMap { attr($0, "examination") } == OfficeEmbeddedImages.readAsOwnDocument
                && images.first.flatMap { attr($0, "readAs") } == "\(name) picture 1.png"),
            ("the loader takes the picture out to be read", ko.metadata[OfficeEmbeddedImages.embeddedPartURLsMetaKey] != nil),
            ("no picture left unexamined", doc.extractionStatus == .complete && !doc.warnings.contains { $0.code == "docx.embedded_images_unexamined" })
        ], into: &row)
        row.notes = "Expected (task): listed unexamined, or read with a locator. D11: the picture is read as its own document (child of the Word file)."
        OCRPack.record(row)
    }

    // MARK: 10 — 61-page image-only scan

    @Test(.enabled(if: OCRPack.visionReady, "text recognition does not answer on this machine"))
    func mac10LongScan() async throws {
        let name = "10-Long-scan-61-pages.pdf"
        let started = Date()
        let doc = try await OCRPack.parsePDF(try OCRPack.data(name), name: name)
        let seconds = Date().timeIntervalSince(started)
        let ko = try await PDFLoader(ocr: VisionOCR()).ingest(fileAt: OCRPack.url(name), type: .pdf)
        var row = OCRPackRow(platform: "Mac", file: name)
        let boundary: Set<Int> = [1, 40, 41, 60, 61]
        let records = OCRPack.outcomes(doc)
        row.nativeText = OCRPack.text(doc, method: .native).isEmpty ? "(none — image-only pages)" : OCRPack.text(doc, method: .native, pages: boundary)
        row.ocrText = OCRPack.text(doc, method: .ocr, pages: boundary)
        row.locators = OCRPack.locators(doc, pages: boundary)
        row.pageOutcomes = OCRPack.outcomeText(records, only: boundary) + " · status \(doc.extractionStatus.rawValue) · read in \(Int(seconds)) s"
        row.reason = OCRPack.reasons(doc).isEmpty ? "(no page needs review)" : OCRPack.reasons(doc)
        var matches: [String] = []
        var everyEntry = true
        for page in 1...61 {
            let text = doc.blocks.filter { $0.locator.page == page }.map(\.rawText).joined(separator: "\n")
            if !text.contains(String(81000 + page)) { everyEntry = false }
            if boundary.contains(page) { matches.append("p\(page) " + OCRPack.match(expected: OCRPack.register(page), actual: text)) }
        }
        row.wordMatch = matches.joined(separator: " · ") + " · every page carries its own register number: \(everyEntry)"
        // The AI page-reading plan (mock — no provider, no network).
        let report = OCRPack.report(doc, name: name)
        let first = AIPageReadingPlan.select(report: report, level: .full, alreadyRead: [])
        let second = AIPageReadingPlan.select(report: report, level: .full, alreadyRead: Set(first.pages))
        let only41 = AIPageReadingPlan.select(report: report, level: .full, alreadyRead: [], range: 41...41)
        let standard = AIPageReadingPlan.select(report: report, level: .standard, alreadyRead: [])
        row.retry = "AI plan (no network): pass 1 sends \(AIPageReadingPlan.rangeText(first.pages)), continues at \(first.continuesAt.map(String.init) ?? "—"); pass 2 sends \(AIPageReadingPlan.rangeText(second.pages)) (\(second.omissionSummary.joined(separator: "; "))); page 41 alone sends \(AIPageReadingPlan.rangeText(only41.pages)); Standard pass 1 sends \(AIPageReadingPlan.rangeText(standard.pages))."
        let koPages = (1...61).filter { ko.content.contains(String(81000 + $0)) }.count
        row.notes = "Loader text holds \(koPages)/61 register numbers."
        OCRPack.verdict([
            ("all 61 pages accounted for", records.map(\.page) == Array(1...61)),
            ("every page has an explicit outcome", records.allSatisfy { $0.outcome == .recognized || $0.outcome.needsReview }),
            ("pages 1, 40, 41, 60, 61 carry their entries", boundary.allSatisfy { p in doc.blocks.contains { $0.locator.page == p && $0.rawText.contains(String(81000 + p)) } }),
            ("every page's own register number read", everyEntry),
            ("AI plan pass 1 = pages 1–60, continues at 61", first.pages == Array(1...60) && first.continuesAt == 61),
            ("AI plan pass 2 = page 61 only", second.pages == [61]),
            ("page 41 alone resends nothing of 1–40", only41.pages == [41]),
            ("loader text holds all 61 numbers", koPages == 61)
        ], into: &row)
        OCRPack.record(row)
    }
}

/// The phone's reader (KalsmritikoshViewer CaseLocalReader + VisionPageRecognizer) run on the same files in this Mac host.
@Suite("Owner OCR acceptance pack 2026-12-20 — iPhone reader code in the Mac host", .serialized)
struct OCRAcceptancePackPhoneReaderTests {
    private let reader = CaseLocalReader(pages: VisionPageRecognizer(), speech: nil)

    private func run(_ name: String, kind: EvidenceKind) async -> [CaseReadResult] {
        await reader.readings(OCRPack.url(name), kind: kind, language: "en", pages: nil)
    }

    private func row(_ name: String, _ results: [CaseReadResult]) -> OCRPackRow {
        var row = OCRPackRow(platform: "iPhone", file: name)
        let text = OCRPack.phoneText(results)
        row.nativeText = text.native.isEmpty ? "(none)" : text.native
        row.ocrText = text.ocr.isEmpty ? "(none)" : text.ocr
        let pages = Set(results.flatMap { $0.segments.filter { $0.locator == .page }.map { Int($0.start) } })
        row.locators = pages.isEmpty ? "(no page locators)" : "page locators: \(AIPageReadingPlan.rangeText(Array(pages)))"
        row.pageOutcomes = OCRPack.phoneOutcomes(results)
        row.reason = results.compactMap { $0.reason?.rawValue }.joined(separator: ", ")
        row.notes = "iPhone reader code run in Mac host (not a device)."
        return row
    }

    private func all(_ results: [CaseReadResult]) -> String { results.flatMap(\.segments).map(\.text).joined(separator: "\n") }

    @Test(.enabled(if: OCRPack.visionReady, "text recognition does not answer on this machine"))
    func phonePack() async throws {
        // 01
        var r = await run("01-Receipt.png", kind: .photo)
        var row = self.row("01-Receipt.png", r)
        row.wordMatch = OCRPack.match(expected: OCRPack.receipt731, actual: all(r))
        OCRPack.verdict([("R-731 and INR 12450.00 read", OCRPack.contains(all(r), "R-731") && OCRPack.contains(all(r), "12450.00"))], into: &row)
        OCRPack.record(row)
        // 02
        r = await run("02-Same-receipt-scan.pdf", kind: .scan)
        row = self.row("02-Same-receipt-scan.pdf", r)
        row.wordMatch = OCRPack.match(expected: OCRPack.receipt731, actual: all(r))
        OCRPack.verdict([("page 1 rendered and read: R-731, INR 12450.00", r.contains { $0.method == "ocr" && $0.pages == [1] && OCRPack.contains(all([$0]), "R-731") && OCRPack.contains(all([$0]), "12450.00") }),
                         ("draft awaits a person's approval", r.contains { $0.method == "ocr" && $0.needsReview })], into: &row)
        OCRPack.record(row)
        // 03
        r = await run("03-Header-and-scan.pdf", kind: .scan)
        row = self.row("03-Header-and-scan.pdf", r)
        row.wordMatch = OCRPack.match(expected: "Exhibit A\n" + OCRPack.receipt731, actual: all(r))
        let headings = all(r).components(separatedBy: "Exhibit A").count - 1
        OCRPack.verdict([("heading and scanned body both read", OCRPack.contains(all(r), "Exhibit A") && OCRPack.contains(all(r), "R-731")),
                         ("the heading is not taken from two places", headings == 1),
                         ("the heading alone does not count as read", r.first?.unreadPages == [1])], into: &row)
        OCRPack.record(row)
        // 04
        r = await run("04-No-text-control.pdf", kind: .scan)
        row = self.row("04-No-text-control.pdf", r)
        row.wordMatch = "control has no text; reader text: \(all(r).isEmpty ? "none" : all(r))"
        OCRPack.verdict([("no text detected, nothing invented", all(r).isEmpty && r.allSatisfy { $0.status == .notRead }),
                         ("page 1 named as unread", r.contains { $0.unreadPages == [1] })], into: &row)
        OCRPack.record(row)
        // 05
        r = await run("05-Native-then-scan.pdf", kind: .scan)
        row = self.row("05-Native-then-scan.pdf", r)
        let n12450 = all(r).components(separatedBy: "12450.00").count - 1
        row.wordMatch = OCRPack.match(expected: OCRPack.receipt731 + "\n" + OCRPack.receipt928, actual: all(r))
        let retry = await reader.readings(OCRPack.url("05-Native-then-scan.pdf"), kind: .scan, language: "en", pages: [2])
        row.retry = "retry of page 2 only: " + OCRPack.phoneOutcomes(retry)
        OCRPack.verdict([("page 1 native R-731 at page 1", r.contains { $0.method == "pdfText" && $0.segments.contains { $0.start == 1 && $0.text.contains("R-731") } }),
                         ("page 2 recognised R-928 at page 2", r.contains { $0.method == "ocr" && $0.pages == [2] && OCRPack.contains(all([$0]), "R-928") }),
                         ("INR 12450.00 once", n12450 == 1),
                         ("retry reads page 2 only", retry.allSatisfy { $0.pages == [2] } && retry.contains { $0.method == "ocr" })], into: &row)
        OCRPack.record(row)
        // 06
        r = await run("06-Password.pdf", kind: .scan)
        row = self.row("06-Password.pdf", r)
        row.wordMatch = "locked; reader text: \(all(r).isEmpty ? "none" : all(r))"
        OCRPack.verdict([("stated as locked, nothing read", r.count == 1 && r[0].reason == .locked && r[0].segments.isEmpty)], into: &row)
        row.notes += " The phone reader has no password entry in this path (an unlocked copy must be received)."
        OCRPack.record(row)
        // 07
        r = await run("07-Narrow-strip.png", kind: .photo)
        row = self.row("07-Narrow-strip.png", r)
        row.wordMatch = OCRPack.match(expected: "Dispatch code 873142", actual: all(r))
        OCRPack.verdict([("873142 read (the phone reader has no size filter)", OCRPack.contains(all(r), "873142"))], into: &row)
        OCRPack.record(row)
        // 08
        r = await run("08-Two-pages.tiff", kind: .scan)
        row = self.row("08-Two-pages.tiff", r)
        row.wordMatch = OCRPack.match(expected: OCRPack.receipt731 + "\n" + OCRPack.receipt928, actual: all(r))
        OCRPack.verdict([("frame 1 R-731 read", OCRPack.contains(all(r), "R-731")),
                         ("frame 2 R-928 read", OCRPack.contains(all(r), "R-928")),
                         ("each frame at its own page locator", r.contains { $0.pages == [1] && OCRPack.contains(all([$0]), "R-731") } && r.contains { $0.pages == [2] && OCRPack.contains(all([$0]), "R-928") })], into: &row)
        OCRPack.record(row)
        // 09
        r = await run("09-Embedded-image.docx", kind: .file)
        row = self.row("09-Embedded-image.docx", r)
        row.wordMatch = OCRPack.match(expected: "Fictional payment review\n" + OCRPack.receipt928, actual: all(r))
        // Gap C (fixed 2026-12-20): the phone's Word reader reads the paragraph at its paragraph and lists the picture where
        // it sits, unexamined (as the Mac's Word reader does); the part is partly read with that reason.
        OCRPack.verdict([("paragraph read", OCRPack.contains(all(r), "Fictional payment review")),
                         ("paragraph number as its place", r.flatMap(\.segments).contains { $0.locator == .row && $0.text.contains("Fictional payment review") }),
                         ("picture listed unexamined at its paragraph (word/media/image1.png)",
                          r.contains { $0.unexaminedPictures.contains { $0.target == "word/media/image1.png" } && $0.reason == .picturesNotRead })], into: &row)
        row.notes += " Pictures in a Word file are listed, not read (the Mac does the same); R-928 inside it is not read on the phone."
        OCRPack.record(row)
        // 10
        r = await run("10-Long-scan-61-pages.pdf", kind: .scan)
        row = self.row("10-Long-scan-61-pages.pdf", r)
        let read = Set(r.filter { $0.method == "ocr" }.flatMap { res in res.segments.filter { $0.text.contains(String(81000 + Int($0.start))) }.map { Int($0.start) } })
        let unread = Set(r.flatMap(\.unreadPages))
        row.wordMatch = [1, 40, 41, 60, 61].map { p in
            "p\(p) " + OCRPack.match(expected: OCRPack.register(p), actual: r.flatMap(\.segments).filter { Int($0.start) == p }.map(\.text).joined(separator: "\n"))
        }.joined(separator: " · ") + " · \(read.count)/61 pages carry their own number"
        row.ocrText = r.flatMap(\.segments).filter { [1, 40, 41, 60, 61].contains(Int($0.start)) }.map { "p\(Int($0.start)): \($0.text)" }.joined(separator: " / ")
        OCRPack.verdict([("all 61 pages accounted for", read.union(unread) == Set(1...61)),
                         ("every page's own register number read", read == Set(1...61))], into: &row)
        OCRPack.record(row)
    }
}

/// An OCR engine that answers "frame N" for the Nth picture it is given (records what it saw; no Vision).
private final class FrameCountingOCR: OCREngine, @unchecked Sendable {
    nonisolated var engineID: String { "frame-counting-stub" }
    private let lock = NSLock()
    private var calls = 0
    private var sizes: [CGSize] = []
    var printedCalls: Int { lock.lock(); defer { lock.unlock() }; return calls }
    var seenSizes: [CGSize] { lock.lock(); defer { lock.unlock() }; return sizes }

    func recognizePrinted(at url: URL) async -> [String] {
        var size = CGSize.zero
        if let src = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            size = CGSize(width: img.width, height: img.height)
        }
        lock.lock(); calls += 1; let n = calls; sizes.append(size); lock.unlock()
        return ["frame \(n) text"]
    }
    func recognizeHandwritten(at url: URL) async -> [String] { [] }
    func recognizeTable(at url: URL) async -> [[String]] { [] }
    func recognizeRegion(at url: URL) async -> OCRRegionReading { OCRRegionReading(lines: [], boxesKnown: false) }
}

@Suite("OCR acceptance pack — content loader fixes (no Vision)")
struct OCRAcceptancePackLoaderFixTests {
    @Test("Input 08: the content loader reads every frame of a two-page TIFF, in order (it used to read frame 1 only)")
    func imageLoaderReadsEveryFrame() async throws {
        let ocr = FrameCountingOCR()
        let ko = try await ImageLoader(ocr: ocr).ingest(fileAt: OCRPack.url("08-Two-pages.tiff"), type: .tiff)
        #expect(ocr.printedCalls == 2)
        #expect(ocr.seenSizes.allSatisfy { $0 == CGSize(width: 1296, height: 810) }, "each frame is given whole: \(ocr.seenSizes)")
        #expect(ko.content == "frame 1 text\n\nframe 2 text")
        if case .int(let n)? = ko.metadata["frameCount"]?.value { #expect(n == 2) } else { Issue.record("no frame count") }
        if case .int(let n)? = ko.metadata["ocrLineCount"]?.value { #expect(n == 2) } else { Issue.record("no line count") }
    }

    @Test("A single-frame picture is still read once, as before")
    func imageLoaderSingleFrameUnchanged() async throws {
        let ocr = FrameCountingOCR()
        let ko = try await ImageLoader(ocr: ocr).ingest(fileAt: OCRPack.url("01-Receipt.png"), type: .png)
        #expect(ocr.printedCalls == 1)
        #expect(ko.content == "frame 1 text")
        #expect(ko.metadata["frameCount"] == nil)
    }
}
#endif
