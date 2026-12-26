//
//  CaseStoreText.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S3 · Find and verify evidence (inv.ask) — in the standalone case store:
//    • text read on this device from a source version is kept as its own derived version (method, language, status,
//      reason; OCR text and transcripts also as encrypted derivatives of the exact source part), cut into passages with
//      their exact page, time or row;
//    • each source has an evidence language and a scope chosen by a person (appended, never overwritten);
//    • a coverage record per index revision says, for every source in the case, read / partly read / inaccessible /
//      outside scope, with the reason and the parts not read;
//    • search is deterministic (folded text match, no model), inside ONE case, over the newest version of in-scope
//      sources only; before a negative result it states what could not be searched; a missing case is unavailable
//      with the words kept and never widens;
//    • replacing or adding a page is a new source version; only the findings, contradictions and chronology entries
//      that cite a passage no longer in the newest version are flagged for review, with the earlier passage kept;
//    • every unread part has a manual route: type what it says at its real page or time range — a draft that becomes
//      case text only when a person approves it (CaseStoreReading.swift, W1 2026-12-18);
//    • text is found by case, evidence, version, part occurrence and page (never by a part's bytes, which another part
//      may share); a partly read reading is partial in coverage and never current case text.
//

import Foundation
import CryptoKit
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

nonisolated enum CaseCoverageStatus: String, Sendable, Codable, Equatable { case read, partlyRead, inaccessible, outOfScope }

nonisolated struct CaseCoverageEntry: Sendable, Equatable, Identifiable {
    var id: UUID { evidenceID }
    let evidenceID: UUID
    let title: String
    let version: Int
    let status: CaseCoverageStatus
    /// The first reason a part was not (fully) read, or why it is outside scope.
    let reason: String?
    let partsRead: Int
    let partsTotal: Int
    /// The parts (pages, recordings) still to read — each with the manual route.
    let unreadParts: [Int]
    let language: String
    /// W1: parts with a transcription waiting for a person's approval (not case text yet).
    var awaitingReview: [Int] = []
}

nonisolated struct CaseCoverage: Sendable, Equatable {
    /// The index revision this coverage was recorded under (0: nothing recorded yet).
    let indexRevision: Int
    let entries: [CaseCoverageEntry]
    func count(_ s: CaseCoverageStatus) -> Int { entries.filter { $0.status == s }.count }
    /// Nothing partly read, inaccessible or outside scope.
    var isComplete: Bool { entries.allSatisfy { $0.status == .read } }
    var limits: [CaseCoverageEntry] { entries.filter { $0.status != .read } }
}

/// One passage found, with its exact place in the newest source version.
nonisolated struct CasePassageHit: Sendable, Equatable, Identifiable {
    let id: UUID
    let evidenceID: UUID
    let title: String
    let kind: EvidenceKind
    let version: Int
    /// The part's ordinal in the newest version (a scan's page number).
    let part: Int
    let partSHA: String
    let locator: CaseLocatorKind
    let start: Double
    let end: Double
    let text: String
    let language: String
    let method: String
}

nonisolated struct CaseSearchResult: Sendable, Equatable {
    enum Answer: Sendable, Equatable {
        case found(Int)
        /// Nothing found in what could be searched; `limits` were not (fully) searched — said BEFORE "not found".
        case noneWithinLimits
        /// Nothing found, and every source in the case was read.
        case confirmedNone
    }
    let words: String
    let hits: [CasePassageHit]
    let coverage: CaseCoverage
    var answer: Answer {
        if !hits.isEmpty { return .found(hits.count) }
        return coverage.isComplete ? .confirmedNone : .noneWithinLimits
    }
}

/// What a page change asks for: keep a part of the newest version, or add new received bytes in that place.
nonisolated enum CaseSourceChange: Sendable, Equatable {
    case keep(part: Int)
    case add(URL)
}

nonisolated struct CaseRevisionResult: Sendable, Equatable {
    let evidenceID: UUID
    let version: Int
    /// The review flags raised (one per citation whose passage is not in the new version).
    let flagged: [UUID]
}

nonisolated struct CaseReviewFlag: Sendable, Equatable, Identifiable {
    let id: UUID
    let ownerKind: String
    let ownerID: UUID
    let citationID: UUID
    let evidenceID: UUID
    let oldVersion: Int
    let newVersion: Int
    /// The cited passage as it was (kept).
    let oldText: String
    /// The newest version's text at the same place (nil: that part has not been read yet).
    let newText: String?
    let closed: Bool
}

// MARK: - Shared helpers for the work tables

extension CaseStore {

    func ledger(_ intended: String? = nil) throws -> CaseSQL {
        guard let db = database, state == .ready else { throw CaseUnavailable(reason: .keyMissing, intended: intended) }
        return db
    }

    /// Runs `body`, turning a thrown CaseUnavailable into the outcome (any other error: the store could not be read).
    func outcome<T: Sendable>(_ intended: String? = nil, _ body: () throws -> T) -> CaseOutcome<T> {
        do { return .available(try body()) } catch let u as CaseUnavailable {
            return .unavailable(CaseUnavailable(reason: u.reason, intended: u.intended ?? intended))
        } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: intended))
        }
    }

    func transaction(_ db: CaseSQL, _ body: () throws -> Void) throws {
        try db.exec("BEGIN IMMEDIATE;")
        do { try body(); try db.exec("COMMIT;") } catch { try? db.exec("ROLLBACK;"); throw error }
    }

    func isClosed(_ caseID: UUID) throws -> Bool {
        let row = try ledger().query("SELECT stage FROM case_stages WHERE case_id = ? ORDER BY seq DESC LIMIT 1;", [.text(caseID.uuidString)]).first
        return row?.s(0) == "closed"
    }

    func nextSeq(_ db: CaseSQL, _ table: String, _ column: String, _ key: String) throws -> Int {
        (try db.query("SELECT COALESCE(MAX(seq), 0) FROM \(table) WHERE \(column) = ?;", [.text(key)]).first?.i(0) ?? 0) + 1
    }

    /// The case an item belongs to (nil: the inbox) — unavailable when the item does not exist.
    func caseOf(evidence id: UUID) throws -> UUID? {
        guard let r = try ledger().query("SELECT case_id FROM evidence WHERE id = ?;", [.text(id.uuidString)]).first else {
            throw CaseUnavailable(reason: .recordMissing, intended: id.uuidString)
        }
        return r.s(0).flatMap(UUID.init(uuidString:))
    }

    /// The item's case, with the actor's permission for `op` checked (the inbox has no shared work).
    func requireEvidence(_ id: UUID, _ op: CaseAccessOperation, _ actor: CaseActor) throws -> (caseID: UUID, role: CaseAccessRole) {
        guard let caseID = try caseOf(evidence: id) else { throw CaseUnavailable(reason: .notPermitted, intended: id.uuidString) }
        let role = try require(op, actor, caseID, intended: id.uuidString)
        try requireOpenable(try ledger(), id, in: caseID, actor)
        return (caseID, role)
    }

    func log(_ db: CaseSQL, _ caseID: UUID, _ action: String, _ actor: CaseActor, _ role: CaseAccessRole, _ detail: String, _ date: Date) throws {
        try appendEvent(db, caseID, revision: try currentRevision(db, caseID), action: action, actor: actor, role: role, detail: detail, at: date)
    }

    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    static func likePattern(_ words: String) -> String {
        let escaped = fold(words).replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "%", with: "\\%").replacingOccurrences(of: "_", with: "\\_")
        return "%" + escaped + "%"
    }
}

// MARK: - S3

extension CaseStore {

    /// The newest version of an item and its parts (ordinal, part row id, SHA-256, object file).
    func newestParts(_ db: CaseSQL, _ evidenceID: UUID) throws -> (version: Int, parts: [(part: Int, rowID: UUID, sha: String, object: String)]) {
        let v = try db.query("SELECT COALESCE(MAX(version), 1) FROM source_versions WHERE evidence_id = ?;", [.text(evidenceID.uuidString)]).first?.i(0) ?? 1
        let rows = try db.query("SELECT part, id, sha256, object_file FROM source_versions WHERE evidence_id = ? AND version = ? ORDER BY part;",
                                [.text(evidenceID.uuidString), .int(Int64(v))])
        let parts = rows.compactMap { r -> (part: Int, rowID: UUID, sha: String, object: String)? in
            guard let id = r.s(1).flatMap(UUID.init(uuidString:)) else { return nil }
            return (r.i(0) ?? 0, id, r.s(2) ?? "", r.s(3) ?? "")
        }
        return (v, parts)
    }

    /// The latest value of a per-source setting ("language", "scope").
    func setting(_ db: CaseSQL, _ evidenceID: UUID, _ name: String) throws -> (value: String, reason: String)? {
        guard let r = try db.query("SELECT value, reason FROM evidence_settings WHERE evidence_id = ? AND setting = ? ORDER BY seq DESC LIMIT 1;",
                                   [.text(evidenceID.uuidString), .text(name)]).first else { return nil }
        return (r.s(0) ?? "", r.s(1) ?? "")
    }

    /// The evidence language of a source ("und": not chosen). BCP-47 ("de", "pt-BR", "hi"). Kept apart from the interface
    /// language and the report language.
    func evidenceLanguage(_ db: CaseSQL, _ evidenceID: UUID) throws -> String {
        try setting(db, evidenceID, "language")?.value ?? "und"
    }

    func setEvidenceLanguage(_ evidenceID: UUID, _ language: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        changeSetting(evidenceID, "language", language.trimmingCharacters(in: .whitespaces), reason: "", actor, date)
    }

    /// In or out of the case's scope (a reason is required to take something out).
    func setEvidenceScope(_ evidenceID: UUID, inScope: Bool, reason: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        if !inScope && reason.trimmingCharacters(in: .whitespaces).isEmpty {
            return .unavailable(CaseUnavailable(reason: .incomplete, intended: "reason"))
        }
        return changeSetting(evidenceID, "scope", inScope ? "in" : "out", reason: reason, actor, date)
    }

    private func changeSetting(_ evidenceID: UUID, _ name: String, _ value: String, reason: String, _ actor: CaseActor, _ date: Date) -> CaseOutcome<Void> {
        outcome(evidenceID.uuidString) {
            let (caseID, role) = try requireEvidence(evidenceID, .work, actor)
            let db = try ledger()
            try transaction(db) {
                let seq = try nextSeq(db, "evidence_settings", "evidence_id", evidenceID.uuidString)
                try db.exec("INSERT INTO evidence_settings (evidence_id, seq, setting, value, reason, actor, role, at) VALUES (?,?,?,?,?,?,?,?);",
                            [.text(evidenceID.uuidString), .int(Int64(seq)), .text(name), .text(value), .text(reason), .text(actor.name),
                             .text(role.rawValue), .real(date.timeIntervalSince1970)])
                try log(db, caseID, name == "scope" ? "scopeChanged" : "languageChosen", actor, role, "\(evidenceID.uuidString): \(value)", date)
                try recordCoverage(db, caseID, cause: name, at: date)
            }
        }
    }

    /// Read every part of the newest version that has no text yet in the source's evidence language (or whose last
    /// reading failed), on this device, with `reader`. Returns the source's coverage afterwards.
    /// A part is read again only when it has never been read, its language changed, or its last reading failed (then only
    /// its incomplete pages, when known); a partly read part waits for `retryIncompletePages`, and a part with a
    /// transcription waiting for a person is left alone.
    func readEvidence(_ evidenceID: UUID, with reader: any CaseTextReader, as actor: CaseActor, at date: Date = Date()) async -> CaseOutcome<CaseCoverageEntry> {
        await runReading(evidenceID, with: reader, retry: false, part: nil, as: actor, at: date)
    }

    /// W1: read again, on this device, the pages of the newest version that are not fully read (all of a part whose
    /// incomplete pages are not known) — of one part, or of every part. Earlier attempts stay; a page read from its
    /// picture is a new draft for a person, never a replacement of an approved transcription.
    func retryIncompletePages(_ evidenceID: UUID, part: Int? = nil, with reader: any CaseTextReader, as actor: CaseActor,
                              at date: Date = Date()) async -> CaseOutcome<CaseCoverageEntry> {
        await runReading(evidenceID, with: reader, retry: true, part: part, as: actor, at: date)
    }

    private func runReading(_ evidenceID: UUID, with reader: any CaseTextReader, retry: Bool, part only: Int?, as actor: CaseActor,
                            at date: Date) async -> CaseOutcome<CaseCoverageEntry> {
        typealias Part = (part: Int, rowID: UUID, sha: String, object: String)
        let prepared: (caseID: UUID, role: CaseAccessRole, kind: EvidenceKind, language: String, todo: [(Part, [Int]?)], version: Int)
        do {
            let (caseID, role) = try requireEvidence(evidenceID, .work, actor)
            let db = try ledger()
            let kind = EvidenceKind(rawValue: try db.query("SELECT kind FROM evidence WHERE id = ?;", [.text(evidenceID.uuidString)]).first?.s(0) ?? "") ?? .file
            let language = try evidenceLanguage(db, evidenceID)
            let newest = try newestParts(db, evidenceID)
            if let only, !newest.parts.contains(where: { $0.part == only }) { throw CaseUnavailable(reason: .recordMissing, intended: "part \(only)") }
            var todo: [(Part, [Int]?)] = []
            for p in newest.parts where only == nil || p.part == only {
                let t = try partText(db, caseID, evidenceID, p)
                let pages: [Int]? = t.incompletePages.isEmpty ? nil : t.incompletePages
                if retry {
                    if t.status != .read { todo.append((p, pages)) }
                } else if t.pendingDrafts == 0 {
                    if t.lastLanguage == nil || t.lastLanguage != language { todo.append((p, nil)) }
                    else if t.lastStatus == .notRead { todo.append((p, pages)) }
                }
            }
            prepared = (caseID, role, kind, language, todo, newest.version)
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: evidenceID.uuidString))
        }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("case-read-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temp) }
        for (p, pages) in prepared.todo {
            let results: [CaseReadResult]
            do {
                try decryptObject(p.object, to: temp)
                results = await reader.readings(temp, kind: prepared.kind, language: prepared.language, pages: pages)
            } catch { results = [.notRead("plainText", .failed)] }
            try? FileManager.default.removeItem(at: temp)
            for result in results {
                let stored: CaseOutcome<Void>
                if result.needsReview, !result.segments.isEmpty {
                    // The machine's reading is kept as an encrypted derivative of the part (as a reading that needs no
                    // approval is), so a picture read here keeps its OCR text even before a person checks it (D15).
                    _ = keepMachineText(result, evidenceID: evidenceID, part: p, actor: actor, at: date)
                    stored = storeMachineDraft(result, evidenceID: evidenceID, caseID: prepared.caseID, version: prepared.version, part: p,
                                               language: prepared.language, actor: actor, at: date)
                } else {
                    stored = storeText(result, evidenceID: evidenceID, caseID: prepared.caseID, version: prepared.version, part: p,
                                       language: prepared.language, actor: actor, at: date)
                    // A recognition unsure of some lines stays partial (never case text); a person may check it and approve it.
                    if stored.value != nil, result.method == "ocr", result.status == .partlyRead, !result.segments.isEmpty {
                        var copy = result
                        copy.needsReview = true
                        _ = storeMachineDraft(copy, evidenceID: evidenceID, caseID: prepared.caseID, version: prepared.version, part: p,
                                              language: prepared.language, actor: actor, at: date)
                    }
                }
                if let u = stored.unavailable { return .unavailable(u) }
            }
        }
        return outcome(evidenceID.uuidString) {
            let db = try ledger()
            try transaction(db) { try recordCoverage(db, prepared.caseID, cause: retry ? "retry" : "read", at: date) }
            guard let entry = try computeCoverage(db, prepared.caseID).first(where: { $0.evidenceID == evidenceID }) else {
                throw CaseUnavailable(reason: .recordMissing, intended: evidenceID.uuidString)
            }
            return entry
        }
    }

    /// A machine transcription that needs a person (a page read from its picture): kept in the review area as a draft at
    /// its original page, with the lines the reader was unsure of — never searched or cited until approved.
    private func storeMachineDraft(_ result: CaseReadResult, evidenceID: UUID, caseID: UUID, version: Int, part: (part: Int, rowID: UUID, sha: String, object: String),
                                   language: String, actor: CaseActor, at date: Date) -> CaseOutcome<Void> {
        outcome(evidenceID.uuidString) {
            let role = try require(.work, actor, caseID)
            let db = try ledger()
            let locator = result.segments.first?.locator ?? .page
            let starts = result.segments.map(\.start), ends = result.segments.map(\.end)
            let span = (starts.min() ?? 1, ends.max() ?? 1)
            let pages = result.pages ?? (locator == .page && result.partPages == 1 ? [1] : nil)
            try transaction(db) {
                try insertDraft(db, id: UUID(), caseID: caseID, evidenceID: evidenceID, version: version, part: part, parent: nil,
                                method: result.method == "speech" ? "speech" : "ocr", language: language, locator: locator, pages: pages,
                                partPages: result.partPages, span: span, segments: result.segments, uncertain: result.uncertain,
                                status: result.status == .read ? .read : .partlyRead, reason: result.reason, incomplete: false,
                                actor: actor, role: role, at: date)
            }
        }
    }

    /// OCR text and transcripts are also kept as encrypted derivatives of the exact source part (nil: not a machine
    /// reading, nothing read, or the derivative could not be kept).
    private func keepMachineText(_ result: CaseReadResult, evidenceID: UUID, part: (part: Int, rowID: UUID, sha: String, object: String),
                                 actor: CaseActor, at date: Date) -> UUID? {
        guard ["ocr", "speech"].contains(result.method), !result.segments.isEmpty else { return nil }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("case-derived-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: file) }
        let body = result.segments.map(\.text).joined(separator: "\n")
        guard (try? Data(body.utf8).write(to: file)) != nil else { return nil }
        return addDerivative(result.method == "ocr" ? "ocrText" : "transcript", from: file, of: evidenceID,
                             sourceVersionID: part.rowID, as: actor, at: date).value?.id
    }

    private func storeText(_ result: CaseReadResult, evidenceID: UUID, caseID: UUID, version: Int, part: (part: Int, rowID: UUID, sha: String, object: String),
                           language: String, actor: CaseActor, at date: Date) -> CaseOutcome<Void> {
        let derivativeID = keepMachineText(result, evidenceID: evidenceID, part: part, actor: actor, at: date)
        return outcome(evidenceID.uuidString) {
            let role = try require(.work, actor, caseID)
            let db = try ledger()
            try transaction(db) {
                let tv = UUID()
                try db.exec("""
                    INSERT INTO text_versions (id, evidence_id, case_id, version, part, part_sha, method, language, status, reason, derivative_id, actor, at,
                        pages_json, unread_pages_json, part_pages, incomplete, review, text_digest)
                    VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,0,NULL,?);
                    """, [.text(tv.uuidString), .text(evidenceID.uuidString), .text(caseID.uuidString), .int(Int64(version)), .int(Int64(part.part)),
                          .text(part.sha), .text(result.method), .text(language), .text(result.status.rawValue),
                          result.reason.map { .text($0.rawValue) } ?? .null, derivativeID.map { .text($0.uuidString) } ?? .null,
                          .text(actor.name), .real(date.timeIntervalSince1970),
                          result.pages.map { .text(Self.encode($0)) } ?? .null, .text(Self.encode(result.unreadPages)),
                          result.partPages.map { .int(Int64($0)) } ?? .null, .text(Self.textDigest(result.segments))])
                for (i, s) in result.segments.enumerated() {
                    try db.exec("""
                        INSERT INTO passages (id, text_version_id, evidence_id, case_id, part_sha, locator, start, end, ordinal, text, folded)
                        VALUES (?,?,?,?,?,?,?,?,?,?,?);
                        """, [.text(UUID().uuidString), .text(tv.uuidString), .text(evidenceID.uuidString), .text(caseID.uuidString),
                              .text(part.sha), .text(s.locator.rawValue), .real(s.start), .real(s.end), .int(Int64(i)), .text(s.text), .text(Self.fold(s.text))])
                }
                let detail = "\(result.method) part \(part.part): \(result.status.rawValue)" + (result.reason.map { " (\($0.rawValue))" } ?? "")
                try custody(db, evidenceID, caseID, action: "textRead", actor: actor.name, role: role.rawValue, detail: detail, at: date, tz: Self.zone())
            }
        }
    }

    /// Coverage now, computed from the case's sources (newest versions), their text and their scope.
    /// `hiding`: restricted items left out for the person asking (uppercased ids); the recorded coverage keeps every item.
    func computeCoverage(_ db: CaseSQL, _ caseID: UUID, hiding: Set<String> = []) throws -> [CaseCoverageEntry] {
        let items = try db.query("SELECT id, title FROM evidence WHERE case_id = ? ORDER BY created_at, id;", [.text(caseID.uuidString)])
        var out: [CaseCoverageEntry] = []
        for r in items {
            guard let id = r.s(0).flatMap(UUID.init(uuidString:)), !hiding.contains(id.uuidString.uppercased()) else { continue }
            let newest = try newestParts(db, id)
            let language = try evidenceLanguage(db, id)
            if let scope = try setting(db, id, "scope"), scope.value == "out" {
                out.append(CaseCoverageEntry(evidenceID: id, title: r.s(1) ?? "", version: newest.version, status: .outOfScope, reason: scope.reason,
                                             partsRead: 0, partsTotal: newest.parts.count, unreadParts: [], language: language))
                continue
            }
            var read = 0, partly = 0
            var unread: [Int] = [], awaiting: [Int] = []
            var reason: String?
            for p in newest.parts {
                // By case, evidence, the part's own occurrence and page — never by bytes another part may share.
                let t = try partText(db, caseID, id, p)
                if t.pendingDrafts > 0 { awaiting.append(p.part) }
                switch t.status {
                case .read: read += 1
                case .partlyRead: partly += 1; unread.append(p.part); reason = reason ?? t.reason
                case .notRead: unread.append(p.part); reason = reason ?? (t.reason ?? CaseReadReason.notYetRead.rawValue)
                }
            }
            let status: CaseCoverageStatus
            if read == newest.parts.count { status = .read } else if read + partly == 0 { status = .inaccessible } else { status = .partlyRead }
            out.append(CaseCoverageEntry(evidenceID: id, title: r.s(1) ?? "", version: newest.version, status: status, reason: status == .read ? nil : reason,
                                         partsRead: read, partsTotal: newest.parts.count, unreadParts: unread, language: language, awaitingReview: awaiting))
        }
        return out
    }

    /// Append the case's coverage as a new index revision (every source with its status, at this moment).
    func recordCoverage(_ db: CaseSQL, _ caseID: UUID, cause: String, at date: Date) throws {
        let rev = (try db.query("SELECT COALESCE(MAX(index_revision), 0) FROM coverage_index WHERE case_id = ?;", [.text(caseID.uuidString)]).first?.i(0) ?? 0) + 1
        try db.exec("INSERT INTO coverage_index (case_id, index_revision, cause, at) VALUES (?,?,?,?);",
                    [.text(caseID.uuidString), .int(Int64(rev)), .text(cause), .real(date.timeIntervalSince1970)])
        for e in try computeCoverage(db, caseID) {
            try db.exec("""
                INSERT INTO coverage_records (case_id, index_revision, evidence_id, version, status, reason, parts_read, parts_total, at)
                VALUES (?,?,?,?,?,?,?,?,?);
                """, [.text(caseID.uuidString), .int(Int64(rev)), .text(e.evidenceID.uuidString), .int(Int64(e.version)), .text(e.status.rawValue),
                      e.reason.map { .text($0) } ?? .null, .int(Int64(e.partsRead)), .int(Int64(e.partsTotal)), .real(date.timeIntervalSince1970)])
        }
    }

    func coverage(of caseID: UUID, as actor: CaseActor) -> CaseOutcome<CaseCoverage> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID, intended: caseID.uuidString)
            let db = try ledger()
            let rev = try db.query("SELECT COALESCE(MAX(index_revision), 0) FROM coverage_index WHERE case_id = ?;", [.text(caseID.uuidString)]).first?.i(0) ?? 0
            return CaseCoverage(indexRevision: rev, entries: try computeCoverage(db, caseID, hiding: try hiddenEvidence(db, caseID, from: actor)))
        }
    }

    /// The coverage recorded under one index revision (status per source as it was then).
    func recordedCoverage(of caseID: UUID, revision: Int, as actor: CaseActor) -> CaseOutcome<[CaseCoverageStatus]> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            let db = try ledger()
            let hidden = try hiddenEvidence(db, caseID, from: actor)
            return try db.query("SELECT evidence_id, status FROM coverage_records WHERE case_id = ? AND index_revision = ? ORDER BY evidence_id;",
                                [.text(caseID.uuidString), .int(Int64(revision))])
                .filter { !hidden.contains(($0.s(0) ?? "").uppercased()) }.compactMap { $0.s(1).flatMap(CaseCoverageStatus.init(rawValue:)) }
        }
    }

    /// The current passages of in-scope sources of ONE case (newest versions only): fully read or approved text that still
    /// speaks for its page. A partly read reading is shown in coverage as partial — never here; a draft never is.
    /// `hiding`: restricted items the person asking may not open (uppercased ids) — never searched for them.
    func currentPassages(_ db: CaseSQL, _ caseID: UUID, matching words: String?, hiding: Set<String> = []) throws -> [CasePassageHit] {
        let items = try db.query("SELECT id, title, kind FROM evidence WHERE case_id = ? ORDER BY created_at, id;", [.text(caseID.uuidString)])
        var out: [CasePassageHit] = []
        for r in items {
            guard let id = r.s(0).flatMap(UUID.init(uuidString:)), !hiding.contains(id.uuidString.uppercased()) else { continue }
            if try setting(db, id, "scope")?.value == "out" { continue }
            let newest = try newestParts(db, id)
            for p in newest.parts {
                let t = try partText(db, caseID, id, p)
                for q in try partPassages(db, t, matching: words) {
                    out.append(CasePassageHit(id: q.id, evidenceID: id, title: r.s(1) ?? "", kind: EvidenceKind(rawValue: r.s(2) ?? "") ?? .file,
                                              version: newest.version, part: p.part, partSHA: p.sha, locator: q.locator, start: q.start, end: q.end,
                                              text: q.text, language: q.row.language, method: q.row.method))
                }
            }
        }
        return out
    }

    /// Deterministic search inside one case. A missing or forbidden case is unavailable with the words kept.
    func findPassages(_ words: String, in caseID: UUID, as actor: CaseActor) -> CaseOutcome<CaseSearchResult> {
        outcome(words) {
            _ = try require(.read, actor, caseID, intended: words)
            let db = try ledger()
            let trimmed = words.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: words) }
            let rev = try db.query("SELECT COALESCE(MAX(index_revision), 0) FROM coverage_index WHERE case_id = ?;", [.text(caseID.uuidString)]).first?.i(0) ?? 0
            // A restricted item the person may not open is neither searched nor listed among the limits.
            let hidden = try hiddenEvidence(db, caseID, from: actor)
            let coverage = CaseCoverage(indexRevision: rev, entries: try computeCoverage(db, caseID, hiding: hidden))
            return CaseSearchResult(words: trimmed, hits: try currentPassages(db, caseID, matching: trimmed, hiding: hidden), coverage: coverage)
        }
    }

    /// inv.ask — keep a search as a scoped answer or a documented no-result record in the case log: the words, what was
    /// found (passage ids), or "none within limits" with the sources not (fully) searched, or "confirmed none", and the
    /// coverage index revision it ran against. Appended; the person decides to record it.
    func recordSearch(_ result: CaseSearchResult, in caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        outcome(result.words) {
            let role = try require(.read, actor, caseID, intended: result.words)
            let db = try ledger()
            let answer: String
            switch result.answer {
            case .found(let n): answer = "found \(n): " + result.hits.map { $0.id.uuidString }.joined(separator: ",")
            case .noneWithinLimits: answer = "none within limits; not (fully) searched: " + result.coverage.limits.map { "\($0.evidenceID.uuidString) \($0.status.rawValue)" }.joined(separator: ",")
            case .confirmedNone: answer = "confirmed none"
            }
            try transaction(db) {
                try log(db, caseID, "searchRecorded", actor, role, "“\(result.words)” — \(answer) — coverage record \(result.coverage.indexRevision)", date)
            }
        }
    }

    /// One passage (any version — an earlier one stays readable for comparison), checked against the case.
    func passage(_ id: UUID, as actor: CaseActor) -> CaseOutcome<(text: String, evidenceID: UUID, partSHA: String, locator: CaseLocatorKind, start: Double, end: Double)> {
        outcome(id.uuidString) {
            let db = try ledger()
            guard let r = try db.query("SELECT case_id, evidence_id, part_sha, locator, start, end, text FROM passages WHERE id = ?;", [.text(id.uuidString)]).first,
                  let caseID = r.s(0).flatMap(UUID.init(uuidString:)), let ev = r.s(1).flatMap(UUID.init(uuidString:)) else {
                throw CaseUnavailable(reason: .recordMissing, intended: id.uuidString)
            }
            _ = try require(.read, actor, caseID, intended: id.uuidString)
            try requireOpenable(db, ev, in: caseID, actor)
            return (r.s(6) ?? "", ev, r.s(2) ?? "", CaseLocatorKind(rawValue: r.s(3) ?? "") ?? .page, r.d(4) ?? 0, r.d(5) ?? 0)
        }
    }

    // MARK: Source versions (replace or add a page)

    /// A new source version: the parts kept from the newest version and new received bytes (hashed before encryption,
    /// encrypted, kept). Only work that cites a passage whose part is not in the new version is flagged for review.
    func reviseSource(_ evidenceID: UUID, _ changes: [CaseSourceChange], reason: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseRevisionResult> {
        var written: [URL] = []
        let result: CaseOutcome<CaseRevisionResult> = outcome(evidenceID.uuidString) {
            guard !reason.trimmingCharacters(in: .whitespaces).isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "reason") }
            let (caseID, role) = try requireEvidence(evidenceID, .work, actor)
            let db = try ledger()
            let old = try newestParts(db, evidenceID)
            let version = old.version + 1
            var rows: [(part: Int, sha: String, size: Int64, object: String)] = []
            for (i, c) in changes.enumerated() {
                switch c {
                case .keep(let n):
                    guard let p = old.parts.first(where: { $0.part == n }) else { throw CaseUnavailable(reason: .recordMissing, intended: "part \(n)") }
                    let size = try db.query("SELECT byte_size FROM source_versions WHERE id = ?;", [.text(p.rowID.uuidString)]).first?.i(0) ?? 0
                    rows.append((i + 1, p.sha, Int64(size), p.object))
                case .add(let url):
                    let digest = try Self.digest(of: url)
                    let name = "\(evidenceID.uuidString.lowercased())-v\(version)-\(i + 1).kenc"
                    written.append(try encryptedObject(from: url, name: name))
                    rows.append((i + 1, digest.sha, digest.size, name))
                }
            }
            guard !rows.isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "parts") }
            // A part is known by its stored object (a kept part keeps it), never by bytes another part may share.
            let keptObjects = Set(rows.map(\.object))
            var flagged: [UUID] = []
            try transaction(db) {
                for r in rows {
                    try db.exec("INSERT INTO source_versions (id, evidence_id, version, part, object_file, sha256, byte_size, created_at) VALUES (?,?,?,?,?,?,?,?);",
                                [.text(UUID().uuidString), .text(evidenceID.uuidString), .int(Int64(version)), .int(Int64(r.part)), .text(r.object),
                                 .text(r.sha), .int(r.size), .real(date.timeIntervalSince1970)])
                }
                try db.exec("UPDATE evidence SET page_count = ? WHERE id = ? AND page_count IS NOT NULL;", [.int(Int64(rows.count)), .text(evidenceID.uuidString)])
                let detail = "version \(version) from version \(old.version): \(rows.count) part(s); \(reason)"
                try custody(db, evidenceID, caseID, action: "revised", actor: actor.name, role: role.rawValue, detail: detail, at: date, tz: Self.zone())
                try log(db, caseID, "sourceRevised", actor, role, "\(evidenceID.uuidString) v\(version)", date)
                // Dependent work: citations whose passage's part is no longer in the newest version, not flagged yet.
                let cites = try db.query("""
                    SELECT c.id, c.owner_kind, c.owner_id, c.part_sha, c.quote, c.version,
                           (SELECT s.object_file FROM source_versions s WHERE s.evidence_id = c.evidence_id AND s.version = c.version AND s.part = c.part)
                    FROM citations c
                    WHERE c.evidence_id = ? AND NOT EXISTS (SELECT 1 FROM review_flags f WHERE f.citation_id = c.id
                        AND NOT EXISTS (SELECT 1 FROM review_flag_closures k WHERE k.flag_id = f.id))
                      AND (c.owner_kind <> 'finding' OR c.owner_revision = (SELECT MAX(r.revision) FROM finding_revisions r WHERE r.finding_id = c.owner_id))
                      AND (c.owner_kind <> 'jobRecord' OR c.owner_revision = (SELECT MAX(j.revision) FROM job_record_revisions j WHERE j.record_id = c.owner_id));
                    """, [.text(evidenceID.uuidString)])
                // Only a passage that was in the version just replaced and is not in the new one makes its work depend on the change.
                let previous = Set(old.parts.map(\.object))
                for c in cites where previous.contains(c.s(6) ?? "") && !keptObjects.contains(c.s(6) ?? "") {
                    let flag = UUID()
                    try db.exec("""
                        INSERT INTO review_flags (id, case_id, owner_kind, owner_id, citation_id, evidence_id, old_version, new_version, old_text, raised_at)
                        VALUES (?,?,?,?,?,?,?,?,?,?);
                        """, [.text(flag.uuidString), .text(caseID.uuidString), .text(c.s(1) ?? ""), .text(c.s(2) ?? ""), .text(c.s(0) ?? ""),
                              .text(evidenceID.uuidString), .int(Int64(c.i(5) ?? old.version)), .int(Int64(version)), .text(c.s(4) ?? ""),
                              .real(date.timeIntervalSince1970)])
                    flagged.append(flag)
                }
                try recordCoverage(db, caseID, cause: "sourceRevised", at: date)
            }
            return CaseRevisionResult(evidenceID: evidenceID, version: version, flagged: flagged)
        }
        if result.value == nil { for u in written { try? FileManager.default.removeItem(at: u) } }
        return result
    }

    nonisolated static func digest(of url: URL) throws -> (sha: String, size: Int64) {
        let data = try Data(contentsOf: url)
        return (SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(), Int64(data.count))
    }

    /// Open review flags of a case (or all, with `includeClosed`), each with both versions' text.
    func reviewFlags(in caseID: UUID, includeClosed: Bool = false, as actor: CaseActor) -> CaseOutcome<[CaseReviewFlag]> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            let db = try ledger()
            let hidden = try hiddenEvidence(db, caseID, from: actor)
            let rows = try db.query("""
                SELECT f.id, f.owner_kind, f.owner_id, f.citation_id, f.evidence_id, f.old_version, f.new_version, f.old_text,
                       (SELECT COUNT(*) FROM review_flag_closures k WHERE k.flag_id = f.id), c.part
                FROM review_flags f JOIN citations c ON c.id = f.citation_id WHERE f.case_id = ? ORDER BY f.raised_at, f.id;
                """, [.text(caseID.uuidString)])
            var out: [CaseReviewFlag] = []
            for r in rows {
                let closed = (r.i(8) ?? 0) > 0
                if closed && !includeClosed { continue }
                guard let id = r.s(0).flatMap(UUID.init(uuidString:)), let owner = r.s(2).flatMap(UUID.init(uuidString:)),
                      let cite = r.s(3).flatMap(UUID.init(uuidString:)), let ev = r.s(4).flatMap(UUID.init(uuidString:)),
                      !hidden.contains(ev.uuidString.uppercased()) else { continue }
                out.append(CaseReviewFlag(id: id, ownerKind: r.s(1) ?? "", ownerID: owner, citationID: cite, evidenceID: ev,
                                          oldVersion: r.i(5) ?? 0, newVersion: r.i(6) ?? 0, oldText: r.s(7) ?? "",
                                          newText: try newText(db, caseID, ev, part: r.i(9) ?? 0), closed: closed))
            }
            return out
        }
    }

    /// The newest version's current text at a part's place (nil: no current text there yet).
    private func newText(_ db: CaseSQL, _ caseID: UUID, _ evidenceID: UUID, part: Int) throws -> String? {
        let newest = try newestParts(db, evidenceID)
        guard let p = newest.parts.first(where: { $0.part == part }) else { return nil }
        let passages = try partPassages(db, try partText(db, caseID, evidenceID, p), matching: nil)
        return passages.isEmpty ? nil : passages.map(\.text).joined(separator: "\n")
    }

    /// A person reviews a flag: the work still holds, or it was changed (a revised finding, a new contradiction record).
    func closeReviewFlag(_ flagID: UUID, outcome result: String, note: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        outcome(flagID.uuidString) {
            let db = try ledger()
            guard let r = try db.query("SELECT case_id FROM review_flags WHERE id = ?;", [.text(flagID.uuidString)]).first,
                  let caseID = r.s(0).flatMap(UUID.init(uuidString:)) else { throw CaseUnavailable(reason: .recordMissing, intended: flagID.uuidString) }
            let role = try require(.work, actor, caseID)
            guard ["stillHolds", "changed"].contains(result), !note.trimmingCharacters(in: .whitespaces).isEmpty else {
                throw CaseUnavailable(reason: .incomplete, intended: "note")
            }
            try transaction(db) {
                try db.exec("INSERT INTO review_flag_closures (flag_id, outcome, note, actor, role, at) VALUES (?,?,?,?,?,?);",
                            [.text(flagID.uuidString), .text(result), .text(note), .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970)])
                try log(db, caseID, "reviewed", actor, role, "\(flagID.uuidString): \(result)", date)
            }
        }
    }
}
