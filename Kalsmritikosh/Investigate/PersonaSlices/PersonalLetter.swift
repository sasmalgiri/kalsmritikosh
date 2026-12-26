//
//  PersonalLetter.swift
//  Kalsmritikosh
//
//  Form standards §B9 (owner instructions 2026-12-12, Individual / Family):
//  • a ready-to-send complaint letter (house format, not a prescribed form): sender and contact details, date, recipient,
//    order or policy number, product, purchase date and amount when relevant, the issue, the remedy asked for, the date a
//    reply is expected, and an enclosure index built only from enclosures checked against the case now — a selected
//    enclosure that is not found is flagged and left out of the index;
//  • the private tracking record, kept apart from anything that is sent;
//  • a refund still unpaid stays outstanding whatever the other side's portal says;
//  • a family binder for a named recipient: last review date, emergency contact and where each original is kept;
//  • an explicit preview of who receives what; documents not linked to this matter are never included.
//

import Foundation

public nonisolated enum EnclosureStatus: String, Codable, Sendable {
    case unchecked, verified, missing
}

public nonisolated struct LetterEnclosure: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    /// The household document it encloses.
    public let documentID: UUID
    public var status: EnclosureStatus = .unchecked
    public var checkedBy: String?
}

public nonisolated struct ComplaintLetter: Codable, Sendable, Equatable {
    public var senderName = ""
    public var senderContact = ""
    public var recipientName = ""
    public var recipientAddress = ""
    public var date = ""
    public var reference = ""
    public var product = ""
    public var purchaseDate = ""
    public var amount = ""
    public var issue = ""
    public var remedy = ""
    public var replyBy = ""
    public var enclosures: [LetterEnclosure] = []
    /// Form standards §C — for an empty optional field, which kind of absence it is (unknown when not said).
    public var fieldAvailability: [String: CaseFieldAvailability]?
    public init() {}
}

/// A refund asked for and what has actually been paid (exact decimals, one currency).
public nonisolated struct RefundTracking: Codable, Sendable, Equatable {
    public var currency: String
    public var requested: Decimal
    public var paid: Decimal
    public init(currency: String, requested: Decimal, paid: Decimal = 0) { self.currency = currency; self.requested = requested; self.paid = paid }
    public var outstanding: Decimal { max(requested - paid, 0) }
}

public nonisolated struct FamilyBinder: Codable, Sendable, Equatable {
    public var intendedRecipient = ""
    public var lastReviewed = ""
    public var emergencyContact = ""
    public init() {}
}

nonisolated public extension PersonalDisputeRecord {
    private static func blank(_ s: String?) -> Bool { (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Select a document as an enclosure: only a document linked to this matter (an unrelated family record never is).
    mutating func enclose(_ documentID: UUID) throws {
        guard let d = documents.first(where: { $0.id == documentID }), d.linkedToDispute else {
            throw PersonaWorkError.invalid(CaseContextText.text("ind.encl.unrelated", "Only a document linked to this matter can be enclosed."))
        }
        var l = letter ?? ComplaintLetter()
        guard !l.enclosures.contains(where: { $0.documentID == documentID }) else { return }
        l.enclosures.append(LetterEnclosure(documentID: documentID))
        letter = l
    }

    /// Reconcile the selected enclosures with what the case holds and may release now.
    mutating func reconcileEnclosures(present: Set<UUID>, checkedBy: String) {
        guard var l = letter else { return }
        for i in l.enclosures.indices {
            let v = documents.first { $0.id == l.enclosures[i].documentID }?.sourceVersionID
            l.enclosures[i].status = v.map { present.contains($0) } == true ? .verified : .missing
            l.enclosures[i].checkedBy = checkedBy
        }
        letter = l
    }

    private func name(_ e: LetterEnclosure) -> String { documents.first { $0.id == e.documentID }?.name ?? "—" }
    var verifiedEnclosures: [LetterEnclosure] { (letter?.enclosures ?? []).filter { $0.status == .verified } }
    var missingEnclosures: [LetterEnclosure] { (letter?.enclosures ?? []).filter { $0.status == .missing } }

    /// What the letter still needs before it can be sent (empty: ready).
    var letterGaps: [String] {
        guard let l = letter else { return [CaseContextText.text("ind.gap.noLetter", "No letter started")] }
        var o: [String] = []
        let fields: [(String, String)] = [
            (CaseContextText.text("ind.l.sender", "Your name"), l.senderName),
            (CaseContextText.text("ind.l.contact", "Your contact details"), l.senderContact),
            (CaseContextText.text("ind.l.recipient", "Recipient"), l.recipientName),
            (CaseContextText.text("ind.l.date", "Date of the letter"), l.date),
            (CaseContextText.text("ind.l.issue", "What went wrong"), l.issue),
            (CaseContextText.text("ind.l.remedy", "What you ask for"), l.remedy.isEmpty ? remedyRequested : l.remedy),
            (CaseContextText.text("ind.l.replyBy", "Reply expected by"), l.replyBy)
        ]
        for (label, v) in fields where Self.blank(v) { o.append(String(format: CaseContextText.text("ind.gap.field", "%@ is missing"), label)) }
        let unchecked = l.enclosures.filter { $0.status == .unchecked }.count
        if unchecked > 0 { o.append(String(format: CaseContextText.text("ind.gap.unchecked", "%lld enclosure(s) not yet checked"), unchecked)) }
        return o
    }

    /// The ready-to-send letter (house format). Refused while a required detail is missing or an enclosure is unchecked;
    /// the enclosure index lists only the enclosures verified in the case, numbered.
    func readyToSendLetter() throws -> String {
        let gaps = letterGaps
        guard gaps.isEmpty, let l = letter else { throw PersonaWorkError.invalid(gaps.joined(separator: "; ")) }
        var o = "# \(l.senderName)\n\n\(l.senderContact)\n\n\(l.date)\n\n**\(l.recipientName)**\n"
        if !l.recipientAddress.isEmpty { o += "\(l.recipientAddress)\n" }
        o += "\n"
        if !l.reference.isEmpty { o += "**" + CaseContextText.text("ind.l.reference", "Order or policy number") + ":** \(l.reference)\n\n" }
        var facts: [String] = []
        if !l.product.isEmpty { facts.append(CaseContextText.text("ind.l.product", "Product or service") + ": \(l.product)") }
        if !l.purchaseDate.isEmpty { facts.append(CaseContextText.text("ind.l.purchaseDate", "Bought on") + ": \(l.purchaseDate)") }
        if !l.amount.isEmpty { facts.append(CaseContextText.text("ind.l.amount", "Amount") + ": \(l.amount)") }
        for f in facts { o += "- \(f)\n" }
        if !facts.isEmpty { o += "\n" }
        o += "**" + CaseContextText.text("ind.l.issue", "What went wrong") + "**\n\n\(l.issue)\n\n"
        o += "**" + CaseContextText.text("ind.l.remedy", "What you ask for") + "**\n\n\(l.remedy.isEmpty ? remedyRequested : l.remedy)\n\n"
        // Follow-up 3 — the closing and the sender's name stay together on one page.
        let closing = String(format: CaseContextText.text("ind.l.replyLine", "Please reply by %@."), l.replyBy) + "\n\n\(l.senderName)\n"
        o += CaseReportDocumentRenderer.keptTogether(closing)
        let enclosed = verifiedEnclosures
        if !enclosed.isEmpty {
            o += "\n## " + String(format: CaseContextText.text("ind.l.enclosures", "Enclosures (%lld)"), enclosed.count) + "\n"
            for (n, e) in enclosed.enumerated() { o += "\(n + 1). \(name(e))\n" }
        }
        return o
    }

    /// Who receives what, before anything is issued: the recipient, the enclosures that go, those that do not and why,
    /// and how many unrelated family documents are left out.
    func recipientPreview() -> String {
        let l = letter ?? ComplaintLetter()
        var o = "## " + CaseContextText.text("ind.preview.title", "Before you send") + "\n\n"
        o += "- " + CaseContextText.text("ind.preview.to", "Goes to") + ": " + (Self.blank(l.recipientName) ? "—" : l.recipientName)
        o += (l.recipientAddress.isEmpty ? "" : ", \(l.recipientAddress)") + "\n"
        for e in verifiedEnclosures { o += "- " + CaseContextText.text("ind.preview.encloses", "Encloses") + ": \(name(e))\n" }
        for e in missingEnclosures {
            o += "- " + String(format: CaseContextText.text("ind.preview.missing", "Not enclosed: %@ — not found in the case"), name(e)) + "\n"
        }
        let unrelated = documents.filter { !$0.linkedToDispute }.count
        if unrelated > 0 {
            o += "- " + String(format: CaseContextText.text("ind.preview.unrelated", "%lld family document(s) not linked to this matter are left out"), unrelated) + "\n"
        }
        return o
    }

    /// The private record — for the person only, never sent.
    func trackingRecord() -> String {
        var o = "# " + CaseContextText.text("ind.track.title", "Private tracking record — not for sending") + " — \(title)\n\n"
        o += "- " + CaseContextText.text("slice.ind.with", "With") + ": \(counterparty)\n"
        if let r = externalReference { o += "- " + CaseContextText.text("slice.ind.reference", "Their reference") + ": \(r)\n" }
        if let p = replyPromisedBy { o += "- " + CaseContextText.text("slice.ind.promised", "Reply promised by") + ": \(p)\n" }
        o += "- " + CaseContextText.text("slice.ind.theirStatus", "Their status") + ": \(externalState.label)\n"
        o += "- " + CaseContextText.text("slice.ind.myOutcome", "What actually happened for me") + ": \(personalOutcome.label)" + (actualResult.map { " — \($0)" } ?? "") + "\n"
        if let line = refundLine { o += "- \(line)\n" }
        let fields = CaseIssuedFields.table(fieldRecords)
        if !fields.isEmpty { o += "\n## " + CaseContextText.text("ind.track.fields", "The letter's details and where they come from") + "\n\n" + fields }
        for e in missingEnclosures {
            o += "- " + String(format: CaseContextText.text("ind.preview.missing", "Not enclosed: %@ — not found in the case"), name(e)) + "\n"
        }
        if !papersSent.isEmpty {
            o += "\n## " + CaseContextText.text("slice.ind.papers", "Papers sent") + "\n"
            for p in papersSent { o += "- \(p.name) — \(p.sentOn), \(p.via)\n" }
        }
        return o + PersonaSliceText.decisions(decisions)
    }

    /// "Refund outstanding: …" while any part is unpaid — whatever the other side's status says.
    var refundLine: String? {
        guard let r = refund, r.outstanding > 0 else { return nil }
        let amount = NSDecimalNumber(decimal: r.outstanding).stringValue
        return String(format: CaseContextText.text("ind.refund.outstanding", "Refund outstanding: %1$@ %2$@"), r.currency, amount)
    }

    /// The family binder for its named recipient: last review, emergency contact, and where each original is kept. Only
    /// the documents put in the binder appear.
    func binderDocument() throws -> String {
        guard let b = binder, !Self.blank(b.intendedRecipient), !Self.blank(b.lastReviewed), !Self.blank(b.emergencyContact) else {
            throw PersonaWorkError.invalid(CaseContextText.text("ind.binder.needed", "Name the binder's recipient, its last review date and the emergency contact."))
        }
        var o = "# " + String(format: CaseContextText.text("ind.binder.title", "Family binder — for %@"), b.intendedRecipient) + "\n\n"
        o += "- " + CaseContextText.text("ind.binder.reviewed", "Last reviewed") + ": \(b.lastReviewed)\n"
        o += "- " + CaseContextText.text("ind.binder.emergency", "Emergency contact") + ": \(b.emergencyContact)\n\n"
        o += "## " + CaseContextText.text("ind.binder.documents", "Documents and where the originals are") + "\n"
        for d in documents where d.inBinder == true {
            let original = d.originalLocation.flatMap { Self.blank($0) ? nil : $0 } ?? CaseContextText.text("ind.binder.noOriginal", "where the original is: not recorded")
            o += "- \(d.name) (\(d.member)) — \(original)\n"
        }
        return o
    }
}
