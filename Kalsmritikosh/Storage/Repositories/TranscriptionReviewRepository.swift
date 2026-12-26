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
//  W7 (owner 2026-12-20): a reviewer's region marks (missed text, spurious text, crossed out, unclear) are saved with the
//  revision they shaped and recorded, as digests, in the approval's region checks; an unresolved crossed-out or unclear mark
//  refuses the approval (re-counted here, never taken from the client). "No readable text on this page" and "Request a
//  better copy" are hold decisions with their outcome (v238), the latter with the case evidence request it made — all in
//  the decision's savepoint.
//
//  Case-facing readers never read drafts: they use `ApprovedTextResolver`. The reviewer-only `TranscriptionDraftReader`
//  below is for the verification workflow and is never offered to case tools.
//

import CoreGraphics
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

/// A rectangle on the original page as shown: normalised 0…1, origin at the TOP-left (x, y, width, height).
public nonisolated struct TranscriptionRegion: Sendable, Hashable, Codable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    /// Clamped into the page; a rectangle drawn in any direction is normalised.
    public init(x: Double, y: Double, width: Double, height: Double) {
        let x0 = min(max(min(x, x + width), 0), 1), y0 = min(max(min(y, y + height), 0), 1)
        let x1 = min(max(max(x, x + width), 0), 1), y1 = min(max(max(y, y + height), 0), 1)
        self.x = x0; self.y = y0; self.width = x1 - x0; self.height = y1 - y0
    }

    /// A box normalised with its origin at the BOTTOM-left (Vision, PDF page space) turned to top-left.
    public static func fromBottomLeft(x: Double, y: Double, width: Double, height: Double) -> TranscriptionRegion {
        TranscriptionRegion(x: x, y: 1 - y - height, width: width, height: height)
    }

    /// Too small to be a region a person meant (a click, not a drag).
    public var isEmpty: Bool { width < 0.005 || height < 0.005 }

    public func contains(x px: Double, y py: Double) -> Bool { px >= x && px <= x + width && py >= y && py <= y + height }
}

/// A reviewer's mark on the original page, linked to the reading (Human Review brief §3.3–3.4).
public nonisolated struct TranscriptionRegionMark: Sendable, Hashable, Codable, Identifiable {
    public enum Kind: String, Sendable, Codable, CaseIterable {
        /// Text on the page the reading left out — added to the reading.
        case missedText
        /// Recognised text that is not on the page — removed from the reading, with a reason.
        case spuriousText
        /// Words struck through on the original — recorded as crossed out once resolved.
        case crossedOut
        /// A part of the page that cannot be read with confidence — must be resolved (or the page held).
        case unclear
    }
    public let id: UUID
    public let kind: Kind
    /// The region on the page (nil: the reviewer linked text without drawing a region — the whole page).
    public let region: TranscriptionRegion?
    /// The reading's text the mark is about: the words added, the words removed, or the struck / unclear words as read.
    public let text: String
    public let reason: String
    /// How a crossed-out or unclear mark was resolved (the words on the original); nil or empty: unresolved.
    public let resolution: String?
    /// The machine-read line the mark was made from, when it was made from one.
    public let lineID: String?

    public init(id: UUID = UUID(), kind: Kind, region: TranscriptionRegion?, text: String, reason: String = "", resolution: String? = nil,
                lineID: String? = nil) {
        self.id = id; self.kind = kind; self.region = region; self.text = text; self.reason = reason; self.resolution = resolution
        self.lineID = lineID
    }

    /// A crossed-out or unclear mark not yet resolved: the page cannot be approved.
    public var blocksApproval: Bool {
        (kind == .crossedOut || kind == .unclear) && (resolution?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    public func resolved(_ words: String) -> TranscriptionRegionMark {
        TranscriptionRegionMark(id: id, kind: kind, region: region, text: text, reason: reason, resolution: words, lineID: lineID)
    }
}

/// What an approval records of one region mark: its kind, place, resolution and the digests of its words (the words
/// themselves stay in the revision, which a person erasure can clear).
public nonisolated struct TranscriptionRegionCheck: Sendable, Hashable, Codable {
    public let markID: UUID
    public let kind: TranscriptionRegionMark.Kind
    public let region: TranscriptionRegion?
    public let lineID: String?
    public let textSHA256: String
    public let resolved: Bool

    public init(_ mark: TranscriptionRegionMark) {
        markID = mark.id; kind = mark.kind; region = mark.region; lineID = mark.lineID
        textSHA256 = TranscriptionReviewRepository.sha256(mark.text + "\u{1F}" + (mark.resolution ?? ""))
        resolved = !mark.blocksApproval
    }
}

/// A line the machine read, with its place on the page when the reader recorded it (never invented).
public nonisolated struct TranscriptionLineRegion: Sendable, Hashable, Identifiable {
    public enum Space: String, Sendable { case normalizedBottomLeft, pagePointsBottomLeft }
    public let id: String
    public let text: String
    public let box: [Double]
    public let space: Space

    /// The line's region on the page as shown (top-left), given the page's size in points for page-space boxes.
    public func region(pageSize: CGSize?) -> TranscriptionRegion? {
        guard box.count == 4, box[2] > 0, box[3] > 0 else { return nil }
        switch space {
        case .normalizedBottomLeft:
            return .fromBottomLeft(x: box[0], y: box[1], width: box[2], height: box[3])
        case .pagePointsBottomLeft:
            guard let pageSize, pageSize.width > 0, pageSize.height > 0 else { return nil }
            return .fromBottomLeft(x: box[0] / pageSize.width, y: box[1] / pageSize.height,
                                   width: box[2] / pageSize.width, height: box[3] / pageSize.height)
        }
    }
}

/// Format coverage D2 / D8 (2026-12-21) — what one occurrence's machine reading was made in (from its evidence blocks).
public nonisolated struct TranscriptionLanguageNote: Sendable, Hashable {
    /// The languages it was read or transcribed in (Vision / speech codes), the main one first.
    public let languages: [String]
    /// The first reading looked read in the wrong language and the page was read again in other scripts.
    public let retried: Bool
    /// The reading kept still looks read in the wrong language.
    public let suspect: Bool
    /// A recording's transcript (else a page's reading).
    public let recording: Bool
    /// A recording: the language came from the case or the person, not only this Mac's.
    public let languageKnown: Bool

    public init(languages: [String], retried: Bool, suspect: Bool, recording: Bool, languageKnown: Bool) {
        self.languages = languages; self.retried = retried; self.suspect = suspect; self.recording = recording; self.languageKnown = languageKnown
    }

    /// Show "Possibly read in the wrong language": the re-read ran, the reading still looks wrong, or a recording was
    /// transcribed in a language nobody stated.
    public var possiblyWrong: Bool { retried || suspect || (recording && !languageKnown) }
}

/// What a hold decision recorded beyond its reason (v238).
public nonisolated enum TranscriptionPageOutcomeKind: String, Sendable, Codable {
    case noReadableText, betterCopyRequested
}

public nonisolated struct TranscriptionPageOutcome: Sendable, Hashable {
    public let decisionID: UUID
    public let occurrenceID: UUID
    public let kind: TranscriptionPageOutcomeKind
    public let requestID: UUID?
    public let actor: String
    public let createdAt: Date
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
    /// The reviewer's region marks saved with this revision (W7).
    public var regions: [TranscriptionRegionMark] = []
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
    case caseClosed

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
        case .caseClosed:
            return String(localized: "transcription.error.caseClosed", defaultValue: "This case is closed. Nothing was requested or decided.",
                          table: "Shell", bundle: L10n.bundle, comment: "Scan review: a better copy cannot be requested in a closed case.")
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
                             edits: [TranscriptionEdit] = [], regions: [TranscriptionRegionMark] = [], pageChecked: Bool = false,
                             unresolvedCount: Int = 0, state: TranscriptionRevision.State = .draft, actor: String, checkAccess: Bool = true,
                             at date: Date = Date()) async throws -> TranscriptionRevision {
        let id = UUID()
        let sha = Self.sha256(text)
        let editsJSON = Self.json(edits)
        let regionsJSON = Self.json(regions)
        return try await database.withSavepoint("tr_rev_\(UUID().uuidString.prefix(8))") { db in
            if checkAccess { try CaseAccessPolicy.require(db, caseID: caseID, actor: actor, .review) }
            guard let occ = try Self.occurrence(db, id: occurrenceID), occ.caseID == caseID else { throw TranscriptionReviewError.occurrenceNotFound }
            try db.exec("""
                INSERT INTO transcription_revisions (id, occurrence_id, case_id, raw_reading_id, parent_revision_id, text, text_sha256, language, method,
                    engine, engine_version, regions_json, edits_json, base_generation, page_checked, unresolved_count, state, actor, saved_at)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(occurrenceID), .uuid(caseID), rawReadingID.map { .uuid($0) } ?? .null, parentRevisionID.map { .uuid($0) } ?? .null,
                      .text(text), .text(sha), .optionalText(language), .text(method.rawValue), .text(engine), .text(engineVersion), .text(regionsJSON),
                      .text(editsJSON),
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
        base_generation, page_checked, unresolved_count, state, actor, saved_at, regions_json
        """

    nonisolated static func parseRevision(_ r: SQLRow) -> TranscriptionRevision? {
        guard let id = r.uuid(0), let occ = r.uuid(1), let caseID = r.uuid(2), let method = TranscriptionMethod(rawValue: r.string(8) ?? ""),
              let state = TranscriptionRevision.State(rawValue: r.string(15) ?? "") else { return nil }
        let edits = (try? JSONDecoder().decode([TranscriptionEdit].self, from: Data((r.string(11) ?? "[]").utf8))) ?? []
        let regions = (try? JSONDecoder().decode([TranscriptionRegionMark].self, from: Data((r.string(18) ?? "[]").utf8))) ?? []
        return TranscriptionRevision(id: id, occurrenceID: occ, caseID: caseID, rawReadingID: r.uuid(3), parentRevisionID: r.uuid(4),
                                     text: r.string(5) ?? "", textSHA256: r.string(6) ?? "", language: r.string(7), method: method,
                                     engine: r.string(9) ?? "", engineVersion: r.string(10) ?? "", edits: edits,
                                     baseGeneration: Int(r.int(12) ?? 0), pageChecked: r.int(13) == 1, unresolvedCount: Int(r.int(14) ?? 0),
                                     state: state, actor: r.string(16) ?? "", savedAt: r.date(17) ?? Date(timeIntervalSince1970: 0),
                                     regions: regions)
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
            // Counted here from what was saved (the reading's own bracketed marks and the reviewer's unresolved crossed-out or
            // unclear regions), never only from the client's count.
            let unresolved = max(rev.unresolvedCount, TranscriptionReviewPolicy.unresolvedMarks(in: rev.text) + rev.regions.filter(\.blocksApproval).count)
            guard unresolved == 0 else { throw TranscriptionReviewError.unresolvedMarks(unresolved) }
            guard !rev.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw TranscriptionReviewError.emptyText }
            let checks = Self.json(rev.regions.map(TranscriptionRegionCheck.init))
            let next = occ.generation + 1
            let prior = try Self.latestDecisionID(db, occurrenceID: occ.id)
            try db.exec("""
                INSERT INTO transcription_decisions (id, occurrence_id, case_id, action, revision_id, revision_sha256, source_sha256, page_confirmed,
                    region_checks_json, unresolved_json, generation, actor, role, reason, reason_sha256, prior_decision_id, second_approver, decided_at)
                VALUES (?,?,?,'approve',?,?,?,1,?,'[]',?,?,?,?,?,?,?,?);
                """, [.uuid(request.operationID), .uuid(occ.id), .uuid(occ.caseID), .uuid(rev.id), .text(rev.textSHA256), .text(occ.originalSHA256),
                      .text(checks),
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
        let workID = UUID()
        return try await database.withSavepoint("tr_wd_\(UUID().uuidString.prefix(8))") { db in
            try Self.decideHoldOrWithdraw(db, request, workID: workID, at: date)
        }
    }

    /// The hold / withdraw transaction body (inside the caller's savepoint).
    static func decideHoldOrWithdraw(_ db: isolated Database, _ request: TranscriptionWithdrawalRequest, workID: UUID,
                                     at date: Date) throws -> TranscriptionDecisionOutcome {
        let reason = request.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let reasonSHA = Self.sha256(reason)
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

    // MARK: No readable text · Request a better copy (W7, v238)

    /// The page's outcomes recorded with its hold decisions (oldest first).
    public func pageOutcomes(occurrenceID: UUID) async throws -> [TranscriptionPageOutcome] {
        try await database.query("""
            SELECT decision_id, occurrence_id, kind, request_id, actor, created_at FROM transcription_page_outcomes WHERE occurrence_id = ?
            ORDER BY created_at, rowid;
            """, [.uuid(occurrenceID)]).compactMap(Self.parseOutcome)
    }

    /// Every outcome of a case's pages, by its decision id.
    public func pageOutcomes(caseID: UUID) async throws -> [UUID: TranscriptionPageOutcome] {
        let rows = try await database.query("""
            SELECT decision_id, occurrence_id, kind, request_id, actor, created_at FROM transcription_page_outcomes WHERE upper(case_id) = upper(?);
            """, [.uuid(caseID)]).compactMap(Self.parseOutcome)
        return Dictionary(rows.map { ($0.decisionID, $0) }, uniquingKeysWith: { a, _ in a })
    }

    nonisolated static func parseOutcome(_ r: SQLRow) -> TranscriptionPageOutcome? {
        guard let d = r.uuid(0), let o = r.uuid(1), let kind = TranscriptionPageOutcomeKind(rawValue: r.string(2) ?? "") else { return nil }
        return TranscriptionPageOutcome(decisionID: d, occurrenceID: o, kind: kind, requestID: r.uuid(3), actor: r.string(4) ?? "",
                                        createdAt: r.date(5) ?? Date(timeIntervalSince1970: 0))
    }

    /// "No readable text on this page": the reviewer checked the page and found nothing readable. A hold decision with its
    /// reason and the `noReadableText` outcome, in one savepoint — no text is approved, no passage is made, the page stays
    /// out of case text and is no longer waiting for a check. Same rules as `withdraw` (operation id, base generation).
    public func recordNoReadableText(_ request: TranscriptionWithdrawalRequest, at date: Date = Date()) async throws -> TranscriptionDecisionOutcome {
        let workID = UUID()
        let hold = TranscriptionWithdrawalRequest(operationID: request.operationID, caseID: request.caseID, occurrenceID: request.occurrenceID,
                                                  action: .hold, baseGeneration: request.baseGeneration, actor: request.actor, role: request.role,
                                                  reason: request.reason)
        return try await database.withSavepoint("tr_nt_\(UUID().uuidString.prefix(8))") { db in
            if let known = try Self.outcome(db, decisionID: hold.operationID) {
                guard known.kind == .noReadableText else { throw TranscriptionReviewError.operationIDReused }
            }
            let outcome = try Self.decideHoldOrWithdraw(db, hold, workID: workID, at: date)
            if case .committed = outcome {
                try Self.insertOutcome(db, decisionID: outcome.decisionID, caseID: hold.caseID, occurrenceID: hold.occurrenceID,
                                       kind: .noReadableText, requestID: nil, actor: hold.actor, at: date)
            } else if try Self.outcome(db, decisionID: outcome.decisionID) == nil {
                throw TranscriptionReviewError.operationIDReused   // the id names a plain hold
            }
            return outcome
        }
    }

    /// "Request a better copy": the case evidence request for a better copy of the page (`details`, prefilled by the
    /// caller), the page put on hold with `request.reason`, and the outcome naming the request — one savepoint. A retry with
    /// the same operation id returns the first outcome and the same request. A copy received against the request is
    /// offered for review (`TranscriptionDraftReader.receivedCopies`).
    public func requestBetterCopy(_ request: TranscriptionWithdrawalRequest, details: EvidenceRequestDetails,
                                  at date: Date = Date()) async throws -> (outcome: TranscriptionDecisionOutcome, requestID: UUID) {
        let workID = UUID(), evidenceRequestID = UUID()
        let hold = TranscriptionWithdrawalRequest(operationID: request.operationID, caseID: request.caseID, occurrenceID: request.occurrenceID,
                                                  action: .hold, baseGeneration: request.baseGeneration, actor: request.actor, role: request.role,
                                                  reason: request.reason)
        return try await database.withSavepoint("tr_bc_\(UUID().uuidString.prefix(8))") { db in
            if let known = try Self.outcome(db, decisionID: hold.operationID) {
                guard known.kind == .betterCopyRequested, let rid = known.requestID, known.occurrenceID == hold.occurrenceID else {
                    throw TranscriptionReviewError.operationIDReused
                }
                let prior = try Self.decideHoldOrWithdraw(db, hold, workID: workID, at: date)
                return (prior, rid)
            }
            guard try Self.decision(db, id: hold.operationID) == nil else { throw TranscriptionReviewError.operationIDReused }
            let status = try db.query("SELECT status FROM investigation_cases WHERE upper(id) = upper(?) LIMIT 1;", [.uuid(hold.caseID)]).first?.string(0)
            guard status != InvestigationCaseStatus.closed.rawValue else { throw TranscriptionReviewError.caseClosed }
            let outcome = try Self.decideHoldOrWithdraw(db, hold, workID: workID, at: date)
            try InvestigationAnalysisRepository.insertRequest(db, id: evidenceRequestID, caseID: hold.caseID, details: details,
                                                              actor: hold.actor, at: date)
            try Self.insertOutcome(db, decisionID: outcome.decisionID, caseID: hold.caseID, occurrenceID: hold.occurrenceID,
                                   kind: .betterCopyRequested, requestID: evidenceRequestID, actor: hold.actor, at: date)
            return (outcome, evidenceRequestID)
        }
    }

    static func outcome(_ db: isolated Database, decisionID: UUID) throws -> TranscriptionPageOutcome? {
        try db.query("SELECT decision_id, occurrence_id, kind, request_id, actor, created_at FROM transcription_page_outcomes WHERE decision_id = ? LIMIT 1;",
                     [.uuid(decisionID)]).first.flatMap(parseOutcome)
    }

    static func insertOutcome(_ db: isolated Database, decisionID: UUID, caseID: UUID, occurrenceID: UUID, kind: TranscriptionPageOutcomeKind,
                              requestID: UUID?, actor: String, at date: Date) throws {
        try db.exec("""
            INSERT INTO transcription_page_outcomes (decision_id, case_id, occurrence_id, kind, request_id, actor, created_at) VALUES (?,?,?,?,?,?,?);
            """, [.uuid(decisionID), .uuid(caseID), .uuid(occurrenceID), .text(kind.rawValue), requestID.map { .uuid($0) } ?? .null,
                  .text(actor), .date(date)])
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
        /// Checked by a person: no readable text on the page (W7) — not approved text, not waiting.
        public var noReadableText = 0
        public var approved = 0
        public var approvedIndexing = 0
    }

    public func publicationSummary(caseID: UUID, sourceVersionID: UUID) async throws -> PublicationSummary {
        let rows = try await database.query("""
            SELECT o.current_decision_id IS NOT NULL,
                   (SELECT d.action FROM transcription_decisions d WHERE d.occurrence_id = o.id AND d.generation = o.generation),
                   EXISTS (SELECT 1 FROM transcription_rebuild_work w WHERE w.occurrence_id = o.id AND w.generation = o.generation
                           AND w.kind = 'publish' AND w.state = 'pending'),
                   (SELECT r.state FROM transcription_revisions r WHERE r.occurrence_id = o.id ORDER BY r.saved_at DESC, r.rowid DESC LIMIT 1),
                   EXISTS (SELECT 1 FROM transcription_page_outcomes p JOIN transcription_decisions d ON d.id = p.decision_id
                           WHERE d.occurrence_id = o.id AND d.generation = o.generation AND p.kind = 'noReadableText')
            FROM transcription_occurrences o WHERE upper(o.case_id) = upper(?) AND o.source_version_id = ?;
            """, [.uuid(caseID), .uuid(sourceVersionID)])
        var s = PublicationSummary()
        for r in rows {
            if r.int(0) == 1 {
                s.approved += 1
                if r.int(2) == 1 { s.approvedIndexing += 1 }
            } else if r.int(4) == 1 {
                s.noReadableText += 1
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
        // OCR / vision pages of the object's blocks (a block with no page is page 1); speech lines by time (D8).
        let blockRows = try await database.query("""
            SELECT b.raw_text, b.extraction_method, COALESCE(CASE WHEN json_valid(b.locator) THEN CAST(json_extract(b.locator, '$.page') AS INTEGER) END, 1),
                   CASE WHEN json_valid(b.locator) THEN CAST(json_extract(b.locator, '$.transcriptStart') AS REAL) END,
                   CASE WHEN json_valid(b.locator) THEN CAST(json_extract(b.locator, '$.transcriptEnd') AS REAL) END
            FROM evidence_blocks b JOIN evidence_block_objects o ON o.evidence_block_id = b.id
            WHERE o.knowledge_object_id = ? AND b.superseded_by_run IS NULL AND b.extraction_method IN ('ocr','vision','asr')
            ORDER BY b.ordinal;
            """, [.uuid(objectID)])
        var byPage: [Int: (method: String, lines: [String])] = [:]
        var speech: [(start: Double, end: Double, text: String)] = []
        for r in blockRows {
            if r.string(1) == TranscriptionMethod.asr.rawValue, let start = r.double(3) {
                speech.append((start, max(start, r.double(4) ?? start), r.string(0) ?? ""))
                continue
            }
            let page = Int(r.int(2) ?? 1)
            byPage[page, default: (r.string(1) ?? "ocr", [])].lines.append(r.string(0) ?? "")
        }
        var readings: [(span: TranscriptionSpan, method: TranscriptionMethod, text: String)] = byPage.sorted(by: { $0.key < $1.key }).map {
            (TranscriptionSpan.page($0.key), TranscriptionMethod(rawValue: $0.value.method) ?? .ocr, $0.value.lines.joined(separator: "\n"))
        }
        // D8 (2026-12-21) — a recording's timecoded lines, in pieces of `speechWindow` seconds, each one reading of its time
        // range (the locator kept on every line), checked like a scanned page.
        for w in Self.speechWindows(speech) { readings.append((w.span, .asr, w.text)) }
        for reading in readings {
            let (span, method, text) = reading
            guard !knownKeys.contains("\(part)|\(span.start)|\(method.rawValue)|\(Self.sha256(text))") else { continue }
            known.append(try await recordRawReading(sourceVersionID: sourceVersionID, objectID: objectID, span: span, method: method,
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

    /// D8 — a recording's review pieces: its lines in windows of this many seconds (by each line's start).
    nonisolated static let speechWindow: Double = 300

    /// The time windows of a recording's lines (in time order): window k spans [k·window, (k+1)·window) — fixed bounds, so
    /// a reading made again (another language, a retry) is a new draft of the SAME piece, never a new piece — its text the
    /// lines starting in it, in order.
    nonisolated static func speechWindows(_ lines: [(start: Double, end: Double, text: String)]) -> [(span: TranscriptionSpan, text: String)] {
        var groups: [Int: [(start: Double, end: Double, text: String)]] = [:]
        for l in lines { groups[Int(max(0, l.start) / speechWindow), default: []].append(l) }
        return groups.keys.sorted().compactMap { k in
            guard let g = groups[k]?.sorted(by: { $0.start < $1.start }), !g.isEmpty else { return nil }
            return (.time(Double(k) * speechWindow, Double(k + 1) * speechWindow), g.map(\.text).joined(separator: "\n"))
        }
    }

    nonisolated static func json<T: Encodable>(_ edits: [T]) -> String {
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

    /// The lines the machine read on one page of an occurrence, with their places when the reader recorded them (Vision
    /// line boxes of a picture, or the page-space box of a line read in a PDF page's picture area). A line with no recorded
    /// place is left out — a highlight is never invented. Reviewer-only.
    public func lineRegions(caseID: UUID, occurrence: TranscriptionOccurrence, actor: String?) async throws -> [TranscriptionLineRegion] {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .review)
        guard occurrence.caseID == caseID, let object = occurrence.objectID, occurrence.span.kind == .page else { return [] }
        let pages = Set(occurrence.span.pages)
        let rows = try await database.query("""
            SELECT b.id, b.raw_text,
                   COALESCE(CASE WHEN json_valid(b.locator) THEN CAST(json_extract(b.locator, '$.page') AS INTEGER) END, 1),
                   CASE WHEN json_valid(b.attributes) THEN json_extract(b.attributes, '$.regionNormalized') END,
                   CASE WHEN json_valid(b.locator) THEN json_extract(b.locator, '$.boundingBox') END
            FROM evidence_blocks b JOIN evidence_block_objects o ON o.evidence_block_id = b.id
            WHERE o.knowledge_object_id = ? AND b.superseded_by_run IS NULL AND b.extraction_method IN ('ocr','vision')
            ORDER BY b.ordinal, b.rowid;
            """, [.uuid(object)])
        var out: [TranscriptionLineRegion] = []
        for r in rows {
            guard let id = r.string(0), pages.contains(Int(r.int(2) ?? 1)) else { continue }
            let text = r.string(1) ?? ""
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            func box(_ i: Int) -> [Double]? {
                guard let raw = r.string(i), let v = try? JSONDecoder().decode([Double].self, from: Data(raw.utf8)), v.count == 4, v[2] > 0, v[3] > 0
                else { return nil }
                return v
            }
            if let b = box(3) {
                out.append(TranscriptionLineRegion(id: id, text: text, box: b, space: .normalizedBottomLeft))
            } else if let b = box(4) {
                out.append(TranscriptionLineRegion(id: id, text: text, box: b, space: .pagePointsBottomLeft))
            }
        }
        return out
    }

    /// Format coverage D2 / D8 (2026-12-21) — what each occurrence's machine reading was made in, from its blocks: the
    /// languages a page was read in (and whether a wrong-language re-read ran or the reading still looks wrong), or the
    /// language a recording piece was transcribed in and whether it was known. Occurrences with no such record are left
    /// out. Reviewer-only.
    public func languageNotes(caseID: UUID, occurrences: [TranscriptionOccurrence], actor: String?) async throws -> [UUID: TranscriptionLanguageNote] {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .review)
        var out: [UUID: TranscriptionLanguageNote] = [:]
        var byObject: [UUID: [TranscriptionOccurrence]] = [:]
        for o in occurrences where o.caseID == caseID { if let object = o.objectID { byObject[object, default: []].append(o) } }
        for (object, occs) in byObject {
            let rows = try await database.query("""
                SELECT b.extraction_method,
                       COALESCE(CASE WHEN json_valid(b.locator) THEN CAST(json_extract(b.locator, '$.page') AS INTEGER) END, 1),
                       CASE WHEN json_valid(b.locator) THEN CAST(json_extract(b.locator, '$.transcriptStart') AS REAL) END,
                       CASE WHEN json_valid(b.attributes) THEN json_extract(b.attributes, '$.\(OCRLanguageReport.languagesKey)') END,
                       CASE WHEN json_valid(b.attributes) THEN json_extract(b.attributes, '$.\(OCRLanguageReport.retriedKey)') END,
                       CASE WHEN json_valid(b.attributes) THEN json_extract(b.attributes, '$.\(OCRLanguageReport.suspectKey)') END,
                       b.language,
                       CASE WHEN json_valid(b.attributes) THEN json_extract(b.attributes, '$.\(TranscriptHandOff.languageKnownKey)') END
                FROM evidence_blocks b JOIN evidence_block_objects o ON o.evidence_block_id = b.id
                WHERE o.knowledge_object_id = ? AND b.superseded_by_run IS NULL AND b.extraction_method IN ('ocr','vision','asr')
                ORDER BY b.ordinal, b.rowid;
                """, [.uuid(object)])
            for occ in occs {
                var languages: [String] = []
                var retried = false, suspect = false, recording = false, known = true, any = false
                for r in rows {
                    let speech = r.string(0) == "asr"
                    if occ.span.kind == .time {
                        guard speech, let t = r.double(2), t >= occ.span.start, t < max(occ.span.end, occ.span.start + 0.001) else { continue }
                        recording = true
                        if let l = r.string(6), !languages.contains(l) { languages.append(l) }
                        if r.int(7) != 1 { known = false }
                        any = true
                    } else {
                        guard !speech, occ.span.pages.contains(Int(r.int(1) ?? 1)) else { continue }
                        if let raw = r.string(3), let list = try? JSONDecoder().decode([String].self, from: Data(raw.utf8)) {
                            for l in list where !languages.contains(l) { languages.append(l) }
                            any = true
                        }
                        if r.int(4) == 1 { retried = true }
                        if r.int(5) == 1 { suspect = true }
                    }
                }
                guard any else { continue }
                out[occ.id] = TranscriptionLanguageNote(languages: languages, retried: retried, suspect: suspect,
                                                        recording: recording, languageKnown: recording ? known : true)
            }
        }
        return out
    }

    /// A copy received against a "Request a better copy" request of a page that is still on hold for it.
    public struct ReceivedCopy: Sendable, Hashable {
        public let occurrenceID: UUID
        public let requestID: UUID
        public let sourceVersionID: UUID
        public let objectID: UUID?
        public let receivedAt: Date
    }

    /// The copies received against the case's better-copy requests whose page is still held for that request (the page's
    /// current decision is the hold that made the request), newest first per page — offered for review. Reviewer-only.
    public func receivedCopies(caseID: UUID, actor: String?) async throws -> [UUID: [ReceivedCopy]] {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .review)
        let rows = try await database.query("""
            SELECT p.occurrence_id, p.request_id, c.source_version_id, c.knowledge_object_id, c.linked_at
            FROM transcription_page_outcomes p
            JOIN transcription_decisions d ON d.id = p.decision_id
            JOIN transcription_occurrences o ON o.id = p.occurrence_id AND o.generation = d.generation
            JOIN investigation_evidence_request_receipts c ON c.request_id = p.request_id AND c.withdrawn_at IS NULL AND c.duplicate_of IS NULL
            WHERE upper(p.case_id) = upper(?) AND p.kind = 'betterCopyRequested'
            ORDER BY c.linked_at DESC, c.rowid DESC;
            """, [.uuid(caseID)])
        var out: [UUID: [ReceivedCopy]] = [:]
        for r in rows {
            guard let occ = r.uuid(0), let req = r.uuid(1), let version = r.uuid(2) else { continue }
            out[occ, default: []].append(ReceivedCopy(occurrenceID: occ, requestID: req, sourceVersionID: version, objectID: r.uuid(3),
                                                      receivedAt: r.date(4) ?? Date(timeIntervalSince1970: 0)))
        }
        return out
    }

    /// The earlier readings of a version marked legacy unverified by v237 (kind, page).
    public func legacyReadings(caseID: UUID, sourceVersionID: UUID, actor: String?) async throws -> [(kind: String, page: Int)] {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .review)
        return try await database.query("SELECT kind, page FROM transcription_legacy_readings WHERE source_version_id = ? ORDER BY page, kind;",
                                        [.uuid(sourceVersionID)]).map { ($0.string(0) ?? "", Int($0.int(1) ?? 0)) }
    }
}

// MARK: - The shared rule's mark count

public extension TranscriptionReviewPolicy {
    /// The reader's own marks of what it could not read, left in the text ([illegible], [uncertain …], [inaudible]).
    nonisolated static func unresolvedMarks(in text: String) -> Int {
        let lower = text.lowercased()
        return ["[illegible", "[uncertain", "[inaudible"].reduce(0) { $0 + lower.components(separatedBy: $1).count - 1 }
    }
}
