//
//  FormStandardsATests.swift
//  KalsmritikoshTests
//
//  Owner instructions 2026-12-12, Form Standards Gap Audit §A: for each of the six
//  correctness defects, the regression test the audit specifies (each first confirmed failing on db6215b4).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Form standards §A — correctness defects at issuance", .serialized)
struct FormStandardsATests {

    static func usd(_ amount: String, _ payee: String = "Acme") -> FAScheduleLine {
        FAScheduleLine(date: "2026-03-04", payee: payee, amountAsWritten: amount, statedCurrency: "USD", sourceRef: "Statement p.1")
    }

    @Test("A2: a verified 100 and an unpaired 25 in one currency — the banner, each line's inclusion and both subtotals come from one classification; 100 + 25 reconciles to 125")
    func a2() {
        let v = Self.usd("100.00"), u = Self.usd("25.00", "Beta")
        let fa = ForensicScheduleRecord(caseID: UUID(), title: "T", lines: [v, u], expectsPairing: [u.id])
        #expect(fa.exceptions.contains(.unpaired(u.id)))
        #expect(fa.totals["USD"] == Decimal(string: "100"), "the selected total leaves the unpaired line out, as the banner says")
        #expect(fa.unresolvedTotals["USD"] == Decimal(string: "25"))
        #expect(fa.status(of: v).inclusion == .included && fa.status(of: u).inclusion == .unresolved)
        #expect(fa.status(of: u).reason == FAScheduleException.unpaired(u.id).label)
        let md = fa.markdown(locale: Locale(identifier: "en_US"))
        #expect(md.contains("1 line(s) are not in the selected totals") && md.contains("separate unresolved subtotal"))
        #expect(md.contains("| Yes — Readable in a stated currency. |") && md.contains("| No — Unpaired movement"))
        #expect(md.contains("## Unresolved subtotal (not in the selected totals)\n- USD: 25.00"))
        #expect(md.contains("USD: selected 100.00 + unresolved 25.00 = 125.00"))
        // Nothing open: no banner, no unresolved section.
        let clean = ForensicScheduleRecord(caseID: UUID(), title: "T", lines: [v])
        #expect(clean.banner == nil && !clean.markdown(locale: Locale(identifier: "en_US")).contains("Unresolved subtotal"))
    }

    @Test("A3: a 100 payment and a 30 refund leave 70 (partial); a full reversal nets out; self-reference, cross-currency without a treatment, same direction, a second use and an over-reversal are refused; a stored bad reversal is flagged and its original stays counted; the approval is invalidated")
    func a3() throws {
        let p = Self.usd("100.00"), r = Self.usd("-30.00", "Acme refund")
        var fa = ForensicScheduleRecord(caseID: UUID(), title: "T", lines: [p, r])
        fa.decisions = [PersonaDecision(kind: .approved, decidedBy: "Rita", recordedBy: "Rita", reason: "Figures agree")]
        try fa.resolve(lineID: r.id, reversalOf: p.id)
        #expect(fa.totals["USD"] == Decimal(string: "70"), "net outflow 100 − 30")
        #expect(fa.outstanding(p.id) == Decimal(string: "70"))
        #expect(fa.status(of: p).reason.contains("outstanding USD 70.00") && fa.status(of: r).reason.contains("Partial reversal"))
        #expect(fa.isReturnedForRevision, "the approval of the earlier figures no longer applies")
        // Self-reference.
        var selfRef = ForensicScheduleRecord(caseID: UUID(), title: "T", lines: [p])
        #expect(throws: PersonaWorkError.invalid(FAReversalProblem.selfReference.label)) { try selfRef.resolve(lineID: p.id, reversalOf: p.id) }
        // A EUR reversal of a USD payment: refused without a treatment; with one it cancels nothing.
        let e = FAScheduleLine(date: "2026-03-05", payee: "Acme", amountAsWritten: "-100.00", statedCurrency: "EUR", sourceRef: "p.2")
        var cross = ForensicScheduleRecord(caseID: UUID(), title: "T", lines: [p, e])
        #expect(throws: PersonaWorkError.invalid(FAReversalProblem.crossCurrency.label)) { try cross.resolve(lineID: e.id, reversalOf: p.id) }
        #expect(cross.lines[1].reversalOf == nil, "a refused resolution changes nothing")
        try cross.resolve(lineID: e.id, reversalOf: p.id, crossCurrencyTreatment: "Converted at the bank's rate on 5 March; difference to FX loss")
        #expect(cross.totals["USD"] == Decimal(string: "100") && cross.totals["EUR"] == Decimal(string: "-100"))
        // A stored cross-currency reversal with no treatment (an older record) is flagged, and does not cancel.
        var stored = e; stored.reversalOf = p.id
        let old = ForensicScheduleRecord(caseID: UUID(), title: "T", lines: [p, stored])
        #expect(old.exceptions.contains(.invalidReversal(e.id, .crossCurrency)))
        #expect(old.totals["USD"] == Decimal(string: "100") && old.unresolvedTotals["EUR"] == Decimal(string: "-100"))
        // Same direction.
        let plus = Self.usd("30.00", "Not a refund")
        var dir = ForensicScheduleRecord(caseID: UUID(), title: "T", lines: [p, plus])
        #expect(throws: PersonaWorkError.invalid(FAReversalProblem.sameDirection.label)) { try dir.resolve(lineID: plus.id, reversalOf: p.id) }
        // One reversal counted once: the same refund cannot also reverse a second payment, nor be paired.
        let p2 = Self.usd("30.00", "Second payment")
        var twice = ForensicScheduleRecord(caseID: UUID(), title: "T", lines: [p, r, p2])
        try twice.resolve(lineID: r.id, reversalOf: p.id)
        #expect(throws: PersonaWorkError.self) { try twice.resolve(lineID: r.id, reversalOf: p2.id) }
        #expect(throws: PersonaWorkError.invalid(FAReversalProblem.alsoPaired.label)) { try twice.resolve(lineID: r.id, pairWith: p2.id) }
        #expect(twice.totals["USD"] == Decimal(string: "100"), "70 outstanding + the second payment 30")
        // Two reversals together larger than the payment: the second is refused (the outstanding balance is kept).
        let r2 = Self.usd("-80.00", "Second refund")
        var over = ForensicScheduleRecord(caseID: UUID(), title: "T", lines: [p, r, r2])
        try over.resolve(lineID: r.id, reversalOf: p.id)
        #expect(throws: PersonaWorkError.invalid(FAReversalProblem.exceedsOutstanding.label)) { try over.resolve(lineID: r2.id, reversalOf: p.id) }
        // A full reversal nets to zero and both lines are left out together.
        let full = Self.usd("-100.00", "Full refund")
        var f = ForensicScheduleRecord(caseID: UUID(), title: "T", lines: [p, full])
        try f.resolve(lineID: full.id, reversalOf: p.id)
        #expect(f.totals["USD"] == nil && f.status(of: p).inclusion == .reversedOut && f.status(of: full).inclusion == .reversedOut)
    }

    @Test("A4: KWD 1.001 + KWD 2.002 is KWD 3.003 in a three-decimal schedule in Markdown, PDF and Word; JPY at no decimals, INR at two; more digits than the currency's are kept, never rounded; the amount as written stays")
    func a4() async throws {
        let k1 = FAScheduleLine(date: "2026-03-01", payee: "Gulf Trading", amountAsWritten: "1.001", statedCurrency: "KWD", sourceRef: "Statement p.1")
        let k2 = FAScheduleLine(date: "2026-03-02", payee: "Gulf Trading", amountAsWritten: "2.002", statedCurrency: "KWD", sourceRef: "Statement p.2")
        let y = FAScheduleLine(date: "2026-03-03", payee: "Tokyo KK", amountAsWritten: "1,500", statedCurrency: "JPY", sourceRef: "Invoice 7")
        let i = FAScheduleLine(date: "2026-03-04", payee: "Northside", amountAsWritten: "₹12,34,567.5", sourceRef: "Bank stmt p.2")
        let odd = FAScheduleLine(date: "2026-03-05", payee: "Fuel", amountAsWritten: "0.125", statedCurrency: "USD", sourceRef: "Receipt")
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let fa = ForensicScheduleRecord(caseID: s.caseID, title: "Gulf payments", lines: [k1, k2, y, i, odd])
        #expect(fa.totals["KWD"] == Decimal(string: "3.003") && fa.totals["JPY"] == Decimal(1500))
        #expect(ForensicScheduleRecord.format(Decimal(string: "3.003")!, currency: "KWD", locale: Locale(identifier: "de_DE")) == "3,003")
        #expect(ForensicScheduleRecord.format(Decimal(string: "3")!, currency: "KWD", locale: Locale(identifier: "en_US")) == "3.000")
        #expect(ForensicScheduleRecord.format(Decimal(string: "1234567.5")!, currency: "INR", locale: Locale(identifier: "en_IN")) == "12,34,567.50")
        try await s.store.save(fa, actor: "Ada")
        for format in [CaseIssuedFormat.markdown, .pdf, .docx] {
            let (_, text) = try await s.issue(fa, template: "fa.schedule.kwd.\(format.rawValue)", format: format) { [fa] in fa.markdown(locale: Locale(identifier: "en_US")) }
            #expect(text.contains("KWD: 3.003") && text.contains("KWD 1.001") && text.contains("KWD 2.002"), "\(format.rawValue)")
            #expect(text.contains("JPY 1,500") && text.contains("JPY: 1,500") && !text.contains("JPY 1,500.00"), "\(format.rawValue)")
            #expect(text.contains("INR 1,234,567.50") && text.contains("USD 0.125"), "\(format.rawValue)")
            #expect(text.contains("₹12,34,567.5") && text.contains("never rounded"), "the amount as written and the declared rounding policy (\(format.rawValue))")
        }
    }
}
