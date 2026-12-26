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
    /// Format coverage D2 (2026-12-21): the case's reading languages (its country, or the language chosen with "Read again
    /// in …" — `ReadingLanguages.caseLanguages`) come FIRST when a case's files are read, then English and the rest.
    public nonisolated static var defaultLanguages: [String] {
        languages(system: InterfaceLanguage.systemLanguages, confirmed: EvidenceLanguageStore.confirmedLanguages(), supported: supportedLanguages,
                  caseLanguages: ReadingLanguages.caseLanguages)
    }

    /// Vision's own list on this Mac (read once).
    nonisolated static let supportedLanguages: Set<String> = Set((try? VNRecognizeTextRequest().supportedRecognitionLanguages()) ?? ["en-US"])

    /// The case's reading languages Vision reads (first), then English, then the Mac's languages, then the languages the
    /// person confirmed for a source (gap review E08) — each only when Vision reads it, pinned, never guessed.
    nonisolated static func languages(system: [String], confirmed: [String], supported: Set<String>, caseLanguages: [String] = []) -> [String] {
        var out: [String] = []
        for lang in caseLanguages {
            if let code = ReadingLanguages.visionCode(lang, supported: supported), !out.contains(code) { out.append(code) }
        }
        if !out.contains("en-US") { out.append("en-US") }
        // CS3: the Mac's own languages, never the app's interface language (choosing French for the menus must not change
        // which scripts a scan is read in; reading languages are declared separately — docs/localization/LANGUAGE_SUPPORT.md).
        for pref in system + confirmed {
            let base = pref.split(separator: "-").first.map(String.init) ?? pref
            if let match = supported.first(where: { $0 == pref }) ?? supported.sorted().first(where: { $0.hasPrefix(base + "-") || $0 == base }),
               !out.contains(match) { out.append(match) }
        }
        return out
    }

    /// D2 — when a page's reading looks read in the wrong language (`ReadingLanguages.looksWrong`, or text areas on the
    /// page that no read line covers), read it again in the other scripts Vision reads and keep the best reading.
    private let languageRetry: Bool

    public init(recognitionLanguages: [String]? = nil, customWords: [String] = [], languageRetry: Bool = true) {
        self.explicitLanguages = recognitionLanguages
        self.customWords = customWords
        self.languageRetry = languageRetry
    }

    /// A re-read in another language is kept only when its score (share of the page's text areas covered + mean recogniser
    /// score) beats the first reading's by this much (fixed working value, not measured).
    nonisolated static let retryMargin: Float = 0.05
    /// Text areas on the page with no read line over them, at this share (of at least two areas), make the reading
    /// suspect: Vision leaves a script it is not reading out instead of guessing it (measured 2026-12-21 on the corpus:
    /// an English-only reading of a Hindi page kept only its English lines).
    nonisolated static let uncoveredShare = 0.3
    /// The languages a suspect page is read again in (each with English), in this order, when Vision reads them and they
    /// were not already pinned: one per non-Latin script family.
    nonisolated static let retryCandidates = ["zh-Hans", "ja-JP", "ko-KR", "ar-SA", "hi-IN", "ru-RU", "th-TH", "zh-Hant"]

    /// What one reading was made in, for the page's `OCRLanguageReport`.
    struct LanguageNote: Sendable {
        var languages: [String]
        var retried = false
        var suspect = false
        func report() { OCRLanguageReport.current?.note(languages: languages, retried: retried, suspect: suspect) }
    }

    /// The note of a reading taken from the content cache: the languages the kept reading was made in, whether the
    /// wrong-language re-read ran and whether it still looks wrong, as recorded with it. An entry cached before these were
    /// recorded gives the pinned languages and the check run again on its lines.
    nonisolated func cachedNote(_ lines: [String], payload: String? = nil) -> LanguageNote {
        if let payload, let note = Self.decodeNote(payload) { return note }
        let langs = recognitionLanguages
        return LanguageNote(languages: langs, suspect: ReadingLanguages.looksWrong(lines: lines, confidence: nil, languages: langs))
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
            cachedNote(lines.map(\.text), payload: hit).report()
            return lines.map(\.text)
        }
        let (lines, note) = await PipelineStages.withPermit(.ocr) { recognizePrintedNow(at: url) }
        if !lines.isEmpty { note.report() }
        if let cache, let digest, !lines.isEmpty {
            await cache.store(digest: digest, kind: .ocr, producer: producerKey("printed"),
                              payload: Self.encodeLines(lines.map { OCRLine(text: $0, confidence: -1, boundingBox: .zero) }, note: note),
                              origin: ContentResults.origin)
        }
        return lines
    }

    /// Speed PERF-34 torrent (owner 2026-11-23) — not tested yet. The reader's cache key: engine, pass, version, languages
    /// and the custom words (a change to any of them recomputes).
    /// "2" — D2 (2026-12-21): a page that looks read in the wrong language is read again (earlier cached readings are not).
    static let producerVersion = "2"
    nonisolated func producerKey(_ pass: String) -> String {
        "\(engineID).\(pass).v\(Self.producerVersion)|\(recognitionLanguages.joined(separator: ","))|\(ContentFingerprint.fields(customWords).prefix(16))"
    }

    /// OCR lines as the cache keeps them: text, confidence (−1 = not recorded) and the box inside the image (normalised,
    /// origin bottom-left — the image's own coordinates, independent of the document it is in).
    /// Hindi scan, no-country case (2026-12-21): `note` — what the kept reading was made in (kept on the first row: "L"
    /// languages, "R" re-read, "S" still suspect), so a reading taken from the cache says the languages it was really read
    /// in, not the languages first pinned.
    nonisolated static func encodeLines(_ lines: [OCRLine], note: LanguageNote? = nil) -> String {
        var rows: [[String: Any]] = lines.map { l in
            ["t": l.text, "c": Double(l.confidence),
             "b": [Double(l.boundingBox.minX), Double(l.boundingBox.minY), Double(l.boundingBox.width), Double(l.boundingBox.height)]]
        }
        if let note, !rows.isEmpty {
            rows[0]["L"] = note.languages
            rows[0]["R"] = note.retried
            rows[0]["S"] = note.suspect
        }
        do { return String(data: try JSONSerialization.data(withJSONObject: rows), encoding: .utf8) ?? "[]" } catch {
            KalsmritikoshLog.ingestion.error("OCR cache entry not encoded: \(String(describing: error), privacy: .public)")
            return "[]"
        }
    }

    /// The language note kept with a cached reading (nil: not recorded with it).
    nonisolated static func decodeNote(_ payload: String) -> LanguageNote? {
        guard let rows = try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [[String: Any]],
              let first = rows.first, let languages = first["L"] as? [String], !languages.isEmpty else { return nil }
        return LanguageNote(languages: languages, retried: (first["R"] as? Bool) ?? false, suspect: (first["S"] as? Bool) ?? false)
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

    private nonisolated func recognizePrintedNow(at url: URL) -> ([String], LanguageNote) {
        let langs = recognitionLanguages
        #if canImport(Vision) && canImport(AppKit)
        guard let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return ([], LanguageNote(languages: langs)) }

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
        var bestOrientation: CGImagePropertyOrientation = .up
        var bestLines: [OCRLine] = []
        for orientation in orientations {
            let lines = recognizeObservations(cgImage: cgImage, orientation: orientation, correct: true)
            let (text, confidence) = (lines.map(\.text), Self.mean(lines))
            if confidence > bestConfidence {
                bestConfidence = confidence
                bestText = text
                bestLines = lines
                bestOrientation = orientation
            }
            // Case bench 2026-10-20: a page that reads densely and confidently upright is
            // upright; the three other full passes only cost time (a scanned page took eight
            // "accurate" passes across this and the table reader).
            if orientation == .up, Self.readsUpright(lines: text.count, confidence: confidence) { break }
        }
        // D2 — the wrong-language check, and the re-read in other scripts when the reading looks wrong.
        let checked = checkLanguage(cgImage: cgImage, orientation: bestOrientation, lines: bestLines, pinned: langs)
        if checked.languages != nil { bestText = checked.lines.map(\.text) }
        return (bestText, checked.note)
        #else
        return ([], LanguageNote(languages: langs))
        #endif
    }

    /// A reading whose mean recogniser score is weak (unknown scores are not judged).
    nonisolated static func weak(_ confidence: Float) -> Bool { confidence >= 0 && confidence < ReadingLanguages.weakConfidence }

    /// Fewer read characters than this share of the character boxes the detector found in the page's text areas (of at
    /// least `minimumCharacterBoxes`) make the reading suspect. Measured 2026-12-21 on the corpus pictures: Latin pages
    /// read in their language 0.95–1.2; Chinese, Japanese and Arabic pages read in English 0.04–0.55.
    nonisolated static let characterShare = 0.7
    nonisolated static let minimumCharacterBoxes = 20

    /// Whether the page's text areas are left uncovered by the read lines (`uncoveredShare` of at least two areas), or the
    /// read lines hold far fewer characters than the areas do (`characterShare`).
    nonisolated static func uncoveredLooksWrong(_ m: TextAreaMeasure) -> Bool {
        if m.areas >= 2, Double(m.areas - m.covered) / Double(m.areas) >= uncoveredShare { return true }
        return m.characterBoxes >= minimumCharacterBoxes && Double(m.characters) / Double(m.characterBoxes) < characterShare
    }

    /// The page's text areas (found without a language), how many a read line covers, the character boxes in them and the
    /// characters the read lines hold.
    struct TextAreaMeasure: Sendable, Equatable {
        var areas = 0, covered = 0, characterBoxes = 0, characters = 0
        /// Covered share + character share (each at most 1): how much of what the page holds the reading accounts for.
        var accounted: Float {
            let c = areas == 0 ? 1 : Float(covered) / Float(areas)
            let k = characterBoxes == 0 ? 1 : min(1, Float(characters) / Float(characterBoxes))
            return c + k
        }
    }

    /// A line box Vision gave for an image read in `orientation` (normalised, origin bottom-left, in the turned image),
    /// in the upright image's normalised coordinates. Measured 2026-12-21 on the corpus Hindi scan: the same line read
    /// upright at (0.072, 0.701, 0.823, 0.026) and turned right at (0.702, 0.107, 0.026, 0.819).
    nonisolated static func uprightBox(_ r: CGRect, readAt orientation: CGImagePropertyOrientation) -> CGRect {
        switch orientation {
        case .right: return CGRect(x: 1 - r.minY - r.height, y: r.minX, width: r.height, height: r.width)
        case .left: return CGRect(x: r.minY, y: 1 - r.minX - r.width, width: r.height, height: r.width)
        case .down: return CGRect(x: 1 - r.minX - r.width, y: 1 - r.minY - r.height, width: r.width, height: r.height)
        default: return r
        }
    }

    /// The languages a suspect page is read again in: each candidate Vision reads and that was not pinned.
    nonisolated static func candidates(pinned: [String], supported: Set<String>) -> [String] {
        let pinnedBases = Set(pinned.map(ReadingLanguages.base))
        return retryCandidates.filter { supported.contains($0) && !pinned.contains($0)
            && (ReadingLanguages.base($0) == "zh" || !pinnedBases.contains(ReadingLanguages.base($0))) }
    }

    #if canImport(Vision)
    /// D2 — one orientation's reading checked for a wrong language: lines in a script the pinned languages do not write,
    /// mostly symbols, a weak score, or text areas on the page no read line covers. A wrong-looking reading is read again
    /// in each other script Vision reads (`candidates`, each with English) and the best by (covered share + mean score)
    /// is kept when it beats the first by `retryMargin`. `languages` is non-nil when another language set was kept.
    nonisolated func checkLanguage(cgImage: CGImage, orientation: CGImagePropertyOrientation, lines: [OCRLine],
                                   pinned: [String]) -> (lines: [OCRLine], note: LanguageNote, languages: [String]?, orientation: CGImagePropertyOrientation) {
        var note = LanguageNote(languages: pinned)
        guard !lines.isEmpty else { return (lines, note, nil, orientation) }
        let first = textAreaMeasure(cgImage: cgImage, orientation: orientation, lines: lines)
        let confidence = Self.mean(lines)
        let wrong = ReadingLanguages.looksWrong(lines: lines.map(\.text), confidence: confidence, languages: pinned)
            || Self.uncoveredLooksWrong(first)
        guard wrong else { return (lines, note, nil, orientation) }
        note.suspect = true
        guard languageRetry else { return (lines, note, nil, orientation) }
        note.retried = true
        func score(_ m: TextAreaMeasure, _ conf: Float) -> Float { m.accounted + conf }
        var best: (lines: [OCRLine], score: Float, languages: [String]?, coverage: TextAreaMeasure, orientation: CGImagePropertyOrientation) =
            (lines, score(first, confidence), nil, first, orientation)
        // The orientation chosen by the wrong-language reading can itself be wrong (its garbage scored best turned), so an
        // upright reading is tried too.
        let turns: [CGImagePropertyOrientation] = orientation == .up ? [.up] : [orientation, .up]
        for candidate in Self.candidates(pinned: pinned, supported: Self.supportedLanguages) {
            let langs = [candidate, "en-US"]
            for turn in turns {
                let again = recognizeObservations(cgImage: cgImage, orientation: turn, correct: true, languages: langs)
                guard !again.isEmpty else { continue }
                let c = textAreaMeasure(cgImage: cgImage, orientation: turn, lines: again)
                let s = score(c, Self.mean(again))
                if s > best.score + (best.languages == nil ? Self.retryMargin : 0) { best = (again, s, langs, c, turn) }
            }
        }
        guard let kept = best.languages else { return (lines, note, nil, orientation) }
        note.languages = kept
        note.suspect = ReadingLanguages.looksWrong(lines: best.lines.map(\.text), confidence: Self.mean(best.lines), languages: kept)
            || Self.uncoveredLooksWrong(best.coverage)
        return (best.lines, note, kept, best.orientation)
    }

    /// The page's text areas (Vision's text-rectangle detector, which does not depend on the language), how many of them a
    /// read line covers (at least 30 % of the area under one line's box), their character boxes and the characters the
    /// read lines hold (spaces left out).
    /// Hindi scan, case with no country (2026-12-21): at 300 dpi a turned reading (Vision reads a page's lines turned too)
    /// can score best because it simply leaves the Hindi lines out, and the detector finds no text areas turned — so
    /// nothing was "uncovered" and the English-only reading passed the check. When the detector finds more text areas
    /// upright than in the reading's orientation, the reading's lines are measured against the upright areas (their boxes
    /// turned back to the upright page).
    nonisolated func textAreaMeasure(cgImage: CGImage, orientation: CGImagePropertyOrientation, lines: [OCRLine]) -> TextAreaMeasure {
        let request = VNDetectTextRectanglesRequest()
        request.reportCharacterBoxes = true
        guard VisionPerform.perform(request, cgImage: cgImage, orientation: orientation) else { return TextAreaMeasure() }
        var found = (request.results ?? []).filter { $0.boundingBox.width > 0 && $0.boundingBox.height > 0 }
        var lineBoxes = lines.map(\.boundingBox)
        var boxes = found.reduce(0) { $0 + ($1.characterBoxes?.count ?? 0) }
        // The detector finds a page's characters upright; a reading turned another way (a wrong-language reading can score
        // best turned) is compared with the upright count too.
        if orientation != .up {
            let upright = VNDetectTextRectanglesRequest()
            upright.reportCharacterBoxes = true
            if VisionPerform.perform(upright, cgImage: cgImage, orientation: .up) {
                let uprightFound = (upright.results ?? []).filter { $0.boundingBox.width > 0 && $0.boundingBox.height > 0 }
                boxes = max(boxes, uprightFound.reduce(0) { $0 + ($1.characterBoxes?.count ?? 0) })
                if uprightFound.count > found.count {
                    found = uprightFound
                    lineBoxes = lineBoxes.map { Self.uprightBox($0, readAt: orientation) }
                }
            }
        }
        var covered = 0
        for a in found.map(\.boundingBox) {
            let area = a.width * a.height
            if lineBoxes.contains(where: { let i = $0.intersection(a); return !i.isNull && i.width * i.height >= 0.3 * area }) {
                covered += 1
            }
        }
        let characters = lines.reduce(0) { $0 + $1.text.unicodeScalars.filter { !CharacterSet.whitespaces.contains($0) }.count }
        return TextAreaMeasure(areas: found.count, covered: covered, characterBoxes: boxes, characters: characters)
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
            cachedNote(lines.map(\.text), payload: hit).report()
            return lines
        }
        let (lines, note) = await PipelineStages.withPermit(.ocr) { recognizeLinesNow(at: url) }
        if !lines.isEmpty { note.report() }
        if let cache, let digest, !lines.isEmpty {
            await cache.store(digest: digest, kind: .ocr, producer: producerKey("lines"), payload: Self.encodeLines(lines, note: note),
                              origin: ContentResults.origin)
        }
        return lines
    }

    private nonisolated func recognizeLinesNow(at url: URL) -> ([OCRLine], LanguageNote) {
        let langs = recognitionLanguages
        #if canImport(Vision) && canImport(AppKit)
        guard let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return ([], LanguageNote(languages: langs)) }

        // Pick the best orientation by mean confidence (as recognizePrinted).
        let orientations: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        var best: (lines: [OCRLine], confidence: Float, orientation: CGImagePropertyOrientation) = ([], -1, .up)
        for orientation in orientations {
            let corrected = recognizeObservations(cgImage: cgImage, orientation: orientation, correct: true)
            let mean = Self.mean(corrected)
            if mean > best.confidence { best = (corrected, mean, orientation) }
            if orientation == .up, Self.readsUpright(lines: corrected.count, confidence: mean) { break }
        }
        // D2 — the wrong-language check, and the re-read in other scripts when the reading looks wrong.
        let checked = checkLanguage(cgImage: cgImage, orientation: best.orientation, lines: best.lines, pinned: langs)
        let note = checked.note
        var lines = checked.lines
        guard lines.contains(where: { OCRTextPolicy.isIdentifierShaped($0.text) }) else { return (lines, note) }

        // Pass B — correction OFF — only to rescue identifier-shaped lines.
        // Match by bounding-box overlap; keep pass-B text where it differs.
        let rawPass = recognizeObservations(cgImage: cgImage, orientation: checked.languages == nil ? .up : checked.orientation, correct: false,
                                            languages: checked.languages)
        for i in lines.indices where OCRTextPolicy.isIdentifierShaped(lines[i].text) {
            if let raw = rawPass.max(by: { overlap($0.boundingBox, lines[i].boundingBox)
                                          < overlap($1.boundingBox, lines[i].boundingBox) }),
               overlap(raw.boundingBox, lines[i].boundingBox) > 0.2 {
                lines[i] = OCRLine(text: raw.text, confidence: raw.confidence, boundingBox: lines[i].boundingBox)
            }
        }
        return (lines, note)
        #else
        return ([], LanguageNote(languages: langs))
        #endif
    }

    /// The mean recogniser score of lines (0 for none).
    nonisolated static func mean(_ lines: [OCRLine]) -> Float {
        lines.isEmpty ? 0 : lines.map(\.confidence).reduce(0, +) / Float(lines.count)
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
            cachedNote(lines.map(\.text), payload: hit).report()
            return OCRRegionReading(lines: lines, boxesKnown: true)
        }
        let (reading, note) = await PipelineStages.withPermit(.ocr) { recognizeRegionNow(at: url) }
        if !reading.lines.isEmpty { note.report() }
        if let cache, let digest, !reading.lines.isEmpty {
            await cache.store(digest: digest, kind: .ocr, producer: producerKey("regions"), payload: Self.encodeLines(reading.lines, note: note),
                              origin: ContentResults.origin)
        }
        return reading
    }

    private nonisolated func recognizeRegionNow(at url: URL) -> (OCRRegionReading, LanguageNote) {
        let langs = recognitionLanguages
        #if canImport(Vision) && canImport(AppKit)
        guard let image = NSImage(contentsOf: url),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return (.empty, LanguageNote(languages: langs)) }
        let orientations: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        var passes: [CGImagePropertyOrientation: [OCRLine]] = [:]
        var main: (orientation: CGImagePropertyOrientation, confidence: Float) = (.up, -1)
        for orientation in orientations {
            let lines = recognizeObservations(cgImage: cgImage, orientation: orientation, correct: true)
            passes[orientation] = lines
            let mean = Self.mean(lines)
            if mean > main.confidence { main = (orientation, mean) }
            if orientation == .up, Self.readsUpright(lines: lines.count, confidence: mean) { break }
        }
        // D2 — the main orientation checked for a wrong language and, when it looks wrong, read again in the other scripts;
        // the other orientations are then read in the languages kept.
        let checked = checkLanguage(cgImage: cgImage, orientation: main.orientation, lines: passes[main.orientation] ?? [], pinned: langs)
        let note = checked.note
        let override = checked.languages
        if override != nil {
            main = (checked.orientation, Self.mean(checked.lines))
            passes = [main.orientation: checked.lines]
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
                let probe = recognizeObservations(cgImage: cgImage, orientation: orientation, correct: false, level: .fast,
                                                  languages: override)
                guard probe.contains(where: { usable($0) && free(OrientedBox.storedFrame($0.boundingBox, orientation: orientation)) }) else { continue }
                lines = recognizeObservations(cgImage: cgImage, orientation: orientation, correct: true, languages: override)
            }
            for l in lines ?? [] where usable(l) {
                let box = OrientedBox.storedFrame(l.boundingBox, orientation: orientation)
                guard free(box) else { continue }
                kept.append(OCRLine(text: l.text, confidence: l.confidence, boundingBox: box))
                names.append(OrientedBox.name(orientation))
            }
        }
        return (OCRRegionReading(lines: kept, boxesKnown: true, orientations: names), note)
        #else
        return (.empty, LanguageNote(languages: langs))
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
        level: VNRequestTextRecognitionLevel = .accurate,
        languages: [String]? = nil
    ) -> [OCRLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = level
        // D2 — the pinned languages, or those a wrong-language re-read kept.
        request.recognitionLanguages = languages ?? recognitionLanguages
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
