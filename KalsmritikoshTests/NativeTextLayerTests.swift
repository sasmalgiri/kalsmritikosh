//
//  NativeTextLayerTests.swift
//  KalsmritikoshTests
//
//  Format coverage D3 (owner 2026-12-21, "fix all") — born-digital Hindi and Arabic PDFs gave a broken text layer
//  (dropped vowel signs; shaped Arabic glyphs with ASCII fragments) that was reported as good native text, with no review
//  prompt, on the Mac and in the phone reader. These tests hold: the broken layers are seen (Arabic presentation forms
//  with dotless letters; Indic consonants without any positional sign), a well-formed Indic layer is cross-checked against
//  a reading in its script and kept when the two agree, a script no reader on this Mac reads is kept marked garbled, the
//  Mac and phone tests agree, and on the corpus the IN/SA native PDFs are read from the page picture (keys found, the page
//  queued in "Scan readings to check", the broken layer kept beside it) while the JP/CN native PDFs stay native and are
//  not queued; the phone reader reads the IN/SA pages from their picture for review.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(AppKit)
import AppKit
#endif
@testable import Kalsmritikosh

@Suite("D3 — complex-script PDF text layers: broken layers are seen, Indic layers cross-checked")
struct NativeTextLayerTests {
    static let supported: Set<String> = ["en-US", "hi-IN", "mr-IN", "ar-SA", "ja-JP", "zh-Hans"]
    static let goodHindi = "राजेश कुमार वर्मा ने सुनीता देवी को ₹1,25,000 का भुगतान किया।"
    /// The corpus PDF's text layer of the same line (Core Text dropped ु, ी, ि, ्).
    static let brokenHindi = "राजेश क मार वमा ने सनता देव को ₹1,25,000 का भगतान कया। मामला संा दनांक"
    static let brokenArabic = "إٮ(ﺼﺎل دڡ\" ﻊ\nرڡ.ﻢ اﻟڡ.ﻀٮ(ﺔ 9241-SA\nاﻟٮ.ﺎريﺦ: 2026/07/09"
    static let goodArabic = "دفع خالد العتيبي مبلغ 15,000 ريال سعودي إلى شركة النخيل للتجارة."
    /// Bengali with all signs dropped (no reader for Bengali on this Mac).
    static let brokenBengali = "পরদরশন কর মমল সখয রজশ কমর বরম সনত দব"

    static func pdfText(_ file: String) -> String {
        #if canImport(PDFKit)
        guard let doc = PDFDocument(url: FormatCorpus.folder.appendingPathComponent(file)) else { return "" }
        return (0..<doc.pageCount).compactMap { doc.page(at: $0)?.string }.joined(separator: "\n")
        #else
        return ""
        #endif
    }

    @Test("Arabic shaped glyphs with dot fragments are broken; logical Arabic is not")
    func arabic() {
        #expect(PDFPageInspector.arabicLayerLooksBroken(Self.brokenArabic))
        #expect(!PDFPageInspector.arabicLayerLooksBroken(Self.goodArabic))
        #expect(PDFPageInspector.nativeLayer(Self.brokenArabic, supported: Self.supported) == .broken(language: "ar-SA"))
        #expect(PDFPageInspector.nativeLayer(Self.goodArabic, supported: Self.supported) == .trusted)
    }

    @Test("Indic: signs dropped is broken; a well-formed layer is cross-checked; no reader for the script keeps it")
    func indic() {
        #expect(PDFPageInspector.nativeLayer(Self.brokenHindi, supported: Self.supported) == .broken(language: "hi-IN"))
        #expect(PDFPageInspector.nativeLayer(Self.goodHindi, supported: Self.supported) == .crossCheck(language: "hi-IN"))
        #expect(PDFPageInspector.nativeLayer(Self.brokenBengali, supported: Self.supported) == .broken(language: nil))
        #expect(PDFPageInspector.nativeLayer("প্রদর্শনী ক রাজেশ কুমার", supported: Self.supported) == .trusted)
        // Latin, CJK and short Indic words are left alone.
        #expect(PDFPageInspector.nativeLayer("Payment voucher IN-4417 for Sunita Devi", supported: Self.supported) == .trusted)
        #expect(PDFPageInspector.nativeLayer("山田太郎は佐藤花子に¥350,000を支払った。", supported: Self.supported) == .trusted)
        #expect(PDFPageInspector.nativeLayer("सं", supported: Self.supported) == .trusted)
    }

    @Test("A native Indic layer agrees with a close reading and not with a broken one")
    func agreement() {
        let reading = "राजेश कुमार वर्मा ने सुनीता देवी को ₹1,25,000 का भुगतान किया"
        #expect(PDFPageInspector.indicLayersAgree(native: Self.goodHindi, recognized: reading))
        #expect(PDFPageInspector.indicLayersAgree(native: Self.goodHindi, recognized: "राजेश कुमार वर्मा ने सुनीता देवी को का भुगतान कीया"))
        #expect(!PDFPageInspector.indicLayersAgree(native: "राजेश क मार वमा ने सनता देव को ₹1,25,000 का भगतान कया।", recognized: reading))
        // A reading with none of the script's letters cannot judge the layer.
        #expect(PDFPageInspector.indicLayersAgree(native: Self.goodHindi, recognized: "Payment voucher"))
    }

    @Test("The corpus PDFs: IN/SA layers are broken, JP/CN trusted; the phone test says the same")
    func corpusLayers() {
        let mac = { (f: String) in PDFPageInspector.nativeLayer(Self.pdfText(f), supported: Self.supported) }
        #expect(mac("IN-native.pdf") == .broken(language: "hi-IN"))
        #expect(mac("SA-native.pdf") == .broken(language: "ar-SA"))
        #expect(mac("JP-native.pdf") == .trusted)
        #expect(mac("CN-native.pdf") == .trusted)
        #expect(mac("IN-mixed-native-and-scan.pdf") == .trusted)
        #expect(CaseLocalReader.brokenTextLayerLanguage(Self.pdfText("IN-native.pdf")) == "hi")
        #expect(CaseLocalReader.brokenTextLayerLanguage(Self.pdfText("SA-native.pdf")) == "ar")
        #expect(CaseLocalReader.brokenTextLayerLanguage(Self.pdfText("JP-native.pdf")) == nil)
        #expect(CaseLocalReader.brokenTextLayerLanguage(Self.pdfText("CN-native.pdf")) == nil)
        #expect(CaseLocalReader.brokenTextLayerLanguage(Self.goodHindi) == nil)
        #expect(CaseLocalReader.brokenTextLayerLanguage(Self.goodArabic) == nil)
        #expect(CaseLocalReader.brokenTextLayerLanguage(Self.brokenBengali) == "bn")
    }

    @Test("Without a reader for the script the broken layer is kept, marked garbled, and the page needs review")
    func noReaderKeepsGarbled() async throws {
        #if canImport(PDFKit) && canImport(AppKit)
        let page = try #require(PDFPageInspectorTestPage.page(text: Self.brokenBengali))
        let read = await PDFStructuralParser.readPage(page, ocr: NoReadOCR())
        #expect(read.nativeParagraphs == nil)
        #expect(read.outcome == .garbledUnresolved)
        #expect(read.outcome.needsReview)
        #endif
    }
}

/// An OCR engine that must not be asked (the page is decided without a reading).
private struct NoReadOCR: OCREngine {
    nonisolated var engineID: String { "test.noread" }
    func recognizePrinted(at url: URL) async -> [String] { [] }
    func recognizeHandwritten(at url: URL) async -> [String] { [] }
    func recognizeTable(at url: URL) async -> [[String]] { [] }
}

#if canImport(PDFKit) && canImport(AppKit)
/// A one-page PDF holding `text`, drawn by AppKit (its text layer is the string as given).
enum PDFPageInspectorTestPage {
    static func page(text: String) -> PDFPage? {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        ctx.beginPDFPage(nil)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        (text as NSString).draw(at: CGPoint(x: 40, y: 700), withAttributes: [.font: NSFont.systemFont(ofSize: 14)])
        NSGraphicsContext.restoreGraphicsState()
        ctx.endPDFPage()
        ctx.closePDF()
        return PDFDocument(data: data as Data)?.page(at: 0)
    }
}
#endif

/// The corpus through "Add documents…" and the phone reader.
@MainActor
@Suite("D3 — complex-script native PDFs through Add documents and the phone reader", .serialized)
struct NativeTextLayerCorpusTests {
    static func entry(_ file: String) throws -> FormatCorpusEntry {
        try #require(FormatCorpus.entries.first { $0.file == file })
    }

    @Test("IN/SA native PDFs: read from the page picture, keys found, queued for review, the broken layer kept",
          .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func brokenLayersAreReadAndQueued() async throws {
        for file in ["IN-native.pdf", "SA-native.pdf"] {
            let e = try Self.entry(file)
            let row = try await FormatCorpusTests.measure(e)
            print("D3-MAC \(file) methods=\(row.blockMethods) keys=\(row.keyInText) review=\(row.reviewRows) outcomes=\(row.pageOutcomes)")
            #expect((row.blockMethods["ocr"] ?? 0) > 0, "\(file): the page was read from its picture")
            #expect((row.blockMethods["native"] ?? 0) > 0, "\(file): the broken layer is kept")
            for key in e.expectedKeys { #expect(row.keyInText[key] == true, "\(file): \(key)") }
            #expect(!row.reviewRows.isEmpty, "\(file): the page is queued in Scan readings to check")
        }
    }

    @Test("JP/CN native PDFs stay native and are not queued", .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func cjkStaysNative() async throws {
        for file in ["JP-native.pdf", "CN-native.pdf"] {
            let e = try Self.entry(file)
            let row = try await FormatCorpusTests.measure(e)
            print("D3-CJK \(file) methods=\(row.blockMethods) review=\(row.reviewRows)")
            #expect((row.blockMethods["ocr"] ?? 0) == 0, "\(file): not read from the picture")
            #expect(row.reviewRows.isEmpty, "\(file): nothing queued")
            for key in e.expectedKeys { #expect(row.keyInText[key] == true, "\(file): \(key)") }
        }
    }

    @Test("Phone reader: the IN/SA pages are read from their picture for review; JP stays its own text",
          .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func phone() async throws {
        let reader = CaseLocalReader(pages: VisionPageRecognizer(), speech: nil)
        for file in ["IN-native.pdf", "SA-native.pdf"] {
            let e = try Self.entry(file)
            let results = await reader.readings(FormatCorpus.folder.appendingPathComponent(file), kind: .file, language: "und", pages: nil)
            let ocr = results.filter { $0.method == "ocr" }
            print("D3-PHONE \(file) \(results.map { "\($0.method)/\($0.status) segs=\($0.segments.count) review=\($0.needsReview)" })")
            #expect(!ocr.isEmpty && ocr.allSatisfy(\.needsReview), "\(file): read from its picture, for review")
            let text = ocr.flatMap(\.segments).map(\.text).joined(separator: "\n")
            #expect(FormatCorpus.contains(text, e.expectedKeys[0]), "\(file): \(e.expectedKeys[0])")
            #expect(CaseLocalReader.pdfText(try Data(contentsOf: FormatCorpus.folder.appendingPathComponent(file))).status != .read)
        }
        let jp = await reader.readings(FormatCorpus.folder.appendingPathComponent("JP-native.pdf"), kind: .file, language: "und", pages: nil)
        #expect(jp.allSatisfy { $0.method == "pdfText" && $0.status == .read })
    }
}
#endif
