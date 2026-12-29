//
//  OCRCoverageW3Tests.swift
//  KalsmritikoshTests
//
//  Evidence-reading program W3 (owner 2026-12-18, OCR brief §1–2, human review §2 rows 7–8) — Mac OCR coverage:
//  a scanned body under a native heading is read (not "complete from the heading"); a grey rectangle is "no text
//  detected", never an empty page; pages of a mixed PDF keep separate outcomes; a missing page has an explicit outcome;
//  a narrow strip is "skipped by policy" and "Read anyway" reads it; each frame of a multi-frame TIFF has its own
//  locator; pictures in Word files are listed as unexamined; the fixed 0.6/0.7 values are marked "not measured"; the AI
//  rescue sends only the chosen pages (page 41 alone) and continues at 61 after 60. Fixtures are generated here; OCR is
//  a recording stub except one Vision test gated on the machine answering text recognition; the AI provider is a mock
//  (no network).
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import os
import PDFKit
import Testing
@testable import Kalsmritikosh

/// An OCR engine that records what it was asked and answers fixed lines.
private final class RecordingOCR: OCREngine, @unchecked Sendable {
    nonisolated var engineID: String { "recording-stub" }
    private let lock = NSLock()
    private var _printed = 0, _regions = 0
    let printedLines: [String]
    let regionLines: [String]

    init(printed: [String] = [], regions: [String] = []) {
        printedLines = printed
        regionLines = regions
    }

    var printedCalls: Int { lock.lock(); defer { lock.unlock() }; return _printed }
    var regionCalls: Int { lock.lock(); defer { lock.unlock() }; return _regions }

    func recognizePrinted(at url: URL) async -> [String] {
        lock.lock(); _printed += 1; lock.unlock()
        return printedLines
    }
    func recognizeHandwritten(at url: URL) async -> [String] { [] }
    func recognizeTable(at url: URL) async -> [[String]] { [] }
    func recognizeRegion(at url: URL) async -> OCRRegionReading {
        lock.lock(); _regions += 1; lock.unlock()
        return OCRRegionReading(lines: regionLines.map { OCRLine(text: $0, confidence: -1, boundingBox: .zero) }, boxesKnown: false)
    }
}

/// Fixture builders (PDFKit / CoreGraphics / ImageIO).
private enum Fixture {
    /// A raster image of `text` in black on white.
    static func textImage(_ text: String, width: Int, height: Int, fontSize: CGFloat) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        drawText(text, in: ctx, at: CGPoint(x: 10, y: CGFloat(height) / 2 - fontSize / 3), size: fontSize)
        return ctx.makeImage()
    }

    /// Real (native, selectable) text drawn with CoreText.
    static func drawText(_ text: String, in ctx: CGContext, at point: CGPoint, size: CGFloat) {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let attributed = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.black.cgColor])
        let line = CTLineCreateWithAttributedString(attributed)
        ctx.textPosition = point
        CTLineDraw(line, ctx)
    }

    /// A PDF built page by page with CoreGraphics.
    static func pdf(pages: [(CGContext) -> Void]) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        for draw in pages {
            ctx.beginPDFPage(nil)
            draw(ctx)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return data as Data
    }

    /// Page with the native heading "Exhibit A" above a scanned (raster) body reading "R-731 INR 12450.00".
    static func headingOverScan() -> Data {
        pdf(pages: [{ ctx in
            drawText("Exhibit A", in: ctx, at: CGPoint(x: 72, y: 720), size: 24)
            if let body = textImage("R-731 INR 12450.00", width: 1600, height: 400, fontSize: 120) {
                ctx.draw(body, in: CGRect(x: 60, y: 300, width: 490, height: 300))
            }
        }])
    }

    static func encode(_ images: [CGImage], type: String) -> Data {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, type as CFString, images.count, nil) else { return Data() }
        for image in images { CGImageDestinationAddImage(dest, image, nil) }
        CGImageDestinationFinalize(dest)
        return data as Data
    }
}

@Suite("W3 — Mac OCR coverage")
struct OCRCoverageW3Tests {

    private func parsePDF(_ data: Data, ocr: any OCREngine) async throws -> ParsedDocument {
        try await PDFStructuralParser(ocr: ocr).parse(data: data, filename: "fixture.pdf", type: .pdf,
                                                     logicalSourceID: UUID(), sourceVersionID: UUID())
    }

    private func outcomes(_ doc: ParsedDocument) -> [Int: PageReadingOutcome] {
        Dictionary(PageOutcomeLedger.records(fromMetadata: doc.metadata).map { ($0.page, $0.outcome) }) { a, _ in a }
    }

    // MARK: 1. Heading over a scanned body

    @Test("A native heading above a scanned body: the body's picture area is recognised; the heading is not repeated")
    func headingDoesNotPreventRecognition() async throws {
        let ocr = RecordingOCR(regions: ["Exhibit A", "R-731 INR 12450.00"])
        let doc = try await parsePDF(Fixture.headingOverScan(), ocr: ocr)
        #expect(ocr.regionCalls >= 1, "the uncovered picture area must be recognised")
        let native = doc.blocks.filter { $0.extractionMethod == .native }
        let recognised = doc.blocks.filter { $0.extractionMethod == .ocr }
        #expect(native.contains { $0.rawText.contains("Exhibit A") })
        #expect(recognised.map(\.rawText) == ["R-731 INR 12450.00"], "the duplicate heading is suppressed: \(recognised.map(\.rawText))")
        #expect(recognised.allSatisfy { $0.locator.page == 1 && !$0.confidenceIsMeasured })
        // The amount appears once — never concatenated twice.
        #expect(doc.blocks.filter { $0.rawText.contains("12450.00") }.count == 1)
        #expect(outcomes(doc)[1] == .nativeAndRecognized)
    }

    @Test("A picture area that gives no text keeps the page from being complete (visual-only, not 'complete from the heading')")
    func unreadPictureIsVisualOnly() async throws {
        let doc = try await parsePDF(Fixture.headingOverScan(), ocr: RecordingOCR(regions: []))
        #expect(outcomes(doc)[1] == .visualOnly)
        #expect(doc.extractionStatus == .partial)
        #expect(doc.warnings.contains { $0.code == "pdf.visual_only_region" })
    }

    @Test(.timeLimit(.minutes(3)), .enabled(if: TextRecognitionProbe.works, "text recognition does not answer on this machine"))
    func headingOverScanWithVision() async throws {
        let doc = try await parsePDF(Fixture.headingOverScan(), ocr: VisionOCR(recognitionLanguages: ["en-US"]))
        let outcome = try #require(outcomes(doc)[1])
        let bodyRead = doc.blocks.contains { $0.extractionMethod == .ocr && PDFPageInspector.comparable($0.rawText).contains("r731") }
        // Either the body was recognised, or the page carries an explicit unresolved outcome — never "complete from the heading".
        #expect(bodyRead || outcome.needsReview, "outcome \(outcome), blocks \(doc.blocks.map(\.rawText))")
        #expect(outcome != .nativeText)
    }

    @Test("Coordinates decide: same place same words is a duplicate, same place different words is a conflict kept for review")
    func overlapClassification() {
        let lines = [PDFPageInspector.NativeLine(text: "INR 12450.00", rect: CGRect(x: 100, y: 100, width: 100, height: 12))]
        let here = CGRect(x: 101, y: 100, width: 98, height: 12)
        #expect(PDFPageInspector.classify("INR 12450.00", rect: here, nativeLines: lines, nativeText: "INR 12450.00") == .duplicate)
        #expect(PDFPageInspector.classify("INR 12950.00", rect: here, nativeLines: lines, nativeText: "INR 12450.00")
                == .conflict(nativeText: "INR 12450.00"))
        #expect(PDFPageInspector.classify("INR 12450.00", rect: CGRect(x: 100, y: 400, width: 100, height: 12),
                                          nativeLines: lines, nativeText: "INR 12450.00") == .new, "a second occurrence elsewhere is its own text")
        #expect(PDFPageInspector.classify("inr 12,450.00", rect: nil, nativeLines: lines, nativeText: "INR 12450.00") == .duplicate)
        #expect(PDFPageInspector.classify("R-731", rect: nil, nativeLines: lines, nativeText: "INR 12450.00") == .new)
    }

    @Test("Short text is checked for garbling too; a short real heading is plausible")
    func shortTextPlausibility() {
        #expect(!PDFPageInspector.looksImplausible("Exhibit A"))
        #expect(!PDFPageInspector.looksImplausible("প্রদর্শনী ক"))
        #expect(PDFPageInspector.looksImplausible("\u{FFFD}\u{FFFD}\u{E001}\u{E002} x"))
        #expect(PDFPageInspector.looksImplausible("ᚠᚢᚦᚨᚱ ᚲᚷ"))
    }

    @Test("Raster regions: a picture covered by native text is not re-read; an uncovered one is")
    func regionCoverage() {
        let page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let picture = CGRect(x: 60, y: 300, width: 490, height: 300)
        #expect(PDFPageInspector.uncoveredRasterRegions(raster: [picture], nativeRects: [CGRect(x: 72, y: 720, width: 120, height: 24)], pageBox: page) == [picture])
        let lines = stride(from: 305.0, to: 595.0, by: 14.0).map { CGRect(x: 62, y: $0, width: 486, height: 11) }
        #expect(PDFPageInspector.uncoveredRasterRegions(raster: [picture], nativeRects: lines, pageBox: page).isEmpty)
        #expect(PDFPageInspector.uncoveredRasterRegions(raster: [CGRect(x: 0, y: 0, width: 4, height: 4)], nativeRects: [], pageBox: page).isEmpty,
                "a speck is not a region")
    }

    @Test("The page's painted images are found with their placement")
    func rasterRegionsFound() throws {
        let doc = try #require(PDFDocument(data: Fixture.headingOverScan()))
        let page = try #require(doc.page(at: 0))
        let regions = PDFPageInspector.rasterRegions(of: page)
        #expect(regions.contains { abs($0.minX - 60) < 1 && abs($0.minY - 300) < 1 && abs($0.width - 490) < 1 })
    }

    // MARK: 2. Page outcomes

    @Test("The grey-rectangle negative control: no text detected, never an empty page, no invented text")
    func greyRectangleIsNoTextDetected() async throws {
        let doc = try await parsePDF(AcceptanceCaseFixture.blankPDF(), ocr: RecordingOCR())
        #expect(outcomes(doc)[1] == .noTextDetected)
        #expect(doc.blocks.allSatisfy { $0.rawText.isEmpty }, "no invented text")
        #expect(doc.extractionStatus != .complete)
        #expect(doc.warnings.contains { $0.code == "pdf.no_text_detected" && $0.severity == .warning })
        #expect(!doc.warnings.contains { $0.code == "pdf.empty_page" })
    }

    @Test("A page with nothing drawn is an established blank page")
    func blankPageEstablished() async throws {
        let data = Fixture.pdf(pages: [{ ctx in
            Fixture.drawText("A first page with enough ordinary words to be plainly read as native text.", in: ctx, at: CGPoint(x: 72, y: 700), size: 12)
        }, { _ in }])
        let doc = try await parsePDF(data, ocr: RecordingOCR())
        #expect(outcomes(doc) == [1: .nativeText, 2: .emptyPage])
        #expect(doc.extractionStatus == .complete, "an established blank page does not downgrade the document")
        #expect(doc.warnings.contains { $0.code == "pdf.empty_page" && $0.severity == .info })
    }

    @Test("A two-page mixed PDF keeps separate page outcomes")
    func mixedPagesSeparate() async throws {
        let data = Fixture.pdf(pages: [{ ctx in
            Fixture.drawText("Page one is a typed letter with a native text layer and nothing scanned on it.", in: ctx, at: CGPoint(x: 72, y: 700), size: 12)
        }, { ctx in
            if let scan = Fixture.textImage("Scanned page two", width: 1200, height: 300, fontSize: 90) {
                ctx.draw(scan, in: CGRect(x: 0, y: 0, width: 612, height: 792))
            }
        }])
        let ocr = RecordingOCR(printed: ["Scanned page two"])
        let doc = try await parsePDF(data, ocr: ocr)
        #expect(outcomes(doc) == [1: .nativeText, 2: .recognized])
        #expect(ocr.regionCalls == 0, "page one has no picture area to read")
        #expect(doc.blocks.filter { $0.locator.page == 1 }.allSatisfy { $0.extractionMethod == .native })
        #expect(doc.blocks.filter { $0.locator.page == 2 }.allSatisfy { $0.extractionMethod == .ocr })
        #expect(doc.extractionStatus == .complete)
    }

    @Test("A page with no recorded outcome is reconciled as missing; the document is not complete")
    func missingPageReconciled() {
        let recorded: [Int: PageOutcomeRecord] = [1: .init(page: 1, outcome: .nativeText), 3: .init(page: 3, outcome: .recognized)]
        let records = PageOutcomeLedger.reconcile(expectedPages: 3, recorded: recorded)
        #expect(records.map(\.outcome) == [.nativeText, .pageMissing, .recognized])
        #expect(PageOutcomeLedger.status(hasContent: true, records: records) == .partial)
        #expect(PageOutcomeLedger.status(hasContent: false, records: [.init(page: 1, outcome: .renderFailed)]) == .failed)
        #expect(PageOutcomeLedger.status(hasContent: false, records: [.init(page: 1, outcome: .noTextDetected)]) == .empty)
        // Metadata round trip (what the page report reads back).
        #expect(PageOutcomeLedger.records(fromMetadata: PageOutcomeLedger.metadata(records)) == records)
    }

    @Test("The page report names recorded outcomes; an established blank page is named as blank and still listed (never proof of absence)")
    func reportUsesOutcomes() {
        let report = SourceReadingReport(
            sourceVersionID: UUID(), filename: "scan.pdf", pageCount: 3,
            pages: [PageReadingStatus(page: 1, state: .read, blockCount: 2, lowestConfidence: 1, outcome: .visualOnly),
                    PageReadingStatus(page: 2, state: .noTextFound, blockCount: 0, lowestConfidence: nil, outcome: .emptyPage),
                    PageReadingStatus(page: 3, state: .noTextFound, blockCount: 0, lowestConfidence: nil, outcome: .renderFailed)],
            limit: nil, structuralState: nil)
        // An established blank page is still listed (SRC-05), named as blank.
        #expect(report.uncertainOrUnread.map(\.page) == [1, 2, 3])
        let text = report.disclosure ?? ""
        #expect(text.contains("page 3: the page could not be rendered"), Comment(rawValue: text))
        #expect(text.contains("page 1: a picture on this page gave no text"), Comment(rawValue: text))
    }

    // MARK: 3. Images

    private func png(width: Int, height: Int, text: String) throws -> Data {
        let image = try #require(Fixture.textImage(text, width: width, height: height, fontSize: CGFloat(height) * 0.6))
        return Fixture.encode([image], type: "public.png")
    }

    @Test("A 600×60 strip is skipped by policy (reported apart from 'no text'), and Read anyway reads it")
    func narrowStripForceRead() async throws {
        let strip = try png(width: 600, height: 60, text: "ID R-731-4420")
        let skipped = RecordingOCR(regions: ["ID R-731-4420"])
        let doc = try await ImageStructuralParser(ocr: skipped).parse(data: strip, filename: "strip.png", type: .png,
                                                                      logicalSourceID: UUID(), sourceVersionID: UUID())
        let record = try #require(PageOutcomeLedger.records(fromMetadata: doc.metadata).first)
        #expect(record.outcome == .recognitionSkipped && record.detail == ImageOCRPolicy.belowSizeThreshold)
        #expect(skipped.regionCalls == 0)
        #expect(doc.warnings.contains { $0.code == "image.ocr_skipped_by_policy" })
        #expect(!doc.warnings.contains { $0.code == "image.no_text_detected" })
        #expect(doc.extractionStatus == .partial)

        let forcedOCR = RecordingOCR(regions: ["ID R-731-4420"])
        let forced = try await ImageStructuralParser(ocr: forcedOCR, forceRead: true).parse(
            data: strip, filename: "strip.png", type: .png, logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(forcedOCR.regionCalls == 1)
        #expect(forced.blocks.contains { $0.kind == .paragraph && $0.rawText == "ID R-731-4420" })
        #expect(PageOutcomeLedger.records(fromMetadata: forced.metadata).first?.outcome == .recognized)
        #expect(forced.extractionStatus == .complete)
    }

    @Test("An image read with nothing found is 'no text detected', not a skip")
    func attemptedNoText() async throws {
        let picture = try png(width: 800, height: 400, text: " ")
        let doc = try await ImageStructuralParser(ocr: RecordingOCR()).parse(data: picture, filename: "photo.png", type: .png,
                                                                              logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(PageOutcomeLedger.records(fromMetadata: doc.metadata).first?.outcome == .noTextDetected)
        #expect(doc.warnings.contains { $0.code == "image.no_text_detected" })
    }

    @Test("Read anyway requests are kept by content hash")
    func forceReadStore() throws {
        let defaults = try #require(UserDefaults(suiteName: "w3.forceRead.\(UUID().uuidString)"))
        #expect(!ImageOCRForceRead.isRequested(contentHash: "abc", defaults: defaults))
        ImageOCRForceRead.request(contentHash: "abc", defaults: defaults)
        #expect(ImageOCRForceRead.isRequested(contentHash: "abc", defaults: defaults))
        ImageOCRForceRead.withdraw(contentHash: "abc", defaults: defaults)
        #expect(!ImageOCRForceRead.isRequested(contentHash: "abc", defaults: defaults))
        #expect(ImageOCRPolicy.skipReason(width: 600, height: 60, recognitionOn: true, forced: false) == ImageOCRPolicy.belowSizeThreshold)
        #expect(ImageOCRPolicy.skipReason(width: 600, height: 60, recognitionOn: true, forced: true) == nil)
        #expect(ImageOCRPolicy.skipReason(width: 1000, height: 800, recognitionOn: false, forced: false) == ImageOCRPolicy.recognitionOff)
    }

    @Test("A two-frame TIFF is read frame by frame, each with its own locator")
    func multiFrameTIFF() async throws {
        let a = try #require(Fixture.textImage("Frame one", width: 400, height: 200, fontSize: 60))
        let b = try #require(Fixture.textImage("Frame two", width: 400, height: 200, fontSize: 60))
        let tiff = Fixture.encode([a, b], type: "public.tiff")
        let ocr = RecordingOCR(regions: ["a line"])
        let doc = try await ImageStructuralParser(ocr: ocr).parse(data: tiff, filename: "fax.tiff", type: .tiff,
                                                                  logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(ocr.regionCalls == 2)
        let lines = doc.blocks.filter { $0.kind == .paragraph }
        #expect(lines.compactMap(\.locator.page) == [1, 2])
        #expect(PageOutcomeLedger.records(fromMetadata: doc.metadata).map(\.outcome) == [.recognized, .recognized])
        if case .int(let n)? = doc.metadata["pageCount"]?.value { #expect(n == 2) } else { Issue.record("no page count") }
    }

    @Test("Orientation boxes map back to the stored image frame")
    func orientedBoxes() {
        let box = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.1)
        let up = OrientedBox.storedFrame(box, orientation: .up)
        #expect(abs(up.minX - box.minX) < 1e-9 && abs(up.minY - box.minY) < 1e-9
                && abs(up.width - box.width) < 1e-9 && abs(up.height - box.height) < 1e-9)
        let down = OrientedBox.storedFrame(box, orientation: .down)
        #expect(abs(down.minX - 0.6) < 1e-9 && abs(down.minY - 0.7) < 1e-9)
        let right = OrientedBox.storedFrame(box, orientation: .right)
        #expect(abs(right.width - 0.1) < 1e-9 && abs(right.height - 0.3) < 1e-9, "a quarter turn swaps width and height")
    }

    // MARK: 4. Fixed values are not measured

    @Test("Fixed 0.6 / 0.7 values are marked not measured and are not shown as accuracy")
    func fixedConfidenceNotMeasured() async throws {
        let doc = try await parsePDF(Fixture.headingOverScan(), ocr: RecordingOCR(regions: ["R-731 INR 12450.00"]))
        let recognised = try #require(doc.blocks.first { $0.extractionMethod == .ocr })
        #expect(recognised.extractionConfidence == ReadingConfidenceBasis.pdfRecognizedPage)
        #expect(!recognised.confidenceIsMeasured)
        let provenance = ExtractionProvenance(kind: .recognized, method: .ocr, sourceVersionID: nil, blockID: nil, reader: nil, readerVersion: nil,
                                              engine: nil, extractedAt: nil, runRecordedForPassage: true, language: nil, confidence: 0.6, coverage: nil)
        #expect(!provenance.lines.contains { $0.contains("60") })
        #expect(provenance.lines.contains { $0.contains("not measured") })
    }

    // MARK: 5. Office pictures

    @Test("A picture in a Word file is listed with its place and read as its own document (D11); an EMF stays unexamined")
    func docxPictureUnexamined() async throws {
        var z = ZIPArchiveWriter()
        z.addFile(path: "[Content_Types].xml", text: #"<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>"#)
        z.addFile(path: "word/document.xml", text: """
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" \
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" \
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><w:body>\
        <w:p><w:r><w:t>Receipt attached below.</w:t></w:r></w:p>\
        <w:p><w:r><w:drawing><a:graphic><a:graphicData><a:blip r:embed="rId7"/></a:graphicData></a:graphic></w:drawing></w:r></w:p>\
        </w:body></w:document>
        """)
        z.addFile(path: "word/_rels/document.xml.rels", text: """
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
        <Relationship Id="rId7" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/image1.png"/>\
        </Relationships>
        """)
        let picture = try png(width: 200, height: 100, text: "R-731")
        z.addFile(path: "word/media/image1.png", data: picture)
        let doc = try await DocxStructuralParser().parse(data: z.build(), filename: "letter.docx", type: .docx,
                                                         logicalSourceID: UUID(), sourceVersionID: UUID())
        let images = doc.blocks.filter { $0.kind == .image }
        #expect(images.count == 1, "placed once, not again as unplaced media")
        let image = try #require(images.first)
        // Format coverage D11 (2026-12-21): the picture is read as its own document (the loader takes it out).
        if case .string(let e)? = image.attributes["examination"]?.value { #expect(e == OfficeEmbeddedImages.readAsOwnDocument) } else { Issue.record("no examination mark") }
        if case .string(let r)? = image.attributes["readAs"]?.value { #expect(r == "letter.docx picture 1.png") } else { Issue.record("no readAs") }
        if case .string(let t)? = image.attributes["target"]?.value { #expect(t == "word/media/image1.png") } else { Issue.record("no target") }
        #expect(image.locator.paragraphIndex != nil)
        #expect(doc.blocks.contains { $0.rawText == "Receipt attached below." })
        #expect(!doc.warnings.contains { $0.code == "docx.embedded_images_unexamined" })
        #expect(doc.extractionStatus == .complete)

        // The same place holding an EMF (a kind text recognition does not read): unexamined, counted, partial.
        var e = ZIPArchiveWriter()
        e.addFile(path: "[Content_Types].xml", text: #"<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>"#)
        e.addFile(path: "word/document.xml", text: """
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" \
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" \
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><w:body>\
        <w:p><w:r><w:t>Receipt attached below.</w:t></w:r></w:p>\
        <w:p><w:r><w:drawing><a:graphic><a:graphicData><a:blip r:embed="rId7"/></a:graphicData></a:graphic></w:drawing></w:r></w:p>\
        </w:body></w:document>
        """)
        e.addFile(path: "word/_rels/document.xml.rels", text: """
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
        <Relationship Id="rId7" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/image1.emf"/>\
        </Relationships>
        """)
        e.addFile(path: "word/media/image1.emf", data: Data(repeating: 1, count: 300))
        let emf = try await DocxStructuralParser().parse(data: e.build(), filename: "letter.docx", type: .docx,
                                                         logicalSourceID: UUID(), sourceVersionID: UUID())
        let emfImage = try #require(emf.blocks.first { $0.kind == .image })
        #expect(emfImage.attributes["examination"] == AnyCodable(.string("unexamined")))
        #expect(emfImage.attributes["notReadReason"] == AnyCodable(.string(OfficeEmbeddedImages.Disposition.kindNotRead)))
        #expect(emf.warnings.contains { $0.code == "docx.embedded_images_unexamined" && $0.severity == .warning })
        #expect(emf.extractionStatus == .partial)
    }

    @Test("Sheet pictures are found through the drawing with their anchor cell")
    func xlsxSheetPictures() throws {
        let files: [String: String] = [
            "xl/worksheets/_rels/sheet1.xml.rels": """
            <Relationships><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing1.xml"/></Relationships>
            """,
            "xl/drawings/drawing1.xml": """
            <xdr:wsDr><xdr:twoCellAnchor><xdr:from><xdr:col>2</xdr:col><xdr:row>4</xdr:row></xdr:from><xdr:pic><xdr:blipFill><a:blip r:embed="rId3"/></xdr:blipFill></xdr:pic></xdr:twoCellAnchor></xdr:wsDr>
            """,
            "xl/drawings/_rels/drawing1.xml.rels": """
            <Relationships><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image1.png"/></Relationships>
            """
        ]
        let pictures = try XLSXStructuralParser.sheetPictures(sheetPath: "xl/worksheets/sheet1.xml", entries: Array(files.keys)) { name in
            Data((files[name] ?? "").utf8)
        }
        #expect(pictures.count == 1)
        #expect(pictures.first?.target == "xl/media/image1.png")
        #expect(pictures.first.map { XLSXStructuralParser.cellName(column: $0.anchor?.column ?? -1, row: $0.anchor?.row ?? -1) } == "C5")
    }

    // MARK: 6. AI rescue page range (mock provider, no network)

    private static func report(pages: Int) -> SourceReadingReport {
        SourceReadingReport(sourceVersionID: UUID(), filename: "scan.pdf", pageCount: pages,
                            pages: (1...pages).map { PageReadingStatus(page: $0, state: .noTextFound, blockCount: 0, lowestConfidence: nil) },
                            limit: nil, structuralState: nil)
    }

    @Test("A request for page 41 sends page 41 only; pages 1–40 are listed as outside the chosen pages")
    func rescuePage41Only() async throws {
        let plan = ScanRescue.plan(totalPages: 45, range: 41...41)
        #expect(plan.pages == [41])
        #expect(plan.omitted.filter { $0.reason == .outsideRange }.map(\.page) == Array(1...40) + Array(42...45))
        let draw: (CGContext) -> Void = { ctx in Fixture.drawText("p", in: ctx, at: CGPoint(x: 72, y: 700), size: 12) }
        let bytes = Fixture.pdf(pages: Array(repeating: draw, count: 45))
        let images = ScanRescue.pageImages(bytes: bytes, isPDF: true, pages: plan.pages).map { (page: $0.page, image: $0.image) }
        let sentLabels = OSAllocatedUnfairLock<[String]>(initialState: [])
        let run = await ScanRescue.run(images: images) { batch in
            sentLabels.withLock { $0 += batch.map(\.label) }
            return "=== page 41 ===\nReceipt R-731"
        }
        #expect(sentLabels.withLock { $0 } == ["page 41"], "nothing of pages 1–40 is resent")
        #expect(run.texts == [41: "Receipt R-731"])
        #expect(run.counts == AIPageReadingPlan.ReadingCounts(sent: 1, returned: 1, usable: 1, reviewed: 0))
        let doc = ScanRescue.document(original: URL(fileURLWithPath: "/x/scan.pdf"), originalSHA256: "abc", provider: "Mock", model: "mock",
                                      plan: plan, run: run, at: Date(timeIntervalSince1970: 0))
        #expect(doc.contains("Pages sent: page 41 of 45"))
        #expect(doc.contains("Not sent — pages 1–40, 42–45: outside the chosen pages"))
        #expect(doc.contains("1 page sent · 1 returned · 1 usable · 0 reviewed"))
    }

    @Test("Sent, returned, usable and reviewed stay separate; a failed batch lists its pages")
    func rescueCountsSeparate() async {
        let images: [(page: Int, image: OutboundImage)] = (1...5).map { (page: $0, image: OutboundImage(mediaType: "image/jpeg", data: Data([1]), label: "page \($0)")) }
        let run = await ScanRescue.run(images: images) { batch in
            if batch.contains(where: { $0.label == "page 5" }) { throw URLError(.timedOut) }
            return "=== page 1 ===\nText one\n=== page 2 ===\n\n=== page 3 ===\nText three"
        }
        #expect(run.counts.sent == 5 && run.counts.returned == 3 && run.counts.usable == 2 && run.counts.reviewed == 0)
        #expect(run.failedPages.sorted() == [4, 5])
        #expect(AIPageReadingPlan.ReadingCounts.of(sent: [1, 2, 3], replies: [1: "a", 2: "", 3: "c"], reviewed: [1, 2]).reviewed == 1,
                "only a usable page can be counted as reviewed")
    }

    @Test("The case reading plan continues at 61 after 60, never resending 1–60; a chosen range is honoured")
    func planContinuation() {
        let r = Self.report(pages: 100)
        let first = AIPageReadingPlan.select(report: r, level: .full, alreadyRead: [])
        #expect(first.pages == Array(1...60))
        #expect(first.continuesAt == 61)
        #expect(first.omitted.map(\.page) == Array(61...100) && first.omitted.allSatisfy { $0.reason == .nextPass })
        let second = AIPageReadingPlan.select(report: r, level: .full, alreadyRead: Set(first.pages))
        #expect(second.pages == Array(61...100))
        #expect(second.continuesAt == nil)
        #expect(second.omitted.filter { $0.reason == .alreadyRead }.map(\.page) == Array(1...60))
        let one = AIPageReadingPlan.select(report: r, level: .full, alreadyRead: [], range: 41...41)
        #expect(one.pages == [41])
        #expect(one.omissionSummary == ["pages 1–40, 42–100: outside the chosen pages"])
        #expect(AIPageReadingPlan.pages(report: r, level: .full, alreadyRead: []) == first.pages, "the existing entry point is unchanged")
    }
}

#endif