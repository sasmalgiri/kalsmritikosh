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
        case "fa.funds-tracing": out += try tracingHop(db, v, caseID, revising: revising)
        case "fa.recovery-review", "siu.action-review", "ind.fix-review":
            // Received and expected (or asked for) in one currency.
            if let got = CaseJobRules.money(v["amountReceived"] ?? ""), let a = try linked(db, v, "actionReviewed").first,
               let want = CaseJobRules.money(Self.expected(a.fields)), want.currency != got.currency {
                out.append(CaseJobProblem("amountReceived", "fa.currencyMismatch"))
            }
        case "hr.root-cause":
            // Contributing factors are examined only where a breach is supported.
            let supported = ["substantiated", "partlySubstantiated"]
            if try linked(db, v, "breach").contains(where: { !supported.contains($0.fields["outcome"] ?? "") }) {
                out.append(CaseJobProblem("breach", "hr.breachNotSupported"))
            }
        default: out += try journalistCrossRecordProblems(db, d, v) + familyCrossRecordProblems(db, d, v, caseID, revising: revising)
        }
        return out
    }

    /// The journalist's rules across records.
    func journalistCrossRecordProblems(_ db: CaseSQL, _ d: CaseJobDefinition, _ v: [String: String]) throws -> [CaseJobProblem] {
        switch d.id {
        case "jrn.source-map":
            // A protected source is not named on the map (the vault's SourcePermission rule).
            let name = (v["name"] ?? "").lowercased()
            let names = try linked(db, v, "source").contains { s in
                let id = (s.fields["identity"] ?? "").lowercased()
                return !(SourcePermission(rawValue: s.fields["permission"] ?? "")?.mayBeNamed ?? false) && !id.isEmpty && name.contains(id)
            }
            return names ? [CaseJobProblem("name", "jrn.mapNamesProtectedSource")] : []
        case "jrn.publication":
            // Nothing is published while a paragraph of the package must be looked at again (amended source or a reply since).
            guard v["publicationDecision"] == "publish" else { return [] }
            for p in try linked(db, v, "package") {
                let paragraphs = try linked(db, p.fields, "paragraphs")
                if try paragraphs.contains(where: { try $0.status == .needsReview || !repliesAffecting(db, $0).isEmpty }) {
                    return [CaseJobProblem("package", "jrn.publishWithParagraphToRecheck")]
                }
            }
            return []
        case "jrn.correction-history":
            let unpublished = try linked(db, v, "publication").contains { $0.fields["publicationDecision"] != "publish" }
            return unpublished ? [CaseJobProblem("publication", "jrn.notPublished")] : []
        case "jrn.correction-actions":
            let unverified = try linked(db, v, "error").contains { $0.fields["errorStatus"] != "verifiedError" }
            return unverified ? [CaseJobProblem("error", "jrn.correctionWithoutVerifiedError")] : []
        default: return []
        }
    }

    /// One tracing hop: money out of a debit row into a credit row in one currency, never more than what remains of the
    /// debit after its reversals, and never a debit already traced by another hop (no double counting).
    func tracingHop(_ db: CaseSQL, _ v: [String: String], _ caseID: UUID, revising: UUID?) throws -> [CaseJobProblem] {
        let lines = try tracingLines(db, caseID, replacing: nil, with: nil)
        guard let outID = CaseJobRules.ids(v["outRow"]).first.flatMap(UUID.init(uuidString:)),
              let out = lines.first(where: { $0.id == outID }), let ov = out.value else { return [] }
        if ov >= 0 { return [CaseJobProblem("outRow", "fa.outRowNotDebit")] }
        let left = CaseSettlementRule.scheduleOutstanding(outID, lines) ?? ov
        if left == 0 { return [CaseJobProblem("outRow", "fa.tracedRowReversed")] }
        let others = try jobRecordRows(db, caseID, jobID: "fa.funds-tracing", restrictedVisible: true).filter { $0.id != revising }
        if others.contains(where: { CaseJobRules.ids($0.fields["outRow"]).contains(outID.uuidString) }) { return [CaseJobProblem("outRow", "fa.rowAlreadyTraced")] }
        guard let inID = CaseJobRules.ids(v["inRow"]).first.flatMap(UUID.init(uuidString:)),
              let inLine = lines.first(where: { $0.id == inID }), let iv = inLine.value else { return [] }
        if iv <= 0 { return [CaseJobProblem("inRow", "fa.inRowNotCredit")] }
        if inLine.currency != out.currency { return [CaseJobProblem("inRow", "fa.currencyMismatch")] }
        return iv > CaseSettlementRule.magnitude(left) ? [CaseJobProblem("inRow", "fa.inExceedsOut")] : []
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
        case "res.edition":
            // An edition is not issued while a transcription in it must be looked at again (its source was amended).
            return try linked(db, r.fields, "editedTranscriptions").contains { $0.status == .needsReview } ? ["res.transcriptionNeedsReview"] : []
        default: return try familyReportProblems(db, r, caseID)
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
        case "fa.doc-reliability":
            if let d = CaseExpansionRules.statementDifference(r.fields) {
                let text = d.currency + " " + FAMoney.format(d.value, currency: d.currency)
                out.append(.init(style: .body, text: ViewerText.format("report.fa.statementDifference", "Opening − debits + credits − closing: %1$@", language: lang, text)))
            }
        case "fa.funds-tracing":
            // The amount carried into the next account, and what of the debit is not yet traced.
            let lines = try tracingLines(db, caseID, replacing: nil, with: nil)
            let outID = CaseJobRules.ids(r.fields["outRow"]).first.flatMap(UUID.init(uuidString:))
            let inID = CaseJobRules.ids(r.fields["inRow"]).first.flatMap(UUID.init(uuidString:))
            if let o = lines.first(where: { $0.id == outID }), let left = outID.flatMap({ CaseSettlementRule.scheduleOutstanding($0, lines) }) {
                let traced = lines.first(where: { $0.id == inID })?.value ?? 0
                let cur = o.currency
                out.append(.init(style: .body, text: ViewerText.format("report.fa.traced", "Traced into %1$@: %2$@; not yet traced: %3$@", language: lang,
                                                                     r.fields["toAccount"] ?? "", cur + " " + FAMoney.format(traced, currency: cur),
                                                                     cur + " " + FAMoney.format(CaseSettlementRule.magnitude(left) - traced, currency: cur))))
            }
        case "fa.recovery-review", "siu.action-review", "ind.fix-review":
            if let got = CaseJobRules.money(r.fields["amountReceived"] ?? ""), let a = try linked(db, r.fields, "actionReviewed").first,
               let want = CaseJobRules.money(Self.expected(a.fields)), want.currency == got.currency {
                let short = want.currency + " " + FAMoney.format(want.value - got.value, currency: want.currency)
                out.append(.init(style: .body, text: ViewerText.format("report.fa.recoveryShortfall", "Expected less received: %1$@", language: lang, short)))
            }
        case "jrn.data-desk":
            // The figure worked out again from the numerator and denominator as typed.
            if let share = CaseExpansionRules.share(r.fields) {
                let pct = Self.twoPlaces(CaseExpansionRules.rounded(share, 2))
                out.append(.init(style: .body, text: ViewerText.format("report.jrn.share", "Worked out: %1$@ ÷ %2$@ = %3$@", language: lang,
                                                                     r.fields["numerator"] ?? "", r.fields["denominator"] ?? "", pct + " %")))
                if CaseExpansionRules.statedShareDiffers(r.fields) {
                    out.append(.init(style: .body, text: ViewerText.format("report.jrn.shareDiffers", "The stated figure (%1$@) does not match.", language: lang,
                                                                         (r.fields["statedPercent"] ?? "") + " %")))
                }
            }
        case "jrn.correction-history":
            for p in try linked(db, r.fields, "publication") {
                out.append(.init(style: .body, text: ViewerText.format("report.jrn.againstVersion", "Against the published version: %1$@", language: lang,
                                                                     p.fields["publishedVersion"] ?? "")))
            }
        case "res.screening":
            // The running tally of the screening log (newest revision of each item).
            let rows = try jobRecordRows(db, caseID, jobID: "res.screening", restrictedVisible: true)
            let n = { (k: String) in String(rows.filter { $0.fields["screeningDecision"] == k }.count) }
            out.append(.init(style: .body, text: ViewerText.format("report.res.screened", "Screened so far: %1$@ included, %2$@ excluded, %3$@ inaccessible, %4$@ waiting",
                                                                 language: lang, n("included"), n("excluded"), n("inaccessible"), n("pendingScreening"))))
        case "res.prosopography":
            let group = r.fields["group"] ?? ""
            let count = try jobRecordRows(db, caseID, jobID: "res.prosopography", restrictedVisible: true).filter { $0.fields["group"] == group }.count
            out.append(.init(style: .body, text: ViewerText.format("report.res.group", "Group %1$@: %2$@ people recorded", language: lang, group, String(count))))
        case "res.edition":
            // Each transcription in the edition with the archival reference another researcher needs to find it.
            for t in try linked(db, r.fields, "editedTranscriptions") {
                let shelf = try linked(db, t.fields, "reference").first?.fields["shelfMark"] ?? ""
                out.append(.init(style: .body, text: ViewerText.format("report.res.folio", "Folio %1$@ — shelf mark %2$@", language: lang, t.fields["folio"] ?? "", shelf)))
            }
        case "law.exhibit-binder":
            // The index: identifier, exhibit and the version it refers to.
            let numbers = CaseExpansionRules.lines(r.fields["exhibitNumbers"])
            for (n, e) in zip(numbers, CaseJobRules.ids(r.fields["exhibits"])) {
                let title = try db.query("SELECT title FROM evidence WHERE id = ?;", [.text(e)]).first?.s(0) ?? e
                let line = ViewerText.format("report.law.exhibit", "%1$@ — %2$@ (version %3$@)", language: lang, n, title, String(try evidenceVersion(db, e, at: r.at)))
                out.append(.init(style: .body, text: line))
            }
        default: out += try familyExtraLines(db, r, caseID, lang)
        }
        return out
    }

    /// What a reviewed action expected to recover (a recovery's expected amount, a fix's amount asked for).
    static func expected(_ f: [String: String]) -> String { f["expectedAmount"] ?? f["amountRequested"] ?? "" }

    /// A decimal with exactly two places, independent of the device's locale ("12.50").
    static func twoPlaces(_ x: Decimal) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.numberStyle = .decimal; f.usesGroupingSeparator = false
        f.minimumFractionDigits = 2; f.maximumFractionDigits = 2
        return f.string(from: x as NSDecimalNumber) ?? "\(x)"
    }
}
