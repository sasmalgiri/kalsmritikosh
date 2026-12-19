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

        var pxW = 0, pxH = 0
        #if canImport(ImageIO)
        if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any] {
            if let width = props[kCGImagePropertyPixelWidth as String] as? Int {
                pxW = width
                meta["pixelWidth"] = AnyCodable(.int(Int64(width)))
            }
            if let height = props[kCGImagePropertyPixelHeight as String] as? Int {
                pxH = height
                meta["pixelHeight"] = AnyCodable(.int(Int64(height)))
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
        if !recognitionOn || ImageOCRPolicy.tooSmall(width: pxW, height: pxH),
           let bytes = try? Data(contentsOf: url, options: .mappedIfSafe) {
            forced = ImageOCRForceRead.isRequested(contentHash: StructuralDigest.sha256(bytes))
        }
        let skipReason = ImageOCRPolicy.skipReason(width: pxW, height: pxH, recognitionOn: recognitionOn, forced: forced)
        if let skipReason { meta["ocrSkippedByPolicy"] = AnyCodable(.string(skipReason)) }
        let ocrEnabled = skipReason == nil
        let recognized = ocrEnabled ? await ocr.recognizePrinted(at: url) : []
        var content = recognized.joined(separator: "\n")
        let confidence: Confidence = recognized.isEmpty ? .low : .high
        meta["ocrLineCount"] = AnyCodable(.int(Int64(recognized.count)))

        // Table pass (ocr-table-pipeline port). Printed OCR gives reading-order
        // text; the table pass reconstructs the grid. We KEEP both and append
        // a tab-separated grid only when the page is genuinely tabular (≥2 rows
        // × ≥2 columns) so ordinary scans aren't polluted. Deterministic /
        // non-generative (Apple Vision), so it's fine under the minimum-LLM rule.
        let grid = ocrEnabled ? await ocr.recognizeTable(at: url) : []
        let columnCount = grid.map(\.count).max() ?? 0
        if grid.count >= 2 && columnCount >= 2 {
            let tsv = grid.map { $0.joined(separator: "\t") }.joined(separator: "\n")
            meta["tableRows"] = AnyCodable(.int(Int64(grid.count)))
            meta["tableColumns"] = AnyCodable(.int(Int64(columnCount)))
            let base = content.trimmingCharacters(in: .whitespacesAndNewlines)
            content = base.isEmpty ? tsv : "\(base)\n\n[TABLE]\n\(tsv)"
        }

        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Still emit a KO so the file is tracked; downstream Memory
            // layer notices the empty-content signal via metadata.
            meta["ocrEmpty"] = AnyCodable(.bool(true))
        }

        return KnowledgeObject(
            sourceFile: url,
            sourceType: type,
            content: content.isEmpty ? "[image: no text recognized]" : content,
            metadata: meta,
            confidence: confidence
        )
    }
}
