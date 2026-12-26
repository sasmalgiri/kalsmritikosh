//
//  GapReviewE04Tests.swift
//  KalsmritikoshTests
//
//  Gap review 2026-12-12 E04 (P0) — the calculation behind a consequential money answer. Offline: the composer's
//  deterministic half with the reader's conclusion given (no provider, no network). The Vantage Quay answer of the recorded
//  FAIR12-LIVE run, then the audit's variations — the date, October removed, the statement twice, an unrelated account,
//  a reversal — and an unseen case in another currency and layout. Nothing here is specific to one fixture: the check reads
//  any statement with a balance column.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Gap review E04 — a shortfall answer shows its calculation; a conflicting conclusion is withheld")
struct GapReviewE04Tests {
    typealias C = VerifiedAnswerComposer
    typealias B = BalanceShortfallCheck

    static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static func fixture(_ name: String) -> String {
        (try? String(contentsOf: repoRoot.appendingPathComponent("KalsmritikoshTests/Fixtures/AgentEvalHard/hard-vantage/" + name),
                     encoding: .utf8)) ?? ""
    }

    static let missing = "How much of the buyers' deposits is missing from the client account?"
    static let vantageConclusion = "At 31/10/2026 the client account held EUR 100,000 less than the EUR 2,400,000 of deposits. The real gap in "
        + "deposit money is EUR 600,000: that much was paid to Ardmore on 03/09/2026, and the EUR 500,000 that narrowed the gap came "
        + "from Tidewell Holdings, which is not a purchaser. Tidewell had itself just received EUR 550,000 from Ardmore."

    /// A fixed-column statement: date, narrative, debit, credit, balance (blank cells stay blank).
    static func statement(account: String? = "SMITH & CO CLIENT ACCOUNT", currency: String? = "EUR",
                          _ rows: [(String, String, String, String, String)]) -> String {
        func pad(_ s: String, _ n: Int) -> String { s.padding(toLength: n, withPad: " ", startingAt: 0) }
        func lpad(_ s: String, _ n: Int) -> String { String(repeating: " ", count: max(0, n - s.count)) + s }
        let cur = currency.map { " (\($0))" } ?? ""
        var out = "BANK STATEMENT\n" + (account.map { "Account name: \($0)\n" } ?? "") + "\n"
        out += pad("Date", 12) + pad("Narrative", 44) + lpad("Debit" + cur, 16) + lpad("Credit" + cur, 16) + lpad("Balance" + cur, 18) + "\n"
        for r in rows { out += pad(r.0, 12) + pad(r.1, 44) + lpad(r.2, 16) + lpad(r.3, 16) + lpad(r.4, 18) + "\n" }
        return out
    }

    static let vantageRows: [(String, String, String, String, String)] = [
        ("01/09/2026", "Balance forward", "", "", "2,400,000.00"),
        ("03/09/2026", "Transfer out ARDMORE", "600,000.00", "", "1,800,000.00"),
        ("30/09/2026", "Balance at month end", "", "", "1,800,000.00"),
        ("02/10/2026", "Transfer in TIDEWELL", "", "500,000.00", "2,300,000.00"),
        ("31/10/2026", "Balance at month end", "", "", "2,300,000.00"),
    ]
    static let deposits = "Twelve purchasers each paid a booking deposit of EUR 200,000: EUR 2,400,000 in all."

    static func passages(_ texts: [String]) -> [C.Passage] {
        texts.enumerated().map { C.Passage(objectID: UUID(), text: $0.element, fileName: "doc-\($0.offset + 1).txt") }
    }

    static func answer(_ conclusion: String, question: String = missing, passages: [C.Passage]) -> VerifiedAnswer {
        // Every line holding a figure, as a checked statement of its document (the composer's own check reads these quotes).
        var claims: [C.VerifiedClaim] = []
        for (i, p) in passages.enumerated() {
            for line in p.text.components(separatedBy: .newlines) where line.range(of: #"\d"#, options: .regularExpression) != nil {
                claims.append(C.VerifiedClaim(text: line, quote: line, passage: i + 1))
            }
        }
        return C.answered(claims, passages: passages, dropped: 0, conclusion: conclusion,
                          arithmetic: ["2,400,000 − 2,300,000 = 100,000", "2,400,000 − 1,800,000 = 600,000"],
                          question: question, answersQuestion: question)
    }

    @Test("Vantage Quay (the recorded answer): the €600,000 “real gap” is withheld; both periods are shown, the later receipt kept apart, each line citable")
    func vantage() throws {
        let names = ["vantage-press-article.txt", "vantage-bank-statement-client-account-5150.txt", "vantage-client-account-ledger.csv",
                     "vantage-escrow-agreement.md", "vantage-bank-statement-tidewell-ing.txt", "vantage-bank-statement-ardmore-2218.csv"]
        let ps = names.map { C.Passage(objectID: UUID(), text: Self.fixture($0), fileName: $0) }
        #expect(ps.allSatisfy { !$0.text.isEmpty })
        let r = try #require(B.check(question: Self.missing, conclusion: Self.vantageConclusion, passages: ps))
        #expect(r.conflict?.contains("EUR 600,000") == true)
        let text = r.lines.joined(separator: "\n")
        #expect(text.contains("HANLEY & MOORE SOLICITORS CLIENT ACCOUNT (EUR) — vantage-bank-statement-client-account-5150.txt"))
        #expect(text.contains("At 31/10/2026 the account was EUR 100,000 below EUR 2,400,000. At 30/09/2026 it was EUR 600,000 below."))
        #expect(text.contains("Money received after 30/09/2026 — 02/10/2026 (+EUR 500,000) — needs separate verification"))
        #expect(text.contains("does not establish a loss, or who is responsible"))
        // The composed answer: the conclusion is not shown; the calculation and the statement lines are, and each line is cited.
        let claims = [C.VerifiedClaim(text: "The client account stood at 2,300,000.00 at the end of October.",
                                      quote: "31/10/2026  Balance at month end", passage: 2)]
        let a = C.answered(claims, passages: ps, dropped: 0, conclusion: Self.vantageConclusion,
                           arithmetic: ["2,400,000 − 2,300,000 = 100,000", "2,400,000 − 1,800,000 = 600,000"],
                           question: Self.missing, answersQuestion: Self.missing)
        #expect(!a.body.contains(C.conclusionLabel))
        #expect(a.body.contains("(The AI's conclusion is not shown: its shortfall figure EUR 600,000 is the difference at an earlier date"))
        #expect(a.body.contains(B.label))
        #expect(a.citations.contains { $0.snippet.hasPrefix("30/09/2026") } && a.citations.contains { $0.snippet.hasPrefix("31/10/2026") })
        #expect(a.confidence.value <= 0.4)
    }

    @Test("The case path's document text (spacing collapsed to one space): every balance line is still read, a debit-only line is not")
    func collapsedSpacing() throws {
        func collapse(_ t: String) -> String { t.replacingOccurrences(of: #" {2,}"#, with: " ", options: .regularExpression) }
        let st = collapse(Self.fixture("vantage-bank-statement-client-account-5150.txt"))
        let s = try #require(B.series(C.Passage(objectID: UUID(), text: st), index: 0))
        #expect(s.rows.map(\.day.text) == ["01/09/2026", "03/09/2026", "30/09/2026", "02/10/2026", "31/10/2026"])
        #expect(s.rows.map(\.balance) == [2_400_000, 1_800_000, 1_800_000, 2_300_000, 2_300_000])
        let r = try #require(B.check(question: Self.missing, conclusion: Self.vantageConclusion,
                                     passages: Self.passages([st, Self.deposits])))
        #expect(r.lines.contains { $0.contains("Money received after 30/09/2026 — 02/10/2026 (+EUR 500,000)") })
        let gaps = collapse(Self.statement([("01/09/2026", "Balance forward", "", "", "2,400,000.00"),
                                            ("03/09/2026", "Transfer out", "600,000.00", "", ""),
                                            ("30/09/2026", "Balance at month end", "", "", "1,800,000.00")]))
        #expect(B.series(C.Passage(objectID: UUID(), text: gaps), index: 0)?.rows.map(\.balance) == [2_400_000, 1_800_000])
    }

    @Test("A correct answer that dates each period is shown, with the periods beside it")
    func datedPeriodsShown() {
        let ps = Self.passages([Self.statement(Self.vantageRows), Self.deposits])
        let ok = "At 31/10/2026 the account was EUR 100,000 below the EUR 2,400,000 of deposits; at 30/09/2026 it was EUR 600,000 below."
        let a = Self.answer(ok, passages: ps)
        #expect(a.body.contains(C.conclusionLabel), "a dated, correct answer was withheld")
        #expect(a.body.contains(B.label) && a.body.contains("At 30/09/2026 it was EUR 600,000 below."))
    }

    @Test("Vary the date: asked for 30 September, EUR 600,000 is right and EUR 100,000 conflicts")
    func varyTheDate() {
        let ps = Self.passages([Self.statement(Self.vantageRows), Self.deposits])
        let q = "How much of the deposits was missing from the client account on 30 September 2026?"
        let right = B.check(question: q, conclusion: "EUR 600,000 of the EUR 2,400,000 was missing.", passages: ps)
        #expect(right == nil || right?.conflict == nil)
        let wrong = B.check(question: q, conclusion: "EUR 100,000 of the EUR 2,400,000 was missing.", passages: ps)
        #expect(wrong?.conflict?.contains("30/09/2026") == true)
    }

    @Test("Remove October: the last balance is 30 September, so EUR 600,000 stands")
    func removeOctober() {
        let ps = Self.passages([Self.statement(Array(Self.vantageRows.prefix(3))), Self.deposits])
        let r = B.check(question: Self.missing, conclusion: "The real gap is EUR 600,000 of the EUR 2,400,000.", passages: ps)
        #expect(r?.conflict == nil)
        #expect(Self.answer("The real gap is EUR 600,000 of the EUR 2,400,000.", passages: ps).body.contains(C.conclusionLabel))
    }

    @Test("The statement twice: one set of periods, the same conflict")
    func duplicateStatement() throws {
        let st = Self.statement(Self.vantageRows)
        let one = try #require(B.check(question: Self.missing, conclusion: Self.vantageConclusion, passages: Self.passages([st, Self.deposits])))
        let two = try #require(B.check(question: Self.missing, conclusion: Self.vantageConclusion, passages: Self.passages([st, st, Self.deposits])))
        #expect(one.conflict != nil && two.conflict != nil)
        #expect(one.lines.count == two.lines.count && two.cited.count == Self.vantageRows.count)
    }

    @Test("An unrelated account is never mixed in — not by a later date, not by one matching figure")
    func unrelatedAccount() throws {
        let other = Self.statement(account: "BRENNAN TRADING LTD", [
            ("15/11/2026", "Balance forward", "", "", "1,800,000.00"),
            ("30/11/2026", "Balance at month end", "", "", "1,950,000.00"),
        ])
        let r = try #require(B.check(question: Self.missing, conclusion: Self.vantageConclusion,
                                     passages: Self.passages([other, Self.statement(Self.vantageRows), Self.deposits])))
        let text = r.lines.joined(separator: "\n")
        #expect(text.contains("SMITH & CO CLIENT ACCOUNT") && !text.contains("BRENNAN"))
        #expect(text.contains("At 31/10/2026 the account was EUR 100,000 below") && r.conflict != nil)
    }

    @Test("A reversal: the receipt reversed, the last balance gives EUR 600,000 again; EUR 100,000 then conflicts")
    func reversal() {
        let rows = Self.vantageRows.prefix(4) + [
            ("15/10/2026", "Reversal of transfer in TIDEWELL", "500,000.00", "", "1,800,000.00"),
            ("31/10/2026", "Balance at month end", "", "", "1,800,000.00"),
        ]
        let ps = Self.passages([Self.statement(Array(rows)), Self.deposits])
        let right = B.check(question: Self.missing, conclusion: "EUR 600,000 of the EUR 2,400,000 is missing.", passages: ps)
        #expect(right?.conflict == nil)
        let wrong = B.check(question: Self.missing, conclusion: "Only EUR 100,000 of the EUR 2,400,000 is missing.", passages: ps)
        #expect(wrong?.conflict != nil)
        #expect(wrong?.lines.contains { $0.hasPrefix("15/10/2026: balance EUR 1,800,000") } == true)
    }

    @Test("A definitive shortfall needs the account and the currency stated; a debit-only line is not a balance")
    func requirements() {
        let bare = Self.statement(account: nil, currency: nil, Array(Self.vantageRows.prefix(3)))
        let r = B.check(question: Self.missing, conclusion: "EUR 600,000 of the EUR 2,400,000 is missing.", passages: Self.passages([bare, Self.deposits]))
        #expect(r?.conflict?.contains("the account or the currency") == true)
        #expect(r?.lines.contains { $0.contains("Not a definitive shortfall") } == true)
        // A line with a debit and no balance is not read as a balance.
        let gaps = Self.statement([("01/09/2026", "Balance forward", "", "", "2,400,000.00"),
                                   ("03/09/2026", "Transfer out", "600,000.00", "", ""),
                                   ("30/09/2026", "Balance at month end", "", "", "1,800,000.00")])
        let s = B.series(C.Passage(objectID: UUID(), text: gaps), index: 0)
        #expect(s?.rows.map(\.balance) == [2_400_000, 1_800_000])
    }

    @Test("An unseen case: a GBP trust account in comma-separated rows, another wording; the earlier gap stated as the shortfall is withheld")
    func unseenCase() throws {
        let csv = """
        Account name: Marlow Lettings Client Trust Account
        Date,Details,Paid out GBP,Paid in GBP,Balance GBP
        2026-01-31,Closing balance,,,750000.00
        2026-02-14,Payment to Kestrel Build,60000.00,,690000.00
        2026-02-28,Closing balance,,,690000.00
        2026-03-09,Receipt from M. Okafor,,45000.00,735000.00
        2026-03-31,Closing balance,,,735000.00
        """
        let held = "The tenants' deposits held for clients total GBP 750,000."
        let ps = Self.passages([held, csv])
        let q = "Is any client money missing from the trust account, and how much?"
        let r = try #require(B.check(question: q, conclusion: "GBP 60,000 of the GBP 750,000 held for clients is missing.", passages: ps))
        #expect(r.conflict != nil)
        #expect(r.lines.contains { $0.contains("At 31/03/2026 the account was GBP 15,000 below GBP 750,000. At 28/02/2026 it was GBP 60,000 below.") })
        #expect(r.lines.contains { $0.contains("09/03/2026 (+GBP 45,000)") })
        // Dated, it stands.
        let dated = B.check(question: q, conclusion: "At 31/03/2026 GBP 15,000 of the GBP 750,000 was missing; at 28/02/2026 GBP 60,000.", passages: ps)
        #expect(dated?.conflict == nil)
    }

    @Test("Not a shortfall question, or no figure tied to a balance: nothing changes")
    func outOfScope() {
        let ps = Self.passages([Self.statement(Self.vantageRows), Self.deposits])
        #expect(B.check(question: "Who instructed the release of the €600,000?", conclusion: Self.vantageConclusion, passages: ps) == nil)
        #expect(B.check(question: Self.missing, conclusion: "The deposits were EUR 2,400,000 and EUR 50,000 was paid in fees.", passages: ps) == nil)
        let a = Self.answer("The deposits were EUR 2,400,000.", question: "What were the deposits?", passages: ps)
        #expect(!a.body.contains(B.label))
    }
}
