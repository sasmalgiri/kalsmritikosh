//
//  CompanionDisclosureLog.swift
//  Kalsmritikosh
//
//  iOS completion 2026-12-13, C03 §3–§4 — the case's disclosure history: what left the case, to whom, why and in what
//  state. One stable issue id per case package. `prepared` is recorded BEFORE the package is made available (it is staged
//  privately and its manifest and signature are verified first); then `exported` (the package is in the chosen folder —
//  that proves export only) or `failed`; `sent` and `received` only when a person records them. A crash or a failed
//  case-log write is reconciled from a small journal beside the ledger, once (UNIQUE(issue_id, state) in v236), so an
//  interrupted issue never becomes two issues and never silently disappears: until its final row exists it shows as
//  "Exported, record pending" (the package is there) or "Not confirmed" (it cannot be checked).
//
//  Never stored: a passphrase, a key or any document text. The recipient is shown only to someone who may export from
//  the case (CaseAccessPolicy .export); everyone who may read the case sees that a disclosure happened.
//

import Foundation
import CryptoKit
import os

/// The states of one issued case package. Prepared → exported or failed; exported → sent → received.
nonisolated enum CompanionDisclosureState: String, Sendable, Codable, CaseIterable, Comparable {
    case prepared, exported, failed, sent, received

    private var order: Int { switch self { case .prepared: 0; case .failed: 1; case .exported: 2; case .sent: 3; case .received: 4 } }
    static func < (a: Self, b: Self) -> Bool { a.order < b.order }
}

/// What the case log keeps about one issue (the fields of its `prepared` row; the later rows copy them).
nonisolated struct CompanionDisclosureIssue: Sendable, Equatable {
    let issueID: UUID
    let caseID: UUID
    let review: CompanionDisclosureReview
    let packageName: String
    let manifestSHA256: String
    let actor: String
    static let packageFormat = "kalsnapshot.casePackage.v\(CompanionPackage.format)"
}

/// One issue as the case history shows it.
nonisolated struct CompanionDisclosureRecord: Sendable, Equatable, Identifiable {
    struct Step: Sendable, Equatable { let state: CompanionDisclosureState; let at: Date; let actor: String; let outcome: String }
    let issueID: UUID
    let caseID: UUID
    let packageName: String
    let packageFormat: String
    let approvalRevision: String
    let manifestSHA256: String
    let includesOriginals: Bool
    let items: [CompanionDisclosureReview.Item]
    let omissions: [CompanionDisclosureReview.Omission]
    /// nil when the person looking may not export from the case (the recipient is restricted).
    let recipient: String?
    let purpose: String
    let steps: [Step]
    var id: UUID { issueID }
    var state: CompanionDisclosureState { steps.map(\.state).max() ?? .prepared }
}

/// How an issue reads to the person (C03 §4: prepared, exported, sent and received are told apart).
nonisolated enum CompanionDisclosureStatus: Sendable, Equatable {
    case prepared            // recorded, not yet known to be available (an interrupted issue that cannot be checked)
    case exportedRecordPending
    case exported
    case failed(String)
    case sent
    case received

    var text: String {
        switch self {
        case .prepared: return CaseContextText.text("companion.disclosure.status.prepared", "Prepared — not confirmed as exported")
        case .exportedRecordPending: return CaseContextText.text("companion.disclosure.status.pending", "Exported, record pending")
        case .exported: return CaseContextText.text("companion.disclosure.status.exported", "Exported (not recorded as sent)")
        case .failed(let why): return String(format: CaseContextText.text("companion.disclosure.status.failed", "Not exported: %@"), why)
        case .sent: return CaseContextText.text("companion.disclosure.status.sent", "Sent")
        case .received: return CaseContextText.text("companion.disclosure.status.received", "Received by the recipient")
        }
    }
}

/// A test-only boundary for the failure paths C03 §5 names (never set by the app; a task-local, so no launch argument can
/// reach it).
nonisolated struct CompanionDisclosureFaults: Sendable {
    enum Point: Sendable, Equatable { case encryption, packageWrite, preparedRecord, crashBeforePublish, publish, finalRecord, crashAfterPublish }
    let points: Set<Point>
    init(_ points: Point...) { self.points = Set(points) }
    @TaskLocal static var current: CompanionDisclosureFaults?
    static func hit(_ p: Point) -> Bool { current?.points.contains(p) == true }
}

/// The error a simulated crash throws: the export stops where it is, leaving what a real crash would leave.
nonisolated struct CompanionDisclosureSimulatedCrash: Error, Equatable {}

/// The journal entry kept beside the ledger while an issue is in flight (deleted once its final row is written).
nonisolated struct CompanionDisclosureJournal: Codable, Sendable, Equatable {
    let issueID: UUID
    let caseID: UUID
    let staged: String
    let destination: String
    let manifestSHA256: String
    let actor: String
    let parentBookmark: Data?

    static func folder(besideLedgerAt ledgerURL: URL) -> URL {
        ledgerURL.deletingLastPathComponent().appendingPathComponent(".companion-disclosures", isDirectory: true)
    }
    static func url(_ issueID: UUID, besideLedgerAt ledgerURL: URL) -> URL {
        folder(besideLedgerAt: ledgerURL).appendingPathComponent("\(issueID.uuidString.lowercased()).json")
    }
    func write(besideLedgerAt ledgerURL: URL) throws {
        try FileManager.default.createDirectory(at: Self.folder(besideLedgerAt: ledgerURL), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: Self.url(issueID, besideLedgerAt: ledgerURL), options: .atomic)
    }
    static func all(besideLedgerAt ledgerURL: URL) -> [CompanionDisclosureJournal] {
        let dir = folder(besideLedgerAt: ledgerURL)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasSuffix(".json") }.compactMap { name in
            do { return try JSONDecoder().decode(Self.self, from: Data(contentsOf: dir.appendingPathComponent(name))) } catch {
                KalsmritikoshLog.storage.error("Disclosure journal unreadable: \(error.localizedDescription, privacy: .private)")
                return nil
            }
        }
    }
    static func remove(_ issueID: UUID, besideLedgerAt ledgerURL: URL) {
        do { try FileManager.default.removeItem(at: url(issueID, besideLedgerAt: ledgerURL)) } catch {
            KalsmritikoshLog.storage.notice("Disclosure journal not removed: \(error.localizedDescription, privacy: .private)")
        }
    }
}

/// The case log's disclosure rows (v236). Every public entry point checks CaseAccessPolicy itself.
nonisolated struct CompanionDisclosureLog: Sendable {
    let database: Database

    static func sha(_ s: String) -> String { SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }

    private static func json<T: Encodable>(_ v: T) -> String {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        return (try? e.encode(v)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }

    /// Record `prepared` for an issue (before the package is made available). Throws when the case log cannot be written —
    /// the caller then makes nothing available.
    func recordPrepared(_ issue: CompanionDisclosureIssue, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: issue.caseID, actor: nil, .export)
        if CompanionDisclosureFaults.hit(.preparedRecord) { throw CompanionDisclosureError.caseLogUnavailable }
        let r = issue.review
        let binds: [SQLValue] = [
            .uuid(UUID()), .uuid(issue.issueID), .uuid(issue.caseID), .text(CompanionDisclosureState.prepared.rawValue),
            .text(CompanionDisclosureIssue.packageFormat), .text(r.revision), .text(issue.manifestSHA256), .text(issue.packageName),
            .integer(r.includeOriginals ? 1 : 0), .text(Self.json(r.items)), .text(Self.json(r.omissions)),
            .text(r.recipient), .text(Self.sha(r.recipient)), .text(r.purpose), .text(Self.sha(r.purpose)),
            .text("staged privately; manifest and signature verified"), .text(issue.actor), .date(date),
        ]
        try await database.exec("""
            INSERT INTO case_disclosure_events (id, issue_id, case_id, state, package_format, approval_revision, manifest_sha256, package_name,
                includes_originals, items_json, omissions_json, recipient, recipient_sha256, purpose, purpose_sha256, outcome, actor, occurred_at)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
            """, binds)
    }

    /// Record the next state of an issue, copying its fixed fields from the `prepared` row. Idempotent: a state already
    /// recorded is not written again (returns false). Throws when the order is wrong (the v236 triggers) or the log fails.
    @discardableResult
    func record(_ state: CompanionDisclosureState, issueID: UUID, caseID: UUID, actor: String, outcome: String, at date: Date = Date()) async throws -> Bool {
        guard state != .prepared else { return false }
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: nil, .export)
        if state == .exported || state == .failed, CompanionDisclosureFaults.hit(.finalRecord) { throw CompanionDisclosureError.caseLogUnavailable }
        let name = "disc_\(UUID().uuidString.prefix(8))"
        return try await database.withSavepoint(name) { db in
            let id = issueID.uuidString
            if try !db.query("SELECT 1 FROM case_disclosure_events WHERE issue_id = ? AND state = ? LIMIT 1;", [.text(id), .text(state.rawValue)]).isEmpty {
                return false
            }
            if state == .exported || state == .failed,
               try !db.query("SELECT 1 FROM case_disclosure_events WHERE issue_id = ? AND state IN ('exported','failed') LIMIT 1;", [.text(id)]).isEmpty {
                return false   // the other final state is already recorded; a reconciliation never adds a second one
            }
            try db.exec("""
                INSERT INTO case_disclosure_events (id, issue_id, case_id, state, package_format, approval_revision, manifest_sha256, package_name,
                    includes_originals, items_json, omissions_json, recipient, recipient_sha256, purpose, purpose_sha256, outcome, actor, occurred_at)
                SELECT ?, issue_id, case_id, ?, package_format, approval_revision, manifest_sha256, package_name, includes_originals, items_json,
                    omissions_json, recipient, recipient_sha256, purpose, purpose_sha256, ?, ?, ?
                FROM case_disclosure_events WHERE issue_id = ? AND upper(case_id) = upper(?) AND state = 'prepared';
                """, [.uuid(UUID()), .text(state.rawValue), .text(outcome), .text(actor), .date(date), .text(id), .text(caseID.uuidString)])
            return true
        }
    }

    /// The case's disclosure history, newest first. Readers of the case see every issue; the recipient only when they
    /// may export from the case.
    func history(caseID: UUID) async throws -> [CompanionDisclosureRecord] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        var mayExport = true
        do { try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: nil, .export) } catch {
            KalsmritikoshLog.app.notice("Disclosure history: recipient withheld (no export permission)")
            mayExport = false
        }
        let rows = try await database.query("""
            SELECT issue_id, state, package_format, approval_revision, manifest_sha256, package_name, includes_originals, items_json,
                   omissions_json, recipient, purpose, outcome, actor, occurred_at
            FROM case_disclosure_events WHERE upper(case_id) = upper(?) ORDER BY occurred_at, state;
            """, [.text(caseID.uuidString)])
        var order: [UUID] = []
        var byIssue: [UUID: CompanionDisclosureRecord] = [:]
        let decoder = JSONDecoder()
        for r in rows {
            guard let issue = r.uuid(0), let state = r.string(1).flatMap(CompanionDisclosureState.init(rawValue:)), let at = r.date(13) else { continue }
            let step = CompanionDisclosureRecord.Step(state: state, at: at, actor: r.string(12) ?? "", outcome: r.string(11) ?? "")
            if let existing = byIssue[issue] {
                byIssue[issue] = existing.adding(step)
                continue
            }
            order.append(issue)
            let items = (try? decoder.decode([CompanionDisclosureReview.Item].self, from: Data((r.string(7) ?? "[]").utf8))) ?? []
            let omissions = (try? decoder.decode([CompanionDisclosureReview.Omission].self, from: Data((r.string(8) ?? "[]").utf8))) ?? []
            byIssue[issue] = CompanionDisclosureRecord(
                issueID: issue, caseID: caseID, packageName: r.string(5) ?? "", packageFormat: r.string(2) ?? "",
                approvalRevision: r.string(3) ?? "", manifestSHA256: r.string(4) ?? "", includesOriginals: (r.int(6) ?? 0) != 0,
                items: items, omissions: omissions, recipient: mayExport ? (r.string(9) ?? "") : nil, purpose: r.string(10) ?? "", steps: [step])
        }
        return order.reversed().compactMap { byIssue[$0] }
    }

    /// The status a person sees for an issue: `prepared` alone reads "Exported, record pending" when its journal shows the
    /// package is in the folder with the recorded manifest digest.
    static func status(of record: CompanionDisclosureRecord, journals: [CompanionDisclosureJournal]) -> CompanionDisclosureStatus {
        switch record.state {
        case .received: return .received
        case .sent: return .sent
        case .exported: return .exported
        case .failed: return .failed(record.steps.first { $0.state == .failed }?.outcome ?? "")
        case .prepared:
            guard let j = journals.first(where: { $0.issueID == record.issueID }) else { return .prepared }
            return CompanionDisclosureReconciler.publishedPackage(j) ? .exportedRecordPending : .prepared
        }
    }
}

private extension CompanionDisclosureRecord {
    func adding(_ step: Step) -> CompanionDisclosureRecord {
        CompanionDisclosureRecord(issueID: issueID, caseID: caseID, packageName: packageName, packageFormat: packageFormat,
                                  approvalRevision: approvalRevision, manifestSHA256: manifestSHA256, includesOriginals: includesOriginals,
                                  items: items, omissions: omissions, recipient: recipient, purpose: purpose, steps: steps + [step])
    }
}

/// C03 §4 — finish issues a crash or a failed case-log write left without a final row, once each.
nonisolated enum CompanionDisclosureReconciler {
    /// Whether the journal's destination holds the package whose manifest digest the issue recorded.
    static func publishedPackage(_ j: CompanionDisclosureJournal) -> Bool {
        withParentAccess(j) {
            let manifest = URL(fileURLWithPath: j.destination).appendingPathComponent(BackupService.manifestName)
            guard let data = try? Data(contentsOf: manifest) else { return false }
            return CompanionDisclosureLog.sha(data) == j.manifestSHA256
        }
    }

    static func withParentAccess<T>(_ j: CompanionDisclosureJournal, _ body: () -> T) -> T {
        var stale = false
        #if os(macOS)
        let parent = j.parentBookmark.flatMap { try? URL(resolvingBookmarkData: $0, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) }
        #else
        let parent: URL? = nil
        #endif
        let scoped = parent?.startAccessingSecurityScopedResource() ?? false
        defer { if scoped { parent?.stopAccessingSecurityScopedResource() } }
        return body()
    }

    /// Reconcile every journalled issue: a package in its folder with the recorded digest → `exported`; a staged copy that
    /// never became available → removed and `failed`; neither (the folder cannot be checked) → left pending. The journal
    /// entry goes only after the final row is written. Returns how many issues were finished.
    @discardableResult
    static func reconcile(log: CompanionDisclosureLog, ledgerURL: URL) async -> Int {
        var finished = 0
        for j in CompanionDisclosureJournal.all(besideLedgerAt: ledgerURL) {
            let state: CompanionDisclosureState?
            let outcome: String
            if publishedPackage(j) {
                state = .exported; outcome = "found in the chosen folder after an interruption; record completed"
            } else if withParentAccess(j, { FileManager.default.fileExists(atPath: j.staged) }) {
                withParentAccess(j) {
                    do { try FileManager.default.removeItem(atPath: j.staged) } catch {
                        KalsmritikoshLog.storage.error("Disclosure: staged package not removed: \(error.localizedDescription, privacy: .private)")
                    }
                }
                state = .failed; outcome = "interrupted before it was made available; the staged copy was removed"
            } else if !withParentAccess(j, { FileManager.default.fileExists(atPath: j.destination) }),
                      withParentAccess(j, { FileManager.default.isWritableFile(atPath: URL(fileURLWithPath: j.destination).deletingLastPathComponent().path) }) {
                state = .failed; outcome = "interrupted before it was made available; nothing is in the chosen folder"
            } else {
                state = nil; outcome = ""
            }
            guard let state else { continue }
            do {
                let hasPrepared = try await !log.database.query(
                    "SELECT 1 FROM case_disclosure_events WHERE issue_id = ? AND state = 'prepared' LIMIT 1;", [.uuid(j.issueID)]).isEmpty
                if hasPrepared {
                    try await log.record(state, issueID: j.issueID, caseID: j.caseID, actor: j.actor, outcome: outcome)
                }
                CompanionDisclosureJournal.remove(j.issueID, besideLedgerAt: ledgerURL)
                finished += 1
            } catch {
                KalsmritikoshLog.storage.error("Disclosure reconcile: \(error.localizedDescription, privacy: .private)")
            }
        }
        return finished
    }
}

nonisolated extension CompanionDisclosureLog {
    static func sha(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
}
