//
//  LegalPositionTests.swift
//  KalsmritikoshTests
//
//  Owner 2026-12-02 ("make our position more strong") — the words that keep the investigator responsible and the plans
//  described honestly: the responsibility line where AI is allowed, the export disclaimer, Highest Precision promised as
//  more checks (never certainty), the second reading never called "independent", and every plan list naming all three
//  AI plans.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Legal position 2026-12-02 — responsibility, honest plan wording")
struct LegalPositionTests {
    @Test("Where AI is allowed, the investigator is told AI can be wrong and that the conclusions and the data are theirs")
    func responsibilityLine() {
        let r = AISetupText.responsibility
        #expect(r.contains("AI can be wrong"))
        #expect(r.contains("You decide every finding and conclusion"))
        #expect(r.contains("right to send the documents"))
    }

    @Test("Every exported report says its conclusions are the investigator's and must be checked before sharing")
    func exportDisclaimer() {
        let d = LegalNotice.reportDisclaimer
        #expect(d.contains("Conclusions in it are the investigator's"))
        #expect(d.contains("responsible for checking it against the sources"))
        #expect(LegalNotice.termsVersion.hasPrefix("1.14"))
    }

    @Test("Highest Precision is sold as more checks, not certainty, and the second reading is never called independent")
    func precisionWording() {
        let p = PlanTier.precision.includes
        #expect(p.contains("they do not make an answer certain"))
        for text in [p, CaseReadConsentSheet.checksNote(full: true), CaseReadConsentSheet.checksNote(full: false)] {
            #expect(!text.contains("independent AI"), Comment(rawValue: text))
        }
    }

    @Test("Plan lists name all three AI plans")
    func plansNamed() {
        #expect(OnlineProviderKind.included.displayName.contains("Highest Precision"))
        #expect(LegalNotice.privacyStatement.contains("AI Included, AI Pro or Highest Precision"))
    }
}
