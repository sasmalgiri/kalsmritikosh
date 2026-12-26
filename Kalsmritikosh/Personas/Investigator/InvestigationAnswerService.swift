//
//  InvestigationAnswerService.swift
//  Kalsmritikosh
//
//  INV-01-C1 — the REAL Investigator "Ask" entry point. It is orchestration only: it does NOT answer,
//  retrieve, or synthesize. It loads the active InvestigationCase, resolves its authorized source scope,
//  wraps the SHARED retriever in a SourceScopedRetriever, and runs the SHARED MasterBrain. There is no
//  InvestigatorBrain and no InvestigatorRetriever — the persona contributes the active-case scope, the
//  one engine does the work.
//
//  Because MasterBrain holds its retriever and uses it as-is on every pass (initial, corrective,
//  Full-Evidence, reconstruction), injecting the SourceScopedRetriever governs ALL passes: no nested or
//  later retrieval can escape the case boundary. MasterBrain is constructed per request via an injected
//  factory so the engine stays untouched and the same shared collaborators are reused (building the actor
//  only stores references — it is cheap).
//
//  Fast and Full Evidence are answer-depth concerns of the shared engine; BOTH run through the identical
//  scoped retriever, so "Full Evidence" can deepen only WITHIN authorized sources — it is never a licence
//  to widen to the workspace.
//

import Foundation
import OSLog
import os

/// The immutable scope context for one investigation, resolved from the case's authorized bindings.
/// (INV-01-C4 will extend this with a deterministic scope fingerprint for staleness/audit.)
public nonisolated struct InvestigationScopeContext: Sendable, Equatable {
    public let caseID: UUID
    public let workspaceID: UUID
    public let status: InvestigationCaseStatus
    public let scope: RetrievalSourceScope
    /// INV-01-C4 — the case revision + the ONE deterministic scope fingerprint this context resolves to.
    /// Every case-produced artifact (Ask / Methods / DataLab) is stamped with THIS fingerprint, so a later
    /// scope change is detectable as staleness the same way for all engines.
    public let caseRevision: Int
    public let fingerprint: CaseScopeFingerprint

    public nonisolated init(caseID: UUID, workspaceID: UUID, status: InvestigationCaseStatus, scope: RetrievalSourceScope,
                            caseRevision: Int, fingerprint: CaseScopeFingerprint) {
        self.caseID = caseID; self.workspaceID = workspaceID; self.status = status; self.scope = scope
        self.caseRevision = caseRevision; self.fingerprint = fingerprint
    }
}

/// A case-scoped answer: the shared engine's VerifiedAnswer plus the exact scope it was produced under.
public nonisolated struct InvestigationAnswer: Sendable {
    public let context: InvestigationScopeContext
    public let verified: VerifiedAnswer

    public nonisolated init(context: InvestigationScopeContext, verified: VerifiedAnswer) {
        self.context = context; self.verified = verified
    }
}

public nonisolated enum InvestigationAnswerError: Error, Sendable, Equatable {
    case caseNotFound(UUID)
}

public actor InvestigationAnswerService {
    private let cases: InvestigationCaseRepository
    private let resolver: CaseRetrievalScopeResolver
    private let baseRetriever: any Retriever
    private let evidence: EvidenceStore
    private let makeBrain: @Sendable (any Retriever) -> MasterBrain
    /// PHASE B-2 (v115) — records that the ask phase produced a verified
    /// answer for the case, so the conformance assessor can OBSERVE the
    /// phase. Only a question HASH is stored, never the question text.
    private let artifacts: CasePhaseArtifactRepository?
    /// F08 — scope-restricted keyword recall so a small case is not crowded out by the global corpus.
    private let scopedRecall: SourceScopedRetriever.ScopedRecall?
    /// B4 — each document in a set of source versions → its versions among them (the ledger's
    /// object↔version map). With it, a case answer's cloud sends are bound to the case's scope.
    private let objectVersions: (@Sendable (Set<UUID>) async throws -> [UUID: Set<UUID>])?
    /// Plan A — the whole-case AI reader (nil: the service answers exactly as before).
    private let caseReading: CaseWholeReading?
    /// Unified path REASON-17 (owner 2026-11-22) — not tested yet. Each answer is recorded with the
    /// case-scope fingerprint it was made under, so a later scope change shows it as stale.
    private let scopeLedger: InvestigationScopeLedger?

    public init(cases: InvestigationCaseRepository,
                resolver: CaseRetrievalScopeResolver,
                baseRetriever: any Retriever,
                evidence: EvidenceStore,
                makeBrain: @escaping @Sendable (any Retriever) -> MasterBrain,
                artifacts: CasePhaseArtifactRepository? = nil,
                scopedRecall: SourceScopedRetriever.ScopedRecall? = nil,
                objectVersions: (@Sendable (Set<UUID>) async throws -> [UUID: Set<UUID>])? = nil,
                caseReading: CaseWholeReading? = nil,
                scopeLedger: InvestigationScopeLedger? = nil) {
        self.scopeLedger = scopeLedger
        self.caseReading = caseReading
        self.scopedRecall = scopedRecall
        self.objectVersions = objectVersions
        self.cases = cases
        self.resolver = resolver
        self.baseRetriever = baseRetriever
        self.evidence = evidence
        self.makeBrain = makeBrain
        self.artifacts = artifacts
    }

    /// Resolve the active case into its scope context (reused by Methods/DataLab so no downstream surface
    /// re-derives case filtering). Throws if the case does not exist.
    public func scopeContext(caseID: UUID) async throws -> InvestigationScopeContext {
        guard let record = try await cases.fetch(caseID: caseID) else {
            throw InvestigationAnswerError.caseNotFound(caseID)
        }
        let scope = try await resolver.scope(for: record)
        let fingerprint = CaseScopeFingerprinter.fingerprint(
            caseID: caseID, caseRevision: record.caseHeader.revision, scope: scope)
        return InvestigationScopeContext(caseID: caseID, workspaceID: record.caseHeader.workspaceID,
                                         status: record.caseHeader.status, scope: scope,
                                         caseRevision: record.caseHeader.revision, fingerprint: fingerprint)
    }

    /// B4 — the binding a case answer's cloud sends carry: re-resolved at the send boundary, it
    /// names the documents the case may use NOW and their authorised versions (an erased case throws,
    /// so nothing is sent). Without the object↔version map the scope is empty: no document may go.
    public nonisolated func cloudScope(caseID: UUID) -> CloudScopeBinding {
        let objectVersions = self.objectVersions
        return CloudScopeBinding(scopeID: caseID) { [self] in
            guard let objectVersions else { return [:] }
            let context = try await self.scopeContext(caseID: caseID)
            return try await objectVersions(context.scope.authorizedSourceVersionIDs)
        }
    }

    /// The case-scoped retriever for a case — the SHARED retriever wrapped so every retrieval pass is
    /// bounded to the case's authorized sources. Exposed so Methods/DataLab can acquire evidence through
    /// the identical boundary.
    public func scopedRetriever(caseID: UUID) async throws -> any Retriever {
        let context = try await scopeContext(caseID: caseID)
        return SourceScopedRetriever(base: baseRetriever, evidence: evidence, scope: context.scope, scopedRecall: scopedRecall)
    }

    /// I-5 — answer over an explicit set of source versions (e.g. "everything dated on or before a day"),
    /// through the SAME fail-closed SourceScopedRetriever a case uses. An empty set authorizes nothing,
    /// so the honest result is "no evidence", never a silent widen to the whole archive.
    public func answer(scopedTo sourceVersionIDs: Set<UUID>, question: String,
                       access: SensitiveAccessContext) async -> VerifiedAnswer {
        let scoped = SourceScopedRetriever(base: baseRetriever, evidence: evidence,
                                           scope: .authorizing(sourceVersionIDs), scopedRecall: scopedRecall)
        return await makeBrain(scoped).answer(question: question, access: access)
    }

    /// AI split AI-49 — the search over an explicit set of source versions (as-of-date answers): the same fail-closed
    /// SourceScopedRetriever, returning the app's search results. The archive agent reads only what this finds.
    public func searchResults(scopedTo sourceVersionIDs: Set<UUID>, question: String, access: SensitiveAccessContext,
                              limit: Int) async -> VerifiedAnswer {
        let scoped = SourceScopedRetriever(base: baseRetriever, evidence: evidence,
                                           scope: .authorizing(sourceVersionIDs), scopedRecall: scopedRecall)
        return await makeBrain(scoped).searchResults(question: question, access: access, limit: limit)
    }

    /// Ask a question inside an active investigation. The answer is produced by the shared MasterBrain
    /// over the case-scoped retriever, so no unauthorized source can enter the evidence packet or the
    /// citations on any pass. Fast vs Full Evidence is the engine's depth concern; the scope is identical.
    public func answer(caseID: UUID, question: String, access: SensitiveAccessContext) async throws -> InvestigationAnswer {
        // Second review (2026-12-02): a case being erased answers nothing.
        guard !erasing.contains(caseID) else { throw CaseErasureError.caseNotFound }
        // LN1 — every send made while answering this question (the interpreter's and rewriter's
        // question-only sends included) is recorded with the case's marker, so erasing the case erases it.
        return try await CaseSendScope.$caseID.withValue(caseID) {
            try await Self.$erasuresAtStart.withValue(erasures[caseID, default: 0]) {
                try await answerInCase(caseID: caseID, question: question, access: access)
            }
        }
    }

    private func answerInCase(caseID: UUID, question: String, access: SensitiveAccessContext) async throws -> InvestigationAnswer {
        let context = try await scopeContext(caseID: caseID)
        let scoped = SourceScopedRetriever(base: baseRetriever, evidence: evidence, scope: context.scope, scopedRecall: scopedRecall)
        let brain = makeBrain(scoped)
        await brain.setCloudScope(cloudScope(caseID: caseID))
        await brain.setTableScope(Set(context.scope.authorizedSourceVersionIDs))   // Unified path AI-30 (owner 2026-11-22, round 2) — not tested yet.
        guard let caseReading else { return try await pipelineAnswer(brain: brain, caseID: caseID, question: question, access: access, context: context) }
        return try await planAAnswer(caseReading, brain: brain, caseID: caseID, question: question, access: access, context: context)
    }

    // MARK: - Auto-fill (owner 2026-12-06): the case picture read on request

    /// What "Auto-fill this case" got from the AI's reading of the case.
    public enum PictureOutcome: Error, Sendable, Equatable {
        case read(records: Int)          // the picture is current (records written this time; 0 = already up to date)
        case noAI(String)                // no reader, nothing sendable, or the person did not allow it — the reason in words
    }

    /// The AI reads the case's documents and records what it finds (each record quote-checked), exactly as before the first
    /// question in a case — under the same once-per-case permission (asked here if not yet given). Nothing is sent without it.
    public func readCasePicture(caseID: UUID) async -> PictureOutcome {
        guard let plan = caseReading else { return .noAI("the AI case reading is not available") }
        guard let reader = await plan.reader() else { return .noAI(await plan.offlineReason() ?? "no AI reader is available") }
        let context: InvestigationScopeContext
        do { context = try await scopeContext(caseID: caseID) } catch {
            KalsmritikoshLog.brain.error("auto-fill: case scope unreadable: \(String(describing: error), privacy: .public)")
            return .noAI("the case's documents could not be read")
        }
        let (first, _) = await plan.prepare(caseID: caseID, versions: context.scope.authorizedSourceVersionIDs, binding: cloudScope(caseID: caseID))
        guard let prepared = first else { return .noAI("no document of this case may be sent to the AI") }
        guard await plan.permitted(caseID: caseID, prepared: prepared, question: "Auto-fill this case") else {
            return .noAI("the AI has not been allowed to read this case")
        }
        // Subject cases (2026-12-22): the page pictures are judged (and the flagged ones read by the AI) while the picture is
        // read, not only after a first question.
        startPageJob(caseID: caseID, prepared: prepared)
        // D5 — the case's one picture job: Auto-fill joins a reading a question already started instead of paying for a second.
        guard acceptsWork(caseID) else { return .read(records: await plan.ensurePicture(reader, prepared, caseID: caseID)) }
        let job = pictureJob(plan, reader, prepared, caseID: caseID, background: false)
        return .read(records: await withTaskCancellationHandler { await job.value } onCancel: { job.cancel() })
    }

    // MARK: - D5 (owner 2026-12-20): the case picture never holds up a question

    /// The case picture reading running per case: the document set it reads (its fingerprint), and the job.
    private var pictureJobs: [UUID: (fingerprint: String, token: UUID, task: Task<Int, Never>)] = [:]

    /// The case's one picture reading: the running one when it reads the same document set; otherwise a new one that starts
    /// after the running one (each reads only documents still new or changed, so nothing is read twice). Kept with the case's
    /// after-answer work, so closing the ledger or erasing the case cancels it. `background`: started for a question (the
    /// reads are marked background work); Auto-fill's own start is the person's request.
    func pictureJob(_ plan: CaseWholeReading, _ reader: CaseReader, _ prepared: CaseWholeReading.Prepared, caseID: UUID,
                    background: Bool) -> Task<Int, Never> {
        if let running = pictureJobs[caseID], running.fingerprint == prepared.fingerprint { return running.task }
        let before = pictureJobs[caseID]?.task
        let token = UUID()
        let task = Task<Int, Never>(priority: .utility) {
            if let before { _ = await before.value }
            guard !Task.isCancelled else { await self.pictureJobFinished(caseID: caseID, token: token); return 0 }
            let stored = await BackgroundAIWork.$active.withValue(background) { await plan.ensurePicture(reader, prepared, caseID: caseID) }
            await self.pictureJobFinished(caseID: caseID, token: token)
            return stored
        }
        pictureJobs[caseID] = (prepared.fingerprint, token, task)
        backgroundWork[caseID, default: [:]][token] = Task { _ = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() } }
        return task
    }

    /// The case's page job (the printed/handwritten check, then the AI's reading of weak or flagged pages), in the
    /// background: one per case at a time, over the document versions the case reading sends, under its clearance.
    func startPageJob(caseID: UUID, prepared: CaseWholeReading.Prepared) {
        let pageVersions = Set(prepared.documents.compactMap(\.sourceVersionID))
        guard acceptsWork(caseID), let pageReader, !pageVersions.isEmpty, !pageJobs.contains(caseID) else { return }
        let level = PrecisionChecks.level, clearance = prepared.clearance
        let token = UUID()
        pageJobs.insert(caseID)
        let work = Task(priority: .utility) {
            await BackgroundAIWork.$active.withValue(true) { await pageReader(caseID, clearance, pageVersions, level) }
            await self.pageJobFinished(caseID: caseID)
            await self.backgroundFinished(caseID: caseID, token: token)
        }
        backgroundWork[caseID, default: [:]][token] = work
    }

    /// The picture job, when the case still takes work (not erased, the ledger not closing).
    func pictureJobIfAccepted(_ plan: CaseWholeReading, _ reader: CaseReader, _ prepared: CaseWholeReading.Prepared, caseID: UUID) -> Task<Int, Never>? {
        acceptsWork(caseID) ? pictureJob(plan, reader, prepared, caseID: caseID, background: true) : nil
    }

    private func pictureJobFinished(caseID: UUID, token: UUID) {
        if pictureJobs[caseID]?.token == token { pictureJobs[caseID] = nil }
        backgroundFinished(caseID: caseID, token: token)
    }

    /// Whether a case picture reading is running for the case (tests, the eval harness).
    public func pictureReadingRunning(caseID: UUID) -> Bool { pictureJobs[caseID] != nil }

    /// One link the AI proposed between a checked record and an investigator's issue.
    public struct IssueLink: Sendable, Equatable {
        public let recordID: UUID
        public let issue: String
        public let supports: Bool
    }

    /// Auto-fill (owner 2026-12-06): the AI reads the investigator's issues beside the case's already-checked records and says
    /// which record supports or contradicts which issue. It names records only by number — it cannot add a quote — so every
    /// link rests on a record whose quote was already checked against its document. Under the case's permission; the case's
    /// cached documents are the prefix (as a question's), so it costs about one question.
    public func linkIssues(caseID: UUID, issues: [(label: String, text: String)], records: [CaseAIRecord]) async -> Result<[IssueLink], PictureOutcome> {
        guard !issues.isEmpty, !records.isEmpty else { return .success([]) }
        guard let plan = caseReading else { return .failure(.noAI("the AI case reading is not available")) }
        guard let reader = await plan.reader() else { return .failure(.noAI(await plan.offlineReason() ?? "no AI reader is available")) }
        let context: InvestigationScopeContext
        do { context = try await scopeContext(caseID: caseID) } catch {
            KalsmritikoshLog.brain.error("auto-fill issues: case scope unreadable: \(String(describing: error), privacy: .public)")
            return .failure(.noAI("the case's documents could not be read"))
        }
        let (first, _) = await plan.prepare(caseID: caseID, versions: context.scope.authorizedSourceVersionIDs, binding: cloudScope(caseID: caseID))
        guard let prepared = first else { return .failure(.noAI("no document of this case may be sent to the AI")) }
        guard await plan.permitted(caseID: caseID, prepared: prepared, question: "Link the case's issues") else {
            return .failure(.noAI("the AI has not been allowed to read this case"))
        }
        let task = Self.issueTask(issues: issues, records: records)
        do {
            let reply = try await reader.send(CaseReadSend(caseID: caseID, prefix: prepared.prefix, suffix: task, replyTokens: 4_000,
                                                           ttl: .oneHour, effort: .medium, purpose: "case.issues", clearance: prepared.clearance))
            return .success(Self.issueLinks(reply.text, issues: issues.map(\.label), records: records))
        } catch {
            KalsmritikoshLog.brain.error("auto-fill issues: the AI request failed: \(OnlineFailure.scrubbed(String(describing: error)), privacy: .private)")
            return .failure(.noAI("the AI request did not come back"))
        }
    }

    /// The task: the issues, the numbered records with their checked quotes, and the reply format.
    nonisolated static func issueTask(issues: [(label: String, text: String)], records: [CaseAIRecord]) -> String {
        var s = "Task: link the investigator's issues to the case's records. Each record below was already checked against its document.\nIssues:\n"
        for i in issues { s += "- \(i.label): \(i.text)\n" }
        s += "Records:\n"
        for (n, r) in records.enumerated() { s += "- R\(n + 1): \(r.text) — \u{201C}\(String((r.quote ?? "").prefix(300)))\u{201D}\n" }
        s += """
        For each record whose quote itself directly supports or contradicts an issue, reply ONLY with JSON: \
        {"links": [{"record": "R1", "issue": "\(issues.first?.label ?? "A1")", "stance": "supports"}]} (stance: supports or contradicts). \
        Link only what the quote shows; leave out anything you are unsure of; an empty list is a good answer.
        """
        return s
    }

    /// The links in a reply: only known records, known issues and the two stances; each pair once.
    nonisolated static func issueLinks(_ text: String, issues: [String], records: [CaseAIRecord]) -> [IssueLink] {
        guard let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"),
              let data = String(text[open...close]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let links = obj["links"] as? [[String: Any]] else { return [] }
        var out: [IssueLink] = [], seen = Set<String>()
        for l in links {
            guard let rs = l["record"] as? String, rs.hasPrefix("R"), let n = Int(rs.dropFirst()), n >= 1, n <= records.count,
                  let issue = l["issue"] as? String, issues.contains(issue),
                  let stance = (l["stance"] as? String)?.lowercased(), stance == "supports" || stance == "contradicts" else { continue }
            let key = "\(n)|\(issue)"
            guard seen.insert(key).inserted else { continue }
            out.append(IssueLink(recordID: records[n - 1].id, issue: issue, supports: stance == "supports"))
        }
        return out
    }

    // MARK: - Plan A: the whole-case reader (owner, 2026-11-04)

    /// Which path answered a case question (the bench and the tests read it).
    public enum CaseReadPath: String, Sendable { case wholeCase, retrievalFallback, offlineSearch, notPermitted, nothingSendable }
    public private(set) var lastCasePath: CaseReadPath?
    /// GUI walk 2026-11-18: with AI set up, a reading that failed or was not used said "No AI is set up". Each says its own.
    static let readingFailed = "The AI reading did not come back"
    static let readingNotUsed = "No AI reading was used"

    /// With AI: permission once per case, then one call reading the whole case (or, too large, today's
    /// retrieval with an honest note). Without AI: search results, never rules-written prose.
    private func planAAnswer(_ plan: CaseWholeReading, brain: MasterBrain, caseID: UUID, question: String,
                             access: SensitiveAccessContext, context: InvestigationScopeContext) async throws -> InvestigationAnswer {
        func offline(_ path: CaseReadPath, note: String?, reason: String? = nil) async throws -> InvestigationAnswer {
            lastCasePath = path
            await brain.setCloudReaders(CloudReaders())   // nothing is sent on this path
            let a = try await pipelineAnswer(brain: brain, caseID: caseID, question: question, access: access, context: context)
            var shown = OfflineSearchResults.present(a.verified, question: question, reason: reason)
            if let note { shown = CaseReader.noting(shown, note) }
            return InvestigationAnswer(context: context, verified: shown)
        }
        guard let reader = await plan.reader() else {
            // AI split AI-47 (owner 2026-11-23): the passage composer path is the retired rule pipeline; without the case
            // reader the case shows search results (RetiredPaths.ruleAnswerComposers restores the old fallback).
            if RetiredPaths.isOn(.ruleAnswerComposers), await plan.otherReadersAvailable() {
                lastCasePath = .retrievalFallback
                return try await pipelineAnswer(brain: brain, caseID: caseID, question: question, access: access, context: context)
            }
            return try await offline(.offlineSearch, note: nil, reason: await plan.offlineReason())
        }
        let (firstPrepared, excluded) = await plan.prepare(caseID: caseID, versions: context.scope.authorizedSourceVersionIDs,
                                                           binding: cloudScope(caseID: caseID))
        guard let prepared = firstPrepared else {
            let why = excluded.isEmpty ? "" : " (\(excluded.count) withheld: " + Set(excluded.compactMap(\.reason)).sorted().joined(separator: ", ") + ")"
            return try await offline(.nothingSendable, note: "(No document of this case may be sent to the AI\(why), so these are search results.)",
                                     reason: "No document of this case may be sent to the AI")
        }
        guard await plan.permitted(caseID: caseID, prepared: prepared, question: question) else {
            return try await offline(.notPermitted, note: "(You have not allowed the AI to read this case's documents, so these are search results. Ask again to review the permission.)",
                                     reason: "The AI has not been allowed to read this case")
        }
        // Unified-path program (owner 2026-11-22), AI-17 — ONE path for every case size. Every Brain step
        // runs first (no reader on this brain, no model call): it is the cross-check, and the documents it
        // found are the relevance hint. Then the briefing + the documents in parts, the tools loop, the
        // merge, the second look and the verifier over every document.
        lastCasePath = .wholeCase
        // AI split AI-45 (owner 2026-11-23). The case picture is the briefing (the AI reads every document once and records
        // what it finds, each record quote-checked). D5 (nine-persona run 2026-12-19, owner 2026-12-20): the person's question
        // goes first — it no longer waits for the picture. The picture's read goes through the provider's batch service and
        // took 7–14 minutes before a first question was answered. A case with no picture yet starts it in the background
        // (one reading per case at a time, joined by Auto-fill and the after-answer work); this question is read now with the
        // briefing as it stands, and later questions get the picture once it is done.
        if let state = await plan.pictureState(caseID: caseID), state.isEmpty, acceptsWork(caseID) {
            _ = pictureJob(plan, reader, prepared, caseID: caseID, background: true)
        }
        await brain.setCloudReaders(CloudReaders())
        let steps = await brain.caseEvidenceSteps(question: question, access: access)
        if let refusal = steps.refusal {
            let final = await brain.commitReading(question: question, verified: refusal, originScopeID: caseID)
            await recordAsk(caseID: caseID, question: question, context: context, committedAnswerID: final.ledgerAnswerID)
            return InvestigationAnswer(context: context, verified: final)
        }
        let rules = steps.answer
        // Accuracy E22 (owner 2026-11-30): the app's own reading (rules, no AI, no model call), shown next to the AI's answer
        // where the AI may be weak.
        let ruleReading = await brain.caseRuleReading(question: question, access: access)
        let number = Dictionary(prepared.documents.enumerated().map { ($1.objectID, $0 + 1) }, uniquingKeysWith: { a, _ in a })
        var related: [Int] = []
        for c in rules.citations { if let n = number[c.objectID], !related.contains(n) { related.append(n) } }
        // Speed PERF-22 (owner 2026-11-23) — not tested yet: the case id, so finished parts are kept for a retry.
        // AI split AI-44 (owner 2026-11-23): the agent loop — up to CaseAgent.maxRounds tool steps under the token ceiling;
        // AI-46: the second look is asked about the VERIFIED answer.
        let agent = plan.agentTools(caseID: caseID, question: question, documents: prepared.documents)
        // ALCOA ALC-02 — the question is a recorded AI run (who asked, provider, model asked for, input versions, coverage);
        // the records it stores link to it, and it is finished with the model(s) that answered and the usage.
        let runStamp = agent == nil ? nil : await plan.openRun(caseID: caseID, kind: .question, task: question, prepared: prepared,
                                                               parts: prepared.parts.count)
        agent?.setRun(runStamp)
        var runState = "done", runReason: String? = nil
        let calls = CaseCallUsages()
        let documents = prepared.documents
        var path = CaseReader.PathContext(tools: plan.tools(question, prepared.documents), concurrency: plan.concurrency(),
                                          toolRounds: agent == nil ? 2 : CaseAgent.maxRounds, caseID: caseID, agent: agent,
                                          tokenCeiling: agent == nil ? nil : CaseAgent.tokenCeiling(caseTokens: prepared.tokens, limit: prepared.limit))
        // Accuracy F2 (FAIR3 root cause, 2026-11-25): a trace / where / net / kept question gets the named parties' money in,
        // out and kept in its task (the app's exact sums over the AI's picture records; the prefix is unchanged).
        // Accuracy E9 (FAIR8 hard-meridian q1 / hard-solace q1, 2026-11-28): those lines ARE the app's exact arithmetic (sums
        // over quote-checked records), so a conclusion's "kept 20,000" may rest on them like a sum tool's result; they are
        // passed with the agent's arithmetic to every verdict and shown with it.
        let pictureRecords = await agent?.allRecords().filter { $0.origin == "picture" } ?? []
        let moneyLines = CaseAIUnderstanding.questionMoneyLines(question, records: pictureRecords, number: number)
        path.taskNotes = moneyLines
        // Owner 2026-12-05 — the second look by plan (SecondLookPolicy).
        path.lookPolicy = SecondLookPolicy.current
        // Shown as arithmetic bullets, so the task's own "- " list marker is dropped (the figures are unchanged).
        let moneyArithmetic = moneyLines.map { $0.hasPrefix("- ") ? String($0.dropFirst(2)) : $0 }
        path.verifiedAnswer = { merged in
            guard case .answered(let a) = CaseReader.verdict(reply: merged, question: question, documents: documents, rules: nil,
                                                             arithmetic: (agent?.arithmetic ?? []) + moneyArithmetic) else { return nil }
            return CaseReader.verifiedText(a)
        }
        // FAIR3 §8 item 3 (2026-11-25): the second look is told which statements the checker dropped and why.
        path.droppedClaims = { merged in CaseReader.droppedClaims(reply: merged, documents: documents) }
        // Accuracy F3: the second look gets the picture records about the question's / answer's names that no shown claim
        // cites, and must address each or say why not.
        path.checklist = { merged, answer in
            var shown: [String] = []
            if case .answered(let a) = CaseReader.verdict(reply: merged, question: question, documents: documents, rules: nil,
                                                          arithmetic: (agent?.arithmetic ?? []) + moneyArithmetic) {
                shown = a.citations.map(\.snippet)
            }
            return CaseReader.subjectChecklist(question: question, answer: answer, shownQuotes: shown, records: pictureRecords, number: number)
        }
        // Difference classifier (FAIR6): the second look gets the answer's differing statements with their kind.
        path.differences = { merged in CaseReader.differenceChecklist(reply: merged, documents: documents) }
        var written: VerifiedAnswer
        var firstNotStated = false   // owner 2026-11-30: the second check's risk rule
        // Deep-dive fix (2026-12-02): the second check compares two READINGS — only when the first reading answered or found
        // no statement (never search results after a failed, refused or cancelled reading).
        var firstAnswered = false
        var firstOwnConflicts: Bool?
        do {
            let clearance = prepared.clearance, ttl = plan.questionTTL
            let (merged, look) = try await reader.readCase(parts: prepared.parts, question: question, related: related, context: path) { prefix, suffix in
                let reply = try await reader.send(CaseReadSend(caseID: caseID, prefix: prefix, suffix: suffix, ttl: ttl, purpose: "case.question", clearance: clearance))
                calls.add(reply.usage)
                return reply
            }
            switch CaseReader.verdict(reply: merged, question: question, documents: prepared.documents, rules: rules,
                                      arithmetic: (agent?.arithmetic ?? []) + moneyArithmetic, look: look, ruleReading: ruleReading) {
            case .answered(let a):
                let parts = prepared.parts.count
                var shown = parts > 1 ? CaseReader.noting(a, "(Read by AI in \(parts) parts, every part with the case briefing; the claims were merged and each checked against its document.)") : a
                if let note = CaseReader.secondLookNote(reply: look, question: question, documents: prepared.documents,
                                                        answer: CaseReader.verifiedText(a)) { shown = CaseReader.noting(shown, note) }
                // Fix (AI-50 hard eval, 2026-11-24): the second look said the verified answer may not address the question.
                if let warning = CaseReader.relevanceWarning(look: look) { shown = CaseReader.warning(shown, warning) }
                // AI split AI-49 — the conflicts the AI recorded (quote checked) about the documents this answer cites, and
                // those it recorded while answering, are the answer's conflicts (the Quality strip counts only these).
                // Cost (owner 2026-12-04): the second check's conflict risk is the answer's OWN conflicts — before the case
                // picture's conflicts about the cited documents are added below for the Quality strip.
                firstOwnConflicts = !shown.contradictions.isEmpty
                    || (agent?.recorded.contains { $0.kind == .conflict } ?? false)
                if let agent {
                    let cited = Set(shown.citations.map(\.objectID))
                    let conflicts = await agent.allRecords().filter { r in
                        r.kind == .conflict && (agent.recorded.contains { $0.id == r.id }
                            || r.document.map(cited.contains) == true || r.documentB.map(cited.contains) == true)
                    }
                    shown = AIFindingLabels.withAIConflicts(shown, conflicts)
                }
                written = shown; firstAnswered = true
            case .notStated(let a): written = a; firstNotStated = true; firstAnswered = true
            case .failed(let reason):
                written = VerifiedAnswerComposer.flagged(OfflineSearchResults.present(rules, question: question, reason: Self.readingFailed), reason: reason)
            case .notSent:
                written = OfflineSearchResults.present(rules, question: question, reason: Self.readingNotUsed)
            }
        } catch is CancellationError {
            KalsmritikoshLog.brain.info("case reading cancelled")
            written = OfflineSearchResults.present(rules, question: question, reason: Self.readingNotUsed)
            runState = "cancelled"; runReason = "cancelled"
        } catch {
            KalsmritikoshLog.brain.error("case reading failed: \(OnlineFailure.scrubbed(String(describing: error)), privacy: .public)")
            written = VerifiedAnswerComposer.flagged(OfflineSearchResults.present(rules, question: question, reason: Self.readingFailed), reason: OnlineFailure.note(for: error))
            runState = "failed"; runReason = OnlineFailure.scrubbed(String(describing: error))
        }
        if let agent {
            await plan.finishRun(runStamp, caseID: caseID, state: runState, reason: runReason, usage: calls.all,
                                 stored: agent.recorded.count, rejected: agent.rejected, transcript: agent.transcript, rejectedWrites: agent.rejectedWrites)
        }
        // Subject cases (2026-12-22): a refusal names the files whose machine readings wait for a person's check.
        written = CaseReader.awaitingCheck(written, files: CaseReader.filesAwaitingCheck(prepared.documents))
        // ALCOA ALC-08 — a reply answered by another model than the one asked for (a server-side fallback) says so.
        if let note = CaseWholeReading.fallbackNote(requested: plan.modelRequested(), served: calls.served), !written.refused {
            written = CaseReader.noting(written, note)
        }
        // ALCOA ALC-09 — the answer says when the reading stopped before the AI was done: the step limit, the cost ceiling, or
        // a failed part of the case picture (K documents not read for it). The Quality strip shows the same line.
        var stops = agent?.stoppedEarly ?? []
        let unreadPicture = CasePictureFailures.shared.documents(caseID: caseID).intersection(prepared.documents.map(\.objectID))
        if !unreadPicture.isEmpty { stops.append(CaseAgent.pictureFailedNote(unreadPicture.count)) }
        if !stops.isEmpty, !written.refused { written = CaseReader.stoppedEarly(written, stops) }
        // Second review (2026-12-02): a case erased while this question was being read keeps no answer and starts no work —
        // also when the erase already FINISHED during the read (review 2026-12-05: the erasure count moved since the start).
        guard !erasedSinceStart(caseID) else { throw CaseErasureError.caseNotFound }
        let final = await brain.commitReading(question: question, verified: written, originScopeID: caseID)
        await recordAsk(caseID: caseID, question: question, context: context, committedAnswerID: final.ledgerAnswerID)
        guard !erasedSinceStart(caseID) else { throw CaseErasureError.caseNotFound }
        // Unified path AI-26 (owner 2026-11-22) — not tested yet. The independent second reading
        // runs after the AI-read case answer (AI is on on this path); a differing value marks it
        // "Needs review" in the Answer Journal.
        await brain.scheduleComposeTwin(question: question, committed: final)
        // Owner decision 2026-11-30 — the second AI check (an independent second reading; an AI decision where the two
        // differ) runs in the BACKGROUND after this answer is shown: every answer on Highest Precision, a risky one otherwise.
        // It is one of the case's after-answer jobs (cancelled with the case or when the ledger closes) and reports its steps.
        if acceptsWork(caseID), agent != nil, firstAnswered, let answerID = final.ledgerAnswerID, !final.refused,
           let reason = AnswerCheck.reason(level: PrecisionChecks.level, question: question,
                                           first: AnswerCheck.FirstAnswer(shown: final, notStated: firstNotStated, ownConflicts: firstOwnConflicts)) {
            let level = PrecisionChecks.level
            let firstReading: AnswerCheck.Reading = firstNotStated ? .notStated : .answered(written)
            let checkPlan = plan, checkPrepared = prepared, checkRelated = related, notes = moneyLines, arithmeticLines = moneyArithmetic
            let token = UUID()
            let work = Task(priority: .utility) {
                await BackgroundAIWork.$active.withValue(true) {
                    await self.runAnswerCheck(AnswerCheck.Status(answerID: answerID, caseID: caseID, question: question,
                                                                 step: .queued(reason: reason), level: level, reason: reason),
                                              first: firstReading, plan: checkPlan, reader: reader, prepared: checkPrepared,
                                              related: checkRelated, notes: notes, moneyArithmetic: arithmeticLines)
                }
                await self.backgroundFinished(caseID: caseID, token: token)
            }
            backgroundWork[caseID, default: [:]][token] = work
        }
        // Owner decision 2026-11-30 — the AI reads the case documents' weak pages (every page on Highest Precision) from
        // their images, in the background; the next reading of the case gets them beside the documents' own text.
        // Deep-dive fix (2026-12-02): only the document versions the case reading itself sent (cleared — never privileged,
        // protected or another case's — and one version per document, the one the reading uses), under the case's own
        // clearance; one page job per case at a time (two questions never pay for the same pages twice).
        if agent != nil { startPageJob(caseID: caseID, prepared: prepared) }
        // Unified path AI-37 (owner 2026-11-22, round 2) — not tested yet. AI all the time: the briefing's AI
        // suggestions, once per case document set, after the answer (never delays it).
        let suggestionPlan = plan, readPrepared = prepared
        // Fix (AI-50 hard eval, 2026-11-24): the after-answer work is kept per case, so closing the ledger or erasing the
        // case cancels it (`cancelBackgroundWork`) instead of leaving it running against a closed ledger.
        if acceptsWork(caseID) {
            let token = UUID()
            let work = Task(priority: .utility) {
                await BackgroundAIWork.$active.withValue(true) {
                    await suggestionPlan.ensureAISuggestions(reader, readPrepared, caseID: caseID)
                }
                // AI split AI-45 (owner 2026-11-23): new or changed documents are read into the case picture after the answer —
                // D5: through the case's one picture job (joined when the question above already started it).
                if !Task.isCancelled, let picture = await self.pictureJobIfAccepted(suggestionPlan, reader, readPrepared, caseID: caseID) {
                    await withTaskCancellationHandler { _ = await picture.value } onCancel: { picture.cancel() }
                }
                await self.backgroundFinished(caseID: caseID, token: token)
            }
            backgroundWork[caseID, default: [:]][token] = work
        }
        return InvestigationAnswer(context: context, verified: final)
    }

    /// Fix (AI-50 hard eval, 2026-11-24) — the after-answer background work (AI suggestions, case picture) per case.
    private var backgroundWork: [UUID: [UUID: Task<Void, Never>]] = [:]
    private var closed = false
    /// Second review (2026-12-02) — the cases being erased: they answer nothing and start no after-answer work until the
    /// erase has finished (`erasureFinished`).
    private var erasing: Set<UUID> = []
    /// Review 2026-12-05 — how many erasures of each case have started (never reset), and the count when this question began.
    private var erasures: [UUID: Int] = [:]
    @TaskLocal private static var erasuresAtStart = 0
    private func erasedSinceStart(_ caseID: UUID) -> Bool {
        erasing.contains(caseID) || erasures[caseID, default: 0] != Self.erasuresAtStart
    }
    /// Whether a question in this case may start after-answer work now.
    private func acceptsWork(_ caseID: UUID) -> Bool { !closed && !erasing.contains(caseID) }

    private func backgroundFinished(caseID: UUID, token: UUID) {
        backgroundWork[caseID]?[token] = nil
        if backgroundWork[caseID]?.isEmpty == true { backgroundWork[caseID] = nil }
    }

    // MARK: - The second AI check (owner decision 2026-11-30)

    /// Where the check's steps go (AppState: the answer's status line, the activity list, the ledger). nil = not reported.
    public typealias CheckSink = @Sendable (AnswerCheck.Status) async -> Void
    private var checkSink: CheckSink?
    public func setCheckSink(_ sink: CheckSink?) { checkSink = sink }

    /// Reads the case documents' pages from their images (AppState.readCasePagesWithAI). nil = not read.
    /// (case, the case reading's clearance, the versions it sent, level).
    public typealias PageReader = @Sendable (UUID, CloudSourceClearance, Set<UUID>, PrecisionChecks.Level) async -> Void
    private var pageReader: PageReader?
    /// The cases whose page reading is running (one at a time per case).
    private var pageJobs: Set<UUID> = []
    private func pageJobFinished(caseID: UUID) { pageJobs.remove(caseID) }
    public func setPageReader(_ reader: PageReader?) { pageReader = reader }

    /// The independent second reading, the comparison and — when they differ — the AI decision. Each reading goes through
    /// the same agent loop, tools and checker as the first; the second never sees the first answer; the kept part replies
    /// make a stopped check resume where it stopped.
    private func runAnswerCheck(_ start: AnswerCheck.Status, first: AnswerCheck.Reading, plan: CaseWholeReading, reader: CaseReader,
                                prepared: CaseWholeReading.Prepared, related: [Int], notes: [String], moneyArithmetic: [String]) async {
        var status = start
        func report(_ step: AnswerCheck.Step) async { status.step = step; await checkSink?(status) }
        await report(.queued(reason: start.reason))
        guard let caseID = start.caseID else { return }
        let question = start.question
        // One reading with its own task note, purpose and agent run; nil = it failed (the reason). `prepared` is the case as
        // this reading sees it (the text-only reading: the documents' own text, without the AI page readings).
        func read(note: String, purpose: String, prepared: CaseWholeReading.Prepared) async
            -> (reading: AnswerCheck.Reading, text: String, failure: String?) {
            let documents = prepared.documents
            let agent = plan.agentTools(caseID: caseID, question: question, documents: documents)
            let runStamp = agent == nil ? nil : await plan.openRun(caseID: caseID, kind: .question, task: "\(purpose): \(question)",
                                                                   prepared: prepared, parts: prepared.parts.count)
            agent?.setRun(runStamp)
            let calls = CaseCallUsages()
            var path = CaseReader.PathContext(tools: plan.tools(question, documents), concurrency: plan.concurrency(),
                                              toolRounds: agent == nil ? 2 : CaseAgent.maxRounds, secondLook: false, caseID: caseID, agent: agent,
                                              tokenCeiling: agent == nil ? nil : CaseAgent.tokenCeiling(caseTokens: prepared.tokens, limit: prepared.limit))
            path.taskNotes = notes + [note]
            var state = "done", reason: String?
            do {
                let clearance = prepared.clearance, ttl = plan.questionTTL
                let (merged, _) = try await reader.readCase(parts: prepared.parts, question: question, related: related, context: path) { prefix, suffix in
                    let reply = try await reader.send(CaseReadSend(caseID: caseID, prefix: prefix, suffix: suffix, ttl: ttl, purpose: purpose, clearance: clearance))
                    calls.add(reply.usage)
                    return reply
                }
                let outcome = CaseReader.verdict(reply: merged, question: question, documents: documents, rules: nil,
                                                 arithmetic: (agent?.arithmetic ?? []) + moneyArithmetic)
                if let agent {
                    await plan.finishRun(runStamp, caseID: caseID, state: state, reason: reason, usage: calls.all, stored: agent.recorded.count,
                                         rejected: agent.rejected, transcript: agent.transcript, rejectedWrites: agent.rejectedWrites)
                }
                switch outcome {
                case .answered(let a): return (.answered(a), merged, nil)
                case .notStated: return (.notStated, merged, nil)
                case .failed(let why): return (.none, merged, why)
                case .notSent: return (.none, merged, "not sent")
                }
            } catch {
                state = error is CancellationError ? "cancelled" : "failed"
                reason = OnlineFailure.scrubbed(String(describing: error))
                if let agent {
                    await plan.finishRun(runStamp, caseID: caseID, state: state, reason: reason, usage: calls.all, stored: agent.recorded.count,
                                         rejected: agent.rejected, transcript: agent.transcript, rejectedWrites: agent.rejectedWrites)
                }
                return (.none, "", error is CancellationError ? "stopped" : OnlineFailure.note(for: error))
            }
        }
        await report(.secondReading)
        let second = await read(note: AnswerCheck.secondReadingNote, purpose: "case.second", prepared: prepared)
        // Deep-dive fix (2026-12-02): a stopped check says so (its line and activity end) instead of spinning forever.
        guard !Task.isCancelled else { await report(.finished(.failed, summary: "stopped", decided: nil)); return }
        if let failure = second.failure { await report(.finished(.failed, summary: failure, decided: nil)); return }
        // Owner decision 2026-12-12 — Highest Precision also reads the case from the documents' own text only (no AI page
        // readings), so the comparison sets readings of different inputs against each other. Its own run records it.
        var textOnly: AnswerCheck.TextOnlyResult?
        var textOnlyReading: AnswerCheck.Reading?
        if start.level == .full {
            if let plain = CaseWholeReading.withoutPageReadings(prepared) {
                let r = await read(note: AnswerCheck.textOnlyReadingNote, purpose: "case.textOnly", prepared: plain)
                guard !Task.isCancelled else { await report(.finished(.failed, summary: "stopped", decided: nil)); return }
                if let failure = r.failure {
                    textOnly = .failed(failure)
                } else {
                    textOnlyReading = r.reading
                    let (same, why) = AnswerCheck.compare(first, r.reading, question: question)
                    textOnly = same ? .agrees : .differs(note: why)
                }
            } else {
                textOnly = .notNeeded
            }
        }
        let textOnlyLine = textOnly.map(AnswerCheck.textOnlySummary) ?? ""
        await report(.comparing)
        let (agree, note) = AnswerCheck.compare(first, second.reading, question: question)
        var differsTextOnly = false
        if case .differs = textOnly { differsTextOnly = true }
        if agree && !differsTextOnly { await report(.finished(.agrees, summary: note + textOnlyLine, decided: nil)); return }
        await report(.deciding)
        func shown(_ r: AnswerCheck.Reading) -> String {
            switch r {
            case .answered(let a): return CaseReader.verifiedText(a)
            case .notStated: return "The documents do not state the answer."
            case .none: return "(no reading)"
            }
        }
        let third = textOnlyReading.map(shown)
        let decisionText = AnswerCheck.decisionNote(first: shown(first), second: shown(second.reading), textOnly: third)
        let decision = await read(note: decisionText, purpose: "case.decide", prepared: prepared)
        guard !Task.isCancelled else { await report(.finished(.failed, summary: "stopped", decided: nil)); return }
        let choice = AnswerCheck.decision(in: decision.text).map { " The AI chose: \($0)." } ?? ""
        let found = note + textOnlyLine
        let readings = third == nil ? "two readings" : "three readings"
        switch decision.reading {
        case .answered(let a):
            await report(.finished(.decided, summary: found + choice, decided: a.body))
        case .notStated:
            await report(.finished(.decided, summary: found + choice + " The decision: the documents do not state the answer.",
                                   decided: "The documents do not state the answer (the AI decision after \(readings))."))
        case .none:
            let failed = decision.failure.map { " The decision could not finish: \($0)." } ?? ""
            await report(.finished(.differs, summary: found + failed, decided: nil))
        }
    }

    /// Wait until the case's after-answer jobs running NOW have finished (the eval harness, before it writes an answer out;
    /// the app itself never waits — the person keeps working).
    public func waitForBackgroundWork(caseID: UUID) async {
        for job in Array((backgroundWork[caseID] ?? [:]).values) { await job.value }
    }

    /// How many after-answer jobs are running (nil = every case).
    public func backgroundWorkCount(caseID: UUID? = nil) -> Int {
        caseID.map { backgroundWork[$0]?.count ?? 0 } ?? backgroundWork.values.reduce(0) { $0 + $1.count }
    }

    /// Cancel the after-answer work of one case (nil = every case, and no new work starts: the ledger is closing).
    /// Returns at once; the jobs stop at their next suspension point (a cancelled send throws CancellationError).
    public func cancelBackgroundWork(caseID: UUID? = nil) {
        if caseID == nil { closed = true }
        let jobs = caseID.map { backgroundWork[$0].map { Array($0.values) } ?? [] } ?? backgroundWork.values.flatMap(\.values)
        for job in jobs { job.cancel() }
        if let caseID { backgroundWork[caseID] = nil } else { backgroundWork.removeAll() }
        // ALCOA ALC-09 — the remembered failed picture parts of an erased (or closed) case go with it.
        if let caseID { CasePictureFailures.shared.forget(caseID: caseID) }
        if !jobs.isEmpty { KalsmritikoshLog.brain.info("case background work cancelled: \(jobs.count, privacy: .public) job(s)") }
    }

    /// Deep-dive fix (2026-12-02): cancel one case's after-answer work and WAIT until it has stopped — a case erasure calls
    /// this, so nothing a job was about to write (a page reading, a picture record) lands after the case is gone.
    /// Second review (2026-12-02): from this call until `erasureFinished`, the case answers nothing and starts no new work;
    /// the wait is bounded (`stopWait`) so an erasure can never hang on a job that does not stop — a job still running then
    /// is cancelled and writes nothing (each write checks cancellation), and the timeout is logged.
    public func cancelBackgroundWorkAndWait(caseID: UUID, stopWait: Duration = .seconds(30)) async {
        erasing.insert(caseID)
        erasures[caseID, default: 0] += 1
        let jobs = backgroundWork[caseID].map { Array($0.values) } ?? []
        cancelBackgroundWork(caseID: caseID)
        guard !jobs.isEmpty else { return }
        // Review 2026-12-05: a task group waits for ALL its children (and waiting on a job's value ignores cancellation), so
        // the bound is a race resumed once — by the jobs ending or by the wait running out, whichever comes first.
        let stopped: Bool = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            let pending = OSAllocatedUnfairLock<CheckedContinuation<Bool, Never>?>(initialState: done)
            @Sendable func finish(_ value: Bool) { pending.withLock { c in c?.resume(returning: value); c = nil } }
            Task { for job in jobs { await job.value }; finish(true) }
            Task { try? await Task.sleep(for: stopWait); finish(false) }
        }
        if !stopped {
            KalsmritikoshLog.brain.error("case erasure: \(jobs.count, privacy: .public) background job(s) still stopping after the wait; the erase goes on")
        }
    }

    /// The erase of this case has finished (or was refused): the case may answer again (a refused erase leaves it as it was).
    public func erasureFinished(caseID: UUID) { erasing.remove(caseID) }

    /// "Stop AI for this case" (second review, 2026-12-02): the permission is withdrawn and the case's after-answer work
    /// stops now, instead of running on to its next send.
    public func stopAI(caseID: UUID) { cancelBackgroundWork(caseID: caseID) }

    /// The ledger closed (`cancelBackgroundWork()` with no case): no question starts more after-answer work.
    public var isClosed: Bool { closed }

    /// Unified path REASON-17 (owner 2026-11-22, round 2) — not tested yet. One recorded artifact and whether the case's
    /// scope changed since it was recorded.
    public struct ScopeArtifactStatus: Sendable, Identifiable, Hashable {
        public let id: UUID
        public let kind: InvestigationScopeArtifactKind
        public let artifactID: String
        public let recordedAt: Date
        public let stale: Bool
    }

    /// Unified path REASON-17 (owner 2026-11-22, round 2) — not tested yet. Records the case's methods, data sets and work
    /// products not yet in the scope ledger, under the scope current NOW (an artifact is recorded the first time this runs
    /// after it was made: after each case question and when the scope list opens), then lists every recorded artifact with
    /// its stale state (its fingerprint differs from the case's current one).
    public func scopeArtifactStatus(caseID: UUID) async throws -> [ScopeArtifactStatus] {
        guard let scopeLedger else { return [] }
        let context = try await scopeContext(caseID: caseID)
        for item in try await scopeLedger.unrecordedArtifacts(caseID: caseID) {
            do {
                try await scopeLedger.record(caseID: caseID, kind: item.kind, artifactID: item.id, fingerprint: context.fingerprint,
                                             caseRevision: context.caseRevision, at: Date())
            } catch InvestigationScopeLedgerError.alreadyRecorded {
                continue
            } catch {
                KalsmritikoshLog.storage.error("scope artifact not recorded: \(String(describing: error), privacy: .public)")
            }
        }
        return try await scopeLedger.artifacts(caseID: caseID).map {
            ScopeArtifactStatus(id: $0.id, kind: $0.kind, artifactID: $0.artifactID, recordedAt: $0.createdAt,
                                stale: $0.fingerprint != context.fingerprint)
        }
    }

    private func recordAsk(caseID: UUID, question: String, context: InvestigationScopeContext, committedAnswerID: UUID?) async {
        // Unified path REASON-17 (owner 2026-11-22) — not tested yet.
        if let scopeLedger, let committedAnswerID {
            do {
                try await scopeLedger.record(caseID: caseID, kind: .ask, artifactID: committedAnswerID.uuidString,
                                             fingerprint: context.fingerprint, caseRevision: context.caseRevision, at: Date())
            } catch {
                KalsmritikoshLog.storage.error("ask scope-artifact record failed: \(String(describing: error), privacy: .public)")
            }
        }
        // Unified path REASON-17 (owner 2026-11-22, round 2) — not tested yet. Methods, data sets and work products made
        // since the last question are recorded too.
        if scopeLedger != nil {
            do { _ = try await scopeArtifactStatus(caseID: caseID) } catch {
                KalsmritikoshLog.storage.error("scope artifact sweep failed: \(String(describing: error), privacy: .public)")
            }
        }
        guard let artifacts, let committedAnswerID else { return }
        do {
            try await artifacts.record(caseID: caseID, caseRevision: context.caseRevision, scope: context.scope, phase: .ask,
                                       artifactID: committedAnswerID,
                                       detail: "question=\(CasePhaseArtifactRepository.questionDigest(question))", at: Date())
        } catch {
            KalsmritikoshLog.storage.error("ask phase-artifact record failed (phase stays unobserved): \(error)")
        }
    }

    /// The case-scoped pipeline answer (the path before plan A, unchanged).
    private func pipelineAnswer(brain: MasterBrain, caseID: UUID, question: String, access: SensitiveAccessContext,
                                context: InvestigationScopeContext) async throws -> InvestigationAnswer {
        // NINTH/TENTH AUDIT — consume the lifecycle STREAM and require the
        // COMMIT PROOF: `.verifiedFinal` carries the ledger answer ID only
        // when `lockVerifiedFinal` actually succeeded (a degraded no-ledger
        // final carries nil; a persistence failure yields a non-refused
        // `.incomplete`). Only an answer with its durable ledger identity
        // may count as machine-observed phase evidence — and that identity
        // IS the recorded artifact ID, validated by the repository against
        // a real verifiedFinal ledger event.
        var verified: VerifiedAnswer?
        var committedAnswerID: UUID?
        // TWELFTH AUDIT — the answer's ORIGIN (this case) is stamped on the
        // durable answer header at creation, so phase evidence later
        // requires artifact origin, not merely first binding.
        for await update in await brain.answerStream(question: question, access: access,
                                                     originScopeID: caseID) {
            switch update {
            case .verifiedFinal(let a): verified = a; committedAnswerID = a.ledgerAnswerID
            case .corrected(let a, _):  verified = a
            case .incomplete(let a):    verified = a; committedAnswerID = nil
            default: continue
            }
        }
        let answer = verified ?? VerifiedAnswer(
            body: "Investigations Made Easy produced no terminal answer.", citations: [], confidence: .zero,
            refused: true, refusalReason: "answerStream closed without a terminal event.")
        // PHASE B-2 — observable ask phase (question digest only in the
        // detail; the question text never persists). A failed write loses
        // only the OBSERVATION (the phase stays machine-unobserved —
        // fail-closed for conformance), but it is logged, never swallowed.
        if let artifacts, let committedAnswerID {
            do {
                // ELEVENTH AUDIT — the observation is bound to the exact case
                // state the answer was produced under (revision + INV-01-C4
                // scope fingerprint from THIS request's resolved context).
                try await artifacts.record(
                    caseID: caseID, caseRevision: context.caseRevision,
                    scope: context.scope,
                    phase: .ask,
                    artifactID: committedAnswerID,
                    detail: "question=\(CasePhaseArtifactRepository.questionDigest(question))",
                    at: Date())
            } catch {
                KalsmritikoshLog.storage.error("ask phase-artifact record failed (phase stays unobserved): \(error)")
            }
        }
        return InvestigationAnswer(context: context, verified: answer)
    }
}
