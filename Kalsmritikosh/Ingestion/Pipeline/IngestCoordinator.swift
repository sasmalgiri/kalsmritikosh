//
//  IngestCoordinator.swift
//  Kalsmritikosh
//
//  Single entry-point for turning a file on disk into persisted rows.
//  Steps: detect type → load → clean → classify → chunk → extract
//  entities + events + relationships → embed chunks → write everything →
//  emit a SubjectInvalidation so the MemoryDistiller can update only the
//  affected subjects.
//

import Foundation
import OSLog
import os
import CryptoKit


/// F01 — the ingest memory budget. Above `streamAboveBytes` a file is read in bounded record
/// batches when its loader can stream; above `deferWholeFileAboveBytes` a file whose loader cannot
/// stream is deferred (custody kept, resource limit recorded) rather than loaded whole.
/// F04 — a loader that RESUMES (SQLite) is always walked record by record, at any size, and one run
/// processes at most `resumable.unitsPerRun` units; the rest is deferred to a durable cursor.
public struct IngestMemoryBudget: Sendable, Equatable {
    public let streamAboveBytes: Int64
    public let deferWholeFileAboveBytes: Int64
    public let batch: StreamBatchBudget
    public let resumable: ResumableStreamBudget

    public nonisolated init(streamAboveBytes: Int64, deferWholeFileAboveBytes: Int64, batch: StreamBatchBudget = .standard,
                            resumable: ResumableStreamBudget = .standard) {
        self.streamAboveBytes = streamAboveBytes
        self.deferWholeFileAboveBytes = max(streamAboveBytes, deferWholeFileAboveBytes)
        self.batch = batch
        self.resumable = resumable
    }

    public nonisolated static let standard = IngestMemoryBudget(
        streamAboveBytes: 64 * 1024 * 1024, deferWholeFileAboveBytes: 4 * 1024 * 1024 * 1024)
}

public actor IngestCoordinator {
    /// Thrown when a file is intentionally NOT ingested (not a failure). Callers
    /// treat it as "processed, skipped" so it doesn't count as an error.
    public enum IngestSkipped: Error, Sendable { case mediaDeferred }

    public struct Result: Sendable {
        public let fileRecord: FileRecord
        public let object: KnowledgeObject
        public let chunkCount: Int
        public let entityCount: Int
        public let eventCount: Int
        public let documentClass: DocumentClass
        public let invalidations: [SubjectInvalidation.Subject]
        /// USF-001 — the canonical source + source-version this ingest resolved (intake path).
        public var logicalSourceID: UUID? = nil
        public var sourceVersionID: UUID? = nil
        public var intakeOutcome: SourceIntakeOutcome? = nil
        /// USF-001.1 — the single terminal processing outcome, written once by runIngest.
        public var processingStatus: IngestAttemptsRepository.Status? = nil
        public var processingStage: String? = nil
        public var processingDetail: String? = nil
        /// USF-M3 — the canonical completion snapshot for the resolved source version (nil in rigs
        /// without the completion service). "Searchable now; evidence upgrade pending" lives here.
        public var completionSnapshot: IngestionCompletionSnapshot? = nil
        /// USF-M3 — the kinds of durable background upgrade work scheduled after this pass.
        public var workScheduled: [SourceUpgradeKind] = []
    }

    /// USF-M1 — the ONE production routing authority. Exactly one plugin owns each SourceType; the
    /// coordinator no longer consults LoaderRegistry or StructuralParserRegistry independently.
    private let universalExecutor: UniversalParserExecutor
    /// USF-M2 — safe container expansion + coverage. Nil in lightweight rigs (members still ingest,
    /// but no container manifest is recorded); wired in production so coverage is durable.
    private let containerCoordinator: ContainerProcessingCoordinator?
    /// HOST-8c — walks an iOS backup's virtual tree. Separate from the container
    /// coordinator on purpose: a backup member needs no extraction, so nothing in
    /// the ZIP path is touched.
    private let backupCoordinator: BackupExpansionCoordinator?
    /// USF-M3 — progressive on-demand upgrade. Nil unless `configureUpgrades` is called with a database
    /// + upgrade-job ledger (production + progressive tests). Existing rigs leave these nil (unchanged).
    private var sourceUpgrade: SourceUpgradeCoordinator? = nil
    private var completionService: IngestionCompletionService? = nil
    private var byteResolver: SourceVersionByteResolver? = nil
    private var reprocessing: SourceReprocessingCoordinator? = nil   // USF-010
    private var upgradeDatabase: Database? = nil
    /// F04 — the persisted job queue continuation work is scheduled into.
    private var upgradeJobs: SourceUpgradeJobRepository? = nil
    /// I1 (module .boilerplateEmbedSkip) — learned cross-document boilerplate.
    /// Built once a database is wired (configureUpgrades). Consulted at the embed
    /// gate to skip chunks that are mostly a known template; nil ⇒ feature off.
    private var boilerplateRegistry: BoilerplateRegistry? = nil
    /// F01 — when a file is too large to hold all of its records in memory at once.
    private var memoryBudget = IngestMemoryBudget.standard
    private let cleaner: Cleaner
    private let classifier: DocumentClassifier
    private let chunker: Chunker
    private let entityExtractor: EntityExtractor?
    private let entityLinker: EntityLinker?
    private let entityQualityGate: EntityQualityGate?
    private let eventExtractor: EventExtractor?
    /// HISTORY Phase C.2 — produces 5W+H slots per event for the
    /// Phase D narrative composer. Nil = events still get inserted
    /// but `narrative_slots_json` stays as the column default '{}'.
    private let narrativeSlotExtractor: NarrativeSlotExtractor?
    private let relationshipExtractor: Tier1RelationshipExtractor?
    private let embedder: Embedder?

    private let files: FilesRepository
    private let objects: KnowledgeObjectRepository
    private let chunks: ChunksRepository
    private let entities: EntitiesRepository?
    private let events: EventsRepository?
    private let relationships: RelationshipsRepository?
    private let vectors: VectorStore?
    /// P1.2 — where a TOLERATED failure is recorded instead of vanishing. See
    /// DerivationFailureRepository for the corrupting-vs-lossy split this
    /// enforces. Optional so existing call sites and tests compile unchanged;
    /// when absent, a tolerated failure still reaches OSLog.
    private let derivationFailures: DerivationFailureRepository?
    /// G2-SYNTHETIC-QUESTIONS — optional repository; when wired, the
    /// ingest pipeline generates and writes hypothetical questions for
    /// each chunk so the retriever can match question-shaped queries
    /// against question-shaped projections of the corpus.
    ///
    /// Generation runs OUT-OF-BAND via `synthQueue` so re-ingest of a
    /// 42K-chunk archive completes in minutes instead of hours. The
    /// queue is allowed to drain on its own schedule; the ingest path
    /// returns once KO + chunks + entities + events + bonds are
    /// persisted. Falls back to inline generation when the queue
    /// isn't wired (smoke tests, the eval harness).
    private let syntheticQuestions: SyntheticQuestionsRepository?
    private let syntheticQuestionGenerator: any SyntheticQuestionGenerator
    private let synthQueue: SyntheticQuestionQueue?
    /// A2 — when both are wired, a real ingest ALSO persists the canonical
    /// structural evidence layer (typed EvidenceBlocks + source version +
    /// document profile) additively, alongside the legacy KnowledgeObject path.
    /// nil = structural layer not populated (no regression to the KO path).
    private let evidenceStore: EvidenceStore?
    /// A5.1 — when wired, structural blocks yield directly-observed Assertions
    /// (the claim–evidence ledger between EvidenceBlocks and typed rows). nil =
    /// assertion ledger not populated from ingest (no regression).
    private let assertions: AssertionsRepository?
    /// SEM — when wired, the domain packs run over each substantive block's text
    /// and persist evidence-linked GenericFacts (derived projections carrying the
    /// exact block ids they came from). nil = domain facts not derived from ingest.
    private let genericFacts: GenericFactRepository?
    private let domainFactExtractor = DomainFactExtractor()
    /// EV-005 — optional managed-evidence vault. When wired AND the managedEvidenceMode
    /// flag is on, each real ingest also copies the source bytes into the content-addressed
    /// vault so the exact version can be reopened later. nil, or flag off, = reference mode
    /// (no copy) — the default, unchanged behavior.
    private let evidenceVault: EvidenceVault?
    /// USF-001.1 — MANDATORY. Every accessible file receives canonical source + source-version
    /// custody through the atomic intake repository BEFORE any loader/parser runs. Unchanged /
    /// moved / aliased outcomes skip parsing; loader/parser failures retain custody. There is no
    /// legacy identity path — intake is the sole pre-parser identity authority.
    private let intakeCoordinator: UniversalSourceIntakeCoordinator
    /// USF-002 — when wired, the loader / structural / indexing stages advance the source
    /// version's independent readiness dimensions (text, structure, indexing) as durable
    /// representations become available. nil = readiness not updated by the pipeline (intake
    /// still bootstraps the ten dimensions; forward stages simply don't advance them).
    private let readiness: SourceReadinessRepository?
    /// MMI-FINAL — when wired, the deterministic typed-field producer runs over the persisted
    /// EvidenceBlocks after a structural parse and advances the typedFieldExtraction readiness
    /// dimension. nil = no typed-field extraction (backward compatible).
    private let typedFields: TypedFieldRepository?
    /// ING-006 — when wired, the background embedding drain yields to interactive queries
    /// via this gate (checked between batches). nil = no priority gating (drain runs freely).
    private let priorityGate: QueryPriorityGate?
    /// PA-PROD B3 — when wired, a successful real ingest fires an incremental Claim projection
    /// for the committed source (its affected subjects → Claims, plus derived-membership refresh
    /// for the workspaces that hold it). The SAME actor instance as the boot backfill, so the
    /// two never scan concurrently. Fire-and-forget + failure-isolated: never fails the ingest.
    /// nil = no incremental projection (the boot backfill still covers everything).
    private let claimProjection: ClaimProjectionBackfill?
    /// A2 §7.3/§7.7 — durable per-file ingest outcome (best-effort). nil = not
    /// recorded (behaviour otherwise unchanged).
    private let ingestAttempts: IngestAttemptsRepository?
    /// Consecutive failed reads after which a folder pass stops re-reading an unchanged file (N8).
    nonisolated static let passiveRereadLimit = 3
    /// Set by Sources ▸ Read again for its own ingest: re-read whatever the failure streak.
    @TaskLocal nonisolated static var explicitReread = false
    /// A2 §7.6 — parent→child source provenance (email→attachment, …). nil =
    /// relations not recorded.
    private let sourceRelations: SourceRelationsRepository?
    /// G2-QA-PAIRS — optional. When wired AND the loader produced ≥2
    /// KOs per file (e.g. an mbox), the QA-pair extractor runs after
    /// the per-KO loop and persists summarised pairs for retrieval.
    private let qaPairs: QAPairsRepository?
    private let qaPairExtractor: any QAPairExtractor
    /// G3.12 — typed-bond construction. When wired, every KO's
    /// per-context bonds (sent_by, discusses, affiliated_with, …)
    /// are upserted into `fact_bonds` after the entity/event/
    /// relationship write block. Nil = phase-3 bonds disabled
    /// (older boot paths, smoke tests).
    private let bondConstructor: BondConstructor?
    /// OPS-005 — when wired, every email KO's role-separated participant
    /// addresses are persisted into email_participant_occurrences.
    /// nil = occurrence ledger not populated (no regression).
    private let emailParticipantRepository: EmailParticipantRepository?
    /// G2-3 — per-chunk contextual retrieval. When wired, produces a
    /// one-sentence prefix for each chunk that describes the chunk's
    /// role in the parent document. Prepended ONLY at embed time so
    /// the stored chunk.text + FTS rows are untouched. Nil = chunks
    /// embed without per-chunk context (heuristic doc-context still
    /// applies).
    private let contextPrefixGenerator: (any ContextPrefixGenerator)?
    /// Phase J.13 — live observability. Bumped at each pipeline
    /// stage so the Live tab's workflow strip shows real counts.
    /// Optional — when nil the bumps are no-ops and ingest behaves
    /// exactly as before.
    private let pipelineMetrics: PipelineMetrics?
    /// T18 — optional chain-of-custody ledger. nil = custody logging off.
    private let custody: CustodyRepository?

    /// Pins the custody mode for direct-file intake regardless of the user's
    /// managed-evidence Settings toggle. nil (production) = honor the toggle;
    /// tests pin .referenced so tamper-safety guarantees are verified
    /// deterministically on any machine.
    private let custodyModeOverride: SourceCustodyMode?

    private let invalidationContinuation: AsyncStream<SubjectInvalidation>.Continuation
    public nonisolated let invalidations: AsyncStream<SubjectInvalidation>

    public init(
        universalRegistry: UniversalParserRegistry,
        cleaner: Cleaner = .init(),
        classifier: DocumentClassifier = .init(),
        chunker: Chunker = .init(),
        entityExtractor: EntityExtractor? = nil,
        entityLinker: EntityLinker? = nil,
        entityQualityGate: EntityQualityGate? = nil,
        eventExtractor: EventExtractor? = nil,
        narrativeSlotExtractor: NarrativeSlotExtractor? = nil,
        relationshipExtractor: Tier1RelationshipExtractor? = nil,
        embedder: Embedder? = nil,
        files: FilesRepository,
        objects: KnowledgeObjectRepository,
        chunks: ChunksRepository,
        entities: EntitiesRepository? = nil,
        events: EventsRepository? = nil,
        relationships: RelationshipsRepository? = nil,
        vectors: VectorStore? = nil,
        derivationFailures: DerivationFailureRepository? = nil,
        syntheticQuestions: SyntheticQuestionsRepository? = nil,
        syntheticQuestionGenerator: (any SyntheticQuestionGenerator)? = nil,
        synthQueue: SyntheticQuestionQueue? = nil,
        qaPairs: QAPairsRepository? = nil,
        qaPairExtractor: (any QAPairExtractor)? = nil,
        bondConstructor: BondConstructor? = nil,
        emailParticipantRepository: EmailParticipantRepository? = nil,
        contextPrefixGenerator: (any ContextPrefixGenerator)? = nil,
        pipelineMetrics: PipelineMetrics? = nil,
        custody: CustodyRepository? = nil,
        evidenceStore: EvidenceStore? = nil,
        assertions: AssertionsRepository? = nil,
        ingestAttempts: IngestAttemptsRepository? = nil,
        sourceRelations: SourceRelationsRepository? = nil,
        genericFacts: GenericFactRepository? = nil,
        evidenceVault: EvidenceVault? = nil,
        priorityGate: QueryPriorityGate? = nil,
        claimProjection: ClaimProjectionBackfill? = nil,
        readiness: SourceReadinessRepository? = nil,
        typedFields: TypedFieldRepository? = nil,
        containerInspection: ContainerInspectionRepository? = nil,
        intakeCoordinator: UniversalSourceIntakeCoordinator,
        custodyModeOverride: SourceCustodyMode? = nil
    ) {
        self.custodyModeOverride = custodyModeOverride
        self.intakeCoordinator = intakeCoordinator
        self.containerCoordinator = ContainerProcessingCoordinator(repository: containerInspection)
        self.backupCoordinator = BackupExpansionCoordinator(repository: containerInspection)
        self.readiness = readiness
        self.typedFields = typedFields
        self.evidenceStore = evidenceStore
        self.assertions = assertions
        self.genericFacts = genericFacts
        self.evidenceVault = evidenceVault
        self.priorityGate = priorityGate
        self.claimProjection = claimProjection
        self.ingestAttempts = ingestAttempts
        self.sourceRelations = sourceRelations
        self.custody = custody
        self.universalExecutor = UniversalParserExecutor(registry: universalRegistry)
        self.cleaner = cleaner
        self.classifier = classifier
        self.chunker = chunker
        self.entityExtractor = entityExtractor
        self.entityLinker = entityLinker
        self.entityQualityGate = entityQualityGate
        self.eventExtractor = eventExtractor
        self.narrativeSlotExtractor = narrativeSlotExtractor
        self.relationshipExtractor = relationshipExtractor
        self.embedder = embedder
        self.files = files
        self.objects = objects
        self.chunks = chunks
        self.entities = entities
        self.events = events
        self.relationships = relationships
        self.vectors = vectors
        self.derivationFailures = derivationFailures
        self.syntheticQuestions = syntheticQuestions
        self.syntheticQuestionGenerator = syntheticQuestionGenerator
            ?? HeuristicSyntheticQuestionGenerator()
        self.synthQueue = synthQueue
        self.qaPairs = qaPairs
        self.qaPairExtractor = qaPairExtractor ?? EmailThreadQAPairExtractor()
        self.bondConstructor = bondConstructor
        self.emailParticipantRepository = emailParticipantRepository
        self.contextPrefixGenerator = contextPrefixGenerator
        self.pipelineMetrics = pipelineMetrics

        var continuation: AsyncStream<SubjectInvalidation>.Continuation!
        let stream = AsyncStream<SubjectInvalidation> { c in continuation = c }
        self.invalidations = stream
        self.invalidationContinuation = continuation
    }

    /// Unified path AI-28 (owner 2026-11-22) — not tested yet. An on-demand deep-study trigger
    /// that drops subject invalidations into the SAME stream IncrementalUpdater consumes.
    public nonisolated func makeTier3Escalator() -> Tier3Escalator {
        Tier3Escalator(continuation: invalidationContinuation, cooldownSeconds: 60)
    }

    // PERF.1 — background embedding backfill. Started lazily on first ingest
    // (avoids actor-init self-capture), cancelled on shutdown.
    private var embeddingDrainStarted = false
    private var embeddingDrainTask: Task<Void, Never>?
    /// Pause/Stop hooks for the live ingest controls. `drainPaused` idles the
    /// background embedding loop between batches (Resume clears it).
    private var drainPaused = false
    /// F12 — set by the memory-pressure governor; idles the same drains as `drainPaused` but is
    /// kept separate so the user's Resume never overrides pressure (and relief never un-pauses
    /// a user's Pause).
    private var pressurePaused = false

    /// F01 — replace the ingest memory budget (tests lower it to force the streaming path).
    public func setMemoryBudget(_ budget: IngestMemoryBudget) { memoryBudget = budget }

    /// PERF-16 — the chunker this coordinator cuts with, so a shard worker's coordinator cuts the same way.
    public func chunkerConfiguration() -> Chunker { chunker }

    /// Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet: the embedder and the vector store's
    /// model identity, so a shard worker embeds its chunks with the SAME model before the merge.
    public func embeddingSetup() -> (embedder: (any Embedder)?, modelID: String?, modelVersion: String?) {
        (embedder, vectors?.embeddingModelID, vectors?.embeddingModelVersionTag)
    }

    /// Fix PERF-28 (owner 2026-11-23): the active store's vector size (a shard's store refuses vectors of another size).
    public func embeddingDimension() -> Int? { vectors?.embeddingDimension }

    public func shutdown() {
        embeddingDrainTask?.cancel()
        invalidationContinuation.finish()
    }

    /// Pause (true) / resume (false) the background embedding drain. Wired to the
    /// live-panel Pause/Resume controls via AppState.
    public func setDrainPaused(_ paused: Bool) { drainPaused = paused; if !paused { wakeEmbeddingDrain() } }   // Speed PERF-26 (owner 2026-11-23) — not tested yet: resume wakes it

    /// F12 — memory pressure pauses (true) / releases (false) the background drains.
    public func setPressurePaused(_ paused: Bool) { pressurePaused = paused; if !paused { wakeEmbeddingDrain() } }   // Speed PERF-26 (owner 2026-11-23) — not tested yet
    public func isPressurePaused() -> Bool { pressurePaused }

    /// Stop the embedding drain entirely (the Stop control). Cancels the task and
    /// clears the started flag so a later ingest restarts it from the pending set.
    public func stopEmbeddingDrain() {
        embeddingDrainTask?.cancel()
        embeddingDrainStarted = false
        drainPaused = false
    }

    /// PERF.1 — start the resumable background embedding drain WITHOUT needing a
    /// new ingest. Called once at boot so chunks left unembedded by a PRIOR
    /// session (the app was quit before the drain finished) are completed on the
    /// next launch. Without this, the drain only ever started from `ingest()`,
    /// so a launch with no new files left the pending set stranded forever.
    public func startBackgroundEmbeddingDrain() {
        ensureEmbeddingDrain()
    }

    /// Kick the resumable background embedding drain once. Idempotent.
    private func ensureEmbeddingDrain() {
        wakeEmbeddingDrain()   // Speed PERF-26 (owner 2026-11-23) — not tested yet: new chunks wake an idle drain at once
        guard !embeddingDrainStarted else { return }
        embeddingDrainStarted = true
        // P9.1 — run at background QoS so active interactive queries get CPU
        // priority over the embedding backfill (plus the per-batch yield below).
        embeddingDrainTask = Task(priority: .background) { [weak self] in await self?.embeddingDrainLoop() }
    }

    /// PERF.1 — continuously embed chunks that still lack a vector, in batches,
    /// at low priority. Resumable by construction (the pending set is queried
    /// each pass), so it survives restarts and never loses vectors. Yields
    /// between batches so active user queries take priority.
    private func embeddingDrainLoop() async {
        guard let embedder, let vectors else { return }   // no embedder → nothing to do
        // Chunks the embedder returned EMPTY for this session (e.g. binary /
        // mojibake / non-text content that NLEmbedding's word model has no
        // vocabulary for, or zero-length chunks). They can never be vectorized
        // by the current embedder, so re-embedding them every pass just
        // hot-loops forever. Skip them for the rest of the session; a fresh
        // launch (or a better embedder) retries from scratch — nothing is lost,
        // and these chunks stay fully searchable via FTS + structure.
        var unembeddable = Set<Chunk.ID>()
        let modelID = vectors.embeddingModelID   // v54 — embed the ACTIVE model's gap
        let wake = embeddingWake
        while !Task.isCancelled {
            // Fix PERF-28 (owner 2026-11-23): chunks whose vectors came from the fallback (stored under the fallback's own
            // label) are deferred until the primary embedder is back, then embedded again with it.
            refreshDeferredForPrimary()
            transientInPass = false
            let skip = unembeddable.union(deferredForPrimary)
            // F10 — one fair keyset pass over EVERY missing chunk: a page the embedder can't
            // vectorize is stepped past, so it can no longer starve older, embeddable chunks.
            // Speed PERF-26 (owner 2026-11-23) — not tested yet. Several batches at once (the embed stage's live width),
            // an adaptive page size, and no fixed sleeps: a pause and an idle drain WAIT for a wake-up (new chunks, a
            // resume, full power back) with a long fallback timeout, instead of polling every second / ten seconds.
            let chunksRepo = self.chunks
            // Speed PERF-36 torrent (owner 2026-11-23) — not tested yet: the open case's / current question's chunks first.
            let priorityObjects = PriorityPieces.current.objects
            if !priorityObjects.isEmpty, !drainIsHeld() {
                while !Task.isCancelled, !drainIsHeld() {
                    let batch: [Chunk]
                    do { batch = try await chunksRepo.findChunksMissingVector(inObjects: priorityObjects, limit: 64, modelID: modelID, excluding: unembeddable.union(deferredForPrimary)) }
                    catch {
                        KalsmritikoshLog.ingestion.error("Priority embedding page unreadable (the general pass follows): \(String(describing: error), privacy: .public)")
                        break
                    }
                    guard !batch.isEmpty else { break }
                    await priorityGate?.awaitClearance()
                    let r = await embedAndStore(batch, embedder: embedder, vectors: vectors)
                    await pipelineMetrics?.bump(.embedded, by: r.stored)
                    unembeddable.formUnion(r.unembeddable)
                    if r.stored == 0 {
                        // Fix PERF-28: a transient embedder failure or a deferred (fallback) batch is retried later, not
                        // marked unembeddable for the session.
                        if !transientInPass { unembeddable.formUnion(batch.map(\.id).filter { !deferredForPrimary.contains($0) }) }
                        break
                    }
                }
            }
            let pass = await EmbeddingDrain.concurrentPass(
                fetch: { before, limit in
                    try await chunksRepo.findChunksMissingVectorPage(limit: limit, modelID: modelID, beforeRowID: before)
                },
                skip: skip,
                betweenPages: { [weak self] in
                    guard let self else { return false }
                    // Fix PERF-28: the embedder is failing transiently — end this pass (it is retried after a wait).
                    if await self.transientInPass { return false }
                    // Live Pause — idle between batches until resumed (or cancelled).
                    // ENGINE POWER — Lightning mode idles the drain the same way; the
                    // pending set is durable, so flipping back to Full power resumes
                    // embedding exactly where it left off (nothing is lost).
                    while await self.drainIsHeld() && !Task.isCancelled {
                        await wake.wait(timeout: .seconds(5))
                    }
                    if Task.isCancelled { return false }
                    // ING-006 — yield to any in-flight interactive query before the next batch.
                    await self.priorityGate?.awaitClearance()
                    return !Task.isCancelled
                },
                embed: { [weak self] batch in
                    guard let self else { return (0, []) }
                    let embStart = Date()
                    let result = await self.embedAndStore(batch, embedder: embedder, vectors: vectors)
                    await self.pipelineMetrics?.record(.embedded, seconds: Date().timeIntervalSince(embStart))
                    await self.pipelineMetrics?.bump(.embedded, by: result.stored)
                    return result
                })
            // Chunks the embedder returned EMPTY for are not retried this session.
            unembeddable.formUnion(pass.newlyFailed)
            if Task.isCancelled { break }
            // Nothing stored in a whole pass: fully drained, or everything still missing is
            // known-unembeddable. Wait for new chunks (an ingest signals) — at most a minute, for
            // rows written by paths that do not signal.
            if pass.embedded == 0 { await wake.wait(timeout: .seconds(60)) }
            else if transientInPass { await wake.wait(timeout: .seconds(15)) }
        }
    }

    /// Fix PERF-28 (owner 2026-11-23): chunks embedded by the fallback while the primary was unavailable (kept under the
    /// fallback's label). Not re-sent until the primary recovers (EmbeddingHealth.recoveryEpoch), then they are re-embedded.
    private var deferredForPrimary = Set<Chunk.ID>()
    private var deferredEpoch = EmbeddingHealth.recoveryEpoch
    /// A batch in the current pass got nothing back because the primary failed after its retries.
    private var transientInPass = false
    private func refreshDeferredForPrimary() {
        let epoch = EmbeddingHealth.recoveryEpoch
        if epoch != deferredEpoch { deferredEpoch = epoch; deferredForPrimary.removeAll() }
    }

    /// Speed PERF-26 (owner 2026-11-23) — not tested yet. Wakes the idle embedding drain (new chunks, resume).
    private let embeddingWake = DrainWake()
    public func wakeEmbeddingDrain() { let w = embeddingWake; Task { await w.signal() } }
    func drainIsHeld() -> Bool { drainPaused || pressurePaused || !FeatureFlags.fullPowerModeValue() }

    /// Embed one batch and persist every non-empty vector. Returns how many were stored and which
    /// chunks the embedder could not vectorize (empty vector — never persisted as a zero vector).
    private func embedAndStore(_ batch: [Chunk], embedder: any Embedder,
                               vectors: VectorStore) async -> (stored: Int, unembeddable: [Chunk.ID]) {
        let texts: [String] = batch.map { c in
            if let p = c.contextPrefix, !p.isEmpty { return "\(p)\n---\n\(c.text)" }
            return c.text
        }
        // Fix PERF-28 (owner 2026-11-23): every vector carries the embedder that made it, and is stored under that label.
        let labelled = await embedder.embedAllLabelled(texts, batchSize: 64)
        if labelled.transientFailure { transientInPass = true }
        var failed: [Chunk.ID] = []
        // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet: the batch's vectors are written in ONE
        // transaction; only if that fails is each vector written (and its failure recorded) on its own.
        var items: [LabelledVector] = []
        for (i, c) in batch.enumerated() where i < labelled.vectors.count {
            if labelled.vectors[i].isEmpty {
                // Nothing produced. After a transient failure that is "retry later", not "unembeddable".
                if !labelled.transientFailure { failed.append(c.id) }
            } else {
                items.append(LabelledVector(chunkID: c.id, embedding: labelled.vectors[i],
                                            producer: i < labelled.producers.count ? labelled.producers[i] : nil))
            }
        }
        do {
            let written = try await vectors.upsertBatchLabelled(items)
            noteLabelledWrite(written)
            return (written.active.count, failed + written.refused)
        } catch {
            KalsmritikoshLog.ingestion.error("Embedding batch write failed (\(items.count, privacy: .public) vector(s)); writing one at a time: \(String(describing: error), privacy: .public)")
        }
        var stored = 0
        for item in items {
            // P1.2 — a failed upsert leaves the chunk simply ABSENT from
            // chunk_embeddings, which reads identically to not-yet-drained.
            // Coverage could never be honest about failed vs pending, so the
            // reason is recorded and `stored` is only incremented on an
            // actual write.
            do {
                let written = try await vectors.upsertBatchLabelled([item])
                noteLabelledWrite(written)
                stored += written.active.count
                failed += written.refused
            } catch {
                await derivationFailures?.record(
                    stage: "embeddings.upsert", error: error,
                    knowledgeObjectID: batch.first(where: { $0.id == item.chunkID })?.objectID)
                KalsmritikoshLog.ingestion.error("Embedding upsert failed for chunk \(item.chunkID.uuidString, privacy: .public): \(String(describing: error), privacy: .private)")
            }
        }
        return (stored, failed)
    }

    /// Fix PERF-28: vectors kept under another embedder's label (the fallback's) leave the primary's gap open: those chunks
    /// wait for the primary instead of being re-sent every pass.
    private func noteLabelledWrite(_ w: LabelledWrite) {
        guard !w.other.isEmpty else { return }
        deferredForPrimary.formUnion(w.other)
        KalsmritikoshLog.ingestion.notice("Embeddings degraded: \(w.other.count, privacy: .public) vector(s) kept under the fallback's own label; those passages are embedded again with the main embedder when it is back")
    }

    /// PERF.1 — synchronously embed all currently-pending chunks (no sleeps,
    /// stops when nothing progresses). Eval + smoke harnesses call this right
    /// after ingesting a fixture so vector search is ready before they measure;
    /// production relies on the background drain instead. Safe to call anytime.
    public func drainEmbeddingsNow() async {
        guard let embedder, let vectors else { return }
        let modelID = vectors.embeddingModelID   // v54 — embed the ACTIVE model's gap
        // F10 — full keyset passes: a front page the embedder can't vectorize no longer ends the
        // drain before older, embeddable chunks are reached. Stops when a whole pass stores
        // nothing (drained, or only unembeddable / unwritable chunks remain). `stored` reflects
        // real writes only (P1.2), so a persistent write failure cannot spin the loop.
        var unembeddable = Set<Chunk.ID>()
        var transientRetries = 0
        while !Task.isCancelled {
            refreshDeferredForPrimary()
            transientInPass = false
            let pass = await EmbeddingDrain.pass(
                fetch: { before in
                    try await self.chunks.findChunksMissingVectorPage(limit: 256, modelID: modelID, beforeRowID: before)
                },
                skip: unembeddable.union(deferredForPrimary),
                betweenPages: { !Task.isCancelled },
                embed: { batch in await self.embedAndStore(batch, embedder: embedder, vectors: vectors) })
            unembeddable.formUnion(pass.newlyFailed)
            if pass.embedded == 0 {
                // Fix PERF-28: the embedder failed transiently — wait and try again (a few times), never fall back silently.
                guard transientInPass, transientRetries < 3 else { break }
                transientRetries += 1
                KalsmritikoshLog.ingestion.notice("Embedding drain: the embedder failed transiently; retry \(transientRetries, privacy: .public)/3 in 5 s")
                do { try await Task.sleep(for: .seconds(5)) } catch {
                    KalsmritikoshLog.ingestion.debug("Embedding drain retry wait cancelled")
                    break
                }
            }
        }
    }

    /// USF-M3 — `intent` chooses how much the initial pass does. `.fullAvailable` (default) preserves the
    /// prior behaviour; `.initialFast` runs only custody + searchable text (structure/analytical become
    /// on-demand upgrades). Members inherit their container's intent.
    public func ingest(fileAt url: URL, intent: SourceProcessingIntent = .fullAvailable) async throws -> Result {
        try await runIngest(fileAt: url, parentVersion: nil, intent: intent)
    }

    // MARK: - USF-M3 progressive on-demand upgrade

    /// Wire the on-demand progressive-upgrade machinery (production + progressive tests). Rigs that do
    /// not call this keep the prior behaviour (no completion snapshot, no upgrade scheduling).
    /// `reconcileHook` is a fault-injection seam for tests (runs between reconciliation's measurement and
    /// its stamp); production passes nil.
    public func configureUpgrades(database: Database, jobs: SourceUpgradeJobRepository, priorityGate: QueryPriorityGate? = nil,
                                  reconcileHook: (@Sendable (UUID) async -> Void)? = nil) {
        self.upgradeDatabase = database
        self.upgradeJobs = jobs
        self.boilerplateRegistry = BoilerplateRegistry(database: database)
        let resolver = SourceVersionByteResolver(database: database, vault: evidenceVault)
        self.byteResolver = resolver
        let r = readiness ?? SourceReadinessRepository(database: database)
        let containerRepo = ContainerInspectionRepository(database: database)
        // The dimension-advancing kinds reopen exact bytes and re-parse through the ONE registry.
        let handler: SourceUpgradeExecutor.Handler = { [weak self] svid in try await self?.upgradeStructure(sourceVersionID: svid) }
        // F25 — indexing is its OWN handler: it rebuilds retrieval chunks + FTS from committed blocks.
        // Routing it to the structural handler re-persisted structure, wrote no chunks, and the
        // (stale) readiness row let the job report success with the index still missing.
        let indexing: SourceUpgradeExecutor.Handler = { [weak self] svid in try await self?.upgradeIndexing(sourceVersionID: svid) }
        let executor = SourceUpgradeExecutor(handlers: [.structuralExtraction: handler, .ocr: handler, .indexing: indexing])
        let upg = SourceUpgradeCoordinator(database: database, jobs: jobs, readiness: r,
                                           container: containerRepo, executor: executor, priorityGate: priorityGate,
                                           afterMeasuring: reconcileHook)
        self.sourceUpgrade = upg
        // F16 — reprocessing RUNS the current structural parser (through the ONE registry) over the
        // re-verified bytes before it may re-stamp anything.
        self.reprocessing = SourceReprocessingCoordinator(
            database: database, readiness: r, byteResolver: resolver,
            reparse: { [weak self] svid, snapshot, identity in
                try await self?.reparseStructure(sourceVersionID: svid, snapshotURL: snapshot, identityURL: identity)
            },
            reindex: { [weak self] svid in try await self?.upgradeIndexing(sourceVersionID: svid) },
            afterActivation: { [weak self] svid in await self?.notifyDerivationActivated(svid) })
        self.completionService = IngestionCompletionService(database: database, readiness: r, container: containerRepo,
                                                            upgradeKinds: { sv in await jobs.kindsByState(sourceVersionID: sv) })
    }

    /// USF-010 — reprocess an exact source version to the CURRENT structural parser version: invalidate
    /// only the parser-dependent dimensions produced by an older version and re-run the exact-byte
    /// structural upgrade. Custody + search readiness + unrelated accepted work are preserved; an
    /// up-to-date version is a no-op.
    @discardableResult
    /// `force` (D2 / D8, 2026-12-21): a person asked to read the source again (another reading language, a retry) — it is
    /// re-parsed even when its parser version is current, and the new reading replaces the old only when it differs.
    public func reprocess(sourceVersionID: UUID, execution: SourceUpgradeExecutionMode = .foreground, force: Bool = false) async throws -> SourceReprocessingCoordinator.Outcome {
        guard let reprocessing, let db = upgradeDatabase else { return .upToDate }
        guard let typeRaw = try await db.query("SELECT detected_type FROM source_versions WHERE id = ? LIMIT 1;", [.uuid(sourceVersionID)]).first?.string(0) else {
            throw SourceUpgradeError.sourceVersionMissing(sourceVersionID)
        }
        let type = SourceType(rawValue: typeRaw) ?? .unknown
        let parserVersion = universalExecutor.registry.plugin(for: type)?.pluginVersion ?? "1"
        _ = execution   // reprocessing runs synchronously: bytes verified, re-parsed, activated if changed, re-stamped
        return try await reprocessing.reprocess(sourceVersionID: sourceVersionID, currentParserVersion: parserVersion, at: Date(), force: force)
    }

    /// Unified path SRC-11 / IN-24 (owner 2026-11-22, round 2) — not tested yet. Source versions whose structure was made by
    /// an OLDER version of their type's structural parser (only types whose parser was bumped past "1", so types never
    /// changed are never re-read), at most `limit`, skipping `skip`. Idle maintenance reprocesses them, so a reader
    /// improvement (Shimcache in registry hives, Win10 Prefetch, EVTX templates, RAR/7z members, legacy Office) reaches
    /// files imported before it without a re-import.
    public func versionsWithOlderParser(limit: Int, skip: Set<UUID>) async throws -> [UUID] {
        guard let db = upgradeDatabase, limit > 0 else { return [] }
        var out: [UUID] = []
        for row in try await db.query("SELECT DISTINCT detected_type FROM source_versions;", []) {
            guard let raw = row.string(0), let type = SourceType(rawValue: raw),
                  let version = universalExecutor.registry.plugin(for: type)?.pluginVersion, version != "1" else { continue }
            let ids = try await db.query("""
                SELECT sv.id FROM source_versions sv JOIN source_readiness_dimensions d
                  ON d.source_version_id = sv.id AND d.dimension = 'structuralExtraction' AND d.state IN ('ready','partial')
                WHERE sv.detected_type = ? AND d.producer_version <> ? LIMIT ?;
                """, [.text(raw), .text(version), .integer(Int64(limit + skip.count))]).compactMap { $0.uuid(0) }
            out += ids.filter { !skip.contains($0) }
            if out.count >= limit { break }
        }
        return Array(out.prefix(limit))
    }

    /// IN-08 — called after a reprocess activates a new derivation of a source version (AppState wires the
    /// case-evidence re-verification here; Ingestion does not know about cases).
    private var derivationActivatedHook: (@Sendable (UUID) async -> Void)? = nil
    public func setDerivationActivatedHook(_ hook: (@Sendable (UUID) async -> Void)?) { derivationActivatedHook = hook }
    func notifyDerivationActivated(_ sourceVersionID: UUID) async { await derivationActivatedHook?(sourceVersionID) }

    /// SRC-06 / IN-09 — ingest a file DERIVED from an exact source version (a copy opened with the
    /// investigator's password, a converted image) as its own source, linked to the original by the
    /// `derivedConversion` version relation. The bytes at `byteURL` (a temporary file) are always kept in
    /// managed custody, so they survive the temp file's removal; the durable identity is a stable
    /// `kalsmritikosh-derived://<original>/<method>/<name>` origin, so repeating the same conversion of the
    /// same original finds the same source instead of making a copy. The original is never touched.
    public func ingestDerivative(of original: UUID, bytesAt byteURL: URL, filename: String, methodKey: String) async throws -> Result {
        let name = SafeFilename.sanitize(filename, fallback: "derived")
        let key = SafeFilename.sanitize(methodKey, fallback: "conversion")
        let encoded = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "derived"
        let origin = URL(string: "kalsmritikosh-derived://\(original.uuidString)/\(key)/\(encoded)")
            ?? URL(fileURLWithPath: "/derived/\(original.uuidString)/\(key)/\(name)")
        return try await runIngest(fileAt: origin, parentVersion: SourceParentReference(parentSourceVersionID: original, relation: .derivedConversion),
                                   memberByteURL: byteURL)
    }

    /// Plan + (foreground) execute the minimal work to reach `goal` for an EXACT source version.
    @discardableResult
    public func ensureUpgrade(sourceVersionID: UUID, goal: SourceUpgradeGoal, priority: SourceUpgradePriority = .userRequested,
                              execution: SourceUpgradeExecutionMode = .background) async throws -> [SourceUpgradeKind] {
        guard let sourceUpgrade else { return [] }
        return try await sourceUpgrade.ensure(sourceVersionID: sourceVersionID, goal: goal, priority: priority,
                                              execution: execution, origin: .userRequested, at: Date()).map(\.kind)
    }

    /// Drain up to `max` eligible background upgrade jobs (yields to interactive queries).
    @discardableResult
    public func drainUpgrades(max: Int = .max) async -> Int {
        guard let sourceUpgrade else { return 0 }
        return await sourceUpgrade.drain(max: max, at: Date())
    }

    private var upgradeDrainTask: Task<Void, Never>?

    /// F20 — the SUPERVISED background upgrade worker. Scheduled upgrades (`.background` ensure,
    /// auto-scheduled evidence work after a fast initial pass) had no production caller of
    /// `drainUpgrades`, so they only ran when a foreground question forced them. This loop claims
    /// eligible jobs in small batches with a fresh clock each time, yields to interactive queries
    /// (via the coordinator's priority gate), idles while paused / not in full-power mode
    /// (`shouldRun`), and sleeps `idleSeconds` when nothing is eligible. Idempotent; the app starts
    /// it once at boot.
    public func startUpgradeDrain(idleSeconds: TimeInterval = 30,
                                  shouldRun: @escaping @Sendable () -> Bool = { FeatureFlags.fullPowerModeValue() }) {
        guard upgradeDrainTask == nil, sourceUpgrade != nil else { return }
        upgradeDrainTask = Task(priority: .background) { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let paused = await self.drainPaused, underPressure = await self.pressurePaused
                if paused || underPressure || !shouldRun() {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    continue
                }
                let ran = await self.drainUpgrades(max: 4)
                // F04 — idle: schedule the next bounded run of any source with deferred units.
                if ran == 0, await self.scheduleStreamContinuations().isEmpty {
                    try? await Task.sleep(nanoseconds: UInt64(max(0.05, idleSeconds) * 1_000_000_000))
                }
            }
        }
    }

    /// An actionable failure reason for a record outcome and the readiness detail: a database error
    /// states SQLite's message (the cause), not the statement text that precedes it.
    nonisolated static func failureReason(_ error: Error) -> String {
        switch error {
        case DatabaseError.stepFailed(_, let message), DatabaseError.prepareFailed(_, let message):
            return "database: \(message)"
        default:
            return String(describing: error)
        }
    }

    // MARK: - F04/F15 — per-source execution lease

    /// Events a test can observe to build deterministic barriers (nil in production).
    public enum SourceWorkEvent: Sendable {
        /// Work on a source asked for its execution lease (before waiting for it).
        case leaseRequested(UUID)
        /// A resumable record of the source committed.
        case recordCommitted(UUID, position: Int)
    }
    private var sourceWorkHook: (@Sendable (SourceWorkEvent) async -> Void)? = nil
    public func setSourceWorkHook(_ hook: (@Sendable (SourceWorkEvent) async -> Void)?) { sourceWorkHook = hook }

    /// Leases held by the CURRENT task (so nested work on the same source — a structural upgrade that
    /// resumes the walk — re-enters instead of deadlocking on itself).
    @TaskLocal static var heldSourceLeases: Set<UUID> = []
    private var leasedSources: Set<UUID> = []
    private var leaseWaiters: [UUID: [CheckedContinuation<Void, Never>]] = [:]

    /// Run `body` holding the source version's execution lease. Every path that walks or rewrites a
    /// version's evidence — the resumable ingest, an explicit resume, the automatic continuation job, a
    /// foreground structural or indexing upgrade — takes it, so two of them never run on one source at
    /// once (the actor alone does not prevent that: they interleave at every await). Waiters are served
    /// in arrival order. Process-local: the ledger has one writer process.
    func withSourceLease<T>(_ svid: UUID, _ body: () async throws -> T) async rethrows -> T {
        if Self.heldSourceLeases.contains(svid) { return try await body() }
        await sourceWorkHook?(.leaseRequested(svid))
        while leasedSources.contains(svid) {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in leaseWaiters[svid, default: []].append(c) }
        }
        leasedSources.insert(svid)
        defer {
            leasedSources.remove(svid)
            if var waiting = leaseWaiters[svid], !waiting.isEmpty {
                let next = waiting.removeFirst()
                leaseWaiters[svid] = waiting.isEmpty ? nil : waiting
                next.resume()
            }
        }
        return try await Self.$heldSourceLeases.withValue(Self.heldSourceLeases.union([svid])) { try await body() }
    }

    /// F04 — the producer identity of continuation jobs (dedup is per version + kind + producer, so a
    /// continuation never collides with a user-requested evidence upgrade of the same version).
    nonisolated static let continuationProducer = "stream-continuation"

    /// F04 — durable AUTOMATIC continuation of resumable sources. The scheduler's state is durable:
    /// `stream_cursors` (what is deferred) and the persisted job queue (what is scheduled). For each
    /// version with deferred units this enqueues ONE background structural-extraction job, which the
    /// supervised drain runs as one bounded resume (`upgradeStructure` → `resumeStreamedIngest`). A
    /// version is skipped when:
    ///   • a record is failed or interrupted — a failure needs an explicit retry, not a hot loop;
    ///   • a continuation job — or ANY pending/running structural, OCR or indexing job (e.g. a user's
    ///     evidence upgrade) — is already scheduled for the version; and execution itself is serialized
    ///     per source by `withSourceLease`, so even two claimed jobs never overlap on one source;
    ///   • its last continuation job failed or was blocked and the cursor has not advanced since
    ///     (no progress → no retry until something changes).
    /// Least-recently-advanced versions go first, and each run re-joins the back of the queue, so
    /// several deferred sources share the drain in turn. Returns the versions scheduled.
    @discardableResult
    public func scheduleStreamContinuations(limit: Int = 8, at now: Date = Date()) async -> [UUID] {
        guard let db = upgradeDatabase, let jobs = upgradeJobs else { return [] }
        let producer = Self.continuationProducer
        let candidates = (try? await db.query("""
            SELECT t.svid FROM (
                SELECT source_version_id AS svid, MAX(updated_at) AS moved,
                       SUM(COALESCE(discovered, processed)) AS discovered, SUM(processed) AS processed
                  FROM stream_cursors GROUP BY source_version_id) t
             WHERE t.discovered > t.processed
               AND NOT EXISTS (SELECT 1 FROM stream_record_outcomes o
                                WHERE o.source_version_id = t.svid AND o.state IN ('failed', 'attempting'))
               AND NOT EXISTS (SELECT 1 FROM enrichment_jobs j
                                WHERE j.source_version_id = t.svid AND j.state IN ('pending', 'running')
                                  AND (j.producer_id = ? OR j.kind IN ('structuralExtraction', 'indexing', 'ocr')))
               AND NOT EXISTS (SELECT 1 FROM enrichment_jobs j
                                WHERE j.source_version_id = t.svid AND j.producer_id = ? AND j.state IN ('failed', 'blocked')
                                  AND j.updated_at >= t.moved)
             ORDER BY t.moved ASC LIMIT ?;
            """, [.text(producer), .text(producer), .integer(Int64(max(1, limit)))]).compactMap { $0.uuid(0) }) ?? []
        var scheduled: [UUID] = []
        for svid in candidates {
            do {
                _ = try await jobs.enqueue(sourceVersionID: svid, kind: .structuralExtraction, goal: .evidenceReady,
                                           priority: .background, origin: .backgroundPolicy, producerID: producer, at: now)
                scheduled.append(svid)
            } catch {
                KalsmritikoshLog.ingestion.error("Stream continuation not scheduled for \(svid.uuidString, privacy: .public): \(String(describing: error), privacy: .public)")
            }
        }
        return scheduled
    }

    public func stopUpgradeDrain() {
        upgradeDrainTask?.cancel()
        upgradeDrainTask = nil
    }

    /// The canonical completion snapshot for an EXACT source version, if the completion service is wired.
    public func completion(sourceVersionID: UUID) async throws -> IngestionCompletionSnapshot? {
        try await completionService?.snapshot(sourceVersionID: sourceVersionID, at: Date())
    }

    /// USF-M3 — the structural/evidence upgrade handler: reopen EXACT bytes → parse (evidenceStructure)
    /// through the ONE registry → persist the structural document → advance readiness from the COMMITTED
    /// receipt. Idempotent: a rerun re-persists the same structure and the readiness stays ready.
    func upgradeStructure(sourceVersionID svid: UUID) async throws {
        try await withSourceLease(svid) { try await upgradeStructureLeased(sourceVersionID: svid) }
    }

    private func upgradeStructureLeased(sourceVersionID svid: UUID) async throws {
        guard let byteResolver, let evidenceStore, let readiness, let db = upgradeDatabase else { return }
        // F04 — a version walked resumably CONTINUES from its durable cursor (the scheduled structure
        // upgrade is its continuation); a whole-file re-parse would cite rows the walk never committed.
        if try await !StreamCursorRepository(database: db).states(sourceVersionID: svid).isEmpty {
            try await resumeStreamedIngest(sourceVersionID: svid)
            return
        }
        guard let row = try await db.query(
            "SELECT logical_source_id, content_hash, detected_type, size_bytes FROM source_versions WHERE id = ? LIMIT 1;", [.uuid(svid)]).first,
            let logical = row.uuid(0), let hash = row.string(1) else { throw SourceUpgradeError.sourceVersionMissing(svid) }
        let type = SourceType(rawValue: row.string(2) ?? "") ?? .unknown
        let size = row.int(3) ?? 0
        let resolved = try await byteResolver.resolve(sourceVersionID: svid, at: Date())
        defer { SecureStaging.remove(resolved.cleanupDirectory) }   // ALCOA ALC-15
        let started = Date()
        let request = UniversalParserRequest(
            originalURL: resolved.identityURL, processingSnapshotURL: resolved.snapshotURL, logicalSourceID: logical,
            sourceVersionID: svid, sourceType: type, contentHash: hash, sizeBytes: size, intent: .evidenceStructure)
        let result = try await universalExecutor.execute(request)
        guard let doc = result.parsedDocument else { return }   // loader-only type: no structure to add
        let structural = StructuralParse(doc: doc, parserName: result.pluginID, parserVersion: result.pluginVersion, sizeBytes: size, startedAt: started)
        guard let receipt = await persistStructuralDoc(structural, url: resolved.identityURL, store: evidenceStore) else {
            // §33 — a rerun over already-committed structure is idempotent: if structure is already
            // ready, this is a no-op success (no duplicated blocks); otherwise the persist genuinely failed.
            if let snap = try? await readiness.snapshot(sourceVersionID: svid),
               snap.dimension(.structuralExtraction)?.state == .ready { return }
            // F15 — structure was committed once (attach-once) but blocks behind it were LOST: restore
            // the missing ordinals from this deterministic re-parse, then measure readiness live.
            try await repairStructure(doc, sourceVersionID: svid, store: evidenceStore, readiness: readiness,
                                      db: db, producerVersion: result.pluginVersion)
            return
        }
        var updates: [SourceReadinessDimensionUpdate] = [
            SourceReadinessDimensionUpdate(dimension: .metadataExtraction, state: .ready, action: .satisfy,
                                           basis: SourceReadinessBasis(kind: .sourceDocument, identifier: receipt.sourceDocumentID.uuidString))]
        let runBasis = SourceReadinessBasis(kind: .parserRun, identifier: receipt.parserRunID.uuidString)
        if receipt.substantiveBlockCount > 0 {
            let ready = receipt.isStructurallyComplete
            updates.append(SourceReadinessDimensionUpdate(dimension: .structuralExtraction, state: ready ? .ready : .partial,
                action: ready ? .satisfy : .partiallySatisfy, completedUnits: receipt.locatedSubstantiveBlockCount,
                totalUnits: receipt.substantiveBlockCount, basis: runBasis))
        }
        // Evidence reading W2 (owner 2026-12-18): `.ocr` ready = EXTRACTION done only. Whether a person checked the text
        // (review) and whether it is case text (publication) are kept apart, per case, in the v237 transcription tables;
        // case readers take OCR pages only through ApprovedTextResolver.
        if receipt.ocrBlockCount > 0 {
            updates.append(SourceReadinessDimensionUpdate(dimension: .ocr, state: .ready, action: .satisfy,
                applicability: .conditional, completedUnits: receipt.ocrBlockCount, totalUnits: receipt.ocrBlockCount, basis: runBasis))
        }
        if let t = Self.transcriptionReadinessUpdate(receipt, basis: runBasis) { updates.append(t) }
        // USF-010 — stamp the EXACT parser version as the producer version so a later parser upgrade can
        // detect this structure as stale (producer version < current) and reprocess only what changed.
        await advanceReadiness(svid, updates, producerID: "usf-m3.structural", producerVersion: result.pluginVersion)
    }

    /// F15 — restore lost blocks into the version's existing document and advance structure / OCR
    /// readiness from the LIVE committed blocks (never from the re-parse). Restored blocks are linked
    /// to the version's owning object when exactly one object owns its blocks; with several owners the
    /// owner of a restored block is not knowable from the ledger, so they stay unlinked and it is logged.
    private func repairStructure(_ doc: ParsedDocument, sourceVersionID svid: UUID, store: EvidenceStore,
                                 readiness: SourceReadinessRepository, db: Database, producerVersion: String) async throws {
        let restored = try await store.restoreMissingBlocks(from: doc)
        if !restored.isEmpty {
            let owners = try await db.query("""
                SELECT DISTINCT ebo.knowledge_object_id FROM evidence_block_objects ebo
                JOIN evidence_blocks b ON b.id = ebo.evidence_block_id WHERE b.source_version_id = ? AND b.superseded_by_run IS NULL;
                """, [.uuid(svid)]).compactMap { $0.uuid(0) }
            if owners.count == 1 {
                try await store.linkBlocks(restored.map(\.id), toObject: owners[0], at: Date())
            } else {
                KalsmritikoshLog.ingestion.notice("Structure repair: \(restored.count, privacy: .public) restored block(s) left unlinked — \(owners.count, privacy: .public) owners for version")
            }
        }
        let live = try await store.liveStructuralCounts(forVersion: svid)
        guard live.substantive > 0 else {
            throw SourceUpgradeError.postconditionNotSatisfied(kind: .structuralExtraction, sourceVersionID: svid)
        }
        // The basis is the committed document the blocks live in (never the discarded re-parse).
        guard let documentID = try await db.query("SELECT document_id FROM source_versions WHERE id = ?;",
                                                  [.uuid(svid)]).first?.uuid(0) else {
            throw SourceUpgradeError.postconditionNotSatisfied(kind: .structuralExtraction, sourceVersionID: svid)
        }
        let basis = SourceReadinessBasis(kind: .sourceDocument, identifier: documentID.uuidString)
        let ready = doc.extractionStatus == .complete && live.located == live.substantive
        var updates = [SourceReadinessDimensionUpdate(
            dimension: .structuralExtraction, state: ready ? .ready : .partial, action: ready ? .satisfy : .partiallySatisfy,
            completedUnits: live.located, totalUnits: live.substantive, basis: basis,
            detail: restored.isEmpty ? nil : "restored \(restored.count) lost block(s)")]
        if live.ocr > 0 {
            updates.append(SourceReadinessDimensionUpdate(dimension: .ocr, state: .ready, action: .satisfy, applicability: .conditional,
                                                          completedUnits: live.ocr, totalUnits: live.ocr, basis: basis))
        }
        await advanceReadiness(svid, updates, producerID: "usf-m3.structural", producerVersion: producerVersion)
    }

    /// F16 — parse an exact version's re-verified bytes with the CURRENT structural parser (no
    /// persistence). The reprocessor compares the result with the committed structure.
    func reparseStructure(sourceVersionID svid: UUID, snapshotURL: URL, identityURL: URL) async throws -> ParsedDocument? {
        guard let db = upgradeDatabase else { return nil }
        guard let row = try await db.query(
            "SELECT logical_source_id, content_hash, detected_type, size_bytes FROM source_versions WHERE id = ? LIMIT 1;", [.uuid(svid)]).first,
            let logical = row.uuid(0), let hash = row.string(1) else { throw SourceUpgradeError.sourceVersionMissing(svid) }
        let type = SourceType(rawValue: row.string(2) ?? "") ?? .unknown
        let size = row.int(3) ?? 0
        let request = UniversalParserRequest(
            originalURL: identityURL, processingSnapshotURL: snapshotURL, logicalSourceID: logical,
            sourceVersionID: svid, sourceType: type, contentHash: hash, sizeBytes: size, intent: .evidenceStructure)
        // F16 — reprocessing obeys the SAME memory budget as ingest: a file above the streaming
        // threshold is re-parsed only through a bounded structural parser, never the whole-file path.
        if size > memoryBudget.streamAboveBytes {
            guard let adapter = universalExecutor.registry.plugin(for: type) as? ExistingParserPluginAdapter,
                  let doc = try await adapter.parseBoundedStructure(request) else {
                throw SourceUpgradeError.policyBlocked(
                    "resource limit: a \(size)-byte source can only be re-parsed by a bounded structural parser")
            }
            return doc
        }
        return try await universalExecutor.execute(request).parsedDocument
    }

    /// F25 — rebuild the retrieval index for an EXACT source version from its COMMITTED evidence blocks,
    /// then advance indexing readiness from the measured per-version FTS coverage. Generation-aware
    /// (F16): see `rebuildIndex`. No committed blocks → a missing dependency (structure must exist first).
    func upgradeIndexing(sourceVersionID svid: UUID) async throws {
        try await withSourceLease(svid) { try await upgradeIndexingLeased(sourceVersionID: svid) }
    }

    private func upgradeIndexingLeased(sourceVersionID svid: UUID) async throws {
        guard let readiness, let db = upgradeDatabase else { return }
        try await rebuildIndex(sourceVersionID: svid, objects: nil)
        ensureEmbeddingDrain()   // the rebuilt chunks deepen into vectors in the background
        let coverage = try await readiness.ftsCoverage(sourceVersionID: svid)
        guard coverage.eligible > 0 else {
            throw SourceUpgradeError.postconditionNotSatisfied(kind: .indexing, sourceVersionID: svid)
        }
        // F15/F25 — a rebuilt index is certified only when every active chunk matches its evidence. An
        // object whose chunks cannot be re-derived from committed blocks (content-only) and no longer
        // match is withheld with the reason, never stamped current.
        let check = try await ChunkDerivation.verify(db, sourceVersionID: svid)
        let fullyIndexed = coverage.indexed == coverage.eligible && check.uncertifiable == 0
        let mismatchDetail: String? = check.needsRebuildOrProof > 0
            ? "\(check.needsRebuildOrProof) index entr(ies) still do not match (or cannot be proven against) their evidence and cannot be re-derived from committed blocks"
            : (check.unverifiedChunks > 0 ? SourceUpgradeCoordinator.unverifiedDetail(check.unverifiedChunks) : nil)
        // F04/F15 — rebuilding the index of what IS committed never makes a streamed version's text
        // complete: failed/interrupted records or deferred units keep it partial.
        let incomplete = await resumableIncompleteDetail(svid)
        await advanceReadiness(svid, [
            incomplete.map { SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .partial, action: .partiallySatisfy, detail: $0) }
                ?? SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .ready, action: .satisfy,
                                                  completedUnits: coverage.eligible, totalUnits: coverage.eligible),
            SourceReadinessDimensionUpdate(dimension: .indexing, state: fullyIndexed ? .ready : .partial,
                                           action: fullyIndexed ? .satisfy : .partiallySatisfy,
                                           completedUnits: coverage.indexed, totalUnits: coverage.eligible,
                                           basis: SourceReadinessBasis(kind: .ftsIndex, identifier: svid.uuidString),
                                           detail: mismatchDetail)])
    }

    /// F16/F25 — switch each object's search chunks to the ACTIVE derivation. An object is rebuilt when
    /// it has no current chunks, when a current chunk cites a block of a superseded derivation, or when
    /// an active block is cited by none of its current chunks (content missing from a still-populated
    /// object). An object whose current chunks are already the active generation — or whose chunks
    /// come from loader text rather than blocks — is left untouched, so a rerun is a no-op.
    ///
    /// The switch is ONE savepoint per object: the object's current chunks are stamped superseded
    /// (rows kept — a historical claim may cite a chunk id; they leave FTS by trigger), their vectors
    /// are retired from every vector table (the new chunks are embedded by the drain), and the new
    /// chunks are inserted with their block lineage. `objects` limits the switch (nil = all owners).
    func rebuildIndex(sourceVersionID svid: UUID, objects only: Set<UUID>?) async throws {
        guard let evidenceStore, let db = upgradeDatabase else { return }
        let blocks = try await evidenceStore.blocks(forVersion: svid)
        guard !blocks.isEmpty else {
            throw SourceUpgradeError.missingDependency("no committed evidence blocks for source version \(svid)")
        }
        let owners = try await db.query("""
            SELECT ebo.evidence_block_id, ebo.knowledge_object_id FROM evidence_block_objects ebo
            JOIN evidence_blocks b ON b.id = ebo.evidence_block_id WHERE b.source_version_id = ? AND b.superseded_by_run IS NULL;
            """, [.uuid(svid)])
        var koOfBlock: [UUID: UUID] = [:]
        for r in owners { if let b = r.uuid(0), let k = r.uuid(1), koOfBlock[b] == nil { koOfBlock[b] = k } }
        var blocksByKO: [UUID: [EvidenceBlock]] = [:]
        for b in blocks { if let k = koOfBlock[b.id] { blocksByKO[k, default: []].append(b) } }
        guard !blocksByKO.isEmpty else {
            throw SourceUpgradeError.missingDependency("committed blocks of \(svid) are not linked to any knowledge object")
        }
        // Speed PERF-26 (owner 2026-11-23) — not tested yet: every object's document class in ONE query (was one per
        // object rebuilt).
        var classOf: [UUID: DocumentClass] = [:]
        for r in try await db.query("""
            SELECT DISTINCT ko.id, ko.document_class FROM knowledge_objects ko
              JOIN evidence_block_objects ebo ON ebo.knowledge_object_id = ko.id
              JOIN evidence_blocks b ON b.id = ebo.evidence_block_id
             WHERE b.source_version_id = ? AND b.superseded_by_run IS NULL;
            """, [.uuid(svid)]) {
            if let id = r.uuid(0), let c = r.string(1).flatMap(DocumentClass.init(rawValue:)) { classOf[id] = c }
        }
        for (ko, koBlocks) in blocksByKO.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            if let only, !only.contains(ko) { continue }
            try await proveUndigested(db, object: ko, sourceVersionID: svid, blocks: koBlocks)
            guard try await Self.indexNeedsRebuild(db, object: ko, sourceVersionID: svid) else { continue }
            let docClass = classOf[ko]
            let packed = chunker.chunkWithLineage(objectID: ko, blocks: koBlocks.sorted { $0.ordinal < $1.ordinal })
            let rebuilt = packed.chunks.map { c in
                let isBoilerplate = c.blockKind.flatMap(EvidenceBlockKind.init(rawValue:))?.isBoilerplate ?? false
                return c.withAdmitEmbedding(!isBoilerplate && ChunkAdmissionGate.evaluate(c.text).admitted)
                    .withSourceVersion(svid)
                    .withSalience(SalienceTable.salience(forBlockKind: c.blockKind, documentClass: docClass))
            }
            let inserts = ChunksRepository.insertStatements(rebuilt, lineage: packed.blockIDs, blocks: koBlocks)
            let marker = "index:\(UUID().uuidString)"
            try await db.withSavepoint("idx_switch_\(ko.uuidString.prefix(8))") { db in
                let binds: [SQLValue] = [.uuid(ko), .uuid(svid)]
                try db.exec("UPDATE chunks SET superseded_by_run = ? WHERE object_id = ? AND source_version_id = ? AND superseded_by_run IS NULL;",
                            [.text(marker)] + binds)
                for table in ["vectors", "chunk_embeddings", "ann_postings"] {
                    try db.exec("DELETE FROM \(table) WHERE chunk_id IN (SELECT id FROM chunks WHERE superseded_by_run = ?);", [.text(marker)])
                }
                for st in inserts { try db.exec(st.sql, st.binds) }
            }
        }
    }

    /// Whether an object's current chunks for a version are not (all of) the active derivation.
    private static func indexNeedsRebuild(_ db: Database, object ko: UUID, sourceVersionID svid: UUID) async throws -> Bool {
        let row = try await db.query("""
            SELECT
              (SELECT COUNT(*) FROM chunks WHERE object_id = ?1 AND source_version_id = ?2 AND superseded_by_run IS NULL),
              (SELECT COUNT(*) FROM chunks c JOIN chunk_blocks cb ON cb.chunk_id = c.id JOIN evidence_blocks b ON b.id = cb.evidence_block_id
                WHERE c.object_id = ?1 AND c.source_version_id = ?2 AND c.superseded_by_run IS NULL AND b.superseded_by_run IS NOT NULL),
              (SELECT COUNT(*) FROM chunks c JOIN chunk_blocks cb ON cb.chunk_id = c.id
                WHERE c.object_id = ?1 AND c.source_version_id = ?2 AND c.superseded_by_run IS NULL),
              (SELECT COUNT(*) FROM evidence_blocks b JOIN evidence_block_objects ebo ON ebo.evidence_block_id = b.id
                WHERE ebo.knowledge_object_id = ?1 AND b.source_version_id = ?2 AND b.superseded_by_run IS NULL
                  AND length(trim(CASE WHEN b.normalized_text = '' THEN b.raw_text ELSE b.normalized_text END)) > 0
                  AND NOT EXISTS (SELECT 1 FROM chunk_blocks cb2 JOIN chunks c2 ON c2.id = cb2.chunk_id
                                   WHERE cb2.evidence_block_id = b.id AND c2.source_version_id = ?2 AND c2.superseded_by_run IS NULL));
            """, [.uuid(ko), .uuid(svid)]).first
        let current = row?.int(0) ?? 0, staleCited = row?.int(1) ?? 0, lineage = row?.int(2) ?? 0, uncited = row?.int(3) ?? 0
        if current == 0 || staleCited > 0 || (lineage > 0 && uncited > 0) { return true }
        // F15/F25 — the counts hold; the derived content must still match (or be proven against) its evidence.
        return try await ChunkDerivation.verify(db, sourceVersionID: svid, object: ko).needsRebuildOrProof > 0
    }

    /// F15/F25 — prove an object's digest-less chunks (written before v141) against evidence instead of
    /// trusting their present state: re-derive the object's chunks from its committed blocks with the
    /// current chunker, and record a digest ONLY for a chunk whose text and ordered lineage equal a
    /// re-derived chunk exactly. Anything else stays unproven and the object is rebuilt.
    private func proveUndigested(_ db: Database, object ko: UUID, sourceVersionID svid: UUID, blocks koBlocks: [EvidenceBlock]) async throws {
        let rows = try await db.query("""
            SELECT id, text FROM chunks
             WHERE object_id = ? AND source_version_id = ? AND superseded_by_run IS NULL AND derivation_digest IS NULL;
            """, [.uuid(ko), .uuid(svid)])
        guard !rows.isEmpty else { return }
        let ordered = koBlocks.sorted { $0.ordinal < $1.ordinal }
        let packed = chunker.chunkWithLineage(objectID: ko, blocks: ordered)
        var derived = Set<String>()
        for c in packed.chunks {
            let lineage = packed.blockIDs[c.id] ?? c.allBlockIDs
            derived.insert(c.text + "\u{1F}" + lineage.map(\.uuidString).joined(separator: ","))
        }
        let content = Dictionary(koBlocks.map { ($0.id, ChunkDerivation.content(of: $0)) }, uniquingKeysWith: { a, _ in a })
        let ids = rows.compactMap { $0.uuid(0) }
        let wanted = Set(ids)
        try await db.withSavepoint("chunk_prove_\(ko.uuidString.prefix(8))") { db in
            // Speed PERF-26 (owner 2026-11-23) — not tested yet: the lineage of every unproven chunk in ONE query (was one
            // query per chunk), in the same per-chunk ordinal order.
            var lineageOf: [UUID: [UUID]] = [:]
            for r in try db.query("""
                SELECT cb.chunk_id, cb.evidence_block_id FROM chunk_blocks cb JOIN chunks c ON c.id = cb.chunk_id
                 WHERE c.object_id = ? AND c.source_version_id = ? AND c.superseded_by_run IS NULL AND c.derivation_digest IS NULL
                 ORDER BY cb.chunk_id, cb.ordinal;
                """, [.uuid(ko), .uuid(svid)]) {
                guard let cid = r.uuid(0), wanted.contains(cid), let bid = r.uuid(1) else { continue }
                lineageOf[cid, default: []].append(bid)
            }
            for r in rows {
                guard let id = r.uuid(0), let lineage = lineageOf[id], !lineage.isEmpty else { continue }
                let text = r.string(1) ?? ""
                guard derived.contains(text + "\u{1F}" + lineage.map(\.uuidString).joined(separator: ",")),
                      let digest = ChunkDerivation.digest(text: text, lineage: lineage, content: content) else { continue }
                try db.exec("UPDATE chunks SET derivation_digest = ? WHERE id = ? AND derivation_digest IS NULL;",
                            [.text(digest), .uuid(id)])
            }
        }
    }

    /// USF-001 — internal ingest that can thread a version-level parent (email→attachment,
    /// archive→member) so intake records the exact relation before the child is parsed.
    func runIngest(fileAt url: URL, parentVersion: SourceParentReference?, memberByteURL: URL? = nil,
                   intent: SourceProcessingIntent = .fullAvailable) async throws -> Result {
        // A2 / A5.3 — the structural layer is parsed ONCE inside ingestCore
        // (past the skip/alias/move early returns), so the same ParsedDocument
        // feeds event extraction AND is persisted with consistent block IDs.
        // A2 §7.3/§7.7 — record the outcome durably so failures/skips are
        // visible and re-tryable (best-effort; never affects the ingest).
        ensureEmbeddingDrain()   // PERF.1 — vectors deepen in the background
        // USF-001.1 — media deferral, outcome gating and loader/parser failures all happen
        // INSIDE ingestCore AFTER canonical custody is registered, and are reported through a
        // single terminal attempt row here (never a second overwriting row).
        // v54 resume — durable in-progress marker (both ids null until intake succeeds).
        await ingestAttempts?.record(url: url, status: .started, stage: "ingest")
        do {
            // Speed PERF-34 torrent (owner 2026-11-23) — not tested yet: this file's own origin box (a member binds its own).
            // Speed PERF-35 torrent (owner 2026-11-23) — not tested yet: this file's piece-map context (delta + record index).
            let pieces = PieceMaps.Context()
            var result = try await PieceMaps.$reading.withValue(pieces) {
                try await ContentResults.$reading.withValue(ContentResults.OriginBox()) {
                    try await ingestCore(fileAt: url, parentVersion: parentVersion, memberByteURL: memberByteURL, intent: intent)
                }
            }
            if let svid = result.sourceVersionID, let db = upgradeDatabase {
                await PieceMaps.finish(database: db, sourceVersionID: svid, context: pieces)
            }
            // USF-M3 — attach the canonical completion snapshot + schedule only the MISSING background
            // work (search if not searchable, else evidence if not evidence-ready; analytical only on
            // request — never deep-study every file). Best-effort; never fails the ingest.
            if let svid = result.sourceVersionID, let completionService {
                let snap = try? await completionService.snapshot(sourceVersionID: svid, at: Date())
                result.completionSnapshot = snap
                if let sourceUpgrade, result.processingStatus == nil, let snap {
                    let goal: SourceUpgradeGoal? = !snap.isSearchReady ? .searchReady : (!snap.isEvidenceReady ? .evidenceReady : nil)
                    if let goal, let scheduled = try? await sourceUpgrade.ensure(
                        sourceVersionID: svid, goal: goal, priority: .background, execution: .background, origin: .initialIngest, at: Date()) {
                        result.workScheduled = scheduled.map(\.kind)
                    }
                }
            }
            // The ONE version-linked terminal attempt for this url.
            await ingestAttempts?.record(
                url: url,
                // USF-M3 — a real processed pass records `.passCompleted` (operational), NOT `.queryable`.
                // Skips/aliases/moves/deferrals set `processingStatus` explicitly upstream. Attempt status
                // is operational history, never source completion (ask IngestionCompletionSnapshot).
                status: result.processingStatus ?? .passCompleted,
                contentHash: result.fileRecord.contentHash,
                stage: result.processingStage,
                detail: result.processingDetail,
                logicalSourceID: result.logicalSourceID,
                sourceVersionID: result.sourceVersionID
            )
            // PA-PROD B3 — a real ingest (new chunks committed) refreshes this source's
            // Claims + derived workspace membership. Skips/aliases/moves (chunkCount == 0)
            // change no content, so they don't fire. Fire-and-forget on the shared projection
            // actor — never blocks or fails the ingest; the actor coalesces + isolates errors.
            if result.chunkCount > 0, let claimProjection {
                let fileID = result.fileRecord.id
                Task(priority: .utility) { await claimProjection.projectSource(fileID: fileID, at: Date()) }
            }
            await writeCostProfileFile()   // PERF.0 — durable stage-cost profile
            return result
        } catch {
            await ingestAttempts?.record(url: url, status: .failed, stage: "ingest",
                                         detail: String(describing: error).prefix(500).description)
            throw error
        }
    }

    /// Phase 2 recovery — outcome of re-ingesting legacy files that failed
    /// before the real OLE2 parsers landed.
    public struct LegacyRecovery: Sendable {
        public let attempted: Int    // failed .doc/.xls still readable in place
        public let recovered: Int    // re-ingested and now queryable
        public let missing: Int      // no longer readable (e.g. extracted email/zip attachments)
    }

    /// Re-ingest the .doc/.xls files whose last attempt failed (they were
    /// dropped when the legacy loaders were text-sweep stubs). Idempotent +
    /// per-document atomic. Files that no longer exist in place — chiefly email/
    /// zip attachments staged in a since-cleared temp dir — are counted `missing`
    /// and recovered instead by re-ingesting their parent container.
    @discardableResult
    public func reingestFailedLegacy() async -> LegacyRecovery {
        guard let ingestAttempts else { return LegacyRecovery(attempted: 0, recovered: 0, missing: 0) }
        let urls = await ingestAttempts.failedURLs(matchingExtensions: ["doc", "xls"])
        var attempted = 0, recovered = 0, missing = 0
        let readable = urls.filter { FileManager.default.isReadableFile(atPath: $0.path) }
        missing = urls.count - readable.count
        attempted = readable.count
        // Speed PERF-26 (owner 2026-11-23) — not tested yet: the files are re-read concurrently (work stealing, the parse
        // stage's live width), as a folder import is.
        let width = await PipelineStages.currentWidth(.parse)
        let outcomes = await WorkStealingQueue.map(count: readable.count, workers: width) { [weak self] i -> Bool in
            guard let self else { return false }
            do { return try await self.ingest(fileAt: readable[i]).chunkCount > 0 } catch {
                KalsmritikoshLog.ingestion.debug("Legacy recovery: a file failed again (recorded by ingest)")
                return false
            }
        }
        recovered = outcomes.filter { $0 == true }.count
        KalsmritikoshLog.ingestion.info("Legacy recovery: attempted \(attempted, privacy: .public), recovered \(recovered, privacy: .public), missing \(missing, privacy: .public)")
        return LegacyRecovery(attempted: attempted, recovered: recovered, missing: missing)
    }

    /// v54 resume/recovery — re-ingest any file whose last recorded attempt is
    /// still `.started`, i.e. an ingest interrupted by a crash or quit. Safe to
    /// call at boot: re-ingest is idempotent (unchanged files skip via
    /// content-hash) and the per-document atomic commit guarantees no partial KO
    /// was left behind to duplicate. Best-effort per file; a file that's no
    /// longer readable in place is recorded failed and skipped. Returns the
    /// number of files actually re-ingested.
    @discardableResult
    public func resumeIncompleteIngests(startedBefore: Date? = nil) async -> Int {
        guard let ingestAttempts else { return 0 }
        let urls = await ingestAttempts.interruptedURLs(startedBefore: startedBefore)
        guard !urls.isEmpty else { return 0 }
        KalsmritikoshLog.ingestion.info("Resuming \(urls.count, privacy: .public) interrupted ingest(s)")
        var readable: [URL] = []
        for url in urls {
            guard FileManager.default.isReadableFile(atPath: url.path) else {
                await ingestAttempts.record(url: url, status: .failed, stage: "resume",
                                            detail: "file no longer readable at resume")
                continue
            }
            readable.append(url)
        }
        // Speed PERF-26 (owner 2026-11-23) — not tested yet: interrupted files are resumed concurrently (work stealing,
        // the parse stage's live width).
        let width = await PipelineStages.currentWidth(.parse)
        let outcomes = await WorkStealingQueue.map(count: readable.count, workers: width) { [weak self] i -> Bool in
            guard let self else { return false }
            do { _ = try await self.ingest(fileAt: readable[i]); return true } catch {
                KalsmritikoshLog.ingestion.debug("Resume: a file failed (recorded by ingest)")
                return false
            }
        }
        return outcomes.filter { $0 == true }.count
    }

    /// v54 MBOX lineage — the structural blocks that belong to ONE
    /// KnowledgeObject. For a single-KO file that's the whole document. For a
    /// multi-KO file (mbox → one KO per message) it's the blocks the parser
    /// stamped with the same `messageIndex` the loader put on the KO, so a
    /// message's chunks/events/entities link only to that message's blocks. If
    /// the two splitters disagree (no match), returns [] and the caller falls
    /// back to content chunking — degrade, never cross-link.
    ///
    /// A THREAD KO (thread coalescing, the default) carries no single
    /// `messageIndex` — its messages are listed in `t_threadMessages`. Matching
    /// only the single key returned [] for every thread, so no mailbox block was
    /// ever linked to its thread and every mailbox fact cited evidence owned by
    /// the whole file (the owner's ledger: 3,677 unlinked blocks; 252 facts
    /// filed under the mailbox's file name, "Sent").
    nonisolated static func blocks(
        for ko: KnowledgeObject, from all: [EvidenceBlock], singleKO: Bool
    ) -> [EvidenceBlock] {
        if singleKO { return all }
        // F05 — the GENERIC contract: a loader object lists the parser-native record keys its
        // text covers, and each structural block names the one record it cites. Any multi-record
        // format that stamps both sides (SQLite today) links exactly, with no format branch here.
        if let keys = SQLiteRecordKey.keys(in: ko.metadata) {
            return all.filter {
                if case .string(let k)? = $0.attributes[SQLiteRecordKey.attributeKey]?.value { return keys.contains(k) }
                return false
            }
        }
        let wanted: Set<Int>
        if case .int(let idx)? = ko.metadata["messageIndex"]?.value {
            wanted = [Int(idx)]
        } else if case .string(let bag)? = ko.metadata[EmailLoader.threadMessagesMetaKey]?.value {
            wanted = EmailLoader.threadMessageIndices(fromBag: bag)
        } else {
            return []
        }
        guard !wanted.isEmpty else { return [] }
        return all.filter {
            if case .int(let bi)? = $0.attributes["messageIndex"]?.value { return wanted.contains(Int(bi)) }
            return false
        }
    }

    /// The result of parsing a file's structural document once, before both
    /// extraction (which links events to blocks) and persistence.
    private struct StructuralParse: Sendable {
        let doc: ParsedDocument
        let parserName: String
        let parserVersion: String
        let sizeBytes: Int64
        let startedAt: Date
    }

    /// Parse the format's structural document a single time. Returns nil when no
    /// parser handles the type or the bytes can't be read. No persistence — that
    /// is `persistStructuralDoc`, so the SAME doc can also feed extraction.
    /// PERF.0 — write the running per-stage cost profile to a file we can read
    /// after a run (unified-log .info isn't retrievable). Overwrites each time
    /// with the latest cumulative snapshot. Best-effort; never affects ingest.
    private func writeCostProfileFile() async {
        guard let pipelineMetrics else { return }
        let profile = await pipelineMetrics.costProfile()
        guard let dir = try? TestHost.documentsDirectory(create: true) else { return }
        let reportDir = dir.appendingPathComponent("EvalBaselines", isDirectory: true)
        try? FileManager.default.createDirectory(at: reportDir, withIntermediateDirectories: true)
        let url = reportDir.appendingPathComponent("ingest-cost.txt")
        try? "cumulative stage cost (highest first):\n\(profile)\n".data(using: .utf8)?
            .write(to: url, options: .atomic)
    }

    /// USF-002 — advance a source version's readiness dimensions after a pipeline stage. Reads the
    /// current aggregate revision and applies the updates under CAS. Best-effort: a readiness
    /// failure never fails the ingest (custody + content are already durable).
    private func advanceReadiness(_ sourceVersionID: UUID, _ updates: [SourceReadinessDimensionUpdate],
                                  producerID: String = "usf-002.pipeline", producerVersion: String = "1") async {
        guard let readiness, !updates.isEmpty else { return }
        do {
            let current = try await readiness.snapshot(sourceVersionID: sourceVersionID)
            _ = try await readiness.apply(SourceReadinessUpdatePlan(
                sourceVersionID: sourceVersionID, expectedRevision: current.aggregateRevision, updates: updates,
                producerID: producerID, producerVersion: producerVersion, occurredAt: Date()))
        } catch {
            KalsmritikoshLog.ingestion.error("Readiness advance failed for \(sourceVersionID.uuidString.prefix(8), privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    /// Format coverage D5 follow-up (2026-12-21) — the steps that put one dimension into a classified state on a re-read.
    /// A file that failed before D5 keeps text extraction `failed`; the readiness rules let a terminal state (ready,
    /// unsupported, failed) be left only by an explicit invalidation to running with a reason, so the re-read records
    /// that invalidation first and then the classified state (blocked / encrypted or corrupt, unsupported). Any other
    /// starting state takes the update directly. Pure; deterministic.
    static func reclassificationSteps(from current: SourceReadinessDimensionState?,
                                      to update: SourceReadinessDimensionUpdate) -> [SourceReadinessDimensionUpdate] {
        guard let current, current != update.state, [.ready, .unsupported, .failed].contains(current) else { return [update] }
        let invalidate = SourceReadinessDimensionUpdate(
            dimension: update.dimension, state: .running, action: .invalidate,
            detail: "read again: the reader's failure is now told apart (\(update.state.rawValue))")
        return [invalidate, update]
    }

    /// The producer version of a classified reader failure (D5): newer than the pipeline's "1" that recorded the generic
    /// failure, so the re-read's invalidation genuinely changes something.
    static let failureKindProducerVersion = "2-failure-kind"

    /// Apply a classified reader failure to one dimension (D5), invalidating an earlier terminal state first.
    private func reclassifyReadiness(_ sourceVersionID: UUID, _ update: SourceReadinessDimensionUpdate) async {
        guard let readiness else { return }
        let current: SourceReadinessDimensionState?
        do {
            current = try await readiness.snapshot(sourceVersionID: sourceVersionID).dimensions.first { $0.dimension == update.dimension }?.state
        } catch {
            KalsmritikoshLog.ingestion.error("Readiness snapshot failed for \(sourceVersionID.uuidString.prefix(8), privacy: .public): \(String(describing: error), privacy: .public)")
            current = nil
        }
        // One plan per step: the invalidation is committed before the new state (each under its own revision check). An
        // invalidation must change the producer version (USF-002.1); the failure classification is a newer producer of
        // the text-extraction state than the generic failure recorded before it.
        for step in Self.reclassificationSteps(from: current, to: update) {
            await advanceReadiness(sourceVersionID, [step], producerVersion: Self.failureKindProducerVersion)
        }
    }

    /// USF-001.2 — return `ko` with its `sourceFile` rebound to `url`. The loader reads the
    /// temporary processing snapshot, so its KOs carry the snapshot path; downstream identity
    /// (retrieval, citations, the file row) must reference the ORIGINAL source location.
    private static func rebindingSourceFile(_ ko: KnowledgeObject, to url: URL) -> KnowledgeObject {
        guard ko.sourceFile != url else { return ko }
        return KnowledgeObject(
            id: ko.id, sourceFile: url, sourceType: ko.sourceType, content: ko.content,
            metadata: ko.metadata, entities: ko.entities, events: ko.events,
            relationships: ko.relationships, summaries: ko.summaries, confidence: ko.confidence,
            createdAt: ko.createdAt, updatedAt: ko.updatedAt)
    }

    /// Persist an already-parsed structural document (typed EvidenceBlocks +
    /// source version + document profile) and derive directly-observed
    /// assertions from it. Best-effort: never fails the ingest.
    @discardableResult
    private func persistStructuralDoc(_ parse: StructuralParse, url: URL, store: EvidenceStore,
                                      owningObjectID: KnowledgeObject.ID? = nil,
                                      documentClass: DocumentClass? = nil) async -> StructuralPersistenceReceipt? {
        do {
            // USF-002.1 — capture the COMMITTED receipt; readiness advances structure/metadata/OCR
            // ONLY from this, never from the in-memory parse. A persistence failure returns nil.
            let receipt = try await store.persist(
                parse.doc, parser: parse.parserName, parserVersion: parse.parserVersion,
                sizeBytes: parse.sizeBytes, originalURL: url.absoluteString,
                makeCurrent: true, startedAt: parse.startedAt
            )
            KalsmritikoshLog.ingestion.info("Structural: \(parse.doc.blocks.count, privacy: .public) block(s) for \(url.lastPathComponent, privacy: .private)")
            // A5.1 — derive directly-observed assertions from the typed blocks.
            if let assertions {
                await deriveAssertions(from: parse.doc, sourceVersionID: parse.doc.sourceVersionID,
                                       extractorVersion: parse.parserVersion, into: assertions)
            }
            // SEM — derive domain-pack GenericFacts from the same blocks (additive;
            // never fails the ingest). Facts carry their block ids for drill-back.
            if let genericFacts {
                await deriveGenericFacts(from: parse.doc, url: url, into: genericFacts,
                                         owningObjectID: owningObjectID, documentClass: documentClass)
            }
            // MMI-FINAL — deterministic typed identity/document fields from the SAME persisted
            // blocks (the accepted producer for the typedFieldExtraction readiness dimension).
            await extractTypedFields(from: parse.doc)
            return receipt
        } catch {
            KalsmritikoshLog.ingestion.error("Structural persist failed for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// MMI-FINAL — run the deterministic typed-field extractor over a document's persisted
    /// EvidenceBlocks, store the fields (atomic, provenance-complete), and advance the
    /// typedFieldExtraction readiness dimension with an evidence-block basis when fields exist.
    /// Best-effort: never fails the ingest. A typed field is NOT a Claim.
    private func extractTypedFields(from doc: ParsedDocument) async {
        guard let typedFields else { return }
        let sourceVersionID = doc.sourceVersionID
        // Speed PERF-34 torrent (owner 2026-11-23) — not tested yet. Blocks whose text was read before reuse the kept
        // candidates (re-anchored to these blocks); the new ones are kept for the next document with the same text.
        let extractor = TypedFieldExtractor()
        let cache = ContentResults.current
        let origin = ContentResultCacheRepository.Origin(fileID: doc.logicalSourceID, sourceVersionID: sourceVersionID)
        var reuse: [String: [TypedFieldExtractor.Candidate]] = [:]
        if let cache {
            let keys = doc.blocks.compactMap(TypedFieldExtractor.cacheKey)
            for (k, payload) in await cache.lookupMany(digests: keys, kind: .typedFields, producer: extractor.cacheProducer, origin: origin) {
                if let c = TypedFieldExtractor.decode(payload) { reuse[k] = c }
            }
        }
        let (fields, computed) = extractor.extract(blocks: doc.blocks, sourceVersionID: sourceVersionID, reuse: reuse)
        if let cache, !computed.isEmpty {
            await cache.storeMany(computed.map { ($0.key, TypedFieldExtractor.encode($0.value)) }, kind: .typedFields,
                                  producer: extractor.cacheProducer, origin: origin)
        }
        try? await typedFields.replaceFields(
            sourceVersionID: sourceVersionID, producerID: "mmi.typed-field", producerVersion: "1", fields: fields)
        // Unified path IN-26 (owner 2026-11-22) — not tested yet. Scanned values: keep the one OCR
        // confusion repair that matches a name/number the ledger already holds (raw value kept).
        if fields.contains(where: { $0.extractionMethod == .ocr || $0.extractionMethod == .vision }) {
            do {
                let n = try await typedFields.applyOCRRepairs(sourceVersionID: sourceVersionID)
                if n > 0 { KalsmritikoshLog.ingestion.info("OCR repair: \(n, privacy: .public) typed field(s) matched a known value") }
            } catch {
                KalsmritikoshLog.ingestion.error("OCR repair failed: \(String(describing: error), privacy: .public)")
            }
        }
        guard !fields.isEmpty, let basisBlock = fields.first?.evidenceBlockID else { return }
        await advanceReadiness(sourceVersionID, [
            SourceReadinessDimensionUpdate(
                dimension: .typedFieldExtraction, state: .ready, action: .satisfy,
                applicability: .conditional, completedUnits: fields.count, totalUnits: fields.count,
                basis: SourceReadinessBasis(kind: .evidenceBlock, identifier: basisBlock.uuidString),
                detail: "\(fields.count) typed field(s) extracted")
        ], producerID: "mmi.typed-field", producerVersion: "1")
    }

    /// A5.1 — turn high-signal typed EvidenceBlocks into directly-observed
    /// Assertions, each carrying the exact block it came from, its verbatim
    /// quote, and the source version that asserted it. Email header fields and
    /// document titles are facts the block IS (not inferences), so they land as
    /// `.directlyObserved`. This populates the claim–evidence ledger from
    /// structure; richer subject/predicate/object derivation is A5.3. Best-
    /// effort: a failure here never fails the ingest.
    private func deriveAssertions(
        from doc: ParsedDocument, sourceVersionID: UUID,
        extractorVersion: String, into assertions: AssertionsRepository
    ) async {
        let statementExtractor = StatementExtractor()
        for block in doc.blocks {
            switch block.kind {
            case .emailHeader:
                guard let field = block.locator.emailHeaderField, !field.isEmpty else { continue }
                await insertObserved(block, predicate: "email_\(field)", sourceVersionID: sourceVersionID,
                                     extractorVersion: extractorVersion, into: assertions)
            case .documentTitle:
                await insertObserved(block, predicate: "document_title", sourceVersionID: sourceVersionID,
                                     extractorVersion: extractorVersion, into: assertions)
            case .paragraph, .emailBody, .slideBody, .quote:
                // A5 extraction — attributed statements become SOURCE-asserted
                // assertions (who claimed what), never directly-observed.
                for s in statementExtractor.statements(in: block.rawText) {
                    let assertion = Assertion(
                        subjectKind: .claim,
                        subjectID: sourceVersionID,
                        predicate: "statement_\(s.verb)",
                        object: .literal("\(s.speaker): \(s.claim)"),
                        confidence: block.extractionConfidence * 0.8,
                        evidenceBlockIDs: [block.id],
                        directQuote: "\(s.speaker) \(s.verb) \(s.claim)",
                        assertingSourceID: sourceVersionID,
                        provenance: .sourceAsserted,
                        extractorVersion: extractorVersion,
                        agent: "system.statements"
                    )
                    do { try await assertions.insert(assertion) }
                    catch { KalsmritikoshLog.ingestion.error("Assertion insert failed: \(String(describing: error), privacy: .public)") }
                }
            default:
                continue
            }
        }
    }

    /// Insert a directly-observed assertion for a header/title block (A5.1).
    private func insertObserved(
        _ block: EvidenceBlock, predicate: String, sourceVersionID: UUID,
        extractorVersion: String, into assertions: AssertionsRepository
    ) async {
        let value = block.normalizedText.isEmpty ? block.rawText : block.normalizedText
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let assertion = Assertion(
            subjectKind: .claim, subjectID: sourceVersionID, predicate: predicate,
            object: .literal(value), confidence: block.extractionConfidence,
            evidenceBlockIDs: [block.id], directQuote: block.rawText,
            assertingSourceID: sourceVersionID, provenance: .directlyObserved,
            extractorVersion: extractorVersion, agent: "system.structural"
        )
        do { try await assertions.insert(assertion) }
        catch { KalsmritikoshLog.ingestion.error("Assertion insert failed: \(String(describing: error), privacy: .public)") }
    }

    /// SEM — run the domain packs over each substantive block's text and persist
    /// the evidence-linked GenericFacts they produce. Facts are derived projections:
    /// each carries the exact block id it came from so it always drills back to
    /// evidence. The subject label is the document's title (or filename stem) so a
    /// document's facts group together. Best-effort — never fails the ingest.
    private func deriveGenericFacts(
        from doc: ParsedDocument, url: URL, into repo: GenericFactRepository,
        owningObjectID: KnowledgeObject.ID? = nil,
        documentClass: DocumentClass? = nil
    ) async {
        let subjectLabel = FactSubjectPartitioner.documentLabel(blocks: doc.blocks, fileURL: url)
        // S2-U3 — class-ordered roots at ingest (D-17 Step 4): the class's own
        // pack meets the block first; nil keeps the historical order.
        //
        // C-4 — the extractor takes the whole ORDERED block list, not one block
        // at a time, so a field label stranded at the foot of a page can still
        // reach its value at the head of the next. The per-block minimum length
        // is applied inside (unchanged at 8 characters); the cross-block pass
        // deliberately sees every block, because a page whose first line is a
        // bare "700321" is a six-character block and is the one that matters.
        // P3.1 — the KINDED entry point: the open-field extractor weights a
        // table cell above a paragraph and refuses page furniture outright, so
        // it needs each block's kind, not just its text.
        //
        // A mailbox is partitioned per message (FactSubjectPartitioner), so each
        // message's facts take its Subject line instead of the mailbox's file
        // name; every other file is one partition, unchanged.
        var derived: [GenericFact] = []
        for partition in FactSubjectPartitioner.partitions(blocks: doc.blocks, fallbackLabel: subjectLabel) {
            let substantive = partition.blocks.filter { !$0.kind.isBoilerplate }
            guard !substantive.isEmpty else { continue }
            // P1.4 — a commercial partition files under its counterparty.
            derived += FactSubjectPartitioner.filedUnderCounterparty(domainFactExtractor.extract(
                fromKindedBlocks: substantive
                    .map { (id: $0.id,
                            text: $0.normalizedText.isEmpty ? $0.rawText : $0.normalizedText,
                            kind: $0.kind) },
                subjectLabel: partition.subjectLabel,
                documentClass: documentClass,
                // The layout-preserving text for label detection: rawText keeps the
                // line breaks that normalization drops, and without them no
                // `Label: value` after the first is recognisable. See
                // DomainFactExtractor.extract(fromKindedBlocks:) for the
                // measurement that found this.
                layoutTextByBlock: Dictionary(
                    substantive.map { ($0.id, $0.rawText) },
                    uniquingKeysWith: { a, _ in a })),
                label: partition.subjectLabel, documentClass: documentClass)
        }
        // HOST-8e — device identifiers, read from the STRUCTURED key/value blocks of
        // a plist / registry hive / custody manifest rather than from prose (a
        // serial regexed out of a sentence is noise). They join `derived` here, so
        // they take the SAME merge and the SAME bindIdentifierAnchors door as every
        // other fact — the strong fields are `.identifier`-shaped, which is the
        // entire wiring: no new call site, no new write path.
        derived += DeviceFactProducer().facts(from: doc, subjectLabel: subjectLabel)

        guard !derived.isEmpty else { return }
        let merged = await bindIdentifierAnchors(DomainFactExtractor.merge(derived),
                                                 owningObjectID: owningObjectID)
        do {
            // Topic-Ledger U2 — write through the natural-key merge so a fact this
            // document shares with others collapses into ONE canonical row (union
            // of source blocks) instead of a duplicate. This is what stops the
            // ledger inflating (was 9,266 rows / 387 distinct) on re-ingest.
            try await repo.mergeUpsert(merged)
            KalsmritikoshLog.ingestion.info("Domain facts: \(derived.count, privacy: .public) fact(s) for \(url.lastPathComponent, privacy: .private)")
        } catch {
            KalsmritikoshLog.ingestion.error("Domain-fact persist failed for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
        }
    }

    /// V3 3c — THE WRITER BINDING. For every identifier-shaped fact, resolve-or-
    /// create its canonical anchor and bind the fact's subject to it, so twelve
    /// documents that each mention "Patent No. 555489" all point at the ONE
    /// anchor entity (the ledger stops MENTIONING the patent and starts KNOWING
    /// it). Resolve-or-create is idempotent at the repo (UNIQUE(kind, normalized)
    /// on the identity key), so facts sharing a value share one anchor row.
    /// Non-identifier facts pass through untouched. Best-effort: if the entities
    /// repo is absent, no owning KnowledgeObject is in hand, or a bind fails, the
    /// fact still persists (subject unbound) — never fails the ingest; the V5
    /// drain binds any facts left unbound.
    ///
    /// `owningObjectID` MUST be a real knowledge_objects row: an anchor's
    /// source_object_id carries a FOREIGN KEY into it, so a source-version id (or
    /// any non-KO uuid) would be rejected. The anchor is cross-document by nature;
    /// this records only its first-sighting KO, while the fact layer keeps the
    /// full multi-source footprint (sourceCount + block ids).
    private func bindIdentifierAnchors(
        _ facts: [GenericFact], owningObjectID: KnowledgeObject.ID?
    ) async -> [GenericFact] {
        guard let entities, let owningObjectID else { return facts }
        var out: [GenericFact] = []
        out.reserveCapacity(facts.count)
        var cache: [String: UUID] = [:]   // identityKey → anchor id, per-document
        for fact in facts {
            guard FactSchemaRegistry.expectedShape(of: fact.field) == .identifier,
                  !fact.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                out.append(fact); continue
            }
            let key = IdentifierAnchor.identityKey(field: fact.field, value: fact.value)
            if let hit = cache[key] {
                out.append(fact.withSubjectID(hit)); continue
            }
            do {
                let anchorID = try await entities.resolveOrCreateAnchor(
                    field: fact.field, value: fact.value, sourceObjectID: owningObjectID)
                cache[key] = anchorID
                out.append(fact.withSubjectID(anchorID))
            } catch {
                KalsmritikoshLog.ingestion.error("Anchor bind failed for \(fact.field, privacy: .public): \(String(describing: error), privacy: .public)")
                out.append(fact)
            }
        }
        return out
    }

    /// USF-001.1 — custody-first ingest, the SOLE path. Registers canonical source +
    /// source-version custody BEFORE any loader/parser; unchanged/moved/aliased skip parsing;
    /// a loader/parser failure keeps the custody record (retriable); a parsed document ATTACHES
    /// to the pre-created source version. The terminal attempt is recorded ONCE by runIngest —
    /// this method only decides the processing status it returns.
    private func ingestCore(fileAt url: URL, parentVersion: SourceParentReference? = nil, memberByteURL: URL? = nil,
                            intent: SourceProcessingIntent = .fullAvailable) async throws -> Result {
        await pipelineMetrics?.bump(.discovered)

        // --- Custody FIRST (before any loader/parser). A failed intake throws; runIngest's
        //     catch records the single failed attempt (with null ids, pre-intake). ---
        // USF-M2 — an archive member ingests with its BYTES at `memberByteURL` (a temp extraction) but
        // its durable IDENTITY as `url` (a stable kalsmritikosh-container:// origin), always MANAGED so
        // the bytes survive temp removal. The temp path never becomes durable identity.
        let isMember = memberByteURL != nil
        let handle: SourceIntakeHandle
        if let byteURL = memberByteURL {
            handle = try await intakeCoordinator.admit(byteURL: byteURL, originIdentity: url, custodyMode: .managed, parent: parentVersion, now: Date())
        } else {
            let custodyMode: SourceCustodyMode = custodyModeOverride
                ?? ((FeatureFlags.managedEvidenceModeValue() && evidenceVault != nil) ? .managed : .referenced)   // IN-02: managed by default when a vault is wired
            handle = try await intakeCoordinator.admit(url: url, custodyMode: custodyMode, parent: parentVersion, now: Date())
        }
        // USF-001.2 — the loader and structural parser must read the immutable per-intake snapshot
        // (its bytes are exactly those that produced the intake hash), never the mutable original.
        // We own the snapshot's lifetime: remove its containing directory before ANY return.
        // Speed PERF-34 torrent (owner 2026-11-23) — not tested yet: results derived while reading this file (OCR of its
        // pages) record it as their origin, so erasing it clears them.
        ContentResults.reading?.set(fileID: handle.logicalSourceID, sourceVersionID: handle.sourceVersionID)
        let processURL = handle.processingSnapshotURL ?? url
        let snapshotDir = handle.processingSnapshotURL?.deletingLastPathComponent()
        defer { if let snapshotDir { SecureStaging.remove(snapshotDir) } }   // ALCOA ALC-15
        // USF-001.1 §5 — the ONE detected type comes from intake; no second detection pass.
        let type = handle.detectedType
        let modified = ((try? FileManager.default.attributesOfItem(atPath: (memberByteURL ?? url).path))?[.modificationDate] as? Date) ?? Date()
        let fileRecord = FileRecord(
            id: handle.occurrenceFileID, url: url, sourceType: handle.detectedType,
            sizeBytes: handle.sizeBytes, modifiedAt: modified, ingestedAt: Date(),
            contentHash: handle.contentHash,
            aliasOf: handle.outcome == .aliased ? handle.logicalSourceID : nil, availability: .available)
        func skipResult(_ status: IngestAttemptsRepository.Status, stage: String, detail: String) -> Result {
            Result(fileRecord: fileRecord,
                   object: KnowledgeObject(sourceFile: url, sourceType: handle.detectedType, content: ""),
                   chunkCount: 0, entityCount: 0, eventCount: 0, documentClass: .other, invalidations: [],
                   logicalSourceID: handle.logicalSourceID, sourceVersionID: handle.sourceVersionID,
                   intakeOutcome: handle.outcome, processingStatus: status, processingStage: stage, processingDetail: detail)
        }

        // Deferred media: custody is registered; defer transcription (never a failure).
        // F02 — decided by the RESOLVED plugin, not the category: with the mediaTranscription module
        // on, the registry installs an immediate on-device ASR plugin and the recording must reach
        // it (becoming searchable, timecoded text). Only a deferred / missing plugin defers.
        if type.category == .audio || type.category == .video,
           universalExecutor.registry.plugin(for: type)?.executionMode != .immediate {
            return skipResult(.deferred, stage: "media-deferred", detail: "audio/video not transcribed (deferred format)")
        }
        // Unchanged / moved / aliased: custody done — do NOT invoke the loader or parser. Except an
        // unchanged file whose last read FAILED: it is read again (the failure may have been the Mac's
        // state — text recognition under load — not the file), so "Read again" and a re-import work.
        // N8 — bounded: a folder pass re-reads such a file while it has failed fewer than
        // `passiveRereadLimit` times in a row (so a permanently unreadable file is not re-OCR'd on every
        // pass); Sources ▸ Read again (`explicitReread`) always tries.
        var rereadFailed = false
        if handle.outcome == .unchanged, !isMember, await ingestAttempts?.lastProcessingFailed(url: url) == true {
            let streak = await ingestAttempts?.failureStreak(url: url) ?? 0
            rereadFailed = Self.explicitReread || streak < Self.passiveRereadLimit
        }
        guard handle.shouldProcess || rereadFailed else {
            let status: IngestAttemptsRepository.Status =
                handle.outcome == .moved ? .moved : (handle.outcome == .aliased ? .aliased : .unchanged)
            return skipResult(status, stage: "intake", detail: "\(handle.outcome.rawValue) — parsing skipped")
        }

        // --- New logical source / new version: ONE routing decision + ONE plugin execution. ---
        // USF-M1 §15/§16 — the coordinator no longer consults LoaderRegistry / StructuralParserRegistry
        // independently. Exactly one UniversalParserPlugin owns this type; it reads ONLY the immutable
        // snapshot and runs its loader ONCE (ingestMany). Container formats hand members off to
        // recursive intake; the plugin still returns the container's own objects.
        let plugin: any UniversalParserPlugin
        do { plugin = try universalExecutor.registry.resolve(type) }
        catch {
            await advanceReadiness(handle.sourceVersionID, [
                SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .unsupported, action: .markUnsupported)])
            return skipResult(.failed, stage: "router", detail: "no plugin owns \(type.rawValue)")
        }

        // USF-M3 — map the pipeline intent onto the parser intent. `.initialFast` asks for search-core
        // parsing (structure becomes an on-demand evidence upgrade); default `.fullAvailable` is unchanged.
        let parserIntent: UniversalParserIntent = {
            switch intent {
            case .initialFast: return .searchCore
            case .evidenceUpgrade: return .evidenceStructure
            case .fullAvailable, .analyticalUpgrade: return .fullAvailable
            }
        }()
        let request = UniversalParserRequest(
            originalURL: url, processingSnapshotURL: processURL, logicalSourceID: handle.logicalSourceID,
            sourceVersionID: handle.sourceVersionID, sourceType: type, contentHash: handle.contentHash,
            sizeBytes: handle.sizeBytes, intent: parserIntent)
        // Speed PERF-35 torrent (owner 2026-11-23) — not tested yet. A big file's piece map (kept per version) compared with
        // the previous version's: the loader learns which leading bytes are unchanged (an mbox takes its message ranges
        // there from the previous index). A member's bytes are a temp extraction: no map.
        // Speed PERF-35 (owner 2026-11-23): only a mailbox uses the map (its message index and kept message decodes);
        // another type's map was computed and never read — it is not computed (those reuse through the content cache).
        if !isMember, type == .mbox, handle.sizeBytes >= PieceMap.minimumFileBytes, let db = upgradeDatabase {
            PieceMaps.reading?.setMapped()
            PieceMaps.reading?.setDelta(await PieceMaps.prepare(database: db, fileAt: processURL, sizeBytes: handle.sizeBytes,
                                                                logicalSourceID: handle.logicalSourceID,
                                                                sourceVersionID: handle.sourceVersionID))
        }
        // F01 — a file too large to hold every record at once. A loader that can stream is fed
        // batch by batch, each committed before the next is read; one that cannot is deferred with
        // custody kept (resource limit, retriable) instead of being loaded whole. Containers and
        // the iOS-backup manifest expand member by member and are not subject to this.
        let expandsMembers = plugin.executionMode == .container || type == .extractionManifest
        // F04/F05 — a resumable loader is walked record by record at ANY size: each record commits with
        // its own evidence and continuation cursor, and a run stops at a work budget, never a hard cap.
        if !expandsMembers, let resumable = resumableLoader(plugin, type) {
            return await ingestResumable(resumable, plugin: plugin, handle: handle, fileRecord: fileRecord,
                                         url: url, processURL: processURL, type: type, skip: skipResult)
        }
        if !expandsMembers, handle.sizeBytes > memoryBudget.streamAboveBytes {
            if let streamer = (plugin as? ExistingParserPluginAdapter)?.streamingLoader(for: type) {
                return await ingestStreaming(streamer, plugin: plugin, request: request, handle: handle, fileRecord: fileRecord,
                                             url: url, processURL: processURL, type: type, skip: skipResult)
            }
            if handle.sizeBytes > memoryBudget.deferWholeFileAboveBytes {
                let detail = "\(handle.sizeBytes) bytes exceeds the \(memoryBudget.deferWholeFileAboveBytes)-byte "
                    + "whole-file budget and \(type.rawValue) cannot be read in parts"
                await advanceReadiness(handle.sourceVersionID, [
                    SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .blocked, action: .block,
                                                   condition: .resourceLimit, detail: detail)])
                return skipResult(.deferred, stage: "resource-deferred", detail: detail)
            }
        }

        let started = Date()
        let result: UniversalParserResult
        // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet. Stage permit: stages overlap across files.
        do { result = try await PipelineStages.withPermit(.parse) { try await universalExecutor.execute(request) } }
        catch {
            // Loader / structural / identity failure — custody preserved; text failed (honest). A
            // parser-hash mismatch surfaces here as contentHashMismatch, so NO canonical artifacts land.
            // Format coverage D5 (2026-12-21): a password, a damaged or empty file and an unsupported kind are told apart
            // (blocked / encrypted, blocked / corrupt, unsupported), so the case list says "Needs a password" / "Damaged" /
            // "Unsupported file type" with their remedies; the attempt's detail starts with the same plain words.
            let raw = String(describing: error)
            if let kind = ParserFailureKind.classify(error: error, type: type, sizeBytes: handle.sizeBytes, snapshotURL: processURL) {
                KalsmritikoshLog.ingestion.info("Reader failure classified as \(kind.rawValue, privacy: .public) for a \(type.rawValue, privacy: .public) file")
                await reclassifyReadiness(handle.sourceVersionID, kind.textReadinessUpdate)
                return skipResult(.failed, stage: "parser", detail: kind.detail(raw: String(raw.prefix(240))))
            }
            await advanceReadiness(handle.sourceVersionID, [
                SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .failed, action: .fail,
                                               detail: raw.prefix(120).description)])
            return skipResult(.failed, stage: "parser", detail: raw.prefix(300).description)
        }
        await pipelineMetrics?.record(.parse, seconds: Date().timeIntervalSince(started))

        // KOs read the snapshot → rebind identity to the ORIGINAL url (the snapshot path is temporary).
        let perFileKOs = result.knowledgeObjects.map { Self.rebindingSourceFile($0, to: url) }
        let cleaned = ContentDecoder().decode(cleaner.clean(perFileKOs.first ?? KnowledgeObject(sourceFile: url, sourceType: type, content: "")))
        let docClass = classifier.classify(cleaned)

        // USF-M2 — a container (zip) hands its members off to SAFE, bounded, VISIBLE expansion. Each
        // admitted member is fully ingested through the SAME pipeline (managed custody + universal
        // parser), the archiveMember relation is recorded atomically by intake, and the container
        // manifest + every member disposition are persisted. Nested archives share ONE root budget /
        // depth / cycle limit. RAR/7z stay honest-unsupported. Members never re-enter this branch.
        if !isMember, plugin.executionMode == .container, let containerCoordinator {
            let ctx = ContainerTraversalContext.root(sourceVersionID: handle.sourceVersionID, containerHash: handle.contentHash)
            // Unified path IN-24 (owner 2026-11-22, round 2) — not tested yet. The original location, so the later volumes of a
            // multi-volume RAR/7z are read beside it.
            await SystemArchiveReader.$originalLocation.withValue(url) {
            await containerCoordinator.expand(
                containerVersionID: handle.sourceVersionID, containerType: type, byteURL: processURL,
                context: ctx, now: Date()
            ) { [weak self] byteURL, origin, parentRef in
                guard let self else { return ContainerProcessingCoordinator.MemberIngestOutcome(childSourceVersionID: nil, contentHash: nil, detectedType: nil) }
                // P1.2 (F-4) — a container member, iOS-backup file or email
                // attachment that fails to ingest previously yielded nil with the
                // REASON discarded, and was recorded as childSourceVersionID: nil.
                // For a forensic tool that is the worst place to lose a reason: the
                // examiner cannot tell "not in the container" from "failed to
                // parse". Tolerated (one bad member must not abort the container)
                // but no longer silent.
                var r: Result?
                do {
                    r = try await self.runIngest(fileAt: origin, parentVersion: parentRef, memberByteURL: byteURL)
                } catch {
                    await self.derivationFailures?.record(
                        stage: "member.ingest", error: error,
                        filePath: origin.path)
                    KalsmritikoshLog.ingestion.error("Container member ingest failed for \(origin.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
                }
                return ContainerProcessingCoordinator.MemberIngestOutcome(
                    childSourceVersionID: r?.sourceVersionID, contentHash: r?.fileRecord.contentHash, detectedType: r?.fileRecord.sourceType)
            }
            }
        }

        // HOST-8c — an iOS backup's Manifest.db expands its VIRTUAL TREE: every file
        // inside is ingested under the path it had on the device
        // (`HomeDomain/Library/SMS/sms.db`) instead of its SHA-1 name, through this
        // same pipeline, with the archiveMember relation and a per-member
        // disposition recorded. Additive and type-scoped: no other source type can
        // reach this branch, and the container branch above is untouched. The
        // bundle root is the manifest's own directory — the folder holding the
        // two-hex subdirectories.
        if !isMember, type == .extractionManifest, let backupCoordinator {
            let ctx = ContainerTraversalContext.root(sourceVersionID: handle.sourceVersionID,
                                                     containerHash: handle.contentHash)
            await backupCoordinator.expand(
                manifestVersionID: handle.sourceVersionID, manifestURL: processURL,
                bundleRoot: url.deletingLastPathComponent(), context: ctx, now: Date()
            ) { [weak self] byteURL, origin, parentRef in
                guard let self else {
                    return ContainerProcessingCoordinator.MemberIngestOutcome(
                        childSourceVersionID: nil, contentHash: nil, detectedType: nil)
                }
                // P1.2 (F-4) — a container member, iOS-backup file or email
                // attachment that fails to ingest previously yielded nil with the
                // REASON discarded, and was recorded as childSourceVersionID: nil.
                // For a forensic tool that is the worst place to lose a reason: the
                // examiner cannot tell "not in the container" from "failed to
                // parse". Tolerated (one bad member must not abort the container)
                // but no longer silent.
                var r: Result?
                do {
                    r = try await self.runIngest(fileAt: origin, parentVersion: parentRef,
                                                  memberByteURL: byteURL)
                } catch {
                    await self.derivationFailures?.record(
                        stage: "member.ingest", error: error,
                        filePath: origin.path)
                    KalsmritikoshLog.ingestion.error("Container member ingest failed for \(origin.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
                }
                return ContainerProcessingCoordinator.MemberIngestOutcome(
                    childSourceVersionID: r?.sourceVersionID,
                    contentHash: r?.fileRecord.contentHash, detectedType: r?.fileRecord.sourceType)
            }
        }

        do {
            _ = try await custody?.record(CustodyEvent(fileID: fileRecord.id, kind: .acquired, detail: url.lastPathComponent))
            _ = try await custody?.record(CustodyEvent(fileID: fileRecord.id, kind: .hashComputed, detail: url.lastPathComponent, hash: handle.contentHash))
        } catch {
            KalsmritikoshLog.ingestion.error("Custody record failed for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
        }
        guard !perFileKOs.isEmpty else {
            // No usable content. A preserved-only / unsupported plugin is a real limitation; anything
            // else is an empty-but-complete text extraction (ready with zero units — NOT search-ready).
            // Never fabricate text for a source that produced none.
            if plugin.executionMode == .preservedOnly || result.extractionStatus == .unsupported {
                await advanceReadiness(handle.sourceVersionID, [
                    SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .unsupported, action: .markUnsupported)])
            } else if let doc = result.parsedDocument, let evidenceStore,
                      let unread = Self.pageAccountWithoutText(doc) {
                // Owner 2026-12-20 (OCR pack input 04) — a page or picture file with no readable text keeps the page
                // account its reader recorded ("Page 1 · No text detected"): the structural document (page count, the
                // outcome of every page, no invented text) is stored, and text extraction is partial with that reason —
                // never ready, never failed. The import receipt and the page-reading report read it from there.
                let parse = StructuralParse(doc: doc, parserName: result.pluginID, parserVersion: result.pluginVersion,
                                            sizeBytes: request.sizeBytes, startedAt: started)
                let receipt = await persistStructuralDoc(parse, url: url, store: evidenceStore, documentClass: docClass)
                // Format coverage D7 (2026-12-21): the reader finished — indexing is done too (nothing to index: ready with
                // zero units, never searchable), so the case list says "kept, but no text could be read" and not
                // "waiting to be read" forever.
                await advanceReadiness(handle.sourceVersionID, [
                    SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .partial, action: .partiallySatisfy,
                                                   completedUnits: 0, totalUnits: unread.pages, detail: unread.detail),
                    SourceReadinessDimensionUpdate(dimension: .indexing, state: .ready, action: .satisfy, completedUnits: 0, totalUnits: 0,
                                                   basis: SourceReadinessBasis(kind: .ftsIndex, identifier: handle.sourceVersionID.uuidString))])
                var updates: [SourceReadinessDimensionUpdate] = []
                if let receipt {
                    updates += Self.structuralReadinessUpdates(receipt).filter { $0.dimension != .structuralExtraction }
                    updates.append(SourceReadinessDimensionUpdate(dimension: .structuralExtraction, state: .partial, action: .partiallySatisfy,
                                                                  completedUnits: 0, totalUnits: unread.pages,
                                                                  basis: SourceReadinessBasis(kind: .parserRun, identifier: receipt.parserRunID.uuidString),
                                                                  detail: unread.detail))
                } else {
                    updates.append(SourceReadinessDimensionUpdate(dimension: .structuralExtraction, state: .failed,
                                                                  action: .fail, detail: "structural persistence failed"))
                }
                await advanceReadiness(handle.sourceVersionID, updates, producerID: "usf-m3.structural", producerVersion: result.pluginVersion)
            } else {
                await advanceReadiness(handle.sourceVersionID, [
                    SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .ready, action: .satisfy, completedUnits: 0, totalUnits: 0)])
            }
            return Result(fileRecord: fileRecord, object: cleaned, chunkCount: 0, entityCount: 0, eventCount: 0,
                          documentClass: docClass, invalidations: [],
                          logicalSourceID: handle.logicalSourceID, sourceVersionID: handle.sourceVersionID, intakeOutcome: handle.outcome)
        }

        // USF-M1 — the structural document (when the plugin produced one) flows into the SAME
        // committed-receipt persist + readiness path as before. Gated on evidenceStore so rigs
        // without the structural layer keep KO-content chunking (no behaviour change).
        let structural: StructuralParse? = (evidenceStore != nil) ? result.parsedDocument.map {
            StructuralParse(doc: $0, parserName: result.pluginID, parserVersion: result.pluginVersion,
                            sizeBytes: request.sizeBytes, startedAt: started)
        } : nil
        let allBlocks = structural?.doc.blocks ?? []
        let singleKO = perFileKOs.count == 1
        var tally = IngestTally(lastObject: perFileKOs[0])
        var blockOwnership: [(ko: KnowledgeObject.ID, blockIDs: [EvidenceBlock.ID])] = []

        for rawKO in perFileKOs {
            do {
                let koBlocks = Self.blocks(for: rawKO, from: allBlocks, singleKO: singleKO)
                try await ingestObject(rawKO, blocks: koBlocks, fileRecord: fileRecord, documentClass: docClass,
                                       sourceVersionID: handle.sourceVersionID, tally: &tally)
                if !koBlocks.isEmpty { blockOwnership.append((rawKO.id, koBlocks.map(\.id))) }
            } catch {
                KalsmritikoshLog.ingestion.error("Per-KO processing failed for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
            }
        }
        let totalChunks = tally.chunks, totalEntities = tally.entities, totalEvents = tally.events
        let allInvalidations = tally.invalidations
        let lastObject = tally.lastObject

        // USF-002.1 — a structural persist yields a COMMITTED receipt (nil on failure); readiness
        // advances structure/metadata/OCR only from it, and links blocks only on a real commit.
        var structuralReceipt: StructuralPersistenceReceipt? = nil
        var structuralAttempted = false
        if let structural, let evidenceStore, totalChunks > 0 {
            structuralAttempted = true
            structuralReceipt = await persistStructuralDoc(structural, url: url, store: evidenceStore,
                                                            owningObjectID: lastObject.id,
                                                            documentClass: docClass)
            if structuralReceipt != nil {
                for link in blockOwnership {
                    // P1.2 — THE most consequential tolerated failure on this
                    // path. linkBlocks is the single call that binds evidence
                    // blocks to their KnowledgeObject; if it fails silently,
                    // facts derived from those blocks cite evidence that cannot
                    // resolve, and the claim-evidence contract — the product's
                    // core promise — breaks with nothing recording it.
                    //
                    // Recorded rather than propagated because the blocks and the
                    // KO both already exist and are correct; what is lost is the
                    // link, which the report must be able to name so a
                    // re-link can be targeted.
                    do {
                        try await evidenceStore.linkBlocks(link.blockIDs, toObject: link.ko, at: Date())
                    } catch {
                        await derivationFailures?.record(
                            stage: "evidence.linkBlocks", error: error,
                            knowledgeObjectID: link.ko, filePath: url.path,
                            detectedType: type.rawValue)
                        KalsmritikoshLog.ingestion.error("linkBlocks failed (\(link.blockIDs.count, privacy: .public) blocks) for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
                    }
                }
            }
        }

        // USF-002.1 — advance readiness from DURABLE state ONLY. Text + indexing come from the exact
        // per-version FTS coverage (reconstructed from persisted chunks — never a shared counter that
        // includes a child attachment's chunks). Structure/metadata/OCR come from the COMMITTED
        // structural receipt; a persistence failure marks structure FAILED rather than letting the
        // in-memory parser result claim readiness. Structure is ready only when the parser reported
        // complete AND every substantive block is located.
        if let readiness {
            let svid = handle.sourceVersionID
            await advanceSearchReadiness(svid, readiness: readiness)

            // USF-010 — parser-produced dimensions carry the EXACT parser version as producer version so a
            // later parser upgrade can detect this structure as stale and reprocess only what changed.
            var structuralUpdates: [SourceReadinessDimensionUpdate] = []
            if let r = structuralReceipt {
                structuralUpdates = Self.structuralReadinessUpdates(r)
            } else if structuralAttempted {
                structuralUpdates.append(SourceReadinessDimensionUpdate(dimension: .structuralExtraction, state: .failed,
                                                                        action: .fail, detail: "structural persistence failed"))
            }
            if !structuralUpdates.isEmpty {
                await advanceReadiness(svid, structuralUpdates, producerID: "usf-m3.structural", producerVersion: result.pluginVersion)
            }
        }

        return Result(fileRecord: fileRecord, object: lastObject, chunkCount: totalChunks, entityCount: totalEntities,
                      eventCount: totalEvents, documentClass: docClass, invalidations: allInvalidations,
                      logicalSourceID: handle.logicalSourceID, sourceVersionID: handle.sourceVersionID, intakeOutcome: handle.outcome)
    }

    /// F01 — the bounded-memory path for a file above `memoryBudget.streamAboveBytes` whose loader
    /// can stream. Records arrive in `memoryBudget.batch`-sized batches and each object is committed
    /// (KO + chunks + FTS) through the same per-KO pipeline before the next batch is read, so the
    /// resident set is one batch, not the file. Structure runs only when the plugin's structural parser
    /// is bounded by design (its memory does not grow with the file); its blocks are then linked to
    /// the streamed records by their record keys, exactly as on the whole-file path. Otherwise
    /// structure is recorded as blocked by a resource limit with the reason, never claimed. A failure
    /// mid-stream keeps every record already committed and reports text as partial.
    private func ingestStreaming(_ streamer: any StreamingIngestor, plugin: any UniversalParserPlugin,
                                 request: UniversalParserRequest,
                                 handle: SourceIntakeHandle, fileRecord: FileRecord, url: URL, processURL: URL,
                                 type: SourceType, resuming: Bool = false,
                                 skip: (IngestAttemptsRepository.Status, String, String) -> Result) async -> Result {
        let svid = handle.sourceVersionID
        let started = Date()
        if !resuming {
            do {
                _ = try await custody?.record(CustodyEvent(fileID: fileRecord.id, kind: .acquired, detail: url.lastPathComponent))
                _ = try await custody?.record(CustodyEvent(fileID: fileRecord.id, kind: .hashComputed, detail: url.lastPathComponent, hash: handle.contentHash))
            } catch {
                KalsmritikoshLog.ingestion.error("Custody record failed for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
            }
        }
        // F01/F15 — every record's outcome is durable (v139): attempting → committed | failed.
        let outcomes = upgradeDatabase.map(StreamRecordOutcomeRepository.init(database:))
        var failedRecords = 0, alreadyCommitted = 0
        var bookkeeping = StreamBookkeeping()

        var tally: IngestTally? = nil
        var docClass: DocumentClass = .other
        var records = 0, batches = 0
        defer {
            bookkeeping.records = records
            bookkeeping.retainedInvalidations = tally?.invalidations.count ?? 0
            lastStreamBookkeeping = bookkeeping
        }
        // Only the keys block ownership is decided by, per committed record — never the content. With a
        // durable outcome ledger they live in its rows (bounded memory); this list is the fallback only.
        var ownership: [(id: KnowledgeObject.ID, keys: [String: AnyCodable])] = []
        var streamError: Error? = nil
        // Speed PERF-26 (owner 2026-11-23) — not tested yet: the positions already committed (a resume over the same
        // bytes) are read ONCE; each record is checked against that set instead of one query per record. A first import
        // has none and skips the per-record query entirely.
        var committedBefore: Set<Int> = []
        var checkEachRecord = false
        do { committedBefore = Set(try await outcomes?.committedPositions(sourceVersionID: svid) ?? []) } catch {
            KalsmritikoshLog.ingestion.error("Stream resume: committed positions not read; each record is checked: \(String(describing: error), privacy: .public)")
            checkEachRecord = true
        }
        do {
            let budget = memoryBudget.batch
            try await streamer.streamRecords(fileAt: processURL, type: type, budget: budget) { batch in
                batches += 1
                bookkeeping.maxBatchObjects = max(bookkeeping.maxBatchObjects, batch.count)
                bookkeeping.maxBatchContentBytes = max(bookkeeping.maxBatchContentBytes,
                                                       batch.reduce(0) { $0 + $1.content.utf8.count })
                for raw in batch {
                    var ko = Self.rebindingSourceFile(raw, to: url)
                    // The document class comes from the first record, as on the whole-file path.
                    if tally == nil {
                        docClass = classifier.classify(ContentDecoder().decode(cleaner.clean(ko)))
                        tally = IngestTally(lastObject: ko)
                    }
                    let position = records
                    records += 1
                    // A retry over the same acquired bytes meets the same record at the same position:
                    // a committed record is not written twice.
                    if committedBefore.contains(position) {
                        alreadyCommitted += 1
                        continue
                    }
                    if checkEachRecord, let outcomes, try await outcomes.outcome(sourceVersionID: svid, position: position)?.state == .committed {
                        alreadyCommitted += 1
                        continue
                    }
                    let keys = ko.metadata.filter { Self.ownershipKeys.contains($0.key) }
                    // A record above the per-record budget is not processed: recorded as failed with the
                    // reason (custody kept) — raise the budget and retry to commit it.
                    let size = ko.content.utf8.count
                    // W2-8 — with "Very large items" on, keep the record by byte range instead: its first
                    // budget's worth of text is committed with the exact range and an explicit partial mark.
                    if size > budget.maxRecordBytes, ProductModuleFlags.isEnabled(.byteRangeItems),
                       let head = LargeItemRange.head(of: ko.content, maxBytes: budget.maxRecordBytes) {
                        var meta = ko.metadata
                        meta["byteRangeStart"] = AnyCodable(.int(0))
                        meta["byteRangeEnd"] = AnyCodable(.int(Int64(head.utf8.count)))
                        meta["recordTotalBytes"] = AnyCodable(.int(Int64(size)))
                        meta["partialReason"] = AnyCodable(.string(
                            "Only bytes 0–\(head.utf8.count) of \(size) are indexed (per-record budget \(budget.maxRecordBytes)); the whole item is kept with custody."))
                        ko = KnowledgeObject(id: ko.id, sourceFile: ko.sourceFile, sourceType: ko.sourceType, content: head,
                                             metadata: meta, entities: ko.entities, events: ko.events,
                                             relationships: ko.relationships, summaries: ko.summaries,
                                             confidence: ko.confidence, createdAt: ko.createdAt, updatedAt: ko.updatedAt)
                    }
                    if ko.content.utf8.count > budget.maxRecordBytes {
                        failedRecords += 1; bookkeeping.oversizedRecords += 1
                        try? await outcomes?.beginAttempt(sourceVersionID: svid, position: position, objectID: ko.id, at: Date())
                        try? await outcomes?.fail(sourceVersionID: svid, position: position,
                                                  reason: "record of \(size) bytes exceeds the \(budget.maxRecordBytes)-byte per-record budget",
                                                  at: Date())
                        continue
                    }
                    do {
                        // Durable BEFORE any write: rolls back a previous half-written attempt of this record.
                        try await outcomes?.beginAttempt(sourceVersionID: svid, position: position, objectID: ko.id, at: Date())
                        var t = tally ?? IngestTally(lastObject: ko)
                        try await ingestObject(ko, blocks: [], fileRecord: fileRecord, documentClass: docClass,
                                               sourceVersionID: svid, tally: &t)
                        tally = t
                        if let outcomes {
                            try await outcomes.commit(sourceVersionID: svid, position: position, objectID: ko.id,
                                                      ownershipKeys: keys, at: Date())
                        } else {
                            ownership.append((ko.id, keys))
                            bookkeeping.maxInMemoryOwnership = max(bookkeeping.maxInMemoryOwnership, ownership.count)
                        }
                    } catch {
                        failedRecords += 1
                        try? await outcomes?.fail(sourceVersionID: svid, position: position,
                                                  reason: Self.failureReason(error), at: Date())
                        await derivationFailures?.record(stage: "stream.record", error: error, knowledgeObjectID: ko.id,
                                                         filePath: url.path, detectedType: type.rawValue)
                        KalsmritikoshLog.ingestion.error("Streamed record \(position, privacy: .public) failed for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
                    }
                }
            }
        } catch {
            streamError = error
            KalsmritikoshLog.ingestion.error("Streamed ingest stopped for \(url.lastPathComponent, privacy: .private) after \(records, privacy: .public) records: \(String(describing: error), privacy: .public)")
        }
        await pipelineMetrics?.record(.parse, seconds: Date().timeIntervalSince(started))
        if tally == nil, alreadyCommitted > 0 {
            tally = IngestTally(lastObject: KnowledgeObject(sourceFile: url, sourceType: type, content: ""))
        }

        guard let tally else {
            // Nothing was read. A loader failure is a parser failure (custody kept, retriable).
            if let streamError {
                await advanceReadiness(svid, [
                    SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .failed, action: .fail,
                                                   detail: String(describing: streamError).prefix(120).description)])
                return skip(.failed, "parser", String(describing: streamError).prefix(300).description)
            }
            await advanceReadiness(svid, [
                SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .ready, action: .satisfy, completedUnits: 0, totalUnits: 0)])
            return Result(fileRecord: fileRecord, object: KnowledgeObject(sourceFile: url, sourceType: type, content: ""),
                          chunkCount: 0, entityCount: 0, eventCount: 0, documentClass: .other, invalidations: [],
                          logicalSourceID: handle.logicalSourceID, sourceVersionID: svid, intakeOutcome: handle.outcome)
        }

        // Bounded structure: parse, commit once, link blocks to the streamed records by record key.
        var structuralReceipt: StructuralPersistenceReceipt? = nil
        var structuralAttempted = false
        let structureExists = (try? await upgradeDatabase?.query(
            "SELECT document_id FROM source_versions WHERE id = ?;", [.uuid(svid)]).first?.uuid(0)) ?? nil
        if structureExists != nil, let evidenceStore {
            // A retry over a version whose structure is committed: link the newly committed records only.
            let blocks = (try? await evidenceStore.blocks(forVersion: svid)) ?? []
            await linkStreamedOwnership(svid, blocks: blocks, fallback: ownership, url: url, store: evidenceStore)
        } else if streamError == nil, tally.chunks > 0, plugin.capabilities.producesStructure, let evidenceStore,
           let adapter = plugin as? ExistingParserPluginAdapter {
            do {
                if let doc = try await adapter.parseBoundedStructure(request) {
                    structuralAttempted = true
                    let parse = StructuralParse(doc: doc, parserName: plugin.pluginID, parserVersion: plugin.pluginVersion,
                                                sizeBytes: handle.sizeBytes, startedAt: started)
                    structuralReceipt = await persistStructuralDoc(parse, url: url, store: evidenceStore,
                                                                   owningObjectID: tally.lastObject.id, documentClass: docClass)
                    if structuralReceipt != nil {
                        await linkStreamedOwnership(svid, blocks: doc.blocks, fallback: ownership, url: url, store: evidenceStore)
                    }
                }
            } catch {
                structuralAttempted = true
                KalsmritikoshLog.ingestion.error("Bounded structural parse failed for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
            }
        }

        if let readiness {
            // ONE decision for text: complete only when every discovered record is committed. (Setting it
            // ready and then partial was an illegal transition, so a stopped stream used to read as ready.)
            var incomplete: String? = nil
            if let streamError {
                incomplete = "stream stopped after \(records) records: " + String(describing: streamError).prefix(120)
            } else if let outcomes, let counts = try? await outcomes.counts(sourceVersionID: svid),
                      let failed = counts[.failed], failed > 0 || (counts[.attempting] ?? 0) > 0 {
                let reason = (try? await outcomes.firstFailureReason(sourceVersionID: svid)) ?? nil
                incomplete = "\(failed) of \(records) streamed records failed to commit"
                    + (reason.map { " (first: \($0.prefix(120)))" } ?? "") + " — retry to commit them"
            } else if failedRecords > 0 {
                incomplete = "\(failedRecords) of \(records) streamed records failed to commit"
            }
            await advanceSearchReadiness(svid, readiness: readiness, incomplete: incomplete)
            if let r = structuralReceipt {
                await advanceReadiness(svid, Self.structuralReadinessUpdates(r),
                                       producerID: "usf-m3.structural", producerVersion: plugin.pluginVersion)
            } else if structuralAttempted {
                await advanceReadiness(svid, [
                    SourceReadinessDimensionUpdate(dimension: .structuralExtraction, state: .failed, action: .fail,
                                                   detail: "structural persistence failed")],
                    producerID: "usf-m3.structural", producerVersion: plugin.pluginVersion)
            } else if plugin.capabilities.producesStructure, evidenceStore != nil {
                await advanceReadiness(svid, [
                    SourceReadinessDimensionUpdate(
                        dimension: .structuralExtraction, state: .blocked, action: .block, condition: .resourceLimit,
                        detail: "\(handle.sizeBytes)-byte file ingested as \(records) records in \(batches) bounded batches; "
                            + "whole-document structure exceeds the \(memoryBudget.streamAboveBytes)-byte in-memory budget")],
                    producerID: "usf-m3.structural", producerVersion: plugin.pluginVersion)
            }
        }

        var result = Result(fileRecord: fileRecord, object: tally.lastObject, chunkCount: tally.chunks,
                            entityCount: tally.entities, eventCount: tally.events, documentClass: docClass,
                            invalidations: tally.invalidations, logicalSourceID: handle.logicalSourceID,
                            sourceVersionID: svid, intakeOutcome: handle.outcome)
        if let streamError {
            result.processingStatus = .failed
            result.processingStage = "parser-stream"
            result.processingDetail = "partial: \(records) records committed before " + String(describing: streamError).prefix(200)
        }
        return result
    }

    /// F04 — the resumable loader for a type, when this coordinator keeps durable cursors and evidence.
    private func resumableLoader(_ plugin: any UniversalParserPlugin, _ type: SourceType) -> (any ResumableStreamingIngestor)? {
        guard upgradeDatabase != nil, evidenceStore != nil,
              let loader = (plugin as? ExistingParserPluginAdapter)?.streamingLoader(for: type) as? any ResumableStreamingIngestor,
              loader.resumes(type: type) else { return nil }
        return loader
    }

    /// F04/F05 — the resumable record path. One run processes at most `memoryBudget.resumable.unitsPerRun`
    /// units. Each record commits in two steps: its object (KO + chunks + FTS, with block lineage), then ONE
    /// savepoint holding its evidence blocks (deterministic ids), their ownership, the scope's continuation
    /// cursor and the record's `committed` outcome. So the cursor never runs ahead of committed evidence, and
    /// an interruption can only leave the record `attempting` — the next run rolls its object back and redoes
    /// it from the same cursor. A record that fails stops the run at that record (the cursor stays before it,
    /// so the retry is exact). Deferred units are counted per scope and keep text and structure partial; a
    /// later run (`resumeStreamedIngest`, or a structural upgrade) continues over the EXACT acquired bytes.
    private func ingestResumable(_ loader: any ResumableStreamingIngestor, plugin: any UniversalParserPlugin,
                                 handle: SourceIntakeHandle, fileRecord: FileRecord, url: URL, processURL: URL,
                                 type: SourceType, resuming: Bool = false,
                                 skip: (IngestAttemptsRepository.Status, String, String) -> Result) async -> Result {
        await withSourceLease(handle.sourceVersionID) {
            await ingestResumableLeased(loader, plugin: plugin, handle: handle, fileRecord: fileRecord, url: url,
                                        processURL: processURL, type: type, resuming: resuming, skip: skip)
        }
    }

    private func ingestResumableLeased(_ loader: any ResumableStreamingIngestor, plugin: any UniversalParserPlugin,
                                       handle: SourceIntakeHandle, fileRecord: FileRecord, url: URL, processURL: URL,
                                       type: SourceType, resuming: Bool,
                                       skip: (IngestAttemptsRepository.Status, String, String) -> Result) async -> Result {
        let svid = handle.sourceVersionID
        let started = Date()
        guard let db = upgradeDatabase, let evidenceStore else {
            return skip(.failed, "parser", "resumable ingest needs the upgrade database and evidence store")
        }
        if !resuming {
            do {
                _ = try await custody?.record(CustodyEvent(fileID: fileRecord.id, kind: .acquired, detail: url.lastPathComponent))
                _ = try await custody?.record(CustodyEvent(fileID: fileRecord.id, kind: .hashComputed, detail: url.lastPathComponent, hash: handle.contentHash))
            } catch {
                KalsmritikoshLog.ingestion.error("Custody record failed for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
            }
        }
        let outcomes = StreamRecordOutcomeRepository(database: db)
        let cursors = StreamCursorRepository(database: db)
        let budget = memoryBudget.resumable
        let maxRecordBytes = memoryBudget.batch.maxRecordBytes
        let parserID = plugin.pluginID, parserVersion = plugin.pluginVersion
        let runID = UUID()
        var bookkeeping = StreamBookkeeping()
        var tally: IngestTally? = nil
        var docClass: DocumentClass = .other
        var records = 0, committedThisRun = 0
        var stopReason: String? = nil
        var streamError: Error? = nil
        defer {
            bookkeeping.records = records
            bookkeeping.retainedInvalidations = tally?.invalidations.count ?? 0
            lastStreamBookkeeping = bookkeeping
        }

        // The version's ONE document: the attached one, else a deterministic id for its first attach.
        let attached = (try? await db.query("SELECT document_id FROM source_versions WHERE id = ?;", [.uuid(svid)]).first?.uuid(0)) ?? nil
        let documentID = attached ?? StreamedEvidence.blockID(sourceVersionID: svid, identity: "\u{1F}document")
        func block(_ e: StreamedEvidence) -> EvidenceBlock {
            EvidenceBlock(id: StreamedEvidence.blockID(sourceVersionID: svid, identity: e.identity), documentID: documentID,
                          sourceVersionID: svid, ordinal: e.ordinal, kind: e.kind, rawText: e.rawText,
                          locator: e.locator, attributes: e.attributes)
        }
        let resume = Dictionary(((try? await cursors.states(sourceVersionID: svid)) ?? []).compactMap { s in
            s.cursor.map { (s.scope, $0) } }, uniquingKeysWith: { a, _ in a })

        do {
            let totals = try await loader.streamResumable(fileAt: processURL, type: type, budget: budget, resume: resume) { rec in
                records += 1
                let ko = Self.rebindingSourceFile(rec.object, to: url)
                let size = ko.content.utf8.count
                bookkeeping.maxBatchObjects = max(bookkeeping.maxBatchObjects, 1)
                bookkeeping.maxBatchContentBytes = max(bookkeeping.maxBatchContentBytes, size)
                if tally == nil {
                    docClass = classifier.classify(ContentDecoder().decode(cleaner.clean(ko)))
                    tally = IngestTally(lastObject: ko)
                }
                if size > maxRecordBytes {
                    bookkeeping.oversizedRecords += 1
                    let reason = "record of \(size) bytes exceeds the \(maxRecordBytes)-byte per-record budget"
                    try? await outcomes.beginAttempt(sourceVersionID: svid, position: rec.position, objectID: ko.id, at: Date())
                    try? await outcomes.fail(sourceVersionID: svid, position: rec.position, reason: reason, at: Date())
                    stopReason = reason
                    return false
                }
                let owned = rec.evidence.map(block)
                let all = rec.scopeEvidence.map(block) + owned
                do {
                    // Durable BEFORE any write: rolls back a previous half-written attempt of this record.
                    try await outcomes.beginAttempt(sourceVersionID: svid, position: rec.position, objectID: ko.id, at: Date())
                    var t = tally ?? IngestTally(lastObject: ko)
                    try await ingestObject(ko, blocks: owned, fileRecord: fileRecord, documentClass: docClass,
                                           sourceVersionID: svid, tally: &t)
                    tally = t
                    let page = ParsedDocument(id: documentID, logicalSourceID: handle.logicalSourceID, sourceVersionID: svid,
                                              filename: handle.filename, detectedType: type, mimeType: handle.mimeType,
                                              contentHash: handle.contentHash, blocks: all, extractionStatus: .partial)
                    let keys = ko.metadata.filter { Self.ownershipKeys.contains($0.key) }
                    let now = Date(), size = handle.sizeBytes, ownedIDs = owned.map(\.id)
                    try await db.withSavepoint("stream_resume_commit") { db in
                        try EvidenceStore.appendStreamedEvidence(db, document: page, parser: parserID, parserVersion: parserVersion,
                                                                 runID: runID, runStartedAt: started, sizeBytes: size, blocks: all,
                                                                 owner: ko.id, owned: ownedIDs, at: now)
                        try StreamCursorRepository.advance(db, sourceVersionID: svid, scope: rec.scope, scopeIndex: rec.scopeIndex,
                                                           cursor: rec.cursorAfter, processed: rec.unitsAfter, at: now)
                        try StreamRecordOutcomeRepository.commit(db, sourceVersionID: svid, position: rec.position, objectID: ko.id,
                                                                 ownershipKeys: keys, at: now)
                    }
                    committedThisRun += 1
                    await sourceWorkHook?(.recordCommitted(svid, position: rec.position))
                    // Additive, best-effort derivations from the committed blocks (as persistStructuralDoc does).
                    if let assertions {
                        await deriveAssertions(from: page, sourceVersionID: svid, extractorVersion: parserVersion, into: assertions)
                    }
                    if let genericFacts {
                        await deriveGenericFacts(from: page, url: url, into: genericFacts, owningObjectID: ko.id, documentClass: docClass)
                    }
                    return true
                } catch {
                    try? await outcomes.fail(sourceVersionID: svid, position: rec.position, reason: Self.failureReason(error), at: Date())
                    stopReason = Self.failureReason(error)
                    await derivationFailures?.record(stage: "stream.record", error: error, knowledgeObjectID: ko.id,
                                                     filePath: url.path, detectedType: type.rawValue)
                    KalsmritikoshLog.ingestion.error("Resumable record \(rec.position, privacy: .public) failed for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
                    return false
                }
            }
            try await cursors.recordDiscovered(sourceVersionID: svid, totals, at: Date())
        } catch {
            streamError = error
            KalsmritikoshLog.ingestion.error("Resumable ingest stopped for \(url.lastPathComponent, privacy: .private) after \(records, privacy: .public) records: \(String(describing: error), privacy: .public)")
        }
        await pipelineMetrics?.record(.parse, seconds: Date().timeIntervalSince(started))

        let coverage = (try? await cursors.coverage(sourceVersionID: svid)) ?? nil
        if tally == nil, (coverage?.processed ?? 0) > 0 {
            tally = IngestTally(lastObject: KnowledgeObject(sourceFile: url, sourceType: type, content: ""))
        }
        guard let tally else {
            if let streamError {
                await advanceReadiness(svid, [
                    SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .failed, action: .fail,
                                                   detail: String(describing: streamError).prefix(120).description)])
                return skip(.failed, "parser", String(describing: streamError).prefix(300).description)
            }
            await advanceReadiness(svid, [
                SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .ready, action: .satisfy, completedUnits: 0, totalUnits: 0)])
            return Result(fileRecord: fileRecord, object: KnowledgeObject(sourceFile: url, sourceType: type, content: ""),
                          chunkCount: 0, entityCount: 0, eventCount: 0, documentClass: .other, invalidations: [],
                          logicalSourceID: handle.logicalSourceID, sourceVersionID: svid, intakeOutcome: handle.outcome)
        }

        // ONE decision for text and structure, from durable state: complete only when every discovered unit
        // is committed and no record is failed or interrupted.
        var incomplete = await resumableIncompleteDetail(svid, noun: loader.unitNoun, perRun: budget.unitsPerRun)
        if let streamError {
            let p = coverage.map { " (\($0.processed) of \($0.discovered) \(loader.unitNoun) committed)" } ?? ""
            incomplete = "stream stopped after \(records) records\(p): " + String(describing: streamError).prefix(120)
        } else if incomplete == nil, let stopReason {
            incomplete = "stopped at a record that failed to commit: \(stopReason.prefix(120)) — retry to continue"
        }
        let complete = incomplete == nil
        try? await evidenceStore.finishStreamedRun(sourceVersionID: svid, runID: runID, complete: complete, at: Date())
        if let readiness {
            await advanceSearchReadiness(svid, readiness: readiness, incomplete: incomplete)
            if let live = try? await evidenceStore.liveStructuralCounts(forVersion: svid), live.substantive > 0 {
                let basis = SourceReadinessBasis(kind: .sourceDocument, identifier: documentID.uuidString)
                let ready = complete && live.located == live.substantive
                await advanceReadiness(svid, [
                    SourceReadinessDimensionUpdate(dimension: .metadataExtraction, state: .ready, action: .satisfy, basis: basis),
                    SourceReadinessDimensionUpdate(dimension: .structuralExtraction, state: ready ? .ready : .partial,
                                                   action: ready ? .satisfy : .partiallySatisfy,
                                                   completedUnits: live.located, totalUnits: live.substantive, basis: basis,
                                                   detail: incomplete)],
                    producerID: "usf-m3.structural", producerVersion: parserVersion)
            }
        }

        var result = Result(fileRecord: fileRecord, object: tally.lastObject, chunkCount: tally.chunks,
                            entityCount: tally.entities, eventCount: tally.events, documentClass: docClass,
                            invalidations: tally.invalidations, logicalSourceID: handle.logicalSourceID,
                            sourceVersionID: svid, intakeOutcome: handle.outcome)
        if let streamError {
            result.processingStatus = .failed
            result.processingStage = "parser-stream"
            result.processingDetail = "partial: " + String(describing: streamError).prefix(200)
        } else if let incomplete {
            result.processingDetail = "partial: " + incomplete.prefix(200)
        }
        return result
    }

    /// F04/F15 — why a streamed version is NOT complete, from durable state (nil when it is, or was never
    /// streamed): records that failed or were interrupted, and units deferred to a later run.
    private func resumableIncompleteDetail(_ svid: UUID, noun: String = "units", perRun: Int? = nil) async -> String? {
        guard let db = upgradeDatabase else { return nil }
        let outcomes = StreamRecordOutcomeRepository(database: db)
        var parts: [String] = []
        if let counts = try? await outcomes.counts(sourceVersionID: svid) {
            let unfinished = (counts[.failed] ?? 0) + (counts[.attempting] ?? 0)
            if unfinished > 0 {
                let reason = (try? await outcomes.firstFailureReason(sourceVersionID: svid)) ?? nil
                parts.append("\(unfinished) streamed record(s) failed to commit" + (reason.map { " (first: \($0.prefix(120)))" } ?? "")
                             + " — retry to commit them")
            }
        }
        if let c = try? await StreamCursorRepository(database: db).coverage(sourceVersionID: svid), c.deferred > 0 {
            let budget = perRun.map { " at the per-run budget of \($0)" } ?? ""
            parts.append("paused\(budget): \(c.processed) of \(c.discovered) \(noun) processed, \(c.deferred) deferred — resume to continue")
        }
        return parts.isEmpty ? nil : parts.joined(separator: "; ")
    }

    /// The metadata keys block ownership is decided by (`blocks(for:from:singleKO:)`).
    private static let ownershipKeys: Set<String> = [SQLiteRecordKey.metadataKey, "messageIndex", EmailLoader.threadMessagesMetaKey]

    /// Owner 2026-12-20 (OCR pack input 04) — the page account of a structural document that holds no text at all: the
    /// pages its reader recorded and the reason in plain words ("no text detected on page 1"). Nil when the document holds
    /// any text, records no page outcomes, or says it is complete (so only a page or picture file whose every page came
    /// back without text qualifies).
    nonisolated static func pageAccountWithoutText(_ doc: ParsedDocument) -> (pages: Int, detail: String)? {
        guard doc.extractionStatus != .complete,
              !doc.blocks.contains(where: { !$0.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return nil }
        let records = PageOutcomeLedger.records(fromMetadata: doc.metadata)
        guard !records.isEmpty else { return nil }
        var parts: [String] = []
        for outcome in PageReadingOutcome.allCases {
            let pages = records.filter { $0.outcome == outcome }.map(\.page).sorted()
            guard !pages.isEmpty else { continue }
            let label = outcome.label.prefix(1).lowercased() + outcome.label.dropFirst()
            parts.append("\(SourceReadingReport.pageList(pages)): \(label)")
        }
        return (records.count, parts.joined(separator: "; "))
    }

    /// Structure / metadata / OCR readiness from a COMMITTED structural receipt (USF-002.1).
    nonisolated static func structuralReadinessUpdates(_ r: StructuralPersistenceReceipt) -> [SourceReadinessDimensionUpdate] {
        let docBasis = SourceReadinessBasis(kind: .sourceDocument, identifier: r.sourceDocumentID.uuidString)
        let runBasis = SourceReadinessBasis(kind: .parserRun, identifier: r.parserRunID.uuidString)
        var updates = [SourceReadinessDimensionUpdate(dimension: .metadataExtraction, state: .ready,
                                                      action: .satisfy, basis: docBasis)]
        if r.substantiveBlockCount > 0 {
            let ready = r.isStructurallyComplete
            updates.append(SourceReadinessDimensionUpdate(
                dimension: .structuralExtraction, state: ready ? .ready : .partial,
                action: ready ? .satisfy : .partiallySatisfy,
                completedUnits: r.locatedSubstantiveBlockCount, totalUnits: r.substantiveBlockCount, basis: runBasis))
        }
        if r.ocrBlockCount > 0 {
            updates.append(SourceReadinessDimensionUpdate(dimension: .ocr, state: .ready, action: .satisfy,
                                                          applicability: .conditional,
                                                          completedUnits: r.ocrBlockCount, totalUnits: r.ocrBlockCount, basis: runBasis))
        }
        if let t = transcriptionReadinessUpdate(r, basis: runBasis) { updates.append(t) }
        return updates
    }

    /// Format coverage D8 (2026-12-21) — a recording's transcription readiness from its COMMITTED speech blocks: ready when
    /// every line was transcribed in a known language (the case's or the person's), partial when some were transcribed in
    /// this Mac's language only (the recording's language was not stated). As for OCR, ready = extraction done; the
    /// person's check and case use are the transcription review's (v237 tables). Nil when the receipt holds no speech.
    nonisolated static func transcriptionReadinessUpdate(_ r: StructuralPersistenceReceipt, basis: SourceReadinessBasis) -> SourceReadinessDimensionUpdate? {
        guard r.asrBlockCount > 0 else { return nil }
        let known = r.asrBlockCount - r.asrLanguageUnknownCount
        if r.asrLanguageUnknownCount == 0 {
            return SourceReadinessDimensionUpdate(dimension: .transcription, state: .ready, action: .satisfy, applicability: .required,
                                                  completedUnits: r.asrBlockCount, totalUnits: r.asrBlockCount, basis: basis)
        }
        return SourceReadinessDimensionUpdate(dimension: .transcription, state: .partial, action: .partiallySatisfy, applicability: .required,
                                              completedUnits: known, totalUnits: r.asrBlockCount, basis: basis,
                                              detail: "transcribed in this Mac's language; the recording's language was not stated")
    }

    /// Search dimensions (loader-produced) from the exact per-version FTS coverage — default
    /// pipeline producer. Shared by the whole-file and streamed paths.
    /// F01 — link a streamed version's structural blocks to the records that own them, reading the
    /// committed records' ownership keys from the durable outcome rows page by page (bounded memory;
    /// idempotent — linking is INSERT OR IGNORE, so a retry links only what is new).
    private func linkStreamedOwnership(_ svid: UUID, blocks: [EvidenceBlock],
                                       fallback: [(id: KnowledgeObject.ID, keys: [String: AnyCodable])],
                                       url: URL, store: EvidenceStore) async {
        guard !blocks.isEmpty else { return }
        func link(_ id: UUID, _ keys: [String: AnyCodable], singleKO: Bool) async {
            let stub = KnowledgeObject(id: id, sourceFile: url, sourceType: .unknown, content: "", metadata: keys)
            let blockIDs = Self.blocks(for: stub, from: blocks, singleKO: singleKO).map(\.id)
            guard !blockIDs.isEmpty else { return }
            do { try await store.linkBlocks(blockIDs, toObject: id, at: Date()) }
            catch {
                await derivationFailures?.record(stage: "evidence.linkBlocks", error: error, knowledgeObjectID: id,
                                                 filePath: url.path, detectedType: nil)
                KalsmritikoshLog.ingestion.error("linkBlocks failed (\(blockIDs.count, privacy: .public) blocks) for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
            }
        }
        guard let db = upgradeDatabase else {
            for (id, keys) in fallback { await link(id, keys, singleKO: fallback.count == 1) }
            return
        }
        let repo = StreamRecordOutcomeRepository(database: db)
        let committed = (try? await repo.counts(sourceVersionID: svid))?[.committed] ?? 0
        var after = -1
        while let page = try? await repo.page(sourceVersionID: svid, afterPosition: after, limit: 256, state: .committed),
              let last = page.last {
            for o in page { if let id = o.objectID { await link(id, o.ownershipKeys, singleKO: committed == 1) } }
            after = last.position
        }
    }

    /// F01/F15 — the durable outcome of every record of a streamed version, in stream order.
    public func streamRecordOutcomes(sourceVersionID svid: UUID) async throws -> [StreamRecordOutcome] {
        guard let db = upgradeDatabase else { return [] }
        let repo = StreamRecordOutcomeRepository(database: db)
        var out: [StreamRecordOutcome] = [], after = -1
        while case let page = try await repo.page(sourceVersionID: svid, afterPosition: after, limit: 512), let last = page.last {
            out += page; after = last.position
        }
        return out
    }

    /// F01/F15 — retry a streamed version: re-stream its EXACT acquired bytes (byte resolver) and commit
    /// only the records that are not committed yet. F04 — for a resumable loader this is the continuation:
    /// the walk resumes from each scope's durable cursor for another run's budget. A record whose previous attempt failed or was
    /// interrupted has that attempt's object rolled back first, so nothing is duplicated. Structure that
    /// is already committed is kept; the newly committed records are linked to it.
    public func resumeStreamedIngest(sourceVersionID svid: UUID) async throws {
        try await withSourceLease(svid) { try await resumeStreamedIngestLeased(sourceVersionID: svid) }
    }

    private func resumeStreamedIngestLeased(sourceVersionID svid: UUID) async throws {
        guard let byteResolver, let db = upgradeDatabase else {
            throw SourceUpgradeError.missingDependency("upgrades not configured: cannot resume a streamed ingest")
        }
        guard let row = try await db.query("""
            SELECT logical_source_id, content_hash, detected_type, size_bytes, filename, declared_extension, mime_type,
                   detection_basis, custody_mode, preservation_status, vault_address
              FROM source_versions WHERE id = ? LIMIT 1;
            """, [.uuid(svid)]).first, let logical = row.uuid(0), let hash = row.string(1) else {
            throw SourceUpgradeError.sourceVersionMissing(svid)
        }
        let type = SourceType(rawValue: row.string(2) ?? "") ?? .unknown
        let size = row.int(3) ?? 0
        let resolved = try await byteResolver.resolve(sourceVersionID: svid, at: Date())
        defer { SecureStaging.remove(resolved.cleanupDirectory) }   // ALCOA ALC-15
        let plugin = try universalExecutor.registry.resolve(type)
        guard let streamer = (plugin as? ExistingParserPluginAdapter)?.streamingLoader(for: type) else {
            throw SourceUpgradeError.policyBlocked("\(type.rawValue) is not ingested as a stream; nothing to resume")
        }
        let handle = SourceIntakeHandle(
            occurrenceFileID: logical, logicalSourceID: logical, sourceVersionID: svid, outcome: .newVersion,
            filename: row.string(4) ?? resolved.identityURL.lastPathComponent, declaredExtension: row.string(5) ?? "",
            detectedType: type, mimeType: row.string(6),
            detectionBasis: SourceDetectionBasis(rawValue: row.string(7) ?? "") ?? .unknown, contentHash: hash,
            sizeBytes: size, custodyMode: SourceCustodyMode(rawValue: row.string(8) ?? "") ?? .referenced,
            preservationStatus: SourcePreservationStatus(rawValue: row.string(9) ?? "") ?? .referenceRecorded,
            vaultAddress: row.string(10))
        let fileRecord = FileRecord(id: logical, url: resolved.identityURL, sourceType: type, sizeBytes: size,
                                    modifiedAt: Date(), ingestedAt: Date(), contentHash: hash, aliasOf: nil, availability: .available)
        let request = UniversalParserRequest(
            originalURL: resolved.identityURL, processingSnapshotURL: resolved.snapshotURL, logicalSourceID: logical,
            sourceVersionID: svid, sourceType: type, contentHash: hash, sizeBytes: size, intent: .fullAvailable)
        let url = resolved.identityURL
        if let resumable = resumableLoader(plugin, type) {
            _ = await ingestResumable(resumable, plugin: plugin, handle: handle, fileRecord: fileRecord, url: url,
                                      processURL: resolved.snapshotURL, type: type, resuming: true,
                                      skip: { status, stage, detail in
                Result(fileRecord: fileRecord, object: KnowledgeObject(sourceFile: url, sourceType: type, content: ""),
                       chunkCount: 0, entityCount: 0, eventCount: 0, documentClass: .other, invalidations: [],
                       logicalSourceID: logical, sourceVersionID: svid, intakeOutcome: .newVersion,
                       processingStatus: status, processingStage: stage, processingDetail: detail)
            })
            return
        }
        _ = await ingestStreaming(streamer, plugin: plugin, request: request, handle: handle, fileRecord: fileRecord,
                                  url: url, processURL: resolved.snapshotURL, type: type, resuming: true,
                                  skip: { status, stage, detail in
            Result(fileRecord: fileRecord, object: KnowledgeObject(sourceFile: url, sourceType: type, content: ""),
                   chunkCount: 0, entityCount: 0, eventCount: 0, documentClass: .other, invalidations: [],
                   logicalSourceID: logical, sourceVersionID: svid, intakeOutcome: .newVersion,
                   processingStatus: status, processingStage: stage, processingDetail: detail)
        })
    }

    private func advanceSearchReadiness(_ svid: UUID, readiness: SourceReadinessRepository, incomplete: String? = nil) async {
        var searchUpdates: [SourceReadinessDimensionUpdate] = []
        let coverage = (try? await readiness.ftsCoverage(sourceVersionID: svid)) ?? (eligible: 0, indexed: 0)
        if let incomplete {
            // Committed records stay searchable; the text dimension says what was not read or committed.
            searchUpdates.append(SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .partial,
                                                                action: .partiallySatisfy, detail: incomplete))
            if coverage.eligible > 0 {
                let fullyIndexed = coverage.indexed == coverage.eligible
                searchUpdates.append(SourceReadinessDimensionUpdate(dimension: .indexing, state: fullyIndexed ? .ready : .partial,
                                                                    action: fullyIndexed ? .satisfy : .partiallySatisfy,
                                                                    completedUnits: coverage.indexed, totalUnits: coverage.eligible,
                                                                    basis: SourceReadinessBasis(kind: .ftsIndex, identifier: svid.uuidString)))
            }
        } else if coverage.eligible > 0 {
            searchUpdates.append(SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .ready, action: .satisfy,
                                                                completedUnits: coverage.eligible, totalUnits: coverage.eligible))
            let fullyIndexed = coverage.indexed == coverage.eligible
            searchUpdates.append(SourceReadinessDimensionUpdate(dimension: .indexing, state: fullyIndexed ? .ready : .partial,
                                                                action: fullyIndexed ? .satisfy : .partiallySatisfy,
                                                                completedUnits: coverage.indexed, totalUnits: coverage.eligible,
                                                                basis: SourceReadinessBasis(kind: .ftsIndex, identifier: svid.uuidString)))
        } else {
            searchUpdates.append(SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .ready, action: .satisfy,
                                                                completedUnits: 0, totalUnits: 0))
        }
        await advanceReadiness(svid, searchUpdates)
    }

    /// Running totals for one file across its objects and the attachments they spawn.
    private struct IngestTally {
        var chunks = 0, entities = 0, events = 0
        /// Distinct subjects this file invalidated, capped. Every invalidation is ALSO delivered live
        /// on `invalidations` as each object commits; this list only summarises the file, so it is
        /// de-duplicated and bounded (F12) instead of growing with the record count.
        private(set) var invalidations: [SubjectInvalidation.Subject] = []
        private(set) var droppedInvalidations = 0
        private var seen = Set<SubjectInvalidation.Subject>()
        var lastObject: KnowledgeObject

        init(lastObject: KnowledgeObject) { self.lastObject = lastObject }

        static let maxRetainedInvalidations = 1024

        mutating func note(_ subjects: [SubjectInvalidation.Subject]) {
            for s in subjects where !seen.contains(s) {
                guard invalidations.count < Self.maxRetainedInvalidations else { droppedInvalidations += 1; continue }
                seen.insert(s); invalidations.append(s)
            }
        }
    }

    /// F01/F12 — high-water marks of the last streamed ingest's live structures (instrumentation,
    /// not a resident-memory measurement).
    public struct StreamBookkeeping: Sendable, Equatable {
        public var records = 0
        public var maxBatchObjects = 0
        public var maxBatchContentBytes = 0
        public var maxInMemoryOwnership = 0
        public var retainedInvalidations = 0
        public var oversizedRecords = 0
    }
    private(set) var lastStreamBookkeeping = StreamBookkeeping()
    public func streamBookkeeping() -> StreamBookkeeping { lastStreamBookkeeping }

    /// One object of a file through the per-KO pipeline, then its attachments. Shared by the
    /// whole-file and streamed paths so both commit an object identically.
    private func ingestObject(_ rawKO: KnowledgeObject, blocks koBlocks: [EvidenceBlock], fileRecord: FileRecord,
                              documentClass docClass: DocumentClass, sourceVersionID: UUID,
                              tally: inout IngestTally) async throws {
        let processed = try await processKnowledgeObject(rawKO, fileID: fileRecord.id, documentClass: docClass, blocks: koBlocks, sourceVersionID: sourceVersionID)
        tally.chunks += processed.chunkCount; tally.entities += processed.entityCount; tally.events += processed.eventCount
        tally.note(processed.invalidations)
        tally.lastObject = processed.object
        // Attachments — each ingested with THIS message's version as parent, so the
        // version relation is recorded (atomically, in intake) even if the child parse fails.
        // Format coverage D11 — the pictures inside an Office file (OfficeEmbeddedImages) are read the same way, with the
        // relation `embedded`.
        for (key, relation) in [(EmailLoader.attachmentURLsMetaKey, SourceRelationsRepository.Relation.attachment),
                                (OfficeEmbeddedImages.embeddedPartURLsMetaKey, .embedded)] {
            guard let value = processed.object.metadata[key], case .string(let json) = value.value else { continue }
            let attachParent = SourceParentReference(parentSourceVersionID: sourceVersionID, relation: relation)
            for attachmentURL in EmailLoader.decodeAttachmentURLs(from: json) {
                // P1.2 (F-4) — an email ATTACHMENT that fails to ingest
                // was silently absent, indistinguishable from an email
                // that had no attachment. Tolerated (one bad attachment
                // must not fail the email) but recorded.
                do {
                    let attachmentResult = try await runIngest(fileAt: attachmentURL, parentVersion: attachParent)
                    await sourceRelations?.record(parent: fileRecord.id, child: attachmentResult.fileRecord.id, relation: relation)
                    tally.chunks += attachmentResult.chunkCount; tally.entities += attachmentResult.entityCount; tally.events += attachmentResult.eventCount
                    tally.note(attachmentResult.invalidations)
                } catch {
                    await derivationFailures?.record(
                        stage: "attachment.ingest", error: error,
                        sourceVersionID: sourceVersionID,
                        filePath: attachmentURL.path)
                    KalsmritikoshLog.ingestion.error("Attachment ingest failed for \(attachmentURL.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
                }
            }
        }
    }

    private struct ProcessedKO: Sendable {
        let object: KnowledgeObject
        let chunkCount: Int
        let entityCount: Int
        let eventCount: Int
        let invalidations: [SubjectInvalidation.Subject]
    }

    /// Runs the per-KO half of the pipeline (chunk → entity merge → events
    /// → relationships → embeddings → invalidations). Called once per KO
    /// produced by `loader.ingestMany`, so an mbox file fans out through
    /// here once per message.
    private func processKnowledgeObject(
        _ rawObject: KnowledgeObject,
        fileID: UUID,
        documentClass docClass: DocumentClass,
        blocks: [EvidenceBlock] = [],
        sourceVersionID: UUID? = nil
    ) async throws -> ProcessedKO {
        var meta = rawObject.metadata
        meta["documentClass"] = AnyCodable(.string(docClass.rawValue))
        // G2-ENVIRONMENTS — let the format-specific environment lift
        // structural facts BEFORE generic entity / event extraction
        // runs. EmailDocumentEnvironment is the only one wired today;
        // future PDFDocumentEnvironment / SpreadsheetDocumentEnvironment
        // plug in the same way. Additive only — no fields are removed.
        for env in Self.documentEnvironments where env.recognizes(rawObject) {
            let extra = await env.extractStructuralMetadata(from: rawObject)
            for (k, v) in extra {
                meta[k] = v
            }
        }
        let object = KnowledgeObject(
            id: rawObject.id,
            sourceFile: rawObject.sourceFile,
            sourceType: rawObject.sourceType,
            content: rawObject.content,
            metadata: meta,
            entities: rawObject.entities,
            events: rawObject.events,
            relationships: rawObject.relationships,
            summaries: rawObject.summaries,
            confidence: rawObject.confidence,
            createdAt: rawObject.createdAt,
            updatedAt: .init()
        )

        do {
            // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet. Stage permit: stages overlap across files.
            try await PipelineStages.withPermit(.write) { try await objects.insert(object, fileID: fileID) }
            // V4 (D-17 Part A) — stamp the document class at ingest (v123
            // column). Existing rows stay NULL until the drain backfills them.
            try? await objects.setDocumentClass(docClass, forID: object.id)
            // AI-19 (v199) — the case reader's cleaned copy; `content` stays the evidence.
            do { try await objects.setCleanContent(ReaderTextCleaner.clean(object.content), forID: object.id) } catch {
                KalsmritikoshLog.storage.error("clean_content write failed for \(object.id.uuidString.prefix(8), privacy: .public): \(String(describing: error), privacy: .public)")
            }
            await pipelineMetrics?.bump(.loaded)
        } catch {
            KalsmritikoshLog.storage.error("KO insert failed for \(rawObject.id.uuidString.prefix(8), privacy: .public): \(String(describing: error), privacy: .public)")
            throw error
        }

        // v54 evidence-first chunking (audit P0 #1/#2) — when the structural
        // parser produced typed EvidenceBlocks for this KO, derive chunks
        // (retrieval units) directly from them with exact block lineage; each
        // chunk records its evidence_block_id + block_kind. Fall back to the
        // flattened KO.content for formats with no structural parser (and, until
        // Phase1 step 4, for multi-KO mbox messages, which arrive with blocks=[]).
        // L1 — the block path packs adjacent small blocks into one chunk and
        // reports the full lineage, persisted to chunk_blocks below.
        var chunkLineage: [Chunk.ID: [UUID]] = [:]
        var chunked: [Chunk]
        // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet. Stage permit: stages overlap across files.
        let chunkWork = await PipelineStages.withPermit(.chunk) { () -> ([Chunk], [Chunk.ID: [UUID]]) in
            if blocks.isEmpty { return (chunker.chunk(objectID: object.id, content: object.content), [:]) }
            let packed = chunker.chunkWithLineage(objectID: object.id, blocks: blocks)
            return (packed.chunks, packed.blockIDs)
        }
        chunked = chunkWork.0
        chunkLineage = chunkWork.1
        // Stage 1 ingest quality gate ("do not embed everything") — mark
        // non-substantive chunks (blank, tiny fragment, bare page number, lone
        // nav token) as NOT admitted to the vector index. They are still stored
        // and stay FTS-/citation-searchable; only embedding skips them. Verified
        // on the real corpus at <0.5% incidence on genuine content. Block-derived
        // chunks additionally exclude boilerplate kinds (page furniture, email
        // signature/disclaimer) from embedding — down-ranked, never dropped.
        chunked = chunked.map { c in
            let isBoilerplate = c.blockKind
                .flatMap(EvidenceBlockKind.init(rawValue:))?.isBoilerplate ?? false
            let admit = !isBoilerplate && ChunkAdmissionGate.evaluate(c.text).admitted
            // USF-002.1 — stamp the EXACT source version so per-version FTS coverage is provable and
            // a parent's indexing readiness can never count a child attachment's chunks.
            // S2-U1 — stamp structural salience from the class-aware weight
            // table (the class is known here; the chunker is class-blind).
            return c.withAdmitEmbedding(admit)
                .withSourceVersion(sourceVersionID)
                .withSalience(SalienceTable.salience(forBlockKind: c.blockKind, documentClass: docClass))
        }
        // I1 (module .boilerplateEmbedSkip) — consult the learned cross-document
        // registry and skip embedding any chunk that is MOSTLY a known template
        // (a repeated legal disclaimer, signature block, etc. promoted across ≥3
        // documents). Additive: only already-admitted chunks can be downgraded,
        // and the chunk stays FTS-/citation-searchable — only its vector is
        // skipped. Off / empty registry ⇒ no-op.
        if KnowledgeModuleFlags.isEnabled(.boilerplateEmbedSkip), let reg = boilerplateRegistry {
            var reevaluated: [Chunk] = []
            reevaluated.reserveCapacity(chunked.count)
            for c in chunked {
                guard c.admitEmbedding else { reevaluated.append(c); continue }
                if let (rewritten, used) = try? await reg.substituteKnown(c.text), !used.isEmpty {
                    let survived = rewritten.filter { !$0.isWhitespace }.count
                    let original = c.text.filter { !$0.isWhitespace }.count
                    if original > 0, Double(survived) / Double(original) < 0.4 {
                        reevaluated.append(c.withAdmitEmbedding(false))
                        continue
                    }
                }
                reevaluated.append(c)
            }
            chunked = reevaluated
        }
        // G2-3 — populate per-chunk context_prefix BEFORE persisting +
        // embedding so the embed pass and the persisted row carry the
        // same prefix. Skipped when chunks.count < 2 (single-chunk
        // small docs already are their own context) or when no
        // generator is wired.
        // S2-U2 (R-3) — the DETERMINISTIC context prefix (title · class ·
        // block kind) replaces the model-written one: an embedding input must
        // replay identically, and a template does. Applied to every chunk of
        // a multi-chunk document; the version stamp makes future template
        // changes a visible era. The LLM generator below is consulted only
        // when NO template prefix rendered (all-unknown structure).
        if chunked.count >= 2 {
            let docTitle: String? = blocks.first(where: { $0.kind == .documentTitle })
                .map { $0.normalizedText.isEmpty ? $0.rawText : $0.normalizedText }
            chunked = chunked.map { c in
                let prefix = ContextPrefixTemplate.render(
                    title: docTitle, documentClass: docClass, blockKind: c.blockKind)
                return prefix == nil ? c : c.withTemplatePrefix(prefix)
            }
        }
        if let gen = contextPrefixGenerator, chunked.count >= 2,
           chunked.allSatisfy({ $0.contextTemplateVersion == nil }) {
            // Sequential — Ollama serializes inference internally, so a
            // parallel TaskGroup only stacks per-chunk timeouts on top
            // of each other (the 4th queued chunk waits for 3 chunks
            // worth of inference, blowing past its own timeout budget).
            // Running one at a time gives each chunk the FULL provider
            // bandwidth and the FULL configured timeout.
            //
            // Brain-carries-meaning forward: after each successful
            // LLM call we fold the produced prefix into a running
            // context that REPLACES the doc opening for the next
            // chunk. The brain's prompt for chunk N therefore sees
            // "what was understood about chunks 0..N-1" instead of
            // re-reading the raw opening every time. This shortens
            // each prompt over time AND helps the model produce a
            // more cohesive prefix because it knows what's already
            // been said.
            // Speed PERF-22 (owner 2026-11-23) — not tested yet. The chunks run under an AIMD limiter (start 1, at most 2 at
            // once: a local model serialises inference, so a second request only helps a cloud one; it is added only when
            // throughput rises and halved on a timeout/overload). The running context is shared: each chunk reads what
            // the chunks finished before it produced (with 2 in flight it can lag by one chunk).
            let filename = object.sourceFile.lastPathComponent
            let total = chunked.count
            let runningContextCap = 1_500
            let running = OSAllocatedUnfairLock(initialState: String(object.content.prefix(runningContextCap)))
            let results = await AdaptiveConcurrency.mapResults(chunked, cap: 2, start: 1) { c in
                let req = ContextPrefixRequest(
                    chunkText: c.text,
                    chunkOrdinal: c.ordinal,
                    totalChunks: total,
                    filename: filename,
                    documentOpening: running.withLock { $0 }
                )
                let result = await gen.prefix(for: req)
                // Fold the successful prefix into a running summary
                // capped at `runningContextCap`. Keeps the prompt
                // bounded while preserving the most recent N
                // section summaries — the local context that
                // matters most for chunk N+1.
                if let prefix = result?.text, !prefix.isEmpty {
                    running.withLock { $0 = String(("Sections so far: \(prefix)\n" + $0).prefix(runningContextCap)) }
                }
                return c.withContextPrefix(result?.text, source: result?.source)
            }
            let withPrefix: [Chunk] = zip(chunked, results).map { c, r in (try? r.get()) ?? c }
            chunked = withPrefix
        }
        // v54 per-document atomicity — the core evidence commit (this KO + its
        // chunks) is all-or-nothing. If chunk persistence fails, delete the KO so
        // no partial document survives (the FK cascade drops any rows already
        // written, incl. chunk_embeddings). Scoped to this koID, so it's safe
        // under concurrent ingest fan-out — no shared transaction, no actor
        // reentrancy hazard. The per-file loop records the file's attempt failed;
        // re-ingest is idempotent via content-hash. (Derived enrichment below —
        // entities/events/relationships — stays best-effort and re-derivable, so
        // it is intentionally NOT part of the atomic core.)
        let indexStarted = Date()   // S17 (PERF-02): chunk rows + their full-text index, timed as the index stage
        do {
            // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet. Stage permit: stages overlap across files.
            let toWrite = chunked, lineage = chunkLineage
            try await PipelineStages.withPermit(.write) { try await chunks.insertBatch(toWrite, lineage: lineage, blocks: blocks) }
        } catch {
            KalsmritikoshLog.storage.error("chunk insert failed for \(object.id.uuidString.prefix(8), privacy: .public) — rolling back KO: \(String(describing: error), privacy: .public)")
            try? await objects.deleteByID(object.id)
            throw error
        }
        await pipelineMetrics?.record(.chunked, seconds: Date().timeIntervalSince(indexStarted))
        await pipelineMetrics?.bump(.chunked, by: chunked.count)

        // G2-SYNTHETIC-QUESTIONS — generate hypothetical questions per
        // chunk and persist them so the retriever can match question-
        // shaped queries against question-shaped projections.
        //
        // Off the ingest path: when `synthQueue` is wired, enqueue the
        // work as a deferred job and return immediately. The queue
        // drains in a long-running background Task. This is the path
        // the app uses — without it a 42K-chunk re-ingest blocked at
        // 99% CPU for hours generating questions inline.
        //
        // Inline path retained as a fallback for the smoke + eval
        // harnesses that boot AppState without the queue.
        if let synthQueue {
            await synthQueue.enqueue(.init(
                objectID: object.id,
                chunks: chunked,
                documentContext: Self.documentContext(for: object)
            ))
        } else if let synthRepo = syntheticQuestions {
            // Inline path — Smoke / eval harnesses that boot AppState
            // without the queue land here. Large-content KOs (a
            // 67-message thread, a 50-page PDF) routinely produce
            // 100+ chunks each; running the generator over every
            // chunk inline stalls the per-KO pipeline for minutes
            // per KO, which then silently swallows ~80% of a 236-KO
            // batch via the per-KO catch at line 351.
            //
            // Cap inline generation at `maxInlineSynthChunksPerKO`
            // chunks. The remaining chunks just don't get synth-Q
            // rows for this run — they'll be filled by the queue
            // when the production app re-ingests with synthQueue
            // wired. Eval still gets representative coverage.
            let maxInlineSynthChunksPerKO = 24
            let chunksToProcess = chunked.prefix(maxInlineSynthChunksPerKO)
            if chunked.count > maxInlineSynthChunksPerKO {
                KalsmritikoshLog.ingestion.info(
                    "inline synth-Q capped: \(chunked.count, privacy: .public) chunks → \(maxInlineSynthChunksPerKO, privacy: .public) for KO \(object.id.uuidString.prefix(8), privacy: .public)"
                )
            }
            let docContext = Self.documentContext(for: object)
            // Speed PERF-22 (owner 2026-11-23) — not tested yet: chunks concurrently under an AIMD limiter; the rows are
            // written together below (the document's checkpoint).
            let generator = syntheticQuestionGenerator
            let perChunk = await AdaptiveConcurrency.mapResults(Array(chunksToProcess)) { chunk in
                await generator.generate(for: chunk, documentContext: docContext, topK: 4)
            }
            var rows: [SyntheticQuestionsRepository.Row] = []
            for (chunk, result) in zip(chunksToProcess, perChunk) {
                for q in (try? result.get()) ?? [] {
                    rows.append(SyntheticQuestionsRepository.Row(
                        chunkID: chunk.id,
                        objectID: object.id,
                        text: q.text,
                        confidence: q.confidence,
                        producedBy: syntheticQuestionGenerator.id
                    ))
                }
            }
            if !rows.isEmpty {
                do {
                    try await synthRepo.insertBatch(rows)
                } catch {
                    KalsmritikoshLog.ingestion.error("Synthetic-questions write failed for \(object.id.uuidString.prefix(8), privacy: .public): \(String(describing: error), privacy: .public)")
                }
            }
        }

        var extractedEntities: [Entity] = []
        var extractedEvents: [Event] = []
        var canonicalMapping: [Entity.ID: Entity.ID] = [:]
        // P1.1 / module .strictDerivation — set when the entity insert failed
        // and the OFF-path chose to degrade rather than abort. The event stage
        // MUST honour it: remapping through an empty mapping is the corruption.
        var entityInsertFailed = false

        if let entityExtractor, let entities {
            // T13.2 — seed with loader-provided structured entities
            // (From/To/Cc/Date) BEFORE running NER over the content. NER
            // augments; loader entities are already high-confidence.
            var raw: [Entity] = []
            // HISTORY Phase A — annotate every entity with its
            // quality_tier at extraction time. Structured-header
            // entities short-circuit to T1; NER entities run through
            // the shape rules and land in T2 (real proper noun) or
            // T3 (noise — hostname, weekday token, base64-ish, etc.).
            if let value = object.metadata[EmailLoader.structuredEntitiesMetaKey],
               case .string(let json) = value.value {
                let structured = EmailLoader.decodeStructuredEntities(from: json)
                raw.append(contentsOf: structured.map { entity in
                    annotate(entity, source: .structuredHeader)
                })
            }
            // P1.2 — lossy: no entities from NER is less data, not wrong
            // data, so this is tolerated. But the REASON is recorded, because
            // "this document produced no people" and "the extractor threw"
            // must not look identical in the Ingestion Report.
            var nerExtracted: [Entity] = []
            do {
                // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet. Stage permit: stages overlap across files.
                let forNER = chunked
                nerExtracted = try await PipelineStages.withPermit(.extract) { try await entityExtractor.extractEntities(from: object, chunks: forNER, blocks: blocks) }
            } catch {
                await derivationFailures?.record(
                    stage: "entities.ner", error: error,
                    knowledgeObjectID: object.id, filePath: object.sourceFile.path,
                    detectedType: object.sourceType.rawValue)
                KalsmritikoshLog.ingestion.error("NER extraction failed for \(object.sourceFile.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
            }
            raw.append(contentsOf: nerExtracted.map { entity in
                annotate(entity, source: .ner)
            })
            // Deterministic input order so EntityLinker's
            // first-wins canonical resolution is reproducible.
            // Without this, the merge winner for a (kind,
            // normalized) collision depends on actor scheduling
            // around when each chunk's NER pass returned its
            // entities — varying canonical entity counts by
            // ~10-15% across fresh re-ingests despite identical
            // mention counts.
            raw.sort { lhs, rhs in
                if lhs.kind != rhs.kind { return lhs.kind.rawValue < rhs.kind.rawValue }
                let lhn = lhs.normalizedValue ?? lhs.value
                let rhn = rhs.normalizedValue ?? rhs.value
                if lhn != rhn { return lhn < rhn }
                if lhs.value != rhs.value { return lhs.value < rhs.value }
                return lhs.id.uuidString < rhs.id.uuidString
            }
            // V3 3b — GATE-THEN-FOLD (owner ruling D5): quality-gate BEFORE the
            // linker folds, so nothing that fails the gate can become a fold
            // winner or a variant (the live "Nil Nil"-folds-as-a-name defect was
            // fold-then-gate). The gate is the chokepoint every entity-creating
            // path passes through; a debug assertion at insertBatch catches any
            // future ungated write.
            if let entityQualityGate {
                raw = entityQualityGate.filter(raw)
            }
            if let entityLinker { raw = entityLinker.link(raw) }
            // P1.1 — THIS ONE PROPAGATES, and that is the whole fix.
            //
            // It was `(try? await entities.insertBatch(raw)) ?? [:]`. On failure
            // `canonicalMapping` became EMPTY, and ~25 lines below
            // `events.insertBatch(remapped)` writes events remapped THROUGH that
            // mapping — so one swallowed error did not merely lose entities, it
            // PERSISTED events whose entity references were never canonicalised.
            // The corruption sat downstream of the failure and looked like valid
            // data, which is worse than a dropped write because it can be cited.
            //
            // Failing this KO's derivation loudly is the correct trade: the
            // caller already isolates per-file failures, so one bad file cannot
            // end the run, and an aborted KO is visible where a corrupt one is
            // not. NOT recorded in derivation_failures — that ledger is for
            // TOLERATED losses, and this unit of work does not complete.
            // Module .strictDerivation — BOTH states are non-corrupting. The
            // old behaviour (swallow, continue with an empty mapping) is not
            // one of them and is gone for good: it made the next stage write
            // events whose entity references were never canonicalised.
            //   ON  → propagate; this KO's derivation aborts entirely.
            //   OFF → keep the correct work already done (text, chunks, facts)
            //         and SKIP only the stage that depends on the mapping.
            //         `entityInsertFailed` carries that decision to the event
            //         stage below.
            if KnowledgeModuleFlags.isEnabled(.strictDerivation) {
                canonicalMapping = try await entities.insertBatch(raw)
            } else {
                do {
                    canonicalMapping = try await entities.insertBatch(raw)
                } catch {
                    entityInsertFailed = true
                    await derivationFailures?.record(
                        stage: "entities.insert", error: error,
                        knowledgeObjectID: object.id, filePath: object.sourceFile.path,
                        detectedType: object.sourceType.rawValue)
                    KalsmritikoshLog.ingestion.error("Entity insert failed for \(object.sourceFile.lastPathComponent, privacy: .private); SKIPPING the event stage so no event is written with un-canonicalised references: \(String(describing: error), privacy: .public)")
                }
            }
            extractedEntities = raw
            await pipelineMetrics?.bump(.entities, by: raw.count)
            await writeDomainAliases(forEntities: raw, in: entities, sourceObjectID: object.id)
        }

        // Module .strictDerivation OFF-path guard: the canonical mapping is
        // empty because the entity insert failed, so remapping through it would
        // produce exactly the corruption P1.1 exists to prevent. Skipping is the
        // safe degradation — fewer events, never wrong ones.
        if entityInsertFailed {
            await derivationFailures?.record(
                stage: "events.skippedAfterEntityFailure",
                reason: "entity insert failed; events skipped to avoid un-canonicalised references",
                knowledgeObjectID: object.id, filePath: object.sourceFile.path,
                detectedType: object.sourceType.rawValue)
        }
        if let eventExtractor, let events, !entityInsertFailed {
            // P1.2 — lossy: recorded, tolerated.
            var rawEvents: [Event] = []
            do {
                // Unified path PERF-19 (owner 2026-11-22, round 2) — not tested yet. Stage permit: stages overlap across files.
                let forEvents = chunked, entitiesForEvents = extractedEntities
                rawEvents = try await PipelineStages.withPermit(.extract) {
                    try await eventExtractor.extractEvents(from: object, chunks: forEvents, entities: entitiesForEvents, blocks: blocks)
                }
            } catch {
                await derivationFailures?.record(
                    stage: "events.extract", error: error,
                    knowledgeObjectID: object.id, filePath: object.sourceFile.path,
                    detectedType: object.sourceType.rawValue)
                KalsmritikoshLog.ingestion.error("Event extraction failed for \(object.sourceFile.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
            }
            // Legal/patent MILESTONE events — the "story spine" the generic
            // extractor misses (filed / hearing / objection / granted). Dated,
            // high-trust, from official-document boilerplate. Deterministic.
            let milestoneEvents = PatentLegalEventExtractor.extract(
                text: object.content,
                sourceObjectID: object.id,
                entityIDs: extractedEntities.map(\.id)
            )
            // P1.10 — one document states one happening once: same-source
            // repeats collapse BEFORE insert, so nothing downstream can hold a
            // dropped id (extractedEvents below is this same list).
            // The incident itself — accident, injury, collision, crime — dated from the
            // sentence that reports it (case bench, 2026-10-18: investigation documents
            // produced no events at all without this).
            let incidentEvents = IncidentEventExtractor.extract(
                text: object.content,
                sourceObjectID: object.id,
                entityIDs: extractedEntities.map(\.id)
            )
            // The steps of a proceeding against a person named in the document (charged, pleaded
            // guilty, sentenced …), dated as the document dates them (closed-case simulation 2026-10-26).
            let proceedingEvents = ProceedingEventExtractor.extract(
                text: object.content,
                sourceObjectID: object.id,
                people: extractedEntities.filter { $0.kind == .person }.map { (name: $0.value, entityID: $0.id) }
            )
            let remapped = EventDeduper.collapse((rawEvents + milestoneEvents + incidentEvents + proceedingEvents).map { event in
                remapEventToCanonical(event, mapping: canonicalMapping)
            })
            // P1.2 — a failed event INSERT loses dated evidence silently, so
            // the reason is recorded. Not propagated: the KO's entities and
            // chunks are already correct, and losing events is lossy, not
            // corrupting.
            do {
                try await events.insertBatch(remapped)
            } catch {
                await derivationFailures?.record(
                    stage: "events.insert", error: error,
                    knowledgeObjectID: object.id, filePath: object.sourceFile.path,
                    detectedType: object.sourceType.rawValue)
                KalsmritikoshLog.ingestion.error("Event insert failed (\(remapped.count, privacy: .public) events) for \(object.sourceFile.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
            }
            await pipelineMetrics?.bump(.events, by: remapped.count)
            extractedEvents = remapped
        }

        // Computed once and reused by both the entity-entity relationship
        // extractor (legacy untyped edges) and the typed BondConstructor
        // (G3.10/12). For email KOs both rely on the same canonical
        // sender/recipient ids; computing the participants twice would
        // do redundant alias lookups.
        let resolvedParticipants = await emailParticipants(
            for: object,
            extractedEntities: extractedEntities,
            mapping: canonicalMapping
        )

        // HISTORY Phase C.2 — populate 5W+H slots for each event so
        // the Phase D narrative composer can render chapters from
        // structured slot prose instead of bullet titles. Runs after
        // participant resolution (above) so email WHO slots get the
        // canonical sender + recipient ids attached. Failure here
        // leaves narrative_slots_json at the column default '{}' —
        // the column is not load-bearing for retrieval.
        if let narrativeSlotExtractor, let events, !extractedEvents.isEmpty {
            let participantsBridge: NarrativeSlotEmailParticipants? = resolvedParticipants.map {
                NarrativeSlotEmailParticipants(
                    fromIDs: $0.fromIDs,
                    toIDs:   $0.toIDs,
                    ccIDs:   $0.ccIDs
                )
            }
            for event in extractedEvents {
                let slots = await narrativeSlotExtractor.extract(
                    event: event,
                    object: object,
                    entities: extractedEntities,
                    canonicalMapping: canonicalMapping,
                    emailParticipants: participantsBridge
                )
                if !slots.isEmpty {
                    try? await events.setNarrativeSlots(slots, forEventID: event.id)
                }
            }
        }

        if let relationshipExtractor, let relationships {
            let canonicalIDs = extractedEntities.compactMap { canonicalMapping[$0.id] }
            let edges = relationshipExtractor.extract(
                objectID: object.id,
                canonicalEntityIDs: canonicalIDs,
                events: extractedEvents,
                emailParticipants: resolvedParticipants
            )
            let upserts: [RelationshipsRepository.EdgeUpsert] = edges.map { edge in
                let (from, to) = orderEdge(kind: edge.kind, from: edge.from, to: edge.to)
                return RelationshipsRepository.EdgeUpsert(
                    kind: edge.kind,
                    from: from,
                    to: to,
                    viaEventID: edge.viaEventID
                )
            }
            // P1.2 — lossy: relationship edges are additive.
            do {
                try await relationships.upsertEdges(upserts, sourceObjectID: object.id)
            } catch {
                await derivationFailures?.record(
                    stage: "relationships.upsert", error: error,
                    knowledgeObjectID: object.id, filePath: object.sourceFile.path,
                    detectedType: object.sourceType.rawValue)
                KalsmritikoshLog.ingestion.error("Relationship upsert failed for \(object.sourceFile.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
            }
        }

        // G3.12 — typed bonds. Runs after the entity-entity edge write
        // so the canonical mapping is settled and the events table has
        // any newly inserted ids. Failure is non-fatal: bonds are an
        // ADDITIONAL graph signal; the legacy `relationships` table is
        // what existing retrieval still reads.
        if let bondConstructor {
            let context = BondConstructor.Context(
                objectID: object.id,
                entities: extractedEntities,
                events: extractedEvents,
                canonicalMapping: canonicalMapping,
                emailParticipants: resolvedParticipants
            )
            _ = await bondConstructor.construct(context)
        }

        // PERF.1 — embeddings are NO LONGER generated on the blocking ingest
        // path. The chunks were persisted above, so FTS + structured retrieval
        // are queryable immediately; the vectors deepen in the background
        // (enrichment-ladder Tier 2). `embeddingDrainLoop()` finds chunks that
        // still lack a vector and embeds them in batches. This can't lose
        // vectors — a chunk with no vector is always re-found on the next drain,
        // even after a restart — and it lets a large ingest become searchable
        // without waiting on thousands of embeddings.

        let invalidationSubjects = subjects(forEntities: extractedEntities)
        if !invalidationSubjects.isEmpty {
            invalidationContinuation.yield(SubjectInvalidation(
                subjects: invalidationSubjects,
                triggeringObjectID: object.id
            ))
        }

        // P1.3 — THE COMPLETION MARKER, and it must be the last thing that
        // happens. Every stage above has returned, so this KO's derivation is
        // whole; anything that dies before this line leaves a KO whose
        // `derivation_complete` is NULL.
        //
        // WHAT FINDS AND FIXES THOSE — corrected, because an earlier version of
        // this comment said `resumeIncompleteIngests` would finish them and
        // that was not true. That function resumes by URL from the FILE-level
        // attempt ledger (`ingest_attempts` rows still at `.started`); it never
        // consults this marker. The two ledgers overlap but are not the same
        // set, and writing the claim into a comment made an unwired query look
        // wired.
        //
        //   · a process KILLED mid-derivation leaves the file attempt at
        //     `.started` too, so `resumeIncompleteIngests` does re-read and
        //     re-derive it. That case is genuinely covered.
        //   · a KO whose file attempt COMPLETED but whose derivation did not —
        //     the P1.1 tolerated-failure path, where the entity insert failed
        //     and the dependent stages were skipped — is NOT covered by the URL
        //     resume, and must not be: re-reading the file would hit the same
        //     deterministic failure and loop forever. Those are LISTED in the
        //     Data Health report so they can be looked at, and the drain
        //     re-derives from stored blocks without re-reading anything.
        //
        // AND THE HAZARD THAT MUST NOT BE "FIXED" BY AUTOMATION: every row
        // predating v131 has a NULL marker, because their completeness is
        // genuinely unknown. Feeding `incompleteDerivations` into a file
        // re-ingest would therefore re-read THE ENTIRE ARCHIVE on the first run
        // after the migration. That is why this marker drives reporting and the
        // drain, not an automatic re-ingest.
        //
        // Not wrapped in a SAVEPOINT with the stages above on purpose: that
        // sequence interleaves database writes with NER, event extraction and
        // embedding, so one transaction spanning it would hold a SQLite write
        // lock across model inference and stall the embedding drain. The
        // resumable-partial design is the alternative this project's own
        // acceptance criteria allowed, and it is the one that does not trade a
        // correctness win for a liveness loss.
        //
        // Tolerated-and-recorded rather than propagated: the derivation itself
        // succeeded, and failing the whole KO because a one-column UPDATE failed
        // would discard correct work. A missing marker is self-correcting — the
        // next resume pass re-derives, and re-derivation is idempotent by the
        // Fixed-Point Law.
        if KnowledgeModuleFlags.isEnabled(.derivationCompleteMarker) {
        do {
            try await objects.markDerivationComplete(id: object.id)
        } catch {
            await derivationFailures?.record(
                stage: "ko.markDerivationComplete", error: error,
                knowledgeObjectID: object.id, filePath: object.sourceFile.path,
                detectedType: object.sourceType.rawValue)
            KalsmritikoshLog.ingestion.error("Failed to mark derivation complete for \(object.sourceFile.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .public)")
        }
        }

        return ProcessedKO(
            object: object,
            chunkCount: chunked.count,
            entityCount: extractedEntities.count,
            eventCount: extractedEvents.count,
            invalidations: invalidationSubjects
        )
    }

    /// Replace an event's entityIDs with canonical ids. Unmapped ids
    /// pass through unchanged (defensive — should never happen because
    /// the event's entity references come from the same batch).
    private func remapEventToCanonical(_ event: Event, mapping: [Entity.ID: Entity.ID]) -> Event {
        Event(
            id: event.id,
            kind: event.kind,
            date: event.date,
            endDate: event.endDate,
            title: event.title,
            summary: event.summary,
            entityIDs: event.entityIDs.map { mapping[$0] ?? $0 },
            sourceObjectID: event.sourceObjectID,
            sourceRange: event.sourceRange,
            confidence: event.confidence,
            // BUG FIX: previously this remap dropped dateConfidence / qualityTier
            // / datePrecision / status, so every event fell back to the Event
            // defaults (0.5 / .t2 / .inferred). That collapsed the whole
            // evidentiary-status spread — an email-header event that the
            // extractor correctly marked 0.95 / T1 / observed was silently
            // reset, and EventStatus.derive then classified ALL events as
            // "derived" (Findings tabs went flat). Carry the trust signals
            // through the canonicalization.
            dateConfidence: event.dateConfidence,
            attributes: event.attributes,
            qualityTier: event.qualityTier,
            datePrecision: event.datePrecision,
            status: event.status
        )
    }

    /// Canonicalize edge direction for undirected edge kinds so
    /// (a,b) and (b,a) hit the same UNIQUE row.
    private func orderEdge(
        kind: Relationship.Kind,
        from: Entity.ID,
        to: Entity.ID
    ) -> (Entity.ID, Entity.ID) {
        let undirected: Set<Relationship.Kind> = [.coOccurs, .eventLinked]
        guard undirected.contains(kind) else { return (from, to) }
        return from.uuidString <= to.uuidString ? (from, to) : (to, from)
    }

    /// For email KOs, derive role-separated canonical entity ids from
    /// the EmailLoader-populated headers and resolve the sender's domain
    /// to an org canonical via the alias table.
    /// Also persists email_participant_occurrences rows when
    /// `emailParticipantRepository` is wired (OPS-005). Best-effort;
    /// persistence failure never fails the ingest.
    private func emailParticipants(
        for object: KnowledgeObject,
        extractedEntities: [Entity],
        mapping: [Entity.ID: Entity.ID]
    ) async -> Tier1RelationshipExtractor.EmailParticipants? {
        guard let entities,
              [SourceType.eml, .appleMail, .mbox, .msg, .nsf, .pst, .olm].contains(object.sourceType) else {
            return nil
        }

        let headerRoles: [(EmailParticipantRole, String)] = [
            (.from,    headerValue(object.metadata, "from")),
            (.sender,  headerValue(object.metadata, "sender")),
            (.replyTo, headerValue(object.metadata, "reply-to")),
            (.to,      headerValue(object.metadata, "to")),
            (.cc,      headerValue(object.metadata, "cc")),
            (.bcc,     headerValue(object.metadata, "bcc"))
        ]

        var fromIDs:    [Entity.ID] = []
        var senderIDs:  [Entity.ID] = []
        var replyToIDs: [Entity.ID] = []
        var toIDs:      [Entity.ID] = []
        var ccIDs:      [Entity.ID] = []
        var bccIDs:     [Entity.ID] = []
        var occurrences: [EmailParticipantOccurrence] = []
        let now = Date()

        for (role, headerStr) in headerRoles {
            guard !headerStr.isEmpty else { continue }
            let parsed = EmailAddressListParser.parse(headerStr)
            for entry in parsed {
                guard let entityID = canonicalEmailAddressID(
                    address: entry.address,
                    extractedEntities: extractedEntities,
                    mapping: mapping
                ) else { continue }
                switch role {
                case .from:    fromIDs.append(entityID)
                case .sender:  senderIDs.append(entityID)
                case .replyTo: replyToIDs.append(entityID)
                case .to:      toIDs.append(entityID)
                case .cc:      ccIDs.append(entityID)
                case .bcc:     bccIDs.append(entityID)
                }
                occurrences.append(EmailParticipantOccurrence(
                    sourceObjectID: object.id,
                    entityID:       entityID,
                    role:           role,
                    rawAddress:     entry.address,
                    displayName:    entry.displayName,
                    createdAt:      now
                ))
            }
        }

        guard !fromIDs.isEmpty else { return nil }

        // Resolve sender's domain to an org entity for affiliated_with bonds.
        var orgID: Entity.ID? = nil
        let firstFromParsed = EmailAddressListParser.parse(headerValue(object.metadata, "from")).first
        if let addr = firstFromParsed?.address,
           let at = addr.firstIndex(of: "@") {
            let domain = String(addr[addr.index(after: at)...]).lowercased()
            orgID = try? await entities.find(byValue: domain, limit: 1).first?.id
        }

        // OPS-005 — persist occurrence rows into the structured ledger.
        if let repo = emailParticipantRepository, !occurrences.isEmpty {
            do {
                try await repo.insertBatch(occurrences)
            } catch {
                KalsmritikoshLog.ingestion.error(
                    "EmailParticipantOccurrence insert failed for KO \(object.id.uuidString.prefix(8), privacy: .public): \(String(describing: error), privacy: .public)"
                )
            }
        }

        return Tier1RelationshipExtractor.EmailParticipants(
            fromIDs:           fromIDs,
            senderIDs:         senderIDs,
            replyToIDs:        replyToIDs,
            toIDs:             toIDs,
            ccIDs:             ccIDs,
            bccIDs:            bccIDs,
            senderDomainOrgID: orgID
        )
    }

    private func headerValue(_ meta: [String: AnyCodable], _ key: String) -> String {
        guard let v = meta[key], case .string(let s) = v.value else { return "" }
        return s
    }

    private func firstEmailAddress(in header: String) -> String? {
        emailAddresses(in: header).first
    }

    private func emailAddresses(in header: String) -> [String] {
        guard !header.isEmpty else { return [] }
        // Match e.g. "Name <addr@example.com>" or "addr@example.com" separated by , or ;.
        let pattern = "[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}"
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = header as NSString
        let matches = re.matches(in: header, range: NSRange(location: 0, length: ns.length))
        return matches.map { ns.substring(with: $0.range).lowercased() }
    }

    /// Resolves an email-address string to a canonical entity id by
    /// finding the matching emailAddress entity in this batch and
    /// looking up its canonical id in `mapping`.
    private func canonicalEmailAddressID(
        address: String,
        extractedEntities: [Entity],
        mapping: [Entity.ID: Entity.ID]
    ) -> Entity.ID? {
        let target = address.lowercased()
        let match = extractedEntities.first(where: { e in
            e.kind == .emailAddress &&
                (e.normalizedValue?.lowercased() == target ||
                 e.value.lowercased() == target)
        })
        guard let raw = match?.id else { return nil }
        return mapping[raw]
    }

    /// For each email-address entity, derive an org label from its
    /// domain and write a canonical org + alias row for the domain stem.
    /// Idempotent — re-ingest of an unchanged file no-ops on the alias
    /// table thanks to UNIQUE(entity_id, alias_normalized).
    private func writeDomainAliases(
        forEntities entities: [Entity],
        in repo: EntitiesRepository,
        sourceObjectID: KnowledgeObject.ID
    ) async {
        for entity in entities where entity.kind == .emailAddress {
            let addr = entity.normalizedValue ?? entity.value
            // Mail infrastructure is neither an organization nor a subject: a
            // Message-ID host gave the live ledger orgs named "MAIL"
            // (mail.gmail.com) and "Hxcore" (hxcore.ol). Skip before deriving
            // any label from the domain.
            guard !EmailAddressHygiene.isMachineGenerated(addr) else { continue }
            guard let at = addr.firstIndex(of: "@") else { continue }
            let domain = String(addr[addr.index(after: at)...])
            guard let head = domain.split(separator: ".").first.map(String.init),
                  !head.isEmpty else { continue }
            let label = head
                .split(separator: "-")
                .map { token -> String in
                    let s = String(token)
                    if s.count <= 4 && s.allSatisfy(\.isLetter) {
                        return s.uppercased()
                    }
                    return s.prefix(1).uppercased() + s.dropFirst().lowercased()
                }
                .joined(separator: " ")
            guard label.count > 2 else { continue }
            // Gate-then-fold BEFORE the write door. A domain head can be a
            // hostname-shape hex fragment (e.g. "01ce304b" from x@01ce304b.tld),
            // which is not a real organization. Classify and skip hard-junk here
            // so it never reaches upsertCanonicalOrganization — the door asserts
            // in DEBUG that every creating path gates upstream, and this is that
            // gate (release previously relied on the door throwing + a caught log).
            let candidateOrg = Entity(kind: .organization, value: label, sourceObjectID: sourceObjectID)
            if let reason = EntityQualityGate().classify(candidateOrg),
               EntitiesRepository.hardJunkClasses.contains(reason) {
                continue
            }
            do {
                let orgID = try await repo.upsertCanonicalOrganization(
                    label: label,
                    sourceObjectID: sourceObjectID
                )
                try await repo.addAlias(
                    entityID: orgID,
                    aliasNormalized: domain.lowercased(),
                    source: "email-domain"
                )
            } catch {
                KalsmritikoshLog.ingestion.error("Domain alias write failed for \(domain, privacy: .public): \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// G2-ENVIRONMENTS — registered DocumentEnvironment adapters,
    /// applied in order. The first one(s) that `recognizes(_:)` the
    /// raw object run; outputs merge into KO metadata. Pure additive
    /// at this point — no chunker overrides or extraction-hint usage
    /// is wired here yet (those land per-format in follow-on commits).
    private static let documentEnvironments: [any DocumentEnvironment] = [
        EmailDocumentEnvironment(),
        PDFDocumentEnvironment(),
        SpreadsheetDocumentEnvironment(),
        VideoDocumentEnvironment()
    ]

    /// G2-3 — Build a short doc-level context blurb prepended to each
    /// chunk at embedding time. Pure: derives from KO metadata + first
    /// content line + filename. Capped to keep the prefix from
    /// drowning the chunk text itself in the embedding pool.
    ///
    /// Inputs (in order of value):
    /// 1. Email Subject (loader writes it as metadata["subject"]).
    /// 2. Source filename (often carries the answer, e.g. invoice-432.eml).
    /// 3. First non-empty content line (typical title / H1 / opener).
    ///
    /// Result is "" when no context can be derived — caller falls back
    /// to the chunk text alone, preserving pre-G2-3 behavior.
    /// Lower-case hex SHA-256 over `data`. Used to compute a stable
    /// canonical-sort key for attachment-recursion ordering so the
    /// T7 "first-wins" dedup decision is reproducible across runs.
    static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func documentContext(for object: KnowledgeObject) -> String {
        var parts: [String] = []

        if let value = object.metadata["subject"],
           case .string(let subject) = value.value {
            let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                parts.append("Subject: \(String(trimmed.prefix(160)))")
            }
        }

        let filename = object.sourceFile.lastPathComponent
        if !filename.isEmpty {
            parts.append("File: \(filename)")
        }

        let firstLine = object.content
            .split(separator: "\n", maxSplits: 5, omittingEmptySubsequences: true)
            .first
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        if !firstLine.isEmpty, firstLine.count <= 240, !parts.contains(where: { $0.hasSuffix(firstLine) }) {
            parts.append("Opening: \(String(firstLine.prefix(200)))")
        }

        return parts.joined(separator: " | ")
    }

    private func subjects(forEntities entities: [Entity]) -> [SubjectInvalidation.Subject] {
        var out: [SubjectInvalidation.Subject] = []
        var seen = Set<String>()

        for entity in entities {
            let identifier = entity.normalizedValue ?? entity.value
            guard !identifier.isEmpty else { continue }
            let kind: MemoryObject.SubjectKind?
            switch entity.kind {
            case .person: kind = .person
            case .organization, .vendor, .client: kind = .organization
            case .project: kind = .project
            case .deliverable: kind = .deliverable
            default: kind = nil
            }
            if let kind {
                let key = "\(kind.rawValue)|\(identifier)"
                if seen.insert(key).inserted {
                    out.append(.init(kind: kind, identifier: identifier))
                }
            }
        }

        // Fallback: when NLTagger misses person/org names (very common
        // in short emails) mine email-address entities for their domain
        // and treat each domain stem as an organization invalidation so
        // the MemoryDistiller still fires for this subject.
        for entity in entities where entity.kind == .emailAddress {
            let addr = entity.normalizedValue ?? entity.value
            // Mail infrastructure is neither an organization nor a subject: a
            // Message-ID host gave the live ledger orgs named "MAIL"
            // (mail.gmail.com) and "Hxcore" (hxcore.ol). Skip before deriving
            // any label from the domain.
            guard !EmailAddressHygiene.isMachineGenerated(addr) else { continue }
            guard let at = addr.firstIndex(of: "@") else { continue }
            let domain = String(addr[addr.index(after: at)...])
            guard let head = domain.split(separator: ".").first.map(String.init),
                  !head.isEmpty else { continue }
            let label = head
                .split(separator: "-")
                .map { token -> String in
                    let s = String(token)
                    if s.count <= 4 && s.allSatisfy(\.isLetter) {
                        return s.uppercased()
                    }
                    return s.prefix(1).uppercased() + s.dropFirst().lowercased()
                }
                .joined(separator: " ")
            guard label.count > 2 else { continue }
            let key = "organization|\(label)"
            if seen.insert(key).inserted {
                out.append(.init(kind: .organization, identifier: label))
            }
        }

        return out
    }

    /// HISTORY Phase A — rebuild an Entity with its quality_tier
    /// computed from value + kind + source. Pure value transform;
    /// the original Entity is immutable, so we produce a fresh
    /// instance with the same fields plus the tier.
    private nonisolated func annotate(
        _ entity: Entity,
        source: QualityTierClassifier.Source
    ) -> Entity {
        let tier = QualityTierClassifier.tier(
            value: entity.value,
            kind: entity.kind,
            source: source
        )
        return Entity(
            id: entity.id,
            kind: entity.kind,
            value: entity.value,
            normalizedValue: entity.normalizedValue,
            sourceObjectID: entity.sourceObjectID,
            sourceRange: entity.sourceRange,
            confidence: entity.confidence,
            attributes: entity.attributes,
            qualityTier: tier
        )
    }
}
