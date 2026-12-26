//
//  SettlementRuleTests.swift
//  KalsmritikoshTests
//
//  Owner instructions 2026-12-15, 3D kit §6.2 and the production test matrix's Money row: the shared settlement/source
//  resolver (SyncCore/CaseDomain/CaseSettlementRule.swift) and its consumers — the phone's board check (compiled into this
//  bundle) and the Mac's invoice settlement (CaseMoneyModel `settlesRecordID`). Expected values are written by hand. The
//  INV-2041 source lines and their SHA-256 come from the kit's fixture, read from the repository (never bundled).
//

import CryptoKit
import Foundation
import Testing
@testable import Kalsmritikosh

private enum Money {
    static func debit(_ id: String, _ tx: String, _ amount: Decimal, account: String = "7718", currency: String = "INR",
                      lineage: String? = nil, day: String = "2026-03-05", ref: String = "INV-2041", check: CaseSourceCheck = .current) -> CaseLedgerObservation {
        CaseLedgerObservation(id: id, lineage: lineage ?? "B-01|\(tx)", account: account, statement: "B-01", transactionID: tx, day: day,
                              kind: .payment, amount: amount, currency: currency, reference: ref, check: check)
    }
    static func claim(_ tx: String, quote: String? = nil, authorised: Bool = true, version: Int? = 1, check: CaseSourceCheck = .current) -> CaseOriginalClaim {
        CaseOriginalClaim(transactionID: tx, citationID: "cite-\(tx)", evidenceVersion: version, authorised: authorised, check: check,
                          quote: quote ?? "Credit INR 10000 | R-19 | Reverses \(tx) | INV-2041")
    }
    static func credit(_ id: String, _ kind: FAKind, _ amount: Decimal, original: CaseOriginalClaim? = nil, account: String = "7718",
                       currency: String = "INR", lineage: String? = nil, tx: String = "R-19", check: CaseSourceCheck = .current) -> CaseLedgerObservation {
        CaseLedgerObservation(id: id, lineage: lineage ?? "B-01|\(id)", account: account, statement: "B-01", transactionID: tx, day: "2026-03-13",
                              kind: kind, amount: amount, currency: currency, reference: "INV-2041", check: check, original: original)
    }
    static let p41 = debit("p41", "P-41", 10_000)
    static let p42 = debit("p42", "P-42", 10_000, day: "2026-03-12")
}

@Suite("Settlement/source rule (3D kit §6.2) — Money test matrix")
struct SettlementRuleMoneyMatrixTests {

    @Test("an explicitly named, authorised, versioned, current original: full reversal of that debit only")
    func explicitFullReversal() throws {
        let r = CaseSettlementRule.resolve([Money.p41, Money.p42, Money.credit("r19", .reversal, 10_000, original: Money.claim("P-42"))], statementComplete: true)
        let c = try #require(r.credit("r19"))
        #expect(c.state == .fullReversal && c.originalTransactionID == "P-42" && c.originalObservationID == "p42" && c.reason == .explicitOriginal)
        #expect(c.basisIDs == ["r19", "cite-P-42", "p42"] && c.ruleVersion == CaseSettlementRule.version && !c.needsReview)
        let m = try #require(r.movement(account: "7718", currency: "INR"))
        #expect(m.grossDebit == 20_000 && m.credits == 10_000 && m.linkedCredits == 10_000 && m.netDebit == 10_000)
        #expect(m.population == ["p41", "p42", "r19"] && m.from == "2026-03-05" && m.to == "2026-03-13")
    }

    @Test("refund without an explicit target: an ordinary refund, never a reversal of a debit")
    func refundWithoutTarget() throws {
        let r = CaseSettlementRule.resolve([Money.p41, Money.p42, Money.credit("f", .refund, 10_000)], statementComplete: true)
        let c = try #require(r.credit("f"))
        #expect(c.state == .refund && c.originalTransactionID == nil && c.reason == .noExplicitOriginal && !c.isLinked)
        #expect(r.movement(account: "7718", currency: "INR")?.linkedCredits == 0)
        // A reversal naming no original is unresolved and goes to review.
        let rev = CaseSettlementRule.resolve([Money.p42, Money.credit("x", .reversal, 10_000)], statementComplete: true).credit("x")
        #expect(rev?.state == .unresolved && rev?.reason == .noExplicitOriginal && rev?.needsReview == true)
    }

    @Test("the same amount in another account is not the original")
    func otherAccount() {
        let c = CaseSettlementRule.resolve([Money.p42, Money.credit("x", .reversal, 10_000, original: Money.claim("P-42"), account: "9999")],
                                           statementComplete: true).credit("x")
        #expect(c?.state == .unresolved && c?.reason == .originalInOtherAccount && c?.originalTransactionID == nil)
    }

    @Test("a different currency is not reconciled")
    func otherCurrency() {
        let c = CaseSettlementRule.resolve([Money.p42, Money.credit("x", .reversal, 10_000, original: Money.claim("P-42"), currency: "USD")],
                                           statementComplete: true).credit("x")
        #expect(c?.state == .unresolved && c?.reason == .currencyDiffers)
    }

    @Test("a partial return is partial; returns beyond the original go to review")
    func partialReturn() {
        let obs = [Money.p42, Money.credit("a", .reversal, 4_000, original: Money.claim("P-42")),
                   Money.credit("b", .reversal, 6_000, original: Money.claim("P-42")),
                   Money.credit("c", .reversal, 1, original: Money.claim("P-42"))]
        let r = CaseSettlementRule.resolve(obs, statementComplete: true)
        #expect(r.credit("a")?.state == .partialReversal && r.credit("b")?.state == .partialReversal)
        #expect(r.credit("c")?.state == .unresolved && r.credit("c")?.reason == .exceedsOriginal && r.credit("c")?.originalObservationID == nil)
        #expect(r.movement(account: "7718", currency: "INR")?.linkedCredits == 10_000)
    }

    @Test("a duplicate import of a line counts once")
    func duplicateImport() throws {
        let again = Money.debit("p42-again", "P-42", 10_000, lineage: "B-01|P-42", day: "2026-03-12")
        let creditTwice = Money.credit("r19-again", .reversal, 10_000, original: Money.claim("P-42"), lineage: "B-01|r19")
        let r = CaseSettlementRule.resolve([Money.p41, Money.p42, again, Money.credit("r19", .reversal, 10_000, original: Money.claim("P-42")), creditTwice],
                                           statementComplete: true)
        #expect(r.duplicateImports["p42"] == ["p42-again"] && r.duplicateImports["r19"] == ["r19-again"])
        #expect(r.credits.count == 1 && r.credit("r19")?.state == .fullReversal && r.credit("r19")?.basisIDs.contains("r19-again") == true)
        let m = try #require(r.movement(account: "7718", currency: "INR"))
        #expect(m.grossDebit == 20_000 && m.credits == 10_000 && m.netDebit == 10_000)
    }

    @Test("a duplicated debit ID in one account is ambiguous: no original is chosen")
    func duplicateDebitID() {
        let twin = Money.debit("p42b", "P-42", 10_000, lineage: "B-02|P-42", day: "2026-03-12")
        let c = CaseSettlementRule.resolve([Money.p42, twin, Money.credit("x", .reversal, 10_000, original: Money.claim("P-42"))],
                                           statementComplete: true).credit("x")
        #expect(c?.state == .unresolved && c?.reason == .duplicateOriginalID && c?.originalTransactionID == nil)
    }

    @Test("an ordinary receipt is a receipt, even with the same amount and reference")
    func ordinaryReceipt() {
        let c = CaseSettlementRule.resolve([Money.p42, Money.credit("x", .receipt, 10_000)], statementComplete: true).credit("x")
        #expect(c?.state == .receipt && c?.reason == .ordinaryReceipt && c?.isLinked == false)
    }

    @Test("a missing invoice: the reference's debits are still checked, with no invoice copy counted and none invented")
    func missingInvoice() throws {
        let obs = [Money.p41, Money.p42]
        let r = CaseSettlementRule.resolve(obs, statementComplete: true)
        let d = try #require(CaseSettlementRule.duplicatePayments(invoices: [], observations: obs, result: r, statementComplete: true).first)
        #expect(d.reference == "INV-2041" && d.invoiceCopies == 0 && d.debitIDs == ["p41", "p42"] && d.conclusion == .secondPaymentMade)
    }

    @Test("an incomplete statement: no paid-twice and no settled-once conclusion, and no net movement")
    func incompleteStatement() throws {
        let obs = [Money.p41, Money.p42]
        let r = CaseSettlementRule.resolve(obs, statementComplete: false, gaps: [.missingPart("B-01 page 3")])
        let d = try #require(CaseSettlementRule.duplicatePayments(invoices: [], observations: obs, result: r, statementComplete: false).first)
        #expect(d.conclusion == .incomplete)
        let m = try #require(r.movement(account: "7718", currency: "INR"))
        #expect(m.grossDebit == 20_000 && m.netDebit == nil && m.blockers == [.missingPart("B-01 page 3")])
        let one = CaseSettlementRule.duplicatePayments(invoices: [("INV-2041", 10_000, "INR")], observations: [Money.p41],
                                                       result: CaseSettlementRule.resolve([Money.p41], statementComplete: false), statementComplete: false)
        #expect(one.first?.conclusion == .secondPaymentUnconfirmed)
    }

    @Test("a conflicting credit: one line read two ways, or two credits each claiming the whole debit — never allocated twice")
    func conflictingCredit() {
        let twoWays = [Money.p42, Money.credit("r19", .reversal, 10_000, original: Money.claim("P-42"), lineage: "B-01|line3"),
                       Money.credit("r19-receipt", .receipt, 10_000, lineage: "B-01|line3")]
        let a = CaseSettlementRule.resolve(twoWays, statementComplete: true)
        #expect(a.credit("r19")?.state == .unresolved && a.credit("r19")?.reason == .conflictingRecords)
        #expect(a.movement(account: "7718", currency: "INR")?.netDebit == nil)
        let both = [Money.p42, Money.credit("x", .reversal, 10_000, original: Money.claim("P-42"), tx: "R-19"),
                    Money.credit("y", .reversal, 10_000, original: Money.claim("P-42"), tx: "R-20")]
        let b = CaseSettlementRule.resolve(both, statementComplete: true)
        #expect(b.credit("x")?.state == .fullReversal && b.credit("y")?.state == .unresolved && b.credit("y")?.reason == .exceedsOriginal)
        #expect(b.credits.filter { $0.originalObservationID == "p42" }.count == 1)
    }

    @Test("the citation must be authorised, versioned, current and name the original as a whole token")
    func citationChecks() {
        func reason(_ claim: CaseOriginalClaim) -> CaseCreditReason? {
            CaseSettlementRule.resolve([Money.p42, Money.credit("x", .reversal, 10_000, original: claim)], statementComplete: true).credit("x")?.reason
        }
        #expect(reason(Money.claim("P-42", authorised: false)) == .citationNotAuthorised)
        #expect(reason(Money.claim("P-42", version: nil)) == .citationNotVersioned)
        #expect(reason(Money.claim("P-42", check: .stale)) == .citationNotCurrent)
        #expect(reason(Money.claim("P-42", quote: "Reverses P-421")) == .citationDoesNotNameOriginal)
        #expect(reason(Money.claim("P-42", quote: "Credit R-19 INV-2041")) == .citationDoesNotNameOriginal, "a reference alone names no original")
        #expect(reason(Money.claim("P-42")) == .explicitOriginal)
        #expect(CaseSettlementRule.names("Reverses P-42.", "P-42") && !CaseSettlementRule.names("Reverses P-42", "P-4"))
    }

    @Test("amounts are exact at the currency's minor units")
    func minorUnits() {
        #expect(CaseSettlementRule.valid(Decimal(string: "10000.50")!, "INR") && !CaseSettlementRule.valid(Decimal(string: "10000.505")!, "INR"))
        #expect(CaseSettlementRule.valid(1000, "JPY") && !CaseSettlementRule.valid(Decimal(string: "1000.5")!, "JPY"))
        #expect(!CaseSettlementRule.valid(10, "") && !CaseSettlementRule.valid(10, FAMoney.ambiguousDollar))
        let c = CaseSettlementRule.resolve([Money.p42, Money.credit("x", .reversal, Decimal(string: "10000.001")!, original: Money.claim("P-42"))],
                                           statementComplete: true).credit("x")
        #expect(c?.reason == .amountUnreadable)
    }
}

// MARK: - INV-2041 states (the kit's fixture)

@Suite("Settlement/source rule — INV-2041 missing / received / altered copy")
struct SettlementRuleINV2041Tests {

    static let kit = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("docs/owner-instructions-2026-12-15/3d-kit/INV-2041-reference.json")

    struct Line { let page: Int; let line: String; let sha: String }

    static func lines() throws -> [Line] {
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: kit)) as? [String: Any])
        let raw = try #require(json["sourceLines"] as? [[String: Any]])
        return raw.compactMap { r in
            guard let p = r["page"] as? Int, let l = r["line"] as? String, let s = r["sha256"] as? String else { return nil }
            return Line(page: p, line: l, sha: s)
        }
    }

    static func sha(_ s: String) -> String { SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }

    /// A statement line read as a ledger observation; its source check is the expected digest against the bytes held now.
    static func observation(_ l: Line, held: String) -> CaseLedgerObservation {
        let f = held.components(separatedBy: " | ")
        let check: CaseSourceCheck = sha(held) == l.sha ? .current : .failed
        let credit = f[2].hasPrefix("Credit")
        let parts = f[2].split(separator: " ")
        let amount = Decimal(string: String(parts.last ?? ""), locale: Locale(identifier: "en_US_POSIX"))
        let account = String(f[1].split(separator: " ").last ?? "")
        var original: CaseOriginalClaim?
        if credit, let named = f.first(where: { $0.hasPrefix("Reverses ") }) {
            original = CaseOriginalClaim(transactionID: String(named.dropFirst("Reverses ".count)), citationID: "B-01 p\(l.page) v1",
                                         evidenceVersion: 1, authorised: true, check: check, quote: held)
        }
        return CaseLedgerObservation(id: f[3], lineage: "B-01|page \(l.page)|line 1", account: account, statement: "B-01", transactionID: f[3],
                                     day: f[0], kind: credit ? .reversal : .payment, amount: amount, currency: String(parts[1]),
                                     reference: "INV-2041", check: check, original: original)
    }

    @Test("missing: two debits of ₹10,000 referencing INV-2041; gross ₹20,000; net and settlement unresolved; no paid twice")
    func missing() throws {
        let l = try Self.lines()
        let obs = l.prefix(2).map { Self.observation($0, held: $0.line) }
        let r = CaseSettlementRule.resolve(obs, statementComplete: false, gaps: [.missingPart("B-01 page 3")])
        let m = try #require(r.movement(account: "7718", currency: "INR"))
        #expect(m.grossDebit == 20_000 && m.netDebit == nil && r.credits.isEmpty)
        let d = CaseSettlementRule.duplicatePayments(invoices: [], observations: obs, result: r, statementComplete: false)
        #expect(d.first?.conclusion == .incomplete && d.first?.invoiceCopies == 0, "an invoice reference is not an invoice; none is invented")
    }

    @Test("received: R-19 explicitly reverses P-42; net debit ₹10,000; the supporting line is the basis")
    func received() throws {
        let l = try Self.lines()
        let obs = l.map { Self.observation($0, held: $0.line) }
        #expect(obs.allSatisfy { $0.check == .current }, "the three digests match the fixture")
        let r = CaseSettlementRule.resolve(obs, statementComplete: true)
        let c = try #require(r.credit("R-19"))
        #expect(c.state == .fullReversal && c.originalTransactionID == "P-42" && c.basisIDs.contains("B-01 p3 v1"))
        let m = try #require(r.movement(account: "7718", currency: "INR"))
        #expect(m.grossDebit == 20_000 && m.linkedCredits == 10_000 && m.netDebit == 10_000)
        let d = CaseSettlementRule.duplicatePayments(invoices: [], observations: obs, result: r, statementComplete: true)
        #expect(d.first?.reversedDebitIDs == ["P-42"] && d.first?.conclusion == .secondDebitReversed)
    }

    @Test("altered copy: 'Reverses P-41' fails the unchanged digest — reliance withdrawn, no reassignment to P-41, no net")
    func altered() throws {
        let l = try Self.lines()
        let changed = l[2].line.replacingOccurrences(of: "Reverses P-42", with: "Reverses P-41")
        let obs = [Self.observation(l[0], held: l[0].line), Self.observation(l[1], held: l[1].line), Self.observation(l[2], held: changed)]
        #expect(obs[2].check == .failed)
        let r = CaseSettlementRule.resolve(obs, statementComplete: true)
        let c = try #require(r.credit("R-19"))
        #expect(c.state == .unresolved && c.reason == .sourceNotCurrent && c.originalTransactionID == nil && c.originalObservationID == nil)
        let m = try #require(r.movement(account: "7718", currency: "INR"))
        #expect(m.netDebit == nil && m.linkedCredits == 0 && m.blockers.contains(.sourceNotCurrent("R-19")))
        let d = CaseSettlementRule.duplicatePayments(invoices: [], observations: obs, result: r, statementComplete: true)
        #expect(d.first?.reversedDebitIDs.isEmpty == true && d.first?.conclusion == .creditUnresolved)
    }
}

// MARK: - Consumers

@Suite("Settlement/source rule — consumers (phone board, Mac invoice settlement)")
struct SettlementRuleConsumerTests {

    @Test("phone board: a reversal recorded without an original transaction no longer settles a second debit (deliberate change)")
    func boardReversalWithoutOriginal() {
        let e = [SettlementConsumerRegressionTests.entry("2026-02-20", .invoice, 600_000),
                 SettlementConsumerRegressionTests.entry("2026-03-02", .payment, 600_000),
                 SettlementConsumerRegressionTests.entry("2026-03-05", .payment, 600_000),
                 SettlementConsumerRegressionTests.entry("2026-03-06", .reversal, 600_000)]
        let s = CaseSettlementCheck.check(e, statementComplete: true)
        #expect(s.first?.conclusion == .creditUnresolved && s.first?.reversals == 0 && s.first?.unclassifiedCredits == 1)
        #expect(s.first?.ruleVersion == CaseSettlementRule.version)
        #expect(CaseSettlementCheck.check(e, statementComplete: false).first?.conclusion == .incomplete, "no paid-twice while incomplete")
    }

    @Test("phone board: one line recorded unclassified then classified counts once; a flagged citation withdraws reliance")
    func boardLineageAndFlags() {
        let ev = UUID(), cite = UUID()
        func c(_ id: UUID) -> CaseCitation {
            CaseCitation(id: id, evidenceID: ev, version: 2, part: 2, partSHA: "sha2", passageID: UUID(uuidString: "00000000-0000-0000-0000-000000000002"),
                         locator: .page, start: 0, end: 1, quote: "2026-03-06 Credit reversal", stance: .supports)
        }
        let unclassified = SettlementConsumerRegressionTests.entry("2026-03-06", .unclassified, 600_000, cites: [c(cite)])
        let reversal = SettlementConsumerRegressionTests.entry("2026-03-06", .reversal, 600_000, cites: [c(UUID())])
        let obs = CaseSettlementCheck.observations([unclassified, reversal], flagged: [])
        let r = CaseSettlementRule.resolve(obs, statementComplete: true)
        #expect(r.credits.count == 1 && r.credits.first?.state == .unresolved && r.credits.first?.reason == .noExplicitOriginal)
        let stale = CaseSettlementCheck.observations([unclassified], flagged: [cite])
        #expect(stale.first?.check == .stale)
    }

    @Test("Mac: a refund linked to an invoice does not reduce what is outstanding; over-settlement is a lead, not a conclusion")
    @MainActor
    func macInvoiceSettlement() async throws {
        let f = try await CaseFileTests.fixture(title: "Settlement rule")
        let x = try await f.file.addMoneyAccount(caseID: f.caseID, identifier: "1001", actor: "Ada")
        let y = try await f.file.addMoneyAccount(caseID: f.caseID, identifier: "2001", actor: "Ada")
        func input(_ kind: CaseMoneyKind, _ amount: String, _ date: String, _ ref: String, settles: UUID?) -> CaseMoneyRecordInput {
            var i = CaseMoneyRecordInput(kind: kind, amountText: amount)
            i.date = date; i.reference = ref; i.payerAccountID = kind == .refund ? y : x; i.payeeAccountID = kind == .refund ? x : y
            i.settlesRecordID = settles
            return i
        }
        let invoice = try await f.file.recordMoney(caseID: f.caseID, input(.invoice, "USD 1,000", "2026-01-02", "INV-9", settles: nil), actor: "Ada")
        _ = try await f.file.recordMoney(caseID: f.caseID, input(.payment, "USD 600", "2026-01-10", "W-1", settles: invoice), actor: "Ada")
        _ = try await f.file.recordMoney(caseID: f.caseID, input(.refund, "USD 300", "2026-01-12", "RF-1", settles: invoice), actor: "Ada")
        var (by, warnings) = try await f.file.moneyLedger(caseID: f.caseID).outcomes()
        #expect(by["USD"]?.outstanding.amount == 400, "the refund is not a payment of the invoice")
        // One refund: the English singular form (3f3badd1 added the plural forms the other ten languages had).
        #expect(warnings.contains { $0.contains("1 refund or reversal is linked to an invoice") }, "\(warnings)")
        _ = try await f.file.recordMoney(caseID: f.caseID, input(.payment, "USD 600", "2026-01-20", "W-2", settles: invoice), actor: "Ada")
        (by, warnings) = try await f.file.moneyLedger(caseID: f.caseID).outcomes()
        #expect((by["USD"]?.outstanding.amount ?? 0) == 0)
        #expect(warnings.contains { $0.contains("settled by more than its amount") })
    }
}
