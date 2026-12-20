//
//  ImageStructuralParser.swift
//  Kalsmritikosh
//
//  A3 — image (PNG/JPG/HEIC/TIFF/WEBP) into structured EvidenceBlocks via
//  Vision OCR. Emits one .image container block (pixel dimensions in
//  attributes) plus one .paragraph block per recognized printed line — each
//  flagged extractionMethod .ocr with a line locator — and, when the image is
//  genuinely tabular, a .table block with .tableRow children carrying cells.
//  Real engine (Apple Vision via the injected OCREngine), no placeholder;
//  word-level bounding boxes are a later refinement (the OCREngine boundary
//  yields lines/grids, not per-word boxes).
//
//  W3 (owner 2026-12-18) — each frame of a multi-frame image is read with its own locator; a policy skip is reported as
//  "skipped by policy" (with "Read anyway"), separately from "attempted, no text"; lines are read per orientation; the
//  0.7 values are fixed working values marked "not measured".
//

import Foundation
import CryptoKit
#if canImport(ImageIO)
import ImageIO
import os
#endif

public nonisolated struct ImageStructuralParser: StructuralParser {
    public nonisolated var supportedTypes: Set<SourceType> { [.png, .jpg, .heic, .tiff, .webp] }
    public nonisolated var parserName: String { "image-vision-ocr" }
    /// "2" — W3 (2026-12-18): every frame of a multi-frame image, per-orientation lines, policy skips reported.
    public nonisolated var parserVersion: String { "2" }

    private let ocr: any OCREngine
    /// W3 — read even when a policy would skip it (the person's "Read anyway").
    private let forceRead: Bool

    public nonisolated init(ocr: any OCREngine, forceRead: Bool = false) {
        self.ocr = ocr
        self.forceRead = forceRead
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

        // OCR needs a file URL; write to a temp file with the original extension
        // so ImageIO/Vision can decode the container.
        let ext = (filename as NSString).pathExtension.isEmpty ? "img" : (filename as NSString).pathExtension
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("kalsmritikosh-imgstruct-\(UUID().uuidString).\(ext)")
        // S17 (PERF-08); deep dive 2026-11-14 batch 1 — the space is reserved while the copy exists.
        let scratch = try DiskSpaceCheck.reserveScratch(Int64(data.count), for: "a file being read")
        defer { scratch.release() }
        try data.write(to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }

        var blocks: [EvidenceBlock] = []
        var ordinal = 0

        // Image container block with pixel dimensions when available.
        var imageAttrs: [String: AnyCodable] = ["mime": AnyCodable(.string(Self.mime(type)))]
        var pxW = 0, pxH = 0
        var frameCount = 1
        #if canImport(ImageIO)
        let source = CGImageSourceCreateWithURL(tmp as CFURL, nil)
        if let src = source {
            frameCount = max(1, CGImageSourceGetCount(src))
            if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any] {
                if let w = props[kCGImagePropertyPixelWidth as String] as? Int {
                    pxW = w
                    imageAttrs["pixelWidth"] = AnyCodable(.int(Int64(w)))
                }
                if let h = props[kCGImagePropertyPixelHeight as String] as? Int {
                    pxH = h
                    imageAttrs["pixelHeight"] = AnyCodable(.int(Int64(h)))
                }
            }
        }
        #endif
        // W3 (owner 2026-12-18, OCR brief §2 row 5) — a multi-frame image (a multi-page TIFF fax or scan) is read frame
        // by frame, each frame with its own locator (page N = frame N); only the first frame used to be read.
        if frameCount > 1 { imageAttrs["frameCount"] = AnyCodable(.int(Int64(frameCount))) }
        // PERF.4 — OCR triage: skip tiny images (tracking pixels, spacers, UI icons, social badges); they flood email
        // archives. W3 — the skip is reported as "skipped by policy", separately from "attempted, no text", and the
        // person can ask to read the image anyway (`forceRead`, or ImageOCRForceRead for this content): a long narrow
        // strip below the threshold can hold an ID.
        let forced = forceRead || ImageOCRForceRead.isRequested(contentHash: hash)
        let recognitionOn = FeatureFlags.ocrDuringIngestValue()
        // The container block tracks that an image exists (+ its dimensions), but
        // its rawText is intentionally EMPTY: the filename is not document content
        // and must not leak into chunks/FTS as searchable text (a text-free photo
        // otherwise injected "photo.jpg" as its only "content"). Provenance keeps
        // the name via ParsedDocument.filename and the attributes below.
        imageAttrs["filename"] = AnyCodable(.string(filename))
        if forced { imageAttrs["readAnyway"] = AnyCodable(.bool(true)) }
        let imageBlock = EvidenceBlock(
            documentID: documentID, sourceVersionID: sourceVersionID, ordinal: ordinal,
            kind: .image, rawText: "",
            locator: SourceLocator(), extractionMethod: .native, attributes: imageAttrs
        )
        blocks.append(imageBlock)
        ordinal += 1

        var records: [PageOutcomeRecord] = []
        for frame in 0..<frameCount {
            let pageNumber = frame + 1
            var url = tmp
            var w = pxW, h = pxH
            var stage: URL?
            #if canImport(ImageIO)
            if frameCount > 1 {
                guard let src = source, let cg = CGImageSourceCreateImageAtIndex(src, frame, nil),
                      let written = Self.stagePNG(cg) else {
                    records.append(PageOutcomeRecord(page: pageNumber, outcome: .renderFailed, detail: "frameNotDecoded"))
                    continue
                }
                url = written.url
                stage = written.directory
                w = cg.width
                h = cg.height
            }
            #endif
            defer { if let stage { SecureStaging.remove(stage) } }
            if let reason = ImageOCRPolicy.skipReason(width: w, height: h, recognitionOn: recognitionOn, forced: forced) {
                records.append(PageOutcomeRecord(page: pageNumber, outcome: .recognitionSkipped, detail: reason))
                continue
            }
            // A forced read of a strip below the threshold is enlarged first so the recogniser sees text of a usable size.
            var enlargedStage: URL?
            #if canImport(ImageIO)
            if ImageOCRPolicy.tooSmall(width: w, height: h),
               let src = CGImageSourceCreateWithURL(url as CFURL, nil),
               let cg = CGImageSourceCreateImageAtIndex(src, 0, nil),
               let big = Self.enlarged(cg), let written = Self.stagePNG(big) {
                url = written.url
                enlargedStage = written.directory
            }
            #endif
            defer { if let enlargedStage { SecureStaging.remove(enlargedStage) } }

            // Printed OCR → one paragraph block per line (reading order preserved), each line read in the orientation
            // it reads best (W3: a rotated stamp on an upright scan is read too).
            let tally = VisionPerform.Tally()
            let readURL = url
            // D2 (2026-12-21) — the languages this frame was read in, and whether it looked read in the wrong language,
            // are kept on its blocks for the review row ("Possibly read in the wrong language").
            let languageReport = OCRLanguageReport()
            let reading = await OCRLanguageReport.collecting(languageReport) {
                await VisionPerform.tallying(tally) { await ocr.recognizeRegion(at: readURL) }
            }
            let languageAttributes = languageReport.attributes
            let readLines = reading.lines.enumerated().filter { !$0.element.text.trimmingCharacters(in: .whitespaces).isEmpty }
            let lines = readLines.map(\.element)
            for (i, entry) in readLines.enumerated() {
                let line = entry.element
                var attrs = ReadingConfidenceBasis.fixedAttribute
                attrs.merge(languageAttributes) { a, _ in a }
                if reading.boxesKnown {
                    let b = line.boundingBox
                    attrs["regionNormalized"] = AnyCodable(.array([.double(Double(b.minX)), .double(Double(b.minY)),
                                                                   .double(Double(b.width)), .double(Double(b.height))]))
                }
                if entry.offset < reading.orientations.count {
                    attrs["orientation"] = AnyCodable(.string(reading.orientations[entry.offset]))
                }
                if frameCount > 1 { attrs["frame"] = AnyCodable(.int(Int64(pageNumber))) }
                blocks.append(EvidenceBlock(
                    documentID: documentID, sourceVersionID: sourceVersionID, parentBlockID: imageBlock.id,
                    ordinal: ordinal, kind: .paragraph, rawText: line.text,
                    locator: frameCount > 1 ? SourceLocator(page: pageNumber, line: i) : SourceLocator(line: i),
                    extractionMethod: .ocr, extractionConfidence: ReadingConfidenceBasis.recognizedLineOrTable,
                    attributes: attrs
                ))
                ordinal += 1
            }

            // Table pass — only when genuinely tabular (≥2 rows × ≥2 columns).
            let grid = await OCRLanguageReport.collecting(languageReport) {
                await VisionPerform.tallying(tally) { await ocr.recognizeTable(at: readURL) }
            }
            let columnCount = grid.map(\.count).max() ?? 0
            let tabular = grid.count >= 2 && columnCount >= 2
            if tabular {
                var tableAttributes: [String: AnyCodable] = ["rowCount": AnyCodable(.int(Int64(grid.count))),
                                                             "columnCount": AnyCodable(.int(Int64(columnCount)))]
                tableAttributes.merge(ReadingConfidenceBasis.fixedAttribute) { a, _ in a }
                tableAttributes.merge(languageAttributes) { a, _ in a }
                // Unified path IN-15 (owner 2026-11-22) — not tested yet. A table whose headers are one of
                // the known logistics forms (Type-1 / Type-2) also carries its labelled, merged-column-filled
                // rows beside the raw grid; the raw OCR rows below are kept unchanged as the evidence.
                if let mapped = LogisticsTableMapper.map(grid) {
                    tableAttributes["logisticsKind"] = AnyCodable(.string(mapped.kind.rawValue))
                    tableAttributes["logisticsHeaders"] = AnyCodable(.array(mapped.headers.map { .string($0) }))
                    tableAttributes["logisticsRows"] = AnyCodable(.array(mapped.rows.map { .array($0.map { .string($0) }) }))
                }
                let tableBlock = EvidenceBlock(
                    documentID: documentID, sourceVersionID: sourceVersionID, parentBlockID: imageBlock.id,
                    ordinal: ordinal, kind: .table,
                    rawText: "Table: \(grid.count) rows × \(columnCount) columns",
                    locator: frameCount > 1 ? SourceLocator(page: pageNumber) : SourceLocator(),
                    extractionMethod: .ocr, extractionConfidence: ReadingConfidenceBasis.recognizedLineOrTable,
                    attributes: tableAttributes
                )
                blocks.append(tableBlock)
                ordinal += 1
                for (r, row) in grid.enumerated() {
                    let padded = row + Array(repeating: "", count: max(0, columnCount - row.count))
                    var rowAttributes: [String: AnyCodable] = ["row": AnyCodable(.int(Int64(r))),
                                                               "cells": AnyCodable(.array(padded.map { .string($0) }))]
                    rowAttributes.merge(ReadingConfidenceBasis.fixedAttribute) { a, _ in a }
                    rowAttributes.merge(languageAttributes) { a, _ in a }
                    blocks.append(EvidenceBlock(
                        documentID: documentID, sourceVersionID: sourceVersionID, parentBlockID: tableBlock.id,
                        ordinal: ordinal, kind: .tableRow, rawText: padded.joined(separator: " | "),
                        locator: frameCount > 1 ? SourceLocator(page: pageNumber, row: r) : SourceLocator(row: r),
                        extractionMethod: .ocr, extractionConfidence: ReadingConfidenceBasis.recognizedLineOrTable,
                        attributes: rowAttributes
                    ))
                    ordinal += 1
                }
            }
            let outcome: PageReadingOutcome = (!lines.isEmpty || tabular) ? .recognized
                : (tally.failed > 0 ? .recognitionFailed : .noTextDetected)
            records.append(PageOutcomeRecord(page: pageNumber, outcome: outcome, methods: outcome == .recognized ? ["ocr"] : [],
                                             detail: forced ? "readAnyway" : nil))
        }

        // Every frame accounted for; an image with no text read (skipped, nothing detected, failed) is partial — the
        // container block always tracks it.
        let reconciled = PageOutcomeLedger.reconcile(expectedPages: frameCount, recorded: Dictionary(records.map { ($0.page, $0) }) { a, _ in a })
        let noun = frameCount > 1 ? "Frame" : "Image"
        let warnings = reconciled.compactMap { PageOutcomeLedger.warning(prefix: "image", $0, noun: noun) }
        let status: ExtractionStatus = reconciled.contains { $0.outcome.needsReview } ? .partial : .complete
        var metadata = PageOutcomeLedger.metadata(reconciled)
        if frameCount > 1 { metadata["pageCount"] = AnyCodable(.int(Int64(frameCount))) }
        return ParsedDocument(
            id: documentID, logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID,
            filename: filename, detectedType: type, mimeType: Self.mime(type),
            contentHash: hash, metadata: metadata, blocks: blocks, warnings: warnings, extractionStatus: status
        )
    }

    #if canImport(ImageIO)
    /// A frame (or an enlarged strip) as a PNG in an owner-only staging folder; the caller removes `directory`.
    static func stagePNG(_ image: CGImage) -> (url: URL, directory: URL)? {
        let directory: URL
        do { directory = try SecureStaging.makeDirectory("imgframe-") } catch {
            KalsmritikoshLog.ingestion.error("Image frame not staged: \(error.localizedDescription, privacy: .private)")
            return nil
        }
        let url = directory.appendingPathComponent("frame.png")
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            SecureStaging.remove(directory)
            return nil
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            KalsmritikoshLog.ingestion.error("Image frame not written")
            SecureStaging.remove(directory)
            return nil
        }
        return (url, directory)
    }

    /// A strip below the size threshold scaled up (shorter side to at least 128 pixels, at most 4×) on white.
    static func enlarged(_ image: CGImage) -> CGImage? {
        let shorter = CGFloat(min(image.width, image.height))
        guard shorter > 0 else { return nil }
        let factor = min(4, max(1, 128 / shorter))
        let w = Int((CGFloat(image.width) * factor).rounded()), h = Int((CGFloat(image.height) * factor).rounded())
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }
    #endif

    private static func mime(_ type: SourceType) -> String {
        switch type {
        case .png:  return "image/png"
        case .jpg:  return "image/jpeg"
        case .heic: return "image/heic"
        case .tiff: return "image/tiff"
        case .webp: return "image/webp"
        default:    return "application/octet-stream"
        }
    }
}
