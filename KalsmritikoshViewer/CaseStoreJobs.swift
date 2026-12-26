//
//  CaseStoreJobs.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S5, §8 and Appendix A — the professions' pilot jobs in the standalone case
//  store. A job record carries the stable field values of one job (CaseJobCatalog, shared with the Mac), checked by the
//  shared rules (CaseJobRules, CaseProfessionRules) and here against the case (members, its own evidence and records).
//    • saved and revised by someone with work rights in an open case; every revision kept; a revision answers the
//      record's open review flags;
//    • a reviewer accepts or returns the newest revision (never the author alone while another reviewer exists); a
//      record whose source changed cannot be accepted until it is looked at again;
//    • restricted records and fields are shown only to people with work or review rights and never go into an output;
//    • a lookup keeps its scoped answer or its no-result record (what was searched, what was not, what stays unanswered);
//    • an interrupted entry is kept as a draft per case and job;
//    • records still open (a date not resolved, a claim not verified, a reminder not done) are listed on closing.
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

nonisolated enum CaseJobRecordStatus: String, Sendable, Equatable { case draft, needsReview, accepted, returned }

nonisolated struct CaseJobRecord: Sendable, Equatable, Identifiable {
    let id: UUID
    let caseID: UUID
    let jobID: String
    let revision: Int
    let fields: [String: String]
    let restricted: Bool
    let author: String
    let role: String
    let at: Date
    let timeZone: String
    let status: CaseJobRecordStatus
    let citations: [CaseCitation]
    let decisions: [CaseFindingDecision]
    var definition: CaseJobDefinition? { CaseJobCatalog.definition(jobID) }
    var title: String { fields[definition?.titleField ?? ""] ?? "" }
    var accepted: CaseFindingDecision? { decisions.last { $0.revision == revision && $0.decision == "accepted" } }
}

extension CaseStore {

    // MARK: Checks

    func caseCountry(_ db: CaseSQL, _ caseID: UUID) throws -> String {
        try db.query("SELECT country FROM case_revisions WHERE case_id = ? ORDER BY revision DESC LIMIT 1;", [.text(caseID.uuidString)]).first?.s(0)
            ?? CaseCountry.unspecified
    }

    /// The shared field rules, then what only the case can answer: members, the case's own evidence and records.
    func jobProblems(_ db: CaseSQL, _ d: CaseJobDefinition, _ values: [String: String], _ caseID: UUID, revising: UUID? = nil) throws -> [CaseJobProblem] {
        var out = CaseJobRules.check(d, values, country: try caseCountry(db, caseID))
        let names = Set(try members(db, caseID).map(\.name))
        for f in d.fields {
            let v = (values[f.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !v.isEmpty else { continue }
            switch f.type {
            case .member: if !names.contains(v) { out.append(CaseJobProblem(f.id, "member")) }
            case .evidence:
                for id in CaseJobRules.ids(v) where (try? caseOf(evidence: UUID(uuidString: id) ?? UUID())) != caseID {
                    out.append(CaseJobProblem(f.id, "notInCase")); break
                }
            case .records:
                for id in CaseJobRules.ids(v) {
                    let job = try db.query("SELECT job_id FROM job_records WHERE id = ? AND case_id = ?;", [.text(id), .text(caseID.uuidString)]).first?.s(0)
                    if job == nil || !(f.recordsOf.isEmpty || f.recordsOf.contains(job ?? "")) { out.append(CaseJobProblem(f.id, "notInCase")); break }
                }
            default: break
            }
        }
        return out + (try crossRecordProblems(db, d, values, caseID, revising: revising))
    }

    /// Field-level problems for a screen (nothing is saved).
    func jobProblems(_ jobID: String, _ values: [String: String], in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseJobProblem]> {
        outcome(jobID) {
            _ = try require(.read, actor, caseID)
            guard let d = CaseJobCatalog.definition(jobID) else { throw CaseUnavailable(reason: .recordMissing, intended: jobID) }
            return try jobProblems(try ledger(), d, values, caseID)
        }
    }

    // MARK: Save, revise, decide

    /// Save a new record (`revising` nil) or a new revision of one. Refused with the first field problem as
    /// `incomplete` ("field:rule"), for someone without work rights, in a closed case, or for another case's record.
    func saveJobRecord(_ jobID: String, fields: [String: String], citing: [CaseCitationInput] = [], restricted: Bool = false,
                       revising: UUID? = nil, in caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseJobRecord> {
        let saved: CaseOutcome<UUID> = outcome(jobID) {
            let role = try require(.work, actor, caseID, intended: jobID)
            guard let d = CaseJobCatalog.definition(jobID), !d.fields.isEmpty else { throw CaseUnavailable(reason: .recordMissing, intended: jobID) }
            let db = try ledger()
            let clean = fields.mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.value.isEmpty }
            if let p = try jobProblems(db, d, clean, caseID, revising: revising).first { throw CaseUnavailable(reason: .incomplete, intended: p.field + ":" + p.rule) }
            if d.citations == .required, citing.isEmpty { throw CaseUnavailable(reason: .incomplete, intended: "passages:required") }
            // Two records that may be one person or entity are shown side by side: a passage for each.
            if CaseExpansionRules.needsBothRecords(jobID, clean), !(citing.contains { $0.stance == .accountA } && citing.contains { $0.stance == .accountB }) {
                throw CaseUnavailable(reason: .incomplete, intended: "passages:bothRecords")
            }
            // Health papers and sensitive family papers stay restricted whatever was chosen on the form.
            let restricted = restricted || CaseExpansionRules.alwaysRestricted(jobID, clean)
            let id = revising ?? UUID()
            var next = 1
            if let r = revising {
                guard let row = try db.query("SELECT case_id, job_id FROM job_records WHERE id = ?;", [.text(r.uuidString)]).first,
                      row.s(0) == caseID.uuidString, row.s(1) == jobID else { throw CaseUnavailable(reason: .recordMissing, intended: r.uuidString) }
                next = (try db.query("SELECT MAX(revision) FROM job_record_revisions WHERE record_id = ?;", [.text(r.uuidString)]).first?.i(0) ?? 0) + 1
            }
            try transaction(db) {
                if revising == nil {
                    try db.exec("INSERT INTO job_records (id, case_id, job_id, actor, at) VALUES (?,?,?,?,?);",
                                [.text(id.uuidString), .text(caseID.uuidString), .text(jobID), .text(actor.name), .real(date.timeIntervalSince1970)])
                }
                try db.exec("INSERT INTO job_record_revisions (record_id, revision, fields_json, restricted, actor, role, at, tz) VALUES (?,?,?,?,?,?,?,?);",
                            [.text(id.uuidString), .int(Int64(next)), .text(Self.encode(clean)), .int(restricted ? 1 : 0), .text(actor.name),
                             .text(role.rawValue), .real(date.timeIntervalSince1970), .text(Self.zone())])
                try insertCitations(db, caseID, owner: "jobRecord", id, revision: next, citing, date)
                if next > 1 { try closeFlags(db, owner: "jobRecord", id, note: "revised as revision \(next)", actor, role, date) }
                try db.exec("DELETE FROM case_workspace WHERE case_id = ? AND k = ?;", [.text(caseID.uuidString), .text(Self.draftKey(jobID, revising))])
                try log(db, caseID, next == 1 ? "jobRecordAdded" : "jobRecordRevised", actor, role, "\(jobID) \(id.uuidString) r\(next)", date)
            }
            return id
        }
        guard case .available(let id) = saved else { return .unavailable(saved.unavailable ?? CaseUnavailable(reason: .storeUnreadable, intended: nil)) }
        return jobRecord(id, as: actor)
    }

    /// A reviewer accepts or returns the newest revision (a note is required to return). The author accepts their own
    /// record only when nobody else in the case may review (recorded as a solo review); a record whose source changed, or
    /// that needs passages and has none, is not accepted.
    func decideJobRecord(_ id: UUID, accept: Bool, note: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseJobRecord> {
        let done: CaseOutcome<Void> = outcome(id.uuidString) {
            let db = try ledger()
            guard let head = try db.query("SELECT case_id, job_id FROM job_records WHERE id = ?;", [.text(id.uuidString)]).first,
                  let caseID = head.s(0).flatMap(UUID.init(uuidString:)) else { throw CaseUnavailable(reason: .recordMissing, intended: id.uuidString) }
            let role = try require(.review, actor, caseID, intended: id.uuidString)
            guard let rev = try db.query("SELECT revision, actor FROM job_record_revisions WHERE record_id = ? ORDER BY revision DESC LIMIT 1;",
                                         [.text(id.uuidString)]).first else { throw CaseUnavailable(reason: .recordMissing, intended: id.uuidString) }
            let revision = rev.i(0) ?? 1
            var solo = false
            if accept {
                guard try openFlagCount(db, owner: "jobRecord", id) == 0 else { throw CaseUnavailable(reason: .incomplete, intended: "review the changed source first") }
                if let rec = try jobRecordRow(db, id, revision: nil, restrictedVisible: true), !(try repliesAffecting(db, rec)).isEmpty {
                    throw CaseUnavailable(reason: .incomplete, intended: "jrn.replyAffects")
                }
                if CaseJobCatalog.definition(head.s(1) ?? "")?.citations == .required,
                   try citations(db, owner: "jobRecord", id, revision: revision).isEmpty { throw CaseUnavailable(reason: .incomplete, intended: "passages:required") }
                if rev.s(1) == actor.name {
                    let others = try members(db, caseID).filter { $0.name != actor.name && $0.role.operations.contains(.review) }
                    guard others.isEmpty else { throw CaseUnavailable(reason: .notPermitted, intended: "another reviewer") }
                    solo = true
                }
            } else if note.trimmingCharacters(in: .whitespaces).isEmpty {
                throw CaseUnavailable(reason: .incomplete, intended: "note")
            }
            try transaction(db) {
                try db.exec("INSERT INTO job_record_decisions (id, record_id, revision, decision, solo, note, actor, role, at) VALUES (?,?,?,?,?,?,?,?,?);",
                            [.text(UUID().uuidString), .text(id.uuidString), .int(Int64(revision)), .text(accept ? "accepted" : "returned"), .int(solo ? 1 : 0),
                             .text(note), .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970)])
                try log(db, caseID, accept ? "jobRecordAccepted" : "jobRecordReturned", actor, role, "\(head.s(1) ?? "") \(id.uuidString) r\(revision)", date)
            }
        }
        if let u = done.unavailable { return .unavailable(u) }
        return jobRecord(id, as: actor)
    }

    // MARK: Read

    /// May this person see restricted records and fields? (work or review rights)
    func seesRestricted(_ actor: CaseActor, _ caseID: UUID) throws -> Bool {
        guard let r = try role(of: actor, in: caseID) else { return false }
        return !r.operations.isDisjoint(with: [.work, .review])
    }

    func jobRecordRow(_ db: CaseSQL, _ id: UUID, revision: Int?, restrictedVisible: Bool) throws -> CaseJobRecord? {
        guard let head = try db.query("SELECT case_id, job_id FROM job_records WHERE id = ?;", [.text(id.uuidString)]).first,
              let caseID = head.s(0).flatMap(UUID.init(uuidString:)) else { return nil }
        var sql = "SELECT revision, fields_json, restricted, actor, role, at, tz FROM job_record_revisions WHERE record_id = ?"
        var binds: [CaseSQL.Value] = [.text(id.uuidString)]
        if let revision { sql += " AND revision = ?"; binds.append(.int(Int64(revision))) }
        guard let r = try db.query(sql + " ORDER BY revision DESC LIMIT 1;", binds).first else { return nil }
        let restricted = (r.i(2) ?? 0) != 0
        if restricted && !restrictedVisible { return nil }
        var fields = (try? JSONDecoder().decode([String: String].self, from: Data((r.s(1) ?? "{}").utf8))) ?? [:]
        let jobID = head.s(1) ?? ""
        if !restrictedVisible, let d = CaseJobCatalog.definition(jobID) {
            for f in d.fields where f.restricted { fields[f.id] = nil }
        }
        let rev = r.i(0) ?? 1
        let decisions = try db.query("SELECT revision, decision, solo, note, actor, at FROM job_record_decisions WHERE record_id = ? ORDER BY at, rowid;",
                                     [.text(id.uuidString)]).map {
            CaseFindingDecision(revision: $0.i(0) ?? 0, decision: $0.s(1) ?? "", solo: ($0.i(2) ?? 0) != 0, note: $0.s(3) ?? "", actor: $0.s(4) ?? "", at: $0.date(5) ?? Date())
        }
        let mine = decisions.filter { $0.revision == rev }
        let status: CaseJobRecordStatus
        if revision == nil, try openFlagCount(db, owner: "jobRecord", id) > 0 { status = .needsReview }
        else if mine.last?.decision == "accepted" { status = .accepted }
        else if mine.last?.decision == "returned" { status = .returned }
        else { status = .draft }
        return CaseJobRecord(id: id, caseID: caseID, jobID: jobID, revision: rev, fields: fields, restricted: restricted, author: r.s(3) ?? "",
                             role: r.s(4) ?? "", at: r.date(5) ?? Date(), timeZone: r.s(6) ?? "", status: status,
                             citations: try citations(db, owner: "jobRecord", id, revision: rev), decisions: decisions)
    }

    func jobRecordRows(_ db: CaseSQL, _ caseID: UUID, jobID: String?, restrictedVisible: Bool) throws -> [CaseJobRecord] {
        var sql = "SELECT id FROM job_records WHERE case_id = ?"
        var binds: [CaseSQL.Value] = [.text(caseID.uuidString)]
        if let jobID { sql += " AND job_id = ?"; binds.append(.text(jobID)) }
        let ids = try db.query(sql + " ORDER BY at, rowid;", binds).compactMap { $0.s(0).flatMap(UUID.init(uuidString:)) }
        return try ids.compactMap { try jobRecordRow(db, $0, revision: nil, restrictedVisible: restrictedVisible) }
    }

    /// A job's records (or every job's), newest revision each, as this person may see them.
    func jobRecords(_ jobID: String? = nil, in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseJobRecord]> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            let db = try ledger()
            let hidden = try hiddenEvidence(db, caseID, from: actor)
            return try jobRecordRows(db, caseID, jobID: jobID, restrictedVisible: try seesRestricted(actor, caseID)).map { $0.hiding(hidden) }
        }
    }

    /// One record at its newest revision, or at an earlier one exactly as it was (reopened from a receipt or the log).
    func jobRecord(_ id: UUID, revision: Int? = nil, as actor: CaseActor) -> CaseOutcome<CaseJobRecord> {
        outcome(id.uuidString) {
            let db = try ledger()
            guard let caseID = try db.query("SELECT case_id FROM job_records WHERE id = ?;", [.text(id.uuidString)]).first?.s(0).flatMap(UUID.init(uuidString:)) else {
                throw CaseUnavailable(reason: .recordMissing, intended: id.uuidString)
            }
            _ = try require(.read, actor, caseID, intended: id.uuidString)
            guard let r = try jobRecordRow(db, id, revision: revision, restrictedVisible: try seesRestricted(actor, caseID)) else {
                throw CaseUnavailable(reason: .notPermitted, intended: id.uuidString)
            }
            return r.hiding(try hiddenEvidence(db, caseID, from: actor))
        }
    }

    /// The number of revisions a record has (each one readable with `jobRecord(_:revision:)`).
    func jobRecordRevisionCount(_ id: UUID, as actor: CaseActor) -> CaseOutcome<Int> {
        outcome(id.uuidString) {
            let db = try ledger()
            guard let caseID = try db.query("SELECT case_id FROM job_records WHERE id = ?;", [.text(id.uuidString)]).first?.s(0).flatMap(UUID.init(uuidString:)) else {
                throw CaseUnavailable(reason: .recordMissing, intended: id.uuidString)
            }
            _ = try require(.read, actor, caseID)
            return try db.query("SELECT COUNT(*) FROM job_record_revisions WHERE record_id = ?;", [.text(id.uuidString)]).first?.i(0) ?? 0
        }
    }

    // MARK: Drafts (interrupted entry)

    nonisolated static func draftKey(_ jobID: String, _ record: UUID?) -> String { "draft." + jobID + "." + (record?.uuidString ?? "new") }

    func saveJobDraft(_ jobID: String, record: UUID?, fields: [String: String], in caseID: UUID, as actor: CaseActor) -> CaseOutcome<Void> {
        setWorkspaceValue(Self.encode(fields), for: Self.draftKey(jobID, record), in: caseID, as: actor)
    }

    func jobDraft(_ jobID: String, record: UUID?, in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[String: String]?> {
        switch workspaceValue(Self.draftKey(jobID, record), in: caseID, as: actor) {
        case .available(let v): return .available(v.flatMap { try? JSONDecoder().decode([String: String].self, from: Data($0.utf8)) })
        case .unavailable(let u): return .unavailable(u)
        }
    }

    // MARK: Lookups

    /// `<persona>.ask` — keep the search as the job's record: the question, the words, the answer (found / none within
    /// limits / confirmed none), what was not (fully) searched, the coverage record it ran against, what stays unanswered,
    /// and the passages found (each an exact citation). Also logged like inv.ask.
    func recordJobSearch(_ jobID: String, question: String, result: CaseSearchResult, unanswered: String = "", in caseID: UUID,
                         as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseJobRecord> {
        let answer: String
        switch result.answer {
        case .found: answer = "found"
        case .noneWithinLimits: answer = "noneWithinLimits"
        case .confirmedNone: answer = "confirmedNone"
        }
        let limits = result.coverage.limits.map { "\($0.title) — \($0.status.rawValue)" + ($0.reason.map { ": " + $0 } ?? "") }.joined(separator: "\n")
        let fields = ["question": question, "words": result.words, "answer": answer, "notSearched": limits,
                      "coverageRevision": String(result.coverage.indexRevision), "unanswered": unanswered]
        let cites = result.hits.prefix(50).map { CaseCitationInput(passageID: $0.id, stance: .supports) }
        let saved = saveJobRecord(jobID, fields: fields, citing: Array(cites), in: caseID, as: actor, at: date)
        if saved.value != nil { _ = recordSearch(result, in: caseID, as: actor, at: date) }
        return saved
    }

    // MARK: Closing with the profession's closure record

    /// The closure record (what was delivered, what stays open, what would reopen it), then the case is closed with the
    /// reason, recipient and reopening conditions; open records of every job are listed as unresolved.
    func closeWithJobRecord(_ jobID: String, fields: [String: String], reason: String, recipient: String, reopenConditions: String,
                            alsoUnresolved: [String] = [], in caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseStageRecord> {
        let allowed: CaseOutcome<CaseAccessRole> = outcome(caseID.uuidString) { try require(.administer, actor, caseID) }
        if let u = allowed.unavailable { return .unavailable(u) }
        guard !reason.trimmingCharacters(in: .whitespaces).isEmpty else { return .unavailable(CaseUnavailable(reason: .incomplete, intended: "reason")) }
        let saved = saveJobRecord(jobID, fields: fields, in: caseID, as: actor, at: date)
        if let u = saved.unavailable { return .unavailable(u) }
        return closeCase(caseID, reason: reason, recipient: recipient, reopenConditions: reopenConditions, alsoUnresolved: alsoUnresolved, as: actor, at: date)
    }

    /// Records still open, worded for the closure list ("law.deadlines: Order of 3 March — open").
    func openJobItems(_ db: CaseSQL, _ caseID: UUID) throws -> [String] {
        try jobRecordRows(db, caseID, jobID: nil, restrictedVisible: true).compactMap { r in
            guard let d = r.definition else { return nil }
            if r.status == .needsReview { return "\(d.id): \(r.title) — needs review" }
            if !(try repliesAffecting(db, r)).isEmpty { return "\(d.id): \(r.title) — affected by a reply" }
            if CaseJobRules.isOpen(d, r.fields) {
                let state = d.openWhen.flatMap { $0.holds(r.fields) ? (r.fields[$0.field] ?? "") : nil } ?? "open"
                return "\(d.id): \(r.title) — \(state)"
            }
            // Registers and outputs wait for a reviewer; a lookup, an intake and a closure record do not.
            guard [.register, .report].contains(d.kind), r.status != .accepted else { return nil }
            return "\(d.id): \(r.title) — waiting for review"
        }
    }

    // MARK: Rules across records

    /// Rules that need the case's other records (a production checks the privilege log; …).
    func crossRecordProblems(_ db: CaseSQL, _ d: CaseJobDefinition, _ v: [String: String], _ caseID: UUID, revising: UUID? = nil) throws -> [CaseJobProblem] {
        switch d.id {
        case "fa.tracing-schedule":
            // The shared settlement rule's schedule reading over the whole schedule with this row in its place.
            let me = revising ?? UUID()
            let lines = try tracingLines(db, caseID, replacing: me, with: v)
            if let p = CaseSettlementRule.scheduleProblems(lines)[me] { return [CaseJobProblem("reversalOf", "fa.reversal." + p.rawValue)] }
            return []
        case "siu.referral-report":
            // A similar name stays a tentative identity until a reviewer has decided the two people are the same.
            guard v["identityStatus"] == "confirmed" else { return [] }
            let decided = try db.query("SELECT COUNT(*) FROM identity_decisions WHERE case_id = ? AND decision = 'same';", [.text(caseID.uuidString)]).first?.i(0) ?? 0
            // …or a reviewer accepted an identity match (siu.identity) at its newest revision, not since reversed.
            let matched = try jobRecordRows(db, caseID, jobID: "siu.identity", restrictedVisible: true).contains {
                $0.status == .accepted && $0.fields["decision"] == IdentityDecisionKind.mergeConfirmed.rawValue
            }
            return decided == 0 && !matched ? [CaseJobProblem("identityStatus", "siu.identityNotDecided")] : []
        case "res.bibliography":
            // Every quotation audited in the extract cites an item whose archival reference is in the bibliography.
            let entries = Set(CaseJobRules.ids(v["entries"]))
            for q in CaseJobRules.ids(v["quotations"]).compactMap(UUID.init(uuidString:)) {
                guard let t = try jobRecordRow(db, q, revision: nil, restrictedVisible: true) else { continue }
                if Set(CaseJobRules.ids(t.fields["reference"])).isDisjoint(with: entries) { return [CaseJobProblem("quotations", "res.quotationWithoutReference")] }
            }
            return []
        case "fa.discrepancies":
            // A duplicate invoice is not a duplicate payment: that needs two debits in the schedule, neither reversed in full.
            guard v["exception"] == "duplicatePayment" else { return [] }
            let lines = try tracingLines(db, caseID, replacing: nil, with: nil)
            let debits = CaseJobRules.ids(v["rows"]).compactMap(UUID.init(uuidString:)).filter { id in
                guard let l = lines.first(where: { $0.id == id }), let val = l.value, val < 0 else { return false }
                return CaseSettlementRule.scheduleOutstanding(id, lines) != 0
            }
            return debits.count < 2 ? [CaseJobProblem("rows", "fa.duplicatePaymentNeedsTwoDebits")] : []
        case "law.production":
            let log = try jobRecordRows(db, caseID, jobID: "law.privilege", restrictedVisible: true)
            for item in CaseJobRules.ids(v["items"]) {
                for p in log where p.fields["item"] == item {
                    if p.fields["disposition"] == PrivilegeDisposition.withheldInFull.rawValue { return [CaseJobProblem("items", "production.withheldItem")] }
                    if p.status != .accepted { return [CaseJobProblem("items", "production.privilegePending")] }
                }
            }
            return []
        default:
            return try expansionCrossRecordProblems(db, d, v, caseID, revising: revising)
        }
    }

    // MARK: Tracing schedule arithmetic (exact, local; the shared settlement rule — CaseSettlementRule.schedule*)

    /// The schedule's rows in schedule order (day, then entry), optionally with one row's values in place of its saved ones.
    func tracingRows(_ db: CaseSQL, _ caseID: UUID, replacing id: UUID?, with v: [String: String]?) throws -> [(id: UUID, fields: [String: String])] {
        var rows = try jobRecordRows(db, caseID, jobID: "fa.tracing-schedule", restrictedVisible: true).map { ($0.id, $0.fields) }
        if let id, let v {
            if let i = rows.firstIndex(where: { $0.0 == id }) { rows[i] = (id, v) } else { rows.append((id, v)) }
        }
        let indexed = rows.enumerated().map { ($0.offset, $0.element) }
        return indexed.sorted { a, b in
            let da = a.1.1["day"] ?? "", db = b.1.1["day"] ?? ""
            return da == db ? a.0 < b.0 : da < db
        }.map { (id: $0.1.0, fields: $0.1.1) }
    }

    func tracingLines(_ db: CaseSQL, _ caseID: UUID, replacing id: UUID?, with v: [String: String]?) throws -> [FAReversalLine] {
        try tracingRows(db, caseID, replacing: id, with: v).map { r in
            let signed = CaseProfessionRules.signedAmount(r.fields)
            let rev = CaseJobRules.ids(r.fields["reversalOf"]).first.flatMap(UUID.init(uuidString:))
            return FAReversalLine(id: r.id, value: signed?.value, currency: signed?.currency ?? "", reversalOf: rev, pairedWith: nil,
                                  treatment: r.fields["treatment"], account: r.fields["account"] ?? "")
        }
    }

    /// A row's as-of balance (its account's stated opening balance plus every movement up to and including it, in the
    /// same currency) and, for a movement others reverse, what remains not reversed. nil parts when not computable.
    func tracingFigures(_ db: CaseSQL, _ caseID: UUID, row: UUID) throws -> (balance: (Decimal, String)?, outstanding: (Decimal, String)?, reversed: Bool) {
        let rows = try tracingRows(db, caseID, replacing: nil, with: nil)
        let lines = try tracingLines(db, caseID, replacing: nil, with: nil)
        guard let me = rows.first(where: { $0.id == row }), let mine = CaseProfessionRules.signedAmount(me.fields) else { return (nil, nil, false) }
        let account = me.fields["account"] ?? ""
        let same = rows.filter { ($0.fields["account"] ?? "") == account }
        var balance: (Decimal, String)?
        if let opening = same.compactMap({ CaseJobRules.money($0.fields["openingBalance"] ?? "") }).first, opening.currency == mine.currency {
            var total = opening.value
            for r in same {
                if let m = CaseProfessionRules.signedAmount(r.fields), m.currency == mine.currency { total += m.value }
                if r.id == row { break }
            }
            balance = (total, mine.currency)
        }
        let reversed = lines.contains { $0.reversalOf == row }
        let left = reversed ? CaseSettlementRule.scheduleOutstanding(row, lines).map { ($0, mine.currency) } : nil
        return (balance, left, reversed)
    }
}
