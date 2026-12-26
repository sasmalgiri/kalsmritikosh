//
//  CaseAccessRules.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  iOS completion instructions 2026-12-13 §7 ("Minimum shared data contract", reuse strategy) — extracted VERBATIM from
//  Kalsmritikosh/Core/Security/CaseAccessPolicy.swift: what a role may do in its case. The Mac's CaseAccessPolicy (grants,
//  principals, generations, tickets) and the phone's CaseStoreAccess both decide with these two types, so there is one
//  version of the rule. Nothing here touches storage.
//

import Foundation

public nonisolated enum CaseAccessOperation: String, Sendable, CaseIterable, Codable {
    /// Open the case's content: records, documents, map, history, counts.
    case read
    /// Return requested material (a statement, a document, a result) to the case.
    case contribute
    /// Record and change investigative work: tasks, records, links, people, money, time.
    case work
    /// Accept, return or decide: reviews, decisions, approvals.
    case review
    /// Produce an output that leaves the case (an export, a printed or copied report).
    case export
    /// Decide who may do what, the case's policies, holds, closing, reopening and erasing.
    case administer

    public var label: String {
        switch self {
        case .read: return "open the case"
        case .contribute: return "return requested material"
        case .work: return "change the case's work and records"
        case .review: return "review or decide"
        case .export: return "export from the case"
        case .administer: return "manage roles, policies, holds and the case's stage"
        }
    }
}

public nonisolated enum CaseAccessRole: String, Sendable, CaseIterable, Codable, Identifiable {
    case owner, investigator, reviewer, contributor, viewer
    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .owner: return "Owner"
        case .investigator: return "Investigator"
        case .reviewer: return "Reviewer"
        case .contributor: return "Contributor"
        case .viewer: return "Viewer"
        }
    }

    /// What the role may do in its case (nothing in any other case).
    public var operations: Set<CaseAccessOperation> {
        switch self {
        case .owner: return Set(CaseAccessOperation.allCases)
        case .investigator: return [.read, .contribute, .work, .export]
        case .reviewer: return [.read, .review]
        case .contributor: return [.contribute]
        case .viewer: return [.read]
        }
    }

    public var explanation: String {
        switch self {
        case .owner: return "Everything in this case, including who may do what, its policies, holds, closing and erasing."
        case .investigator: return "Opens the case, records and changes work and records, returns material and exports."
        case .reviewer: return "Opens the case and reviews, accepts, returns or decides. Does not change the work itself."
        case .contributor: return "Returns requested material. Sees only the requests shared with them, never the rest of the case."
        case .viewer: return "Opens the case and reads it. Changes nothing."
        }
    }
}
