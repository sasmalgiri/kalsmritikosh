//
//  ImageLoader.swift
//  Kalsmritikosh
//
//  Real Vision-backed OCR runs at ingest time. The OCRExpert can re-OCR
//  later for specialized table/form passes, but the baseline text lands
//  immediately so retrieval has something to index.
//

import Foundation
#if canImport(ImageIO)
import ImageIO
#endif

public nonisolated struct ImageLoader: Ingestor {
    public let supportedTypes: Set<SourceType> = [.png, .jpg, .heic, .tiff, .webp]
    public let primaryLane: ResourceLane = .neuralEngine // Vision OCR runs on the NE
    private let ocr: any OCREngine

    public nonisolated init(ocr: any OCREngine) {
        self.ocr = ocr
    }

    public func ingest(fileAt url: URL, type: SourceType) async throws -> KnowledgeObject {
        var meta: [String: AnyCodable] = [
            "filename": AnyCodable(.string(url.lastPathComponent)),
            "loader": AnyCodable(.string("ocr:\(ocr.engineID)"))
        ]

        // Format coverage D7 (2026-12-21): a zero-byte picture is an empty file, and bytes no picture decoder opens are not
        // a picture — neither is kept as "[image: no text recognized]" (the import fails with the file's own reason).
        let byteCount = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value
        if byteCount == 0 { throw IngestorError.empty(url) }
        var pxW = 0, pxH = 0
        var frameCount = 1
        #if canImport(ImageIO)
        let source = CGImageSourceCreateWithURL(url as CFURL, nil)
        if source.map({ CGImageSourceGetCount($0) == 0 || CGImageSourceGetStatus($0) == .statusUnknownType || CGImageSourceGetStatus($0) == .statusInvalidData }) ?? true {
            throw IngestorError.unreadable(url, underlying: NSError(
                domain: "Kalsmritikosh.ImageLoader", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "the bytes are not a picture this Mac can open"]))
        }
        if let src = source {
            frameCount = max(1, CGImageSourceGetCount(src))
            if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any] {
                if let width = props[kCGImagePropertyPixelWidth as String] as? Int {
                    pxW = width
                    meta["pixelWidth"] = AnyCodable(.int(Int64(width)))
                }
                if let height = props[kCGImagePropertyPixelHeight as String] as? Int {
                    pxH = height
                    meta["pixelHeight"] = AnyCodable(.int(Int64(height)))
                }
            }
        }
        #endif

        // PERF.4 — OCR triage: skip tiny tracking-pixel/icon/spacer images (no
        // readable evidence; they flood email archives). Known dims below the
        // threshold → skip OCR; unknown dims fail open to OCR.
        // OCR is the dominant ingest cost (Vision serializes on the NE); skip
        // when OCR-during-ingest is off, or for tiny images.
        // W3 (2026-12-18) — a skip is recorded as "skipped by policy" with its reason (not as "no text"), and the
        // person's "Read anyway" for this content (ImageOCRForceRead) reads it whatever its size.
        let recognitionOn = FeatureFlags.ocrDuringIngestValue()
        var forced = false
        if !recognitionOn || ImageOCRPolicy.tooSmall(width: pxW, height: pxH) || frameCount > 1,
           let bytes = try? Data(contentsOf: url, options: .mappedIfSafe) {
            forced = ImageOCRForceRead.isRequested(contentHash: StructuralDigest.sha256(bytes))
        }

        var content: String
        var lineCount = 0
        if frameCount > 1 {
            // OCR acceptance pack 2026-12-20 (input 08) — a multi-frame image (a two-page TIFF fax or scan) is read frame
            // by frame, as the structural parser reads it; the recogniser given the file alone reads only its first frame,
            // so frame 2's receipt was missing from the searchable text. Frames are kept in order, a blank line apart.
            meta["frameCount"] = AnyCodable(.int(Int64(frameCount)))
            var parts: [String] = []
            var skipped: [String] = []
            #if canImport(ImageIO)
            for frame in 0..<frameCount {
                guard let src = source, let cg = CGImageSourceCreateImageAtIndex(src, frame, nil) else {
                    skipped.append("frame \(frame + 1): not decoded")
                    continue
                }
                if let reason = ImageOCRPolicy.skipReason(width: cg.width, height: cg.height, recognitionOn: recognitionOn, forced: forced) {
                    skipped.append("frame \(frame + 1): \(reason)")
                    continue
                }
                guard let staged = ImageStructuralParser.stagePNG(cg) else {
                    skipped.append("frame \(frame + 1): not staged")
                    continue
                }
                let read = await Self.recognize(staged.url, ocr: ocr, meta: &meta)
                SecureStaging.remove(staged.directory)
                lineCount += read.lines
                if !read.text.isEmpty { parts.append(read.text) }
            }
            #endif
            if !skipped.isEmpty { meta["ocrSkippedByPolicy"] = AnyCodable(.string(skipped.joined(separator: "; "))) }
            content = parts.joined(separator: "\n\n")
        } else {
            let skipReason = ImageOCRPolicy.skipReason(width: pxW, height: pxH, recognitionOn: recognitionOn, forced: forced)
            if let skipReason { meta["ocrSkippedByPolicy"] = AnyCodable(.string(skipReason)) }
            if skipReason == nil {
                let read = await Self.recognize(url, ocr: ocr, meta: &meta)
                lineCount = read.lines
                content = read.text
            } else {
                content = ""
            }
        }
        let confidence: Confidence = lineCount == 0 ? .low : .high
        meta["ocrLineCount"] = AnyCodable(.int(Int64(lineCount)))

        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Format coverage D7 (2026-12-21): no text — recognised nothing, or skipped by policy (too small, recognition
            // off) — is "no readable text", not a document holding a placeholder. The plugin keeps the picture's page
            // account instead (ExistingParserPluginAdapter.keepsPageAccountWhenEmpty: "no text detected" or "skipped by
            // policy — use Read anyway"), so the case list says "kept, but no text could be read" and never "waiting".
            throw IngestorError.empty(url)
        }

        return KnowledgeObject(
            sourceFile: url,
            sourceType: type,
            content: content,
            metadata: meta,
            confidence: confidence
        )
    }

    /// One picture's printed lines plus, when it is genuinely tabular, its grid.
    private static func recognize(_ url: URL, ocr: any OCREngine, meta: inout [String: AnyCodable]) async -> (text: String, lines: Int) {
        let recognized = await ocr.recognizePrinted(at: url)
        var content = recognized.joined(separator: "\n")
        // Table pass (ocr-table-pipeline port). Printed OCR gives reading-order
        // text; the table pass reconstructs the grid. We KEEP both and append
        // a tab-separated grid only when the page is genuinely tabular (≥2 rows
        // × ≥2 columns) so ordinary scans aren't polluted. Deterministic /
        // non-generative (Apple Vision), so it's fine under the minimum-LLM rule.
        let grid = await ocr.recognizeTable(at: url)
        let columnCount = grid.map(\.count).max() ?? 0
        if grid.count >= 2 && columnCount >= 2 {
            let tsv = grid.map { $0.joined(separator: "\t") }.joined(separator: "\n")
            meta["tableRows"] = AnyCodable(.int(Int64(grid.count)))
            meta["tableColumns"] = AnyCodable(.int(Int64(columnCount)))
            let base = content.trimmingCharacters(in: .whitespacesAndNewlines)
            content = base.isEmpty ? tsv : "\(base)\n\n[TABLE]\n\(tsv)"
        }
        return (content, recognized.count)
    }
}
