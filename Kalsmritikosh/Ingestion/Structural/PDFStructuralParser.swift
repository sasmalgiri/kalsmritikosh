//
//  PDFStructuralParser.swift
//  Kalsmritikosh
//
//  A3 — PDF into structured EvidenceBlocks with PER-PAGE locators. Each page's
//  native text layer is split into paragraphs (one .paragraph block per
//  paragraph, page + paragraphIndex locator, extractionMethod .native). Pages
//  whose native layer is empty OR mojibake (broken CMap / reversed font
//  encoding — same detector the legacy PDFLoader proved) fall back to rendering
//  the page and OCRing it: those blocks are flagged extractionMethod .ocr with a
//  lower extractionConfidence so the ledger can down-weight them. Real engine
//  (PDFKit + Vision), no placeholder; word-level bboxes are a later refinement
//  (the OCREngine boundary currently yields lines, not boxes).
//
//  W3 (owner 2026-12-18, OCR brief §2 rows 3–4) — a page with plausible native text is no longer taken as fully read
//  before its pictures are examined: picture areas the text does not cover (and, for sparse text, drawn content outside
//  it) are recognised region by region (PDFPageInspector); a recognised line repeating the native words in the same
//  place is suppressed, a line where the native words differ is kept as a separate conflicting reading. Every page gets
//  an explicit outcome (PageReadingOutcome, recorded as "pageOutcomes" metadata), reconciled against the page count;
//  zero recognised words is "no text detected", never a blank page unless blankness is established.
//

import Foundation
import os
import CryptoKit
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

public nonisolated struct PDFStructuralParser: StructuralParser {
    public nonisolated var supportedTypes: Set<SourceType> { [.pdf] }
    public nonisolated var parserName: String { "pdf-pdfkit" }
    /// W4-1 — version "2" while "Improved text recognition" is on: scanned pages are OCR'd at 300 dpi
    /// instead of 144 dpi. The version change lets the existing re-processing path re-read each
    /// scanned PDF exactly once (bytes re-verified; changed output activated only if not worse).
    // Unified path IN-15 (owner 2026-11-22, round 2) — not tested yet. Bumped (logistics rows on scanned tables) so older PDFs refresh.
    // W3 (2026-12-18) — bumped again: picture areas under native text are read and pages carry outcomes.
    // D3 (2026-12-21) — bumped (to numbers neither setting used before): Hindi and Arabic text layers are checked, and a
    // broken one is read from the page picture, so PDFs read before are read again once.
    public nonisolated var parserVersion: String { ProductModuleFlags.isEnabled(.ocrUpgrade) ? "7" : "6" }

    private let ocr: any OCREngine

    public nonisolated init(ocr: any OCREngine) {
        self.ocr = ocr
    }

    public func parse(
        data: Data,
        filename: String,
        type: SourceType,
        logicalSourceID: UUID,
        sourceVersionID: UUID
    ) async throws -> ParsedDocument {
        let documentID = UUID()
        let hash = StructuralDigest.sha256(data)   // Speed PERF-24 (owner 2026-11-23) — not tested yet: the intake digest when these are its bytes

        #if canImport(PDFKit)
        guard let document = PDFDocument(data: data) else {
            return Self.empty(documentID, logicalSourceID, sourceVersionID, filename, hash, [
                ParserWarning(severity: .error, code: "pdf.unreadable", message: "PDFKit could not open the document.")
            ], .corrupt)
        }
        // IN-09 — a password-protected PDF opens LOCKED: its pages have no text and render blank, so reading
        // on would report an EMPTY document. Owner-only protection opens with an empty user password; anything
        // else needs the investigator's password (ProtectedSourceUnlockService) and is reported as such.
        if document.isLocked, !document.unlock(withPassword: "") {
            return Self.empty(documentID, logicalSourceID, sourceVersionID, filename, hash, [
                ParserWarning(severity: .error, code: "pdf.password_required",
                              message: "The PDF is password-protected; enter its password to read it. The original is kept unchanged.")
            ], .encrypted)
        }

        var blocks: [EvidenceBlock] = []
        var ordinal = 0
        var ocrPages = 0
        // W3 (2026-12-18) — every expected page gets an explicit outcome; a page whose object never came back is
        // reconciled as "page missing", never skipped silently.
        var recorded: [Int: PageOutcomeRecord] = [:]
        let fixed = ReadingConfidenceBasis.fixedAttribute

        // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet: pages are read in concurrent page
        // ranges (each range on its own PDFDocument over the same bytes), OCR per page bounded by the OCR
        // stage; blocks are then built in page order exactly as the one-page loop built them.
        let engine = ocr
        let reads = await PDFPageRanges.mapPages(document: document, source: .data(data)) { page, _ in
            await Self.readPage(page, ocr: engine)
        }
        for index in 0..<document.pageCount {
            guard let read = reads[index] else { continue }
            let pageNumber = index + 1
            let native = read.native
            recorded[pageNumber] = PageOutcomeRecord(page: pageNumber, outcome: read.outcome, methods: read.methods, detail: read.detail)

            if let paragraphs = read.nativeParagraphs {
                for (p, np) in paragraphs.enumerated() {
                    let para = np.text
                    let box = np.box
                    blocks.append(EvidenceBlock(
                        documentID: documentID, sourceVersionID: sourceVersionID, ordinal: ordinal,
                        kind: .paragraph, rawText: para,
                        locator: SourceLocator(page: pageNumber, boundingBox: box, paragraphIndex: p),
                        extractionMethod: .native
                    ))
                    ordinal += 1
                }
                // W3 — text recognised in a picture area of the same page, one block per line with its place on the
                // page. A line repeating the native text in the same place was suppressed (never concatenated); a line
                // whose place holds DIFFERENT native words is kept as a separate, conflicting reading for review.
                if !read.regionLines.isEmpty { ocrPages += 1 }
                for (i, line) in read.regionLines.enumerated() {
                    var attrs = fixed
                    attrs["readingRole"] = AnyCodable(.string(line.nativeText == nil ? "recognizedRegion" : "conflictingReading"))
                    if let n = line.nativeText { attrs["nativeReading"] = AnyCodable(.string(n)) }
                    if let o = line.orientation { attrs["orientation"] = AnyCodable(.string(o)) }
                    attrs.merge(read.languageAttributes) { a, _ in a }
                    blocks.append(EvidenceBlock(
                        documentID: documentID, sourceVersionID: sourceVersionID, ordinal: ordinal,
                        kind: .paragraph, rawText: line.text,
                        locator: SourceLocator(page: pageNumber, boundingBox: line.rect.map { PDFBoxMath.array($0) },
                                               paragraphIndex: paragraphs.count + i),
                        extractionMethod: .ocr, extractionConfidence: ReadingConfidenceBasis.pdfRecognizedPage,
                        attributes: attrs
                    ))
                    ordinal += 1
                }
                continue
            }

            // Native layer missing or garbled → render + OCR this page.
            #if canImport(PDFKit)   // the Mac and iPhone/iPad (2026-12-29: Mac-only before)
            let ocrText = read.ocrText
            let ocrGrid = read.ocrGrid
            // D2 (2026-12-21) — the languages the page was read in (and a wrong-language suspicion) on its OCR blocks.
            var ocrFixed = fixed
            ocrFixed.merge(read.languageAttributes) { a, _ in a }
            if !ocrText.isEmpty || !ocrGrid.isEmpty {
                ocrPages += 1
                for (p, para) in Self.paragraphize(ocrText).enumerated() {
                    blocks.append(EvidenceBlock(
                        documentID: documentID, sourceVersionID: sourceVersionID, ordinal: ordinal,
                        kind: .paragraph, rawText: para,
                        locator: SourceLocator(page: pageNumber, paragraphIndex: p),
                        extractionMethod: .ocr, extractionConfidence: ReadingConfidenceBasis.pdfRecognizedPage,
                        attributes: ocrFixed
                    ))
                    ordinal += 1
                }
                // C-6b — a genuinely tabular scanned page yields .table +
                // per-row .tableRow blocks (the image parser's exact shape):
                // every structured-row consumer sees the scan as it sees a CSV.
                if !ocrGrid.isEmpty {
                    let columnCount = ocrGrid.map(\.count).max() ?? 0
                    var tableAttributes: [String: AnyCodable] = ["rowCount": AnyCodable(.int(Int64(ocrGrid.count))),
                                                                 "columnCount": AnyCodable(.int(Int64(columnCount)))]
                    tableAttributes.merge(ocrFixed) { a, _ in a }
                    // Unified path IN-15 (owner 2026-11-22, round 2) — not tested yet. Logistics forms (Type-1 / Type-2) in
                    // scanned PDF pages carry their labelled, merged-column-filled rows too, as images already do.
                    if let mapped = LogisticsTableMapper.map(ocrGrid) {
                        tableAttributes["logisticsKind"] = AnyCodable(.string(mapped.kind.rawValue))
                        tableAttributes["logisticsHeaders"] = AnyCodable(.array(mapped.headers.map { .string($0) }))
                        tableAttributes["logisticsRows"] = AnyCodable(.array(mapped.rows.map { .array($0.map { .string($0) }) }))
                    }
                    let tableBlock = EvidenceBlock(
                        documentID: documentID, sourceVersionID: sourceVersionID, ordinal: ordinal,
                        kind: .table,
                        rawText: "Table: \(ocrGrid.count) rows × \(columnCount) columns",
                        locator: SourceLocator(page: pageNumber),
                        extractionMethod: .ocr, extractionConfidence: ReadingConfidenceBasis.recognizedLineOrTable,
                        attributes: tableAttributes
                    )
                    blocks.append(tableBlock)
                    ordinal += 1
                    for (r, row) in ocrGrid.enumerated() {
                        let padded = row + Array(repeating: "", count: max(0, columnCount - row.count))
                        var rowAttributes: [String: AnyCodable] = ["row": AnyCodable(.int(Int64(r))),
                                                                   "cells": AnyCodable(.array(padded.map { .string($0) }))]
                        rowAttributes.merge(ocrFixed) { a, _ in a }
                        blocks.append(EvidenceBlock(
                            documentID: documentID, sourceVersionID: sourceVersionID,
                            parentBlockID: tableBlock.id,
                            ordinal: ordinal, kind: .tableRow,
                            rawText: padded.joined(separator: " | "),
                            locator: SourceLocator(page: pageNumber, row: r),
                            extractionMethod: .ocr, extractionConfidence: ReadingConfidenceBasis.recognizedLineOrTable,
                            attributes: rowAttributes
                        ))
                        ordinal += 1
                    }
                }
                if read.keepsBrokenNative && !native.isEmpty {
                    // D3 — the broken text layer, kept (ranked garbled) beside the reading that replaces it.
                    var keptAttributes = fixed
                    keptAttributes["readingRole"] = AnyCodable(.string("brokenTextLayer"))
                    blocks.append(EvidenceBlock(
                        documentID: documentID, sourceVersionID: sourceVersionID, ordinal: ordinal,
                        kind: .paragraph, rawText: native,
                        locator: SourceLocator(page: pageNumber, paragraphIndex: Self.paragraphize(ocrText).count),
                        extractionMethod: .native, extractionConfidence: ReadingConfidenceBasis.garbledTextKept,
                        attributes: keptAttributes
                    ))
                    ordinal += 1
                }
            } else if !native.isEmpty {
                // OCR failed too — keep the (garbled) native text so the page is
                // at least tracked and never silently dropped, flagged low.
                blocks.append(EvidenceBlock(
                    documentID: documentID, sourceVersionID: sourceVersionID, ordinal: ordinal,
                    kind: .paragraph, rawText: native,
                    locator: SourceLocator(page: pageNumber, paragraphIndex: 0),
                    extractionMethod: .native, extractionConfidence: ReadingConfidenceBasis.garbledTextKept,
                    attributes: fixed
                ))
                ordinal += 1
            }
            // Otherwise nothing was read: the page's outcome (render failed, recognition failed, no text detected, or
            // an established blank page) is recorded above and becomes its warning below.
            #endif
        }

        // W3 — expected pages reconciled against what came back; each page that needs review carries its warning.
        // Only an established blank page is informational; "no text detected", a picture that gave no text, a skipped,
        // failed or missing page all keep the document from being "complete" (the pages that were read stay faithful).
        let records = PageOutcomeLedger.reconcile(expectedPages: document.pageCount, recorded: recorded)
        let warnings = records.compactMap { PageOutcomeLedger.warning(prefix: "pdf", $0) }
        let status = PageOutcomeLedger.status(hasContent: !blocks.isEmpty, records: records)
        var metadata: [String: AnyCodable] = [
            "pageCount": AnyCodable(.int(Int64(document.pageCount))),
            "ocrPagesUsed": AnyCodable(.int(Int64(ocrPages)))
        ]
        metadata.merge(PageOutcomeLedger.metadata(records)) { a, _ in a }
        return ParsedDocument(
            id: documentID, logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID,
            filename: filename, detectedType: .pdf, mimeType: "application/pdf",
            contentHash: hash,
            metadata: metadata,
            blocks: blocks, warnings: warnings, extractionStatus: status
        )
        #else
        return Self.empty(documentID, logicalSourceID, sourceVersionID, filename, hash, [
            ParserWarning(severity: .error, code: "pdf.no_pdfkit", message: "PDFKit unavailable on this platform.")
        ], .unsupported)
        #endif
    }

    /// One page's reading (PERF-19: computed inside a page-range task).
    struct NativeParagraph: Sendable { let text: String; let box: [Double]? }
    /// W3 — a line recognised in a picture area of a page that has native text (page space box when known).
    struct RegionLine: Sendable, Equatable {
        let text: String
        let rect: CGRect?
        /// The native words in the same place when they differ (a conflicting reading); nil for new text.
        let nativeText: String?
        let orientation: String?
    }
    struct PageRead: Sendable {
        var native: String
        /// The page's paragraphs with their boxes when the native layer is used; nil when it was OCR'd.
        var nativeParagraphs: [NativeParagraph]?
        var ocrText: String = ""
        var ocrGrid: [[String]] = []
        var recognitionFailed = false
        /// W3 — recognised lines from picture areas not covered by the native text (native pages only).
        var regionLines: [RegionLine] = []
        /// W3 — what was established about the page.
        var outcome: PageReadingOutcome = .nativeText
        var methods: [String] = ["native"]
        var detail: String?
        /// D2 — what the page's recognised text was read in (`OCRLanguageReport.attributes`; empty when nothing was).
        var languageAttributes: [String: AnyCodable] = [:]
        /// D3 — the page's native layer was broken (or disagreed with the page's reading): the recognised text stands for the
        /// page, and the native text is kept beside it, marked garbled, never dropped.
        var keepsBrokenNative = false
    }

    #if canImport(PDFKit)
    static func readPage(_ page: PDFPage, ocr: any OCREngine) async -> PageRead {
        let native = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // D3 (2026-12-21) — a Hindi or Arabic text layer can be extracted broken (dropped vowel signs, shaped Arabic
        // glyphs) and still look plausible. An Indic layer is checked against one reading of the page in its script; a
        // broken layer is read from the page picture (whose reading goes to review) and the native text is kept beside it.
        var layer = PDFPageInspector.NativeLayer.trusted
        if !native.isEmpty { layer = PDFPageInspector.nativeLayer(native, supported: Self.readerLanguages) }
        #if canImport(PDFKit)   // the Mac and iPhone/iPad (2026-12-29: Mac-only before)
        if case .crossCheck(let language) = layer {
            let checked = await recognizeWholePage(page, native: native, ocr: ocr, language: language)
            if PDFPageInspector.indicLayersAgree(native: native, recognized: checked.ocrText) {
                layer = .trusted
            } else {
                return brokenLayerRead(checked, native: native)
            }
        }
        if case .broken(let language?) = layer {
            let recognised = await recognizeWholePage(page, native: native, ocr: ocr, language: language)
            if !recognised.ocrText.isEmpty || !recognised.ocrGrid.isEmpty { return brokenLayerRead(recognised, native: native) }
            return recognised
        }
        #endif
        if case .broken(nil) = layer {
            // No reader on this Mac reads the script: the native text is kept, marked garbled, for a person to check.
            var read = PageRead(native: native, nativeParagraphs: nil)
            read.outcome = .garbledUnresolved
            read.detail = "noReaderForScript"
            return read
        }
        // W3 — the plausibility check applies to short text too (a heading of a few words can be garbled).
        if !native.isEmpty && !PDFPageInspector.looksImplausible(native) {
            // PAR-004 — resolve each paragraph's page-region box for exact-highlight
            // citations. Best-effort: a nil box just omits the region (page still cited).
            let pageString = page.string ?? native
            var searchStart = pageString.startIndex
            var out: [NativeParagraph] = []
            for para in paragraphize(native) {
                out.append(NativeParagraph(text: para, box: paragraphBox(para, in: pageString, from: &searchStart, page: page)))
            }
            var read = PageRead(native: native, nativeParagraphs: out)
            #if canImport(PDFKit)   // the Mac and iPhone/iPad (2026-12-29: Mac-only before)
            await readUncoveredRegions(page, native: native, ocr: ocr, into: &read)
            #endif
            return read
        }
        #if canImport(PDFKit)   // the Mac and iPhone/iPad (2026-12-29: Mac-only before)
        return await recognizeWholePage(page, native: native, ocr: ocr, language: nil)
        #else
        var read = PageRead(native: native, nativeParagraphs: nil, methods: [])
        read.outcome = native.isEmpty ? .recognitionSkipped : .garbledUnresolved
        read.detail = native.isEmpty ? "noRecognizerOnThisPlatform" : nil
        return read
        #endif
    }

    /// D3 — the languages this Mac's page reader reads (a script it does not read cannot be checked or re-read).
    static var readerLanguages: Set<String> {
        #if canImport(Vision)
        return VisionOCR.supportedLanguages
        #else
        return []
        #endif
    }

    /// D3 — a page whose native layer is broken (or disagrees with the page's reading): the reading is the page's text
    /// (its blocks are recognised text, registered for review), and the native layer is kept beside it, marked garbled.
    static func brokenLayerRead(_ recognised: PageRead, native: String) -> PageRead {
        var read = recognised
        read.keepsBrokenNative = true
        read.detail = "brokenTextLayer"
        return read
    }

    #if canImport(PDFKit)   // the Mac and iPhone/iPad (2026-12-29: Mac-only before)
    /// The page rendered and recognised as a whole (no usable native layer). `language`: read in this language first (D3:
    /// the script of the page's own text layer), then the case's and this Mac's languages.
    static func recognizeWholePage(_ page: PDFPage, native: String, ocr: any OCREngine, language: String?) async -> PageRead {
        var read = PageRead(native: native, nativeParagraphs: nil, methods: [])
        // N8 — this page's own recognitions, not the process-wide count.
        let pageTally = VisionPerform.Tally()
        let languageReport = OCRLanguageReport()
        let languages: [String] = language.map { [$0] + ReadingLanguages.caseLanguages } ?? []
        let result: PageRecognition = await OCRLanguageReport.collecting(languageReport) {
            await VisionPerform.tallying(pageTally) { () async -> PageRecognition in
                if languages.isEmpty { return await renderAndOCR(page: page, ocr: ocr) }
                return await ReadingLanguages.reading(in: languages) { await renderAndOCR(page: page, ocr: ocr) }
            }
        }
        read.languageAttributes = languageReport.attributes
        read.ocrText = result.text
        read.ocrGrid = result.grid
        read.recognitionFailed = pageTally.failed > 0
        if !result.text.isEmpty || !result.grid.isEmpty {
            read.outcome = .recognized
            read.methods = ["ocr"]
        } else if !native.isEmpty {
            read.outcome = .garbledUnresolved
            read.methods = ["native"]
            read.detail = !result.rendered ? "renderFailed" : (read.recognitionFailed ? "recognitionFailed" : nil)
        } else if !result.rendered {
            read.outcome = .renderFailed
        } else if read.recognitionFailed {
            read.outcome = .recognitionFailed
        } else {
            // A page is called empty only when that is established: no picture on it and nothing drawn. Zero words from
            // the recogniser alone is "no text detected" (a grey box, a photograph, faint handwriting).
            let blank = PDFPageInspector.rasterRegions(of: page).isEmpty
                && (PDFPageInspector.inkFraction(page: page, excluding: []) ?? 1) <= 0.0002
            read.outcome = blank ? .emptyPage : .noTextDetected
        }
        return read
    }

    /// W3 — a page with plausible native text: find picture areas the text does not cover (or, for sparse text, drawn
    /// content outside it), recognise each area with its own orientation search, and keep only what the native text
    /// does not already hold in the same place.
    static func readUncoveredRegions(_ page: PDFPage, native: String, ocr: any OCREngine, into read: inout PageRead) async {
        let lines = PDFPageInspector.nativeLines(of: page)
        let pageBox = page.bounds(for: .mediaBox)
        var regions = PDFPageInspector.uncoveredRasterRegions(raster: PDFPageInspector.rasterRegions(of: page),
                                                              nativeRects: lines.map(\.rect), pageBox: pageBox)
        var sparseInk = false
        if regions.isEmpty, native.count < PDFPageInspector.sparseTextBelow,
           let ink = PDFPageInspector.inkFraction(page: page, excluding: lines.map(\.rect)),
           ink >= PDFPageInspector.inkFractionForRecognition {
            regions = [pageBox]
            sparseInk = true
        }
        guard !regions.isEmpty else { return }
        let dpi: CGFloat = ProductModuleFlags.isEnabled(.ocrUpgrade) ? 300 : 144
        let tally = VisionPerform.Tally()
        var renderFailed = false, unreadPicture = false
        var kept: [RegionLine] = []
        let languageReport = OCRLanguageReport()
        for region in regions {
            guard let png = PDFPageInspector.renderRegionPNG(page: page, region: region, dpi: dpi) else {
                renderFailed = true
                continue
            }
            defer { SecureStaging.remove(png.directory) }
            let reading = await OCRLanguageReport.collecting(languageReport) {
                await VisionPerform.tallying(tally) { await ocr.recognizeRegion(at: png.url) }
            }
            var regionHadText = false
            for (i, line) in reading.lines.enumerated() {
                let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }
                regionHadText = true
                let rect = reading.boxesKnown ? PDFPageInspector.pageRect(normalized: line.boundingBox, in: region) : nil
                let orientation = i < reading.orientations.count ? reading.orientations[i] : nil
                // Overlapping regions can read the same line twice: kept once.
                let mine = PDFPageInspector.comparable(text)
                if kept.contains(where: { PDFPageInspector.comparable($0.text) == mine
                    && ($0.rect == nil || rect == nil || OrientedBox.sharedFraction($0.rect ?? .zero, rect ?? .zero) >= 0.3) }) { continue }
                switch PDFPageInspector.classify(text, rect: rect, nativeLines: lines, nativeText: native) {
                case .duplicate: continue
                case .new: kept.append(RegionLine(text: text, rect: rect, nativeText: nil, orientation: orientation))
                case .conflict(let nativeText):
                    kept.append(RegionLine(text: text, rect: rect, nativeText: nativeText, orientation: orientation))
                }
            }
            if !regionHadText, !sparseInk, PDFPageInspector.isSubstantial(region, pageBox: pageBox) { unreadPicture = true }
        }
        read.regionLines = kept
        if !kept.isEmpty { read.languageAttributes = languageReport.attributes }
        read.recognitionFailed = tally.failed > 0
        if !kept.isEmpty { read.methods = ["native", "ocr"] }
        if tally.failed > 0 {
            read.outcome = .recognitionFailed
            read.detail = "pictureArea"
        } else if renderFailed {
            read.outcome = .renderFailed
            read.detail = "pictureArea"
        } else if unreadPicture {
            read.outcome = .visualOnly
        } else {
            read.outcome = kept.isEmpty ? .nativeText : .nativeAndRecognized
        }
    }
    #endif
    #endif

    private static func empty(_ id: UUID, _ logical: UUID, _ version: UUID, _ filename: String,
                              _ hash: String, _ warnings: [ParserWarning], _ status: ExtractionStatus) -> ParsedDocument {
        ParsedDocument(id: id, logicalSourceID: logical, sourceVersionID: version, filename: filename,
                       detectedType: .pdf, contentHash: hash, blocks: [], warnings: warnings, extractionStatus: status)
    }

    /// PAR-004 — the [x, y, w, h] locator box (page points) for a paragraph, found by
    /// locating its text in the page string and unioning the PDFKit character bounds over
    /// its range. nil when the range can't be resolved. `#if` so tests can run the pure
    /// math even where PDFKit char bounds aren't exercised.
    #if canImport(PDFKit)
    static func paragraphBox(_ paragraph: String, in pageString: String,
                             from searchStart: inout String.Index, page: PDFPage) -> [Double]? {
        guard let r = pageString.range(of: paragraph, range: searchStart..<pageString.endIndex) else { return nil }
        searchStart = r.upperBound
        let ns = NSRange(r, in: pageString)
        guard ns.length > 0 else { return nil }
        // Sample up to a few character bounds across the range (first, quartiles, last)
        // and union — enough to bound the paragraph without O(n) per-char calls.
        let offsets = PDFBoxMath.sampleOffsets(location: ns.location, length: ns.length, samples: 6)
        var rects: [CGRect] = []
        for o in offsets {
            let b = page.characterBounds(at: o)
            if b.width > 0 || b.height > 0 { rects.append(b) }
        }
        guard let u = PDFBoxMath.union(rects) else { return nil }
        return PDFBoxMath.array(u)
    }
    #endif

    /// Split page text into paragraphs on blank-line boundaries, keeping single
    /// newlines inside a paragraph. Falls back to the whole page as one block.
    static func paragraphize(_ text: String) -> [String] {
        let parts = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? [] : parts
    }

    #if canImport(PDFKit)
    /// Render a page upright (PDFKit's own rasterizer honors /Rotate) and OCR it.
    /// Mirrors the legacy PDFLoader render path; a tabular grid is appended when
    /// the page is genuinely a table.
    /// W3: `rendered` is false when the page could not be rendered or staged (a render failure, not a blank page).
    typealias PageRecognition = (text: String, grid: [[String]], rendered: Bool)

    private static func renderAndOCR(page: PDFPage, ocr: any OCREngine) async -> PageRecognition {
        let bounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = ProductModuleFlags.isEnabled(.ocrUpgrade) ? 300.0 / 72.0 : 2.0
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        guard size.width > 1, size.height > 1 else { return ("", [], false) }
        let image = page.thumbnail(of: size, for: .mediaBox)

        #if canImport(AppKit)
        let pngData: Data? = image.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?.representation(using: .png, properties: [:])
        #else
        let pngData: Data? = image.pngData()   // iPhone/iPad: the same page picture (scanned PDFs were not read there, 2026-12-29)
        #endif
        guard let png = pngData else {
            KalsmritikoshLog.ingestion.error("PDF page not rendered for recognition")
            return ("", [], false)
        }
        // ALCOA ALC-15 (as the PDF loader) — the page image is staged owner-only and removed after recognition.
        let stage: URL
        do { stage = try SecureStaging.makeDirectory("ocrpage-") } catch {
            KalsmritikoshLog.ingestion.error("OCR page image not staged: \(error.localizedDescription, privacy: .private)")
            return ("", [], false)
        }
        defer { SecureStaging.remove(stage) }
        let tmp = stage.appendingPathComponent("page.png")
        do { try SecureStaging.write(png, to: tmp) } catch {
            KalsmritikoshLog.ingestion.error("OCR page image not written: \(error.localizedDescription, privacy: .private)")
            return ("", [], false)
        }

        // C-6b — the grid returns STRUCTURED, not flattened to TSV prose:
        // the caller emits .table/.tableRow blocks (the same shape the image
        // parser and the CSV path produce), so a scanned bank statement is as
        // first-class to DataLab / Fund Flow / the transaction pack as a CSV.
        let printed = (await ocr.recognizePrinted(at: tmp)).joined(separator: "\n")
        let grid = await ocr.recognizeTable(at: tmp)
        let columnCount = grid.map(\.count).max() ?? 0
        guard grid.count >= 2, columnCount >= 2 else { return (printed, [], true) }
        return (printed, grid, true)
    }
    #endif
}
