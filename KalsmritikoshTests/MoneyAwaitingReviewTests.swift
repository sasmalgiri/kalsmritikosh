//
//  MoneyAwaitingReviewTests.swift
//  KalsmritikoshTests
//
//  Investigator's run of the solved INV-104 case (2026-12-16, docs/evidence/investigator-run-2026-12-16): Auto-fill recorded an
//  18,000 from a closed earlier case as a payment of the case, and the exported money report counted it (gross 118,000, net
//  118,000) although the record was "not reviewed". Since then: a record Auto-fill added outside a bank statement stays out of
//  every figure until a person accepts it; it is listed apart. Statement rows count as before. The AI's kind for a statement
//  row is matched by the row's reference, never by amount alone.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Money — auto-filled records await review before they count")
struct MoneyAwaitingReviewTests {

    @Test("An auto-filled narrative amount is listed, not counted, until accepted; a statement row counts at once")
    func pendingStaysOutOfFigures() async throws {
        let f = try await CaseFileTests.fixture(title: "INV-104 figures")
        let actor = "Ada"
        // A bank-statement payment (column-exact) and a narrative amount Auto-fill found in a closed earlier case's summary.
        var paid = CaseMoneyRecordInput(kind: .payment, amountText: "INR 50,000")
        paid.currency = "INR"; paid.date = "2026-03-06"; paid.reference = "UTR KS-77120"; paid.payeeName = "Kestrova Supplies Pvt Ltd"
        let paidID = try await f.file.recordMoney(caseID: f.caseID, paid, actor: actor)
        var prior = CaseMoneyRecordInput(kind: .payment, amountText: "INR 18,000")
        prior.currency = "INR"; prior.payeeName = "account 8804"; prior.quote = "A payment of INR 18,000 to account 8804 was disputed and later settled by a credit note."
        let priorID = try await f.file.recordMoney(caseID: f.caseID, prior, actor: actor)

        // Both logged as an Auto-fill run's items (the 50,000 stands in for a statement row below; here neither is a statement row).
        let repo = CaseAutoFillRepository(database: f.db)
        let run = try await repo.startRun(caseID: f.caseID, trigger: "test", actor: actor)
        try await repo.recordItem(runID: run, caseID: f.caseID, kind: .money, recordID: paidID, label: "INR 50,000")
        try await repo.recordItem(runID: run, caseID: f.caseID, kind: .money, recordID: priorID, label: "INR 18,000")
        try await repo.finishRun(run, summary: "test")

        var ledger = try await f.file.moneyLedger(caseID: f.caseID)
        #expect(ledger.awaitingReview == [paidID, priorID], "both auto-filled outside a statement: both await review")
        var o = ledger.outcomes().byCurrency["INR"]
        #expect(o == nil || o?.grossPaid.amount == 0, "nothing counts before acceptance")
        #expect(ledger.awaitingReviewRecords.count == 2)
        let report = CaseMoneyReport.markdown(ledger)
        #expect(report.contains("awaiting your review"), "the report says what waits: \(report)")

        // The person accepts the bank payment, rejects nothing yet: only the accepted record counts.
        let items = try await repo.items(caseID: f.caseID)
        let paidItem = try #require(items.first { $0.recordID == paidID })
        try await repo.accept(caseID: f.caseID, itemIDs: [paidItem.id], by: actor)
        ledger = try await f.file.moneyLedger(caseID: f.caseID)
        #expect(ledger.awaitingReview == [priorID])
        o = try #require(ledger.outcomes().byCurrency["INR"])
        #expect(o?.grossPaid.amount == 50_000 && o?.netOutflow == 50_000, "the accepted payment counts, the pending 18,000 does not: \(String(describing: o))")

        // A statement row is column-exact bank data: it counts even while its Auto-fill item is pending.
        let acct = try await f.file.addMoneyAccount(caseID: f.caseID, identifier: "3391", institution: "Wenmoor Coast Bank", currency: "INR", actor: actor)
        let st = try await f.file.addMoneyStatement(caseID: f.caseID, accountID: acct, periodStart: "2026-03-01", periodEnd: "2026-03-31", opening: nil, closing: nil, currency: "INR", actor: actor)
        let rows = try await f.file.importStatementRows(caseID: f.caseID, statementID: st, text: """
            | Date | Time | Description | Reference | Debit | Credit |
            |---|---|---|---|---|---|
            | 2026-03-11 | 16:05 | Transfer to Kestrova Supplies Pvt Ltd, a/c 8804 | UTR KS-77985 | INR 50,000 | |
            """, actor: actor)
        let row = try #require(rows.first)
        let run2 = try await repo.startRun(caseID: f.caseID, trigger: "test", actor: actor)
        try await repo.recordItem(runID: run2, caseID: f.caseID, kind: .money, recordID: row, label: "statement row")
        try await repo.finishRun(run2, summary: "test")
        ledger = try await f.file.moneyLedger(caseID: f.caseID)
        #expect(!ledger.awaitingReview.contains(row), "a statement row never waits")
        o = try #require(ledger.outcomes().byCurrency["INR"])
        #expect(o?.grossPaid.amount == 100_000, "both bank payments count; the narrative 18,000 still waits: \(String(describing: o))")
    }

    @Test("A statement row's AI kind is matched by its reference, never by amount alone; a lone amount matches by amount")
    func statementRowClassification() {
        let doc = UUID()
        func money(_ amount: String, _ kind: String, quote: String) -> CaseAIRecord {
            var r = CaseAIRecord(id: UUID(), kind: .fact, text: "\(amount) — \(kind)", origin: "test")
            r.entityType = CaseAIRecord.moneyType; r.role = kind; r.relation = amount; r.quote = quote; r.document = doc
            return r
        }
        let records = [
            money("INR 50,000", "payment", quote: "| 2026-03-06 | 11:42 | Transfer to Kestrova Supplies Pvt Ltd, a/c 8804 | UTR KS-77120 | INR 50,000 | |"),
            money("INR 50,000", "payment", quote: "| 2026-03-11 | 16:05 | Transfer to Kestrova Supplies Pvt Ltd, a/c 8804 | UTR KS-77985 | INR 50,000 | |"),
            money("INR 50,000", "refund", quote: "| 2026-03-19 | 10:17 | Refund from Kestrova Supplies Pvt Ltd, a/c 8804 | UTR KS-78410 | | INR 50,000 |"),
            money("INR 18,000", "payment", quote: "A payment of INR 18,000 to account 8804 was disputed"),
        ]
        typealias U = CaseAIUnderstanding
        #expect(U.classification(statementRowReference: "UTR KS-78410", date: "2026-03-19", amount: "INR 50,000", document: doc, in: records) == "refund")
        #expect(U.classification(statementRowReference: "UTR KS-77985", date: "2026-03-11", amount: "INR 50,000", document: doc, in: records) == "payment")
        #expect(U.classification(statementRowReference: "UTR KS-99999", date: nil, amount: "INR 50,000", document: doc, in: records) == nil, "an unknown reference matches nothing — not the first 50,000")
        #expect(U.classification(statementRowReference: nil, date: "2026-03-19", amount: "INR 50,000", document: doc, in: records) == "refund", "no reference: the day decides")
        #expect(U.classification(statementRowReference: nil, date: nil, amount: "INR 50,000", document: doc, in: records) == nil, "three equal amounts, no reference, no day: nothing decides")
        #expect(U.classification(statementRowReference: nil, date: nil, amount: "INR 18,000", document: doc, in: records) == "payment", "a lone amount matches by amount")
    }
}
