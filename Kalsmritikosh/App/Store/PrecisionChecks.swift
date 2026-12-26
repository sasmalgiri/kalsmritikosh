//
//  PrecisionChecks.swift
//  Kalsmritikosh
//
//  Owner decision 2026-11-30 — how much extra AI checking an answer gets, by plan.
//
//  • standard (every AI plan, and your own key): the second AI reading and the AI decision run only on
//    RISKY answers (a conflict in the answer's own statements — owner 2026-12-04 —, a sum or comparison, "the documents don't say", a withheld conclusion, dropped
//    statements); pages are read by the AI as images only where the Mac read them poorly (scans, garbled or empty text).
//  • full (the Highest Precision plan): the second reading and the decision run on EVERY answer, and every page of every
//    document is read by the AI as an image.
//
//  The level only decides how much is SENT; every result still passes the app's quote and number checks.
//

import Foundation

public nonisolated enum PrecisionChecks {
    public enum Level: String, Sendable, Equatable {
        case standard, full
    }

    /// The level for this Mac now: full only on the verified Highest Precision plan, with AI reached through the plan.
    /// Deep-dive fix (2026-12-02): with the person's own key chosen, the extra reads would be billed to that key — standard.
    public static var level: Level {
        if let o = override { return o }
        guard OnlineSettings.kind == .included else { return .standard }
        return AICreditMeter.verifiedTier?.fullPrecisionChecks == true ? .full : .standard
    }

    /// A task-local level (tests, and the eval harness measuring both levels on the same cases).
    @TaskLocal public static var override: Level?
}

/// Owner decision 2026-12-05 ("second look only on risky answers, only if the user is Pro; for the rest no second look") —
/// whether the second look (the AI re-reading its own verified answer for what it missed) runs, by plan:
/// • always: Highest Precision (the plan that buys every check);
/// • risky: AI Pro — only when the checker dropped statements, the answer's own statements differ, or the question compares
///   or adds figures;
/// • none: AI Included, pay as you go, and the person's own key.
public nonisolated enum SecondLookPolicy: String, Sendable, Equatable {
    case none, risky, always

    /// The policy for this Mac now (the verified plan, AI reached through the plan).
    public static var current: SecondLookPolicy {
        if let o = override { return o }
        guard OnlineSettings.kind == .included, let tier = AICreditMeter.verifiedTier else { return .none }
        return policy(for: tier)
    }

    static func policy(for tier: PlanTier) -> SecondLookPolicy {
        switch tier {
        case .precision: return .always
        case .aiPro: return .risky
        case .aiIncluded, .workbench: return .none
        }
    }

    /// A risky first answer for the second look: statements dropped by the checker, differing statements, or a figure question.
    static func isRisky(question: String, dropped: Int, differences: Int) -> Bool {
        dropped > 0 || differences > 0 || question.range(of: AnswerCheck.comparesFigures, options: .regularExpression) != nil
    }

    /// A task-local policy (tests, and the eval harness measuring a plan).
    @TaskLocal public static var override: SecondLookPolicy?
}
