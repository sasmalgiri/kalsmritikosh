//
//  ConflictCheckStatesTests.swift
//  KalsmritikoshTests
//
//  W4 (owner 2026-12-18; OCR and Astra §3, HR14) — the case's automatic conflict comparison: its states, no completion
//  receipt before a real comparison, declined / blocked / failed recorded distinctly, a negative result only after a
//  complete comparison and with its scope, the 60-proposals-per-reply limit with continuation and cross-reply
//  reconciliation. Scripted fake replies only (AIConflictScaffoldingTests' rig): no model, no network. The retired rule
//  finder stays off.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("W4 conflict-check states and receipts", .serialized)
struct ConflictCheckStatesTests {
    typealias S = AIConflictScaffoldingTests
    typealias State = AIConflictCheckState

    static let rulesOff: [RetiredPaths.Path: Bool] = [.ruleContradictions: false]

    static func pune(_ send: CaseReadSend) -> [String: Any] {
        ["kind": "place_location", "description": "Pune or Chennai.",
         "sides": [S.side(S.number("Pune office", in: send), "met the supplier on 4 March 2026 at the Pune office"),
                   S.side(S.number("visitor log", in: send), "Ravi Kumar was in Chennai on 4 March 2026")]]
    }
    static func mumbai(_ send: CaseReadSend) -> [String: Any] {
        ["kind": "place_location", "description": "Pune or Mumbai.",
         "sides": [S.side(S.number("Pune office", in: send), "met the supplier on 4 March 2026 at the Pune office"),
                   S.side(S.number("Meera Shah", in: send), "took place in Mumbai on 4 March 2026")]]
    }
    /// A proposal whose quote is not in its document (rejected: "quote not found word for word in document N").
    static func fabricated(_ i: Int, _ send: CaseReadSend) -> [String: Any] {
        ["kind": "date_time", "description": "Fabricated \(i).",
         "sides": [S.side(S.number("Pune office", in: send), "Ravi Kumar admitted signing on day \(i) of the inquiry."),
                   S.side(S.number("visitor log", in: send), "The visitor log shows Ravi Kumar was in Chennai on 4 March 2026.")]]
    }
    static func isContinuation(_ send: CaseReadSend) -> Bool { send.suffix.contains("Already listed:") }

    @MainActor
    static func model(_ r: S.Rig) -> CaseContradictionReviewModel {
        let defaults = UserDefaults(suiteName: "w4-\(UUID().uuidString)")!
        return CaseContradictionReviewModel(caseID: r.caseID, workspace: CaseWorkspaceHolder(caseID: r.caseID, defaults: defaults))
    }

    // MARK: - The state machine

    @Test("Transitions: only a look that ran and finished completely reaches completed; previews never override a running look")
    func transitions() {
        #expect(State.next(nil, .aiUnavailable) == .unavailable)
        #expect(State.next(nil, .consentRequested) == .awaitingConsent)
        #expect(State.next(.awaitingConsent, .declined) == .declined)
        #expect(State.next(nil, .declined) == nil, "nothing to decline")
        #expect(State.next(.awaitingConsent, .started) == .running)
        #expect(State.next(.running, .aiUnavailable) == .running && State.next(.running, .consentRequested) == .running)
        for outcome in [State.completed, .partial, .failed, .interrupted, .declined, .unavailable, .stale] {
            #expect(State.next(.running, .finished(outcome)) == outcome, "\(outcome)")
        }
        #expect(State.next(.running, .finished(.running)) == .failed, "running is not an outcome")
        #expect(State.next(.awaitingConsent, .finished(.completed)) == .awaitingConsent, "no completed without a look running")
        #expect(State.next(nil, .finished(.completed)) == nil)
        #expect(State.next(.completed, .documentsChanged) == .stale && State.next(.partial, .documentsChanged) == .stale)
        #expect(State.next(.declined, .documentsChanged) == .declined)
        #expect(State.next(.completed, .aiUnavailable) == .completed, "AI going off does not erase the last comparison")
        #expect(State.allCases.filter(\.writesCompletionReceipt) == [.completed])
        #expect(State.allCases.filter(\.mayStateNegativeResult) == [.completed])
    }

    @Test("A run maps to one state: off/not sent → unavailable, changed documents → stale, refused/failed → failed, stopped → interrupted, incomplete → partial")
    func runOutcomes() {
        var run = AIConflictScanRun()
        #expect(State.state(for: run) == .unavailable)
        run.outcome = .notSent; #expect(State.state(for: run) == .unavailable)
        run.documentsChanged = true; #expect(State.state(for: run) == .stale)
        run.outcome = .declined; #expect(State.state(for: run) == .declined)
        run.outcome = .refused; #expect(State.state(for: run) == .failed)
        run.outcome = .failed; #expect(State.state(for: run) == .failed)
        run.outcome = .cancelled; #expect(State.state(for: run) == .interrupted)
        run.outcome = .done; run.documentsChanged = false
        #expect(State.state(for: run) == .completed)
        let changes: [(inout AIConflictScanRun) -> Void] = [{ $0.failedCalls = 1 }, { $0.incompleteReplies = 1 }, { $0.unreadableReplies = 1 },
                                                             { $0.overflowUnread = 1 }, { $0.passagesLeftOut = 2 }, { $0.subjectsLeftOut = ["x"] },
                                                             { $0.tooLarge = 1 }]
        for change in changes {
            var r = run; change(&r)
            #expect(State.state(for: r) == .partial)
        }
        var stopped = run; stopped.stopped = true
        #expect(State.state(for: stopped) == .interrupted)
        // Blocked and failed are both "failed" states, but their receipts are told apart.
        var refused = AIConflictScanRun(); refused.outcome = .refused
        var failed = AIConflictScanRun(); failed.outcome = .failed
        #expect(AIConflictCheckRecord(run: refused, documentsInCase: 3, at: S.t0).logAction == "conflict check blocked")
        #expect(AIConflictCheckRecord(run: failed, documentsInCase: 3, at: S.t0).logAction == "conflict check failed")
    }

    @Test("Every outcome has its own case-log action; only completed writes the completion receipt; receipts round-trip and the latest is restored")
    func receiptsDistinct() throws {
        let states: [State] = [.unavailable, .declined, .failed, .interrupted, .partial, .completed, .stale]
        let actions = states.compactMap { AIConflictCheckRecord(state: $0, at: S.t0).logAction }
        #expect(Set(actions).count == states.count, "\(actions)")
        #expect(actions.filter { $0 == AIConflictCheckRecord.completedAction }.count == 1)
        #expect(AIConflictCheckRecord(state: .awaitingConsent, at: S.t0).logAction == nil && AIConflictCheckRecord(state: .running, at: S.t0).logAction == nil)
        let r = AIConflictCheckRecord(state: .completed, outcome: "done", at: S.t0, fingerprint: "fp", documentsInCase: 4, compared: ["a", "b"],
                                      withheld: [.init(name: "memo", reason: "privileged")], proposed: 3, stored: 1, rejected: 2,
                                      rejectionReasons: ["quote not found word for word in document 1": 2])
        #expect(AIConflictCheckRecord.decode(r.json) == r)
        let caseID = UUID()
        let log = [CaseAction(id: UUID(), caseID: caseID, sequence: 1, actor: "Ada", action: "contradictions checked", detail: "Compared 2 documents (plain text, the retired rules)", at: S.t0),
                   CaseAction(id: UUID(), caseID: caseID, sequence: 2, actor: "Ada", action: "conflict check declined",
                              detail: AIConflictCheckRecord(state: .declined, at: S.t0.addingTimeInterval(1)).json, at: S.t0.addingTimeInterval(1)),
                   CaseAction(id: UUID(), caseID: caseID, sequence: 3, actor: "Ada", action: "contradictions checked", detail: r.json, at: S.t0.addingTimeInterval(2))]
        #expect(AIConflictCheckRecord.latest(in: log) == r)
        #expect(AIConflictCheckRecord.latest(in: Array(log.prefix(1))) == nil, "a rules line in plain text is not a conflict-check receipt")
        #expect(r.markedStale().state == .stale && r.markedStale().compared == r.compared)
    }

    // MARK: - No completion receipt before a real comparison

    @Test("Find contradictions with the rule finder off: no completion receipt — AI off is 'not available' and says no comparison ran; AI on waits for consent")
    @MainActor
    func noReceiptBeforeComparison() async throws {
        try await RetiredPaths.TestOverride.$paths.withValue(Self.rulesOff) {
            let off = try await S.rig(aiOn: false) { _, _, _ in Issue.record("the AI must not be called"); return "{}" }
            let m = Self.model(off)
            #expect(!(await m.findContradictions(desk: off.desk, objects: KnowledgeObjectRepository(database: off.f.db))))
            #expect(!m.rulesRan && m.lastReceipt == nil, "the switched-off rules compared nothing and keep no receipt")
            #expect(m.checkState == .unavailable)
            let rec = try #require(m.takePendingCheckRecord())
            #expect(rec.state == .unavailable && rec.logAction == "conflict check not available" && rec.compared.isEmpty)
            #expect(m.emptyListText == "No automatic comparison ran.")
            #expect(m.lastRun?.contains("No automatic comparison ran.") == true && m.lastRun?.contains("The rules compare") == false, "\(m.lastRun ?? "")")
            #expect(m.aiPreview?.coverageLine.contains("rules checked") == false && m.aiPreview?.coverageLine.contains("no automatic comparison") == true)

            let on = try await S.rig { _, _, _ in S.json([]) }
            let n = Self.model(on)
            #expect(await n.findContradictions(desk: on.desk, objects: KnowledgeObjectRepository(database: on.f.db)))
            #expect(n.checkState == .awaitingConsent && n.takePendingCheckRecord() == nil, "nothing is recorded while the person decides")
            #expect(n.emptyListText == "No automatic comparison ran.")
            #expect(on.log.sends.isEmpty)
        }
    }

    @Test("Declined, failed and blocked are each recorded under their own action, never as a check made")
    @MainActor
    func declinedFailedBlocked() async throws {
        try await RetiredPaths.TestOverride.$paths.withValue(Self.rulesOff) {
            let declined = try await S.rig { _, _, _ in Issue.record("nothing is sent when declined"); return "{}" }
            let d = Self.model(declined)
            _ = await d.findContradictions(desk: declined.desk, objects: nil)
            d.declineAILook()
            #expect(d.checkState == .declined)
            #expect(d.takePendingCheckRecord()?.logAction == "conflict check declined")
            #expect(d.emptyListText == "No automatic comparison ran.")

            let timeout = try await S.rig { _, _, _ in throw URLError(.timedOut) }
            let f = Self.model(timeout)
            _ = await f.findContradictions(desk: timeout.desk, objects: nil)
            await f.runAILook(desk: timeout.desk, objects: nil)
            #expect(f.checkState == .failed)
            let fr = try #require(f.takePendingCheckRecord())
            #expect(fr.logAction == "conflict check failed" && fr.stored == 0)
            #expect(f.emptyListText == "No automatic comparison ran.")

            let refusal = AIPlanRefusal(code: .creditsUsed, message: AIPricing.creditsUsedMessage(estimate: 9, balance: 1), estimate: 9, offers: [.buyCredits])
            let blocked = try await S.rig { _, _, _ in throw refusal }
            let b = Self.model(blocked)
            _ = await b.findContradictions(desk: blocked.desk, objects: nil)
            await b.runAILook(desk: blocked.desk, objects: nil)
            #expect(b.checkState == .failed && b.takePendingCheckRecord()?.logAction == "conflict check blocked")
            #expect(b.checkStateLine?.contains("blocked") == true)

            // The person's permission refused at the look: declined, nothing sent.
            let noConsent = try await S.rig(grant: false, consent: false) { _, _, _ in Issue.record("must not be called"); return "{}" }
            let c = Self.model(noConsent)
            _ = await c.findContradictions(desk: noConsent.desk, objects: nil)
            await c.runAILook(desk: noConsent.desk, objects: nil)
            #expect(c.checkState == .declined && c.takePendingCheckRecord()?.logAction == "conflict check declined")
        }
    }

    // MARK: - A negative result only after a complete comparison, with its scope

    @Test("A complete comparison that found nothing: 'No conflict identified in the reviewed material', with what was compared and what was withheld")
    @MainActor
    func scopedNegative() async throws {
        try await RetiredPaths.TestOverride.$paths.withValue(Self.rulesOff) {
            let r = try await S.rig { _, _, _ in S.json([]) }
            let m = Self.model(r)
            _ = await m.findContradictions(desk: r.desk, objects: KnowledgeObjectRepository(database: r.f.db))
            await m.runAILook(desk: r.desk, objects: KnowledgeObjectRepository(database: r.f.db))
            #expect(m.checkState == .completed)
            let rec = try #require(m.takePendingCheckRecord())
            #expect(rec.logAction == AIConflictCheckRecord.completedAction && rec.fingerprint != nil)
            #expect(Set(rec.compared) == [S.pune, S.chennai, S.mumbai] && rec.withheld.map(\.name) == [S.memo], "\(rec)")
            #expect(m.items.isEmpty && m.emptyListText == "No conflict identified in the reviewed material.")
            let scope = m.scopeLines.joined(separator: "\n")
            #expect(scope.contains("Documents compared: 3 of") && scope.contains(S.pune) && scope.contains("Not compared (withheld, never sent): \(S.memo)"), "\(scope)")
            #expect(m.aiCoverage?.contains("The rules checked") == false, "with the rules off the coverage says nothing about them: \(m.aiCoverage ?? "")")

            // Restored from the log on reopening; a changed document set makes it out of date — no negative result then.
            let reopened = Self.model(r)
            reopened.aiPreview = m.aiPreview
            reopened.aiPreview?.fingerprint = "another document set"
            reopened.restoreCheck(from: [CaseAction(id: UUID(), caseID: r.caseID, sequence: 9, actor: "Ada", action: rec.logAction!, detail: rec.json, at: S.t0)])
            #expect(reopened.checkState == .stale && reopened.emptyListText.hasPrefix("No automatic comparison covers the documents as they are now"))
        }
    }

    @Test("An unreadable reply leaves the comparison partial: the negative result is limited to the part compared")
    @MainActor
    func partialNegative() async throws {
        try await RetiredPaths.TestOverride.$paths.withValue(Self.rulesOff) {
            let r = try await S.rig { _, _, _ in #"{"complete": false, "conflicts": [{"kind": "da"# }
            let m = Self.model(r)
            _ = await m.findContradictions(desk: r.desk, objects: nil)
            await m.runAILook(desk: r.desk, objects: nil)
            #expect(m.checkState == .partial)
            #expect(m.takePendingCheckRecord()?.logAction == "conflict check incomplete")
            // D1 (2026-12-20): a proposal that did not pass the check is said first — never "No conflict identified" — and the
        // comparison's incompleteness is still stated.
        #expect(m.emptyListText.hasPrefix("No conflict could be confirmed"))
        #expect(m.emptyListText.contains("The comparison did not finish, so this is not a result for the whole case."))
        }
    }

    // MARK: - Evidence levels

    @Test("AI proposal / quote located in the extracted text / confirmed are three levels")
    func evidenceLevels() {
        #expect(ConflictEvidenceLevel.of(foundBy: .ai, confirmed: false) == .quoteLocatedInExtractedText)
        #expect(ConflictEvidenceLevel.of(foundBy: .both, confirmed: false) == .quoteLocatedInExtractedText)
        #expect(ConflictEvidenceLevel.of(foundBy: .ai, confirmed: true) == .confirmedByInvestigator)
        #expect(ConflictEvidenceLevel.of(foundBy: .rule, confirmed: false) == nil)
        #expect(CaseContradictionsSection.levelText(.quoteLocatedInExtractedText).contains("not yet checked against the original"))
    }

    @Test("A stored side must carry its source version (the place Open source jumps to)")
    func versionRequired() {
        let v = AIConflictContract.Verified(kind: .location, description: "x",
                                            sides: [ConflictSide(objectID: UUID(), sourceVersionID: UUID(), quote: "q1", locator: "in the text"),
                                                    ConflictSide(objectID: UUID(), sourceVersionID: nil, quote: "q2", locator: "in the text")],
                                            expectedAbsent: nil, reasoning: nil, innocentExplanations: [], statedConfidence: nil, considered: [])
        let ids = Set(v.sides.map(\.objectID))
        let out = AIConflictContract.recheck([v], sent: ids, inScope: ids)
        #expect(out.kept.isEmpty && out.dropped.first?.hasPrefix("a side without its source version") == true)
    }

    // MARK: - 60 proposals per reply: continuation and reconciliation

    @Test("61 proposals in one reply: the 61st is asked for again in a continuation; a finding in both replies is kept once; every rejection keeps its reason and count")
    func continuationAt61() async throws {
        try await RetiredPaths.TestOverride.$paths.withValue(Self.rulesOff) {
            let r = try await S.rig { send, _, _ in
                if Self.isContinuation(send) {
                    // The continuation repeats A (read already) and gives B (beyond the first reply's limit).
                    return S.json([Self.pune(send), Self.mumbai(send)])
                }
                // A, 59 rejected proposals, then B as the 61st (not read in this reply).
                return S.json([Self.pune(send)] + (1...59).map { Self.fabricated($0, send) } + [Self.mumbai(send)])
            }
            let run = try await S.run(r)
            #expect(run.outcome == .done && run.calls == 2 && run.continuations == 1, "\(run.message)")
            #expect(r.log.sends.count == 2 && r.log.sends[1].suffix.contains("Already listed:"))
            #expect(r.log.sends[1].suffix.contains("Fabricated 59.") && !r.log.sends[1].suffix.contains("Pune or Mumbai."),
                    "the continuation lists what was read (60 items), not the 61st")
            #expect(run.aiFindings == 2, "A once, B from the continuation: \(run.dropped)")
            #expect(try await r.detailCount() == 2)
            #expect(run.proposed == 63 && run.dropped.count == 59 && run.overflowUnread == 0 && run.incompleteReplies == 0)
            #expect(run.rejectionCounts.values.reduce(0, +) == 59 && run.rejectionCounts.keys.allSatisfy { $0.hasPrefix("quote not found word for word in document") })
            #expect(State.state(for: run) == .completed)
            let rec = AIConflictCheckRecord(run: run, documentsInCase: 4, at: S.t0)
            #expect(rec.proposed == 63 && rec.stored == 2 && rec.rejected == 59 && rec.continuations == 1)
        }
    }

    @Test("Exactly 60 proposals: no continuation; a reply that is always over the limit stops after the continuations allowed and is partial")
    func continuationLimits() async throws {
        try await RetiredPaths.TestOverride.$paths.withValue(Self.rulesOff) {
            let sixty = try await S.rig { send, _, _ in S.json([Self.pune(send)] + (1...59).map { Self.fabricated($0, send) }) }
            let a = try await S.run(sixty)
            #expect(a.calls == 1 && a.continuations == 0 && a.aiFindings == 1 && State.state(for: a) == .completed, "\(a.message)")

            let endless = try await S.rig { send, _, _ in S.json((1...61).map { Self.fabricated($0, send) }) }
            let b = try await S.run(endless)
            #expect(b.calls == 1 + AIConflictContract.maxContinuations && b.continuations == AIConflictContract.maxContinuations)
            #expect(b.overflowUnread == 1 && b.dropped.contains { $0.hasPrefix("more than 60 conflicts in one reply") }, "\(b.dropped.suffix(2))")
            #expect(State.state(for: b) == .partial && b.message.contains("the comparison is incomplete"))
        }
    }

    @Test("A continuation call that fails keeps what came back; the comparison is partial, not failed")
    func continuationFailureKeeps() async throws {
        try await RetiredPaths.TestOverride.$paths.withValue(Self.rulesOff) {
            let r = try await S.rig { send, _, _ in
                if Self.isContinuation(send) { throw URLError(.timedOut) }
                return S.json([Self.pune(send)] + (1...60).map { Self.fabricated($0, send) })
            }
            let run = try await S.run(r)
            #expect(run.outcome == .done && run.aiFindings == 1 && run.failedCalls == 1, "\(run.message)")
            #expect(State.state(for: run) == .partial)
        }
    }

    @Test("Reconcile (pure): verified once across batches, rejections summed with reasons, a continued reply's overflow is not counted")
    func reconcilePure() {
        let side = { (o: UUID) in ConflictSide(objectID: o, sourceVersionID: UUID(), quote: "q \(o)", locator: "in the text") }
        let a = UUID(), b = UUID()
        let v = AIConflictContract.Verified(kind: .location, description: "x", sides: [side(a), side(b)], expectedAbsent: nil, reasoning: nil,
                                            innocentExplanations: [], statedConfidence: nil, considered: [])
        var r1 = AIConflictContract.Verification(); r1.verified = [v]; r1.dropped = ["no kind — x"]; r1.proposed = 62; r1.overflow = ["y"]
        var r2 = AIConflictContract.Verification(); r2.verified = [v]; r2.dropped = ["no kind — z", "no sides — w"]; r2.proposed = 3
        var r3 = AIConflictContract.Verification(); r3.unreadable = "the reply could not be read"
        let out = AIConflictContract.reconcile([r1, r2, r3], continued: [true, false, false])
        #expect(out.verified.count == 1 && out.repeated == 1 && out.proposed == 65)
        #expect(out.overflow.isEmpty, "the first reply's overflow was asked for again")
        #expect(out.rejectionCounts == ["no kind": 2, "no sides": 1, "the reply could not be read": 1] && out.unreadableReplies == 1)
        let task = AIConflictContract.continuationTask(after: [S.json((1...3).map { ["kind": "other", "label": "l", "description": "item \($0)", "sides": []] })], limit: 2)
        #expect(task.contains("item 1") && task.contains("item 2") && !task.contains("item 3"))
        #expect(AIConflictContract.continuationNeeded(#"{"complete": false, "conflicts": []}"#) && !AIConflictContract.continuationNeeded(#"{"complete": true, "conflicts": []}"#))
        #expect(!AIConflictContract.continuationNeeded("not json"))
    }
}
