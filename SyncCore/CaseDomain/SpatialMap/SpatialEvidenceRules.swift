//
//  SpatialEvidenceRules.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §6.1–§6.3 — what the map may draw from evidence, decided by the SAME rules the
//  board, the inspector, the list and the outputs use (no map-only interpretation):
//    • A record's state comes from its source check (CaseSourceCheck): current → established; missing → missing (shown
//      only where a manifest, request, numbering gap or reviewed assertion supplies a basis — the host decides that);
//      pending, failed or stale → on hold.
//    • A link rests on its basis: established only while every basis check is current; otherwise unresolved — dashed,
//      no definitive arrowhead — and reliance on it is withdrawn. Nothing is re-pointed: a failed check never moves a
//      link to another record.
//    • Money: a credit → original link exists only when the shared settlement resolver (CaseSettlementRule) linked the
//      credit to its original through an authorised, versioned, current citation. A matching amount, date or reference
//      never draws one. The resolver's own state names the verb (full reversal, partial reversal, refund).
//    • Dependency: a snapshot's `dependencyDigest` covers every record's and link's state, reason and basis; the host puts
//      it in the scope token's filter generation, so a change of basis or access invalidates the drawn scene, the label
//      cache, the pick table and every summary derived from the old snapshot (the shell drops a layout whose token no
//      longer matches).
//    • File integrity, relationship basis and human review stay separate facts (§6.3): `Integrity` carries the three
//      independently, and none of them stands in for another.
//  Pure value code; no I/O.
//

import Foundation

public nonisolated enum SpatialEvidenceRules {

    /// A record's state from its source check.
    public static func nodeState(_ check: CaseSourceCheck) -> SpatialNodeState {
        switch check {
        case .current: return .established
        case .missing: return .missing
        case .pending, .failed, .stale: return .held
        }
    }

    /// A money record's glyph from its kind, by the shared money direction (the same on the Mac and the phone): debits
    /// are coins, credits a returning torus, an unclassified line an open question, an invoice a document; nil when the
    /// kind is not a movement or an invoice (an allegation, an estimate: the host's own kind applies).
    public static func moneyKind(_ k: FAKind) -> SpatialKind? {
        if k == .invoice { return .document }
        switch CaseMoneyDirection.of(k) {
        case .debit?: return .debit
        case .credit?: return .credit
        case .unknown?: return .question
        case nil: return nil
        }
    }

    /// A link's state from the checks of everything it rests on: established only while all are current.
    public static func linkState(_ checks: [CaseSourceCheck]) -> SpatialLinkState {
        checks.allSatisfy { $0 == .current } ? .established : .unresolved
    }

    /// What a resolved credit → original link says, or nil when the resolver linked nothing (then no link is drawn; the
    /// credit's own reason says why).
    public enum CreditVerb: String, Sendable, Equatable { case reverses, partlyReverses, refunds }

    public static func creditLink(_ r: CaseCreditResolution) -> (original: String, verb: CreditVerb)? {
        guard let o = r.originalObservationID else { return nil }
        switch r.state {
        case .fullReversal: return (o, .reverses)
        case .partialReversal: return (o, .partlyReverses)
        case .refund: return (o, .refunds)
        case .receipt, .unclassified, .unresolved: return nil
        }
    }

    /// The three facts §6.3 keeps apart. A matching digest says only that the bytes equal the expected bytes under that
    /// method; it is not a relationship basis and not a person's review.
    public struct Integrity: Sendable, Equatable {
        public let file: CaseSourceCheck
        public let relationshipBasis: Bool
        public let humanReview: Bool
        public init(file: CaseSourceCheck, relationshipBasis: Bool, humanReview: Bool) {
            self.file = file; self.relationshipBasis = relationshipBasis; self.humanReview = humanReview
        }
        /// May the link be relied on? Only with a current file, a recorded basis — review is reported, never implied.
        public var reliable: Bool { file == .current && relationshipBasis }
    }

    /// A stable digest of everything a reader relies on in a snapshot: every record's state and reason, every link's
    /// ends, verb, state, reason and basis. Any change of basis or access changes it.
    public static func dependencyDigest(nodes: [SpatialNode], links: [SpatialLink]) -> Int {
        var parts: [String] = []
        for n in nodes.sorted(by: { $0.id < $1.id }) {
            parts += [n.id.rawValue, n.state.rawValue, n.reason, n.title]
        }
        for l in links.sorted(by: { $0.id < $1.id }) {
            parts += [l.id.rawValue, l.from.rawValue, l.to.rawValue, l.relation, l.state.rawValue, l.reason]
            parts += l.basis.map { [$0.type, $0.recordID, $0.version ?? "", $0.locator ?? ""].joined(separator: "|") }
        }
        return digest(parts)
    }

    /// A stable (not process-randomised) 63-bit FNV-1a digest.
    public static func digest(_ parts: [String]) -> Int {
        var h: UInt64 = 0xcbf29ce484222325
        for p in parts {
            for b in p.utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
            h ^= 0x1f; h = h &* 0x100000001b3
        }
        return Int(h & 0x7fff_ffff_ffff_ffff)
    }
}
