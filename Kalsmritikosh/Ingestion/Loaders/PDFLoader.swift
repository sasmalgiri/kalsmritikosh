//
//  PDFLoader.swift
//  Kalsmritikosh
//
//  PDFKit-backed text extraction with per-page OCR fallback. Pages whose
//  native text is empty are rendered to NSImage and handed to VisionOCR.
//

import Foundation
import os
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

public nonisolated struct PDFLoader: Ingestor {
    public let supportedTypes: Set<SourceType> = [.pdf]
    // PDFKit is CPU-bound; the OCR fallback hits the NE but the
    // dominant path on clean digital PDFs is pure parsing.
    public let primaryLane: ResourceLane = .cpu
    private let ocr: any OCREngine

    public nonisolated init(ocr: any OCREngine) {
        self.ocr = ocr
    }

    public func ingest(fileAt url: URL, type: SourceType) async throws -> KnowledgeObject {
        #if canImport(PDFKit)
        guard let document = PDFDocument(url: url) else {
            throw IngestorError.unreadable(url, underlying: nil)
        }
        // A4 (module .passwordProtectedFiles) — an encrypted PDF opens LOCKED. Many
        // are owner-only encrypted and unlock with an EMPTY user password; try that
        // first. If it stays locked it needs a real password → classify it as
        // passwordProtected (tracked, not a silent parse failure) instead of
        // producing empty text. Module OFF ⇒ old behaviour (locked → empty → error).
        if document.isLocked, KnowledgeModuleFlags.isEnabled(.passwordProtectedFiles) {
            if !document.unlock(withPassword: "") {
                throw IngestorError.passwordProtected(url)
            }
        }
        var combined = ""
        var pageOffsets: [Int] = []
        var ocrPagesUsed = 0
        var failedRecognitions = 0
        // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet: pages are read in concurrent page
        // ranges (each range on its own PDFDocument), OCR per page bounded by the OCR stage; the text is
        // put together in page order exactly as the one-page loop did.
        let engine = ocr
        let pages = await PDFPageRanges.mapPages(document: document, source: .url(url)) { page, index in
            await Self.readPage(page, index: index, ocr: engine)
        }
        for index in 0..<document.pageCount {
            guard let read = pages[index] else { continue }
            pageOffsets.append(combined.count)
            if !read.text.isEmpty {
                combined.append(read.text)
                if !read.text.hasSuffix("\n") { combined.append("\n") }
            }
            if read.ocrUsed { ocrPagesUsed += 1 }
            failedRecognitions += read.failedRecognitions
        }

        // A document with no readable character is reported as empty, never saved as a silent,
        // searchless knowledge object (the caller records the error; the file stays listed).
        if combined.rangeOfCharacter(from: .alphanumerics) == nil {
            // Text recognition itself failed (not a page without text): say so, so the file is listed
            // with the real reason and "Read again" can succeed once the Mac is less busy.
            #if canImport(Vision)
            if Task.isCancelled { throw CancellationError() }
            let failed = failedRecognitions
            if failed > 0 {
                throw IngestorError.parseFailure(url, reason: "text recognition failed on \(failed) page(s) — the Mac may have been busy; use Read again in Sources ▸ Needs attention")
            }
            #endif
            throw IngestorError.empty(url)
        }

        return KnowledgeObject(
            sourceFile: url,
            sourceType: type,
            content: combined,
            metadata: [
                "filename": AnyCodable(.string(url.lastPathComponent)),
                "pageCount": AnyCodable(.int(Int64(document.pageCount))),
                "ocrPagesUsed": AnyCodable(.int(Int64(ocrPagesUsed)))
            ]
        )
        #else
        throw IngestorError.unsupportedType(type)
        #endif
    }

    /// Heuristic mojibake detector — flags PDF page text that's
    /// technically non-empty but has been mangled by a reversed font
    /// encoding or broken CMap. PDFKit returns characters from real
    /// Unicode blocks (so the per-letter checks pass), but the WORDS
    /// don't form real text — they're scrambled letter sequences that
    /// hit no common bigrams in any natural language.
    ///
    /// Six independent signals are computed; if 2+ trigger, the text
    /// is flagged. This keeps false positives low on bilingual or
    /// non-English real text (Cyrillic prose, Devanagari prose, short
    /// English forms) while reliably catching observed Final POA.pdf
    /// extracts where the font CMap is broken.
    static func looksLikeMojibake(_ text: String) -> Bool {
        guard text.count >= 40 else { return false }
        var totalChars = 0
        var letters = 0
        var uppercaseLetters = 0
        var readableLetters = 0
        var tokenCount = 0
        var shortTokens = 0  // 1-2 chars
        var hasLatinInToken = false
        var hasCyrillicInToken = false
        var mixedScriptTokens = 0
        var currentTokenLength = 0
        var inToken = false

        let lower = text.lowercased()

        for ch in text {
            if ch.isWhitespace || ch.isNewline {
                if inToken {
                    tokenCount += 1
                    if currentTokenLength <= 2 { shortTokens += 1 }
                    if hasLatinInToken && hasCyrillicInToken { mixedScriptTokens += 1 }
                }
                inToken = false
                hasLatinInToken = false
                hasCyrillicInToken = false
                currentTokenLength = 0
                totalChars += 1
                continue
            }
            inToken = true
            currentTokenLength += 1
            totalChars += 1
            if ch.isLetter {
                letters += 1
                if ch.isUppercase { uppercaseLetters += 1 }
                for scalar in ch.unicodeScalars {
                    let v = scalar.value
                    if (0x0041...0x007A).contains(v) || (0x00C0...0x024F).contains(v) {
                        readableLetters += 1
                        hasLatinInToken = true
                        break
                    }
                    if (0x0900...0x0D7F).contains(v) {  // Devanagari / Bengali / Tamil / Gujarati / etc.
                        readableLetters += 1
                        break
                    }
                    if (0x0400...0x04FF).contains(v) {  // Cyrillic
                        readableLetters += 1
                        hasCyrillicInToken = true
                        break
                    }
                }
            }
        }
        if inToken {
            tokenCount += 1
            if currentTokenLength <= 2 { shortTokens += 1 }
            if hasLatinInToken && hasCyrillicInToken { mixedScriptTokens += 1 }
        }
        guard totalChars > 0, letters > 0, tokenCount > 0 else { return false }

        let letterDensity = Double(letters) / Double(totalChars)
        let readableRatio = Double(readableLetters) / Double(letters)
        let uppercaseRatio = Double(uppercaseLetters) / Double(letters)
        let shortTokenRatio = Double(shortTokens) / Double(tokenCount)

        // Common bigrams across Latin, Cyrillic, Devanagari. Real text in
        // any of these scripts hits dozens; mojibake hits a handful.
        let bigramSet: Set<String> = [
            "th", "he", "in", "er", "an", "re", "on", "at", "en", "es",
            "or", "is", "of", "to", "ng", "ed", "nd", "ha", "se", "le",
            "ст", "но", "то", "на", "по", "ра", "ко", "ро", "ен", "ни",
            "की", "के", "का", "है", "हो", "ने", "मे", "से", "और", "जा"
        ]
        // Substring search rather than char[i..i+1] indexing: Devanagari
        // grapheme clusters ("की" = क + ी combining) count as ONE Swift
        // Character, so the Array(lower) approach never finds Hindi
        // bigrams and false-positives Hindi prose as mojibake.
        var bigramHits = 0
        for bigram in bigramSet {
            var searchRange = lower.startIndex..<lower.endIndex
            while let found = lower.range(of: bigram, range: searchRange) {
                bigramHits += 1
                searchRange = found.upperBound..<lower.endIndex
            }
        }
        let bigramDensity = Double(bigramHits) / Double(max(1, totalChars))

        var signals = 0
        if mixedScriptTokens >= 1 { signals += 1 }
        if letterDensity < 0.45 { signals += 1 }
        if readableRatio < 0.7 { signals += 1 }
        if uppercaseRatio > 0.6 { signals += 1 }
        if shortTokenRatio > 0.4 { signals += 1 }
        if bigramDensity < 0.025 { signals += 1 }
        // Require 3 corroborating signals so isolated quirks (a Hindi-only
        // page that happens to have many 2-char words, an all-caps invoice
        // header) don't trigger false positives. Final POA's page 1
        // ("JADIGUL ОЙ АІДИІ qтБ32-9 УВИТА ЧІ СИ ЗТА АНАН ...") hits 4-5.
        return signals >= 3
    }

    /// One page's contribution (PERF-19: computed inside a page-range task).
    struct PageRead: Sendable {
        var text: String
        var ocrUsed: Bool
        var failedRecognitions: Int
    }

    #if canImport(PDFKit)
    /// The native text of a page, or its recognised text when the native layer is empty or garbled.
    static func readPage(_ page: PDFPage, index: Int, ocr: any OCREngine) async -> PageRead {
        let nativeText = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // Trigger OCR when the native text layer is empty OR when it
        // looks like mojibake (PDFs with reversed font encoding or
        // broken CMaps return non-empty but unreadable strings like
        // "JADIGUL ОЙ АІДИІ" / "qтБ32-9" — observed on Final POA.pdf).
        // W3 (owner 2026-12-18) — the garbling check covers short text too (`looksLikeMojibake` alone passes anything
        // under 40 characters), and plausible native text no longer ends the page: picture areas it does not cover (a
        // scanned body under a typed heading, a stamp) are recognised, and only lines the native text does not already
        // hold in the same place are added — never a duplicate amount; a different reading of the same place is kept,
        // labelled, beside the native text for review.
        #if canImport(PDFKit) && canImport(Vision)
        // D3 (2026-12-21) — a broken Hindi or Arabic text layer (or an Indic layer the page's reading in its script does
        // not confirm) is replaced by the page's reading; the native text follows it, labelled, never dropped.
        if !nativeText.isEmpty, let replaced = await brokenLayerReading(page, index: index, native: nativeText, ocr: ocr) {
            let text = replaced.text + "\n[The page's own text layer, which reads differently:] " + nativeText
            return PageRead(text: text, ocrUsed: true, failedRecognitions: replaced.failed)
        }
        #endif
        if !nativeText.isEmpty && !PDFPageInspector.looksImplausible(nativeText) {
            #if canImport(PDFKit)   // the Mac and iPhone/iPad (2026-12-29: Mac-only before)
            var probe = PDFStructuralParser.PageRead(native: nativeText, nativeParagraphs: [])
            await PDFStructuralParser.readUncoveredRegions(page, native: nativeText, ocr: ocr, into: &probe)
            let failed = probe.recognitionFailed ? 1 : 0
            guard !probe.regionLines.isEmpty else {
                return PageRead(text: nativeText, ocrUsed: false, failedRecognitions: failed)
            }
            var text = nativeText
            for line in probe.regionLines {
                if let differing = line.nativeText {
                    text += "\n[Recognised in a picture on this page; the page text there reads “\(differing)”] \(line.text)"
                } else {
                    text += "\n" + line.text
                }
            }
            return PageRead(text: text, ocrUsed: true, failedRecognitions: failed)
            #else
            return PageRead(text: nativeText, ocrUsed: false, failedRecognitions: 0)
            #endif
        }
        #if canImport(PDFKit)   // the Mac and iPhone/iPad (2026-12-29: Mac-only before)
        // OCR output with no letter or digit (a table pass that returned separators only, a
        // recogniser that returned nothing readable) is no text (held-out chronology 10,
        // 2026-10-29: two PDFs came back as empty knowledge objects with no error).
        #if canImport(Vision)
        // N8 — this page's own recognitions (not the process-wide count another file can move).
        let tally = VisionPerform.Tally()
        var ocrText = await VisionPerform.tallying(tally) { await renderAndOCR(page: page, index: index, ocr: ocr) }
        let failed = tally.failed
        #else
        var ocrText = await renderAndOCR(page: page, index: index, ocr: ocr)
        let failed = 0
        #endif
        if ocrText.rangeOfCharacter(from: .alphanumerics) == nil { ocrText = "" }
        if !ocrText.isEmpty { return PageRead(text: ocrText, ocrUsed: true, failedRecognitions: failed) }
        // OCR failed too — keep the mojibake so the file is at least
        // tracked and downstream search-by-filename still works.
        return PageRead(text: nativeText, ocrUsed: false, failedRecognitions: failed)
        #else
        return PageRead(text: nativeText, ocrUsed: false, failedRecognitions: 0)
        #endif
    }
    #endif

    #if canImport(PDFKit) && canImport(Vision)
    /// D3 — the page's reading in the script of its text layer when that layer is broken, or (an Indic layer) when the
    /// reading does not confirm it; nil when the native layer stands (trusted, confirmed, no reader for its script, or the
    /// reading found no text).
    static func brokenLayerReading(_ page: PDFPage, index: Int, native: String, ocr: any OCREngine) async -> (text: String, failed: Int)? {
        let layer = PDFPageInspector.nativeLayer(native, supported: PDFStructuralParser.readerLanguages)
        let language: String
        var crossCheck = false
        switch layer {
        case .trusted, .broken(language: nil):
            return nil
        case .crossCheck(let l):
            language = l
            crossCheck = true
        case .broken(language: let l?):
            language = l
        }
        let tally = VisionPerform.Tally()
        let languages = [language] + ReadingLanguages.caseLanguages
        let recognised = await VisionPerform.tallying(tally) { () async -> String in
            await ReadingLanguages.reading(in: languages) { await renderAndOCR(page: page, index: index, ocr: ocr) }
        }
        guard recognised.rangeOfCharacter(from: .alphanumerics) != nil else { return nil }
        if crossCheck && PDFPageInspector.indicLayersAgree(native: native, recognized: recognised) { return nil }
        return (recognised, tally.failed)
    }
    #endif

    #if canImport(PDFKit)
    private static func renderAndOCR(page: PDFPage, index: Int, ocr: any OCREngine) async -> String {
        // Render UPRIGHT via PDFKit's own rasterizer. The previous manual
        // NSImage.lockFocus() path applied an extra vertical flip on top of
        // lockFocus's already-y-up context, so the page was drawn mirrored /
        // upside-down and Vision OCR'd mirror text — reversed words
        // ("Agent" → "tnegA") and Cyrillic misreads (observed on
        // Final POA.pdf, a scanned image-only PDF). `thumbnail(of:for:)`
        // renders correctly and honors the page's /Rotate.
        let bounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = 2.0
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        guard size.width > 1, size.height > 1 else { return "" }
        let image = page.thumbnail(of: size, for: .mediaBox)

        #if canImport(AppKit)
        let pngData: Data? = image.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?.representation(using: .png, properties: [:])
        #else
        let pngData: Data? = image.pngData()   // iPhone/iPad: the same page picture (2026-12-29)
        #endif
        guard let png = pngData else {
            return ""
        }
        // ALCOA ALC-15 — the page image is staged owner-only in the vault staging area and removed securely after OCR.
        let stage: URL
        do { stage = try SecureStaging.makeDirectory("ocrpage-") } catch {
            KalsmritikoshLog.ingestion.error("OCR page image not staged: \(error.localizedDescription, privacy: .private)")
            return ""
        }
        defer { SecureStaging.remove(stage) }
        let tmp = stage.appendingPathComponent("page.png")
        do { try SecureStaging.write(png, to: tmp) } catch {
            KalsmritikoshLog.ingestion.error("OCR page image not written: \(error.localizedDescription, privacy: .private)")
            return ""
        }

        let printed = (await ocr.recognizePrinted(at: tmp)).joined(separator: "\n")
        // Table pass (ocr-table-pipeline port) for scanned/image-only PDF
        // pages: append a tab-separated grid when the page is genuinely
        // tabular. Keeps printed reading-order text as the base. Deterministic.
        let grid = await ocr.recognizeTable(at: tmp)
        let columnCount = grid.map(\.count).max() ?? 0
        guard grid.count >= 2, columnCount >= 2 else { return printed }
        let tsv = grid.map { $0.joined(separator: "\t") }.joined(separator: "\n")
        let base = printed.trimmingCharacters(in: .whitespacesAndNewlines)
        return base.isEmpty ? tsv : "\(base)\n\n[TABLE]\n\(tsv)"
    }
    #endif
}
