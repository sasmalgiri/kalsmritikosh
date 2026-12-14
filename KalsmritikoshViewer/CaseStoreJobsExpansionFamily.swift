//
//  CaseStoreJobsExpansionFamily.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 Appendix A (phase "expansion") — the genealogist's and the individual's further
//  jobs: the rules that need the case's other records, the notes worked out on the device for a record (shown on it and
//  written into an output), and the checks an output makes before it leaves the case. The field-level rules are shared
//  with the Mac (SyncCore CaseJobExpansionGenealogist / CaseJobExpansionIndividual).
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

extension CaseStore {

    /// The fields of a job's other records (newest revision each; the one being revised left out).
    func otherFields(_ db: CaseSQL, _ caseID: UUID, _ jobID: String, besides id: UUID?) throws -> [[String: String]] {
        try jobRecordRows(db, caseID, jobID: jobID, restrictedVisible: true).filter { $0.id != id }.map(\.fields)
    }

    static func sameText(_ a: String?, _ b: String?) -> Bool {
        (a ?? "").trimmingCharacters(in: .whitespaces).lowercased() == (b ?? "").trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// The genealogist's and the individual's rules across records.
    func familyCrossRecordProblems(_ db: CaseSQL, _ d: CaseJobDefinition, _ v: [String: String], _ caseID: UUID,
                                   revising: UUID?) throws -> [CaseJobProblem] {
        switch d.id {
        case "gen.ancestor-profile":
            // A profile never joins two people kept distinct; a reviewed profile rests only on reviewed matches.
            let matches = try linked(db, v, "matches")
            if matches.contains(where: { $0.fields["decision"] != "samePerson" }) { return [CaseJobProblem("matches", "gen.matchKeptDistinct")] }
            let unreviewed = matches.contains { $0.status != .accepted }
            return v["profileStatus"] == "reviewedProfile" && unreviewed ? [CaseJobProblem("matches", "gen.matchNotReviewed")] : []
        case "gen.family-lines":
            return CaseExpansionRules.lifeEventProblem(v, try otherFields(db, caseID, d.id, besides: revising)).map { [$0] } ?? []
        case "gen.to-do-review":
            guard v["answerStatus"] == "answered" else { return [] }
            let open = try linked(db, v, "openConflicts").contains { ($0.fields["resolution"] ?? "").isEmpty }
            return open ? [CaseJobProblem("openConflicts", "gen.answerWithOpenConflict")] : []
        default: return []
        }
    }

    /// Notes worked out on the device for a genealogist's or an individual's record.
    func familyExtraLines(_ db: CaseSQL, _ r: CaseJobRecord, _ caseID: UUID, _ lang: String) throws -> [CaseReportLine] {
        let v = r.fields
        switch r.jobID {
        case "gen.ancestor-profile":
            var out: [CaseReportLine] = []
            if let who = v["traditionToldBy"], !(v["familyTradition"] ?? "").isEmpty {
                out.append(.init(style: .body, text: ViewerText.format("report.gen.tradition", "Family tradition, attributed to %1$@ — not proven by a record",
                                                                     language: lang, who)))
            }
            for m in try linked(db, v, "matches") {
                let decision = ProfessionalJobWords.choice(m.fields["decision"] ?? "", language: lang)
                out.append(.init(style: .body, text: ViewerText.format("report.gen.restsOn", "Rests on the match %1$@ / %2$@ — %3$@", language: lang,
                                                                     m.fields["candidateA"] ?? "", m.fields["candidateB"] ?? "", decision)))
            }
            return out
        case "gen.source-analysis":
            guard let years = CaseExpansionRules.yearsBetween(v["day"], v["describedOn"]) else { return [] }
            return [.init(style: .body, text: ViewerText.format("report.gen.recordedAfter", "Recorded %1$@ years after the event", language: lang, String(years)))]
        case "gen.family-lines": return try lifeLine(db, r, caseID, lang)
        case "gen.evidence-notes":
            let rows = try jobRecordRows(db, caseID, jobID: r.jobID, restrictedVisible: true).filter { Self.sameText($0.fields["question"], v["question"]) }
            let independent = rows.filter { $0.fields["independence"] == "independentRecord" }
            let n = { (rs: [CaseJobRecord], k: String, x: String) in String(rs.filter { $0.fields[k] == x }.count) }
            return [.init(style: .body, text: ViewerText.format("report.gen.correlation",
                "For this question: %1$@ independent records (%2$@ support, %3$@ contradict), %4$@ sharing an informant, %5$@ not yet known", language: lang,
                String(independent.count), n(independent, "bearing", "supportsAnswer"), n(independent, "bearing", "contradictsAnswer"),
                n(rows, "independence", "sharesInformant"), n(rows, "independence", "unknownIndependence")))]
        case "gen.migration":
            let sure = ProfessionalJobWords.choice(v["certainty"] ?? "", language: lang)
            return [.init(style: .body, text: ViewerText.format("report.gen.moved", "Moved from %1$@ to %2$@ (%3$@, %4$@)", language: lang,
                                                              v["fromPlace"] ?? "", v["toPlace"] ?? "", v["dateAsWritten"] ?? "", sure))]
        case "gen.to-do":
            let q = Set(CaseJobRules.ids(v["researchQuestion"]))
            let rows = try jobRecordRows(db, caseID, jobID: r.jobID, restrictedVisible: true).filter { !q.isDisjoint(with: CaseJobRules.ids($0.fields["researchQuestion"])) }
            let n = { (s: String) in String(rows.filter { $0.fields["status"] == s }.count) }
            return [.init(style: .body, text: ViewerText.format("report.gen.todos", "To-dos for this question: %1$@ open, %2$@ acknowledged, %3$@ resolved",
                                                              language: lang, n("open"), n("acknowledged"), n("resolved")))]
        default: return []
        }
    }

    /// A person's dated events on the family timeline: how many, the span, and the longest stretch without a record.
    func lifeLine(_ db: CaseSQL, _ r: CaseJobRecord, _ caseID: UUID, _ lang: String) throws -> [CaseReportLine] {
        let days = try jobRecordRows(db, caseID, jobID: r.jobID, restrictedVisible: true)
            .filter { Self.sameText($0.fields["person"], r.fields["person"]) }
            .compactMap { $0.fields["day"] }.filter(CaseJobRules.isDay).sorted()
        guard days.count > 1, let first = days.first, let last = days.last else { return [] }
        var gap = (days[0], days[1])
        for (a, b) in zip(days, days.dropFirst()) where (CaseExpansionRules.daysBetween(a, b) ?? 0) > (CaseExpansionRules.daysBetween(gap.0, gap.1) ?? 0) {
            gap = (a, b)
        }
        let years = String(CaseExpansionRules.yearsBetween(gap.0, gap.1) ?? 0)
        let text = ViewerText.format("report.gen.lifeline", "%1$@: %2$@ dated events, %3$@ to %4$@; longest gap %5$@ to %6$@ (%7$@ years)", language: lang,
                                     r.fields["person"] ?? "", String(days.count), first, last, gap.0, gap.1, years)
        return [.init(style: .body, text: text)]
    }

    /// Checks a genealogist's or an individual's output makes before it leaves the case.
    func familyReportProblems(_ db: CaseSQL, _ r: CaseJobRecord, _ caseID: UUID) throws -> [String] {
        []
    }
}
