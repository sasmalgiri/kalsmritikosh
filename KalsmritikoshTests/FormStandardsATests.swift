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
            let (_, issuedText) = try await s.issue(fa, template: "fa.schedule.kwd.\(format.rawValue)", format: format) { [fa] in fa.markdown(locale: Locale(identifier: "en_US")) }
            // Form standards §B4 — the wider workpaper row wraps in the PDF's label/value layout; a line break is a space.
            let text = issuedText.replacingOccurrences(of: "\n", with: " ")
            #expect(text.contains("KWD: 3.003") && text.contains("KWD 1.001") && text.contains("KWD 2.002"), "\(format.rawValue)")
            #expect(text.contains("JPY 1,500") && text.contains("JPY: 1,500") && !text.contains("JPY 1,500.00"), "\(format.rawValue)")
            #expect(text.contains("INR 1,234,567.50") && text.contains("USD 0.125"), "\(format.rawValue)")
            #expect(text.contains("₹12,34,567.5") && text.contains("never rounded"), "the amount as written and the declared rounding policy (\(format.rawValue))")
        }
    }
    struct RenderBroke: LocalizedError { var errorDescription: String? { "the schedule could not be drawn" } }

    @Test("A5: the final render throws after a successful preview — the reason is shown, no file, no written receipt, the draft stays; a render that produces nothing is refused the same way; the screen no longer swallows the error")
    func a5() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let fa = ForensicScheduleRecord(caseID: s.caseID, title: "Payments", lines: [Self.usd("100.00")])
        try await s.store.save(fa, actor: "Ada")
        let preview = fa.markdown(locale: Locale(identifier: "en_US"))
        #expect(preview.contains("USD 100.00"), "the preview passed")
        let i = try await s.outputs.resolveIssuance(caseID: s.caseID, deliverable: CaseDeliverable(templateID: "fa.schedule.final", version: "1"),
                                                    choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .reviewer)), interface: .en, exportPreference: nil)
        let url = s.temp.appendingPathComponent("broken.pdf")
        let thrown = await #expect(throws: CaseOutputError.self) {
            _ = try await s.store.issue(fa, format: .pdf, issuance: i, to: url, actor: "Ada", requestID: UUID()) { throw RenderBroke() }
        }
        #expect(thrown == .renderFailed("the schedule could not be drawn"))
        #expect(thrown?.errorDescription?.contains("the schedule could not be drawn") == true && thrown?.errorDescription?.contains("draft is unchanged") == true)
        let empty = s.temp.appendingPathComponent("empty.docx")
        await #expect(throws: CaseOutputError.emptyBusinessContent) {
            _ = try await s.store.issue(fa, format: .docx, issuance: i, to: empty, actor: "Ada", requestID: UUID()) { " \n" }
        }
        #expect(!FileManager.default.fileExists(atPath: url.path) && !FileManager.default.fileExists(atPath: empty.path), "no deliverable")
        let records = try await s.outputs.outputs(caseID: s.caseID)
        #expect(!records.contains { $0.status == .written }, "no written receipt")
        #expect(records.filter { $0.status == .refused }.count == 2, "each refusal recorded with its reason")
        #expect(try await s.store.load(ForensicScheduleRecord.self, id: fa.id, caseID: s.caseID) == fa, "the draft is preserved")
        // The issue then succeeds once the content renders.
        let ok = s.temp.appendingPathComponent("ok.pdf")
        let issued = try await s.store.issue(fa, format: .pdf, issuance: i, to: ok, actor: "Ada", requestID: UUID()) { preview }
        #expect(!issued.reused && FileManager.default.fileExists(atPath: ok.path))
        // The screen passes the final render's error through instead of an empty string.
        let src = try String(contentsOf: SmartMapS9Tests.repoRoot.appendingPathComponent("Kalsmritikosh/UI/PersonaSliceViews.swift"), encoding: .utf8)
        #expect(!src.contains("(try? render(w)) ?? \"\"") && src.contains("{ try render(w) }"))
    }
    @Test("A1: the same saved work issued to A on A4, then to B on Letter, is two issues — a second file, its own manifest and record; the identical second request retried under its request id is one logical issue; a new request is a new issue; the retry rechecks eligibility; a verified copy is recorded as a copy")
    func a1() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let doc = try await CaseFileTestSources.seedPassage(s.f.db, cases: s.f.cases, caseID: s.caseID, name: "stmt.txt", text: "Paid 100.00 to Acme.")
        let fa = ForensicScheduleRecord(caseID: s.caseID, title: "Payments", lines: [Self.usd("100.00")])
        let cites = [StudioEvidenceRef(sourceVersionID: doc.version)]
        try await s.store.save(fa, actor: "Ada")
        let d = CaseDeliverable(templateID: "fa.schedule.final", version: "1")
        let a = try await s.outputs.resolveIssuance(caseID: s.caseID, deliverable: d,
            choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .client, name: "A Ltd"), language: .en, paper: .a4, deviationReason: "A's office prints A4"),
            interface: .en, exportPreference: nil)
        let b = try await s.outputs.resolveIssuance(caseID: s.caseID, deliverable: d,
            choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .client, name: "B Inc"), language: .en, paper: .letter, deviationReason: "B is in the US"),
            interface: .en, exportPreference: nil)
        let render: @Sendable () -> String = { [fa] in fa.markdown(locale: Locale(identifier: "en_US")) }
        let u1 = s.temp.appendingPathComponent("a.pdf"), u2 = s.temp.appendingPathComponent("b.pdf"), u3 = s.temp.appendingPathComponent("b-retry.pdf")
        let r1 = UUID(), r2 = UUID()
        let first = try await s.store.issue(fa, format: .pdf, issuance: a, to: u1, actor: "Ada", requestID: r1, citations: cites, render: render)
        let second = try await s.store.issue(fa, format: .pdf, issuance: b, to: u2, actor: "Ada", requestID: r2, citations: cites, render: render)
        #expect(!second.reused && second.outputID != first.outputID, "a deliberate new issue has its own identity")
        #expect(FileManager.default.fileExists(atPath: u2.path))
        let mA = try #require(try await s.outputs.issuance(outputID: first.outputID))
        let mB = try #require(try await s.outputs.issuance(outputID: second.outputID))
        #expect(mA.recipient.name == "A Ltd" && mA.paper == "a4" && mB.recipient.name == "B Inc" && mB.paper == "letter", "each manifest is its own")
        let pdfB = try Data(contentsOf: u2)
        #expect(try await s.outputs.verifyIssued(outputID: second.outputID, bytes: pdfB) == .matches(outputID: second.outputID, issuance: mB))
        // The identical second request, retried under the same id: one logical second issue, no new file.
        let retry = try await s.store.issue(fa, format: .pdf, issuance: b, to: u3, actor: "Ada", requestID: r2, citations: cites, render: render)
        #expect(retry.reused && retry.outputID == second.outputID && !FileManager.default.fileExists(atPath: u3.path))
        #expect(try await s.outputs.issuedOutputs(caseID: s.caseID).count == 2)
        // The same request id with a different choice is not a retry: a new issue.
        let aLetter = try await s.outputs.resolveIssuance(caseID: s.caseID, deliverable: d,
            choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .client, name: "A Ltd"), language: .en, paper: .letter, deviationReason: "A moved to the US"),
            interface: .en, exportPreference: nil)
        let changed = try await s.store.issue(fa, format: .pdf, issuance: aLetter, to: s.temp.appendingPathComponent("a-letter.pdf"), actor: "Ada",
                                              requestID: r1, citations: cites, render: render)
        #expect(!changed.reused && changed.outputID != first.outputID)
        // A retry still rechecks eligibility: once the source is restricted the retry is refused, the earlier receipt stays.
        _ = try await SensitiveScopeRepository(database: s.f.db).assign(
            target: SensitiveScopeTarget(kind: .sourceVersion, id: doc.version), sensitivity: .confidential,
            authority: .userConfirmed(actorID: "Ada", confirmationID: UUID(), privileged: true), reason: "legal advice")
        await #expect(throws: CaseOutputError.sourcesWithdrawn(1)) {
            _ = try await s.store.issue(fa, format: .pdf, issuance: b, to: u3, actor: "Ada", requestID: r2, citations: cites, render: render)
        }
        #expect(try await s.outputs.verifyIssued(outputID: second.outputID, bytes: pdfB) == .matches(outputID: second.outputID, issuance: mB))
        // "Save a verified copy again" also rechecks: refused now; on an unrestricted issue it saves a copy recorded as a copy.
        await #expect(throws: CaseOutputError.sourcesWithdrawn(1)) {
            _ = try await s.store.saveVerifiedCopy(outputID: second.outputID, original: pdfB, to: s.temp.appendingPathComponent("copy.pdf"), actor: "Ada")
        }
        let plain = ForensicScheduleRecord(caseID: s.caseID, title: "Plain", lines: [Self.usd("5.00")])
        try await s.store.save(plain, actor: "Ada")
        let issuedPlain = try await s.store.issue(plain, format: .docx, issuance: a, to: s.temp.appendingPathComponent("plain.docx"), actor: "Ada",
                                                  requestID: UUID()) { [plain] in plain.markdown(locale: Locale(identifier: "en_US")) }
        let plainBytes = try Data(contentsOf: s.temp.appendingPathComponent("plain.docx"))
        await #expect(throws: CaseOutputError.copyDiffersFromReceipt) {
            _ = try await s.store.saveVerifiedCopy(outputID: issuedPlain.outputID, original: pdfB, to: s.temp.appendingPathComponent("wrong.docx"), actor: "Ada")
        }
        let before = try await s.outputs.issuedOutputs(caseID: s.caseID).count
        let copy = try await s.store.saveVerifiedCopy(outputID: issuedPlain.outputID, original: plainBytes, to: s.temp.appendingPathComponent("plain-copy.docx"), actor: "Ada")
        #expect(copy.fileSHA256 == issuedPlain.fileSHA256 && copy.outputID != issuedPlain.outputID)
        #expect(try Data(contentsOf: s.temp.appendingPathComponent("plain-copy.docx")) == plainBytes)
        #expect(try await s.outputs.issuedOutputs(caseID: s.caseID).count == before + 1, "the copy is recorded")
        let manifests = try await s.f.db.query("SELECT manifest_json FROM case_document_outputs WHERE id = ?;", [.uuid(copy.outputID)])
        let copyManifest = try #require(manifests.first?.string(0).flatMap(CaseOutputManifest.decode))
        #expect(copyManifest.copyOf == issuedPlain.outputID, "recorded as a copy of the issue, not a new issue")
    }
    static func manifest(_ s: SliceRig, _ id: UUID) async throws -> CaseOutputManifest {
        let rows = try await s.f.db.query("SELECT manifest_json FROM case_document_outputs WHERE id = ?;", [.uuid(id)])
        return try #require(rows.first?.string(0).flatMap(CaseOutputManifest.decode))
    }

    @Test("A6: every source-backed line is in the issued manifest with its version and locator, a manual reference is marked manual; a source restricted after the preview refuses the issue with the reason; reissued once the line is unlinked; earlier receipts still verify")
    func a6() async throws {
        let s = try await SliceRig.make(); defer { s.cleanup() }
        let stmt = try await CaseFileTestSources.seedPassage(s.f.db, cases: s.f.cases, caseID: s.caseID, name: "stmt.txt", text: "Paid 100.00 to Acme.")
        let inv = try await CaseFileTestSources.seedPassage(s.f.db, cases: s.f.cases, caseID: s.caseID, name: "invoice.txt", text: "Invoice 40.00.")
        var l1 = Self.usd("100.00"); l1.sourceVersionID = stmt.version; l1.sourceRef = "Northbank statement p.3"
        var l2 = Self.usd("40.00", "Beta"); l2.sourceVersionID = inv.version; l2.sourceRef = "Invoice F-9"
        let l3 = Self.usd("7.00", "Gamma")   // "Statement p.1", typed only
        var fa = ForensicScheduleRecord(caseID: s.caseID, title: "Payments", lines: [l1, l2, l3])
        #expect(fa.sourceReferences.filter(\.isManual).map(\.locator) == ["Statement p.1"])
        try await s.store.save(fa, actor: "Ada")
        let i = try await s.outputs.resolveIssuance(caseID: s.caseID, deliverable: CaseDeliverable(templateID: "fa.schedule.final", version: "1"),
                                                    choice: CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: .reviewer)), interface: .en, exportPreference: nil)
        let u1 = s.temp.appendingPathComponent("first.docx")
        let first = try await s.store.issue(fa, format: .docx, issuance: i, to: u1, actor: "Ada", requestID: UUID()) { [fa] in fa.markdown(locale: Locale(identifier: "en_US")) }
        let m1 = try await Self.manifest(s, first.outputID)
        #expect(Set(m1.sourceVersions) == [stmt.version.uuidString, inv.version.uuidString], "every linked line is cited")
        #expect(m1.sourceLocators?[stmt.version.uuidString] == ["Northbank statement p.3"] && m1.sourceLocators?[inv.version.uuidString] == ["Invoice F-9"])
        #expect(m1.manualReferences == ["Statement p.1"], "the typed reference is recorded as manual")
        let bytes1 = try Data(contentsOf: u1)
        // The invoice is restricted after the preview: the issue is refused with its reason, nothing is written.
        _ = fa.markdown(locale: Locale(identifier: "en_US"))
        _ = try await SensitiveScopeRepository(database: s.f.db).assign(
            target: SensitiveScopeTarget(kind: .sourceVersion, id: inv.version), sensitivity: .confidential,
            authority: .userConfirmed(actorID: "Ada", confirmationID: UUID(), privileged: true), reason: "legal advice")
        let u2 = s.temp.appendingPathComponent("refused.docx")
        let refused = await #expect(throws: CaseOutputError.self) {
            _ = try await s.store.issue(fa, format: .docx, issuance: i, to: u2, actor: "Ada", requestID: UUID()) { [fa] in fa.markdown(locale: Locale(identifier: "en_US")) }
        }
        #expect(refused == .sourcesWithdrawn(1) && refused?.errorDescription?.contains("no longer cleared for export") == true)
        #expect(!FileManager.default.fileExists(atPath: u2.path))
        // Reissue a permitted version: the line no longer links the restricted document (its reference is kept, manual).
        fa.lines[1].sourceVersionID = nil
        try await s.store.save(fa, actor: "Ada")
        let u3 = s.temp.appendingPathComponent("reissued.docx")
        let again = try await s.store.issue(fa, format: .docx, issuance: i, to: u3, actor: "Ada", requestID: UUID()) { [fa] in fa.markdown(locale: Locale(identifier: "en_US")) }
        let m3 = try await Self.manifest(s, again.outputID)
        #expect(m3.sourceVersions == [stmt.version.uuidString] && Set(m3.manualReferences ?? []) == ["Invoice F-9", "Statement p.1"])
        // The earlier receipt is preserved and still verifies (recorded with the issue's roles, form standards §C).
        var recorded = i
        recorded.roles = fa.issueRoles(author: "Ada", base: nil)
        #expect(try await s.outputs.verifyIssued(outputID: first.outputID, bytes: bytes1) == .matches(outputID: first.outputID, issuance: recorded))
        #expect(try await s.outputs.issuedOutputs(caseID: s.caseID).count == 2)
    }
}

