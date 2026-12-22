//
//  MachineReadingRisk.swift
//  Kalsmritikosh
//
//  Release list A3 (owner 2026-12-21): RISK-BASED review of machine readings, replacing "every reading waits for a person"
//  (18 Dec). A machine reading needs a person when it is risky; otherwise it is usable at once, labelled "machine read,
//  not checked". A case switched to "Check every machine reading" sends every one to a person. The AI only proposes and
//  triages (it says what a page picture holds); it never approves.
//
//  Risky (each a reason, all said to the reviewer):
//    • the case checks every machine reading;
//    • a finding cites it;
//    • the reader marked what it could not read ([illegible], [uncertain …], [inaudible]);
//    • its language looks wrong (OCRLanguageReport.suspectKey);
//    • a PDF page's text layer disagrees with what was recognised (readingRole brokenTextLayer / conflictingReading);
//    • a scan or photo the online AI did not judge PRINTED — handwritten, mixed, unsure, or not judged at all (no Online:
//      Apple's recogniser cannot tell handwriting from print — measured 2026-12-21: handwriting at confidence 1.0, clean
//      Chinese and Hindi print at 0.5 — so without that judgement a picture stays to check; owner's choice);
//    • a recording whose measured recognition confidence is below `speechConfidenceMinimum`, or whose language was not
//      known to the recogniser;
//    • any other machine reading (an AI's page transcription, a typed substitute, an external service) — a person checks it.
//

import Foundation
import os

public nonisolated enum MachineReadingRisk {

    /// What the online AI said a page picture holds (v240 machine_reading_kinds).
    public enum PageKind: String, Sendable, CaseIterable, Codable {
        case printed, handwritten, mixed, unsure
    }

    public enum Reason: String, Sendable, CaseIterable, Codable {
        case strictCase, usedInFinding, uncertainMarks, wrongLanguage, textLayerDisagrees
        case handwritten, mixedHandwriting, kindUnsure, notClassified
        case lowSpeechConfidence, speechLanguageUnknown
        case otherReading
    }

    public struct Inputs: Sendable, Equatable {
        /// The reading's method (TranscriptionMethod raw value: ocr, vision, asr, ai, manual, …).
        public var method: String
        public var pageKind: PageKind?
        public var languageSuspect = false
        public var textLayerDisagrees = false
        public var uncertainMarks = false
        /// Mean measured confidence of a recording's lines (nil: not measured).
        public var speechConfidence: Double?
        public var speechLanguageKnown: Bool?
        public var usedInFinding = false
        public var strict = false

        public init(method: String, pageKind: PageKind? = nil) {
            self.method = method
            self.pageKind = pageKind
        }
    }

    public struct Assessment: Sendable, Equatable {
        public let reasons: [Reason]
        /// A person checks it before it is case text; otherwise it is usable now, labelled "machine read, not checked".
        public var needsPerson: Bool { !reasons.isEmpty }
        public static let usable = Assessment(reasons: [])
    }

    /// The least measured recognition confidence a recording's lines may have on average to be usable unchecked.
    public static let speechConfidenceMinimum = 0.75

    /// The label every usable, unchecked machine reading carries where it is used.
    public static let uncheckedLabel = "Machine read, not checked"

    public static func assess(_ i: Inputs) -> Assessment {
        var r: [Reason] = []
        if i.strict { r.append(.strictCase) }
        if i.usedInFinding { r.append(.usedInFinding) }
        if i.uncertainMarks { r.append(.uncertainMarks) }
        if i.languageSuspect { r.append(.wrongLanguage) }
        if i.textLayerDisagrees { r.append(.textLayerDisagrees) }
        switch i.method {
        case "ocr", "vision":
            switch i.pageKind {
            case .printed?: break
            case .handwritten?: r.append(.handwritten)
            case .mixed?: r.append(.mixedHandwriting)
            case .unsure?: r.append(.kindUnsure)
            case nil: r.append(.notClassified)
            }
        case "asr":
            if (i.speechConfidence ?? 0) < speechConfidenceMinimum { r.append(.lowSpeechConfidence) }
            if i.speechLanguageKnown == false { r.append(.speechLanguageUnknown) }
        default:
            r.append(.otherReading)
        }
        return Assessment(reasons: r)
    }

    /// The online AI's reply to "printed, handwritten, mixed or unsure?" — one line per picture label. A label the reply
    /// answers with no known word is `unsure` (a person checks it); a label it does not answer at all is left out (asked
    /// again next time).
    public static func parseKinds(_ reply: String, labels: [String]) -> [String: PageKind] {
        var out: [String: PageKind] = [:]
        let wanted = Dictionary(labels.map { ($0.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        for raw in reply.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \t*-•=`\"“”"))
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: CharacterSet(charactersIn: " \t*`\"“”")).lowercased()
            guard let label = wanted[key], out[label] == nil else { continue }
            let answer = line[line.index(after: colon)...].lowercased()
            let words = Set(answer.split(whereSeparator: { !$0.isLetter }).map(String.init))
            let said = PageKind.allCases.filter { words.contains($0.rawValue) }
            out[label] = said.count == 1 ? said[0] : .unsure
        }
        return out
    }
}

/// The ledger side of the rule: the online AI's page judgements, a case's switch, and the signals of one reading.
public final class MachineReadingRiskRepository: Sendable {
    private let database: Database
    public init(database: Database) { self.database = database }

    // MARK: The AI's judgement of a page picture

    public func recordKind(sourceVersionID: UUID, partKey: String, page: Int, kind: MachineReadingRisk.PageKind, model: String,
                           imageSHA256: String, at when: Date = Date()) async throws {
        try await database.exec("""
            INSERT INTO machine_reading_kinds (id, source_version_id, part_key, page, kind, model, image_sha256, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?);
            """, [.uuid(UUID()), .uuid(sourceVersionID), .text(partKey), .integer(Int64(max(1, page))), .text(kind.rawValue),
                  .text(model), .text(imageSHA256.lowercased()), .real(when.timeIntervalSince1970)])
    }

    /// The newest judgement of each page of a source version, keyed "partKey|page" (a whole-version judgement has part "").
    public func kinds(sourceVersionID: UUID) async throws -> [String: MachineReadingRisk.PageKind] {
        let rows = try await database.query("""
            SELECT part_key, page, kind FROM machine_reading_kinds WHERE source_version_id = ? ORDER BY created_at ASC, rowid ASC;
            """, [.uuid(sourceVersionID)])
        var out: [String: MachineReadingRisk.PageKind] = [:]
        for r in rows {
            guard let kind = MachineReadingRisk.PageKind(rawValue: r.string(2) ?? "") else { continue }
            out["\(r.string(0) ?? "")|\(r.int(1) ?? 1)"] = kind
        }
        return out
    }

    /// The pages of a document part the Mac read from a picture (OCR / vision) that the online AI has not judged yet.
    public func pagesToJudge(objectID: UUID, sourceVersionID: UUID) async throws -> [Int] {
        let rows = try await database.query("""
            SELECT DISTINCT COALESCE(CASE WHEN json_valid(b.locator) THEN CAST(json_extract(b.locator, '$.page') AS INTEGER) END, 1)
            FROM evidence_blocks b JOIN evidence_block_objects o ON o.evidence_block_id = b.id
            WHERE o.knowledge_object_id = ? AND b.superseded_by_run IS NULL AND b.extraction_method IN ('ocr','vision');
            """, [.uuid(objectID)])
        let judged = try await kinds(sourceVersionID: sourceVersionID)
        return rows.compactMap { $0.int(0).map { max(1, Int($0)) } }
            .filter { judged["\(objectID.uuidString)|\($0)"] == nil && judged["|\($0)"] == nil }
            .sorted()
    }

    // MARK: A case's switch

    /// Whether the case checks every machine reading (its newest rule; none: risk-based).
    public func checksEveryReading(caseID: UUID) async throws -> Bool {
        try await database.query("""
            SELECT check_every_reading FROM case_reading_policies WHERE upper(case_id) = upper(?) ORDER BY created_at DESC, rowid DESC LIMIT 1;
            """, [.uuid(caseID)]).first?.int(0) == 1
    }

    public func setChecksEveryReading(caseID: UUID, _ on: Bool, actor: String, at when: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .administer)
        try await database.exec("""
            INSERT INTO case_reading_policies (id, case_id, check_every_reading, actor, created_at) VALUES (?, ?, ?, ?, ?);
            """, [.uuid(UUID()), .uuid(caseID), .integer(on ? 1 : 0), .text(actor), .real(when.timeIntervalSince1970)])
        KalsmritikoshLog.storage.notice("Case review rule set: \(on ? "check every machine reading" : "risk-based", privacy: .public)")
    }

    // MARK: One reading

    /// The rule applied to one reading of a case: a page span (OCR / vision of a scan or photo) or a time span (a
    /// recording's lines) of one document part, `text` the reading's text and `method` its method when known (the newest
    /// revision's); otherwise the blocks' method.
    public func assess(caseID: UUID, objectID: UUID, sourceVersionID: UUID, span: TranscriptionSpan,
                       text: String?, method: String?, strict known: Bool? = nil,
                       kinds knownKinds: [String: MachineReadingRisk.PageKind]? = nil) async throws -> MachineReadingRisk.Assessment {
        let rows = try await database.query("""
            SELECT b.id, b.extraction_method, b.extraction_confidence, b.attributes,
                   COALESCE(CASE WHEN json_valid(b.locator) THEN CAST(json_extract(b.locator, '$.page') AS INTEGER) END, 1),
                   CASE WHEN json_valid(b.locator) THEN CAST(json_extract(b.locator, '$.transcriptStart') AS REAL) END
            FROM evidence_blocks b JOIN evidence_block_objects o ON o.evidence_block_id = b.id
            WHERE o.knowledge_object_id = ? AND b.superseded_by_run IS NULL
              AND (b.extraction_method IN ('ocr','vision','asr')
                   -- A6 (2026-12-22): a PDF page's broken text layer is kept as a NATIVE block marked brokenTextLayer
                   -- beside the reading that replaces it — the disagreement is that block's mark.
                   OR (b.extraction_method = 'native' AND b.attributes LIKE '%brokenTextLayer%'));
            """, [.uuid(objectID)])
        let pages = Set(span.pages)
        let mine = rows.filter { r in
            if span.kind == .time {
                guard r.string(1) == "asr", let t = r.double(5) else { return false }
                return t >= span.start && t < max(span.end, span.start + 0.001)
            }
            return r.string(1) != "asr" && pages.contains(Int(r.int(4) ?? 1))
        }
        var inputs = MachineReadingRisk.Inputs(method: method ?? mine.first { $0.string(1) != "native" }?.string(1)
                                                ?? (span.kind == .time ? "asr" : "ocr"))
        if let known { inputs.strict = known } else { inputs.strict = try await checksEveryReading(caseID: caseID) }
        if let text { inputs.uncertainMarks = TranscriptionReviewPolicy.outcome(of: text) == .uncertain }
        var confidences: [Double] = []
        for r in mine {
            let attrs = Self.attributes(r.string(3))
            if Self.truthy(attrs[OCRLanguageReport.suspectKey]) { inputs.languageSuspect = true }
            if let role = attrs["readingRole"] as? String, ["brokenTextLayer", "conflictingReading"].contains(role) { inputs.textLayerDisagrees = true }
            if r.string(1) == "asr" {
                confidences.append(r.double(2) ?? 0)
                if let known = attrs[TranscriptHandOff.languageKnownKey], !Self.truthy(known) { inputs.speechLanguageKnown = false }
            }
        }
        if !confidences.isEmpty { inputs.speechConfidence = confidences.reduce(0, +) / Double(confidences.count) }
        if span.kind == .page {
            let kinds: [String: MachineReadingRisk.PageKind]
            if let knownKinds { kinds = knownKinds } else { kinds = try await self.kinds(sourceVersionID: sourceVersionID) }
            // Every page of the span must have been judged; the weakest judgement speaks for the span.
            let judged = span.pages.map { kinds["\(objectID.uuidString)|\($0)"] ?? kinds["|\($0)"] }
            if judged.contains(where: { $0 == nil }) { inputs.pageKind = nil }
            else {
                let order: [MachineReadingRisk.PageKind] = [.handwritten, .mixed, .unsure, .printed]
                inputs.pageKind = order.first { k in judged.contains { $0 == k } }
            }
        }
        let ids = mine.compactMap { $0.string(0) }
        if !ids.isEmpty {
            let marks = ids.map { _ in "?" }.joined(separator: ",")
            inputs.usedInFinding = !(try await database.query(
                "SELECT 1 FROM claim_evidence_ref WHERE evidence_block_id IN (\(marks)) LIMIT 1;", ids.map { .text($0) })).isEmpty
        }
        return MachineReadingRisk.assess(inputs)
    }

    static func attributes(_ raw: String?) -> [String: Any] {
        guard let raw, let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return obj
    }

    /// An attribute value that means yes (a JSON true / 1, or AnyCodable's encoding of one).
    static func truthy(_ v: Any?) -> Bool {
        switch v {
        case let b as Bool: return b
        case let n as NSNumber: return n.intValue != 0
        case let s as String: return s == "true" || s == "1"
        case let d as [String: Any]: return d.values.contains { truthy($0) }
        default: return false
        }
    }
}
