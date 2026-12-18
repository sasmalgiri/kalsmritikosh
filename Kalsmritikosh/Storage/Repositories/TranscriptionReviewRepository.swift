//
//  TranscriptionReviewRepository.swift
//  Kalsmritikosh
//
//  Evidence reading W2 (owner 2026-12-18; docs/owner-instructions-2026-12-18-evidence-reading/Kalsmritikosh_Human_Review.md
//  §1, §4 B–D, §4 F) — the Mac approval core over the v237 tables. Machine readings (OCR, AI page readings, AI rescue text,
//  speech, typed substitutes) are kept verbatim as raw readings; each case's page or time span of a source version and part
//  is an occurrence; reviewers save immutable revisions; a decision (approve / hold / withdraw) is appended and moves the
//  occurrence's current-approval pointer in ONE savepoint, together with the rebuild work it requires. A failed write
//  publishes nothing; an operation id already recorded returns its original outcome; an outdated base generation or a
//  changed source is refused (no last writer wins).
//
//  Case-facing readers never read drafts: they use `ApprovedTextResolver`. The reviewer-only `TranscriptionDraftReader`
//  below is for the verification workflow and is never offered to case tools.
//

import CryptoKit
import Foundation
import os

// MARK: - Value types

/// A page (or page range) or a time span of a source version, inclusive. A picture is page 1.
public nonisolated struct TranscriptionSpan: Sendable, Hashable, Codable {
    public enum Kind: String, Sendable, Codable { case page, time }
    public let kind: Kind
    public let start: Double
    public let end: Double

    public init(kind: Kind, start: Double, end: Double) {
        self.kind = kind; self.start = start; self.end = max(start, end)
    }
    public static func page(_ page: Int) -> TranscriptionSpan { TranscriptionSpan(kind: .page, start: Double(page), end: Double(page)) }
    public static func pages(_ first: Int, _ last: Int) -> TranscriptionSpan { TranscriptionSpan(kind: .page, start: Double(first), end: Double(last)) }
    public static func time(_ start: Double, _ end: Double) -> TranscriptionSpan { TranscriptionSpan(kind: .time, start: start, end: end) }

    /// The pages this span covers (empty for a time span).
    public var pages: [Int] {
        guard kind == .page else { return [] }
        let first = Int(start), last = Int(end)
        return last >= first ? Array(first...last) : [first]
    }
}

/// How a reading was produced. `reviewer` = text a person typed or corrected in the review workflow.
public nonisolated enum TranscriptionMethod: String, Sendable, Codable, CaseIterable {
    case ocr, vision, ai, asr, manual, embeddedLayer, reviewer
}

/// Where a machine reading came from.
public nonisolated enum TranscriptionReadingOrigin: String, Sendable, Codable, CaseIterable {
    case ingest, pageReading, scanRescue, retry, manual
}

/// What a machine reading returned — an empty or uncertain result is kept as such, never as text.
public nonisolated enum TranscriptionReadingOutcome: String, Sendable, Codable, CaseIterable {
    case text, empty, uncertain
}

public nonisolated struct TranscriptionRawReading: Sendable, Hashable {
    public let id: UUID
    public let sourceVersionID: UUID
    public let objectID: UUID?
    public let partKey: String
    public let span: TranscriptionSpan
    public let method: TranscriptionMethod
    public let engine: String
    public let engineVersion: String
    public let origin: TranscriptionReadingOrigin
    public let outcome: TranscriptionReadingOutcome
    public let text: String
    public let textSHA256: String
    public let imageSHA256: String?
    public let createdAt: Date
}

public nonisolated struct TranscriptionOccurrence: Sendable, Hashable {
    public let id: UUID
    public let caseID: UUID
    public let sourceVersionID: UUID
    public let objectID: UUID?
    public let partKey: String
    public let span: TranscriptionSpan
    public let originalSHA256: String
    public let pageImageSHA256: String?
    public let generation: Int
    public let currentDecisionID: UUID?
    public let createdAt: Date
}

public nonisolated struct TranscriptionEdit: Sendable, Hashable, Codable {
    public let original: String
    public let replacement: String
    public let reason: String
    public init(original: String, replacement: String, reason: String) {
        self.original = original; self.replacement = replacement; self.reason = reason
    }
}

public nonisolated struct TranscriptionRevision: Sendable, Hashable {
    public enum State: String, Sendable, Codable { case draft, legacyUnverified }
    public let id: UUID
    public let occurrenceID: UUID
    public let caseID: UUID
    public let rawReadingID: UUID?
    public let parentRevisionID: UUID?
    public let text: String
    public let textSHA256: String
    public let language: String?
    public let method: TranscriptionMethod
    public let engine: String
    public let engineVersion: String
    public let edits: [TranscriptionEdit]
    public let baseGeneration: Int
    public let pageChecked: Bool
    public let unresolvedCount: Int
    public let state: State
    public let actor: String
    public let savedAt: Date
}

public nonisolated enum TranscriptionDecisionAction: String, Sendable, Codable { case approve, hold, withdraw }

public nonisolated struct TranscriptionDecision: Sendable, Hashable {
    public let id: UUID
    public let occurrenceID: UUID
    public let caseID: UUID
    public let action: TranscriptionDecisionAction
    public let revisionID: UUID?
    public let revisionSHA256: String?
    public let sourceSHA256: String
    public let pageConfirmed: Bool
    public let generation: Int
    public let actor: String
    public let role: String
    public let reason: String
    public let priorDecisionID: UUID?
    public let decidedAt: Date
}

/// A request to approve one exact revision. The client states what it reviewed; the repository re-checks every fact
/// (actor's permission, occurrence, case, source digest, base generation, revision digest, page check, unresolved marks)
/// inside the savepoint — a request never certifies itself.
public nonisolated struct TranscriptionApprovalRequest: Sendable, Hashable {
    public let operationID: UUID
    public let caseID: UUID
    public let occurrenceID: UUID
    public let revisionID: UUID
    public let revisionSHA256: String
    public let sourceSHA256: String
    public let baseGeneration: Int
    public let pageConfirmed: Bool
    public let actor: String
    public let role: String
    public let reason: String
    public let secondApprover: String?

    public init(operationID: UUID, caseID: UUID, occurrenceID: UUID, revisionID: UUID, revisionSHA256: String, sourceSHA256: String,
                baseGeneration: Int, pageConfirmed: Bool, actor: String, role: String, reason: String = "", secondApprover: String? = nil) {
        self.operationID = operationID; self.caseID = caseID; self.occurrenceID = occurrenceID; self.revisionID = revisionID
        self.revisionSHA256 = revisionSHA256.lowercased(); self.sourceSHA256 = sourceSHA256.lowercased()
        self.baseGeneration = baseGeneration; self.pageConfirmed = pageConfirmed; self.actor = actor; self.role = role
        self.reason = reason; self.secondApprover = secondApprover
    }
}

/// A request to withdraw the current approval (pointer to none) or to hold an occurrence with a reason.
public nonisolated struct TranscriptionWithdrawalRequest: Sendable, Hashable {
    public let operationID: UUID
    public let caseID: UUID
    public let occurrenceID: UUID
    public let action: TranscriptionDecisionAction
    public let baseGeneration: Int
    public let actor: String
    public let role: String
    public let reason: String

    public init(operationID: UUID, caseID: UUID, occurrenceID: UUID, action: TranscriptionDecisionAction = .withdraw,
                baseGeneration: Int, actor: String, role: String, reason: String) {
        self.operationID = operationID; self.caseID = caseID; self.occurrenceID = occurrenceID
        self.action = action == .approve ? .withdraw : action
        self.baseGeneration = baseGeneration; self.actor = actor; self.role = role; self.reason = reason
    }
}

public nonisolated enum TranscriptionDecisionOutcome: Sendable, Hashable {
    /// The decision was written now.
    case committed(decisionID: UUID, generation: Int)
    /// The operation id was already recorded with the same request: its original outcome, nothing written again.
    case alreadyRecorded(decisionID: UUID, generation: Int)

    public var decisionID: UUID {
        switch self { case .committed(let id, _), .alreadyRecorded(let id, _): return id }
    }
    public var generation: Int {
        switch self { case .committed(_, let g), .alreadyRecorded(_, let g): return g }
    }
}

public nonisolated enum TranscriptionReviewError: Error, Equatable, LocalizedError {
    case occurrenceNotFound
    case revisionNotFound
    case sourceMissing
    case sourceChanged
    case staleGeneration(expected: Int, current: Int)
    case revisionDigestMismatch
    case notConfirmed
    case pageNotChecked
    case unresolvedMarks(Int)
    case emptyText
    case operationIDReused
    case nothingToWithdraw
    case reasonRequired
    case writeConflict
    case injectedFailure

    public var errorDescription: String? {
        switch self {
        case .occurrenceNotFound:
            return String(localized: "transcription.error.occurrenceNotFound", defaultValue: "This page is not part of the case's review.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: the page or time span being approved is not in the case.")
        case .revisionNotFound:
            return String(localized: "transcription.error.revisionNotFound", defaultValue: "The reading you reviewed was not found for this page.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: the revision named by the approval does not belong to the page.")
        case .sourceMissing:
            return String(localized: "transcription.error.sourceMissing", defaultValue: "The original is no longer in the ledger, so the reading cannot be approved.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: the original file's version is gone.")
        case .sourceChanged:
            return String(localized: "transcription.error.sourceChanged", defaultValue: "The original changed since you compared it. Compare the reading with the current original again.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: the original's digest differs from the one reviewed.")
        case .staleGeneration:
            return String(localized: "transcription.error.stale", defaultValue: "Someone decided on this page since you opened it. Review the current reading again.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: the page's decision changed after the reviewer opened it (stale submission).")
        case .revisionDigestMismatch:
            return String(localized: "transcription.error.revisionDigest", defaultValue: "The reading changed since you reviewed it. Nothing was approved.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: the text's digest differs from the one reviewed.")
        case .notConfirmed:
            return String(localized: "transcription.error.notConfirmed", defaultValue: "Confirm that you compared the whole page with the original.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: the final page confirmation is missing.")
        case .pageNotChecked:
            return String(localized: "transcription.error.pageNotChecked", defaultValue: "Check the whole page, including anything the reading left out, before approving.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: the saved revision has no completed page check.")
        case .unresolvedMarks(let n):
            return String(localized: "transcription.error.unresolved", defaultValue: "Resolve the marks left on this page first (\(n)).",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: unclear or crossed-out marks remain; the number of marks.")
        case .emptyText:
            return String(localized: "transcription.error.empty", defaultValue: "There is no text to approve. Record the page as having no readable text instead.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: an empty reading cannot be approved as text.")
        case .operationIDReused:
            return String(localized: "transcription.error.operationReused", defaultValue: "This request was already used for a different decision. Nothing was changed.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: a duplicate operation id with different content.")
        case .nothingToWithdraw:
            return String(localized: "transcription.error.nothingToWithdraw", defaultValue: "This page has no approved reading to withdraw.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: withdraw was asked on a page with no approval.")
        case .reasonRequired:
            return String(localized: "transcription.error.reasonRequired", defaultValue: "Give a reason.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: hold or withdraw needs a reason.")
        case .writeConflict, .injectedFailure:
            return String(localized: "transcription.error.notSaved", defaultValue: "The decision could not be saved. Nothing was published; try again.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: the approval transaction failed and was rolled back.")
        }
    }
}

/// Test-only fault points inside the decision savepoint. Production never sets them.
public nonisolated enum TranscriptionReviewFaults {
    /// Throw after the decision and the pointer were written, before the rebuild work — the savepoint must roll back.
    @TaskLocal public static var failAfterPointer: Bool = false
}

// MARK: - Repository

public final class TranscriptionReviewRepository: Sendable {
    private let database: Database
    public init(database: Database) { self.database = database }

    nonisolated static func sha256(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// The original's digest of a source version (lower-case hex), nil when the version is not in the ledger.
    public func originalSHA256(sourceVersionID: UUID) async throws -> String? {
        try await database.query("SELECT lower(content_hash) FROM source_versions WHERE id = ? LIMIT 1;", [.uuid(sourceVersionID)]).first?.string(0)
    }

    /// The ledger's version of an original found by its bytes' digest (the current one first) and its one part, when the
    /// version has exactly one object. Nil when the original is not in the ledger.
    public func versionForOriginal(sha256: String) async throws -> (sourceVersionID: UUID, objectID: UUID?)? {
        guard let row = try await database.query("""
            SELECT id, logical_source_id FROM source_versions WHERE lower(content_hash) = lower(?) ORDER BY is_current DESC, created_at DESC LIMIT 1;
            """, [.text(sha256)]).first, let version = row.uuid(0) else { return nil }
        let objects = try await database.query("SELECT id FROM knowledge_objects WHERE file_id = ? LIMIT 2;", [.text(row.string(1) ?? "")])
            .compactMap { $0.uuid(0) }
        return (version, objects.count == 1 ? objects[0] : nil)
    }

    // MARK: Raw readings

    /// Keep one machine reading verbatim. The outcome is the reading's own (an empty reply is `empty`, never text).
    @discardableResult
    public func recordRawReading(id: UUID = UUID(), sourceVersionID: UUID, objectID: UUID?, partKey: String? = nil, span: TranscriptionSpan,
                                 method: TranscriptionMethod, engine: String, engineVersion: String = "", origin: TranscriptionReadingOrigin,
                                 text: String, imageSHA256: String? = nil, at date: Date = Date()) async throws -> TranscriptionRawReading {
        let outcome = TranscriptionReviewPolicy.outcome(of: text)
        let reading = TranscriptionRawReading(id: id, sourceVersionID: sourceVersionID, objectID: objectID,
                                              partKey: partKey ?? objectID?.uuidString ?? "", span: span, method: method, engine: engine,
                                              engineVersion: engineVersion, origin: origin, outcome: outcome, text: text,
                                              textSHA256: Self.sha256(text), imageSHA256: imageSHA256, createdAt: date)
        try await database.exec("""
            INSERT INTO transcription_raw_readings (id, source_version_id, knowledge_object_id, part_key, span_kind, span_start, span_end, method,
                engine, engine_version, origin, outcome, text, text_sha256, image_sha256, created_at)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
            """, [.uuid(id), .uuid(sourceVersionID), objectID.map { .uuid($0) } ?? .null, .text(reading.partKey), .text(span.kind.rawValue),
                  .real(span.start), .real(span.end), .text(method.rawValue), .text(engine), .text(engineVersion), .text(origin.rawValue),
                  .text(outcome.rawValue), .text(text), .text(reading.textSHA256), .optionalText(imageSHA256), .date(date)])
        return reading
    }

    /// The machine readings of a source version (one part, or all parts), oldest first.
    public func rawReadings(sourceVersionID: UUID, partKeys: Set<String>? = nil) async throws -> [TranscriptionRawReading] {
        let rows = try await database.query("""
            SELECT id, source_version_id, knowledge_object_id, part_key, span_kind, span_start, span_end, method, engine, engine_version, origin,
                   outcome, text, text_sha256, image_sha256, created_at
            FROM transcription_raw_readings WHERE source_version_id = ? ORDER BY created_at ASC, rowid ASC;
            """, [.uuid(sourceVersionID)])
        return rows.compactMap(Self.parseRawReading).filter { partKeys == nil || partKeys?.contains($0.partKey) == true }
    }

    nonisolated static func parseRawReading(_ r: SQLRow) -> TranscriptionRawReading? {
        guard let id = r.uuid(0), let version = r.uuid(1), let kind = TranscriptionSpan.Kind(rawValue: r.string(4) ?? ""),
              let method = TranscriptionMethod(rawValue: r.string(7) ?? ""), let origin = TranscriptionReadingOrigin(rawValue: r.string(10) ?? ""),
              let outcome = TranscriptionReadingOutcome(rawValue: r.string(11) ?? "") else { return nil }
        return TranscriptionRawReading(id: id, sourceVersionID: version, objectID: r.uuid(2), partKey: r.string(3) ?? "",
                                       span: TranscriptionSpan(kind: kind, start: r.double(5) ?? 0, end: r.double(6) ?? 0), method: method,
                                       engine: r.string(8) ?? "", engineVersion: r.string(9) ?? "", origin: origin, outcome: outcome,
                                       text: r.string(12) ?? "", textSHA256: r.string(13) ?? "", imageSHA256: r.string(14),
                                       createdAt: r.date(15) ?? Date(timeIntervalSince1970: 0))
    }

    // MARK: Occurrences

    /// The occurrence of a case's page or time span of one source version and part — created (with no approval) when new.
    public func registerOccurrence(caseID: UUID, sourceVersionID: UUID, objectID: UUID?, partKey: String? = nil, span: TranscriptionSpan,
                                   originalSHA256: String, pageImageSHA256: String? = nil, at date: Date = Date()) async throws -> TranscriptionOccurrence {
        let part = partKey ?? objectID?.uuidString ?? ""
        let sha = originalSHA256.lowercased()
        let newID = UUID()
        return try await database.withSavepoint("tr_occ_\(UUID().uuidString.prefix(8))") { db in
            if let found = try Self.findOccurrence(db, caseID: caseID, sourceVersionID: sourceVersionID, partKey: part, span: span) { return found }
            try db.exec("""
                INSERT INTO transcription_occurrences (id, case_id, source_version_id, knowledge_object_id, part_key, span_kind, span_start, span_end,
                    original_sha256, page_image_sha256, generation, current_decision_id, created_at)
                VALUES (?,?,?,?,?,?,?,?,?,?,0,NULL,?);
                """, [.uuid(newID), .uuid(caseID), .uuid(sourceVersionID), objectID.map { .uuid($0) } ?? .null, .text(part), .text(span.kind.rawValue),
                      .real(span.start), .real(span.end), .text(sha), .optionalText(pageImageSHA256), .date(date)])
            guard let made = try Self.occurrence(db, id: newID) else { throw TranscriptionReviewError.occurrenceNotFound }
            return made
        }
    }

    public func occurrence(id: UUID) async throws -> TranscriptionOccurrence? {
        try await database.withSavepoint("tr_occ_r_\(UUID().uuidString.prefix(8))") { db in try Self.occurrence(db, id: id) }
    }

    /// The case's occurrences of one source version, by span.
    public func occurrences(caseID: UUID, sourceVersionID: UUID) async throws -> [TranscriptionOccurrence] {
        try await database.query("SELECT \(Self.occurrenceColumns) FROM transcription_occurrences WHERE upper(case_id) = upper(?) AND source_version_id = ? ORDER BY span_start, part_key;",
                                 [.uuid(caseID), .uuid(sourceVersionID)]).compactMap(Self.parseOccurrence)
    }

    static let occurrenceColumns = """
        id, case_id, source_version_id, knowledge_object_id, part_key, span_kind, span_start, span_end, original_sha256, page_image_sha256,
        generation, current_decision_id, created_at
        """

    nonisolated static func parseOccurrence(_ r: SQLRow) -> TranscriptionOccurrence? {
        guard let id = r.uuid(0), let caseID = r.uuid(1), let version = r.uuid(2), let kind = TranscriptionSpan.Kind(rawValue: r.string(5) ?? "") else { return nil }
        return TranscriptionOccurrence(id: id, caseID: caseID, sourceVersionID: version, objectID: r.uuid(3), partKey: r.string(4) ?? "",
                                       span: TranscriptionSpan(kind: kind, start: r.double(6) ?? 0, end: r.double(7) ?? 0),
                                       originalSHA256: r.string(8) ?? "", pageImageSHA256: r.string(9), generation: Int(r.int(10) ?? 0),
                                       currentDecisionID: r.uuid(11), createdAt: r.date(12) ?? Date(timeIntervalSince1970: 0))
    }

    static func occurrence(_ db: isolated Database, id: UUID) throws -> TranscriptionOccurrence? {
        try db.query("SELECT \(occurrenceColumns) FROM transcription_occurrences WHERE id = ? LIMIT 1;", [.uuid(id)]).first.flatMap(parseOccurrence)
    }

    static func findOccurrence(_ db: isolated Database, caseID: UUID, sourceVersionID: UUID, partKey: String, span: TranscriptionSpan) throws -> TranscriptionOccurrence? {
        try db.query("""
            SELECT \(occurrenceColumns) FROM transcription_occurrences
            WHERE upper(case_id) = upper(?) AND source_version_id = ? AND part_key = ? AND span_kind = ? AND span_start = ? AND span_end = ? LIMIT 1;
            """, [.uuid(caseID), .uuid(sourceVersionID), .text(partKey), .text(span.kind.rawValue), .real(span.start), .real(span.end)])
            .first.flatMap(parseOccurrence)
    }

    // MARK: Revisions

    /// Save a reviewer's revision (immutable). Its base generation is the occurrence's generation now; the caller's saved
    /// state changes only after this returns. A machine suggestion (`actor` = the engine) uses `suggest` instead.
    @discardableResult
    public func saveRevision(caseID: UUID, occurrenceID: UUID, text: String, parentRevisionID: UUID? = nil, rawReadingID: UUID? = nil,
                             language: String? = nil, method: TranscriptionMethod = .reviewer, engine: String = "", engineVersion: String = "",
                             edits: [TranscriptionEdit] = [], pageChecked: Bool = false, unresolvedCount: Int = 0,
                             state: TranscriptionRevision.State = .draft, actor: String, checkAccess: Bool = true,
                             at date: Date = Date()) async throws -> TranscriptionRevision {
        let id = UUID()
        let sha = Self.sha256(text)
        let editsJSON = Self.json(edits)
        return try await database.withSavepoint("tr_rev_\(UUID().uuidString.prefix(8))") { db in
            if checkAccess { try CaseAccessPolicy.require(db, caseID: caseID, actor: actor, .review) }
            guard let occ = try Self.occurrence(db, id: occurrenceID), occ.caseID == caseID else { throw TranscriptionReviewError.occurrenceNotFound }
            try db.exec("""
                INSERT INTO transcription_revisions (id, occurrence_id, case_id, raw_reading_id, parent_revision_id, text, text_sha256, language, method,
                    engine, engine_version, regions_json, edits_json, base_generation, page_checked, unresolved_count, state, actor, saved_at)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,'[]',?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(occurrenceID), .uuid(caseID), rawReadingID.map { .uuid($0) } ?? .null, parentRevisionID.map { .uuid($0) } ?? .null,
                      .text(text), .text(sha), .optionalText(language), .text(method.rawValue), .text(engine), .text(engineVersion), .text(editsJSON),
                      .integer(Int64(occ.generation)), .bool(pageChecked), .integer(Int64(max(0, unresolvedCount))), .text(state.rawValue),
                      .text(actor), .date(date)])
            guard let saved = try Self.revision(db, id: id) else { throw TranscriptionReviewError.revisionNotFound }
            return saved
        }
    }

    /// A machine reading offered to one case as a draft of its occurrence — never an approval, never replacing one (a retry
    /// or an AI rescue is a new suggestion beside the current approval). An empty reading registers the occurrence (so the
    /// page waits for review) but adds no text. Idempotent per raw reading and occurrence.
    @discardableResult
    public func suggest(caseID: UUID, raw: TranscriptionRawReading, originalSHA256: String,
                        state: TranscriptionRevision.State = .draft) async throws -> (occurrence: TranscriptionOccurrence, revision: TranscriptionRevision?) {
        let occ = try await registerOccurrence(caseID: caseID, sourceVersionID: raw.sourceVersionID, objectID: raw.objectID, partKey: raw.partKey,
                                               span: raw.span, originalSHA256: originalSHA256, pageImageSHA256: raw.imageSHA256)
        guard raw.outcome != .empty else { return (occ, nil) }
        if let existing = try await database.query("SELECT id FROM transcription_revisions WHERE occurrence_id = ? AND raw_reading_id = ? LIMIT 1;",
                                                   [.uuid(occ.id), .uuid(raw.id)]).first?.uuid(0) {
            return (occ, try await revision(id: existing))
        }
        let rev = try await saveRevision(caseID: caseID, occurrenceID: occ.id, text: raw.text, rawReadingID: raw.id, method: raw.method,
                                         engine: raw.engine, engineVersion: raw.engineVersion, state: state,
                                         actor: raw.engine.isEmpty ? raw.method.rawValue : raw.engine, checkAccess: false)
        return (occ, rev)
    }

    public func revision(id: UUID) async throws -> TranscriptionRevision? {
        try await database.withSavepoint("tr_rev_r_\(UUID().uuidString.prefix(8))") { db in try Self.revision(db, id: id) }
    }

    static let revisionColumns = """
        id, occurrence_id, case_id, raw_reading_id, parent_revision_id, text, text_sha256, language, method, engine, engine_version, edits_json,
        base_generation, page_checked, unresolved_count, state, actor, saved_at
        """

    nonisolated static func parseRevision(_ r: SQLRow) -> TranscriptionRevision? {
        guard let id = r.uuid(0), let occ = r.uuid(1), let caseID = r.uuid(2), let method = TranscriptionMethod(rawValue: r.string(8) ?? ""),
              let state = TranscriptionRevision.State(rawValue: r.string(15) ?? "") else { return nil }
        let edits = (try? JSONDecoder().decode([TranscriptionEdit].self, from: Data((r.string(11) ?? "[]").utf8))) ?? []
        return TranscriptionRevision(id: id, occurrenceID: occ, caseID: caseID, rawReadingID: r.uuid(3), parentRevisionID: r.uuid(4),
                                     text: r.string(5) ?? "", textSHA256: r.string(6) ?? "", language: r.string(7), method: method,
                                     engine: r.string(9) ?? "", engineVersion: r.string(10) ?? "", edits: edits,
                                     baseGeneration: Int(r.int(12) ?? 0), pageChecked: r.int(13) == 1, unresolvedCount: Int(r.int(14) ?? 0),
                                     state: state, actor: r.string(16) ?? "", savedAt: r.date(17) ?? Date(timeIntervalSince1970: 0))
    }

    static func revision(_ db: isolated Database, id: UUID) throws -> TranscriptionRevision? {
        try db.query("SELECT \(revisionColumns) FROM transcription_revisions WHERE id = ? LIMIT 1;", [.uuid(id)]).first.flatMap(parseRevision)
    }

    // MARK: Decisions

    static let decisionColumns = """
        id, occurrence_id, case_id, action, revision_id, revision_sha256, source_sha256, page_confirmed, generation, actor, role, reason,
        prior_decision_id, decided_at
        """

    nonisolated static func parseDecision(_ r: SQLRow) -> TranscriptionDecision? {
        guard let id = r.uuid(0), let occ = r.uuid(1), let caseID = r.uuid(2),
              let action = TranscriptionDecisionAction(rawValue: r.string(3) ?? "") else { return nil }
        return TranscriptionDecision(id: id, occurrenceID: occ, caseID: caseID, action: action, revisionID: r.uuid(4), revisionSHA256: r.string(5),
                                     sourceSHA256: r.string(6) ?? "", pageConfirmed: r.int(7) == 1, generation: Int(r.int(8) ?? 0),
                                     actor: r.string(9) ?? "", role: r.string(10) ?? "", reason: r.string(11) ?? "",
                                     priorDecisionID: r.uuid(12), decidedAt: r.date(13) ?? Date(timeIntervalSince1970: 0))
    }

    static func decision(_ db: isolated Database, id: UUID) throws -> TranscriptionDecision? {
        try db.query("SELECT \(decisionColumns) FROM transcription_decisions WHERE id = ? LIMIT 1;", [.uuid(id)]).first.flatMap(parseDecision)
    }

    /// Every decision of an occurrence, oldest first (the append-only history).
    public func decisions(occurrenceID: UUID) async throws -> [TranscriptionDecision] {
        try await database.query("SELECT \(Self.decisionColumns) FROM transcription_decisions WHERE occurrence_id = ? ORDER BY generation ASC;",
                                 [.uuid(occurrenceID)]).compactMap(Self.parseDecision)
    }

    /// The original's digest now, checked against the occurrence's (a changed or missing source refuses the decision).
    static func verifySource(_ db: isolated Database, _ occ: TranscriptionOccurrence, claimed: String?) throws {
        guard let now = try db.query("SELECT lower(content_hash) FROM source_versions WHERE id = ? LIMIT 1;", [.uuid(occ.sourceVersionID)]).first?.string(0)
        else { throw TranscriptionReviewError.sourceMissing }
        guard now == occ.originalSHA256, claimed.map({ $0.lowercased() == occ.originalSHA256 }) ?? true else { throw TranscriptionReviewError.sourceChanged }
    }

    /// Approve one exact revision (brief §4 C 2–4): in ONE savepoint — the operation id looked up first (the same request
    /// returns its original outcome; a different request under that id is refused), the actor's review permission, the
    /// occurrence and its case, the original's digest, the base generation, the revision's digest and checks — then the
    /// decision appended, the pointer moved (only from the generation read) and the rebuild work recorded. Any failure
    /// rolls everything back: nothing is published.
    public func approve(_ request: TranscriptionApprovalRequest, at date: Date = Date()) async throws -> TranscriptionDecisionOutcome {
        let fail = TranscriptionReviewFaults.failAfterPointer
        let reasonSHA = Self.sha256(request.reason)
        let workID = UUID()
        return try await database.withSavepoint("tr_ap_\(UUID().uuidString.prefix(8))") { db in
            if let prior = try Self.decision(db, id: request.operationID) {
                guard prior.action == .approve, prior.occurrenceID == request.occurrenceID, prior.revisionID == request.revisionID,
                      prior.caseID == request.caseID, prior.actor == request.actor else { throw TranscriptionReviewError.operationIDReused }
                return .alreadyRecorded(decisionID: prior.id, generation: prior.generation)
            }
            try CaseAccessPolicy.require(db, caseID: request.caseID, actor: request.actor, .review)
            guard let occ = try Self.occurrence(db, id: request.occurrenceID), occ.caseID == request.caseID else {
                throw TranscriptionReviewError.occurrenceNotFound
            }
            try Self.verifySource(db, occ, claimed: request.sourceSHA256)
            guard request.baseGeneration == occ.generation else {
                throw TranscriptionReviewError.staleGeneration(expected: request.baseGeneration, current: occ.generation)
            }
            guard let rev = try Self.revision(db, id: request.revisionID), rev.occurrenceID == occ.id else { throw TranscriptionReviewError.revisionNotFound }
            guard rev.textSHA256 == request.revisionSHA256, Self.sha256(rev.text) == rev.textSHA256 else { throw TranscriptionReviewError.revisionDigestMismatch }
            guard rev.baseGeneration == occ.generation else {
                throw TranscriptionReviewError.staleGeneration(expected: rev.baseGeneration, current: occ.generation)
            }
            guard request.pageConfirmed else { throw TranscriptionReviewError.notConfirmed }
            guard rev.pageChecked else { throw TranscriptionReviewError.pageNotChecked }
            guard rev.unresolvedCount == 0 else { throw TranscriptionReviewError.unresolvedMarks(rev.unresolvedCount) }
            guard !rev.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw TranscriptionReviewError.emptyText }
            let next = occ.generation + 1
            let prior = try Self.latestDecisionID(db, occurrenceID: occ.id)
            try db.exec("""
                INSERT INTO transcription_decisions (id, occurrence_id, case_id, action, revision_id, revision_sha256, source_sha256, page_confirmed,
                    region_checks_json, unresolved_json, generation, actor, role, reason, reason_sha256, prior_decision_id, second_approver, decided_at)
                VALUES (?,?,?,'approve',?,?,?,1,'[]','[]',?,?,?,?,?,?,?,?);
                """, [.uuid(request.operationID), .uuid(occ.id), .uuid(occ.caseID), .uuid(rev.id), .text(rev.textSHA256), .text(occ.originalSHA256),
                      .integer(Int64(next)), .text(request.actor), .text(request.role), .text(request.reason), .text(reasonSHA),
                      prior.map { .uuid($0) } ?? .null, .optionalText(request.secondApprover), .date(date)])
            try db.exec("UPDATE transcription_occurrences SET generation = ?, current_decision_id = ? WHERE id = ? AND generation = ?;",
                        [.integer(Int64(next)), .uuid(request.operationID), .uuid(occ.id), .integer(Int64(occ.generation))])
            guard try Self.occurrence(db, id: occ.id)?.generation == next else { throw TranscriptionReviewError.writeConflict }
            if fail { throw TranscriptionReviewError.injectedFailure }
            try Self.recordWork(db, id: workID, occ: occ, generation: next, kind: "publish", at: date)
            return .committed(decisionID: request.operationID, generation: next)
        }
    }

    /// Withdraw the current approval (the pointer moves to none: the text stops being case text at once) or hold the page,
    /// with a reason. Same savepoint rules as `approve`; dependent work of earlier generations is marked superseded and the
    /// withdrawal is recorded as rebuild work.
    public func withdraw(_ request: TranscriptionWithdrawalRequest, at date: Date = Date()) async throws -> TranscriptionDecisionOutcome {
        let reason = request.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let reasonSHA = Self.sha256(reason)
        let workID = UUID()
        return try await database.withSavepoint("tr_wd_\(UUID().uuidString.prefix(8))") { db in
            if let prior = try Self.decision(db, id: request.operationID) {
                guard prior.action == request.action, prior.occurrenceID == request.occurrenceID, prior.caseID == request.caseID,
                      prior.actor == request.actor else { throw TranscriptionReviewError.operationIDReused }
                return .alreadyRecorded(decisionID: prior.id, generation: prior.generation)
            }
            guard !reason.isEmpty else { throw TranscriptionReviewError.reasonRequired }
            try CaseAccessPolicy.require(db, caseID: request.caseID, actor: request.actor, .review)
            guard let occ = try Self.occurrence(db, id: request.occurrenceID), occ.caseID == request.caseID else {
                throw TranscriptionReviewError.occurrenceNotFound
            }
            guard request.baseGeneration == occ.generation else {
                throw TranscriptionReviewError.staleGeneration(expected: request.baseGeneration, current: occ.generation)
            }
            let current = try occ.currentDecisionID.flatMap { try Self.decision(db, id: $0) }
            if request.action == .withdraw, current == nil { throw TranscriptionReviewError.nothingToWithdraw }
            let next = occ.generation + 1
            let prior = try Self.latestDecisionID(db, occurrenceID: occ.id)
            try db.exec("""
                INSERT INTO transcription_decisions (id, occurrence_id, case_id, action, revision_id, revision_sha256, source_sha256, page_confirmed,
                    region_checks_json, unresolved_json, generation, actor, role, reason, reason_sha256, prior_decision_id, decided_at)
                VALUES (?,?,?,?,?,?,?,0,'[]','[]',?,?,?,?,?,?,?);
                """, [.uuid(request.operationID), .uuid(occ.id), .uuid(occ.caseID), .text(request.action.rawValue),
                      current?.revisionID.map { .uuid($0) } ?? .null, .optionalText(current?.revisionSHA256), .text(occ.originalSHA256),
                      .integer(Int64(next)), .text(request.actor), .text(request.role), .text(reason), .text(reasonSHA),
                      prior.map { .uuid($0) } ?? .null, .date(date)])
            try db.exec("UPDATE transcription_occurrences SET generation = ?, current_decision_id = NULL WHERE id = ? AND generation = ?;",
                        [.integer(Int64(next)), .uuid(occ.id), .integer(Int64(occ.generation))])
            guard try Self.occurrence(db, id: occ.id)?.generation == next else { throw TranscriptionReviewError.writeConflict }
            try Self.recordWork(db, id: workID, occ: occ, generation: next, kind: "withdraw", at: date)
            return .committed(decisionID: request.operationID, generation: next)
        }
    }

    static func latestDecisionID(_ db: isolated Database, occurrenceID: UUID) throws -> UUID? {
        try db.query("SELECT id FROM transcription_decisions WHERE occurrence_id = ? ORDER BY generation DESC LIMIT 1;", [.uuid(occurrenceID)]).first?.uuid(0)
    }

    /// The work a decision requires: earlier pending work of the occurrence is superseded (stale), the new item waits.
    static func recordWork(_ db: isolated Database, id: UUID, occ: TranscriptionOccurrence, generation: Int, kind: String, at date: Date) throws {
        try db.exec("UPDATE transcription_rebuild_work SET state = 'superseded', updated_at = ? WHERE occurrence_id = ? AND state IN ('pending','failed');",
                    [.date(date), .uuid(occ.id)])
        try db.exec("""
            INSERT INTO transcription_rebuild_work (id, case_id, occurrence_id, generation, kind, state, created_at, updated_at)
            VALUES (?,?,?,?,?,'pending',?,?);
            """, [.uuid(id), .uuid(occ.caseID), .uuid(occ.id), .integer(Int64(generation)), .text(kind), .date(date), .date(date)])
    }

    /// The rebuild work still waiting (oldest first) — "Approved · indexing" while an approval's item is pending.
    public func pendingWork(caseID: UUID) async throws -> [(occurrenceID: UUID, generation: Int, kind: String)] {
        try await database.query("""
            SELECT occurrence_id, generation, kind FROM transcription_rebuild_work WHERE upper(case_id) = upper(?) AND state = 'pending' ORDER BY created_at;
            """, [.uuid(caseID)]).compactMap { r in r.uuid(0).map { ($0, Int(r.int(1) ?? 0), r.string(2) ?? "") } }
    }

    /// Mark one item of rebuild work done or failed — only while it is still the occurrence's current generation (a
    /// result for a superseded generation is refused). Returns whether it was marked.
    @discardableResult
    public func finishWork(occurrenceID: UUID, generation: Int, failed: String? = nil, at date: Date = Date()) async throws -> Bool {
        try await database.withSavepoint("tr_wk_\(UUID().uuidString.prefix(8))") { db in
            guard try Self.occurrence(db, id: occurrenceID)?.generation == generation else { return false }
            try db.exec("UPDATE transcription_rebuild_work SET state = ?, detail = ?, updated_at = ? WHERE occurrence_id = ? AND generation = ? AND state = 'pending';",
                        [.text(failed == nil ? "done" : "failed"), .optionalText(failed), .date(date), .uuid(occurrenceID), .integer(Int64(generation))])
            return true
        }
    }

    // MARK: Review and publication states (apart from extraction and indexing readiness)

    /// A case's transcribed pages of one source version by state: awaiting review (no decision yet or withdrawn), legacy
    /// unverified (awaiting, newest revision an earlier reading), on hold, approved (case text) and of those still
    /// indexing (the approval's rebuild work pending). Extraction and indexing of the source are SourceReadiness; these
    /// are review and publication.
    public struct PublicationSummary: Sendable, Hashable {
        public var awaitingReview = 0
        public var legacyUnverified = 0
        public var onHold = 0
        public var approved = 0
        public var approvedIndexing = 0
    }

    public func publicationSummary(caseID: UUID, sourceVersionID: UUID) async throws -> PublicationSummary {
        let rows = try await database.query("""
            SELECT o.current_decision_id IS NOT NULL,
                   (SELECT d.action FROM transcription_decisions d WHERE d.occurrence_id = o.id AND d.generation = o.generation),
                   EXISTS (SELECT 1 FROM transcription_rebuild_work w WHERE w.occurrence_id = o.id AND w.generation = o.generation
                           AND w.kind = 'publish' AND w.state = 'pending'),
                   (SELECT r.state FROM transcription_revisions r WHERE r.occurrence_id = o.id ORDER BY r.saved_at DESC, r.rowid DESC LIMIT 1)
            FROM transcription_occurrences o WHERE upper(o.case_id) = upper(?) AND o.source_version_id = ?;
            """, [.uuid(caseID), .uuid(sourceVersionID)])
        var s = PublicationSummary()
        for r in rows {
            if r.int(0) == 1 {
                s.approved += 1
                if r.int(2) == 1 { s.approvedIndexing += 1 }
            } else if r.string(1) == TranscriptionDecisionAction.hold.rawValue {
                s.onHold += 1
            } else if r.string(3) == TranscriptionRevision.State.legacyUnverified.rawValue {
                s.legacyUnverified += 1
            } else {
                s.awaitingReview += 1
            }
        }
        return s
    }

    // MARK: Pending machine readings of a case's document

    /// Make the machine readings of one document part waiting for review in a case visible to its reviewers: the OCR /
    /// vision / speech pages of its evidence blocks and the AI page readings of its version become raw readings (once),
    /// and every raw reading of the part with text becomes a draft of the case's occurrence (an earlier reading with no
    /// approval provenance as `legacyUnverified`). Nothing here is case text; approval is separate. Returns the number of
    /// drafts added.
    @discardableResult
    public func registerPendingReadings(caseID: UUID, objectID: UUID, sourceVersionID: UUID) async throws -> Int {
        guard let original = try await originalSHA256(sourceVersionID: sourceVersionID), original.count == 64 else { return 0 }
        let part = objectID.uuidString
        var known = try await rawReadings(sourceVersionID: sourceVersionID, partKeys: [part, ""])
        let knownKeys = Set(known.map { "\($0.partKey)|\($0.span.start)|\($0.method.rawValue)|\($0.textSHA256)" })
        // OCR / vision / speech pages of the object's blocks (a block with no page is page 1).
        let blockRows = try await database.query("""
            SELECT b.raw_text, b.extraction_method, COALESCE(CASE WHEN json_valid(b.locator) THEN CAST(json_extract(b.locator, '$.page') AS INTEGER) END, 1)
            FROM evidence_blocks b JOIN evidence_block_objects o ON o.evidence_block_id = b.id
            WHERE o.knowledge_object_id = ? AND b.superseded_by_run IS NULL AND b.extraction_method IN ('ocr','vision','asr')
            ORDER BY b.ordinal;
            """, [.uuid(objectID)])
        var byPage: [Int: (method: String, lines: [String])] = [:]
        for r in blockRows {
            let page = Int(r.int(2) ?? 1)
            byPage[page, default: (r.string(1) ?? "ocr", [])].lines.append(r.string(0) ?? "")
        }
        for (page, value) in byPage.sorted(by: { $0.key < $1.key }) {
            let text = value.lines.joined(separator: "\n")
            let method = TranscriptionMethod(rawValue: value.method) ?? .ocr
            guard !knownKeys.contains("\(part)|\(Double(page))|\(method.rawValue)|\(Self.sha256(text))") else { continue }
            known.append(try await recordRawReading(sourceVersionID: sourceVersionID, objectID: objectID, span: .page(page), method: method,
                                                    engine: method == .asr ? "Speech recognition" : "Apple Vision", origin: .ingest, text: text))
        }
        // AI page readings of the version (v224) — the same id, so each is copied once.
        let knownIDs = Set(known.map(\.id))
        let aiRows = try await database.query("""
            SELECT id, knowledge_object_id, page, text, model, image_sha256, created_at FROM ai_page_readings WHERE source_version_id = ? ORDER BY created_at;
            """, [.uuid(sourceVersionID)])
        for r in aiRows {
            guard let id = r.uuid(0), !knownIDs.contains(id), r.uuid(1) == nil || r.uuid(1) == objectID else { continue }
            known.append(try await recordRawReading(id: id, sourceVersionID: sourceVersionID, objectID: objectID, span: .page(Int(r.int(2) ?? 1)),
                                                    method: .ai, engine: r.string(4) ?? "", origin: .pageReading, text: r.string(3) ?? "",
                                                    imageSHA256: r.string(5), at: r.date(6) ?? Date()))
        }
        let legacy = Set(try await database.query("SELECT id FROM transcription_legacy_readings WHERE source_version_id = ?;", [.uuid(sourceVersionID)])
            .compactMap { $0.string(0) })
        var added = 0
        for raw in known {
            let isLegacy = legacy.contains("ai:\(raw.id.uuidString)") || (raw.origin == .ingest
                && legacy.contains("ocr:\(sourceVersionID.uuidString):\(objectID.uuidString):\(Int(raw.span.start))"))
            let (_, rev) = try await suggest(caseID: caseID, raw: raw, originalSHA256: original, state: isLegacy ? .legacyUnverified : .draft)
            if rev != nil { added += 1 }
        }
        return added
    }

    nonisolated static func json(_ edits: [TranscriptionEdit]) -> String {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        guard let data = try? enc.encode(edits) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }
}

// MARK: - Reviewer-only draft reader

/// The verification workflow's reader of pending material (drafts, raw readings, legacy readings). Reviewer-only: every
/// call checks the actor may review in the case. NEVER handed to case tools, the case reader, AI context or exports —
/// those read `ApprovedTextResolver` only.
public final class TranscriptionDraftReader: Sendable {
    private let database: Database
    public init(database: Database) { self.database = database }

    public struct QueueItem: Sendable, Hashable {
        public let occurrence: TranscriptionOccurrence
        public let newestRevision: TranscriptionRevision?
        public let isApproved: Bool
    }

    /// The case's review queue: every occurrence with its newest revision; occurrences without an approval first, oldest first.
    public func queue(caseID: UUID, actor: String?) async throws -> [QueueItem] {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .review)
        let occs = try await database.query("SELECT \(TranscriptionReviewRepository.occurrenceColumns) FROM transcription_occurrences WHERE upper(case_id) = upper(?) ORDER BY created_at, span_start;",
                                             [.uuid(caseID)]).compactMap(TranscriptionReviewRepository.parseOccurrence)
        var out: [QueueItem] = []
        for occ in occs {
            let newest = try await database.query("SELECT \(TranscriptionReviewRepository.revisionColumns) FROM transcription_revisions WHERE occurrence_id = ? ORDER BY saved_at DESC, rowid DESC LIMIT 1;",
                                                  [.uuid(occ.id)]).first.flatMap(TranscriptionReviewRepository.parseRevision)
            out.append(QueueItem(occurrence: occ, newestRevision: newest, isApproved: occ.currentDecisionID != nil))
        }
        return out.sorted { a, b in a.isApproved != b.isApproved ? !a.isApproved : a.occurrence.createdAt < b.occurrence.createdAt }
    }

    /// Every revision of an occurrence, oldest first (the exact first reading and each corrected draft).
    public func revisions(caseID: UUID, occurrenceID: UUID, actor: String?) async throws -> [TranscriptionRevision] {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .review)
        return try await database.query("SELECT \(TranscriptionReviewRepository.revisionColumns) FROM transcription_revisions WHERE occurrence_id = ? AND upper(case_id) = upper(?) ORDER BY saved_at ASC, rowid ASC;",
                                        [.uuid(occurrenceID), .uuid(caseID)]).compactMap(TranscriptionReviewRepository.parseRevision)
    }

    /// The earlier readings of a version marked legacy unverified by v237 (kind, page).
    public func legacyReadings(caseID: UUID, sourceVersionID: UUID, actor: String?) async throws -> [(kind: String, page: Int)] {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .review)
        return try await database.query("SELECT kind, page FROM transcription_legacy_readings WHERE source_version_id = ? ORDER BY page, kind;",
                                        [.uuid(sourceVersionID)]).map { ($0.string(0) ?? "", Int($0.int(1) ?? 0)) }
    }
}
