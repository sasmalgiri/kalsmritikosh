//
//  PersonaSliceFieldRecords.swift
//  Kalsmritikosh
//
//  Form standards §C follow-up 2 (owner instructions 2026-12-12) — every persona slice output declares its material fields
//  through the shared field layer (CaseFieldRecord): the value, where it came from (a case document, a typed entry, the
//  source as quoted), where in it (the locator), who supplied it, what is uncertain about it, and whether it was supplied,
//  derived, translated or approved — or, with no value, that it is unknown. A protected source's identity is never a field
//  value (the journalist's fields carry the public attribution only). PersonaWorkStore.issue records the fields of the
//  output being issued in its manifest; nothing here is printed in a recipient's document.
//

import Foundation

extension CaseIssuedFields {
    /// A field typed or recorded on the work: an empty value is no value (unknown unless `absent` says otherwise).
    static func typed(_ field: String, _ value: String?, origin: CaseFieldOrigin = .supplied, source: String? = nil, locator: String? = nil,
                      author: String? = nil, uncertainty: String? = nil, absent: CaseFieldAvailability = .unknown) -> CaseFieldRecord {
        let v = value.flatMap { s -> String? in let t = s.trimmingCharacters(in: .whitespacesAndNewlines); return t.isEmpty ? nil : t }
        return CaseFieldRecord(field: field, value: v, availability: v == nil ? absent : .known, origin: origin, source: source,
                               locator: locator, author: author, uncertainty: uncertainty)
    }

    static func blank(_ s: String?) -> String? {
        let t = s?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return t.isEmpty ? nil : t
    }

    /// Where a value rests: a linked case document, or a reference typed by hand.
    static func sourceKind(_ linked: Bool) -> String {
        linked ? CaseContextText.text("field.src.document", "Case document") : CaseContextText.text("field.src.typed", "Typed by hand — no case document linked")
    }

    static var notSigned: String { CaseContextText.text("field.unc.notSigned", "Typed name only — not signed") }
}

// MARK: - Lawyer

extension PrivilegeReview {
    public func fieldRecords(for templateID: String) -> [CaseFieldRecord] {
        templateID == "law.bsa63" ? certificateFields : logFields
    }

    var logFields: [CaseFieldRecord] {
        var o = [CaseIssuedFields.typed("log.scheme", scheme.label, origin: .supplied)]
        for (n, i) in items.enumerated() {
            let key = "log.\(n + 1)"
            let src = CaseIssuedFields.sourceKind(i.sourceVersionID != nil)
            let locator = i.controlNumber ?? i.documentName
            let flag = i.furtherReview ? CaseContextText.text("field.unc.furtherReview", "Flagged for further review") : nil
            o.append(CaseIssuedFields.typed(key + ".document", i.documentName, source: src, locator: locator))
            o.append(CaseIssuedFields.typed(key + ".classification", i.classification, source: src, locator: locator, author: i.reviewedBy, uncertainty: flag))
            o.append(CaseIssuedFields.typed(key + ".date", i.documentDate, source: src, locator: locator))
            o.append(CaseIssuedFields.typed(key + ".author", i.author, source: src, locator: locator))
            o.append(CaseIssuedFields.typed(key + ".description", i.neutralDescription ?? i.reason, source: src, locator: locator, author: i.reviewedBy))
        }
        return o
    }

    var certificateFields: [CaseFieldRecord] {
        var o: [CaseFieldRecord] = []
        for (n, c) in (certificates ?? []).enumerated() {
            let key = "bsa.\(n + 1)"
            o.append(CaseIssuedFields.typed(key + ".record", c.record))
            for (name, p) in [("partA", c.partA), ("partB", c.partB)] {
                let signed = CaseIssuedFields.blank(p.signatureEvidence) == nil ? CaseIssuedFields.notSigned : nil
                o.append(CaseIssuedFields.typed("\(key).\(name).device", p.deviceOrSource, author: CaseIssuedFields.blank(p.suppliedBy)))
                o.append(CaseIssuedFields.typed("\(key).\(name).hash", p.hashValue, source: CaseIssuedFields.blank(p.hashAlgorithm),
                                                author: CaseIssuedFields.blank(p.suppliedBy)))
                o.append(CaseIssuedFields.typed("\(key).\(name).signedBy", p.signedBy, source: CaseIssuedFields.blank(p.signatureEvidence),
                                                locator: CaseIssuedFields.blank(p.signedAt), uncertainty: signed))
            }
        }
        return o
    }
}

// MARK: - HR / compliance

extension WorkplaceProcessRecord {
    public func fieldRecords(for templateID: String) -> [CaseFieldRecord] {
        var o = [CaseIssuedFields.typed("standard", standard.label), CaseIssuedFields.typed("mandate", mandate),
                 CaseIssuedFields.typed("method", method)]
        if templateID == "hr.process" {
            for (n, e) in events.enumerated() {
                o.append(CaseIssuedFields.typed("event.\(n + 1)", e.summary, source: e.authorityEvidence, author: e.recordedBy, uncertainty: e.independence))
            }
            return o
        }
        if templateID == "hr.summary" { o.append(CaseIssuedFields.typed("summary.recipient", summaryRecipient)) }
        let approver = decisions.last { $0.kind == .approved }?.decidedBy
        for (n, a) in allegations.enumerated() {
            let key = "allegation.\(n + 1)"
            let response = a.response == .responded ? nil : CaseContextText.text("field.unc.response", "No response from the respondent recorded")
            let refs = (a.evidenceRefs ?? []).joined(separator: "; ")
            o.append(CaseIssuedFields.typed(key + ".allegation", a.allegation))
            o.append(CaseIssuedFields.typed(key + ".outcome", a.outcome?.label, origin: approver == nil ? .supplied : .approved,
                                            locator: refs.isEmpty ? nil : refs, author: approver, uncertainty: response))
            o.append(CaseIssuedFields.typed(key + ".reasoning", a.reasoning, origin: .derived, locator: refs.isEmpty ? nil : refs))
        }
        return o
    }
}

// MARK: - Forensic accountant

extension ForensicScheduleRecord {
    public func fieldRecords(for templateID: String) -> [CaseFieldRecord] {
        templateID == "fa.expertReport" ? expertFields : scheduleFields
    }

    var scheduleFields: [CaseFieldRecord] {
        var o = [CaseIssuedFields.typed("schedule.number", scheduleNumber)]
        let noCurrency = CaseContextText.text("field.unc.noCurrency", "No currency stated in the source")
        for (n, l) in lines.enumerated() {
            let key = "line." + (l.rowID ?? "\(n + 1)")
            let src = CaseIssuedFields.sourceKind(l.sourceVersionID != nil) + " — " + l.sourceRef
            let locator = CaseIssuedFields.blank(l.sourcePage)
            o.append(CaseIssuedFields.typed(key + ".date", l.date, source: src, locator: locator))
            o.append(CaseIssuedFields.typed(key + ".payee", l.payee, source: src, locator: locator))
            o.append(CaseIssuedFields.typed(key + ".amount", l.amountAsWritten, source: src, locator: locator,
                                            uncertainty: l.statedCurrency == nil ? noCurrency : nil))
        }
        for (k, t) in (controlTotals ?? [:]).sorted(by: { $0.key < $1.key }) {
            o.append(CaseIssuedFields.typed("control." + k, NSDecimalNumber(decimal: t.amount).stringValue, source: t.source))
        }
        o.append(signOff("signoff.preparer", preparedBy))
        o.append(signOff("signoff.reviewer", reviewSignOff))
        return o
    }

    var expertFields: [CaseFieldRecord] {
        guard let e = expertEngagement else { return [] }
        var o = [CaseIssuedFields.typed("expert.instructedBy", e.instructedBy, source: CaseIssuedFields.blank(e.instructionsReference)),
                 CaseIssuedFields.typed("expert.court", e.court, absent: e.forum == .englandWalesPart35 ? .unknown : .inapplicable),
                 CaseIssuedFields.typed("expert.conclusions", e.conclusionsSummary, origin: .derived, author: e.signature?.typedName)]
        for (n, op) in (opinions ?? []).enumerated() {
            o.append(CaseIssuedFields.typed("expert.opinion.\(n + 1)", op.text, origin: .derived, locator: op.exhibits.joined(separator: ", "),
                                            author: e.signature?.typedName))
        }
        o.append(signOff("expert.signature", e.signature))
        return o
    }

    func signOff(_ key: String, _ s: FASignOff?) -> CaseFieldRecord {
        CaseIssuedFields.typed(key, s?.typedName, source: s?.signatureEvidence, author: s?.typedName,
                               uncertainty: s.map { $0.isSigned ? nil : CaseIssuedFields.notSigned } ?? nil)
    }
}

// MARK: - SIU

extension SIUReferralRecord {
    public func fieldRecords(for templateID: String) -> [CaseFieldRecord] {
        if templateID == "siu.submission" { return submissionFields }
        let handler = CaseIssuedFields.blank(origin.originatingHandler)
        var o = [CaseIssuedFields.typed("claim.number", claimNumber, author: handler),
                 CaseIssuedFields.typed("referral.handler", origin.originatingHandler),
                 CaseIssuedFields.typed("referral.date", origin.referredOn, author: handler),
                 CaseIssuedFields.typed("referral.scope", origin.scope, author: handler),
                 CaseIssuedFields.typed("claim.statusAsReported", claimStatusAsReported, source: handler,
                                        uncertainty: CaseContextText.text("field.unc.asReported", "As reported, not verified")),
                 CaseIssuedFields.typed("disposition", disposition?.label, origin: isApproved ? .approved : .supplied)]
        for (n, s) in searches.enumerated() {
            o.append(CaseIssuedFields.typed("search.\(n + 1)", s.result, source: s.source, locator: s.date, author: s.authority))
        }
        return o
    }

    var submissionFields: [CaseFieldRecord] {
        guard let s = submission else { return [] }
        var o = [CaseIssuedFields.typed("submission.form", s.form.label, source: s.form.sourceRead),
                 CaseIssuedFields.typed("submission.allegationSource", s.allegationSource),
                 CaseIssuedFields.typed("submission.misrepresentation", s.allegedMisrepresentation),
                 CaseIssuedFields.typed("submission.attributedTo", s.attributedTo),
                 CaseIssuedFields.typed("submission.materialEffect", s.materialEffect),
                 CaseIssuedFields.typed("submission.witnessesAndDocuments", s.witnessesAndDocuments),
                 CaseIssuedFields.typed("submission.contact", s.reportingContact)]
        if let d = s.deadline {
            o.append(CaseIssuedFields.typed("submission.deadline", d.dueDate, source: d.authority + " · " + d.rule, locator: d.version, author: d.enteredBy))
        } else {
            o.append(CaseIssuedFields.typed("submission.deadline", nil))
        }
        if let c = s.confirmation {
            o.append(CaseIssuedFields.typed("submission.acknowledgment", c.acknowledgment, source: c.evidence, author: c.recordedBy))
        }
        return o
    }
}

// MARK: - Journalist

extension FactCheckStory {
    public func fieldRecords(for templateID: String) -> [CaseFieldRecord] {
        switch templateID {
        case "jrn.correction": return correctionFields
        case "jrn.history": return publicationFields
        default: return claimFields
        }
    }

    /// Each claim with its status and the PUBLIC attribution of its sources (never an identity).
    var claimFields: [CaseFieldRecord] {
        let notVerified = CaseContextText.text("field.unc.notVerified", "Not verified as worded")
        return claims.enumerated().map { n, c in
            let attributions = c.sourceIDs.compactMap { id in sources.first { $0.id == id }?.publicAttribution }.joined(separator: "; ")
            return CaseIssuedFields.typed("claim.\(n + 1)", c.wording, source: attributions.isEmpty ? nil : attributions,
                                          uncertainty: c.status == .verified ? nil : notVerified)
        }
    }

    var correctionFields: [CaseFieldRecord] {
        var o = [CaseIssuedFields.typed("policy", outletPolicy.map { "\($0.name) \($0.version)" })]
        for (n, c) in (corrections ?? []).enumerated() {
            let key = "correction.\(n + 1)"
            o.append(CaseIssuedFields.typed(key + ".original", c.originalWording, source: c.grounds))
            o.append(CaseIssuedFields.typed(key + ".corrected", c.correctedWording, origin: .approved, source: c.grounds, locator: c.correctedAt,
                                            author: c.approvedBy, absent: .inapplicable))
        }
        return o
    }

    /// Not yet published: one field saying so (not applicable), never an empty declaration.
    var publicationFields: [CaseFieldRecord] {
        let list = publications ?? []
        guard !list.isEmpty else { return [CaseIssuedFields.typed("publication", nil, absent: .inapplicable)] }
        return list.enumerated().map { n, p in
            CaseIssuedFields.typed("publication.\(n + 1)", p.outlet + ", " + p.publishedAt, origin: .supplied, source: "SHA-256 " + p.sha256,
                                   locator: p.location, author: p.recordedBy)
        }
    }
}

// MARK: - Researcher / historian

extension ArchivalResearch {
    public func fieldRecords(for templateID: String) -> [CaseFieldRecord] {
        var o: [CaseFieldRecord] = []
        for (n, i) in items.enumerated() {
            let key = "item.\(n + 1)"
            let shelf = [i.shelfMark, i.folio].compactMap(CaseIssuedFields.blank).joined(separator: ", ")
            let unsure = i.uncertain.isEmpty ? nil
                : String(format: CaseContextText.text("field.unc.readings", "%lld uncertain reading(s) in the transcription"), i.uncertain.count)
            o.append(CaseIssuedFields.typed(key + ".repository", i.repository, locator: shelf.isEmpty ? nil : shelf))
            o.append(CaseIssuedFields.typed(key + ".collection", i.locator?.collection, source: CaseIssuedFields.blank(i.repository)))
            o.append(CaseIssuedFields.typed(key + ".box", i.locator?.box, source: CaseIssuedFields.blank(i.repository)))
            o.append(CaseIssuedFields.typed(key + ".transcription", i.transcription, source: CaseIssuedFields.blank(i.citation),
                                            locator: shelf.isEmpty ? nil : shelf, uncertainty: unsure))
            o.append(CaseIssuedFields.typed(key + ".interpretation", i.interpretation, origin: .derived, source: CaseIssuedFields.blank(i.citation)))
        }
        return o
    }
}

// MARK: - Genealogist

extension GenealogyProofFile {
    public func fieldRecords(for templateID: String) -> [CaseFieldRecord] {
        var o = [CaseIssuedFields.typed("question", question)]
        let normalised = CaseContextText.text("field.unc.normalised", "Normalised from the record as written")
        for (n, e) in events.enumerated() {
            let key = "event.\(n + 1)"
            o.append(CaseFieldRecord(field: key + ".date", value: CaseIssuedFields.blank(e.date.normalized ?? e.date.asWritten),
                                     origin: e.date.normalized == nil ? .supplied : .derived, source: CaseIssuedFields.blank(e.source),
                                     uncertainty: e.date.normalized == nil ? nil : normalised, officialTerm: CaseIssuedFields.blank(e.date.asWritten)))
            o.append(CaseFieldRecord(field: key + ".place", value: CaseIssuedFields.blank(e.place.normalized ?? e.place.asWritten),
                                     origin: e.place.normalized == nil ? .supplied : .derived, source: CaseIssuedFields.blank(e.source),
                                     locator: e.place.historicalJurisdiction, officialTerm: CaseIssuedFields.blank(e.place.asWritten)))
        }
        for (n, s) in log.enumerated() {
            o.append(CaseIssuedFields.typed("search.\(n + 1)", s.result, source: CaseIssuedFields.blank(s.repository),
                                            locator: CaseIssuedFields.blank(s.source), uncertainty: s.coverage))
        }
        let unresolved = CaseContextText.text("field.unc.unresolved", "Conflict not resolved")
        for (n, c) in conflicts.enumerated() {
            o.append(CaseIssuedFields.typed("conflict.\(n + 1)", c.resolution, origin: .derived, source: CaseIssuedFields.blank(c.evidence),
                                            uncertainty: c.isResolved ? nil : unresolved))
        }
        o.append(CaseIssuedFields.typed("conclusion", proof?.conclusion, origin: .derived))
        return o
    }
}

// MARK: - Individual / family

extension PersonalDisputeRecord {
    public func fieldRecords(for templateID: String) -> [CaseFieldRecord] {
        switch templateID {
        case "ind.letter": return fieldRecords
        case "ind.tracking": return fieldRecords + disputeFields
        case "ind.binder": return binderFields
        default: return disputeFields
        }
    }

    var disputeFields: [CaseFieldRecord] {
        [CaseIssuedFields.typed("dispute.counterparty", counterparty),
         CaseIssuedFields.typed("dispute.remedy", remedyRequested),
         CaseIssuedFields.typed("dispute.theirReference", externalReference, source: counterparty),
         CaseIssuedFields.typed("dispute.replyPromisedBy", replyPromisedBy, source: counterparty),
         CaseIssuedFields.typed("dispute.theirStatus", externalState.label, source: counterparty),
         CaseIssuedFields.typed("dispute.myOutcome", personalOutcome.label + (actualResult.map { " — \($0)" } ?? ""))]
    }

    var binderFields: [CaseFieldRecord] {
        var o = [CaseIssuedFields.typed("binder.recipient", binder?.intendedRecipient),
                 CaseIssuedFields.typed("binder.lastReviewed", binder?.lastReviewed),
                 CaseIssuedFields.typed("binder.emergencyContact", binder?.emergencyContact)]
        for (n, d) in documents.filter({ $0.inBinder == true }).enumerated() {
            o.append(CaseIssuedFields.typed("binder.document.\(n + 1)", d.name, source: CaseIssuedFields.sourceKind(d.sourceVersionID != nil),
                                            locator: d.originalLocation, author: CaseIssuedFields.blank(d.member)))
        }
        return o
    }
}
