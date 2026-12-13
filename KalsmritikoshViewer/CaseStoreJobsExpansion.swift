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
        return out
    }

    /// Checks an output makes when an expansion record leaves the case.
    func expansionReportProblems(_ db: CaseSQL, _ r: CaseJobRecord, _ caseID: UUID) throws -> [String] {
        switch r.jobID {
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
        default: break
        }
        return out
    }
}
