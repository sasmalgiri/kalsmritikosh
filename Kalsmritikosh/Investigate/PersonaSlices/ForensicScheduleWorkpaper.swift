//
//  ForensicScheduleWorkpaper.swift
//  Kalsmritikosh
//
//  Form standards §B4 (owner instructions 2026-12-12) — the tracing schedule as a reconciled workpaper an external
//  reviewer can re-add from the schedule and the cited records alone: schedule number, a stable row id, accounts, the
//  debit/credit direction (from the schedule's stated sign convention — never guessed), the matching or reversal
//  reference by row, the inclusion basis, the source and its page, the difference from each control total the source
//  states, and the preparer's and reviewer's sign-off with the signing status kept apart from the typed name. A change
//  to a pairing or a reversal invalidates the reviewer's sign-off. Conclusions are tied to the rows they rest on.
//
//  The ordinary workpaper never carries an expert's declaration. A separate expert report is offered only when an
//  expert engagement is commissioned; for England and Wales civil proceedings it follows CPR Part 35 and Practice
//  Direction 35, paragraphs 3.1–3.3, as read on 2026-12-13 from justice.gov.uk (page "last updated 1 October 2023"):
//  addressed to the court (3.1); the expert's qualifications (3.2(1)); literature and material relied on (3.2(2)); the
//  substance of material facts and instructions (3.2(3)); which facts are within the expert's own knowledge (3.2(4));
//  who carried out examinations or tests, their qualifications and whether under supervision (3.2(5)); the range of
//  opinion and reasons for the expert's own (3.2(6)); a summary of conclusions (3.2(7)); any qualification of the
//  opinion (3.2(8)); the duty statement (3.2(9)); and the statement of truth (3.3), quoted verbatim.
//

import Foundation

/// Which sign is a debit (the schedule's stated convention).
public nonisolated enum FASignConvention: String, Codable, Sendable, CaseIterable {
    case positiveIsDebit, positiveIsCredit
    public var label: String {
        switch self {
        case .positiveIsDebit: return CaseContextText.text("slice.fa.sign.debit", "Positive amounts are debits")
        case .positiveIsCredit: return CaseContextText.text("slice.fa.sign.credit", "Positive amounts are credits")
        }
    }
}

/// A total the source itself states (a statement's closing figure), with where it is stated.
public nonisolated struct FAControlTotal: Codable, Sendable, Equatable {
    public var amount: Decimal
    public var source: String
    public init(amount: Decimal, source: String) { self.amount = amount; self.source = source }
}

/// A sign-off: the typed name and role, and — separately — what evidences the signature (nil: not signed).
public nonisolated struct FASignOff: Codable, Sendable, Equatable {
    public var typedName: String
    public var role: String?
    public var signatureEvidence: String?
    public var at: Date
    public init(typedName: String, role: String? = nil, signatureEvidence: String? = nil, at: Date = Date()) {
        self.typedName = typedName; self.role = role; self.signatureEvidence = signatureEvidence; self.at = at
    }
    public var isSigned: Bool { !(signatureEvidence?.trimmingCharacters(in: .whitespaces).isEmpty ?? true) }
}

/// A conclusion tied to the rows (and records) it rests on.
public nonisolated struct FAOpinion: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public var text: String
    public var exhibits: [String]
}

/// A contributor to an expert report (PD 35 para 3.2(5)).
public nonisolated struct FAContributor: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public var name: String
    public var qualifications: String
    public var work: String
    public var underSupervision: Bool
    public init(name: String, qualifications: String, work: String, underSupervision: Bool) {
        self.name = name; self.qualifications = qualifications; self.work = work; self.underSupervision = underSupervision
    }
}

/// The forum whose rules the expert report follows.
public nonisolated enum FAExpertForum: String, Codable, Sendable, CaseIterable {
    case englandWalesPart35, other
}

/// An expert engagement — only when commissioned (who instructed, the letter of instruction).
public nonisolated struct FAExpertEngagement: Codable, Sendable, Equatable {
    public var forum: FAExpertForum
    public var instructedBy: String
    public var instructionsReference: String
    public var court: String?
    public var expertQualifications = ""
    public var materialRelied: [String] = []
    public var factsAndInstructions = ""
    public var ownKnowledge: [String] = []
    public var assumptions: [String] = []
    public var contributors: [FAContributor] = []
    public var rangeOfOpinion: String?
    public var reasonsForOwnOpinion: String?
    public var conclusionsSummary = ""
    public var qualificationOfOpinion: String?
    public var dutyConfirmed = false
    public var truthConfirmed = false
    public var signature: FASignOff?
    public init(forum: FAExpertForum, instructedBy: String, instructionsReference: String) {
        self.forum = forum; self.instructedBy = instructedBy; self.instructionsReference = instructionsReference
    }

    /// PD 35 para 3.3, verbatim (read 2026-12-13; page last updated 1 October 2023).
    public static let pd35StatementOfTruth = "I confirm that I have made clear which facts and matters referred to in this report are within my own knowledge and which are not. Those that are within my own knowledge I confirm to be true. The opinions I have expressed represent my true and complete professional opinions on the matters to which they refer. I understand that proceedings for contempt of court may be brought against anyone who makes, or causes to be made, a false statement in a document verified by a statement of truth without an honest belief in its truth."
    /// PD 35 para 3.2(9), as the statement the report must contain (wording of the paragraph, in the first person).
    public static let pd35Duty = "I understand my duty to the court, and I have complied with that duty. I am aware of the requirements of Part 35, Practice Direction 35 and the Guidance for the Instruction of Experts in Civil Claims 2014."
    public static let pd35Source = "CPR Part 35 and Practice Direction 35, paras 3.1–3.3 — justice.gov.uk, read 2026-12-13 (page last updated 1 October 2023)"
}

extension ForensicScheduleRecord {
    /// Give every line a stable row id (R1, R2 … in schedule order, never reused): kept once assigned.
    public mutating func assignRowIDs() {
        var used = Set(lines.compactMap(\.rowID))
        var next = 1
        for i in lines.indices where lines[i].rowID == nil {
            while used.contains("R\(next)") { next += 1 }
            lines[i].rowID = "R\(next)"; used.insert("R\(next)")
        }
    }

    /// The row id printed for a line (its stored id; before ids are assigned, its position).
    public func rowID(_ id: UUID) -> String {
        guard let i = lines.firstIndex(where: { $0.id == id }) else { return "—" }
        return lines[i].rowID ?? "R\(i + 1)"
    }

    /// Record a conclusion tied to its exhibits (row ids of this schedule, or cited records). Refused without exhibits
    /// or naming a row this schedule does not have.
    public mutating func addOpinion(_ text: String, exhibits: [String]) throws {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let ex = exhibits.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !t.isEmpty, !ex.isEmpty else {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.fa.opinion.needed", "A conclusion needs its text and the rows or records it rests on."))
        }
        let rows = Set(lines.indices.map { rowID(lines[$0].id) })
        if let bad = ex.first(where: { $0.range(of: #"^R\d+$"#, options: .regularExpression) != nil && !rows.contains($0) }) {
            throw PersonaWorkError.invalid(String(format: CaseContextText.text("slice.fa.opinion.badRow", "This schedule has no row %@."), bad))
        }
        opinions = (opinions ?? []) + [FAOpinion(text: t, exhibits: ex)]
    }

    /// Commission the expert report route (who instructed, the letter of instruction). Without it there is no expert report.
    public mutating func commissionExpert(forum: FAExpertForum, instructedBy: String, instructionsReference: String) throws {
        guard !instructedBy.trimmingCharacters(in: .whitespaces).isEmpty, !instructionsReference.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.fa.expert.needed", "An expert report needs who instructed the expert and the letter of instruction."))
        }
        expertEngagement = FAExpertEngagement(forum: forum, instructedBy: instructedBy, instructionsReference: instructionsReference)
    }

    /// The expert report — only when commissioned.
    public func expertReport(locale: Locale) throws -> String {
        guard let e = expertEngagement else {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.fa.expert.none", "No expert engagement is commissioned for this schedule; the workpaper carries no expert declaration."))
        }
        return FAWorkpaperText.expertReport(e, record: self, locale: locale)
    }
}

/// The workpaper's and the expert report's printed parts.
nonisolated enum FAWorkpaperText {
    static func cell(_ s: String?) -> String {
        let t = (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "—" : t.replacingOccurrences(of: "|", with: "\\|")
    }

    static func header(_ r: ForensicScheduleRecord) -> String {
        var o = "- " + CaseContextText.text("slice.fa.scheduleNo", "Schedule no.") + ": " + cell(r.scheduleNumber) + "\n"
        let sign = r.signConvention?.label ?? CaseContextText.text("slice.fa.sign.none", "Sign convention not stated — debit and credit are not shown")
        o += "- " + CaseContextText.text("slice.fa.sign", "Sign convention") + ": " + sign + "\n\n"
        return o
    }

    static func tableHead() -> String {
        let cols = [CaseContextText.text("slice.fa.col.row", "Row"), CaseContextText.text("slice.fa.col.date", "Date"),
                    CaseContextText.text("slice.fa.col.payee", "Payee"), CaseContextText.text("slice.fa.col.accounts", "Accounts"),
                    CaseContextText.text("slice.fa.col.written", "As written"), CaseContextText.text("slice.fa.col.value", "Value"),
                    CaseContextText.text("slice.fa.col.drcr", "Dr/Cr"), CaseContextText.text("slice.fa.col.match", "Match / reversal"),
                    CaseContextText.text("slice.fa.col.inTotal", "In selected total"), CaseContextText.text("slice.fa.col.source", "Source")]
        return "| " + cols.joined(separator: " | ") + " |\n|" + cols.map { _ in "---|" }.joined() + "\n"
    }

    static func direction(_ l: FAScheduleLine, _ r: ForensicScheduleRecord) -> String {
        guard let c = r.signConvention, let v = l.reading?.value, v != 0 else { return "—" }
        let debit = (v > 0) == (c == .positiveIsDebit)
        return debit ? CaseContextText.text("slice.fa.dr", "Dr") : CaseContextText.text("slice.fa.cr", "Cr")
    }

    static func match(_ l: FAScheduleLine, _ r: ForensicScheduleRecord) -> String {
        var parts: [String] = []
        if let p = l.pairedWith { parts.append(String(format: CaseContextText.text("slice.fa.pairs", "Pairs with %@"), r.rowID(p))) }
        if let o = l.reversalOf { parts.append(String(format: CaseContextText.text("slice.fa.reverses", "Reverses %@"), r.rowID(o))) }
        let by = r.lines.filter { $0.reversalOf == l.id }.map { r.rowID($0.id) }
        if !by.isEmpty { parts.append(String(format: CaseContextText.text("slice.fa.reversedBy", "Reversed by %@"), by.joined(separator: ", "))) }
        return parts.joined(separator: "; ")
    }

    static func row(_ l: FAScheduleLine, value: String, inclusion: String, in r: ForensicScheduleRecord) -> String {
        let accounts = [l.account, l.counterAccount].compactMap { $0 }.joined(separator: " → ")
        let source = l.sourcePage.map { l.sourceRef + ", " + $0 } ?? l.sourceRef
        let cells = [r.rowID(l.id), l.date, l.payee, accounts, l.amountAsWritten, value, direction(l, r), match(l, r), inclusion, source]
        return "| " + cells.map(cell).joined(separator: " | ") + " |\n"
    }

    static func controlDifferences(_ r: ForensicScheduleRecord, selected: [String: Decimal], locale: Locale) -> String {
        guard let controls = r.controlTotals, !controls.isEmpty else { return "" }
        var o = "\n## " + CaseContextText.text("slice.fa.control", "Difference from the control totals") + "\n"
        for (c, t) in controls.sorted(by: { $0.key < $1.key }) {
            let mine = selected[c] ?? 0
            let line = String(format: CaseContextText.text("slice.fa.controlLine", "%1$@: control %2$@ (%3$@) − selected %4$@ = difference %5$@"),
                              c, ForensicScheduleRecord.format(t.amount, currency: c, locale: locale), t.source,
                              ForensicScheduleRecord.format(mine, currency: c, locale: locale),
                              ForensicScheduleRecord.format(t.amount - mine, currency: c, locale: locale))
            o += "- " + line + "\n"
        }
        return o
    }

    static func conclusions(_ r: ForensicScheduleRecord) -> String {
        guard let ops = r.opinions, !ops.isEmpty else { return "" }
        var o = "\n## " + CaseContextText.text("slice.fa.conclusions", "Conclusions and the exhibits they rest on") + "\n"
        for (n, op) in ops.enumerated() {
            o += "\(n + 1). " + op.text + " — " + CaseContextText.text("slice.fa.exhibits", "exhibits") + ": " + op.exhibits.joined(separator: ", ") + "\n"
        }
        return o
    }

    static func signature(_ s: FASignOff?) -> String {
        guard let s else { return CaseContextText.text("slice.fa.notSignedOff", "not signed off") }
        var o = CaseContextText.text("slice.fa.typedName", "typed name") + ": " + s.typedName + (s.role.map { " (" + $0 + ")" } ?? "")
        o += " · " + CaseContextText.text("slice.fa.signature", "signature") + ": "
        o += s.isSigned ? CaseContextText.text("slice.fa.signed", "signed") + " — " + (s.signatureEvidence ?? "") : CaseContextText.text("slice.fa.unsigned", "not signed")
        return o + " · " + ProcedureOutputService.day(s.at)
    }

    static func signOffs(_ r: ForensicScheduleRecord) -> String {
        var o = "\n## " + CaseContextText.text("slice.fa.signoff", "Sign-off") + "\n"
        o += "- " + CaseContextText.text("slice.fa.preparer", "Prepared by") + ": " + signature(r.preparedBy) + "\n"
        o += "- " + CaseContextText.text("slice.fa.reviewer", "Reviewed by") + ": " + signature(r.reviewSignOff) + "\n"
        for old in r.invalidatedReviews ?? [] {
            o += "- " + String(format: CaseContextText.text("slice.fa.reviewInvalidated", "Review by %1$@ of %2$@ invalidated: the pairing or a reversal changed afterwards."),
                               old.typedName, ProcedureOutputService.day(old.at)) + "\n"
        }
        // Follow-up 3 — the sign-off block is kept whole on one page in the PDF and in Word.
        return "\n" + CaseReportDocumentRenderer.keptTogether(o)
    }

    static func list(_ items: [String]) -> String {
        items.isEmpty ? "- " + CaseContextText.text("procout.notRecorded", "not recorded") + "\n" : items.map { "- " + $0 + "\n" }.joined()
    }

    static func para(_ s: String?) -> String {
        let t = s?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (t.isEmpty ? CaseContextText.text("procout.notRecorded", "not recorded") : t) + "\n"
    }

    static func expertReport(_ e: FAExpertEngagement, record r: ForensicScheduleRecord, locale: Locale) -> String {
        let ew = e.forum == .englandWalesPart35
        var o = "# " + CaseContextText.text("slice.fa.expert.title", "Expert report") + " — \(r.title)\n\n"
        if ew {
            o += "_" + String(format: CaseContextText.text("slice.fa.expert.label", "Worksheet based on %@ — not reviewed by a practitioner; check the current rules and practice direction before filing."), FAExpertEngagement.pd35Source) + "_\n\n"
            o += CaseContextText.text("slice.fa.expert.toCourt", "Addressed to the court") + (e.court.map { ": " + $0 } ?? "") + "\n\n"
        }
        let signed = e.signature?.isSigned == true && e.truthConfirmed && e.dutyConfirmed
        o += "**" + CaseContextText.text("bsa.status", "Status") + ":** " + (signed ? CaseContextText.text("slice.fa.expert.signed", "Signed") : CaseContextText.text("slice.fa.expert.draft", "DRAFT — not signed")) + "\n"
        o += "- " + CaseContextText.text("slice.fa.expert.instructedBy", "Instructed by") + ": " + e.instructedBy + " — " + e.instructionsReference + "\n\n"
        o += "## " + CaseContextText.text("slice.fa.expert.q", "The expert's qualifications") + "\n" + para(e.expertQualifications)
        o += "\n## " + CaseContextText.text("slice.fa.expert.material", "Literature and other material relied on") + "\n" + list(e.materialRelied)
        o += "\n## " + CaseContextText.text("slice.fa.expert.instructions", "The substance of the material facts and instructions") + "\n" + para(e.factsAndInstructions)
        o += "\n## " + CaseContextText.text("slice.fa.expert.own", "Facts within the expert's own knowledge") + "\n" + list(e.ownKnowledge)
        o += "\n## " + CaseContextText.text("slice.fa.expert.assumptions", "Facts assumed or relied on, not within the expert's own knowledge") + "\n" + list(e.assumptions)
        o += "\n## " + CaseContextText.text("slice.fa.expert.contributors", "Who carried out examinations, tests or measurements") + "\n"
        let contributors = e.contributors.map { c in
            let sup = c.underSupervision ? CaseContextText.text("slice.fa.expert.supervised", "under the expert's supervision") : CaseContextText.text("slice.fa.expert.notSupervised", "not under the expert's supervision")
            return c.name + " (" + c.qualifications + ") — " + c.work + " — " + sup
        }
        o += list(contributors)
        o += "\n## " + CaseContextText.text("slice.fa.expert.range", "Range of opinion") + "\n" + para(e.rangeOfOpinion)
        if e.rangeOfOpinion?.isEmpty == false { o += CaseContextText.text("slice.fa.expert.reasons", "Reasons for the expert's own opinion") + ": " + para(e.reasonsForOwnOpinion) }
        o += "\n## " + CaseContextText.text("slice.fa.expert.opinions", "Opinions and the exhibits they rest on") + "\n"
        o += list((r.opinions ?? []).map { $0.text + " — " + CaseContextText.text("slice.fa.exhibits", "exhibits") + ": " + $0.exhibits.joined(separator: ", ") })
        o += "\n## " + CaseContextText.text("slice.fa.expert.summary", "Summary of conclusions") + "\n" + para(e.conclusionsSummary)
        o += "\n## " + CaseContextText.text("slice.fa.expert.qualification", "Qualification of the opinion") + "\n" + para(e.qualificationOfOpinion)
        // Follow-up 3 — the statement of truth and the expert's signature are one block kept whole on one page.
        var block = ""
        if ew {
            o += "\n## " + CaseContextText.text("slice.fa.expert.duty", "Statement of the expert's duty") + "\n"
            o += FAExpertEngagement.pd35Duty + " " + confirmed(e.dutyConfirmed) + "\n"
            block += "## " + CaseContextText.text("slice.fa.expert.truth", "Statement of truth") + "\n"
            block += FAExpertEngagement.pd35StatementOfTruth + " " + confirmed(e.truthConfirmed) + "\n\n"
        }
        block += "- " + CaseContextText.text("slice.fa.expert.signature", "Expert") + ": " + signature(e.signature) + "\n"
        return o + "\n" + CaseReportDocumentRenderer.keptTogether(block)
    }

    static func confirmed(_ yes: Bool) -> String {
        "_(" + (yes ? CaseContextText.text("slice.fa.expert.confirmed", "confirmed by the expert") : CaseContextText.text("slice.fa.expert.notConfirmed", "not yet confirmed by the expert")) + ")_"
    }
}
