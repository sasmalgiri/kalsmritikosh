//
//  L4MoneyLineTests.swift
//  KalsmritikoshTests
//
//  Lovable programme L4 (2026-12-12) — the money and figure items left open by FAIR12-LIVE and the live model runs of
//  2026-12-05 (docs/evidence/L4_CHECKER_FIXES.md, "2026-12-12"):
//  • intl5-barclays q1 money line: "Oldcoft Ltd current account: money in GBP 13,900,000; money out none recorded" beside
//    "Oldcoft Ltd: money out GBP 11,700,000" — a holder's own account is the holder (one party), and no "kept" figure is
//    computed from amounts written as bounds ("more than £13.9 million");
//  • the verifier's "£1,042220": a figure the AI grouped wrongly whose digits are exactly a figure of its quote
//    ("£1,042,220") is that figure, rewritten as the quote writes it; any other digit difference is still dropped.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("L4 — a holder's own accounts, kept from bounds, mis-grouped figures")
struct L4MoneyLineTests {
    typealias C = VerifiedAnswerComposer

    static func rec(_ amount: String, _ from: String, _ to: String, role: String = "transfer", date: String? = nil, quote: String, doc: UUID) -> CaseAIRecord {
        CaseAIRecord(kind: .fact, text: "\(from) → \(to): \(amount) (\(role))", entityType: CaseAIRecord.moneyType, role: role,
                     dateText: date, from: from, to: to, relation: amount, quote: quote, document: doc, origin: "picture")
    }

    @Test("Barclays q1: the holder's current and Euro accounts are the holder; no kept figure from 'more than' amounts")
    func holderAccountsAndBounds() throws {
        let d1 = UUID(), d2 = UUID()
        let records = [
            Self.rec("more than £13.9 million", "10 connected companies", "Oldcoft Ltd current account", date: "Between mid-July and late September 2021",
                     quote: "more than £13.9 million to be transferred to the Oldcoft Ltd current account from 10 connected companies", doc: d1),
            Self.rec("€1.795 million", "Oldcoft Ltd Euro account", "a family member", date: "August 2021",
                     quote: "37 transfers totalling €1.795 million to a family member", doc: d1),
            Self.rec("£12,073,646", "Mason's eight companies", "Oldcoft Ltd and other connected companies",
                     quote: "fund transfers of £12,073,646 from Mason’s eight companies", doc: d2),
            Self.rec("£1.675 million", "Oldcoft Ltd", "Scott Dylan", role: "payment", quote: "Dylan himself received £1.675 million", doc: d1),
            Self.rec("more than £7.4 million", "Oldcoft Ltd", "Old3 Ltd", quote: "more than £7.4 million was transferred to Old3 Ltd’s account", doc: d1),
            Self.rec("at least £1.545 million", "Oldcoft Ltd", "other connected companies", quote: "at least £1.545 million was transferred to other connected companies", doc: d1),
            Self.rec("more than £11.7 million", "Oldcoft Ltd", "various recipients", role: "payment",
                     quote: "payments of more than £11.7 million were made from Oldcoft Ltd’s current account", doc: d1)]
        let flows = CaseAIUnderstanding.partyFlows(records)
        let oldcoft = try #require(flows.first { $0.names.contains("Oldcoft Ltd") })
        #expect(oldcoft.names.contains("Oldcoft Ltd current account") && oldcoft.names.contains("Oldcoft Ltd Euro account"), "\(oldcoft.names)")
        #expect(oldcoft.inTotals == ["GBP": 13_900_000], "\(oldcoft.inTotals)")
        #expect(oldcoft.outTotals == ["GBP": 11_700_000, "EUR": 1_795_000], "\(oldcoft.outTotals)")
        // Both GBP figures are bounds: no exact GBP kept figure; the exact EUR one is computed.
        #expect(oldcoft.keptTotals["GBP"] == nil && oldcoft.keptTotals["EUR"] == -1_795_000, "\(oldcoft.keptTotals)")
        let line = CaseAIUnderstanding.flowLine(oldcoft, number: [d1: 1, d2: 2])
        #expect(line.contains("not an exact figure") && !line.contains("none recorded"), "\(line)")
        // The group payee stays its own party, never the holder.
        #expect(flows.contains { $0.names == ["Oldcoft Ltd and other connected companies"] })
        // "Old3 Ltd's account" is Old3 Ltd.
        let old3 = CaseAIUnderstanding.partyFlows([Self.rec("£500", "Old3 Ltd’s account", "X Holdings", quote: "q", doc: d1),
                                                   Self.rec("£700", "Oldcoft Ltd", "Old3 Ltd", quote: "q2", doc: d1)])
        #expect(old3.first { $0.names.contains("Old3 Ltd") }?.names.contains("Old3 Ltd’s account") == true)
    }

    @Test("Own accounts: money held for others, other holders and exact amounts are unchanged")
    func ownAccountNegatives() throws {
        let U = CaseAIUnderstanding.self
        #expect(U.ownAccount(["oldcoft", "current", "account"], of: ["oldcoft"]))
        #expect(U.ownAccount(["oldcoft", "euro", "account"], of: ["oldcoft"]))
        #expect(!U.ownAccount(["hanley", "moore", "client", "account"], of: ["hanley", "moore"]))   // clients' money
        #expect(!U.ownAccount(["oldcoft", "euro"], of: ["oldcoft"]))                               // no "account"
        #expect(!U.ownAccount(["oldcoft", "holdings", "account"], of: ["oldcoft"]))                // another name
        #expect(!U.ownAccount(["ab", "account"], of: ["ab"]))                                       // too short to be a name
        #expect(U.isBoundAmount("more than £13.9 million") && U.isBoundAmount("at least £1.545 million") && U.isBoundAmount("about $2m"))
        #expect(!U.isBoundAmount("£12,073,646") && !U.isBoundAmount("€1.795 million") && !U.isBoundAmount("180,000.00"))
        // Exact amounts keep their kept figure.
        let d = UUID()
        let flows = U.partyFlows([Self.rec("€600,000", "Client account", "Ardmore Ltd", date: "03/09/2026", quote: "a", doc: d),
                                  Self.rec("€550,000", "Ardmore Ltd", "Tidewell BV", date: "08/09/2026", quote: "b", doc: d)])
        let ardmore = try #require(flows.first { $0.names.contains("Ardmore Ltd") })
        #expect(ardmore.keptTotals == ["EUR": 50_000])
        #expect(U.flowLine(ardmore, number: [d: 1]).contains("kept (in − out) EUR 600,000 − EUR 550,000 = EUR 50,000"))
        // One record exact, the other a bound, for the same movement: exact.
        let mixed = U.partyFlows([Self.rec("£100", "A Corp", "B Corp", quote: "the transfer of £100 to B Corp", doc: d),
                                  Self.rec("about £100", "A Corp", "B Corp", quote: "the transfer of £100 to B Corp", doc: d),
                                  Self.rec("£40", "B Corp", "C Corp", quote: "c", doc: d)])
        #expect(mixed.first { $0.names.contains("B Corp") }?.keptTotals == ["GBP": 60])
    }

    @Test("'£1,042220' is the quote's £1,042,220; other digit differences and decimal commas are untouched")
    func misgroupedFigure() {
        let quote = "He allowed unarranged overdrafts on the Oldcocdt Ltd accounts to be used to make net payments of £1,042,220, most of which were transfers to connected companies."
        #expect(C.regroupingFigures("Net payments of £1,042220 were made from the Oldcocdt Ltd accounts.", quote: quote)
                == "Net payments of £1,042,220 were made from the Oldcocdt Ltd accounts.")
        #expect(C.regroupingFigures("Net payments of £1,042221 were made.", quote: quote) == "Net payments of £1,042221 were made.")
        #expect(C.regroupingFigures("Net payments of £1042,220 were made.", quote: quote) == "Net payments of £1,042,220 were made.")
        #expect(C.regroupingFigures("A fee of 12,50 euros.", quote: "a fee of 1,250 euros") == "A fee of 12,50 euros.")
        #expect(C.regroupingFigures("Payments of £1,042,220.", quote: quote) == "Payments of £1,042,220.")
        let passages = [C.Passage(objectID: UUID(), text: "Press release\n" + quote + "\n")]
        func verify(_ claim: String) -> C.Verification {
            C.verify(C.parse(#"{"status":"answered","claims":[{"text":""# + claim + #"","quote":""# + quote + #"","passage":1}]}"#)!,
                     passages: passages, question: "How much was moved?", person: nil)
        }
        let fixed = verify("Net payments of £1,042220 were made from the Oldcocdt Ltd accounts.")
        #expect(fixed.dropped.isEmpty && fixed.verified.first?.text == "Net payments of £1,042,220 were made from the Oldcocdt Ltd accounts.", "\(fixed.dropped)")
        #expect(verify("Net payments of £1,042221 were made from the Oldcocdt Ltd accounts.").dropped.count == 1)
    }
}
