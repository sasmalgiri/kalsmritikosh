//
//  SettlementConsumerRegressionTests.swift
//  KalsmritikoshTests
//
//  Owner instructions 2026-12-15, 3D kit §6.2 step 1 — regression-test the current consumer of the settlement check (the
//  phone's board, KalsmritikoshViewer/CaseBoard.swift, compiled into this bundle) BEFORE the shared resolver replaces its
//  rule. These are the behaviours the new rule must keep; the one behaviour it deliberately changes (a reversal that names
//  no original no longer settles a second debit) is pinned in SettlementRuleTests.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Settlement consumer regression (§6.2 step 1)")
struct SettlementConsumerRegressionTests {

    static func entry(_ day: String, _ kind: FAKind, _ amount: Decimal?, _ ref: String = "INV-77", currency: String = "EUR",
                      cites: [CaseCitation] = []) -> CaseChronologyEntry {
        CaseChronologyEntry(id: UUID(), day: day, what: kind.rawValue, kind: kind, amount: amount, currency: currency, reference: ref, citations: cites)
    }

    @Test("a duplicate invoice is not a duplicate payment while the statements are incomplete")
    func duplicateInvoiceIncomplete() {
        let e = [Self.entry("2026-02-20", .invoice, 600_000), Self.entry("2026-02-24", .invoice, 600_000), Self.entry("2026-03-02", .payment, 600_000)]
        let s = CaseSettlementCheck.check(e, statementComplete: false)
        #expect(s.count == 1 && s[0].invoiceCopies == 2 && s[0].debits == 1 && s[0].conclusion == .secondPaymentUnconfirmed)
    }

    @Test("one debit with complete statements is settled once; none is unpaid")
    func settledOnceAndUnpaid() {
        let once = CaseSettlementCheck.check([Self.entry("2026-02-20", .invoice, 600_000), Self.entry("2026-03-02", .payment, 600_000)], statementComplete: true)
        #expect(once.first?.conclusion == .settledOnce && once.first?.debits == 1)
        let none = CaseSettlementCheck.check([Self.entry("2026-02-20", .invoice, 600_000)], statementComplete: true)
        #expect(none.first?.conclusion == .unpaid && none.first?.debits == 0)
    }

    @Test("two debits and an unclassified credit: the credit's purpose is unresolved; two debits and nothing else: paid twice")
    func twoDebits() {
        let base = [Self.entry("2026-02-20", .invoice, 600_000), Self.entry("2026-03-02", .payment, 600_000), Self.entry("2026-03-05", .payment, 600_000)]
        #expect(CaseSettlementCheck.check(base + [Self.entry("2026-03-06", .unclassified, 600_000)], statementComplete: true).first?.conclusion == .creditUnresolved)
        #expect(CaseSettlementCheck.check(base, statementComplete: true).first?.conclusion == .secondPaymentMade)
    }

    @Test("different currency or amount is not the same invoice's payment")
    func otherCurrency() {
        let e = [Self.entry("2026-02-20", .invoice, 600_000), Self.entry("2026-03-02", .payment, 600_000, currency: "USD")]
        #expect(CaseSettlementCheck.check(e, statementComplete: true).first { $0.currency == "EUR" }?.debits == 0)
    }

    @Test("the account arithmetic is exact")
    func arithmetic() {
        #expect(CaseSettlementCheck.difference(opening: 1_000_000, movements: [-600_000, -600_000, 600_000], statedClosing: 400_000) == 0)
        #expect(CaseSettlementCheck.difference(opening: 0, movements: [-600_000, 500_000], statedClosing: 0) == 100_000)
    }
}
