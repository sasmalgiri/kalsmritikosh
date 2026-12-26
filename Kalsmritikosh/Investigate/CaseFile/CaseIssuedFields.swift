//
//  CaseIssuedFields.swift
//  Kalsmritikosh
//
//  Form standards §C (owner instructions 2026-12-12) — field handling, in the shared issuance layer rather than per form:
//  a work declares its material fields once (`PersonaCaseWork.fieldRecords`), each with its source, locator, author and
//  uncertainty, whether it was supplied, derived, translated or approved, and — when there is no value — whether it is
//  unknown, unavailable, withheld or not applicable (four different things, never one blank). An official term or
//  identifier is kept as written beside any translated explanation. Every issue records the declared fields in its
//  manifest (PersonaWorkStore.issue → CaseOutputService.prepareIssuedDocument).
//

import Foundation

public nonisolated enum CaseFieldAvailability: String, Codable, Sendable, CaseIterable {
    case known, unknown, unavailable, withheld, inapplicable
    public var label: String {
        switch self {
        case .known: return CaseContextText.text("field.avail.known", "Known")
        case .unknown: return CaseContextText.text("field.avail.unknown", "Unknown")
        case .unavailable: return CaseContextText.text("field.avail.unavailable", "Not available")
        case .withheld: return CaseContextText.text("field.avail.withheld", "Withheld")
        case .inapplicable: return CaseContextText.text("field.avail.inapplicable", "Not applicable")
        }
    }
}

public nonisolated enum CaseFieldOrigin: String, Codable, Sendable, CaseIterable {
    case supplied, derived, translated, approved
    public var label: String {
        switch self {
        case .supplied: return CaseContextText.text("field.origin.supplied", "Supplied")
        case .derived: return CaseContextText.text("field.origin.derived", "Derived")
        case .translated: return CaseContextText.text("field.origin.translated", "Translated")
        case .approved: return CaseContextText.text("field.origin.approved", "Approved")
        }
    }
}

public nonisolated struct CaseFieldRecord: Codable, Sendable, Equatable {
    /// A stable field key ("letter.amount").
    public let field: String
    public let value: String?
    public let availability: CaseFieldAvailability
    public let origin: CaseFieldOrigin
    public let source: String?
    public let locator: String?
    public let author: String?
    public let uncertainty: String?
    /// The official term or identifier as written (kept beside a translated explanation).
    public let officialTerm: String?
    public init(field: String, value: String?, availability: CaseFieldAvailability = .known, origin: CaseFieldOrigin, source: String? = nil,
                locator: String? = nil, author: String? = nil, uncertainty: String? = nil, officialTerm: String? = nil) {
        self.field = field; self.value = value; self.availability = value == nil && availability == .known ? .unknown : availability
        self.origin = origin; self.source = source; self.locator = locator; self.author = author; self.uncertainty = uncertainty
        self.officialTerm = officialTerm
    }

    /// The value as a reader sees it: the value (with the official term beside it), or which kind of absence it is.
    public var display: String {
        guard availability == .known, let v = value else { return availability.label }
        return officialTerm.map { "\(v) (" + CaseContextText.text("field.official", "official term") + ": \($0))" } ?? v
    }
}

public nonisolated enum CaseIssuedFields {
    /// A table of the fields with their provenance (for a record kept by the person, never forced into a letter).
    public static func table(_ fields: [CaseFieldRecord]) -> String {
        guard !fields.isEmpty else { return "" }
        var o = "| " + CaseContextText.text("field.col.field", "Field") + " | " + CaseContextText.text("field.col.value", "Value") + " | "
        o += CaseContextText.text("field.col.origin", "Origin") + " | " + CaseContextText.text("field.col.source", "Source and locator") + " | "
        o += CaseContextText.text("field.col.author", "Author") + " | " + CaseContextText.text("field.col.uncertainty", "Uncertainty") + " |\n|---|---|---|---|---|---|\n"
        for f in fields {
            let where_ = [f.source, f.locator].compactMap { $0 }.joined(separator: ", ")
            o += "| \(f.field) | \(f.display) | \(f.origin.label) | \(where_.isEmpty ? "—" : where_) | \(f.author ?? "—") | \(f.uncertainty ?? "—") |\n"
        }
        return o
    }
}
