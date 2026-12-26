//
//  CaseStoreReading.swift
//  KalsmritikoshViewer
//
//  Evidence-reading programme W1 (owner 2026-12-18; Human Review brief §1, §2 rows 4–6, §4 B–D; OCR brief §2 rows 1–2) —
//  the phone store's one approved-text resolver and its review area:
//    • text is found by its exact place: case, evidence, source version, part occurrence (the stored object a later
//      version kept unchanged, never another part with the same bytes) and page; a reading of some pages speaks only for
//      those pages;
//    • a reading that is partly read (unsure lines, a reading that stopped) is shown as partial, never as case text;
//    • a typed transcription — and a page this device read from its picture — is a draft in the review area until a
//      person approves that exact text (bound by its digest); the approval writes the text, the decision, the current
//      pointer and the coverage in ONE transaction, with an operation ID so a second tap or a retried request returns the
//      first outcome; an approved reading stands until a newer approval of the same place — a later machine reading
//      never replaces it;
//    • a citation is pinned to the approved text version and its digest: an approval that corrects that text marks
//      every result resting on it for review at once, and a report refuses a reference whose text changed.
//    • W7 (owner 2026-12-20, schema v7): a draft can be closed without approving text — "No readable text" (checked; no
//      text, no passage) or "Request a better copy" (a case request prefilled for that page, made in the same
//      transaction) — each with an operation ID; the draft leaves the review area, its place stays unread.
//

import Foundation
import CryptoKit
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

/// Where a typed transcription belongs: the page of the part (a scan or a photo has one page per part) or a time range.
nonisolated enum CaseReadingPlace: Sendable, Equatable {
    case page(Int)
    case time(Double, Double)
}

/// A transcription waiting for a person (typed, or read from a page picture on this device), at its exact place.
nonisolated struct CaseReadingDraft: Sendable, Equatable, Identifiable {
    let id: UUID
    let evidenceID: UUID
    /// The newest version and the part's number in it (what the person sees).
    let version: Int
    let part: Int
    /// The pages of the part it is about (nil: the whole part, for a time range).
    let pages: [Int]?
    let locator: CaseLocatorKind
    let start: Double
    let end: Double
    let segments: [CaseReadSegment]
    /// Segment ordinals the reader was unsure of.
    let uncertain: [Int]
    let method: String
    let language: String
    let status: CaseReadStatus
    /// SHA-256 of the exact text and places: what the person approves.
    let digest: String
    let parentID: UUID?
    let actor: String
    let savedAt: Date
    var text: String { segments.map(\.text).joined(separator: "\n") }
}

/// What closed a draft without approving its text (W7, schema v7).
nonisolated enum CaseReadingOutcomeKind: String, Sendable, Equatable { case noReadableText, betterCopyRequested }

nonisolated struct CaseReadingOutcome: Sendable, Equatable, Identifiable {
    let id: UUID
    let operationID: UUID
    let draftID: UUID
    let evidenceID: UUID
    let version: Int
    let part: Int
    let pagesKey: String
    let kind: CaseReadingOutcomeKind
    let requestID: UUID?
    let reason: String
    let actor: String
    let at: Date
}

/// A person's approval of one transcription (the decision, and the text version it made current).
nonisolated struct CaseReadingApproval: Sendable, Equatable {
    let decisionID: UUID
    let operationID: UUID
    let revisionID: UUID
    let textVersionID: UUID
    let digest: String
    let generation: Int
    let actor: String
    let at: Date
    /// Review flags raised on work that quoted the text this approval replaced.
    let flagged: [UUID]
}

/// One text version of a part as the resolver sees it.
nonisolated struct CaseTextRow: Sendable, Equatable {
    let id: UUID
    let status: CaseReadStatus
    let reason: String?
    let language: String
    let method: String
    let pages: [Int]?
    let unreadPages: [Int]
    let partPages: Int?
    let incomplete: Bool
    let approved: Bool
}

/// The text of one part of the newest version as it stands now.
nonisolated struct CasePartText: Sendable, Equatable {
    struct Speaker: Sendable, Equatable {
        let row: CaseTextRow
        /// The pages this reading speaks for (nil: every page no other current reading speaks for).
        let pages: Set<Int>?
    }
    let speakers: [Speaker]
    /// Pages spoken for by readings of single pages.
    let claimed: Set<Int>
    let status: CaseReadStatus
    let reason: String?
    /// Known pages not fully read (a retry reads only these).
    let incompletePages: [Int]
    /// Transcriptions of this part waiting for a person.
    let pendingDrafts: Int
    /// The newest attempt of any kind (its language and status) — nil: never read.
    let lastLanguage: String?
    let lastStatus: CaseReadStatus?

    /// True when the passage (of text version `id`, at `locator`/`start`) is current case text: a fully read reading that
    /// still speaks for its page. A partly read reading never is.
    func admits(_ id: UUID, locator: CaseLocatorKind, start: Double) -> Bool {
        guard let s = speakers.first(where: { $0.row.id == id }), s.row.status == .read else { return false }
        guard locator == .page else { return true }
        let page = Int(start)
        if s.row.unreadPages.contains(page) { return false }
        if let pages = s.pages { return pages.contains(page) }
        return !claimed.contains(page)
    }
}

extension CaseStore {

    nonisolated static func hex(_ d: some Sequence<UInt8>) -> String { d.map { String(format: "%02x", $0) }.joined() }

    /// SHA-256 of the exact text and places (locator, start, end, text — in order).
    nonisolated static func textDigest(_ segments: [CaseReadSegment]) -> String {
        let canon = segments.map { "\($0.locator.rawValue)\t\($0.start)\t\($0.end)\t\($0.text)" }.joined(separator: "\n")
        return hex(SHA256.hash(data: Data(canon.utf8)))
    }

    nonisolated static func pagesKey(_ pages: [Int]?) -> String {
        pages.map { Array(Set($0)).sorted().map(String.init).joined(separator: ",") } ?? "all"
    }

    nonisolated static func ints(_ json: String?) -> [Int]? {
        guard let json, let d = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode([Int].self, from: d)
    }

    /// The digest of one text version: as recorded, or (before v6) from its passages.
    func textDigest(_ db: CaseSQL, _ textVersionID: UUID) throws -> String {
        if let d = try db.query("SELECT text_digest FROM text_versions WHERE id = ?;", [.text(textVersionID.uuidString)]).first?.s(0), !d.isEmpty { return d }
        let segs = try db.query("SELECT locator, start, end, text FROM passages WHERE text_version_id = ? ORDER BY ordinal;", [.text(textVersionID.uuidString)])
            .map { CaseReadSegment(locator: CaseLocatorKind(rawValue: $0.s(0) ?? "") ?? .page, start: $0.d(1) ?? 0, end: $0.d(2) ?? 0, text: $0.s(3) ?? "") }
        return Self.textDigest(segs)
    }

    // MARK: The resolver

    /// The text of one part of the newest version: by case, evidence, the part's own stored object (the versions that
    /// kept it unchanged) and page. Approved transcriptions stand first (newest first); readings that need no approval
    /// fill the pages no approval speaks for; a reading of the whole part ends the search.
    func partText(_ db: CaseSQL, _ caseID: UUID, _ evidenceID: UUID, _ part: (part: Int, rowID: UUID, sha: String, object: String)) throws -> CasePartText {
        let rows = try db.query("""
            SELECT t.id, t.status, t.reason, t.language, t.method, t.pages_json, t.unread_pages_json, t.part_pages, t.incomplete, t.review,
                   (t.review IS NULL OR EXISTS (SELECT 1 FROM reading_current c WHERE c.text_version_id = t.id AND c.decision = 'approved'))
            FROM text_versions t JOIN source_versions s ON s.evidence_id = t.evidence_id AND s.version = t.version AND s.part = t.part
            WHERE t.evidence_id = ? AND t.case_id = ? AND s.object_file = ? ORDER BY t.at DESC, t.rowid DESC;
            """, [.text(evidenceID.uuidString), .text(caseID.uuidString), .text(part.object)])
        let all = rows.compactMap { r -> (CaseTextRow, eligible: Bool)? in
            guard let id = r.s(0).flatMap(UUID.init(uuidString:)) else { return nil }
            let row = CaseTextRow(id: id, status: CaseReadStatus(rawValue: r.s(1) ?? "") ?? .notRead, reason: r.s(2), language: r.s(3) ?? "und",
                                  method: r.s(4) ?? "", pages: Self.ints(r.s(5)), unreadPages: Self.ints(r.s(6)) ?? [], partPages: r.i(7),
                                  incomplete: (r.i(8) ?? 0) != 0, approved: r.s(9) == "approved")
            return (row, (r.i(10) ?? 0) != 0)
        }
        let eligible = all.filter { $0.eligible }.map { $0.0 }
        let ordered = eligible.filter(\.approved) + eligible.filter { !$0.approved }
        var claimed = Set<Int>()
        var speakers: [CasePartText.Speaker] = []
        var base: CaseTextRow?
        for r in ordered {
            if let pages = r.pages {
                let mine = Set(pages).subtracting(claimed)
                guard !mine.isEmpty else { continue }
                claimed.formUnion(mine)
                speakers.append(.init(row: r, pages: mine))
            } else {
                base = r
                speakers.append(.init(row: r, pages: nil))
                break
            }
        }
        // Per page: read only when the reading speaking for it read it fully.
        var read = Set<Int>(), notFull = Set<Int>()
        for s in speakers {
            for p in s.pages ?? [] {
                if s.row.status == .read && !s.row.unreadPages.contains(p) { read.insert(p) } else { notFull.insert(p) }
            }
        }
        let total = speakers.compactMap(\.row.partPages).max()
        let incompleteRow = speakers.contains { $0.row.incomplete }
        var anyRead = !read.isEmpty
        let full: Bool
        if let t = total, t > 0 {
            for p in 1...t where !claimed.contains(p) {
                if let b = base, b.status == .read, !b.unreadPages.contains(p) { read.insert(p) } else { notFull.insert(p) }
            }
            anyRead = !read.isEmpty || speakers.contains { $0.row.status == .partlyRead }
            full = notFull.isEmpty && !incompleteRow
        } else if let b = base {
            notFull.formUnion(Set(b.unreadPages).subtracting(claimed))
            anyRead = anyRead || b.status != .notRead
            full = b.status == .read && notFull.isEmpty && !incompleteRow
        } else {
            full = false    // pages read without knowing how many the part has
        }
        let status: CaseReadStatus = full ? .read : (anyRead ? .partlyRead : .notRead)
        let pending = try pendingDraftRows(db, caseID, evidenceID, object: part.object).count
        var reason: String?
        if status != .read {
            reason = pending > 0 ? CaseReadReason.awaitingReview.rawValue
                : (speakers.first { $0.row.status != .read || !$0.row.unreadPages.isEmpty }?.row.reason ?? all.first?.0.reason ?? CaseReadReason.notYetRead.rawValue)
        }
        return CasePartText(speakers: speakers, claimed: claimed, status: status, reason: reason, incompletePages: notFull.sorted(),
                            pendingDrafts: pending, lastLanguage: all.first?.0.language, lastStatus: all.first?.0.status)
    }

    /// The current passages of one part (its exact place, text, and the reading they come from), in page order.
    func partPassages(_ db: CaseSQL, _ t: CasePartText, matching words: String?) throws
        -> [(id: UUID, locator: CaseLocatorKind, start: Double, end: Double, text: String, row: CaseTextRow)] {
        var out: [(id: UUID, locator: CaseLocatorKind, start: Double, end: Double, text: String, row: CaseTextRow, order: Int)] = []
        for s in t.speakers where s.row.status == .read {
            var sql = "SELECT id, locator, start, end, text FROM passages WHERE text_version_id = ?"
            var binds: [CaseSQL.Value] = [.text(s.row.id.uuidString)]
            if let words { sql += " AND folded LIKE ? ESCAPE '\\'"; binds.append(.text(Self.likePattern(words))) }
            for q in try db.query(sql + " ORDER BY ordinal;", binds) {
                guard let pid = q.s(0).flatMap(UUID.init(uuidString:)) else { continue }
                let locator = CaseLocatorKind(rawValue: q.s(1) ?? "") ?? .page
                let start = q.d(2) ?? 0
                guard t.admits(s.row.id, locator: locator, start: start) else { continue }
                out.append((pid, locator, start, q.d(3) ?? 0, q.s(4) ?? "", s.row, out.count))
            }
        }
        // Page order (a page typed later sits where it belongs); one reading's own order within a page.
        out.sort { ($0.locator == .page ? $0.start : 0, $0.order) < ($1.locator == .page ? $1.start : 0, $1.order) }
        return out.map { ($0.id, $0.locator, $0.start, $0.end, $0.text, $0.row) }
    }

    /// The newest version's part a source occurrence continues (the same stored object, the same bytes) — nil when the
    /// newest version no longer has it.
    func newestPart(_ db: CaseSQL, _ evidenceID: UUID, version: Int, part: Int) throws -> (part: Int, rowID: UUID, sha: String, object: String)? {
        guard let r = try db.query("SELECT object_file, sha256 FROM source_versions WHERE evidence_id = ? AND version = ? AND part = ?;",
                                   [.text(evidenceID.uuidString), .int(Int64(version)), .int(Int64(part))]).first else { return nil }
        return try newestParts(db, evidenceID).parts.first { $0.object == r.s(0) && $0.sha == r.s(1) }
    }

    /// A citation still quotes current case text: its place is in the newest version, and — when it was pinned to an
    /// approved text version — that text still speaks for its page with the same digest.
    func citationTextIsCurrent(_ db: CaseSQL, _ caseID: UUID, _ x: CaseCitation) throws -> Bool {
        guard let tv = x.textVersionID else { return true }
        guard let p = try newestPart(db, x.evidenceID, version: x.version, part: x.part) else { return false }
        guard try partText(db, caseID, x.evidenceID, p).admits(tv, locator: x.locator, start: x.start) else { return false }
        if let pinned = x.textDigest, !pinned.isEmpty { return try textDigest(db, tv) == pinned }
        return true
    }

    // MARK: The review area

    private static let draftColumns = """
        r.id, r.version, r.part, r.pages_json, r.locator, r.start, r.end, r.segments_json, r.uncertain_json, r.method, r.language, r.status,
        r.text_digest, r.parent_id, r.actor, r.at, r.case_id, r.source_sha, r.object_file, r.pages_key, r.part_pages, r.incomplete, r.reason,
        r.evidence_id
        """

    /// Drafts of one stored object waiting for a person: no newer draft of them, and no decision on their place since.
    private func pendingDraftRows(_ db: CaseSQL, _ caseID: UUID, _ evidenceID: UUID, object: String) throws -> [[CaseSQL.Value]] {
        try db.query("""
            SELECT \(Self.draftColumns) FROM reading_revisions r
            JOIN source_versions s ON s.evidence_id = r.evidence_id AND s.version = r.version AND s.part = r.part
            WHERE r.evidence_id = ? AND r.case_id = ? AND s.object_file = ?
              AND NOT EXISTS (SELECT 1 FROM reading_revisions c WHERE c.parent_id = r.id)
              AND NOT EXISTS (SELECT 1 FROM reading_outcomes x WHERE x.revision_id = r.id)
              AND NOT EXISTS (SELECT 1 FROM reading_decisions d WHERE d.evidence_id = r.evidence_id AND d.version = r.version AND d.part = r.part
                              AND (d.revision_id = r.id OR (d.pages_key = r.pages_key AND d.at >= r.at)))
            ORDER BY r.at, r.rowid;
            """, [.text(evidenceID.uuidString), .text(caseID.uuidString), .text(object)])
    }

    private func draft(from r: [CaseSQL.Value], version: Int, part: Int, evidenceID: UUID) -> CaseReadingDraft? {
        guard let id = r.s(0).flatMap(UUID.init(uuidString:)) else { return nil }
        let segs = (r.s(7)?.data(using: .utf8)).flatMap { try? JSONDecoder().decode([CaseReadSegment].self, from: $0) } ?? []
        return CaseReadingDraft(id: id, evidenceID: evidenceID, version: version, part: part, pages: Self.ints(r.s(3)),
                                locator: CaseLocatorKind(rawValue: r.s(4) ?? "") ?? .page, start: r.d(5) ?? 0, end: r.d(6) ?? 0, segments: segs,
                                uncertain: Self.ints(r.s(8)) ?? [], method: r.s(9) ?? "", language: r.s(10) ?? "und",
                                status: CaseReadStatus(rawValue: r.s(11) ?? "") ?? .read, digest: r.s(12) ?? "",
                                parentID: r.s(13).flatMap(UUID.init(uuidString:)), actor: r.s(14) ?? "", savedAt: r.date(15) ?? Date())
    }

    /// The transcriptions of a source waiting for a person (the review area: only someone who works in the case).
    func readingDrafts(of evidenceID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseReadingDraft]> {
        outcome(evidenceID.uuidString) {
            let (caseID, _) = try requireEvidence(evidenceID, .work, actor)
            let db = try ledger()
            let newest = try newestParts(db, evidenceID)
            var out: [CaseReadingDraft] = []
            for p in newest.parts {
                out += try pendingDraftRows(db, caseID, evidenceID, object: p.object).compactMap {
                    draft(from: $0, version: newest.version, part: p.part, evidenceID: evidenceID)
                }
            }
            return out
        }
    }

    /// Record one transcription as a draft revision (inside the caller's transaction).
    func insertDraft(_ db: CaseSQL, id: UUID, caseID: UUID, evidenceID: UUID, version: Int, part: (part: Int, rowID: UUID, sha: String, object: String),
                     parent: UUID?, method: String, language: String, locator: CaseLocatorKind, pages: [Int]?, partPages: Int?,
                     span: (Double, Double), segments: [CaseReadSegment], uncertain: [Int], status: CaseReadStatus, reason: CaseReadReason?,
                     incomplete: Bool, actor: CaseActor, role: CaseAccessRole, at date: Date) throws {
        try db.exec("""
            INSERT INTO reading_revisions (id, case_id, evidence_id, version, part, source_sha, object_file, parent_id, pages_key, pages_json,
                part_pages, locator, start, end, method, language, segments_json, text_digest, uncertain_json, status, reason, incomplete, actor, role, at)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
            """, [.text(id.uuidString), .text(caseID.uuidString), .text(evidenceID.uuidString), .int(Int64(version)), .int(Int64(part.part)),
                  .text(part.sha), .text(part.object), parent.map { .text($0.uuidString) } ?? .null, .text(Self.pagesKey(pages)),
                  pages.map { .text(Self.encode($0)) } ?? .null, partPages.map { .int(Int64($0)) } ?? .null, .text(locator.rawValue),
                  .real(span.0), .real(span.1), .text(method), .text(language), .text(Self.encode(segments)), .text(Self.textDigest(segments)),
                  .text(Self.encode(uncertain)), .text(status == .read ? "read" : "partlyRead"), reason.map { .text($0.rawValue) } ?? .null,
                  .int(incomplete ? 1 : 0), .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970)])
        let place = pages.map { "page " + Self.pagesKey($0) } ?? "\(Self.clock(span.0))–\(Self.clock(span.1))"
        try custody(db, evidenceID, caseID, action: "readingDrafted", actor: actor.name, role: role.rawValue,
                    detail: "\(method) part \(part.part) \(place): draft \(id.uuidString) — awaiting a person's approval", at: date, tz: Self.zone())
    }

    /// A part's page count when it can be known: a PDF's pages, one for a picture or a scanned page (nil: unknown).
    private func pageCount(of part: (part: Int, rowID: UUID, sha: String, object: String), kind: EvidenceKind) -> Int? {
        if kind == .scan || kind == .photo { return 1 }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("case-count-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temp) }
        do { try decryptObject(part.object, to: temp) } catch { return nil }
        guard let data = try? Data(contentsOf: temp, options: .mappedIfSafe) else { return nil }
        if data.starts(with: Data("%PDF".utf8)) { let n = Self.pdfPageCount(data); return n > 0 ? n : nil }
        return CaseLocalReader.isImage(data) ? 1 : nil
    }

    /// The manual route: a person types what a part says, at its REAL place — a page of the part (a scan or a photo has
    /// one page per part), or a time range of a recording. Saved as a draft in the review area (with `revising`: a
    /// correction of an earlier draft, which stays); it becomes case text only by `approveReading`. Lines are kept as
    /// typed (blank lines dropped). Nothing is saved on failure — the caller keeps what was typed.
    func addManualText(_ evidenceID: UUID, part: Int, place: CaseReadingPlace?, text: String, language: String, revising parent: UUID? = nil,
                       as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseReadingDraft> {
        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !lines.isEmpty else { return .unavailable(CaseUnavailable(reason: .incomplete, intended: "text")) }
        return outcome(evidenceID.uuidString) {
            let (caseID, role) = try requireEvidence(evidenceID, .work, actor)
            let db = try ledger()
            guard let ev = try db.query("SELECT kind, duration_seconds FROM evidence WHERE id = ?;", [.text(evidenceID.uuidString)]).first else {
                throw CaseUnavailable(reason: .recordMissing, intended: evidenceID.uuidString)
            }
            let kind = EvidenceKind(rawValue: ev.s(0) ?? "") ?? .file
            let newest = try newestParts(db, evidenceID)
            guard let p = newest.parts.first(where: { $0.part == part }) else { throw CaseUnavailable(reason: .recordMissing, intended: "part \(part)") }
            let timed = kind == .audio || kind == .video
            let locator: CaseLocatorKind, pages: [Int]?, partPages: Int?, span: (Double, Double), incomplete: Bool
            switch place {
            case .page(let n)? where !timed:
                let count = pageCount(of: p, kind: kind)
                guard n >= 1, count.map({ n <= $0 }) ?? true else { throw CaseUnavailable(reason: .incomplete, intended: "page") }
                locator = .page; pages = [n]; partPages = count; span = (Double(n), Double(n)); incomplete = false
            case .time(let s, let e)? where timed:
                let duration = ev.d(1)
                guard s >= 0, e > s, duration.map({ e <= $0 + 0.5 }) ?? true else { throw CaseUnavailable(reason: .incomplete, intended: "time") }
                // A range shorter than the recording leaves the rest unread (an unknown length cannot be claimed whole).
                locator = .time; pages = nil; partPages = nil; span = (s, e); incomplete = duration.map { s > 0.5 || e < $0 - 0.5 } ?? true
            default:
                throw CaseUnavailable(reason: .incomplete, intended: timed ? "time" : "page")
            }
            if let parent {
                guard try !db.query("SELECT 1 FROM reading_revisions WHERE id = ? AND evidence_id = ? AND object_file = ?;",
                                    [.text(parent.uuidString), .text(evidenceID.uuidString), .text(p.object)]).isEmpty else {
                    throw CaseUnavailable(reason: .recordMissing, intended: parent.uuidString)
                }
            }
            let segments = lines.map { CaseReadSegment(locator: locator, start: span.0, end: span.1, text: $0) }
            let id = UUID()
            try transaction(db) {
                try insertDraft(db, id: id, caseID: caseID, evidenceID: evidenceID, version: newest.version, part: p, parent: parent, method: "manual",
                                language: language, locator: locator, pages: pages, partPages: partPages, span: span, segments: segments, uncertain: [],
                                status: .read, reason: nil, incomplete: incomplete, actor: actor, role: role, at: date)
                if CaseStoreFaults.hit(.draftWrite) { throw CaseUnavailable(reason: .lowStorage, intended: "draft") }
            }
            return CaseReadingDraft(id: id, evidenceID: evidenceID, version: newest.version, part: p.part, pages: pages, locator: locator,
                                    start: span.0, end: span.1, segments: segments, uncertain: [], method: "manual", language: language, status: .read,
                                    digest: Self.textDigest(segments), parentID: parent, actor: actor.name, savedAt: date)
        }
    }

    private func approval(_ db: CaseSQL, where clause: String, _ binds: [CaseSQL.Value]) throws -> (CaseReadingApproval, decision: String)? {
        guard let r = try db.query("""
            SELECT id, op_id, revision_id, text_version_id, text_digest, generation, actor, at, decision FROM reading_decisions WHERE \(clause)
            ORDER BY generation DESC, at DESC, rowid DESC LIMIT 1;
            """, binds).first,
              let id = r.s(0).flatMap(UUID.init(uuidString:)), let op = r.s(1).flatMap(UUID.init(uuidString:)),
              let rev = r.s(2).flatMap(UUID.init(uuidString:)) else { return nil }
        return (CaseReadingApproval(decisionID: id, operationID: op, revisionID: rev, textVersionID: r.s(3).flatMap(UUID.init(uuidString:)) ?? rev,
                                    digest: r.s(4) ?? "", generation: r.i(5) ?? 1, actor: r.s(6) ?? "", at: r.date(7) ?? Date(), flagged: []), r.s(8) ?? "")
    }

    /// A person approves one transcription: "I checked this text against this source" (never a claim that the document is
    /// true). `digest` is the digest of the text they were shown — the decision is bound to exactly that text. In ONE
    /// transaction: the text version (with its passages), the decision with its generation and the prior decision, the
    /// current pointer, review flags on work that quoted text it replaces, and the coverage. A repeated request with the
    /// same `operation` (a second tap, a retry after a failure that did commit) returns the first outcome; a failure
    /// publishes nothing and the draft stays.
    func approveReading(_ draftID: UUID, digest: String, operation: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseReadingApproval> {
        outcome(draftID.uuidString) {
            let db = try ledger()
            guard let r = try db.query("SELECT \(Self.draftColumns) FROM reading_revisions r WHERE r.id = ?;", [.text(draftID.uuidString)]).first,
                  let evidenceID = r.s(23).flatMap(UUID.init(uuidString:)) else {
                throw CaseUnavailable(reason: .recordMissing, intended: draftID.uuidString)
            }
            let (caseID, role) = try requireEvidence(evidenceID, .work, actor)
            // A repeated request (same operation): the first outcome — only for the same draft.
            if let prior = try approval(db, where: "op_id = ?", [.text(operation.uuidString)])?.0 {
                guard prior.revisionID == draftID else { throw CaseUnavailable(reason: .incomplete, intended: "operation") }
                return prior
            }
            guard r.s(16) == caseID.uuidString, let version = r.i(1), let partNo = r.i(2),
                  let d = draft(from: r, version: version, part: partNo, evidenceID: evidenceID) else {
                throw CaseUnavailable(reason: .recordMissing, intended: draftID.uuidString)
            }
            // Bound to the exact text the person was shown (and the stored text is still that text).
            guard digest == d.digest, Self.textDigest(d.segments) == d.digest else { throw CaseUnavailable(reason: .incomplete, intended: "digest") }
            // The source occurrence is still in the newest version, byte for byte.
            guard let now = try newestPart(db, evidenceID, version: version, part: partNo), now.sha == r.s(17), now.object == r.s(18) else {
                throw CaseUnavailable(reason: .recordMissing, intended: "source changed")
            }
            let pagesKey = r.s(19) ?? "all"
            let placeClause = "evidence_id = ? AND version = ? AND part = ? AND pages_key = ?"
            let placeBinds: [CaseSQL.Value] = [.text(evidenceID.uuidString), .int(Int64(version)), .int(Int64(partNo)), .text(pagesKey)]
            let current = try approval(db, where: placeClause, placeBinds)
            // Approved already (a second tap with another request): that outcome, no second decision.
            if let c = current, c.decision == "approved", c.0.revisionID == draftID { return c.0 }
            guard try db.query("SELECT 1 FROM reading_revisions WHERE parent_id = ?;", [.text(draftID.uuidString)]).isEmpty else {
                throw CaseUnavailable(reason: .incomplete, intended: "a newer draft")
            }
            let newestVersion = try newestParts(db, evidenceID).version
            let tv = UUID(), decision = UUID()
            let generation = (current?.0.generation ?? 0) + 1
            var flagged: [UUID] = []
            try transaction(db) {
                let before = try partText(db, caseID, evidenceID, now)
                try db.exec("""
                    INSERT INTO text_versions (id, evidence_id, case_id, version, part, part_sha, method, language, status, reason, derivative_id, actor, at,
                        pages_json, unread_pages_json, part_pages, incomplete, review, text_digest)
                    VALUES (?,?,?,?,?,?,?,?,'read',NULL,NULL,?,?,?,'[]',?,?,'approved',?);
                    """, [.text(tv.uuidString), .text(evidenceID.uuidString), .text(caseID.uuidString), .int(Int64(version)), .int(Int64(partNo)),
                          .text(now.sha), .text(d.method), .text(d.language), .text(actor.name), .real(date.timeIntervalSince1970),
                          d.pages.map { .text(Self.encode($0)) } ?? .null, r.i(20).map { .int(Int64($0)) } ?? .null, .int(Int64(r.i(21) ?? 0)), .text(d.digest)])
                for (i, s) in d.segments.enumerated() {
                    try db.exec("""
                        INSERT INTO passages (id, text_version_id, evidence_id, case_id, part_sha, locator, start, end, ordinal, text, folded)
                        VALUES (?,?,?,?,?,?,?,?,?,?,?);
                        """, [.text(UUID().uuidString), .text(tv.uuidString), .text(evidenceID.uuidString), .text(caseID.uuidString), .text(now.sha),
                              .text(s.locator.rawValue), .real(s.start), .real(s.end), .int(Int64(i)), .text(s.text), .text(Self.fold(s.text))])
                }
                try db.exec("""
                    INSERT INTO reading_decisions (id, op_id, case_id, evidence_id, version, part, pages_key, generation, revision_id, decision,
                        text_version_id, text_digest, source_sha, prior_decision, actor, role, at)
                    VALUES (?,?,?,?,?,?,?,?,?,'approved',?,?,?,?,?,?,?);
                    """, [.text(decision.uuidString), .text(operation.uuidString), .text(caseID.uuidString), .text(evidenceID.uuidString),
                          .int(Int64(version)), .int(Int64(partNo)), .text(pagesKey), .int(Int64(generation)), .text(draftID.uuidString),
                          .text(tv.uuidString), .text(d.digest), .text(now.sha), current.map { .text($0.0.decisionID.uuidString) } ?? .null,
                          .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970)])
                if CaseStoreFaults.hit(.approvalWrite) { throw CaseUnavailable(reason: .interrupted, intended: "approval") }
                let after = try partText(db, caseID, evidenceID, now)
                flagged = try flagReplacedText(db, caseID, evidenceID, before: before, after: after, newestVersion: newestVersion, at: date)
                let place = d.pages.map { "page " + Self.pagesKey($0) } ?? "\(Self.clock(d.start))–\(Self.clock(d.end))"
                try custody(db, evidenceID, caseID, action: "readingApproved", actor: actor.name, role: role.rawValue,
                            detail: "\(d.method) part \(now.part) \(place): revision \(draftID.uuidString) approved as checked against the source (generation \(generation))",
                            at: date, tz: Self.zone())
                try log(db, caseID, "readingApproved", actor, role, "\(evidenceID.uuidString) part \(now.part) \(place)", date)
                try recordCoverage(db, caseID, cause: "readingApproved", at: date)
            }
            return CaseReadingApproval(decisionID: decision, operationID: operation, revisionID: draftID, textVersionID: tv, digest: d.digest,
                                       generation: generation, actor: actor.name, at: date, flagged: flagged)
        }
    }

    /// Work that quoted text this change took out of current use (the same scan, its text corrected) is marked for review
    /// at once: one flag per citation, the quoted text kept.
    private func flagReplacedText(_ db: CaseSQL, _ caseID: UUID, _ evidenceID: UUID, before: CasePartText, after: CasePartText,
                                  newestVersion: Int, at date: Date) throws -> [UUID] {
        let cites = try db.query("""
            SELECT c.id, c.owner_kind, c.owner_id, c.quote, c.version, c.text_version_id, c.locator, c.start FROM citations c
            WHERE c.evidence_id = ? AND c.text_version_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM review_flags f WHERE f.citation_id = c.id
                AND NOT EXISTS (SELECT 1 FROM review_flag_closures k WHERE k.flag_id = f.id))
              AND (c.owner_kind <> 'finding' OR c.owner_revision = (SELECT MAX(r.revision) FROM finding_revisions r WHERE r.finding_id = c.owner_id))
              AND (c.owner_kind <> 'jobRecord' OR c.owner_revision = (SELECT MAX(j.revision) FROM job_record_revisions j WHERE j.record_id = c.owner_id));
            """, [.text(evidenceID.uuidString)])
        var flagged: [UUID] = []
        for c in cites {
            guard let tv = c.s(5).flatMap(UUID.init(uuidString:)) else { continue }
            let locator = CaseLocatorKind(rawValue: c.s(6) ?? "") ?? .page, start = c.d(7) ?? 0
            guard before.admits(tv, locator: locator, start: start), !after.admits(tv, locator: locator, start: start) else { continue }
            let flag = UUID()
            try db.exec("""
                INSERT INTO review_flags (id, case_id, owner_kind, owner_id, citation_id, evidence_id, old_version, new_version, old_text, raised_at)
                VALUES (?,?,?,?,?,?,?,?,?,?);
                """, [.text(flag.uuidString), .text(caseID.uuidString), .text(c.s(1) ?? ""), .text(c.s(2) ?? ""), .text(c.s(0) ?? ""),
                      .text(evidenceID.uuidString), .int(Int64(c.i(4) ?? newestVersion)), .int(Int64(newestVersion)), .text(c.s(3) ?? ""),
                      .real(date.timeIntervalSince1970)])
            flagged.append(flag)
        }
        return flagged
    }

    // MARK: Closing a draft without text (W7)

    /// "No readable text": the person checked the page and found nothing readable on it. No text is approved and no
    /// passage made; the draft leaves the review area and its place stays unread. A repeated `operation` returns the
    /// first outcome.
    func recordNoReadableText(_ draftID: UUID, reason: String = "", operation: UUID, as actor: CaseActor, at date: Date = Date())
        -> CaseOutcome<CaseReadingOutcome> {
        let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        return closeDraft(draftID, kind: .noReadableText,
                          reason: why.isEmpty ? ViewerText.text("evidence.drafts.noText.reason", "No readable text on this page") : why,
                          request: nil, operation: operation, actor: actor, date: date)
    }

    /// "Request a better copy": a case request for a better copy of the draft's page (its description prefilled by the
    /// caller, one item naming the page, the person it is asked of) and the draft put aside for it — one transaction.
    func requestBetterCopy(_ draftID: UUID, description: String, item: String, recipient: String, operation: UUID, as actor: CaseActor,
                           at date: Date = Date()) -> CaseOutcome<CaseReadingOutcome> {
        let what = description.trimmingCharacters(in: .whitespacesAndNewlines), who = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !what.isEmpty, !who.isEmpty, !item.trimmingCharacters(in: .whitespaces).isEmpty else {
            return .unavailable(CaseUnavailable(reason: .incomplete, intended: "request"))
        }
        return closeDraft(draftID, kind: .betterCopyRequested,
                          reason: ViewerText.text("evidence.drafts.copy.reason", "Waiting for a better copy — the scan is unreadable"),
                          request: (what, item, who), operation: operation, actor: actor, date: date)
    }

    private func closeDraft(_ draftID: UUID, kind: CaseReadingOutcomeKind, reason: String, request: (String, String, String)?,
                            operation: UUID, actor: CaseActor, date: Date) -> CaseOutcome<CaseReadingOutcome> {
        outcome(draftID.uuidString) {
            let db = try ledger()
            guard let r = try db.query("SELECT \(Self.draftColumns) FROM reading_revisions r WHERE r.id = ?;", [.text(draftID.uuidString)]).first,
                  let evidenceID = r.s(23).flatMap(UUID.init(uuidString:)), let caseID = r.s(16).flatMap(UUID.init(uuidString:)),
                  let version = r.i(1), let part = r.i(2) else {
                throw CaseUnavailable(reason: .recordMissing, intended: draftID.uuidString)
            }
            let (evidenceCase, role) = try requireEvidence(evidenceID, .work, actor)
            guard evidenceCase == caseID else { throw CaseUnavailable(reason: .notPermitted, intended: draftID.uuidString) }
            if let prior = try readingOutcomes(db, where: "op_id = ?", [.text(operation.uuidString)]).first {
                guard prior.draftID == draftID, prior.kind == kind else { throw CaseUnavailable(reason: .incomplete, intended: "operation") }
                return prior
            }
            guard try pendingDraftRows(db, caseID, evidenceID, object: r.s(18) ?? "").contains(where: { $0.s(0) == draftID.uuidString }) else {
                throw CaseUnavailable(reason: .incomplete, intended: "a draft no longer waiting")
            }
            let id = UUID(), requestID = request == nil ? nil : UUID()
            let pagesKey = r.s(19) ?? "all"
            try transaction(db) {
                if let request, let requestID {
                    let (what, item, who) = request
                    let letter = Self.requestLetter(recipient: who, description: what, items: [item], due: nil, from: actor.name)
                    try db.exec("INSERT INTO requests (id, case_id, description, recipient, owner, due_at, enquiry_id, letter, actor, at) VALUES (?,?,?,?,?,NULL,NULL,?,?,?);",
                                [.text(requestID.uuidString), .text(caseID.uuidString), .text(what), .text(who), .text(actor.name), .text(letter),
                                 .text(actor.name), .real(date.timeIntervalSince1970)])
                    try db.exec("INSERT INTO request_items (id, request_id, ordinal, label) VALUES (?,?,1,?);",
                                [.text(UUID().uuidString), .text(requestID.uuidString), .text(item)])
                    try log(db, caseID, "requestPrepared", actor, role, requestID.uuidString, date)
                }
                try db.exec("""
                    INSERT INTO reading_outcomes (id, op_id, case_id, evidence_id, version, part, pages_key, revision_id, outcome, request_id, reason, actor, role, at)
                    VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                    """, [.text(id.uuidString), .text(operation.uuidString), .text(caseID.uuidString), .text(evidenceID.uuidString), .int(Int64(version)),
                          .int(Int64(part)), .text(pagesKey), .text(draftID.uuidString), .text(kind.rawValue),
                          requestID.map { .text($0.uuidString) } ?? .null, .text(reason), .text(actor.name), .text(role.rawValue),
                          .real(date.timeIntervalSince1970)])
                if CaseStoreFaults.hit(.approvalWrite) { throw CaseUnavailable(reason: .interrupted, intended: "outcome") }
                try custody(db, evidenceID, caseID, action: kind == .noReadableText ? "readingNoText" : "readingBetterCopyRequested",
                            actor: actor.name, role: role.rawValue,
                            detail: "part \(part) pages \(pagesKey): draft \(draftID.uuidString) — \(kind.rawValue); no text approved",
                            at: date, tz: Self.zone())
                try log(db, caseID, kind == .noReadableText ? "readingNoText" : "readingBetterCopyRequested", actor, role,
                        "\(evidenceID.uuidString) part \(part) pages \(pagesKey)", date)
            }
            return CaseReadingOutcome(id: id, operationID: operation, draftID: draftID, evidenceID: evidenceID, version: version, part: part,
                                      pagesKey: pagesKey, kind: kind, requestID: requestID, reason: reason, actor: actor.name, at: date)
        }
    }

    private func readingOutcomes(_ db: CaseSQL, where clause: String, _ binds: [CaseSQL.Value]) throws -> [CaseReadingOutcome] {
        try db.query("""
            SELECT id, op_id, revision_id, evidence_id, version, part, pages_key, outcome, request_id, reason, actor, at FROM reading_outcomes
            WHERE \(clause) ORDER BY at, rowid;
            """, binds).compactMap { r in
            guard let id = r.s(0).flatMap(UUID.init(uuidString:)), let op = r.s(1).flatMap(UUID.init(uuidString:)),
                  let draft = r.s(2).flatMap(UUID.init(uuidString:)), let ev = r.s(3).flatMap(UUID.init(uuidString:)),
                  let kind = CaseReadingOutcomeKind(rawValue: r.s(7) ?? "") else { return nil }
            return CaseReadingOutcome(id: id, operationID: op, draftID: draft, evidenceID: ev, version: r.i(4) ?? 1, part: r.i(5) ?? 1,
                                      pagesKey: r.s(6) ?? "all", kind: kind, requestID: r.s(8).flatMap(UUID.init(uuidString:)),
                                      reason: r.s(9) ?? "", actor: r.s(10) ?? "", at: r.date(11) ?? Date())
        }
    }

    /// The drafts of a source closed without text (checked: no readable text; better copy requested), oldest first.
    func readingOutcomes(of evidenceID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseReadingOutcome]> {
        outcome(evidenceID.uuidString) {
            _ = try requireEvidence(evidenceID, .work, actor)
            return try readingOutcomes(try ledger(), where: "evidence_id = ?", [.text(evidenceID.uuidString)])
        }
    }
}
