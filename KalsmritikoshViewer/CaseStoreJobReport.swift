//
//  CaseStoreJobReport.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S6 + "Professional forms" item 5 — a professional output made from job
//  records (a production set, a redacted copy, a memo, a referral, a copy for editing …) through the same review → issue
//  → read-back → receipt path as the investigator's report. Each record must be accepted at its newest revision; a
//  restricted record never goes out and restricted fields are left out; every field is written in the output language
//  with its exact date and its amount at the currency's precision; passages become source references; each record
//  carries who accepted it and when, and the report a sign-off line. The job's own words to withhold (a redaction's
//  terms, …) and its evidence (a production's items) are added to the draft so the preview shows them before issue.
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

extension CaseStore {

    /// The draft with what its job records require: their terms withheld, their evidence as exhibits (no duplicates).
    func expandedDraft(_ d: CaseReportDraft, _ caseID: UUID) throws -> CaseReportDraft {
        guard !d.jobRecordIDs.isEmpty else { return d }
        let db = try ledger()
        var out = d
        // An output's linked records (a memo's allegations, …) go out with it, each checked like the output itself.
        for id in d.jobRecordIDs {
            guard let r = try jobRecordRow(db, id, revision: nil, restrictedVisible: true), let def = r.definition, def.kind == .report else { continue }
            for f in def.fields where f.type == .records {
                for x in CaseJobRules.ids(r.fields[f.id]).compactMap(UUID.init(uuidString:)) where !out.jobRecordIDs.contains(x) { out.jobRecordIDs.append(x) }
            }
        }
        for id in out.jobRecordIDs {
            guard let r = try jobRecordRow(db, id, revision: nil, restrictedVisible: true), r.caseID == caseID, let def = r.definition else { continue }
            for f in def.fields where !f.restricted {
                if f.type == .evidence, def.kind == .report {
                    for e in CaseJobRules.ids(r.fields[f.id]).compactMap(UUID.init(uuidString:)) where !out.exhibitIDs.contains(e) { out.exhibitIDs.append(e) }
                }
                if f.id == "terms" {
                    for t in (r.fields[f.id] ?? "").split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) where !t.isEmpty && !out.redactions.contains(t) {
                        out.redactions.append(t)
                    }
                }
            }
            for t in try autoRedactions(db, r, caseID) where !out.redactions.contains(t) { out.redactions.append(t) }
        }
        return out
    }

    /// Words a record's profession withholds from every output without being asked: in a story, the identity of every
    /// source who is not on the record (FactCheckStory.privateIdentities, the shared SourcePermission rule).
    func autoRedactions(_ db: CaseSQL, _ r: CaseJobRecord, _ caseID: UUID) throws -> [String] {
        guard r.jobID.hasPrefix("jrn.") else { return [] }
        return try jobRecordRows(db, caseID, jobID: "jrn.source-vault", restrictedVisible: true).compactMap { s in
            guard let p = SourcePermission(rawValue: s.fields["permission"] ?? ""), !p.mayBeNamed else { return nil }
            return s.fields["identity"]
        }
    }

    /// The parties whose reply arrived after this paragraph's current revision and concerns one of its claims
    /// (FactCheckStory.affected(by:)): the paragraph must be looked at again.
    func repliesAffecting(_ db: CaseSQL, _ r: CaseJobRecord) throws -> [String] {
        guard r.jobID == "jrn.fact-verification" else { return [] }
        let mine = Set(CaseJobRules.ids(r.fields["claims"]))
        return try jobRecordRows(db, r.caseID, jobID: "jrn.right-of-reply", restrictedVisible: true).compactMap { x in
            guard x.fields["outcome"] == "replied", x.at > r.at, !mine.isDisjoint(with: CaseJobRules.ids(x.fields["claims"])) else { return nil }
            return x.fields["party"]
        }
    }

    /// A field's value as written in an output (and on the screens): choices in words, amounts at the currency's
    /// precision with the currency, evidence and records by their titles.
    func displayValue(_ db: CaseSQL, _ f: CaseJobField, _ raw: String, _ lang: String, country: String? = nil) throws -> String {
        switch f.type {
        case .choice, .yesNo: return ViewerTerms.choice(raw, country: country, language: lang)
        case .money:
            guard let m = CaseJobRules.money(raw) else { return raw }
            return m.currency + " " + FAMoney.format(m.value, currency: m.currency)
        case .evidence:
            // A restricted item this output may not carry is not named in it (CaseStoreRestricted.swift).
            let shown = CaseJobRules.ids(raw).filter { !hidingEvidence.contains($0.uppercased()) }
            return try shown.map { id in try db.query("SELECT title FROM evidence WHERE id = ?;", [.text(id)]).first?.s(0) ?? id }.joined(separator: "; ")
        case .records:
            return try CaseJobRules.ids(raw).map { id in
                guard let u = UUID(uuidString: id), let r = try jobRecordRow(db, u, revision: nil, restrictedVisible: false) else { return id }
                return r.title
            }.joined(separator: "; ")
        default: return raw
        }
    }

    func jobSections(_ d: CaseReportDraft, _ caseID: UUID, _ lang: String, _ ref: (CaseCitation) throws -> String) throws
        -> (lines: [CaseReportLine], problems: [CaseReportProblem], refs: [CaseReportFindingRef]) {
        let db = try ledger()
        var lines: [CaseReportLine] = [], problems: [CaseReportProblem] = [], refs: [CaseReportFindingRef] = []
        // Owner 2026-12-18: field labels with the case's local terms, in the report's own language.
        let country = try caseCountry(db, caseID)
        for id in d.jobRecordIDs {
            guard let r = try jobRecordRow(db, id, revision: nil, restrictedVisible: true), r.caseID == caseID, let def = r.definition else {
                problems.append(.recordNotAccepted(id)); continue
            }
            if r.restricted { problems.append(.restrictedRecord(id)); continue }
            switch r.status {
            case .needsReview: problems.append(.findingNeedsReview(id))
            case .accepted: break
            default: problems.append(.recordNotAccepted(id))
            }
            if let to = r.fields["recipient"], !to.isEmpty, to != d.recipient { problems.append(.professional("report.recipientMismatch")) }
            for p in try crossRecordProblems(db, def, r.fields, caseID, revising: r.id) { problems.append(.professional(p.rule)) }
            for p in try reportProblems(db, r, d, caseID) { problems.append(.professional(p)) }
            refs.append(CaseReportFindingRef(id: r.id, revision: r.revision))
            lines.append(.init(style: .heading, text: ProfessionalJobWords.title(def.id, language: lang) + (r.title.isEmpty ? "" : ": " + r.title)))
            for f in def.fields where !f.restricted {
                guard let raw = r.fields[f.id], !raw.isEmpty else { continue }
                if f.type == .evidence {
                    for e in CaseJobRules.ids(raw) where hidingEvidence.contains(e.uppercased()) {
                        if let u = UUID(uuidString: e) { problems.append(.restrictedEvidence(u)) }
                    }
                }
                let shown = try displayValue(db, f, raw, lang, country: country)
                if shown.isEmpty { continue }
                lines.append(.init(style: .body, text: ViewerTerms.field(f.id, country: country, language: lang) + ": " + shown))
            }
            for x in r.citations {
                if hidingEvidence.contains(x.evidenceID.uuidString.uppercased()) { problems.append(.restrictedEvidence(x.evidenceID)); continue }
                lines.append(.init(style: .body, text: "\(try ref(x)) “\(x.quote)”"))
            }
            lines += try extraLines(db, r, caseID, lang)
            let written = ViewerText.format("report.record.written", "Revision %1$@ written by %2$@ on %3$@ (%4$@)", language: lang,
                                            String(r.revision), r.author, Self.isoDay(r.at), r.timeZone)
            lines.append(.init(style: .small, text: written))
            if let a = r.accepted {
                let line = ViewerText.format("report.record.accepted", "Accepted by %1$@ on %2$@", language: lang, a.actor, Self.isoDay(a.at))
                lines.append(.init(style: .small, text: line + (a.solo ? " " + ViewerText.text("report.solo", "(solo review: no other reviewer in the case)", language: lang) : "")))
            }
        }
        return (lines, problems, refs)
    }

    /// Rules a profession applies when its records leave the case.
    func reportProblems(_ db: CaseSQL, _ r: CaseJobRecord, _ d: CaseReportDraft, _ caseID: UUID) throws -> [String] {
        switch r.jobID {
        case "gen.proof-argument":
            // A proof argument resolves the material conflicts it relies on (GenealogyProofElements.proofGaps).
            for id in CaseJobRules.ids(r.fields["conflicts"]).compactMap(UUID.init(uuidString:)) {
                if let x = try jobRecordRow(db, id, revision: nil, restrictedVisible: true), (x.fields["resolution"] ?? "").isEmpty { return ["gen.conflictUnresolved"] }
            }
            return []
        case "jrn.fact-verification":
            return try repliesAffecting(db, r).isEmpty ? [] : ["jrn.replyAffects"]
        case "hr.findings-memo":
            // Every allegation the memo decides has its outcome; the undecided ones are named apart, never decided by default.
            for id in CaseJobRules.ids(r.fields["allegations"]).compactMap(UUID.init(uuidString:)) {
                if let a = try jobRecordRow(db, id, revision: nil, restrictedVisible: true), (a.fields["outcome"] ?? "").isEmpty { return ["hr.allegationUndecided"] }
            }
            return []
        default:
            return try expansionReportProblems(db, r, caseID)
        }
    }

    /// Lines a profession adds after a record (an HR memo names the allegations it does not decide).
    func extraLines(_ db: CaseSQL, _ r: CaseJobRecord, _ caseID: UUID, _ lang: String) throws -> [CaseReportLine] {
        switch r.jobID {
        case "hr.findings-memo":
            let decided = Set(CaseJobRules.ids(r.fields["allegations"]))
            let open = try jobRecordRows(db, caseID, jobID: "hr.allegations", restrictedVisible: false).filter { !decided.contains($0.id.uuidString) }
            guard !open.isEmpty else { return [] }
            return [.init(style: .body, text: ViewerText.text("report.hr.notDecided", "Not decided in this memo", language: lang) + ": "
                          + open.map(\.title).joined(separator: "; "))]
        case "ind.fix-it":
            guard let e = DisputeExternalState(rawValue: r.fields["theirState"] ?? ""), let p = DisputePersonalOutcome(rawValue: r.fields["myOutcome"] ?? ""),
                  DisputeExternalState.closureLeavesOpen(e, p) else { return [] }
            return [.init(style: .body, text: ViewerText.text("report.ind.closedOpen", "They closed it, but what was asked for has not been received — still open.", language: lang))]
        case "jrn.fact-verification":
            let parties = try repliesAffecting(db, r)
            guard !parties.isEmpty else { return [] }
            return [.init(style: .body, text: ViewerText.format("report.jrn.affected", "Affected by a reply received since: %1$@", language: lang,
                                                              parties.joined(separator: "; ")))]
        case "fa.tracing-schedule":
            let f = try tracingFigures(db, caseID, row: r.id)
            var out: [CaseReportLine] = []
            if let b = f.balance {
                out.append(.init(style: .body, text: ViewerText.format("report.fa.balance", "Balance on %1$@ after this row: %2$@", language: lang,
                                                                     r.fields["day"] ?? "", b.1 + " " + FAMoney.format(b.0, currency: b.1))))
            }
            if let o = f.outstanding {
                let mag = CaseSettlementRule.magnitude(o.0)
                let line = mag == 0 ? ViewerText.text("report.fa.fullyReversed", "Fully reversed by later rows.", language: lang)
                    : ViewerText.format("report.fa.unresolved", "Unresolved difference after the rows that reverse it: %1$@", language: lang,
                                        o.1 + " " + FAMoney.format(mag, currency: o.1))
                out.append(.init(style: .body, text: line))
            }
            return out
        default:
            return try expansionExtraLines(db, r, caseID, lang)
        }
    }

    /// The same notes for a screen (the interface language).
    func jobRecordNotes(_ id: UUID, as actor: CaseActor) -> CaseOutcome<[String]> {
        outcome(id.uuidString) {
            let db = try ledger()
            guard let caseID = try db.query("SELECT case_id FROM job_records WHERE id = ?;", [.text(id.uuidString)]).first?.s(0).flatMap(UUID.init(uuidString:)),
                  let r = try jobRecordRow(db, id, revision: nil, restrictedVisible: try seesRestricted(actor, caseID)) else {
                throw CaseUnavailable(reason: .recordMissing, intended: id.uuidString)
            }
            _ = try require(.read, actor, caseID)
            // The notes never name a restricted item this person may not open.
            hidingEvidence = try hiddenEvidence(db, caseID, from: actor)
            defer { hidingEvidence = [] }
            return try extraLines(db, r, caseID, ProfessionalJobWords.ui).map(\.text)
        }
    }
}
