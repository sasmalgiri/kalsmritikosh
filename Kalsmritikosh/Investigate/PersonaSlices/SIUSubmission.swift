//
//  SIUSubmission.swift
//  Kalsmritikosh
//
//  Form standards §B5 (owner instructions 2026-12-12) — the SIU referral record issues two further documents, each for
//  its own reader:
//    * the return to the claims handler: what SIU looked at, the indicators it closed (with the explanation) and those
//      still unresolved, its disposition — the decision on the claim stays with the handler;
//    * a jurisdiction-specific submission worksheet. California (eFD-1): the five questions the eFD-1 Summary must
//      address under 10 CCR §2698.38(d)(9), as the California Department of Insurance eFD-1 portal states them (read
//      2026-12-13 at cdiapps.insurance.ca.gov/crims), each mapped to the supported answer — the facts that caused the
//      belief (the source of the allegation), the suspected misrepresentation and who allegedly made it, how it is
//      material, the witnesses and documentation (the evidence index), whether the investigation is complete — with
//      the competing explanation, the reporting contact and the review date. Any other jurisdiction gets the generic
//      structure only. A filing deadline is the person's entry from the jurisdiction's current rule, with its authority
//      and version (the portal page states none). The official submission stays pending until its confirmation (the
//      acknowledgment or case number) is recorded with the evidence of it; nothing is logged as filed otherwise.
//  An explained indicator is closed and stays out of the referral; an unresolved one survives into it.
//

import Foundation

public nonisolated enum SIUSubmissionForm: String, Codable, Sendable, CaseIterable {
    case californiaEFD1, otherJurisdiction
    public var label: String {
        switch self {
        case .californiaEFD1: return CaseContextText.text("slice.siu.form.efd1", "California — eFD-1 suspected fraudulent claim referral")
        case .otherJurisdiction: return CaseContextText.text("slice.siu.form.other", "Another jurisdiction — generic structure only")
        }
    }
    /// What was read, and when (edition control of the worksheet's questions).
    public var sourceRead: String {
        switch self {
        case .californiaEFD1: return "10 CCR §2698.38(d)(9), as stated on the California Department of Insurance eFD-1 portal (cdiapps.insurance.ca.gov/crims), read 2026-12-13"
        case .otherJurisdiction: return CaseContextText.text("slice.siu.form.otherSource", "No official form read; the regulator's current form governs")
        }
    }
}

/// A filing deadline as the person entered it from the jurisdiction's rule (never computed by the app).
public nonisolated struct SIUFilingDeadline: Codable, Sendable, Equatable {
    public var dueDate: String
    public var rule: String
    public var authority: String
    public var version: String
    public var enteredBy: String
    public init(dueDate: String, rule: String, authority: String, version: String, enteredBy: String) {
        self.dueDate = dueDate; self.rule = rule; self.authority = authority; self.version = version; self.enteredBy = enteredBy
    }
}

/// The official submission's confirmation, recorded only with its evidence.
public nonisolated struct SIUFilingConfirmation: Codable, Sendable, Equatable {
    public let acknowledgment: String
    public let evidence: String
    public let recordedBy: String
    public let at: Date
}

public nonisolated struct SIUSubmission: Codable, Sendable, Equatable {
    public var form: SIUSubmissionForm
    public var allegationSource = ""
    public var allegedMisrepresentation = ""
    public var attributedTo = ""
    public var materialEffect = ""
    public var witnessesAndDocuments = ""
    public var investigationComplete: Bool?
    public var competingExplanation = ""
    public var reportingContact = ""
    public var reviewDate = ""
    public var deadline: SIUFilingDeadline?
    public private(set) var confirmation: SIUFilingConfirmation?
    public init(form: SIUSubmissionForm) { self.form = form }

    public var isFiled: Bool { confirmation != nil }

    /// Record the official submission — only with its acknowledgment (case number, confirmation) and the evidence of it.
    public mutating func recordFiling(acknowledgment: String, evidence: String, by person: String, at date: Date = Date()) throws {
        let ack = acknowledgment.trimmingCharacters(in: .whitespacesAndNewlines), ev = evidence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ack.isEmpty, !ev.isEmpty else {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.siu.filing.needed", "A submission is logged only with its acknowledgment (the confirmation or case number) and the evidence of it."))
        }
        confirmation = SIUFilingConfirmation(acknowledgment: ack, evidence: ev, recordedBy: person, at: date)
    }
}

nonisolated enum SIUSubmissionText {
    static func filingLine(_ s: SIUSubmission?) -> String {
        let label = CaseContextText.text("slice.siu.filing", "Official submission")
        guard let c = s?.confirmation else {
            return label + ": " + CaseContextText.text("slice.siu.filing.pending", "pending — no confirmation recorded")
        }
        return label + ": " + String(format: CaseContextText.text("slice.siu.filing.done", "submitted — acknowledgment %1$@ (evidence: %2$@; recorded by %3$@, %4$@)"),
                                     c.acknowledgment, c.evidence, c.recordedBy, ProcedureOutputService.day(c.at))
    }

    static func answer(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? CaseContextText.text("slice.siu.notAnswered", "not answered yet") : t
    }
}

extension SIUReferralRecord {
    /// The indicators closed by an explanation, and those still unresolved.
    public var closedIndicators: [SIUPriorClaim] { priorClaims.filter { !$0.isIndicator } }

    /// The document returned to the claims handler.
    public func returnToHandler() -> String {
        var o = "# " + CaseContextText.text("slice.siu.return.title", "Return to the claims handler") + " — \(title)\n\n"
        o += "- " + CaseContextText.text("slice.siu.claim", "Claim") + ": \(claimNumber)\n"
        o += "- " + CaseContextText.text("slice.siu.handler", "Referred by (claims handler)") + ": \(origin.originatingHandler)\n"
        o += "- " + CaseContextText.text("slice.siu.scope", "Scope") + ": \(origin.scope)\n\n"
        o += "## " + CaseContextText.text("slice.siu.searches", "Searches") + "\n"
        if searches.isEmpty { o += "_" + CaseContextText.text("procout.none", "Nothing recorded yet.") + "_\n" }
        for s in searches { o += "- \(s.kind.label): \(s.source) — \(s.date) — \(s.result)\n" }
        o += "\n## " + CaseContextText.text("slice.siu.return.closed", "Indicators closed (explained)") + "\n"
        if closedIndicators.isEmpty { o += "_" + CaseContextText.text("procout.none", "Nothing recorded yet.") + "_\n" }
        for p in closedIndicators { o += "- \(p.claimRef) — \(p.explanation ?? "")\n" }
        o += "\n## " + CaseContextText.text("slice.siu.return.open", "Indicators still unresolved (for review, not findings)") + "\n"
        if indicators.isEmpty { o += "_" + CaseContextText.text("slice.siu.return.noneOpen", "None.") + "_\n" }
        for p in indicators { o += "- \(p.claimRef)\n" }
        o += "\n## " + CaseContextText.text("slice.siu.disposition", "Disposition") + "\n"
        o += "- " + (disposition.map { scheme.label($0) } ?? CaseContextText.text("slice.siu.none", "None yet")) + "\n"
        o += "\n_" + CaseContextText.text("slice.siu.return.claimDecision", "The decision on the claim stays with the claims handler; SIU does not pay or deny it.") + "_\n"
        return o
    }

    /// The jurisdiction-specific submission worksheet (refused until a submission form is chosen).
    public func submissionWorksheet() throws -> String {
        guard let sub = submission else {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.siu.ws.none", "Choose the jurisdiction's submission form first."))
        }
        var o = "# " + CaseContextText.text("slice.siu.ws.title", "Referral submission worksheet") + " — \(title)\n\n"
        let label = String(format: CaseContextText.text("slice.siu.ws.label", "Worksheet based on %@ — not reviewed by a practitioner; check the current official form before filing."), sub.form.sourceRead)
        o += "_" + label + "_\n\n"
        o += "- " + CaseContextText.text("slice.siu.ws.form", "Form") + ": " + sub.form.label + "\n"
        o += "- " + SIUSubmissionText.filingLine(sub) + "\n"
        o += "- " + CaseContextText.text("slice.siu.claim", "Claim") + ": \(claimNumber)\n"
        o += "- " + CaseContextText.text("slice.siu.ws.contact", "Reporting contact") + ": " + SIUSubmissionText.answer(sub.reportingContact) + "\n"
        o += "- " + CaseContextText.text("slice.siu.ws.review", "Review date") + ": " + SIUSubmissionText.answer(sub.reviewDate) + "\n"
        o += "- " + deadlineLine(sub.deadline) + "\n\n"
        o += questions(sub)
        o += "\n## " + CaseContextText.text("slice.siu.ws.competing", "Competing explanation") + "\n" + SIUSubmissionText.answer(sub.competingExplanation) + "\n"
        o += "\n## " + CaseContextText.text("slice.siu.ws.index", "Evidence index") + "\n"
        var n = 0
        for s in searches { n += 1; o += "\(n). \(s.kind.label): \(s.source) — \(s.date) — \(s.result)\n" }
        for p in indicators {
            n += 1
            o += "\(n). " + CaseContextText.text("slice.siu.ws.indicator", "Unresolved indicator") + ": \(p.claimRef)\n"
        }
        if n == 0 { o += "_" + CaseContextText.text("procout.none", "Nothing recorded yet.") + "_\n" }
        return o
    }

    func deadlineLine(_ d: SIUFilingDeadline?) -> String {
        let label = CaseContextText.text("slice.siu.ws.deadline", "Filing deadline")
        guard let d else { return label + ": " + CaseContextText.text("slice.siu.ws.noDeadline", "not recorded — enter it from the jurisdiction's current rule, with its authority and version") }
        return label + ": " + String(format: CaseContextText.text("slice.siu.ws.deadlineLine", "%1$@ — %2$@ (%3$@, version %4$@; entered by %5$@)"),
                                     d.dueDate, d.rule, d.authority, d.version, d.enteredBy)
    }

    func questions(_ sub: SIUSubmission) -> String {
        var o = "## " + CaseContextText.text("slice.siu.ws.questions", "Questions and supported answers") + "\n"
        func q(_ n: Int, _ question: String, _ answer: String) { o += "\(n). **" + question + "**\n   " + answer + "\n" }
        let who = sub.allegedMisrepresentation.isEmpty && sub.attributedTo.isEmpty ? SIUSubmissionText.answer("")
            : SIUSubmissionText.answer(sub.allegedMisrepresentation) + " — " + CaseContextText.text("slice.siu.ws.by", "attributed to") + " " + SIUSubmissionText.answer(sub.attributedTo)
        let complete: String
        switch sub.investigationComplete {
        case true?: complete = CaseContextText.text("slice.siu.ws.complete", "The investigation is complete.")
        case false?: complete = CaseContextText.text("slice.siu.ws.incomplete", "The investigation is not complete.")
        case nil: complete = SIUSubmissionText.answer("")
        }
        if sub.form == .californiaEFD1 {
            // The five questions, worded as the eFD-1 portal states them (read 2026-12-13); kept in English, the form's language.
            q(1, "What facts caused the reporting party to believe insurance fraud occurred or may have occurred?", SIUSubmissionText.answer(sub.allegationSource))   // l10n-exempt: the official form's own words
            q(2, "What are the suspected misrepresentations and who it was that allegedly made them?", who)   // l10n-exempt: the official form's own words
            q(3, "How is the alleged misrepresentation(s) material, how do they affect the claim or transaction?", SIUSubmissionText.answer(sub.materialEffect))   // l10n-exempt: the official form's own words
            q(4, "Who are the pertinent witnesses to the alleged misrepresentation and what documentation exists?", SIUSubmissionText.answer(sub.witnessesAndDocuments))   // l10n-exempt: the official form's own words
            q(5, "Include a statement as to whether or not the investigation is complete.", complete)   // l10n-exempt: the official form's own words
        } else {
            q(1, CaseContextText.text("slice.siu.ws.g1", "Source of the allegation"), SIUSubmissionText.answer(sub.allegationSource))
            q(2, CaseContextText.text("slice.siu.ws.g2", "Alleged misrepresentation and the person it is attributed to"), who)
            q(3, CaseContextText.text("slice.siu.ws.g3", "Material effect on the claim"), SIUSubmissionText.answer(sub.materialEffect))
            q(4, CaseContextText.text("slice.siu.ws.g4", "Witnesses and documentation"), SIUSubmissionText.answer(sub.witnessesAndDocuments))
            q(5, CaseContextText.text("slice.siu.ws.g5", "Whether the investigation is complete"), complete)
        }
        return o
    }
}
