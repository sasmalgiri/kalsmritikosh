//
//  VisionOCR.swift
//  Kalsmritikosh
//
//  Vision-backed OCR variants: printed text, table layout, form fields.
//  M5 implements printed text; handwritten + table + form recognition
//  are wired but use the same printed pipeline until VNRecognize
//  DocumentRequest is paired with a custom layout pass.
//

import Foundation
import os
#if canImport(Vision)
import Vision
#endif
#if canImport(AppKit)
import AppKit
#endif

/// Format-specialist abstraction for OCR. Apple Vision is the
/// default; future swap-ins (PaddleOCR-VL, Surya, TrOCR for
/// handwriting, Mistral OCR as a cloud variant) conform to this
/// protocol and ImageLoader / PDFLoader pick them up via
/// constructor injection.
///
/// Quality ranking on 2026 benchmarks (printed text):
///   PaddleOCR-VL ~94.5% OmniDocBench
///   Mistral OCR  (cloud, paid, single forward pass)
///   Surya v2     (open weights, layout-aware)
///   Apple Vision (current, excellent printed text, weak on handwriting)
///   Tesseract    (CPU only, legacy)
///
/// Handwriting specifically: TrOCR / Donut / DTrOCR are leaders.
public protocol OCREngine: Sendable {
    nonisolated var engineID: String { get }
    func recognizePrinted(at url: URL) async -> [String]
    func recognizeHandwritten(at url: URL) async -> [String]
    func recognizeTable(at url: URL) async -> [[String]]
    /// W3 (2026-12-18) — one region image read with its lines' boxes, each line in the orientation it reads best (an
    /// upright page with a rotated stamp keeps both). Engines without boxes use the default (printed lines, no boxes).
    func recognizeRegion(at url: URL) async -> OCRRegionReading
}

extension OCREngine {
    /// Default for engines that report no boxes: the printed lines, compared with native text by their words alone.
    public nonisolated func recognizeRegion(at url: URL) async -> OCRRegionReading {
        let lines = await recognizePrinted(at: url).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return OCRRegionReading(lines: lines.map { OCRLine(text: $0, confidence: -1, boundingBox: .zero) }, boxesKnown: false)
    }
}

public actor VisionOCR: OCREngine {
    public nonisolated let engineID = "apple-vision"

    /// Languages Vision should consider when recognizing. Default is
    /// English-only — without this, Vision falls through to the
    /// user's locale languages and a system with Cyrillic / Greek
    /// installed mis-picks them as candidates for Latin glyphs (real
    /// case observed on a scanned POA: Latin "O" became Cyrillic "О",
    /// Latin "A" became "А", whole document came out as a Latin /
    /// Cyrillic mix). Set ["en-US", "hi-IN"] etc. for genuinely
    /// multilingual archives.
    /// Gap review E08: nil = the default list, read at each recognition, so a language the person confirms for a source
    /// applies to the next read (Retry reading) without restarting the reader.
    private let explicitLanguages: [String]?
    private nonisolated var recognitionLanguages: [String] { explicitLanguages ?? Self.defaultLanguages }

    /// U-4 — domain vocabulary seeded into Vision so party names, firm
    /// names, and domain terms from the registry survive recognition
    /// (Vision biases toward these spellings). Empty by default.
    private let customWords: [String]

    /// LANG (owner 2026-12-06: "yes" to other languages): English first, then each language this Mac is set to use
    /// (System Settings ▸ Language & Region) that Vision can read — e.g. Hindi. Languages are still pinned (never
    /// guessed), so a Latin scan does not drift into Cyrillic.
    public nonisolated static var defaultLanguages: [String] {
        languages(system: InterfaceLanguage.systemLanguages, confirmed: EvidenceLanguageStore.confirmedLanguages(), supported: supportedLanguages)
    }

    /// Vision's own list on this Mac (read once).
    nonisolated static let supportedLanguages: Set<String> = Set((try? VNRecognizeTextRequest().supportedRecognitionLanguages()) ?? ["en-US"])

    /// English first, then the Mac's languages, then the languages the person confirmed for a source (gap review E08) —
    /// each only when Vision reads it, pinned, never guessed.
    nonisolated static func languages(system: [String], confirmed: [String], supported: Set<String>) -> [String] {
        var out = ["en-US"]
        // CS3: the Mac's own languages, never the app's interface language (choosing French for the menus must not change
        // which scripts a scan is read in; reading languages are declared separately — docs/localization/LANGUAGE_SUPPORT.md).
        for pref in system + confirmed {
            let base = pref.split(separator: "-").first.map(String.init) ?? pref
            if let match = supported.first(where: { $0 == pref }) ?? supported.sorted().first(where: { $0.hasPrefix(base + "-") || $0 == base }),
               !out.contains(match) { out.append(match) }
        }
        return out
    }

    public init(recognitionLanguages: [String]? = nil, customWords: [String] = []) {
        self.explicitLanguages = recognitionLanguages
        self.customWords = customWords
    }

    /// An upright read with at least this many lines at this mean confidence ends the
    /// orientation search.
    nonisolated static func readsUpright(lines: Int, confidence: Float) -> Bool {
        lines >= 10 && confidence >= 0.85
    }

    // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet: nonisolated + @concurrent so pages
    // are recognised concurrently (each request is independent; the actor used to serialise every page of
    // every document app-wide), bounded process-wide by the OCR stage's live width.
    @concurrent
    public nonisolated func recognizePrinted(at url: URL) async -> [String] {
        // Speed PERF-34 torrent (owner 2026-11-23) — not tested yet: a page image recognised before (same bytes, same
        // reader version and settings) is not recognised again; its lines come from the content cache.
        let cache = ContentResults.current
        let digest = cache == nil ? nil : ContentFingerprint.file(url)
        if let cache, let digest,
           let hit = await cache.lookup(digest: digest, kind: .ocr, producer: producerKey("printed"), origin: ContentResults.origin),
           let lines = Self.decodeLines(hit) {
            return lines.map(\.text)
        }
        let lines = await PipelineStages.withPermit(.ocr) { recognizePrintedNow(at: url) }
        if let cache, let digest, !lines.isEmpty {
            await cache.store(digest: digest, kind: .ocr, producer: producerKey("printed"),
                              payload: Self.encodeLines(lines.map { OCRLine(text: $0, confidence: -1, boundingBox: .zero) }),
                              origin: ContentResults.origin)
        }
        return lines
    }

    /// Speed PERF-34 torrent (owner 2026-11-23) — not tested yet. The reader's cache key: engine, pass, version, languages
    /// and the custom words (a change to any of them recomputes).
    static let producerVersion = "1"
    nonisolated func producerKey(_ pass: String) -> String {
        "\(engineID).\(pass).v\(Self.producerVersion)|\(recognitionLanguages.joined(separator: ","))|\(ContentFingerprint.fields(customWords).prefix(16))"
    }

    /// OCR lines as the cache keeps them: text, confidence (−1 = not recorded) and the box inside the image (normalised,
    /// origin bottom-left — the image's own coordinates, independent of the document it is in).
    nonisolated static func encodeLines(_ lines: [OCRLine]) -> String {
        let rows: [[String: Any]] = lines.map { l in
            ["t": l.text, "c": Double(l.confidence),
             "b": [Double(l.boundingBox.minX), Double(l.boundingBox.minY), Double(l.boundingBox.width), Double(l.boundingBox.height)]]
        }
        do { return String(data: try JSONSerialization.data(withJSONObject: rows), encoding: .utf8) ?? "[]" } catch {
            KalsmritikoshLog.ingestion.error("OCR cache entry not encoded: \(String(describing: error), privacy: .public)")
            return "[]"
        }
    }

    nonisolated static func decodeLines(_ payload: String) -> [OCRLine]? {
        do {
            guard let rows = try JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [[String: Any]], !rows.isEmpty else { return nil }
            return rows.compactMap { r in
                guard let t = r["t"] as? String else { return nil }
                let c = (r["c"] as? Double) ?? -1
                let b = (r["b"] as? [Double]) ?? [0, 0, 0, 0]
                let box = b.count == 4 ? CGRect(x: b[0], y: b[1], width: b[2], height: b[3]) : .zero
                return OCRLine(text: t, confidence: Float(c), boundingBox: box)
            }
        } catch {
            KalsmritikoshLog.ingestion.error("OCR cache entry unreadable (recognised again): \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private nonisolated func recognizePrintedNow(at url: URL) -> [String] {
        #if canImport(Vision) && canImport(AppKit)
        guard let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return [] }

        // Run OCR on all four right-angle rotations and keep the
        // result with the highest mean confidence. Scanned docs
        // (notary stamps, watermarks, official forms with rotated
        // headers) routinely have text at 90° / 180° / 270° relative
        // to the page; without rotation passes Vision reads it
        // mirrored / jumbled and language-correction makes it worse
        // (real case: "yino bebruH enO" came out for "One Hundred only"
        // because the stamp was upside-down).
        let orientations: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        var bestText: [String] = []
        var bestConfidence: Float = -1
        for orientation in orientations {
            let (text, confidence) = recognize(
                cgImage: cgImage,
                orientation: orientation
            )
            if confidence > bestConfidence {
                bestConfidence = confidence
                bestText = text
            }
            // Case bench 2026-10-20: a page that reads densely and confidently upright is
            // upright; the three other full passes only cost time (a scanned page took eight
            // "accurate" passes across this and the table reader).
            if orientation == .up, Self.readsUpright(lines: text.count, confidence: confidence) { break }
        }
        return bestText
        #else
        return []
        #endif
    }

    #if canImport(Vision)
    /// One OCR pass at the requested orientation. Returns recognized
    /// strings + mean confidence across all candidates, so the
    /// caller can pick the best-scoring orientation.
    private nonisolated func recognize(
        cgImage: CGImage,
        orientation: CGImagePropertyOrientation
    ) -> (text: [String], confidence: Float) {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Pin the language so Vision doesn't drift into the user's
        // locale fallbacks. Language correction stays on — it helps
        // for in-language words; the wrong-language candidate
        // problem above is fixed by the explicit language pin, not
        // by disabling correction.
        request.recognitionLanguages = recognitionLanguages
        request.usesLanguageCorrection = true
        if #available(macOS 13.0, *) {
            request.automaticallyDetectsLanguage = false
        }
        guard VisionPerform.perform(request, cgImage: cgImage, orientation: orientation) else { return ([], 0) }
        do {
            let observations = request.results ?? []
            var strings: [String] = []
            var totalConfidence: Float = 0
            var count = 0
            for obs in observations {
                guard let top = obs.topCandidates(1).first else { continue }
                strings.append(top.string)
                totalConfidence += top.confidence
                count += 1
            }
            let mean = count > 0 ? totalConfidence / Float(count) : 0
            return (strings, mean)
        } catch {
            return ([], 0)
        }
    }
    #endif

    /// U-4 — ACCOUNTABLE recognition: per-line text + confidence + region,
    /// with identifier-shaped lines re-read WITHOUT language correction so a
    /// number is never autocorrected. Two passes at the best orientation:
    /// pass A (correction on) authors prose lines; pass B (correction off)
    /// replaces any line the identifier policy flags, matched by bounding-box
    /// overlap. Returns lines in reading order (top-to-bottom).
    // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet: concurrent, bounded by the OCR stage.
    @concurrent
    public nonisolated func recognizeLines(at url: URL) async -> [OCRLine] {
        // Speed PERF-34 torrent (owner 2026-11-23) — not tested yet: lines with confidence and box from the content cache
        // when this page image was recognised before by the same reader version.
        let cache = ContentResults.current
        let digest = cache == nil ? nil : ContentFingerprint.file(url)
        if let cache, let digest,
           let hit = await cache.lookup(digest: digest, kind: .ocr, producer: producerKey("lines"), origin: ContentResults.origin),
           let lines = Self.decodeLines(hit) {
            return lines
        }
        let lines = await PipelineStages.withPermit(.ocr) { recognizeLinesNow(at: url) }
        if let cache, let digest, !lines.isEmpty {
            await cache.store(digest: digest, kind: .ocr, producer: producerKey("lines"), payload: Self.encodeLines(lines),
                              origin: ContentResults.origin)
        }
        return lines
    }

    private nonisolated func recognizeLinesNow(at url: URL) -> [OCRLine] {
        #if canImport(Vision) && canImport(AppKit)
        guard let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return [] }

        // Pick the best orientation by mean confidence (as recognizePrinted).
        let orientations: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        var best: (lines: [OCRLine], confidence: Float) = ([], -1)
        for orientation in orientations {
            let corrected = recognizeObservations(cgImage: cgImage, orientation: orientation, correct: true)
            let mean = corrected.isEmpty ? 0 : corrected.map(\.confidence).reduce(0, +) / Float(corrected.count)
            if mean > best.confidence { best = (corrected, mean) }
            if orientation == .up, Self.readsUpright(lines: corrected.count, confidence: mean) { break }
        }
        var lines = best.lines
        guard lines.contains(where: { OCRTextPolicy.isIdentifierShaped($0.text) }) else { return lines }

        // Pass B — correction OFF — only to rescue identifier-shaped lines.
        // Match by bounding-box overlap; keep pass-B text where it differs.
        let rawPass = recognizeObservations(cgImage: cgImage, orientation: .up, correct: false)
        for i in lines.indices where OCRTextPolicy.isIdentifierShaped(lines[i].text) {
            if let raw = rawPass.max(by: { overlap($0.boundingBox, lines[i].boundingBox)
                                          < overlap($1.boundingBox, lines[i].boundingBox) }),
               overlap(raw.boundingBox, lines[i].boundingBox) > 0.2 {
                lines[i] = OCRLine(text: raw.text, confidence: raw.confidence, boundingBox: lines[i].boundingBox)
            }
        }
        return lines
        #else
        return []
        #endif
    }

    /// W3 (2026-12-18) — a line read in another orientation than the region's main one is kept only at or above this
    /// recogniser score and with at least three letters or digits (a wrong orientation reads noise at low scores).
    nonisolated static let secondaryOrientationMinimum: Float = 0.8

    /// W3 (2026-12-18) — the region read per orientation: the main orientation as `recognizeLinesNow` picks it, then the
    /// other orientations add lines in places the main reading left empty (a rotated stamp on an upright page). An
    /// orientation not read in full is first probed with the fast recogniser, so an upright page costs little more.
    @concurrent
    public nonisolated func recognizeRegion(at url: URL) async -> OCRRegionReading {
        let cache = ContentResults.current
        let digest = cache == nil ? nil : ContentFingerprint.file(url)
        if let cache, let digest,
           let hit = await cache.lookup(digest: digest, kind: .ocr, producer: producerKey("regions"), origin: ContentResults.origin),
           let lines = Self.decodeLines(hit) {
            return OCRRegionReading(lines: lines, boxesKnown: true)
        }
        let reading = await PipelineStages.withPermit(.ocr) { recognizeRegionNow(at: url) }
        if let cache, let digest, !reading.lines.isEmpty {
            await cache.store(digest: digest, kind: .ocr, producer: producerKey("regions"), payload: Self.encodeLines(reading.lines),
                              origin: ContentResults.origin)
        }
        return reading
    }

    private nonisolated func recognizeRegionNow(at url: URL) -> OCRRegionReading {
        #if canImport(Vision) && canImport(AppKit)
        guard let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return .empty }
        let orientations: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        var passes: [CGImagePropertyOrientation: [OCRLine]] = [:]
        var main: (orientation: CGImagePropertyOrientation, confidence: Float) = (.up, -1)
        for orientation in orientations {
            let lines = recognizeObservations(cgImage: cgImage, orientation: orientation, correct: true)
            passes[orientation] = lines
            let mean = lines.isEmpty ? 0 : lines.map(\.confidence).reduce(0, +) / Float(lines.count)
            if mean > main.confidence { main = (orientation, mean) }
            if orientation == .up, Self.readsUpright(lines: lines.count, confidence: mean) { break }
        }
        var kept: [OCRLine] = (passes[main.orientation] ?? []).map {
            OCRLine(text: $0.text, confidence: $0.confidence, boundingBox: OrientedBox.storedFrame($0.boundingBox, orientation: main.orientation))
        }
        var names = Array(repeating: OrientedBox.name(main.orientation), count: kept.count)
        func usable(_ l: OCRLine) -> Bool {
            l.confidence >= Self.secondaryOrientationMinimum && l.text.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.count >= 3
        }
        func free(_ box: CGRect) -> Bool { !kept.contains { OrientedBox.sharedFraction($0.boundingBox, box) >= 0.3 } }
        for orientation in orientations where orientation != main.orientation {
            var lines = passes[orientation]
            if lines == nil {
                let probe = recognizeObservations(cgImage: cgImage, orientation: orientation, correct: false, level: .fast)
                guard probe.contains(where: { usable($0) && free(OrientedBox.storedFrame($0.boundingBox, orientation: orientation)) }) else { continue }
                lines = recognizeObservations(cgImage: cgImage, orientation: orientation, correct: true)
            }
            for l in lines ?? [] where usable(l) {
                let box = OrientedBox.storedFrame(l.boundingBox, orientation: orientation)
                guard free(box) else { continue }
                kept.append(OCRLine(text: l.text, confidence: l.confidence, boundingBox: box))
                names.append(OrientedBox.name(orientation))
            }
        }
        return OCRRegionReading(lines: kept, boxesKnown: true, orientations: names)
        #else
        return .empty
        #endif
    }

    #if canImport(Vision)
    private nonisolated func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let i = a.intersection(b)
        guard !i.isNull else { return 0 }
        let ia = i.width * i.height
        let ua = a.width * a.height + b.width * b.height - ia
        return ua > 0 ? ia / ua : 0
    }

    /// One pass returning per-line observations (text, confidence, bbox).
    private nonisolated func recognizeObservations(
        cgImage: CGImage,
        orientation: CGImagePropertyOrientation,
        correct: Bool,
        level: VNRequestTextRecognitionLevel = .accurate
    ) -> [OCRLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = level
        request.recognitionLanguages = recognitionLanguages
        request.usesLanguageCorrection = correct
        if !customWords.isEmpty { request.customWords = customWords }
        if #available(macOS 13.0, *) { request.automaticallyDetectsLanguage = false }
        guard VisionPerform.perform(request, cgImage: cgImage, orientation: orientation) else { return [] }
        do {
            let observations = request.results ?? []
            return observations.compactMap { obs in
                guard let top = obs.topCandidates(1).first else { return nil }
                return OCRLine(text: top.string, confidence: top.confidence, boundingBox: obs.boundingBox)
            }
            // Reading order: Vision returns top-to-bottom already, but sort
            // by descending y (origin bottom-left) to be deterministic.
            .sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }
        } catch {
            return []
        }
    }
    #endif

    public nonisolated func recognizeHandwritten(at url: URL) async -> [String] {
        await recognizePrinted(at: url)
    }

    // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet: concurrent; the table pass holds one
    // OCR permit, released before the printed fallback asks for its own (never nested).
    @concurrent
    public nonisolated func recognizeTable(at url: URL) async -> [[String]] {
        // Ported ocr-table-pipeline: deskew → column/row structure → per-cell
        // OCR → row×column grid (Apple-native, no third-party deps). Falls back
        // to one cell per printed line if no table structure is found.
        let languages = recognitionLanguages
        let result = await PipelineStages.withPermit(.ocr) { await TableOCR(recognitionLanguages: languages).extract(at: url) }
        if !result.isEmpty { return result.asRows() }
        let lines = await recognizePrinted(at: url)
        return lines.map { [$0] }
    }
}
