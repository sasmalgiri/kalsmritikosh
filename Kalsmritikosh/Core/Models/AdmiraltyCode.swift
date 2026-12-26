//
//  AdmiraltyCode.swift
//  Kalsmritikosh
//
//  INV-08 gap fix — a PUBLISHED source-evaluation rubric (the Admiralty / NATO
//  System). A coarse high/medium/low rating is subjective; the Admiralty code
//  rates two independent axes on a recognized scale:
//    • reliability of the SOURCE   — A…F
//    • credibility of the INFORMATION — 1…6
//  so a rating like "B2" is auditable and means the same thing to any reader.
//
//  This is a pure value. The reliability service maps its letter grade down to
//  the canonical ReliabilityRating for the shared assessment, and stamps the
//  full code (e.g. "Admiralty rating: B2 — Usually reliable / Probably true.")
//  into the assessment rationale — so the exact grade is preserved and audited
//  without changing the shared schema.
//

import Foundation

// SourceReliabilityGrade and InformationCredibilityGrade moved to SyncCore/CaseDomain/CaseJobExpansion.swift (shared with
// the iPhone/iPad app's source assessment). The down-map to the stored rating stays here (the phone has no ReliabilityRating).
public extension SourceReliabilityGrade {
    /// Down-map to the shared canonical rating actually stored (schema v74).
    var coarseRating: ReliabilityRating {
        switch self {
        case .a, .b: return .high
        case .c, .d: return .medium
        case .e:     return .low
        case .f:     return .unknown
        }
    }
}

/// A full Admiralty rating: source reliability × information credibility.
public nonisolated struct AdmiraltyCode: Codable, Sendable, Equatable, Hashable {
    public let reliability: SourceReliabilityGrade
    public let credibility: InformationCredibilityGrade

    public init(reliability: SourceReliabilityGrade, credibility: InformationCredibilityGrade) {
        self.reliability = reliability; self.credibility = credibility
    }

    /// The compact code, e.g. "B2".
    public var code: String { "\(reliability.letter)\(credibility.number)" }

    /// The stored canonical rating this code maps to.
    public var coarseRating: ReliabilityRating { reliability.coarseRating }

    /// Stamped into the assessment rationale so the exact grade is preserved.
    public var rationaleLine: String { "Admiralty rating: \(code) — \(reliability.label) / \(credibility.label)." }
}
