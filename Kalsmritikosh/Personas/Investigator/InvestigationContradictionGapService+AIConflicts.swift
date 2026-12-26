//
//  InvestigationContradictionGapService+AIConflicts.swift
//  Kalsmritikosh
//
//  Owner request 2026-11-16: "Look for conflicts with AI…" — the gating and the run around the person's AI, reusing what
//  the case check already has: the rules (retired as a finder since AI-43 — they run only when that path is switched back
//  on, and never depend on the AI), the whole-case reading with its
//  once-per-case permission and document fingerprint (CaseWholeReading), the cloud gate (privileged and withheld
//  documents are never sent; the AI is told nothing about them), the provider's own meter and its refusals, the case's
//  review decisions and the claim links that carry a confirmed conflict into the report. New here: the structured output
//  contract and its verification (AIConflictContract), the store-time re-check, the merge with the rules (one item for a
//  pair found by both), and the ARCH-09 apply-time check inside the one write that stores the result.
//
//  Gating, in order: AI off or not set up → nothing is sent; the retired rules run only when switched back on, and the screen
//  says what was checked — or, by default, that no automatic comparison ran (W4, owner 2026-12-18). The
//  estimate is shown before anything runs, for exactly the documents that would be sent; a run whose documents changed
//  since then sends nothing. The case's permission is asked once (CaseWholeReading.permitted). The case is read whole when
//  it fits; otherwise passages are read under the stored permission. A failure, a refusal or a cancel changes nothing.
//

import Foundation
import os

/// What "Look for conflicts with AI…" would do now, shown before it runs.
public nonisolated struct AIConflictScanPreview: Sendable, Equatable {
    public enum Route: String, Sendable { case wholeCase, passages, off }
    public let caseID: UUID
    /// Whether the person's AI may read this case's documents now.
    public var aiAvailable: Bool
    /// AI is off or not set up (nothing is sent; the rules run).
    public var aiOff = true
    /// Why it may not (AI is off, not set up, or nothing of the case may be sent), in plain words.
    public var offReason: String?
    public var route: Route
    public var documentsInCase: Int
    /// The documents that would be sent.
    public var toSend: [String] = []
    /// The documents that would not be sent, each with why (privileged, restricted …).
    public var withheld: [CaseReadConsentRequest.Item] = []
    /// The case's documents this Mac could not read (never sent).
    public var notReadable: [CaseReadConsentRequest.Item] = []
    public var tokens = 0
    public var limit = 0
    /// The cost estimate (credits on a plan, dollars on your own key), shown before anything runs.
    public var estimate: String?
    public var balance: String?
    /// Whether the case's permission already covers these documents (no permission sheet will be shown).
    public var permissionStored = false
    /// The document set the estimate is for.
    public var fingerprint: String?

    /// What would be checked: documents sent, withheld and too large, in plain words. W4 (owner 2026-12-18): with the retired
    /// rule finder off (the default) nothing compares the documents while AI is off — the line says so, never "rules checked".
    public var coverageLine: String { coverageLine(rulesOn: RetiredPaths.isOn(.ruleContradictions)) }

    public func coverageLine(rulesOn: Bool) -> String {
        if aiOff {
            return rulesOn ? "AI is off; rules checked: " + CaseContradictionFinder.ruleCoverage
                : "AI is off — no automatic comparison runs. The rule finder is switched off, so nothing compares this case's documents until AI is set up and allowed for this case."
        }
        guard aiAvailable else {
            return (offReason ?? "Nothing of this case may be sent to the AI.") + (rulesOn ? " The rules still run." : " No automatic comparison runs.")
        }
        var s = "Documents to send: \(toSend.count) of \(documentsInCase)"
        if !withheld.isEmpty { s += " · withheld: \(withheld.count) (never sent: " + withheld.map { "\($0.name) — \($0.reason ?? "withheld")" }.joined(separator: "; ") + ")" }
        if !notReadable.isEmpty { s += " · not readable on this Mac: \(notReadable.count)" }
        if route == .passages {
            s += " · too large to read whole (about \(tokens.formatted()) tokens, the limit is \(limit.formatted())): passages naming people and events are sent instead"
        }
        return s + "."
    }
}

/// What one "Look for conflicts with AI…" did.
public nonisolated struct AIConflictScanRun: Sendable {
    public enum Outcome: String, Sendable { case aiOff, notSent, declined, done, failed, refused, cancelled }
    public var outcome: Outcome = .aiOff
    /// The result in plain words (shown on the screen).
    public var message = ""
    public var documents = 0
    public var ruleFindings = 0
    /// AI findings stored that the rules did not find.
    public var aiFindings = 0
    /// Rule findings the AI also found (one item, labelled found by rule and AI).
    public var foundByBoth = 0
    /// AI findings that did not verify (or failed the store-time re-check), each with why.
    public var dropped: [String] = []
    public var calls = 0
    /// Calls that did not come back, and why each failed in the provider's words ("conflict call (events): …").
    public var failedCalls = 0
    public var failures: [String] = []
    public var readWholeCase = false
    public var documentsSent = 0
    public var withheld = 0
    /// Cleared documents not sent because the case is too large to read whole (only its passages were).
    public var tooLarge = 0
    /// Reading passages (a case too large to read whole): the subjects named in two or more documents that the per-look
    /// limit left out, and the passages left out (case plan 2026-11-16, SEARCH-14).
    public var subjectsLeftOut: [String] = []
    public var passagesLeftOut = 0
    /// SEARCH-14 — parts of the look over passages: how many there were, how many were done by an earlier look that was
    /// stopped (not sent again), and whether this look was stopped (what came back is kept; the next look continues).
    public var parts = 0
    public var partsResumed = 0
    public var stopped = false
    /// What was checked (documents sent / withheld / too large / left out by the limits).
    public var coverage = ""
    /// The stored items of this run (AI-only and found-by-both).
    public var storedIDs: [UUID] = []
    // W4 (owner 2026-12-18) — what the comparison's receipt needs: its scope, the proposal counts and its completeness.
    /// The documents actually sent and compared (names), and the case's documents left out, each with why.
    public var sentDocuments: [String] = []
    public var excludedDocuments: [CaseReadConsentRequest.Item] = []
    /// The case's documents (or pages) this Mac could not read — never sent, so never compared.
    public var notReadable: [CaseReadConsentRequest.Item] = []
    /// Conflicts the AI proposed (every listed item), and how many continuation calls followed the first reply.
    public var proposed = 0
    public var continuations = 0
    /// Replies that said they were not complete (after the last continuation), and replies that could not be read.
    public var incompleteReplies = 0
    public var unreadableReplies = 0
    /// Items beyond the per-reply limit that no continuation read (dropped with the reason).
    public var overflowUnread = 0
    /// Nothing was sent because the case's documents changed since the estimate was shown.
    public var documentsChanged = false
    /// The document set compared (the case permission's fingerprint).
    public var fingerprint: String?
    public init() {}

    /// The rejected proposals by reason, with counts (the reason is kept with every rejection in `dropped`).
    public var rejectionCounts: [String: Int] {
        var out: [String: Int] = [:]
        for d in dropped { out[AIConflictContract.reasonKey(d), default: 0] += 1 }
        return out
    }

    /// Whether every sent document was compared to the end: no call failed or was stopped, no reply was cut short or
    /// unreadable, nothing was left out by a limit.
    public var comparedCompletely: Bool {
        failedCalls == 0 && !stopped && incompleteReplies == 0 && unreadableReplies == 0 && overflowUnread == 0
            && passagesLeftOut == 0 && subjectsLeftOut.isEmpty && tooLarge == 0
    }
}

extension InvestigationContradictionGapService {

    static let aiConflictPurpose = "case.analysis.conflicts"
    static let aiConflictRequest = "Look for conflicts with AI"

    // MARK: Preview (shown before anything runs)

    public func aiConflictPreview(caseID: UUID) async throws -> AIConflictScanPreview {
        _ = try await requireOpenCaseScope(caseID)
        let authorized = try await authorizedSet(caseID)
        var p = AIConflictScanPreview(caseID: caseID, aiAvailable: false, route: .off, documentsInCase: authorized.count)
        guard let plan = pass?.caseReading, let binding = pass?.caseBinding?(caseID) else {
            p.offReason = "AI case reading is not set up. Set up AI in Settings ▸ Online (a plan or your own key), then allow it for this case."
            return p
        }
        guard await plan.reader() != nil else {
            p.offReason = "AI is off or not set up: " + (await plan.offlineReason() ?? "set up AI in Settings ▸ Online.")
            return p
        }
        p.aiOff = false
        let (prepared, excluded) = await plan.prepare(caseID: caseID, versions: authorized, binding: binding)
        p.withheld = excluded
        p.notReadable = await plan.notReadable(caseID)
        guard let prepared else {
            p.offReason = "No document of this case may be sent to the AI" + (excluded.isEmpty ? "." : " (" + excluded.map { "\($0.name): \($0.reason ?? "withheld")" }.joined(separator: "; ") + ").")
            return p
        }
        p.aiAvailable = true
        p.documentsInCase = prepared.caseDocuments
        // Unified path AI-23 (owner 2026-11-22) — not tested yet: every case is read whole, in parts when large.
        p.route = .wholeCase
        p.toSend = prepared.documents.map { $0.fileName ?? "a document" }
        p.tokens = prepared.tokens
        p.limit = prepared.limit
        p.fingerprint = prepared.fingerprint
        p.permissionStored = plan.permissions.isGranted(caseID: caseID, fingerprint: prepared.fingerprint)
        let sent = prepared.tokens   // AI-23: every part is sent (the briefing once per part)
        p.estimate = plan.estimate(sent, CaseReader.estimatedTokens([AIConflictContract.wholeCaseTask()]) * max(1, prepared.parts.count))
        p.balance = await plan.balanceLine()
        return p
    }

    // MARK: The run

    /// Run the rules and, when AI is on and the person allowed it, the AI's look for conflicts of any kind. `preview` is
    /// the estimate the person saw: a run whose documents changed since then sends nothing. `rulesRun`: the rules' run of
    /// "Find contradictions" just before, reused (not run, stored or linked again) when it compared exactly the case's
    /// documents as they are now; otherwise the rules run here.
    @discardableResult
    public func lookForConflictsWithAI(caseID: UUID, preview: AIConflictScanPreview, rulesRun: CaseContradictionRun? = nil,
                                       at date: Date = Date()) async throws -> AIConflictScanRun {
        var run = AIConflictScanRun()
        guard let pass else { run.outcome = .notSent; run.message = "The case check is not available."; return run }
        _ = try await requireOpenCaseScope(caseID)
        let authorized = try await authorizedSet(caseID)
        let docs = try await pass.documents(authorized).filter { $0.sourceVersionID.map(authorized.contains) ?? false }
        run.documents = docs.count
        let inCase = await documentsInCase(authorized) ?? docs.count
        // SEARCH-14: the AI looks across every page of the case, not only the rules' first page (read a page at a time).
        var aiDocs = docs
        if inCase > docs.count, let from = pass.documentsFrom {
            var offset = docs.count
            while offset < inCase {
                let page = try await from(authorized, offset).filter { $0.sourceVersionID.map(authorized.contains) ?? false }
                if page.isEmpty { break }
                aiDocs += page
                offset += page.count
            }
        }

        // 1. The rules — always, on this Mac, whatever happens to the AI. Reused from "Find contradictions" just before
        //    when it compared these very documents (already stored and linked there).
        var rules: [CaseContradictionFinder.Finding]
        let rulesOff = !RetiredPaths.isOn(.ruleContradictions)
        if rulesOff {
            // AI-43 (owner 2026-11-23, AI does the thinking): the rules are switched off as a decider — nothing found by
            // them is stored or merged; AIConflictContract is the only finder of conflicts.
            rules = []
        } else if let rulesRun, rulesRun.available, rulesRun.versions == Set(docs.compactMap(\.sourceVersionID)) {
            rules = rulesRun.ruleFindings
        } else {
            rules = CaseContradictionFinder.ruleFindings(docs)
            if let money = pass.moneyMovements {
                do { rules += CaseContradictionFinder.moneyRecordFindings(docs, movements: try await money(caseID)) } catch {
                    KalsmritikoshLog.knowledge.error("AI conflict look: money records unreadable: \(String(describing: error), privacy: .public)")
                }
            }
            let ruleRows = rules.map { $0.contradiction(at: date) }
            await contradictions.insertMany(ruleRows)
            if let link = pass.linkClaims, !ruleRows.isEmpty { _ = await link(ruleRows) }
        }
        run.ruleFindings = rules.count
        let rulesLine = rulesOff ? "The rules finder is switched off; only the AI finds conflicts." : "\(rules.count) found by the rules."

        // 2. Gating: AI on and set up, something may be sent, the estimate shown was for these documents.
        guard let plan = pass.caseReading, let binding = pass.caseBinding?(caseID), let reader = await plan.reader() else {
            run.outcome = .aiOff
            run.coverage = rulesOff ? "AI is off — no automatic comparison ran." : "AI is off; rules checked: " + CaseContradictionFinder.ruleCoverage
            run.message = "AI is off — nothing was sent. " + rulesLine
            return run
        }
        let (preparedOrNil, excluded) = await plan.prepare(caseID: caseID, versions: authorized, binding: binding)
        run.withheld = excluded.count
        run.excludedDocuments = excluded
        run.notReadable = await plan.notReadable(caseID)
        guard let prepared = preparedOrNil else {
            run.outcome = .notSent
            run.message = "Nothing was sent: no document of this case may be sent to the AI. " + rulesLine
            return run
        }
        run.fingerprint = prepared.fingerprint
        guard preview.aiAvailable, preview.fingerprint == prepared.fingerprint else {
            run.outcome = .notSent
            run.documentsChanged = preview.aiAvailable
            run.message = "Nothing was sent: the case's documents changed since the estimate was shown. Choose “Look for conflicts with AI…” again to see the new estimate. " + rulesLine
            return run
        }
        // 3. The case's permission (asked once per case and document set).
        guard await plan.permitted(caseID: caseID, prepared: prepared, question: Self.aiConflictRequest) else {
            run.outcome = .declined
            run.message = "Nothing was sent: you did not allow the AI to read this case's documents. " + rulesLine
            return run
        }

        // 4. The read: the whole case in one call when it fits, else passages under the stored permission.
        var replies: [ConflictReply] = []
        var sentObjects = Set<UUID>()
        // A whole case read in parts merges its parts' lists into one reply: the per-reply limit applies per part.
        let replyLimit = AIConflictContract.maxConflicts * max(1, prepared.parts.count)
        do {
            // Unified path AI-23 (owner 2026-11-22) — not tested yet: the briefing + every part on the one path;
            // the passage branch below is kept only for a prepared case with no parts (never produced).
            if !prepared.parts.isEmpty {
                run.readWholeCase = true
                let batch = CaseContradictionFinder.wholeCaseBatch(prepared.documents)
                let first = try await plan.readForAnalysis(reader, prepared, caseID: caseID, task: AIConflictContract.wholeCaseTask(),
                                                           replyTokens: AIConflictContract.wholeCaseReplyTokens, purpose: Self.aiConflictPurpose,
                                                           background: true)   // Unified path AI-24 (owner 2026-11-22): batch
                run.calls += 1
                sentObjects = Set(prepared.documents.map(\.objectID))
                // W4 (owner 2026-12-18) — a list longer than one reply, or a reply that says it is not complete, is continued
                // (at most maxContinuations more calls), each asking only for conflicts not already read. A continuation that
                // fails or is stopped keeps what came back; the comparison is then partial, never complete.
                var texts = [first.text]
                while AIConflictContract.continuationNeeded(texts[texts.count - 1], limit: replyLimit),
                      run.continuations < AIConflictContract.maxContinuations {
                    run.continuations += 1
                    do {
                        let more = try await plan.readForAnalysis(reader, prepared, caseID: caseID,
                                                                  task: AIConflictContract.continuationTask(after: texts, limit: replyLimit),
                                                                  replyTokens: AIConflictContract.wholeCaseReplyTokens, purpose: Self.aiConflictPurpose,
                                                                  background: true)
                        run.calls += 1
                        texts.append(more.text)
                    } catch is CancellationError {
                        run.stopped = true
                        break
                    } catch {
                        KalsmritikoshLog.knowledge.error("AI conflict look: a continuation call failed: \(String(describing: error), privacy: .public)")
                        run.failedCalls += 1
                        run.failures.append("conflict call (continuation \(run.continuations)): " + VerifiedRoleReader.reason(error))
                        break
                    }
                }
                for (i, text) in texts.enumerated() {
                    // A reply followed by a continuation had its overflow and incompleteness asked for again there.
                    replies.append(ConflictReply(reply: text, batch: batch, continued: i < texts.count - 1))
                }
            } else {
                guard let passageReader = pass.reader() else {
                    run.outcome = .notSent
                    run.message = "Nothing was sent: the case is too large to read whole and reading passages is not set up. " + rulesLine
                    return run
                }
                // D1 — the passages carry the case's readable text (a scanned page's approved transcription), as the whole-case read does.
                let readable = Self.verificationDocuments(aiDocs, sent: prepared.documents)
                let cleared = readable.filter { prepared.clearance.clearedObjectIDs.contains($0.objectID) }
                let permitted = CaseReadPermittedSet(caseID: caseID, versions: prepared.clearance.versions)
                // Case plan 2026-11-16 (SEARCH-14): the limits' omissions are recorded, never dropped silently.
                let batchPlan = CaseContradictionFinder.batchPlan(cleared, allDocuments: readable)
                run.subjectsLeftOut = batchPlan.subjectsLeftOut
                run.passagesLeftOut = batchPlan.passagesLeftOut
                let batches = batchPlan.batches
                    .filter { $0.passages.allSatisfy { prepared.clearance.clearedObjectIDs.contains($0.objectID) } }
                // SEARCH-14: parts a stopped look already kept for these documents are not sent again.
                let done = (try? await pass.conflictDetails?.doneUnits(caseID: caseID, fingerprint: prepared.fingerprint)) ?? []
                run.parts = batches.count
                // Speed PERF-22 (owner 2026-11-23) — not tested yet. The batches still to do run concurrently under an AIMD
                // limiter (start 2, capped by the worker budget, halved on overload); their outcomes are then taken in
                // order with the same rules as before (a stop keeps what came back; a refusal ends the look; any other
                // failure is that call's own). Kept parts are marked done below, so a later look resumes (SEARCH-14).
                let todo = batches.filter { !done.contains(Self.unitKey($0)) }
                run.partsResumed += batches.count - todo.count
                let clearance = prepared.clearance
                let results = await AdaptiveConcurrency.mapResults(todo) { batch in
                    try await CaseReadPermittedSet.$current.withValue(permitted) {
                        try await passageReader.read(AIConflictContract.prompt(batch), clearance: clearance)
                    }
                }
                for (batch, result) in zip(todo, results) {
                    let text: String
                    switch result {
                    case .success(let t): text = t
                    case .failure(let error) where error is CancellationError && !replies.isEmpty:
                        // Stopped: what came back is kept below; the next look continues with the rest.
                        KalsmritikoshLog.knowledge.info("AI conflict look: stopped; the parts read so far are kept")
                        run.stopped = true
                        continue
                    case .failure(let error):
                        // Not sent, a refusal or a stop ends the look; any other failure is this call's own: recorded with
                        // the provider's words, and the other batches still run.
                        if Self.endsTheLook(error) { throw error }
                        KalsmritikoshLog.knowledge.error("AI conflict look: a passage call failed: \(String(describing: error), privacy: .public)")
                        run.failedCalls += 1
                        run.failures.append("conflict call (\(batch.subject ?? "events")): " + VerifiedRoleReader.reason(error))
                        continue
                    }
                    run.calls += 1
                    replies.append(ConflictReply(reply: text, batch: batch, continued: false))
                    sentObjects.formUnion(batch.passages.map(\.objectID))
                }
                run.tooLarge = cleared.filter { !sentObjects.contains($0.objectID) }.count
                if replies.isEmpty, run.partsResumed > 0, run.failures.isEmpty {
                    run.outcome = .done
                    run.message = "Every part of this look was done by the earlier look, which was stopped; its findings are already kept. " + rulesLine
                    try? await pass.conflictDetails?.clearUnits(caseID: caseID, fingerprint: prepared.fingerprint)
                    return run
                }
                if replies.isEmpty, let first = run.failures.first {
                    run.outcome = .failed
                    run.message = "The AI did not answer (\(run.failedCalls) call(s) failed — \(first)). Nothing from the AI was stored; the case is unchanged. " + rulesLine
                    run.coverage = Self.coverage(sent: 0, of: inCase, withheld: excluded.count, tooLarge: 0, rulesChecked: rulesOff ? nil : docs.count, rulesRan: !rulesOff)
                    return run
                }
            }
        } catch {
            let (outcome, why) = Self.aiFailure(error)
            if outcome == .failed {
                run.failedCalls += 1
                run.failures.append("conflict call (\(run.readWholeCase ? "whole case" : "passages")): " + VerifiedRoleReader.reason(error))
            }
            KalsmritikoshLog.knowledge.info("AI conflict look did not come back: \(outcome.rawValue, privacy: .public)")
            run.outcome = outcome
            run.message = why + " Nothing from the AI was stored; the case is unchanged. " + rulesLine
            run.coverage = Self.coverage(sent: 0, of: inCase, withheld: excluded.count, tooLarge: 0, rulesChecked: rulesOff ? nil : docs.count, rulesRan: !rulesOff)
            return run
        }
        run.documentsSent = sentObjects.count
        // W4 — the comparison's scope by name: the documents actually sent (and so compared).
        var sentNames: [UUID: String] = [:]
        for d in prepared.documents where sentObjects.contains(d.objectID) { sentNames[d.objectID] = d.fileName ?? "a document" }
        for d in aiDocs where sentObjects.contains(d.objectID) && sentNames[d.objectID] == nil { sentNames[d.objectID] = d.fileName ?? "a document" }
        run.sentDocuments = sentNames.values.sorted()
        run.coverage = Self.coverage(sent: sentObjects.count, of: inCase, withheld: excluded.count, tooLarge: run.tooLarge,
                                     rulesChecked: rulesOff ? nil : docs.count, rulesRan: !rulesOff)
            + Self.leftOutLine(subjects: run.subjectsLeftOut, passages: run.passagesLeftOut)
        let kept: AIConflictScanRun
        if run.stopped {
            // The person stopped the look: the parts that came back are checked and kept in work that is not itself
            // cancelled, so they are not lost; the next look over the same documents sends only the rest.
            let input = (run, replies, sentObjects, docs, aiDocs, rules, rulesLine, prepared, plan, binding, caseID, date)
            kept = await Task { await self.keep(input.0, replies: input.1, sentObjects: input.2, docs: input.3, aiDocs: input.4, rules: input.5,
                                                rulesLine: input.6, prepared: input.7, plan: input.8, binding: input.9, caseID: input.10, date: input.11) }.value
        } else {
            kept = await keep(run, replies: replies, sentObjects: sentObjects, docs: docs, aiDocs: aiDocs, rules: rules, rulesLine: rulesLine,
                              prepared: prepared, plan: plan, binding: binding, caseID: caseID, date: date)
        }
        var out = kept
        if !out.readWholeCase, out.outcome == .done, let repo = pass.conflictDetails {
            let keys = replies.map { Self.unitKey($0.batch) }
            if out.stopped {
                do { try await Task { try await repo.markUnitsDone(caseID: caseID, fingerprint: prepared.fingerprint, units: keys) }.value } catch {
                    KalsmritikoshLog.knowledge.error("AI conflict look: finished parts not recorded: \(String(describing: error), privacy: .public)")
                }
                let left = out.parts - out.partsResumed - keys.count
                out.outcome = .cancelled
                let continueHint: String = left > 0 ? "Choose “Look for conflicts with AI…” again to continue with the other \(left) part(s) — the kept ones are not sent again. " : ""
                out.message = "Stopped after \(keys.count) of \(out.parts - out.partsResumed) part(s); the parts that came back were checked and kept. \(continueHint)"
                    + out.message
            } else {
                do { try await repo.clearUnits(caseID: caseID, fingerprint: prepared.fingerprint) } catch {
                    KalsmritikoshLog.knowledge.error("AI conflict look: parts not cleared: \(String(describing: error), privacy: .public)")
                }
                if out.partsResumed > 0 { out.message = "Continued from the stopped look: \(out.partsResumed) part(s) already done were not sent again. " + out.message }
            }
        }
        return out
    }

    /// D1 (owner 2026-12-20) — the case's documents as the AI read them: a document that was sent carries exactly the text
    /// sent (born-digital text as before; a scanned / OCR page its approved transcription — CaseWholeReading.prepare via
    /// ApprovedTextResolver), keeping its object, source version, file name and date; a document not sent keeps its own.
    nonisolated static func verificationDocuments(_ docs: [CaseContradictionFinder.Document],
                                                  sent: [CaseReader.Document]) -> [CaseContradictionFinder.Document] {
        let texts = Dictionary(sent.map { ($0.objectID, $0.text) }, uniquingKeysWith: { a, _ in a })
        var out = docs.map { d in
            texts[d.objectID].map {
                CaseContradictionFinder.Document(objectID: d.objectID, sourceVersionID: d.sourceVersionID, text: $0, fileName: d.fileName, date: d.date)
            } ?? d
        }
        // A sent document the ledger page did not list (its ingest text was empty — an image-only page read only by a person).
        let listed = Set(docs.map(\.objectID))
        for s in sent where !listed.contains(s.objectID) {
            out.append(CaseContradictionFinder.Document(objectID: s.objectID, sourceVersionID: s.sourceVersionID, text: s.text,
                                                        fileName: s.fileName, date: CaseContradictionFinder.documentDate([s.text])))
        }
        return out
    }

    /// One part (batch) of a look over passages, identified by its subject and its documents (stable across looks).
    nonisolated static func unitKey(_ b: CaseContradictionFinder.Batch) -> String {
        CaseFileHash.sha256((b.subject ?? "events") + "|" + b.passages.map { $0.objectID.uuidString.lowercased() }.sorted().joined(separator: ","))
    }

    /// One reply of a look: the batch it answers and whether a continuation followed it (W4).
    struct ConflictReply: Sendable {
        let reply: String
        let batch: CaseContradictionFinder.Batch
        /// A continuation asked again for what this reply left out (its overflow and incompleteness are answered there).
        let continued: Bool
    }

    /// Steps 5–7: verify every reply against what was sent, re-check at store time and store with the rules merged.
    private func keep(_ runIn: AIConflictScanRun, replies: [ConflictReply], sentObjects: Set<UUID>,
                      docs: [CaseContradictionFinder.Document], aiDocs: [CaseContradictionFinder.Document], rules: [CaseContradictionFinder.Finding],
                      rulesLine: String, prepared: CaseWholeReading.Prepared, plan: CaseWholeReading, binding: CloudScopeBinding,
                      caseID: UUID, date: Date) async -> AIConflictScanRun {
        var run = runIn
        guard let pass else { run.outcome = .notSent; run.message = "The case check is not available."; return run }

        // 5. Verify every finding against exactly what was sent. W4: every reply (each part, each continuation) is verified
        //    on its own, then reconciled — one finding verified twice is kept once, every rejection keeps its reason, and
        //    what is still beyond the per-reply limit after the last continuation is dropped with the reason.
        let replyLimit = AIConflictContract.maxConflicts * (run.readWholeCase ? max(1, prepared.parts.count) : 1)
        // D1 (nine-persona run 2026-12-19, owner 2026-12-20): every check reads the text the AI was given — for a scanned page
        // its approved transcription, not the uncorrected ingest/OCR text the ledger still holds — so the case's names, its
        // record numbers and each side's document are those of the words quoted. The side still points at the original
        // (its object and source version).
        let checkDocs = Self.verificationDocuments(aiDocs, sent: prepared.documents)
        let rounds = replies.map { AIConflictContract.verify(reply: $0.reply, batch: $0.batch, allDocuments: checkDocs, limit: replyLimit) }
        let reconciled = AIConflictContract.reconcile(rounds, continued: replies.map(\.continued))
        run.proposed = reconciled.proposed
        run.unreadableReplies = reconciled.unreadableReplies
        run.overflowUnread = reconciled.overflow.count
        run.incompleteReplies = zip(rounds, replies).filter { $0.0.incomplete && !$0.1.continued }.count
        run.dropped += reconciled.finalized(limit: replyLimit).dropped
        let verified = reconciled.verified

        // 6. Again at store time: the permission still covers the documents, every side's document is still in the case,
        //    and the cloud gate still clears it (one made privileged or restricted meanwhile drops the finding).
        guard plan.permissions.isGranted(caseID: caseID, fingerprint: prepared.fingerprint) else {
            run.outcome = .refused
            run.message = "Not stored: the AI permission for this case no longer covers these documents. " + rulesLine
            return run
        }
        let nowAuthorized: Set<UUID>
        do { nowAuthorized = try await authorizedSet(caseID) } catch {
            KalsmritikoshLog.knowledge.notice("AI conflict look: the case could not be read after the AI replied: \(String(describing: type(of: error)), privacy: .public)")
            run.outcome = .refused
            run.message = "Not stored: the case changed while the AI was working (it was erased or could not be read). " + rulesLine
            return run
        }
        let inScope = Set(checkDocs.filter { $0.sourceVersionID.map(nowAuthorized.contains) ?? false }.map(\.objectID))
        var stillCleared = sentObjects
        if let gate = plan.gate()?.bound(to: binding) {
            let (again, _) = await gate.clear(Array(sentObjects), purpose: Self.aiConflictPurpose + ".store")
            stillCleared = sentObjects.intersection(again.clearedObjectIDs)
        }
        let rechecked = AIConflictContract.recheck(verified, sent: stillCleared, inScope: inScope)
        run.dropped += rechecked.dropped

        // 7. Merge with the rules and store in one write, with the apply-time check (ARCH-09) inside it.
        let merged = AIConflictContract.merge(rules: rules, ai: rechecked.kept)
        guard let repo = pass.conflictDetails else {
            run.outcome = .notSent
            run.message = "The AI's findings could not be kept (no store for them is set up). " + rulesLine
            return run
        }
        var conflicts: [Contradiction] = []
        var details: [CaseConflictDetail] = []
        var versions = Set<UUID>()
        for v in merged.aiOnly {
            conflicts.append(v.contradiction(at: date))
            details.append(v.detail(caseID: caseID, foundBy: .ai, fingerprint: prepared.fingerprint, at: date))
            versions.formUnion(v.sides.compactMap(\.sourceVersionID))
        }
        for pair in merged.both {
            details.append(AIConflictContract.detail(rule: pair.rule, ai: pair.ai, caseID: caseID, fingerprint: prepared.fingerprint, at: date))
            versions.formUnion(pair.ai.sides.compactMap(\.sourceVersionID))
        }
        if !details.isEmpty {
            do {
                try await repo.store(caseID: caseID, conflicts: conflicts, details: details,
                                     recheck: CaseApplyRecheck.inputsCurrent(versions.sorted { $0.uuidString < $1.uuidString }))
            } catch {
                KalsmritikoshLog.knowledge.notice("AI conflict look: not stored: \(String(describing: type(of: error)), privacy: .public)")
                run.outcome = .refused
                run.message = (error as? LocalizedError)?.errorDescription ?? "Not stored: the case changed while the AI was working."
                run.message += " " + rulesLine
                return run
            }
            if let link = pass.linkClaims, !conflicts.isEmpty { _ = await link(conflicts) }
        }
        run.aiFindings = merged.aiOnly.count
        run.foundByBoth = merged.both.count
        run.storedIDs = details.map(\.contradictionID)
        run.outcome = .done
        // AI-43: with the rules switched off (no rule items), the AI's look is the only finder.
        var m = rules.isEmpty && !RetiredPaths.isOn(.ruleContradictions)
            ? "The AI proposed \(merged.aiOnly.count) conflict(s)" : "\(rules.count) found by the rules; the AI proposed \(merged.aiOnly.count) more"
        if !merged.both.isEmpty { m += " and also found \(merged.both.count) of the rules' items" }
        m += ". Every quote was checked word for word against its document"
        if !run.dropped.isEmpty { m += "; \(run.dropped.count) proposal(s) did not check out and are not shown" }
        if !run.failures.isEmpty { m += "; \(run.failedCalls) call(s) failed — " + run.failures.prefix(3).joined(separator: "; ") }
        // W4 — a list longer than one reply was continued; a reply cut short, unreadable or still over the limit leaves the
        // comparison incomplete, and the message says so (the receipt records it as partial, never as complete).
        if run.continuations > 0 { m += "; the AI's list ran past one reply, so \(run.continuations) more call(s) continued it" }
        if run.incompleteReplies + run.unreadableReplies + run.overflowUnread > 0 {
            m += "; a reply was cut short, could not be read or listed more than the app reads, so the comparison is incomplete"
        }
        run.message = m + ". The AI's items are proposals until you confirm them."
        KalsmritikoshLog.knowledge.info("AI conflict look: \(rules.count, privacy: .public) rules, \(merged.aiOnly.count, privacy: .public) AI, \(merged.both.count, privacy: .public) both, \(run.dropped.count, privacy: .public) dropped, \(run.calls, privacy: .public) call(s)")
        return run
    }

    /// The case's conflict details (open kind, who found it, every side, the AI's explanation), by conflict id.
    public func conflictDetails(caseID: UUID) async throws -> [UUID: CaseConflictDetail] {
        guard let repo = pass?.conflictDetails else { return [:] }
        return try await repo.details(caseID: caseID)
    }

    // MARK: Helpers

    /// `total`: the case's documents; `rulesChecked`: how many of them the rules compared (fewer when the per-run limit
    /// applied — then the line says so, never "every document").
    /// `rulesRan` false (W4: the retired rule finder is off, the default): no sentence about the rules at all.
    static func coverage(sent: Int, of total: Int, withheld: Int, tooLarge: Int, rulesChecked: Int? = nil, rulesRan: Bool = true) -> String {
        var s = "Checked by the AI: \(sent) of \(total) document\(total == 1 ? "" : "s") sent"
        if withheld > 0 { s += "; \(withheld) withheld (privileged or restricted — never sent)" }
        if tooLarge > 0 { s += "; \(tooLarge) not sent because the case is too large to read whole (only passages were)" }
        guard rulesRan else { return s + "." }
        if let rulesChecked, rulesChecked < total {
            return s + ". The rules checked \(rulesChecked) of the \(total) documents; the other \(total - rulesChecked) were not compared in this run."
        }
        return s + ". The rules checked every document."
    }

    /// The passages a look over passages did not send because of its limits ("" when nothing was left out).
    static func leftOutLine(subjects: [String], passages: Int) -> String {
        var parts: [String] = []
        if !subjects.isEmpty {
            let named = subjects.prefix(5).joined(separator: ", ") + (subjects.count > 5 ? " and \(subjects.count - 5) more" : "")
            parts.append("\(subjects.count) subject(s) named in two or more documents were not sent (\(named))")
        }
        if passages > 0 { parts.append("\(passages) passage(s) beyond the per-subject limit were not sent") }
        return parts.isEmpty ? "" : " Not compared by the AI in this look: " + parts.joined(separator: "; ") + "."
    }

    /// A failure that ends the whole look (nothing was sent, the meter or the relay refused, or the person stopped it),
    /// rather than one passage call's own.
    static func endsTheLook(_ error: Error) -> Bool {
        if case .failed = aiFailure(error).0 { return false }
        return true
    }

    /// The outcome and honest words for a read that did not come back.
    static func aiFailure(_ error: Error) -> (AIConflictScanRun.Outcome, String) {
        if error is CancellationError { return (.cancelled, "Stopped.") }
        if let notSent = error as? VerifiedAnswerComposer.NotSent { return (.notSent, "Nothing was sent: \(notSent.reason).") }
        if let refusal = error as? AIPlanRefusal { return (.refused, refusal.message) }
        if let limit = error as? OwnKeyBudget.LimitReached { return (.refused, limit.reason) }
        if case AIIncludedRelay.RelayError.refused(let why)? = error as? AIIncludedRelay.RelayError { return (.refused, why) }
        return (.failed, "The AI did not answer: " + VerifiedRoleReader.reason(error) + ".")
    }

    /// Who found a stored conflict (nil: the archive-wide scan, not this case's check).
    public nonisolated static func foundBy(_ c: Contradiction, detail: CaseConflictDetail?) -> ConflictFoundBy? {
        if let detail { return detail.foundBy }
        switch CaseContradictionFinder.provenance(of: c) {
        case .rules?: return .rule
        case .aiRead?: return .ai
        case nil: return nil
        }
    }
}
