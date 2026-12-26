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
        // A selected health paper leaves the case only when the person says so, and only to someone they allowed.
        if let papers = CaseExpansionRules.outputPapers[d.id], let p = try healthProblem(db, v, papers, caseID) { return [p] }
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
        case "ind.document-versions":
            // One current version of a document at a time.
            guard v["versionState"] == "currentVersion" else { return [] }
            let current = try otherFields(db, caseID, d.id, besides: revising).contains {
                Self.sameText($0["document"], v["document"]) && $0["versionState"] == "currentVersion"
            }
            return current ? [CaseJobProblem("versionState", "ind.twoCurrentVersions")] : []
        case "ind.insurance":
            // A payment belongs to a claim recorded here, in the claim's currency.
            guard v["entryKind"] == "payment", let paid = CaseJobRules.money(v["amount"] ?? "") else { return [] }
            let claims = try otherFields(db, caseID, d.id, besides: revising).filter {
                $0["entryKind"] == "claimSubmitted" && Self.sameText($0["claimNumber"], v["claimNumber"])
            }
            guard let claimed = claims.compactMap({ CaseJobRules.money($0["amount"] ?? "") }).first else {
                return [CaseJobProblem("claimNumber", "ind.paymentWithoutClaim")]
            }
            return claimed.currency != paid.currency ? [CaseJobProblem("amount", "fa.currencyMismatch")] : []
        default: return []
        }
    }

    /// A health paper or a sensitive family paper (an allow-list item, CaseStoreRestricted.swift) in an output: refused
    /// unless the person chose to include such papers and the recipient is one of the people every record keeping the
    /// paper restricted names.
    func healthProblem(_ db: CaseSQL, _ v: [String: String], _ papers: [String], _ caseID: UUID) throws -> CaseJobProblem? {
        let items = papers.flatMap { CaseJobRules.ids(v[$0]) }.map { $0.uppercased() }
        guard !items.isEmpty, let first = papers.first else { return nil }
        let restrictions = try evidenceRestrictions(db, caseID)
        let to = v["recipient"] ?? ""
        for e in items {
            for r in restrictions[e] ?? [] where r.kind == .allowList {
                let health = r.jobID == "ind.health-scope"
                guard v["healthRecordsIncluded"] == "yes" else { return CaseJobProblem(first, health ? "ind.healthNotChosen" : "ind.sensitiveNotChosen") }
                if !r.allowed.contains(where: { CaseExpansionRules.sameName($0, to) }) {
                    return CaseJobProblem("recipient", health ? "ind.healthRecipientNotAllowed" : "ind.sensitiveRecipientNotAllowed")
                }
            }
        }
        return nil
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
        default: return try individualLines(db, r, caseID, lang)
        }
    }

    /// Notes worked out on the device for an individual's record.
    func individualLines(_ db: CaseSQL, _ r: CaseJobRecord, _ caseID: UUID, _ lang: String) throws -> [CaseReportLine] {
        let v = r.fields
        let rows = { (k: String) in try self.jobRecordRows(db, caseID, jobID: r.jobID, restrictedVisible: true).filter { Self.sameText($0.fields[k], v[k]) } }
        let all = { try self.jobRecordRows(db, caseID, jobID: r.jobID, restrictedVisible: true) }
        var text: String?
        switch r.jobID {
        case "ind.document-versions":
            guard let day = v["disputedEventDay"], CaseJobRules.isDay(day) else { return [] }
            let inForce = try rows("document").filter { x in
                guard let from = x.fields["periodFrom"], from <= day else { return false }
                return (x.fields["periodTo"] ?? "").isEmpty || day <= (x.fields["periodTo"] ?? "")
            }.max { ($0.fields["periodFrom"] ?? "") < ($1.fields["periodFrom"] ?? "") }
            text = inForce.map { ViewerText.format("report.ind.inForce", "In force on %1$@: %2$@ (from %3$@)", language: lang, day,
                                                   $0.fields["versionLabel"] ?? "", $0.fields["periodFrom"] ?? "") }
                ?? ViewerText.format("report.ind.noneInForce", "No recorded version was in force on %1$@", language: lang, day)
        case "ind.career-education":
            let days = try rows("organisation").compactMap { $0.fields["day"] }.sorted()
            text = ViewerText.format("report.ind.organisation", "%1$@: %2$@ records, %3$@ to %4$@", language: lang, v["organisation"] ?? "",
                                     String(days.count), days.first ?? "", days.last ?? "")
        case "ind.family-records":
            text = ViewerText.format("report.ind.familyPapers", "Papers for %1$@ (%2$@): %3$@", language: lang, v["person"] ?? "",
                                     v["relationship"] ?? "", String(try rows("person").count))
        case "ind.property":
            let same = try rows("property")
            let receipts = Self.totals(same.filter { $0.fields["recordKind"] == "receipt" }.compactMap { CaseJobRules.money($0.fields["amount"] ?? "") })
            text = receipts.isEmpty
                ? ViewerText.format("report.ind.property", "%1$@: %2$@ records", language: lang, v["property"] ?? "", String(same.count))
                : ViewerText.format("report.ind.propertyReceipts", "%1$@: %2$@ records; receipts total %3$@", language: lang, v["property"] ?? "",
                                    String(same.count), receipts)
        case "ind.insurance":
            guard !(v["claimNumber"] ?? "").isEmpty else { return [] }
            let same = try rows("claimNumber")
            guard let claimed = same.filter({ $0.fields["entryKind"] == "claimSubmitted" }).compactMap({ CaseJobRules.money($0.fields["amount"] ?? "") }).first else { return [] }
            let paid = same.filter { $0.fields["entryKind"] == "payment" }.compactMap { CaseJobRules.money($0.fields["amount"] ?? "") }
                .filter { $0.currency == claimed.currency }.reduce(Decimal(0)) { $0 + $1.value }
            let c = claimed.currency
            text = ViewerText.format("report.ind.claimPaid", "Claim %1$@: paid %2$@ of %3$@ claimed", language: lang, v["claimNumber"] ?? "",
                                     c + " " + FAMoney.format(paid, currency: c), c + " " + FAMoney.format(claimed.value, currency: c))
        case "ind.applications":
            guard let n = CaseExpansionRules.daysBetween(v["submittedDay"], v["acknowledgedDay"]) else { return [] }
            text = ViewerText.format("report.ind.acknowledgedAfter", "Acknowledged %1$@ days after it was sent", language: lang, String(n))
        case "ind.personal-chronology":
            let rs = try all()
            let n = { (k: String) in String(rs.filter { $0.fields["exchange"] == k }.count) }
            text = ViewerText.format("report.ind.exchanges", "So far: %1$@ requested, %2$@ sent, %3$@ responses received", language: lang,
                                     n("requested"), n("sent"), n("responseReceived"))
        case "ind.methods":
            let rs = try all()
            let n = { (k: String) in String(rs.filter { $0.fields["requirementMet"] == k }.count) }
            text = ViewerText.format("report.ind.checklist", "Checklist: %1$@ requirements — %2$@ met, %3$@ partly met, %4$@ not sent", language: lang,
                                     String(rs.count), n("metInFull"), n("metInPart"), n("notSent"))
        case "ind.emergency-pack", "ind.legacy-archive":
            // Each paper in the binder with the version it was checked at.
            var out: [CaseReportLine] = []
            for e in CaseJobRules.ids(v[CaseExpansionRules.outputPapers[r.jobID]?.first ?? ""]) where !hidingEvidence.contains(e.uppercased()) {
                let title = try db.query("SELECT title FROM evidence WHERE id = ?;", [.text(e)]).first?.s(0) ?? e
                let line = ViewerText.format("report.ind.binderItem", "%1$@ (version %2$@)", language: lang, title, String(try evidenceVersion(db, e, at: r.at)))
                out.append(.init(style: .body, text: line))
            }
            return out
        default: return []
        }
        return text.map { [.init(style: .body, text: $0)] } ?? []
    }

    /// Amounts added per currency, each at its precision ("INR 45000.00; EUR 12.00" as FAMoney writes them).
    static func totals(_ amounts: [(value: Decimal, currency: String)]) -> String {
        var sums: [String: Decimal] = [:]
        for a in amounts { sums[a.currency, default: 0] += a.value }
        return sums.keys.sorted().map { $0 + " " + FAMoney.format(sums[$0] ?? 0, currency: $0) }.joined(separator: "; ")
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
        // A binder is up to date: a paper changed since it was checked stops it until the binder is checked again.
        guard ["ind.emergency-pack", "ind.legacy-archive"].contains(r.jobID), let field = CaseExpansionRules.outputPapers[r.jobID]?.first else { return [] }
        for e in CaseJobRules.ids(r.fields[field]) {
            let now = try evidenceVersion(db, e), then = try evidenceVersion(db, e, at: r.at)
            if now != then { return ["ind.binderOutOfDate"] }
        }
        return []
    }
}
