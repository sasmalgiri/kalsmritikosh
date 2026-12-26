//
//  ApprovedTextResolver.swift
//  Kalsmritikosh
//
//  Evidence reading W2 (owner 2026-12-18; Human Review brief §1 default scope, §4 A, §4 C 5, §4 D) — THE one reader of
//  transcribed case text on the Mac. A scanned page, a photo's text, an OCR layer, an AI transcription, handwriting, a
//  typed substitute or a speech transcript is case text only through the current approval of that exact transcription in
//  that case: the occurrence's pointer, its decision at the occurrence's generation, the revision that decision names with
//  its digest, and the original's digest still matching the source version. Drafts and machine readings are never read
//  here and never unioned with approved text. Ordinary born-digital text keeps its existing path unchanged.
//

import Foundation
import os

/// The shared review rule (brief §1 default scope). Confidence never approves.
public nonisolated enum TranscriptionReviewPolicy {
    /// Evidence-block extraction methods whose text needs a person's approval (Vision OCR, layout vision, speech, typed
    /// substitutes, external services). `native` (the format's own text layer) keeps its existing path.
    public static let reviewRequiredMethods: Set<String> = ["ocr", "vision", "asr", "manual", "api"]

    public static func requiresReview(extractionMethod raw: String) -> Bool { reviewRequiredMethods.contains(raw) }

    /// A document's content with no evidence blocks: its text came from a picture or a recording when the file is one
    /// (an earlier loader's OCR or transcript) — indeterminate, so review-required.
    public static func requiresReview(sourceTypeWithoutBlocks raw: String) -> Bool {
        guard let type = SourceType(rawValue: raw) else { return false }
        return [.image, .audio, .video].contains(type.category)
    }

    /// The headers the app wrote on AI transcriptions it imported as documents (Read with AI before v237, Transcribe a
    /// recording). Such a document is a machine reading that looks like ordinary text: quarantined from case use.
    public static let machineTranscriptHeaders = ["AI TRANSCRIPTION — NOT THE ORIGINAL DOCUMENT",
                                                  "AI TRANSCRIPTION OF A RECORDING — NOT THE RECORDING"]

    public static func isMachineTranscriptDocument(_ text: String) -> Bool {
        let head = text.prefix(80)
        return machineTranscriptHeaders.contains { head.hasPrefix($0) }
    }

    /// A machine reading's outcome: empty (nothing readable — proves nothing), uncertain (the reader marked what it could
    /// not read), or text.
    public static func outcome(of text: String) -> TranscriptionReadingOutcome {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return .empty }
        let lower = t.lowercased()
        if lower.contains("[illegible]") || lower.contains("[uncertain") || lower.contains("[inaudible]") { return .uncertain }
        return .text
    }
}

/// One current approval: the exact approved text of one occurrence.
public nonisolated struct ApprovedTranscription: Sendable, Hashable {
    public let occurrenceID: UUID
    public let caseID: UUID
    public let sourceVersionID: UUID
    public let objectID: UUID?
    public let partKey: String
    public let span: TranscriptionSpan
    public let generation: Int
    public let decisionID: UUID
    public let revisionID: UUID
    public let text: String
    public let textSHA256: String
    public let approvedBy: String
    public let approvedAt: Date
}

/// What the case may read of one document part.
public nonisolated struct CaseTextResolution: Sendable, Hashable {
    /// The case text: born-digital text unchanged; review-required pages replaced by their approved text or left out.
    public let text: String
    /// Whether any part of the document needs review (OCR, AI, speech, typed substitute, AI transcription document).
    public let reviewRequired: Bool
    /// Pages whose text waits for review (left out of the case).
    public let withheldPages: [Int]
    /// The approvals the text includes (bind derived work to them: occurrence + generation + digest).
    public let approvals: [ApprovedTranscription]
    /// A document that is an imported AI transcription (quarantined whole).
    public let quarantinedTranscript: Bool
    /// Release list A3 (2026-12-21): pages whose unchecked machine reading the risk rule let through — in `text`, each
    /// under "[Machine read, not checked]".
    public var uncheckedPages: [Int] = []
    /// A recording's unchecked transcript lines included the same way (clear recording, risk-based case).
    public var uncheckedSpeech = false
}

public final class ApprovedTextResolver: Sendable {
    private let database: Database
    public init(database: Database) { self.database = database }

    /// The current approvals of a case's source version (optionally one part: the part's own and whole-version ones).
    /// Checks the reader may open the case; every row is verified (pointer, generation, decision, revision digest, the
    /// original's digest now) — a row that fails any check is left out.
    public func approved(caseID: UUID, sourceVersionID: UUID, partKey: String? = nil) async throws -> [ApprovedTranscription] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let rows = try await database.query("""
            SELECT o.id, o.knowledge_object_id, o.part_key, o.span_kind, o.span_start, o.span_end, o.generation, d.id, d.actor, d.decided_at,
                   r.id, r.text, r.text_sha256, o.original_sha256, lower(sv.content_hash), d.source_sha256
            FROM transcription_occurrences o
            JOIN transcription_decisions d ON d.id = o.current_decision_id AND d.occurrence_id = o.id AND d.generation = o.generation AND d.action = 'approve'
            JOIN transcription_revisions r ON r.id = d.revision_id AND r.occurrence_id = o.id AND r.text_sha256 = d.revision_sha256
            JOIN source_versions sv ON sv.id = o.source_version_id
            WHERE upper(o.case_id) = upper(?) AND o.source_version_id = ?
            ORDER BY o.span_start, o.part_key;
            """, [.uuid(caseID), .uuid(sourceVersionID)])
        var out: [ApprovedTranscription] = []
        for r in rows {
            guard let occ = r.uuid(0), let kind = TranscriptionSpan.Kind(rawValue: r.string(3) ?? ""), let decision = r.uuid(7),
                  let revision = r.uuid(10), let text = r.string(11), let sha = r.string(12) else { continue }
            let part = r.string(2) ?? ""
            if let partKey, part != partKey, !part.isEmpty { continue }
            let original = r.string(13) ?? ""
            guard TranscriptionReviewRepository.sha256(text) == sha, original == r.string(14), original == r.string(15) else {
                KalsmritikoshLog.storage.notice("Approved text left out: its digest or its original's no longer matches (occurrence \(occ.uuidString.prefix(8), privacy: .public))")
                continue
            }
            out.append(ApprovedTranscription(occurrenceID: occ, caseID: caseID, sourceVersionID: sourceVersionID, objectID: r.uuid(1), partKey: part,
                                             span: TranscriptionSpan(kind: kind, start: r.double(4) ?? 0, end: r.double(5) ?? 0),
                                             generation: Int(r.int(6) ?? 0), decisionID: decision, revisionID: revision, text: text, textSHA256: sha,
                                             approvedBy: r.string(8) ?? "", approvedAt: r.date(9) ?? Date(timeIntervalSince1970: 0)))
        }
        return out
    }

    /// Whether derived work bound to (occurrence, generation, digest) is still current — false at once after a withdrawal,
    /// a replacement or a correction (brief §4 C 5, §4 D). Recheck before display, export or send.
    public func isCurrent(caseID: UUID, occurrenceID: UUID, generation: Int, textSHA256: String) async throws -> Bool {
        let row = try await database.query("""
            SELECT r.text_sha256 FROM transcription_occurrences o
            JOIN transcription_decisions d ON d.id = o.current_decision_id AND d.generation = o.generation AND d.action = 'approve'
            JOIN transcription_revisions r ON r.id = d.revision_id
            WHERE o.id = ? AND upper(o.case_id) = upper(?) AND o.generation = ? LIMIT 1;
            """, [.uuid(occurrenceID), .uuid(caseID), .integer(Int64(generation))]).first
        return row?.string(0) == textSHA256.lowercased()
    }

    /// The text one document part may contribute to a case (the case reader, AI context, exports): born-digital text
    /// unchanged; a page with any review-required block (a mixed page included) replaced by its current approval in this
    /// case, or left out; an imported AI transcription document left out whole. Without a case (`caseID` nil) nothing
    /// transcribed is case text. Never reads a draft and never unions a draft with an approval.
    public func caseText(caseID: UUID?, objectID: UUID, sourceVersionID: UUID?, ownText: String) async throws -> CaseTextResolution {
        if TranscriptionReviewPolicy.isMachineTranscriptDocument(ownText) {
            return CaseTextResolution(text: "", reviewRequired: true, withheldPages: [], approvals: [], quarantinedTranscript: true)
        }
        let methods = TranscriptionReviewPolicy.reviewRequiredMethods.sorted().map { "'\($0)'" }.joined(separator: ",")
        let hasReview = !(try await database.query("""
            SELECT 1 FROM evidence_blocks b JOIN evidence_block_objects o ON o.evidence_block_id = b.id
            WHERE o.knowledge_object_id = ? AND b.superseded_by_run IS NULL AND b.extraction_method IN (\(methods)) LIMIT 1;
            """, [.uuid(objectID)])).isEmpty
        var wholeObjectNeedsReview = false
        if !hasReview, try await database.query("""
            SELECT 1 FROM evidence_block_objects o JOIN evidence_blocks b ON b.id = o.evidence_block_id
            WHERE o.knowledge_object_id = ? AND b.superseded_by_run IS NULL LIMIT 1;
            """, [.uuid(objectID)]).isEmpty,
           let type = try await database.query("SELECT source_type FROM knowledge_objects WHERE id = ? LIMIT 1;", [.uuid(objectID)]).first?.string(0) {
            wholeObjectNeedsReview = TranscriptionReviewPolicy.requiresReview(sourceTypeWithoutBlocks: type)
        }
        var approvals: [ApprovedTranscription] = []
        // D8 (2026-12-21) — a recording's transcript is approved by time piece; those approvals stand in for its speech lines.
        var timeApprovals: [ApprovedTranscription] = []
        if let caseID, let sourceVersionID {
            let all = try await approved(caseID: caseID, sourceVersionID: sourceVersionID, partKey: objectID.uuidString)
            approvals = all.filter { $0.span.kind == .page }
            timeApprovals = all.filter { $0.span.kind == .time }
        }
        // Born-digital: no review-required content — the existing path, unchanged (approved pages of a page the Mac could
        // not read at all are added after it).
        if !hasReview && !wholeObjectNeedsReview {
            guard !approvals.isEmpty else {
                return CaseTextResolution(text: ownText, reviewRequired: false, withheldPages: [], approvals: [], quarantinedTranscript: false)
            }
            let extra = approvals.map(\.text).joined(separator: "\n\n")
            let text = ownText.isEmpty ? extra : ownText + "\n\n" + extra
            return CaseTextResolution(text: text, reviewRequired: true, withheldPages: [], approvals: approvals, quarantinedTranscript: false)
        }
        var approvedByPage: [Int: ApprovedTranscription] = [:]
        for a in approvals { for p in a.span.pages where approvedByPage[p] == nil { approvedByPage[p] = a } }
        if wholeObjectNeedsReview {
            let all = approvals + timeApprovals
            let text = all.map(\.text).joined(separator: "\n\n")
            return CaseTextResolution(text: text, reviewRequired: true, withheldPages: all.isEmpty ? [1] : [],
                                      approvals: all, quarantinedTranscript: false)
        }
        let blocks = try await database.query("""
            SELECT b.raw_text, b.extraction_method, CASE WHEN json_valid(b.locator) THEN CAST(json_extract(b.locator, '$.page') AS INTEGER) END,
                   CASE WHEN json_valid(b.locator) THEN CAST(json_extract(b.locator, '$.transcriptStart') AS REAL) END
            FROM evidence_blocks b JOIN evidence_block_objects o ON o.evidence_block_id = b.id
            WHERE o.knowledge_object_id = ? AND b.superseded_by_run IS NULL
            ORDER BY b.ordinal, b.rowid;
            """, [.uuid(objectID)])
        func isSpeech(_ b: SQLRow) -> Bool { b.string(1) == "asr" && b.double(3) != nil }
        // Release list A3 (owner 2026-12-21): an unapproved machine reading is left out only when it is risky; one the rule
        // lets through (a page the online AI judged printed with no other risk sign, a clear recording — in a case that does
        // not check every reading) is included under its label. Assessed once per page / recording window.
        let risk = MachineReadingRiskRepository(database: database)
        var strict = true
        var kinds: [String: MachineReadingRisk.PageKind] = [:]
        var checks: [String: MachineReadingRisk.ReadingVerdict] = [:]
        if let caseID, let sourceVersionID {
            strict = try await risk.checksEveryReading(caseID: caseID)
            kinds = try await risk.kinds(sourceVersionID: sourceVersionID)
            checks = try await risk.checks(sourceVersionID: sourceVersionID)
        }
        var pageVerdict: [Int: Bool] = [:]
        var windowVerdict: [Int: Bool] = [:]
        func usable(page: Int) async throws -> Bool {
            if let v = pageVerdict[page] { return v }
            guard let caseID, let sourceVersionID, !strict else { pageVerdict[page] = false; return false }
            let text = blocks.filter { !isSpeech($0) && Int($0.int(2) ?? 1) == page }.compactMap { $0.string(0) }.joined(separator: "\n")
            let v = try await !risk.assess(caseID: caseID, objectID: objectID, sourceVersionID: sourceVersionID, span: .page(page),
                                           text: text, method: nil, strict: strict, kinds: kinds, checks: checks).needsPerson
            pageVerdict[page] = v
            return v
        }
        func usable(speechAt t: Double) async throws -> Bool {
            let window = TranscriptionReviewRepository.speechWindow
            let w = Int(max(0, t) / window)
            if let v = windowVerdict[w] { return v }
            guard let caseID, let sourceVersionID, !strict else { windowVerdict[w] = false; return false }
            let span = TranscriptionSpan.time(Double(w) * window, Double(w + 1) * window)
            let text = blocks.filter { isSpeech($0) && Int(max(0, $0.double(3) ?? 0) / window) == w }.compactMap { $0.string(0) }.joined(separator: "\n")
            let v = try await !risk.assess(caseID: caseID, objectID: objectID, sourceVersionID: sourceVersionID, span: span,
                                           text: text, method: "asr", strict: strict, kinds: kinds, checks: checks).needsPerson
            windowVerdict[w] = v
            return v
        }
        var uncheckedPages: Set<Int> = []
        var uncheckedSpeech = false
        let label = "[\(MachineReadingRisk.uncheckedLabel)]"
        // A page holding any review-required block is reviewed as a whole page (mixed pages included); a recording's
        // timed speech lines are reviewed by time piece instead.
        let reviewPages = Set(blocks.filter { !isSpeech($0) && TranscriptionReviewPolicy.requiresReview(extractionMethod: $0.string(1) ?? "native") }
            .map { Int($0.int(2) ?? 1) })
        var parts: [String] = []
        var used: Set<UUID> = []
        var withheld: Set<Int> = []
        for b in blocks {
            if isSpeech(b), let t = b.double(3) {
                if let a = timeApprovals.first(where: { t >= $0.span.start && t < max($0.span.end, $0.span.start + 0.001) }) {
                    if !used.contains(a.occurrenceID) { parts.append(a.text); used.insert(a.occurrenceID) }
                } else if try await usable(speechAt: t), let text = b.string(0), !text.isEmpty {
                    parts.append(uncheckedSpeech ? text : label + "\n" + text)
                    uncheckedSpeech = true
                } else {
                    withheld.insert(1)   // the recording (it has no pages): its unchecked transcript is left out
                }
                continue
            }
            let page = Int(b.int(2) ?? 1)
            if !reviewPages.contains(page) {
                if let t = b.string(0), !t.isEmpty { parts.append(t) }
                continue
            }
            if let a = approvedByPage[page] {
                if !used.contains(a.occurrenceID) { parts.append(a.text); used.insert(a.occurrenceID) }
            } else if try await usable(page: page) {
                if let t = b.string(0), !t.isEmpty {
                    parts.append(uncheckedPages.contains(page) ? t : label + "\n" + t)
                    uncheckedPages.insert(page)
                }
            } else {
                withheld.insert(page)
            }
        }
        // Approved pages with no block at all (a page the Mac read as nothing), in page order.
        for a in approvals where !used.contains(a.occurrenceID) { parts.append(a.text); used.insert(a.occurrenceID) }
        let included = (approvals + timeApprovals).filter { used.contains($0.occurrenceID) }
        var resolution = CaseTextResolution(text: ReaderTextCleaner.clean(parts.joined(separator: "\n\n")), reviewRequired: true,
                                            withheldPages: withheld.subtracting(uncheckedPages).sorted(), approvals: included, quarantinedTranscript: false)
        resolution.uncheckedPages = uncheckedPages.sorted()
        resolution.uncheckedSpeech = uncheckedSpeech
        return resolution
    }
}
