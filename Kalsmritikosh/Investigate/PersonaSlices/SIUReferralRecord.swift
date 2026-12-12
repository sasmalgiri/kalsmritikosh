//
//  SIUReferralRecord.swift
//  Kalsmritikosh
//
//  CS5 slice 5 (Deep Engineering §5, Insurance SIU) — reuses the referral's indicators, chronology, discrepancies, steps
//  and disposition. The referral itself is recorded: its originating handler, the external report source, its date,
//  scope and the response. An unexplained prior claim is an INDICATOR for review, never a finding. Closing the SIU
//  investigation never marks the insurance claim paid or denied (the claim's status is not this record's to set). The
//  printed report uses the selected disposition scheme. A search of local records, a supplied external match report and
//  an authorised external search are three different kinds of search.
//

import Foundation

public nonisolated struct SIUReferralOrigin: Codable, Sendable, Equatable {
    public var originatingHandler: String
    /// The external report that prompted the referral (an industry match report, a tip line …), as named.
    public var externalReportSource: String?
    public var referredOn: String
    public var scope: String
    /// The SIU's response to the referral (accepted, declined with reason …).
    public var response: String?
}

public nonisolated enum SIUSearchKind: String, Codable, Sendable {
    /// The insurer's own claim records, searched here.
    case localRecords
    /// A match report someone supplied (the app did not search; it records what was supplied).
    case suppliedExternalReport
    /// A search of an outside database made under a named authority.
    case authorizedExternalSearch
    public var label: String {
        switch self {
        case .localRecords: return CaseContextText.text("slice.siu.search.local", "Search of local claim records")
        case .suppliedExternalReport: return CaseContextText.text("slice.siu.search.supplied", "Supplied external match report (not searched here)")
        case .authorizedExternalSearch: return CaseContextText.text("slice.siu.search.authorized", "Authorised external search")
        }
    }
}

public nonisolated struct SIUSearch: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public let kind: SIUSearchKind
    public let source: String
    /// For an authorised external search: the authority it was made under (required).
    public let authority: String?
    public let date: String
    public let result: String
}

public nonisolated struct SIUPriorClaim: Codable, Sendable, Equatable, Identifiable {
    public var id = UUID()
    public let claimRef: String
    public let foundBy: UUID
    public var explanation: String?
    /// Unexplained → an indicator for review; explained → recorded, no indicator.
    public var isIndicator: Bool { (explanation ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
}

/// The disposition wording of a scheme (the US referral bodies, or the general words that name none).
public nonisolated enum SIUDispositionScheme: String, Codable, Sendable {
    case us, general
    public static func forCountry(_ c: String?) -> SIUDispositionScheme { c == "US" ? .us : .general }
    public func label(_ d: SIUDisposition) -> String {
        switch (self, d) {
        case (_, .returnToClaims): return CaseContextText.text("slice.siu.disp.return", "Returned to the claims handler")
        case (.us, .referDOI): return CaseContextText.text("slice.siu.disp.doi", "Referred to the state Department of Insurance fraud bureau")
        case (.us, .referNICB): return CaseContextText.text("slice.siu.disp.nicb", "Referred to NICB")
        case (.general, .referDOI): return CaseContextText.text("slice.siu.disp.regulator", "Referred to the insurance regulator")
        case (.general, .referNICB): return CaseContextText.text("slice.siu.disp.bureau", "Referred to the industry fraud bureau")
        case (_, .referLawEnforcement): return CaseContextText.text("slice.siu.disp.police", "Referred to law enforcement")
        }
    }
}

public nonisolated enum SIUInvestigationStatus: String, Codable, Sendable { case open, closed }

public nonisolated struct SIUReferralRecord: PersonaCaseWork, Equatable {
    public static let studio = "cs5.siu.referral"
    public static let personaID = "com.kalsmritikosh.persona.siu"
    public static let jobID = "siu.referral-report"
    public var id = UUID()
    public let caseID: UUID
    public var title: String
    public var claimNumber: String
    public var origin: SIUReferralOrigin
    public let scheme: SIUDispositionScheme
    public var searches: [SIUSearch]
    public var priorClaims: [SIUPriorClaim]
    public var disposition: SIUDisposition?
    public var status: SIUInvestigationStatus
    /// The insurance claim's own status as the claims system states it — read-only here; closing SIU never sets it.
    public let claimStatusAsReported: String?
    public var decisions: [PersonaDecision]
    /// Form standards §B5 (2026-12-12) — the jurisdiction-specific submission worksheet and its filing (SIUSubmission.swift).
    public var submission: SIUSubmission?

    public init(caseID: UUID, title: String, claimNumber: String, origin: SIUReferralOrigin, scheme: SIUDispositionScheme, claimStatusAsReported: String?) {
        self.caseID = caseID; self.title = title; self.claimNumber = claimNumber; self.origin = origin; self.scheme = scheme
        self.searches = []; self.priorClaims = []; self.disposition = nil; self.status = .open
        self.claimStatusAsReported = claimStatusAsReported; self.decisions = []
    }

    public mutating func addSearch(_ kind: SIUSearchKind, source: String, authority: String? = nil, date: String, result: String) throws -> SIUSearch {
        if kind == .authorizedExternalSearch, (authority ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.siu.authority", "An external search needs the authority it is made under."))
        }
        let s = SIUSearch(kind: kind, source: source, authority: authority, date: date, result: result)
        searches.append(s)
        return s
    }

    public var indicators: [SIUPriorClaim] { priorClaims.filter(\.isIndicator) }

    /// Close the SIU investigation with its disposition. The claim's status is untouched.
    public mutating func close(disposition: SIUDisposition) {
        self.disposition = disposition
        status = .closed
    }

    public func markdown() -> String {
        var o = "# " + CaseContextText.text("slice.siu.title", "SIU referral report") + " — \(title)\n\n"
        o += "- " + CaseContextText.text("slice.siu.claim", "Claim") + ": \(claimNumber)\n"
        o += "- " + CaseContextText.text("slice.siu.handler", "Referred by (claims handler)") + ": \(origin.originatingHandler)\n"
        if let x = origin.externalReportSource { o += "- " + CaseContextText.text("slice.siu.external", "External report source") + ": \(x)\n" }
        o += "- " + CaseContextText.text("slice.siu.date", "Referral date") + ": \(origin.referredOn)\n"
        o += "- " + CaseContextText.text("slice.siu.scope", "Scope") + ": \(origin.scope)\n"
        if let r = origin.response { o += "- " + CaseContextText.text("slice.siu.response", "SIU response") + ": \(r)\n" }
        o += "\n## " + CaseContextText.text("slice.siu.searches", "Searches") + "\n"
        for s in searches {
            o += "- \(s.kind.label): \(s.source)" + (s.authority.map { " (" + CaseContextText.text("slice.siu.under", "under") + " \($0))" } ?? "") + " — \(s.date) — \(s.result)\n"
        }
        if !priorClaims.isEmpty {
            o += "\n## " + CaseContextText.text("slice.siu.prior", "Prior claims") + "\n"
            for p in priorClaims {
                o += "- \(p.claimRef): " + (p.isIndicator ? CaseContextText.text("slice.siu.indicator", "unexplained — an indicator for review, not a finding")
                                                          : CaseContextText.text("slice.siu.explained", "explained") + " — \(p.explanation ?? "")") + "\n"
            }
        }
        o += "\n## " + CaseContextText.text("slice.siu.disposition", "Disposition") + "\n"
        o += "- " + (disposition.map { scheme.label($0) } ?? CaseContextText.text("slice.siu.none", "None yet")) + "\n"
        o += "- " + CaseContextText.text("slice.siu.status", "SIU investigation") + ": " + (status == .closed ? CaseContextText.text("slice.siu.closed", "closed") : CaseContextText.text("slice.siu.open", "open")) + "\n"
        o += "- " + CaseContextText.text("slice.siu.claimStatus", "Claim status (from the claims system, not set by SIU)") + ": " + (claimStatusAsReported ?? "—") + "\n"
        o += "- " + SIUSubmissionText.filingLine(submission) + "\n"
        return o + PersonaSliceText.decisions(decisions)
    }
}
