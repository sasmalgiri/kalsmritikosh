//
//  CaseIdentity.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  iOS completion instructions 2026-12-13 §7 / S1 — a case's identity context, extracted from the Mac so the phone and the
//  Mac use ONE version of each rule: the professions' stable ids (WorkPersona's cases), the stored form of a country
//  (CaseCountry) and of a jurisdiction (CaseJurisdictionRef, unknown fields kept), and the assignment types per profession
//  (CaseAssignmentCatalog). Moved from Kalsmritikosh/App/WorkProfile.swift and
//  Kalsmritikosh/Investigate/CaseFile/CaseProfessionalContext.swift without change of behaviour; the words shown for them
//  (titles, labels in the interface language) stay with each app (Mac: CaseContextText / Shell; phone: ViewerText).
//

import Foundation
import os

/// Logging for the shared case domain (the Mac's KalsmritikoshLog is not available on the phone).
nonisolated enum CaseDomainLog {
    static let logger = Logger(subsystem: "ecosanskritiinnovation.Kalsmritikosh", category: "caseDomain")
    static func error(_ message: String) { logger.error("\(message, privacy: .public)") }
}

/// The professions (stable ids; the Mac's titles and descriptions are in WorkProfile.swift).
public nonisolated enum WorkPersona: String, CaseIterable, Identifiable, Sendable {
    case investigator, lawyer, journalist, researcher, siu, forensicAccountant, compliance, genealogist, individual, contentCreator
    public var id: String { rawValue }
}

// MARK: - Country

public nonisolated enum CaseCountry {
    /// A file that spans several countries: its primary context plus separately identified secondary obligations.
    public static let international = "international"
    /// Not stated (a legacy file, or a person who has not said).
    public static let unspecified = "unspecified"

    /// The stored form: a two-letter code upper-cased, the two words lower-cased, anything else kept exactly as given.
    public static func normalized(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return unspecified }
        if t.lowercased() == international || t.lowercased() == unspecified { return t.lowercased() }
        if t.count == 2, t.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) && $0.isASCII }) { return t.uppercased() }
        return t
    }

    public static func isISOCode(_ v: String) -> Bool {
        v.count == 2 && v.unicodeScalars.allSatisfy { $0.isASCII && CharacterSet.uppercaseLetters.contains($0) }
    }
}

// MARK: - Jurisdictions

public nonisolated struct CaseJurisdictionRef: Sendable, Equatable, Hashable, Codable {
    public static let kinds = ["subdivision", "forum", "regulator", "institution", "office"]

    /// "iso3166-2:IN-MH", "text:High Court of Delhi", or an id a procedure pack supplies (CS4).
    public var id: String
    /// subdivision / forum / regulator / institution / office — or a kind this build does not know (kept).
    public var kind: String
    /// A secondary obligation of an international or multi-jurisdiction file (the primary context is the case's country).
    public var secondary: Bool
    /// The words the person typed or a pack gave (display only; never used for routing).
    public var label: String?
    /// Fields this build does not know, kept exactly.
    public var extra: [String: String] = [:]

    public init(id: String, kind: String, secondary: Bool = false, label: String? = nil, extra: [String: String] = [:]) {
        self.id = id; self.kind = kind; self.secondary = secondary; self.label = label; self.extra = extra
    }

    /// A jurisdiction typed by the person (CS2's simple optional field; CS4 makes it pack-driven): an ISO 3166-2 code
    /// ("IN-MH", "GB-ENG") becomes its code id; anything else is kept as typed text with a "text:" id.
    public static func typed(_ text: String, kind: String, secondary: Bool = false) -> CaseJurisdictionRef? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if t.range(of: #"^[A-Za-z]{2}-[A-Za-z0-9]{1,3}$"#, options: .regularExpression) != nil {
            return CaseJurisdictionRef(id: "iso3166-2:" + t.uppercased(), kind: kind, secondary: secondary, label: t.uppercased())
        }
        return CaseJurisdictionRef(id: "text:" + t, kind: kind, secondary: secondary, label: t)
    }

    public var display: String {
        if let label, !label.isEmpty { return label }
        if id.hasPrefix("iso3166-2:") { return String(id.dropFirst("iso3166-2:".count)) }
        if id.hasPrefix("text:") { return String(id.dropFirst("text:".count)) }
        return id
    }

    private struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(_ s: String) { stringValue = s }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
    static let known: Set<String> = ["id", "kind", "secondary", "label"]

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        id = try c.decode(String.self, forKey: Key("id"))
        kind = (try? c.decode(String.self, forKey: Key("kind"))) ?? "other"
        secondary = (try? c.decode(Bool.self, forKey: Key("secondary"))) ?? false
        label = try? c.decode(String.self, forKey: Key("label"))
        var rest: [String: String] = [:]
        for k in c.allKeys where !Self.known.contains(k.stringValue) {
            if let s = try? c.decode(String.self, forKey: k) { rest[k.stringValue] = s }
            else if let n = try? c.decode(Double.self, forKey: k) { rest[k.stringValue] = "\(n)" }
            else if let b = try? c.decode(Bool.self, forKey: k) { rest[k.stringValue] = b ? "true" : "false" }
        }
        extra = rest
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(id, forKey: Key("id"))
        try c.encode(kind, forKey: Key("kind"))
        try c.encode(secondary, forKey: Key("secondary"))
        if let label { try c.encode(label, forKey: Key("label")) }
        for (k, v) in extra where !Self.known.contains(k) { try c.encode(v, forKey: Key(k)) }
    }

    /// The stored JSON (keys sorted, so the same jurisdictions always store the same bytes).
    public static func encodeList(_ list: [CaseJurisdictionRef]) -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        guard let data = try? enc.encode(list) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The stored list. A value that cannot be read at all is kept as one entry holding the raw text, never dropped.
    public static func decodeList(_ json: String?) -> [CaseJurisdictionRef] {
        guard let json, !json.isEmpty, json != "[]" else { return [] }
        if let list = try? JSONDecoder().decode([CaseJurisdictionRef].self, from: Data(json.utf8)) { return list }
        CaseDomainLog.error("Case context: a stored jurisdiction list could not be read; kept as stored")
        return [CaseJurisdictionRef(id: "unreadable", kind: "other", label: nil, extra: ["raw": json])]
    }
}

// MARK: - Assignment types

public nonisolated struct CaseAssignmentType: Sendable, Equatable, Identifiable {
    public let id: String
    /// The profession (`WorkPersona.rawValue`).
    public let personaID: String
    public let english: String
    /// The jurisdiction the assignment needs asked at creation (nil: none — the general question is not asked).
    public let asksFor: String?
    public var labelKey: String { "context.assignment.\(id)" }
}

public nonisolated enum CaseAssignmentCatalog {
    static func a(_ persona: WorkPersona, _ key: String, _ english: String, asks: String? = nil) -> CaseAssignmentType {
        CaseAssignmentType(id: "\(persona.rawValue).\(key)", personaID: persona.rawValue, english: english, asksFor: asks)
    }

    /// Every assignment type, per profession, in the order offered (the first is the profession's default).
    public static let all: [CaseAssignmentType] = [
        // Investigator — internal investigation by default; policing language only after an explicit policing choice.
        a(.investigator, "internal", "Internal investigation"),
        a(.investigator, "incident", "Internal incident with remediation"),
        a(.investigator, "policing", "Policing investigation", asks: "forum"),
        // Lawyer / litigation support — litigation, contract review or advice; jurisdiction and forum before procedure terms.
        a(.lawyer, "litigation", "Litigation", asks: "forum"),
        a(.lawyer, "documentReview", "Document review"),
        a(.lawyer, "contractReview", "Contract review"),
        a(.lawyer, "advisory", "Advice"),
        // HR / Compliance — complaint investigation, then hearing and appeal with their own owners; a separate conditional
        // route for specialist compliance and endorsement review.
        a(.compliance, "complaintInvestigation", "Complaint or grievance investigation"),
        a(.compliance, "disciplinary", "Disciplinary investigation"),
        a(.compliance, "policyBreach", "Policy breach"),
        a(.compliance, "hearing", "Hearing"),
        a(.compliance, "appeal", "Appeal"),
        a(.compliance, "complianceReview", "Specialist compliance review", asks: "regulator"),
        a(.compliance, "endorsementReview", "Endorsement and disclosure review", asks: "regulator"),
        // Forensic accountant.
        a(.forensicAccountant, "investigativeAccounting", "Investigative accounting"),
        a(.forensicAccountant, "damagesAnalysis", "Damages analysis"),
        a(.forensicAccountant, "expertEngagement", "Expert engagement", asks: "forum"),
        // Insurance SIU — the claims handler owns the claim; formal examination terms depend on jurisdiction and policy.
        a(.siu, "referralTriage", "Referral triage"),
        a(.siu, "investigation", "SIU investigation"),
        a(.siu, "formalExamination", "Formal examination", asks: "subdivision"),
        // Journalist.
        a(.journalist, "investigativeReporting", "Investigative reporting"),
        a(.journalist, "factChecking", "Fact-checking"),
        a(.journalist, "dataReporting", "Data reporting"),
        // Researcher / historian — historical scholarship and a formal inquiry have different authorities and outputs.
        a(.researcher, "archival", "Archival or historical research"),
        a(.researcher, "reproducibility", "Reproducibility study"),
        a(.researcher, "researchIntegrity", "Research integrity proceeding", asks: "institution"),
        // Genealogist — a question of identity, relationship or event.
        a(.genealogist, "identity", "Identity question"),
        a(.genealogist, "relationship", "Relationship question"),
        a(.genealogist, "event", "Event question"),
        // Individual / family — outcomes.
        a(.individual, "dispute", "My own dispute"),
        a(.individual, "refund", "Get a refund"),
        a(.individual, "application", "Track an application"),
        a(.individual, "propertyPapers", "Organise property papers"),
        a(.individual, "emergencyBinder", "Prepare an emergency binder"),
        // Writer / content creator (an optional module).
        a(.contentCreator, "researchPiece", "Research for a piece"),
        a(.contentCreator, "factCheck", "Fact-check a piece"),
    ]

    public static func types(forPersona personaID: String?) -> [CaseAssignmentType] {
        guard let personaID else { return [] }
        return all.filter { $0.personaID == personaID }
    }

    public static func type(_ id: String?) -> CaseAssignmentType? { id.flatMap { i in all.first { $0.id == i } } }

    public static func defaultID(forPersona personaID: String?) -> String? { types(forPersona: personaID).first?.id }
}
