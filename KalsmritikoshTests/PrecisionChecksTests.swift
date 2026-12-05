//
//  PrecisionChecksTests.swift
//  KalsmritikoshTests
//
//  Owner decision 2026-11-30 — the Highest Precision plan: full checks only on that plan; every other plan and your own key
//  get the standard (risk-triggered) checks; the level can be set per task for the eval harness.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Highest Precision — the check level by plan")
struct PrecisionChecksTests {
    @Test("Only Highest Precision buys the full checks; it is the top level and says what it includes")
    func levelsByPlan() {
        #expect(PlanTier.allCases.filter(\.fullPrecisionChecks) == [.precision])
        #expect(PlanTier.allCases.max() == .precision)
        #expect(PlanTier.precision.name == "Highest Precision")
        let text = PlanTier.precision.includes
        #expect(text.contains("second time in a separate AI reading") && text.contains("as an image") && text.contains("15,000"))
        #expect(PurchaseProducts.subscriptions.contains(PurchaseProducts.precisionMonthly) && PurchaseProducts.subscriptions.contains(PurchaseProducts.precisionAnnual))
        #expect(SubscriptionPlan(productID: PurchaseProducts.precisionAnnual) == .precisionAnnual)
        #expect(AIPricing.precision.caseReadCredits > AIPricing.aiPro.caseReadCredits, "the page images make a whole-case read larger")
    }

    @Test("The task-local level wins; without it a Mac with no verified Highest Precision plan is standard")
    func override() {
        PrecisionChecks.$override.withValue(.full) { #expect(PrecisionChecks.level == .full) }
        PrecisionChecks.$override.withValue(.standard) { #expect(PrecisionChecks.level == .standard) }
        if AICreditMeter.verifiedTier != .precision { #expect(PrecisionChecks.level == .standard) }
    }
}
