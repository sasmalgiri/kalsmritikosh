//
//  WorkplaceProcessReports.swift
//  Kalsmritikosh
//
//  Form standards §B3 (owner instructions 2026-12-12) — the workplace process record's three documents, each for its
//  own reader:
//    * the complete investigation report: mandate, method, the standard of proof applied, and per allegation the people
//      it concerns, the response state, how the respondent was treated, facts established and still unestablished,
//      mitigating circumstances, the evidence relied on, the outcome and its reasoning; the witnesses; recommendations
//      only when someone authorised them. When an appeal arrives the report is frozen: it is issued as it stood then;
//    * the outcome summary for one person: only the allegations that concern them, and witness details only of those
//      allegations (an employee never receives unrelated witnesses' details);
//    * the restricted hearing and appeal record: every event dated, who did it, who recorded it, the evidence of
//      authority and the documented independence of each decision-maker.
//  Decision-maker assignment follows the procedure's rule (WIDecisionMakerRule): different people, unless the rule
//  permits an exception, and then the independence is documented on the event.
//

import Foundation

/// A witness, the allegations their evidence concerns, and what they said (summarised).
public nonisolated struct WIWitnessNote: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public var name: String
    public var allegationIDs: [UUID]
    public var summary: String
    public init(name: String, allegationIDs: [UUID], summary: String) { self.name = name; self.allegationIDs = allegationIDs; self.summary = summary }
}

/// The procedure's rule for who may decide: its name, and an exception it permits (e.g. a small employer where the
/// same manager must hear the case) — used only with the person's independence documented on the event.
public nonisolated struct WIDecisionMakerRule: Codable, Sendable, Equatable {
    public var procedure: String
    public var permittedException: String?
    public init(procedure: String, permittedException: String? = nil) { self.procedure = procedure; self.permittedException = permittedException }
}

/// The investigator's report as it stood when the appeal arrived.
public nonisolated struct WIFrozenReport: Codable, Sendable, Equatable {
    public let text: String
    public let sha256: String
    public let frozenAt: Date
    public let appealBy: String
}

/// The process's fixed words in the export language.
public nonisolated enum WIText {
    public static func standard(_ s: WIStandard) -> String {
        switch s {
        case .balanceOfProbabilities: return CaseContextText.text("slice.hr.std.balance", "Balance of probabilities")
        case .preponderance: return CaseContextText.text("slice.hr.std.preponderance", "Preponderance of the evidence")
        case .clearAndConvincing: return CaseContextText.text("slice.hr.std.clear", "Clear and convincing evidence")
        case .beyondReasonableDoubt: return CaseContextText.text("slice.hr.std.beyond", "Beyond reasonable doubt")
        }
    }

    public static func response(_ r: WIResponseState) -> String {
        switch r {
        case .notYetPut: return CaseContextText.text("slice.hr.resp.notPut", "Not yet put to the respondent")
        case .awaitingResponse: return CaseContextText.text("slice.hr.resp.awaiting", "Put to them — awaiting a response")
        case .responded: return CaseContextText.text("slice.hr.resp.responded", "Responded")
        case .declined: return CaseContextText.text("slice.hr.resp.declined", "Given the chance; declined to respond")
        }
    }

    static func item(_ label: String, _ value: String?) -> String {
        let v = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return "   - " + label + ": " + (v.isEmpty ? CaseContextText.text("procout.notRecorded", "not recorded") : v) + "\n"
    }

    static func list(_ label: String, _ values: [String]?) -> String {
        let vs = (values ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if vs.isEmpty { return item(label, nil) }
        return "   - " + label + ":\n" + vs.map { "     - " + $0 + "\n" }.joined()
    }
}

extension WorkplaceProcessRecord {
    public var isReportFrozen: Bool { frozenReport != nil }

    /// The complete investigation report (frozen once an appeal arrives).
    public func investigationReport() -> String {
        if let f = frozenReport {
            let note = String(format: CaseContextText.text("slice.hr.frozenNote", "Frozen on %1$@ when an appeal by %2$@ arrived; anything recorded later is not in this report (SHA-256 %3$@…)."),
                              ProcedureOutputService.day(f.frozenAt), f.appealBy, String(f.sha256.prefix(12)))
            return f.text + "\n_" + note + "_\n"
        }
        var o = "# " + CaseContextText.text("slice.hr.report", "Investigation report") + " — \(title)\n\n"
        o += "- " + CaseContextText.text("slice.hr.mandate", "Mandate") + ": " + (mandate ?? CaseContextText.text("procout.notRecorded", "not recorded")) + "\n"
        o += "- " + CaseContextText.text("slice.hr.method", "Method") + ": " + (method ?? CaseContextText.text("procout.notRecorded", "not recorded")) + "\n"
        o += "- " + CaseContextText.text("slice.hr.standard", "Standard of proof applied") + ": " + WIText.standard(standard) + "\n\n"
        o += "## " + CaseContextText.text("slice.hr.allegations", "Allegations") + "\n"
        for (n, a) in allegations.enumerated() { o += allegationBlock(n + 1, a) }
        if let ws = witnesses, !ws.isEmpty {
            o += "\n## " + CaseContextText.text("slice.hr.witnesses", "Witnesses") + "\n"
            for w in ws { o += "- " + w.name + " (" + numbers(w.allegationIDs) + ") — " + w.summary + "\n" }
        }
        if let by = recommendationsAuthorisedBy?.trimmingCharacters(in: .whitespaces), !by.isEmpty, let recs = recommendations, !recs.isEmpty {
            o += "\n## " + CaseContextText.text("slice.hr.recommendations", "Recommendations") + "\n"
            o += "_" + String(format: CaseContextText.text("slice.hr.recAuthorised", "Recommendations authorised by %@."), by) + "_\n"
            for r in recs { o += "- " + r + "\n" }
        }
        return o + PersonaSliceText.decisions(decisions)
    }

    func numbers(_ ids: [UUID]) -> String {
        let ns = ids.compactMap { id in allegations.firstIndex { $0.id == id }.map { "\($0 + 1)" } }
        return CaseContextText.text("slice.hr.allegationNo", "allegation") + " " + ns.joined(separator: ", ")
    }

    func allegationBlock(_ n: Int, _ a: WIAllegationResult) -> String {
        var o = "\(n). \(a.allegation) — **\(a.outcome?.label ?? CaseContextText.text("slice.hr.undecided", "Not yet decided"))**\n"
        o += WIText.item(CaseContextText.text("slice.hr.parties", "Concerns"), a.parties?.joined(separator: "; "))
        o += WIText.item(CaseContextText.text("slice.hr.responseState", "Response"), WIText.response(a.response))
        o += WIText.item(CaseContextText.text("slice.hr.treatment", "Respondent's treatment"), a.respondentTreatment)
        o += WIText.list(CaseContextText.text("slice.hr.established", "Facts established"), a.establishedFacts)
        o += WIText.list(CaseContextText.text("slice.hr.unestablished", "Facts not established"), a.unestablishedFacts)
        o += WIText.item(CaseContextText.text("slice.hr.mitigation", "Mitigating circumstances"), a.mitigation)
        o += WIText.list(CaseContextText.text("slice.hr.evidence", "Evidence relied on"), a.evidenceRefs)
        o += WIText.item(CaseContextText.text("slice.hr.reasoning", "Reasoning"), a.reasoning)
        return o
    }

    /// The outcome summary for `summaryRecipient`: only the allegations that concern them, and only those allegations'
    /// witnesses. Refused without a recipient, or for someone no allegation concerns.
    public func outcomeSummary() throws -> String {
        let who = summaryRecipient?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !who.isEmpty else {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.hr.summaryWho", "Choose the person the outcome summary is for."))
        }
        let mine = allegations.filter { ($0.parties ?? []).contains { $0.caseInsensitiveCompare(who) == .orderedSame } }
        guard !mine.isEmpty else {
            throw PersonaWorkError.invalid(String(format: CaseContextText.text("slice.hr.summaryNone", "No allegation concerns %@; there is no summary to give them."), who))
        }
        var o = "# " + CaseContextText.text("slice.hr.summary", "Outcome summary") + " — \(title)\n\n"
        o += "- " + CaseContextText.text("slice.hr.for", "For") + ": " + who + "\n"
        o += "- " + CaseContextText.text("slice.hr.standard", "Standard of proof applied") + ": " + WIText.standard(standard) + "\n\n"
        let ids = Set(mine.map(\.id))
        for (n, a) in mine.enumerated() {
            o += "\(n + 1). \(a.allegation) — **\(a.outcome?.label ?? CaseContextText.text("slice.hr.undecided", "Not yet decided"))**\n"
            o += WIText.list(CaseContextText.text("slice.hr.established", "Facts established"), a.establishedFacts)
            o += WIText.list(CaseContextText.text("slice.hr.unestablished", "Facts not established"), a.unestablishedFacts)
            o += WIText.item(CaseContextText.text("slice.hr.reasoning", "Reasoning"), a.reasoning)
        }
        let ws = (witnesses ?? []).filter { !Set($0.allegationIDs).isDisjoint(with: ids) }
        if !ws.isEmpty {
            o += "\n## " + CaseContextText.text("slice.hr.witnesses", "Witnesses") + "\n"
            for w in ws { o += "- " + w.name + " — " + w.summary + "\n" }
        }
        return o
    }

    /// The restricted hearing and appeal record: every event dated, with who did it, who recorded it, the evidence of
    /// authority and the documented independence.
    public func processRecord() -> String {
        var o = "# " + CaseContextText.text("slice.hr.processTitle", "Hearing and appeal record (restricted)") + " — \(title)\n\n"
        if let rule = decisionMakerRule {
            o += "- " + CaseContextText.text("slice.hr.rule", "Decision-maker rule") + ": " + rule.procedure
            if let e = rule.permittedException, !e.isEmpty { o += " — " + CaseContextText.text("slice.hr.exception", "permitted exception") + ": " + e }
            o += "\n"
        }
        if let f = frozenReport {
            o += "- " + String(format: CaseContextText.text("slice.hr.frozenOn", "Investigation report frozen on %@"), ProcedureOutputService.day(f.frozenAt)) + "\n"
        }
        o += "\n"
        if events.isEmpty { o += "_" + CaseContextText.text("procout.none", "Nothing recorded yet.") + "_\n" }
        for e in events.sorted(by: { $0.at < $1.at }) {
            o += "- " + ProcedureOutputService.day(e.at) + " · " + eventLabel(e.kind) + " " + e.person + "\n"
            o += "   - " + CaseContextText.text("slice.common.recordedBy", "recorded by") + " " + e.recordedBy + "\n"
            if let a = e.authorityEvidence { o += "   - " + CaseContextText.text("slice.common.authority", "evidence of authority") + ": " + a + "\n" }
            if let i = e.independence { o += "   - " + CaseContextText.text("slice.hr.independence", "Independence") + ": " + i + "\n" }
            if !e.summary.isEmpty { o += "   - " + e.summary + "\n" }
        }
        return o
    }
}
