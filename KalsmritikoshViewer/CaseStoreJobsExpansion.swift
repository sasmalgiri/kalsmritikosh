//
//  CaseStoreJobsExpansion.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 Appendix A (phase "expansion") — the rules of the expansion jobs that need the
//  case's other records, the notes worked out on the device for a record (and written into an output), and the checks an
//  output makes before it leaves the case. The field-level rules are shared with the Mac (SyncCore CaseJobExpansion).
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

extension CaseStore {

    /// The newest revision of each linked record of a field (as a person with work rights sees it).
    func linked(_ db: CaseSQL, _ v: [String: String], _ field: String) throws -> [CaseJobRecord] {
        try CaseJobRules.ids(v[field]).compactMap(UUID.init(uuidString:)).compactMap { try jobRecordRow(db, $0, revision: nil, restrictedVisible: true) }
    }

    /// Rules across records for the expansion jobs.
    func expansionCrossRecordProblems(_ db: CaseSQL, _ d: CaseJobDefinition, _ v: [String: String], _ caseID: UUID,
                                      revising: UUID?) throws -> [CaseJobProblem] {
        var out: [CaseJobProblem] = []
        // An effectiveness review is independent of the action's owner and made after the action's due date.
        if d.field("reviewedBy") != nil, d.field("actionReviewed") != nil {
            for a in try linked(db, v, "actionReviewed") {
                if let who = v["reviewedBy"], !who.isEmpty, who == a.fields["owner"] { out.append(CaseJobProblem("reviewedBy", "review.notIndependent")) }
                if let day = v["reviewDay"], let due = a.fields["dueDay"], CaseJobRules.isDay(day), day < due {
                    out.append(CaseJobProblem("reviewDay", "review.beforeDueDate"))
                }
            }
        }
        switch d.id {
        case "law.document-coding":
            // A family is coded together: a member coded differently from its parent says why.
            let split = try linked(db, v, "familyOf").contains { $0.fields["responsiveness"] != v["responsiveness"] }
            if split && CaseProfessionRules.blank(v, "reasons") { out.append(CaseJobProblem("familyOf", "law.familySplitNeedsReason")) }
        case "hr.root-cause":
            // Contributing factors are examined only where a breach is supported.
            let supported = ["substantiated", "partlySubstantiated"]
            if try linked(db, v, "breach").contains(where: { !supported.contains($0.fields["outcome"] ?? "") }) {
                out.append(CaseJobProblem("breach", "hr.breachNotSupported"))
            }
        default: break
        }
        return out
    }

    /// The version of an evidence item current at a moment (the newest source version made by then).
    func evidenceVersion(_ db: CaseSQL, _ id: String, at date: Date? = nil) throws -> Int {
        var sql = "SELECT MAX(version) FROM source_versions WHERE evidence_id = ?"
        var binds: [CaseSQL.Value] = [.text(id)]
        if let date { sql += " AND created_at <= ?"; binds.append(.real(date.timeIntervalSince1970)) }
        return try db.query(sql + ";", binds).first?.i(0) ?? 0
    }

    /// Checks an output makes when an expansion record leaves the case.
    func expansionReportProblems(_ db: CaseSQL, _ r: CaseJobRecord, _ caseID: UUID) throws -> [String] {
        switch r.jobID {
        case "law.exhibit-binder":
            // Each reference is checked against its intended version: an exhibit changed since the index was made stops it.
            for e in CaseJobRules.ids(r.fields["exhibits"]) {
                let now = try evidenceVersion(db, e), then = try evidenceVersion(db, e, at: r.at)
                if now != then { return ["law.exhibitChangedSinceIndexed"] }
            }
            return []
        default: return []
        }
    }

    /// Notes worked out on the device for an expansion record (shown on the record, written into an output).
    func expansionExtraLines(_ db: CaseSQL, _ r: CaseJobRecord, _ caseID: UUID, _ lang: String) throws -> [CaseReportLine] {
        var out: [CaseReportLine] = []
        if let d = r.definition, d.field("reviewedBy") != nil {
            for a in try linked(db, r.fields, "actionReviewed") {
                let line = ViewerText.format("report.review.of", "Reviews: %1$@ — owner %2$@, due %3$@", language: lang,
                                             a.title, a.fields["owner"] ?? "", a.fields["dueDay"] ?? "")
                out.append(.init(style: .body, text: line))
            }
        }
        switch r.jobID {
        case "inv.source-reliability":
            // The Admiralty code (source letter, information number) — "B2".
            if let g = SourceReliabilityGrade(rawValue: r.fields["reliability"] ?? ""), let c = InformationCredibilityGrade(rawValue: r.fields["credibility"] ?? "") {
                out.append(.init(style: .body, text: ViewerText.format("report.inv.admiralty", "Grading: %1$@", language: lang, g.letter + String(c.number))))
            }
        case "law.damages":
            // What remains after the offsets, at the currency's precision.
            if let a = CaseJobRules.money(r.fields["amount"] ?? "") {
                let o = CaseJobRules.money(r.fields["offsets"] ?? "").flatMap { $0.currency == a.currency ? $0.value : nil } ?? 0
                let net = a.currency + " " + FAMoney.format(a.value - o, currency: a.currency)
                out.append(.init(style: .body, text: ViewerText.format("report.law.net", "After offsets: %1$@", language: lang, net)))
            }
        case "law.exhibit-binder":
            // The index: identifier, exhibit and the version it refers to.
            let numbers = CaseExpansionRules.lines(r.fields["exhibitNumbers"])
            for (n, e) in zip(numbers, CaseJobRules.ids(r.fields["exhibits"])) {
                let title = try db.query("SELECT title FROM evidence WHERE id = ?;", [.text(e)]).first?.s(0) ?? e
                let line = ViewerText.format("report.law.exhibit", "%1$@ — %2$@ (version %3$@)", language: lang, n, title, String(try evidenceVersion(db, e, at: r.at)))
                out.append(.init(style: .body, text: line))
            }
        default: break
        }
        return out
    }
}
