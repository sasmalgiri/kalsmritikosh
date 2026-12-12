//
//  LawyerPrivilegeReview.swift
//  Kalsmritikosh
//
//  CS5 slice 2 (Deep Engineering §5, Lawyer) — the existing privilege log is FRCP-oriented (attorney–client / work
//  product codes); its saved records keep those historical US meanings. A NEW matter chooses a review scheme that fits
//  its jurisdiction (from the case's context: the United States → the FRCP scheme; India → the India pilot scheme;
//  anywhere else → a general scheme that claims no country's rule). The review puts document preview, classification,
//  reason, a further-review flag and save-and-advance together. An email can have one attachment withheld and a
//  restricted recipient; the outgoing redacted copy is validated (nothing withheld or restricted is left in it).
//

import Foundation

public nonisolated enum PrivilegeReviewScheme: String, Codable, Sendable, CaseIterable {
    /// The historical scheme of the existing privilege log (US, FRCP 26(b)(5)): AC / WP / AC-WP / Other.
    case usFRCP
    /// India pilot: lawyer–client professional communications and material prepared for the litigation (not validated).
    case indiaPilot
    /// No country's rule claimed: confidential, withheld for legal advice, not privileged.
    case general

    /// The scheme a NEW matter uses, from its country (never from the Mac's region).
    public static func forNewMatter(country: String?) -> PrivilegeReviewScheme {
        switch country {
        case "US": return .usFRCP
        case "IN": return .indiaPilot
        default: return .general
        }
    }

    /// The stable classification ids this scheme offers (stored), each with its words.
    public var classifications: [(id: String, label: String)] {
        switch self {
        case .usFRCP:
            return PrivilegeBasis.allCases.map { ($0.code, $0.label) }
        case .indiaPilot:
            return [("in.professional", CaseContextText.text("slice.law.in.professional", "Lawyer–client professional communication")),
                    ("in.litigation", CaseContextText.text("slice.law.in.litigation", "Prepared for the litigation")),
                    ("in.settlement", CaseContextText.text("slice.law.in.settlement", "Settlement communication (without prejudice)")),
                    ("none", CaseContextText.text("slice.law.none", "Not withheld"))]
        case .general:
            return [("gen.legalAdvice", CaseContextText.text("slice.law.gen.advice", "Withheld: legal advice")),
                    ("gen.confidential", CaseContextText.text("slice.law.gen.confidential", "Confidential — not claimed as privileged")),
                    ("none", CaseContextText.text("slice.law.none", "Not withheld"))]
        }
    }

    public var label: String {
        switch self {
        case .usFRCP: return CaseContextText.text("slice.law.scheme.us", "United States — FRCP 26(b)(5) privilege log")
        case .indiaPilot: return CaseContextText.text("slice.law.scheme.in", "India — pilot review scheme (not yet reviewed by a practitioner)")
        case .general: return CaseContextText.text("slice.law.scheme.general", "General review — no country's privilege rule applied")
        }
    }

    public func isWithheld(_ classification: String) -> Bool { classification != "none" }
}

public nonisolated struct PrivilegeAttachment: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public var name: String
    public var classification: String
    public var reason: String
    public init(name: String, classification: String, reason: String) { self.name = name; self.classification = classification; self.reason = reason }
}

public nonisolated struct PrivilegeRecipient: Codable, Sendable, Equatable {
    public var name: String
    /// A recipient whose identity is withheld from the outgoing copy.
    public var restricted: Bool
    public init(name: String, restricted: Bool) { self.name = name; self.restricted = restricted }
}

/// One document under review.
public nonisolated struct PrivilegeReviewItem: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public var sourceVersionID: UUID?
    public var documentName: String
    /// What the reviewer sees beside the form (an excerpt of the document as received).
    public var preview: String
    public var classification: String?
    public var reason: String
    public var furtherReview: Bool
    public var recipients: [PrivilegeRecipient]
    public var attachments: [PrivilegeAttachment]
    public var reviewedBy: String?
    // Form standards §B2 (2026-12-12) — the log's original metadata, kept through the review (all optional, so a review
    // saved before them reads unchanged): the document's date, type, author and role, copy recipients, control (Bates)
    // number, a neutral description (what the document is, never what it says), its disposition and related documents,
    // and the entry of the saved log it was migrated from.
    public var documentDate: String?
    public var documentType: String?
    public var author: String?
    public var authorRole: String?
    public var cc: [PrivilegeRecipient]?
    public var controlNumber: String?
    public var neutralDescription: String?
    public var disposition: PrivilegeDisposition?
    public var relatedDocuments: [String]?
    public var migratedFrom: UUID?
    public init(sourceVersionID: UUID? = nil, documentName: String, preview: String, recipients: [PrivilegeRecipient] = [], attachments: [PrivilegeAttachment] = []) {
        self.sourceVersionID = sourceVersionID; self.documentName = documentName; self.preview = preview
        self.classification = nil; self.reason = ""; self.furtherReview = false; self.recipients = recipients; self.attachments = attachments
    }
}

/// The outgoing redacted copy and its validation.
public nonisolated struct PrivilegeRedactedCopy: Codable, Sendable, Equatable {
    public let itemID: UUID
    public let text: String
    public let sha256: String
    /// The withheld attachments and restricted recipients that must not appear.
    public let checkedTerms: [String]
    public let leaks: [String]
    public var validated: Bool { leaks.isEmpty }
}

public nonisolated struct PrivilegeReview: PersonaCaseWork, Equatable {
    public static let studio = "cs5.lawyer.privilegeReview"
    public static let personaID = "com.kalsmritikosh.persona.lawyer"
    public static let jobID = "law.privilege"
    public var id = UUID()
    public let caseID: UUID
    public var title: String
    public let scheme: PrivilegeReviewScheme
    public var items: [PrivilegeReviewItem]
    public var cursor: Int
    public var redactedCopies: [PrivilegeRedactedCopy]
    public var decisions: [PersonaDecision]
    /// Form standards §B2 — the columns the printed log shows, in order (nil: every column).
    public var columns: [PrivilegeLogColumn]?
    /// Form standards §B2 — categories agreed for this matter (with whom, when), offered beside the scheme's own.
    public var agreedCategories: [PrivilegeAgreedCategory]?
    /// Form standards §B2 — India: electronic-record certificate worksheets (Bharatiya Sakshya Adhiniyam, s.63 Schedule).
    public var certificates: [BSAElectronicRecordCertificate]?

    public init(caseID: UUID, title: String, scheme: PrivilegeReviewScheme, items: [PrivilegeReviewItem]) {
        self.caseID = caseID; self.title = title; self.scheme = scheme; self.items = items; self.cursor = 0
        self.redactedCopies = []; self.decisions = []
    }

    /// A saved FRCP privilege log keeps its historical US meanings: each entry's AC/WP code under the US scheme. Form
    /// standards §B2 — and every field of the entry: date, type, author, recipients, CC, control number and the
    /// description (as the neutral description), each in its own field (`reconcile(with:)` accounts for every one).
    public static func fromSavedLog(_ log: PrivilegeLog, caseID: UUID) -> PrivilegeReview {
        var r = PrivilegeReview(caseID: caseID, title: log.title, scheme: .usFRCP, items: log.entries.map(Self.migrated))
        r.cursor = r.items.count
        return r
    }

    static func people(_ s: String) -> [PrivilegeRecipient] {
        s.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map { PrivilegeRecipient(name: $0, restricted: false) }
    }

    static func migrated(_ e: PLEntry) -> PrivilegeReviewItem {
        var i = PrivilegeReviewItem(documentName: e.bates.isEmpty ? e.docType : e.bates, preview: e.descriptionText, recipients: people(e.recipients))
        i.classification = e.privilege.code; i.reason = e.descriptionText
        i.documentDate = PrivilegeLogColumn.blankToNil(e.date); i.documentType = PrivilegeLogColumn.blankToNil(e.docType)
        i.author = PrivilegeLogColumn.blankToNil(e.author); i.cc = people(e.cc)
        i.controlNumber = PrivilegeLogColumn.blankToNil(e.bates); i.neutralDescription = PrivilegeLogColumn.blankToNil(e.descriptionText)
        i.disposition = .withheldInFull; i.migratedFrom = e.id
        return i
    }

    /// The classifications this matter offers: the scheme's own, then the categories agreed for the matter.
    public var classifications: [(id: String, label: String)] {
        let agreed = (agreedCategories ?? []).map { (id: $0.id, label: $0.label) }
        let base = scheme.classifications
        guard let none = base.firstIndex(where: { $0.id == "none" }) else { return base + agreed }
        var out = base
        out.insert(contentsOf: agreed, at: none)
        return out
    }

    public func label(of classification: String?) -> String? { classifications.first { $0.id == classification }?.label }

    /// Classify the current document with its reason and further-review flag, then move to the next (save-and-advance).
    /// Refused without a classification this scheme offers, or without a reason for a withheld document.
    public mutating func classifyAndAdvance(classification: String, reason: String, furtherReview: Bool, by reviewer: String) throws {
        guard items.indices.contains(cursor) else { throw PersonaWorkError.invalid(CaseContextText.text("slice.law.done", "Every document is classified.")) }
        guard classifications.contains(where: { $0.id == classification }) else {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.law.badCode", "That classification is not part of this matter's review scheme."))
        }
        let r = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        if scheme.isWithheld(classification), r.isEmpty { throw PersonaWorkError.reasonRequired }
        for a in items[cursor].attachments where scheme.isWithheld(a.classification) && a.reason.trimmingCharacters(in: .whitespaces).isEmpty {
            throw PersonaWorkError.invalid(String(format: CaseContextText.text("slice.law.attachmentReason", "Give the reason the attachment “%@” is withheld."), a.name))
        }
        items[cursor].classification = classification
        items[cursor].reason = r
        items[cursor].furtherReview = furtherReview
        items[cursor].reviewedBy = reviewer
        cursor += 1
    }

    /// Build and validate the outgoing copy of an item: withheld attachments and restricted recipients are removed and
    /// the result is checked for each of them.
    public mutating func redactedCopy(of itemID: UUID, original: String) throws -> PrivilegeRedactedCopy {
        guard let item = items.first(where: { $0.id == itemID }) else { throw PersonaWorkError.notFound }
        let terms = item.attachments.filter { scheme.isWithheld($0.classification) }.map(\.name) + item.recipients.filter(\.restricted).map(\.name)
        let redacted = PIIRedactor().redact(original, policy: RedactionPolicy(redactEmails: false, redactPhones: false, customTerms: terms, token: "[WITHHELD]")).redactedText
        let leaks = RedactionVerifier().leaks(in: redacted, protectedTerms: terms, artifact: "outgoing copy").map(\.term)
        let copy = PrivilegeRedactedCopy(itemID: itemID, text: redacted, sha256: StudioRecordRepository.sha256(Data(redacted.utf8)), checkedTerms: terms, leaks: leaks)
        redactedCopies.removeAll { $0.itemID == itemID }
        redactedCopies.append(copy)
        return copy
    }

    /// A_RESULT leftover (a), owner 2026-12-12 — what the log rests on. A document the log withholds (or has not yet
    /// classified) is DESCRIBED, not released: recorded as "withheld — described, not released" with its version, never
    /// cited, so a log of privileged documents still issues. A document classified as not withheld is released and cited
    /// (rechecked at prepare and at write like any source). An entry with no linked document is a manual reference.
    public var sourceReferences: [CaseOutputSourceReference] {
        items.map { i in
            guard let v = i.sourceVersionID else { return CaseOutputSourceReference(sourceVersionID: nil, locator: i.documentName) }
            let released = i.classification.map { !scheme.isWithheld($0) } ?? false
            return CaseOutputSourceReference(sourceVersionID: v, locator: i.documentName, withheld: !released)
        }
    }

    /// Documents classified, still to classify, and flagged for further review (partial review is reported as partial).
    public var remaining: Int { items.filter { $0.classification == nil }.count }

    /// The privilege log in the scheme's own wording (no withheld attachment name or restricted recipient appears).
    /// Form standards §B2 — a table of the matter's configured columns (control number, date, type, author and role,
    /// recipients, CC, neutral description, basis, disposition, related documents), then the notes per entry.
    public func markdown() -> String {
        var o = "# " + CaseContextText.text("slice.law.title", "Privilege review log") + " — \(title)\n\n"
        o += "**" + CaseContextText.text("slice.law.scheme", "Review scheme") + ":** \(scheme.label)\n\n"
        if remaining > 0 { o += "_" + String(format: CaseContextText.text("slice.common.partial", "Partial: %lld item(s) not yet done."), remaining) + "_\n\n" }
        o += PrivilegeLogTable.agreedLegend(self)
        o += PrivilegeLogTable.table(self)
        o += PrivilegeLogTable.notes(self)
        return o + PersonaSliceText.decisions(decisions)
    }
}
