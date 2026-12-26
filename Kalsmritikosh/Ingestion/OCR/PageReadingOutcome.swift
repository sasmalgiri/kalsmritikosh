//
//  PageReadingOutcome.swift
//  Kalsmritikosh
//
//  Evidence-reading program W3 (owner 2026-12-18, OCR coverage brief §1–2, human review §2 rows 7–8) — what the reader
//  established about each page (or image frame) of a source, recorded by the parser in the document metadata
//  ("pageOutcomes") and read back by the page report (SourcePageReadingService).
//
//  The outcomes are mutually exclusive per page and deliberately separate the cases a recogniser alone cannot tell
//  apart: a page that rendered and returned no words is "no text detected" — NOT an empty page. A page is called empty
//  only when that was established (no text layer, no picture, and the rendered page is uniformly background). A page
//  object PDFKit could not open, a render that failed and a recognition that failed each have their own outcome. A
//  document is never "complete" while one of its pages needs review.
//
//  Also here: the fixed working values parsers give recognised blocks (0.6 / 0.7 / 0.2) — kept for ranking and
//  down-weighting, never shown or used as a measured recognition accuracy (`ReadingConfidenceBasis`), the per-region
//  reading an OCR engine returns (`OCRRegionReading`) and the person's "Read anyway" requests for images skipped by
//  policy (`ImageOCRForceRead`).
//

import Foundation
import CoreGraphics
import ImageIO
import os

/// What the reader established about one page (or one frame of a multi-frame image).
public nonisolated enum PageReadingOutcome: String, Codable, Sendable, CaseIterable, Hashable {
    /// The page's own text layer was read and no unread picture area was found on it.
    case nativeText
    /// The page's own text layer was read AND text was recognised in a picture area of the same page (a scanned body
    /// under a typed heading, a stamp, a pasted image).
    case nativeAndRecognized
    /// The page had no usable text layer; its text was recognised from the rendered page.
    case recognized
    /// Text was read from the page, but a substantial picture area gave no text: the picture itself is evidence the text
    /// does not hold. Look at the original.
    case visualOnly
    /// The page was rendered and recognition ran, but no words came back. Not proof the page is blank.
    case noTextDetected
    /// Established blank: no text layer, no picture, and the rendered page is uniformly background.
    case emptyPage
    /// A text layer exists but looked garbled, and recognition did not replace it.
    case garbledUnresolved
    /// The page could not be rendered to an image, so it was not read.
    case renderFailed
    /// Text recognition itself failed on this page (a busy Mac, a full disk) — the page is unread.
    case recognitionFailed
    /// Recognition was not attempted because of a policy (switched off for imports, or the image is below the size
    /// threshold). "Read anyway" reads it.
    case recognitionSkipped
    /// The page object could not be opened at all.
    case pageMissing

    /// Whether the page still needs a person (or a retry) before the document can be called completely read.
    public var needsReview: Bool {
        switch self {
        case .nativeText, .nativeAndRecognized, .recognized, .emptyPage: return false
        case .visualOnly, .noTextDetected, .garbledUnresolved, .renderFailed, .recognitionFailed,
             .recognitionSkipped, .pageMissing: return true
        }
    }

    /// Whether nothing was read from the page because something failed (as opposed to a reading that found nothing).
    public var isFailure: Bool { self == .renderFailed || self == .recognitionFailed || self == .pageMissing }

    /// The severity of the parser warning the outcome carries (nil = no warning).
    public var warningSeverity: ParserWarning.Severity? {
        switch self {
        case .nativeText, .nativeAndRecognized, .recognized: return nil
        case .emptyPage: return .info
        case .visualOnly, .noTextDetected, .garbledUnresolved, .recognitionSkipped: return .warning
        case .renderFailed, .recognitionFailed, .pageMissing: return .error
        }
    }

    /// English default shown in the page report and a receipt.
    public var label: String {
        switch self {
        case .nativeText: return "Read from the document's own text"
        case .nativeAndRecognized: return "Own text plus text recognised in a picture on the page — check the recognised part"
        case .recognized: return "Recognised from an image of the page — check against the original"
        case .visualOnly: return "A picture on this page gave no text — look at the original"
        case .noTextDetected: return "No text detected — not proof the page is blank"
        case .emptyPage: return "Blank page (nothing drawn on it)"
        case .garbledUnresolved: return "Text looked garbled and recognition did not replace it — check against the original"
        case .renderFailed: return "The page could not be rendered, so it was not read"
        case .recognitionFailed: return "Text recognition failed on this page — read it again"
        case .recognitionSkipped: return "Not read: skipped by policy — use Read anyway"
        case .pageMissing: return "The page could not be opened"
        }
    }
}

/// One page's recorded outcome, with the reading methods that contributed and, for a skip or failure, the reason.
public nonisolated struct PageOutcomeRecord: Codable, Sendable, Hashable {
    /// 1-based page (or frame) number.
    public let page: Int
    public let outcome: PageReadingOutcome
    /// The reading methods that produced text on the page ("native", "ocr").
    public let methods: [String]
    /// A machine reason ("belowSizeThreshold", "recognitionOff", …) or a short note.
    public let detail: String?

    public init(page: Int, outcome: PageReadingOutcome, methods: [String] = [], detail: String? = nil) {
        self.page = page
        self.outcome = outcome
        self.methods = methods
        self.detail = detail
    }
}

/// Reconciling expected pages against the outcomes actually recorded, and the document status that follows.
public nonisolated enum PageOutcomeLedger {
    /// The metadata key the parsers record the outcomes under.
    public static let metadataKey = "pageOutcomes"
    /// The metadata key listing the pages that still need review.
    public static let reviewKey = "pagesNeedingReview"

    /// Every page from 1 to `expectedPages` with an explicit outcome: a page with no recorded outcome (its page object
    /// never came back) is `.pageMissing`, never silently skipped. Outcomes beyond the expected count are kept.
    public static func reconcile(expectedPages: Int, recorded: [Int: PageOutcomeRecord]) -> [PageOutcomeRecord] {
        let last = max(expectedPages, recorded.keys.max() ?? 0)
        guard last > 0 else { return [] }
        return (1...last).map { p in
            recorded[p] ?? PageOutcomeRecord(page: p, outcome: .pageMissing, detail: "noPageObject")
        }
    }

    /// The document status the outcomes allow. A document whose pages all read cleanly is complete; any page that
    /// needs review makes it partial; no text at all is failed when a page failed, empty otherwise (the per-page
    /// outcomes say whether that is an established blank or "no text detected").
    public static func status(hasContent: Bool, records: [PageOutcomeRecord], otherDegradation: Bool = false) -> ExtractionStatus {
        let review = records.contains { $0.outcome.needsReview }
        if !hasContent {
            return records.contains { $0.outcome.isFailure } ? .failed : .empty
        }
        return (review || otherDegradation) ? .partial : .complete
    }

    /// The outcomes as document metadata.
    public static func metadata(_ records: [PageOutcomeRecord]) -> [String: AnyCodable] {
        let rows: [AnyCodable.AnySendable] = records.map { r in
            var o: [String: AnyCodable.AnySendable] = ["page": .int(Int64(r.page)), "outcome": .string(r.outcome.rawValue)]
            if !r.methods.isEmpty { o["methods"] = .array(r.methods.map { .string($0) }) }
            if let d = r.detail { o["detail"] = .string(d) }
            return .object(o)
        }
        let review = records.filter { $0.outcome.needsReview }.map { AnyCodable.AnySendable.int(Int64($0.page)) }
        return [metadataKey: AnyCodable(.array(rows)), reviewKey: AnyCodable(.array(review))]
    }

    /// The outcomes read back from document metadata (empty when the reader recorded none — an older reading).
    public static func records(fromMetadata meta: [String: AnyCodable]) -> [PageOutcomeRecord] {
        guard case .array(let rows)? = meta[metadataKey]?.value else { return [] }
        return rows.compactMap { row in
            guard case .object(let o) = row, case .int(let p)? = o["page"], case .string(let raw)? = o["outcome"],
                  let outcome = PageReadingOutcome(rawValue: raw) else { return nil }
            var methods: [String] = []
            if case .array(let ms)? = o["methods"] { methods = ms.compactMap { if case .string(let s) = $0 { return s }; return nil } }
            var detail: String?
            if case .string(let d)? = o["detail"] { detail = d }
            return PageOutcomeRecord(page: Int(p), outcome: outcome, methods: methods, detail: detail)
        }
    }

    /// The outcomes from the stored metadata JSON of a source document.
    public static func records(fromMetadataJSON json: String?) -> [PageOutcomeRecord] {
        guard let json, let data = json.data(using: .utf8) else { return [] }
        do {
            return records(fromMetadata: try JSONDecoder().decode([String: AnyCodable].self, from: data))
        } catch {
            KalsmritikoshLog.ingestion.error("Page outcomes not readable from document metadata: \(String(describing: error), privacy: .public)")
            return []
        }
    }

    /// The parser warning for a page outcome (nil when the outcome needs none).
    public static func warning(prefix: String, _ record: PageOutcomeRecord, noun: String = "Page") -> ParserWarning? {
        guard let severity = record.outcome.warningSeverity else { return nil }
        let code: String
        switch record.outcome {
        case .emptyPage: code = "\(prefix).empty_page"
        case .noTextDetected: code = "\(prefix).no_text_detected"
        case .visualOnly: code = "\(prefix).visual_only_region"
        case .garbledUnresolved: code = "\(prefix).mojibake_kept"
        case .renderFailed: code = "\(prefix).render_failed"
        case .recognitionFailed: code = "\(prefix).ocr_failed"
        case .recognitionSkipped: code = "\(prefix).ocr_skipped_by_policy"
        case .pageMissing: code = "\(prefix).page_missing"
        case .nativeText, .nativeAndRecognized, .recognized: return nil
        }
        return ParserWarning(severity: severity, code: code, message: "\(noun) \(record.page): \(record.outcome.label).",
                             context: "\(noun.lowercased()) \(record.page)")
    }
}

// MARK: - Fixed confidence values are not measurements

/// How a block's `extractionConfidence` came about. The parsers give recognised text FIXED working values (a scanned PDF
/// page 0.6, an image line or a recognised table 0.7, garbled text kept 0.2) so the ledger can rank and down-weight it.
/// They are not measured recognition accuracy and must never be shown or used as one.
public nonisolated enum ReadingConfidenceBasis: String, Codable, Sendable {
    /// A fixed working value set by the reader for every block of its kind — not measured.
    case fixedNotMeasured
    /// The value the recogniser reported for this text — a recogniser score, still not a measured accuracy.
    case recognizerReported
    /// The document's own text layer.
    case nativeText

    /// The block attribute carrying the basis.
    public static let attributeKey = "confidenceBasis"

    /// The fixed working values (named so no parser writes a bare number that looks measured).
    public static let pdfRecognizedPage = 0.6
    public static let recognizedLineOrTable = 0.7
    public static let garbledTextKept = 0.2

    /// The attribute pair a parser adds to a block whose confidence is one of the fixed values.
    public static var fixedAttribute: [String: AnyCodable] { [attributeKey: AnyCodable(.string(fixedNotMeasured.rawValue))] }
}

extension EvidenceBlock {
    /// Whether this block's confidence is a measured value. Recognised text (OCR, vision, speech, a service) is never
    /// measured here: its confidence is a fixed working value or a recogniser score, so it is not shown as accuracy.
    public nonisolated var confidenceIsMeasured: Bool {
        if case .string(let basis)? = attributes[ReadingConfidenceBasis.attributeKey]?.value {
            return basis == ReadingConfidenceBasis.nativeText.rawValue
        }
        return extractionMethod == .native || extractionMethod == .manual
    }
}

// MARK: - Region readings

/// What an engine read in one region image: lines in reading order, each with its box when the engine reports one
/// (normalised to the region image, origin bottom-left, in the image's stored orientation).
public nonisolated struct OCRRegionReading: Sendable, Equatable {
    public var lines: [OCRLine]
    /// False when the engine does not report boxes (the lines' boxes are zero): overlap is then decided by text alone.
    public var boxesKnown: Bool
    /// The orientation each line was read in ("up", "right", "down", "left"), parallel to `lines` (empty when unknown).
    public var orientations: [String]

    public init(lines: [OCRLine], boxesKnown: Bool, orientations: [String] = []) {
        self.lines = lines
        self.boxesKnown = boxesKnown
        self.orientations = orientations
    }

    public static let empty = OCRRegionReading(lines: [], boxesKnown: true)
}

/// Mapping a box Vision reports for an image read at an orientation back to the image's stored frame. Vision returns
/// boxes normalised in the ORIENTED (displayed) image, origin bottom-left; a region's lines read at different
/// orientations are compared in the stored frame.
public nonisolated enum OrientedBox {
    public static func storedFrame(_ box: CGRect, orientation: CGImagePropertyOrientation) -> CGRect {
        func map(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
            switch orientation {
            case .down, .downMirrored: return CGPoint(x: 1 - u, y: 1 - v)
            case .right, .rightMirrored: return CGPoint(x: 1 - v, y: u)
            case .left, .leftMirrored: return CGPoint(x: v, y: 1 - u)
            default: return CGPoint(x: u, y: v)
            }
        }
        let a = map(box.minX, box.minY), b = map(box.maxX, box.maxY)
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    public static func name(_ orientation: CGImagePropertyOrientation) -> String {
        switch orientation {
        case .right, .rightMirrored: return "right"
        case .down, .downMirrored: return "down"
        case .left, .leftMirrored: return "left"
        default: return "up"
        }
    }

    /// How much of the smaller box the two share (0…1) — the overlap test for "same place".
    public static func sharedFraction(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let i = a.intersection(b)
        guard !i.isNull, !i.isEmpty else { return 0 }
        let smaller = min(a.width * a.height, b.width * b.height)
        return smaller > 0 ? (i.width * i.height) / smaller : 0
    }
}

// MARK: - "Read anyway" for images skipped by policy

/// Images the person asked to read although a policy skipped them (narrower than the size threshold, or recognition
/// switched off for imports). Keyed by the SHA-256 of the image bytes, so the request follows the content, not a path.
/// The UI calls `request(contentHash:)` (or `request(fileAt:)`) and then reads the file again; the image reader then
/// recognises it whatever its size.
public nonisolated enum ImageOCRForceRead {
    static let defaultsKey = "ocr.forceRead.contentHashes"
    /// Requests kept at most (oldest dropped).
    static let limit = 2000

    public static func request(contentHash: String, defaults: UserDefaults = AppDefaults.store) {
        var list = defaults.stringArray(forKey: defaultsKey) ?? []
        guard !list.contains(contentHash) else { return }
        list.append(contentHash)
        if list.count > limit { list.removeFirst(list.count - limit) }
        defaults.set(list, forKey: defaultsKey)
    }

    /// Ask for the file's image to be read anyway. False when the file could not be read to identify it.
    @discardableResult
    public static func request(fileAt url: URL, defaults: UserDefaults = AppDefaults.store) -> Bool {
        do {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            request(contentHash: StructuralDigest.sha256(data), defaults: defaults)
            return true
        } catch {
            KalsmritikoshLog.ingestion.error("Read anyway: image not readable to identify it: \(error.localizedDescription, privacy: .private)")
            return false
        }
    }

    public static func isRequested(contentHash: String, defaults: UserDefaults = AppDefaults.store) -> Bool {
        (defaults.stringArray(forKey: defaultsKey) ?? []).contains(contentHash)
    }

    public static func withdraw(contentHash: String, defaults: UserDefaults = AppDefaults.store) {
        var list = defaults.stringArray(forKey: defaultsKey) ?? []
        list.removeAll { $0 == contentHash }
        defaults.set(list, forKey: defaultsKey)
    }
}

/// The size policy that skips recognition for tiny images (tracking pixels, icons, spacers) and the reason it reports.
public nonisolated enum ImageOCRPolicy {
    public static let minimumSide = 64
    public static let minimumArea = 64 * 64

    /// Machine reasons recorded with a `.recognitionSkipped` outcome.
    public static let belowSizeThreshold = "belowSizeThreshold"
    public static let recognitionOff = "recognitionOff"

    /// Known dimensions below the threshold (unknown dimensions fail open to recognition).
    public static func tooSmall(width: Int, height: Int) -> Bool {
        width > 0 && height > 0 && (min(width, height) < minimumSide || width * height < minimumArea)
    }

    /// Why recognition would be skipped for an image of this size (nil = it is read). A "Read anyway" request reads it.
    public static func skipReason(width: Int, height: Int, recognitionOn: Bool, forced: Bool) -> String? {
        if forced { return nil }
        if !recognitionOn { return recognitionOff }
        return tooSmall(width: width, height: height) ? belowSizeThreshold : nil
    }

    /// English explanation of a skip reason, shown beside "Read anyway".
    public static func explanation(_ reason: String) -> String {
        switch reason {
        case belowSizeThreshold:
            return "Skipped by policy: the image is narrower than \(minimumSide) pixels on one side (a long strip can still hold an ID). Use Read anyway to read it."
        case recognitionOff:
            return "Skipped by policy: text recognition during import is switched off. Use Read anyway to read this image."
        default:
            return "Skipped by policy. Use Read anyway to read it."
        }
    }
}
