//
//  CaseNextRules.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  iOS completion instructions 2026-12-13 §7 S4 ("reuse pure projection and next-step rules where portable") — the two
//  next-step rules of Kalsmritikosh/Investigate/CaseFile/CaseNextSteps.swift that do not depend on the Mac's case snapshot,
//  moved here so the Mac's case file and the phone's case board decide with the same rule:
//    • which overdue request comes first (gap review E05): earliest due date first; on the same date, the one with more
//      items still missing first;
//    • what a question's linked evidence still lacks (brief §8): nothing linked, or only supporting evidence — absence of a
//      contradiction proves nothing, so the person records what was checked against it.
//  Pure; nothing here reads storage or chooses words.
//

import Foundation

public nonisolated enum CaseRequestOrder {
    /// True when request A (due `dueA`, `missingA` items outstanding) is listed before request B.
    public static func precedes(dueA: Date?, missingA: Int, dueB: Date?, missingB: Int) -> Bool {
        let da = dueA ?? .distantFuture, db = dueB ?? .distantFuture
        if da != db { return da < db }
        return missingA > missingB
    }

    /// Overdue at `now`: still outstanding and past its due date (a request without a due date is never overdue).
    public static func isOverdue(due: Date?, outstanding: Bool, now: Date) -> Bool {
        guard outstanding, let due else { return false }
        return due < now
    }
}

public nonisolated enum CaseEvidenceBalance: String, Sendable, Equatable {
    /// Nothing is linked for or against the question.
    case nothingLinked
    /// Evidence is linked but none against it: record what was checked against it, even if nothing was found.
    case onlySupporting
    /// Something against it is linked.
    case contraryConsidered

    /// `linked` counts every link to the question (any stance); `contrary` the links against it.
    public static func of(linked: Int, contrary: Int) -> CaseEvidenceBalance {
        if linked == 0 { return .nothingLinked }
        return contrary == 0 ? .onlySupporting : .contraryConsidered
    }
}
