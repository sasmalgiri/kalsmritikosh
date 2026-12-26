//
//  AIPriceReconciliationTests.swift
//  KalsmritikoshTests
//
//  Owner 2026-12-23: "check the spending vs our price — are they matching". Anthropic's own usage and cost export for the
//  evaluation key (24 Nov – 23 Dec 2026) against the app's price table (AIPricing, the mirror of the relay's): each line's
//  tokens, priced by the app, must give what Anthropic charged. And the own-key meter counts what the account is billed:
//  at the rates of the model that answered (a fallback is dearer), and a refused reply too (it is billed).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("AI spend: the app's prices against Anthropic's bill", .serialized)
struct AIPriceReconciliationTests {

    /// One line of the export: model, batch or not, the four token counts, and what Anthropic charged (USD).
    struct Line { let model: String; let batch: Bool; let input, write1h, read, output: Int; let charged: Double }

    /// The test key's lines of the export (claude_api_tokens / claude_api_cost, 2026-11-24 to 2026-12-23), summed per
    /// model and kind of use. Charged = the export's cost_usd for the same tokens.
    static let export: [Line] = [
        Line(model: "claude-opus-5-5", batch: false, input: 1_521_858, write1h: 2_148_341, read: 14_591_827, output: 2_768_281, charged: 81.57),
        Line(model: "claude-opus-5-5", batch: true, input: 1_659_626, write1h: 1_052_847, read: 2_630_827, output: 2_870_024, charged: 36.49),
        Line(model: "claude-opus-5", batch: false, input: 173_606, write1h: 95_932, read: 1_231_779, output: 448_221, charged: 13.66),
    ]

    static func usage(_ l: Line) -> [String: Any] {
        ["input_tokens": l.input, "cache_creation_input_tokens": l.write1h, "cache_creation": ["ephemeral_1h_input_tokens": l.write1h],
         "cache_read_input_tokens": l.read, "output_tokens": l.output]
    }

    @Test("Every line of Anthropic's bill, priced by the app's table, gives what Anthropic charged (within a cent per $10)")
    func pricesMatchTheBill() throws {
        var app = 0.0, bill = 0.0
        for l in Self.export {
            let full = try #require(AIPricing.actualUSD(model: l.model, usage: Self.usage(l)))
            let priced = l.batch ? full * (AIPricing.rates[l.model]?.batch ?? 1) : full
            #expect(abs(priced - l.charged) <= max(0.02, l.charged * 0.001), "\(l.model) batch=\(l.batch): app \(priced) vs bill \(l.charged)")
            app += priced; bill += l.charged
        }
        #expect(abs(app - bill) < 0.05, "app \(app) vs bill \(bill)")
    }

    @Test("The own-key meter prices a reply at the model that answered (a fallback is dearer), and counts a refused reply")
    func meterCountsWhatIsBilled() throws {
        // A fixed past month, so the tally of the test host's other suites is not touched.
        let month = try #require(ISO8601DateFormatter().date(from: "2019-07-15T12:00:00Z"))
        let tallyKey = OwnKeyBudget.tallyPrefix + OwnKeyBudget.monthKey(month)
        OwnKeyBudget.defaults.removeObject(forKey: tallyKey)
        defer { OwnKeyBudget.defaults.removeObject(forKey: tallyKey) }
        let body = try JSONSerialization.data(withJSONObject: [
            "model": "claude-opus-5", "stop_reason": "refusal", "content": [],
            "usage": ["input_tokens": 1_000_000, "output_tokens": 0]])
        OwnKeyBudget.record(responseBody: body, model: "claude-opus-5-5", at: month)
        #expect(abs(OwnKeyBudget.spentUSD(now: month) - 5.0) < 0.0001, "priced at Opus 5 ($5/MTok), the model that answered")
    }
}
