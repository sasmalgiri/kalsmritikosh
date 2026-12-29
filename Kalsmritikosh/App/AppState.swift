//
//  AppState.swift
//  Kalsmritikosh
//
//  Single root container. Owns every long-lived service from Storage
//  through Brain. Wires capability resolution, incremental updates,
//  background compression, FolderWatcher → IngestCoordinator, and
//  embedding caching.
//

import Foundation
import Observation
import OSLog
import NaturalLanguage

/// Tiny Sendable counter for the parallel `ingestAllRoots()` task group.
/// Kept at file scope so callers can pass it across actor boundaries.
public actor IngestCounter {
    public private(set) var value: Int = 0
    public init() {}
    public func increment() { value += 1 }
}

/// Cooperative pause/stop shared between the (nonisolated) bulk-ingest loop and
/// the coordinator's embedding drain. Callers hit `checkpoint()` at safe points:
/// it returns `false` when a Stop was requested (caller should break) and blocks
/// while Paused. No forced cancellation — work already in flight (one file's
/// atomic commit) always finishes, so the ledger is never left half-written.
public actor IngestControl {
    private var paused = false
    private var stopped = false
    public init() {}

    public func pause()  { paused = true }
    public func resume() { paused = false }
    public func stop()   { stopped = true; paused = false }
    /// Call when a fresh bulk pass begins so a prior Stop doesn't leak in.
    public func reset()  { paused = false; stopped = false }
    public var isStopped: Bool { stopped }
    public var isPaused: Bool { paused }

    /// Safe point: `false` → stop (break the loop); otherwise waits out any pause
    /// and returns `true` to continue.
    public func checkpoint() async -> Bool {
        if stopped { return false }
        while paused && !stopped {
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        return !stopped
    }
}

@MainActor
@Observable
public final class AppState {
    public enum Phase: Sendable {
        case starting
        case ready
        case failed(String)
        /// W2-7 — the ledger is encrypted and this Mac does not hold a key that opens it.
        case needsRecoveryKey(String)
    }

    public private(set) var phase: Phase = .starting
    /// W2-7 — shown on the starting screen while the one-time encryption of an older ledger runs.
    public private(set) var bootNote: String?
    /// W2-7 — a recovery key the person entered, used by the next boot attempt only.
    @ObservationIgnored var bootRecoveryKey: LedgerKey?
    /// W2-7 — the boot arguments to resume with once the ledger is unlocked.
    @ObservationIgnored var pendingBoot: (databaseURL: URL?, suppressAutoReingest: Bool)?
    /// GUI walk D1 — the boot now running, awaited by any concurrent caller instead of starting a second one.
    @ObservationIgnored private var bootInFlight: Task<Void, Never>?
    /// GUI walk D1 — the once-per-AppState launch sequence (`startOnce`); a second window attaches to it.
    @ObservationIgnored private var startupTask: Task<Void, Never>?
    /// Deep dive 2026-11-14 batch 1 — the ledger the running boot opens (nil = the default location), so a concurrent
    /// boot asking for a different ledger is refused instead of silently given this one.
    @ObservationIgnored private var bootInFlightURL: URL?
    /// Deep dive 2026-11-14 batch 1 — the launch sequence, kept so "Try again" on the failed screen can run it again.
    @ObservationIgnored private var lastStartup: (@MainActor () async -> Void)?
    /// GUI walk D1 — how many boots actually ran (tests read it).
    @ObservationIgnored public private(set) var bootRunCount = 0
    public let bookmarks: BookmarkStore

    /// Live count of in-flight ingest tasks. The UI banner reads this
    /// to show "Ingesting N file(s)…" so the user is never wondering
    /// whether work is happening.
    public private(set) var ingestActiveCount: Int = 0
    /// Most recent finished file's display name (for the banner subtext
    /// — "last: invoice-432.eml"). Cleared when the counter hits 0.
    public private(set) var ingestLastFile: String?
    /// The file being ingested RIGHT NOW — so a slow/stuck file is visible
    /// (e.g. a large mailbox that takes minutes). Cleared when idle.
    public private(set) var ingestCurrentFile: String?

    /// User-facing ingest run state driving the Pause / Resume / Stop controls
    /// in the live panel. `.paused` idles the pipeline BETWEEN files (never
    /// mid-record, so the per-document atomic commit stays intact); `.stopping`
    /// ends the current bulk pass at the next safe checkpoint.
    public enum IngestRunState: String, Sendable { case idle, running, paused, stopping }
    public private(set) var ingestRunState: IngestRunState = .idle

    /// ING-002 — the last bulk ingest's collected outcome (how many succeeded and which
    /// files could not be processed). nil until a batch has run. Surfaced so the UI can
    /// report failures instead of only a success count.
    public private(set) var lastIngestSummary: IngestBatchSummary?

    /// Cooperative pause/stop flag shared with the nonisolated bulk-ingest loop
    /// AND the coordinator's background embedding drain. Both consult it at safe
    /// checkpoints (between files / between embed batches).
    public let ingestControl = IngestControl()

    /// Set at boot when the only available local reasoning model does NOT fit
    /// this Mac comfortably (≤70% RAM) — e.g. a 26 GB model on a 16 GB device.
    /// The UI surfaces a consent prompt recommending a device-suitable model to
    /// pull via Ollama. nil = a fitting model is present (nothing to suggest).
    /// The heavy model keeps working until the user agrees to install the lighter one.
    public private(set) var pendingModelSuggestion: OllamaSetupAdvisor.ModelSuggestion?
    /// 0…1 while a recommended model is downloading; nil when idle.
    public private(set) var modelInstallProgress: Double?

    // Idle maintenance (idle-driven summarization/distillation). The UI
    // shows a banner when a pass is running so the user knows the app is
    // working while their machine is idle — and that it stops the moment
    // they return.
    public private(set) var maintenanceActive: Bool = false
    /// Human-readable status line for the maintenance banner.
    public private(set) var maintenanceStatus: String?
    /// M3 — last topic build: (topics written, of those AI-prose-polished). Lets
    /// Settings/Live show how many topics the model actually touched vs the
    /// deterministic spine. nil until the first build.
    public internal(set) var lastTopicBuild: (built: Int, polished: Int)?
    /// When the last maintenance transition happened (for "· 2m ago").
    public private(set) var maintenanceLastEventAt: Date?

    /// True while an "Ask first" prompt is waiting for the user's answer.
    public private(set) var maintenanceAskPending: Bool = false
    private var maintenanceAskContinuation: CheckedContinuation<Bool, Never>?

    /// True when the user resumed keyboard/mouse activity while an idle
    /// background scan (gap + contradiction maintenance) was mid-pass —
    /// drives the sidebar "keep scanning or stop?" card (owner decision
    /// 2026-08-15: the idle start is fine, but resuming should ask).
    public private(set) var scanContinuePromptPending: Bool = false
    /// The in-flight idle maintenance pass; the card's Stop cancels it at
    /// the next rule boundary (the prior derived layer is preserved).
    private var idleMaintenanceScan: Task<Int, Never>?

    /// True while a memory-distillation pass is running (on-demand button or
    /// the idle background pass). Guards against overlapping runs and lets the
    /// UI disable the "Distill memory now" button while it's working.
    public private(set) var isDistillingMemory: Bool = false

    /// Applied on the main actor whenever the idle scheduler transitions.
    /// Silent in Automatic mode — we still track `maintenanceActive` for
    /// internal logic but never surface a banner.
    func applyMaintenanceEvent(_ event: MaintenanceEvent) {
        let silent = FeatureFlags.shared.maintenanceMode == .automatic
        maintenanceLastEventAt = Date()
        switch event {
        case .started:
            maintenanceActive = true
            maintenanceStatus = silent ? nil : "Tidying your knowledge while your Mac is idle…"
        case .completed(let rows):
            maintenanceActive = false
            maintenanceStatus = silent ? nil : "Maintenance complete · \(rows) memories refreshed"
        case .paused:
            maintenanceActive = false
            maintenanceStatus = silent ? nil : "Maintenance paused — you're back"
        }
    }

    /// Policy gate consulted by the scheduler before each pass. Off →
    /// never; Automatic / Notify → always; Ask → surface a prompt and
    /// await the user's choice.
    func maintenanceGate() async -> Bool {
        switch FeatureFlags.shared.maintenanceMode {
        case .off:
            return false
        case .automatic, .notify:
            return true
        case .ask:
            guard !maintenanceAskPending else { return false }
            maintenanceAskPending = true
            maintenanceStatus = String(localized: "Run maintenance now? Your Mac is idle.", bundle: L10n.bundle)
            maintenanceLastEventAt = Date()
            let answer = await withCheckedContinuation { cont in
                maintenanceAskContinuation = cont
            }
            maintenanceAskPending = false
            maintenanceStatus = nil
            return answer
        }
    }

    /// Called by the UI when the user answers the "Ask first" prompt.
    public func respondToMaintenancePrompt(_ run: Bool) {
        maintenanceAskContinuation?.resume(returning: run)
        maintenanceAskContinuation = nil
        maintenanceAskPending = false
    }

    /// Called by the UI when the user answers the "background work running —
    /// continue or stop?" card. Stop cancels the in-flight maintenance pass
    /// at its next rule boundary (prior derived layers stay intact) AND
    /// pauses the ingest/enrichment pipeline (resumable from the Live panel —
    /// nothing in flight is left half-written). Continue suppresses re-asking
    /// until the current busy episode fully ends.
    public func respondToScanContinuePrompt(continueScanning: Bool) {
        if continueScanning {
            resumePromptSuppressed = true
        } else {
            idleMaintenanceScan?.cancel()
            if ingestRunState == .running || ingestActiveCount > 0 { pauseIngest() }
        }
        scanContinuePromptPending = false
    }

    /// Once the user chose Continue for this busy episode, don't re-ask on
    /// every later idle/return cycle — cleared when all work goes quiet.
    private var resumePromptSuppressed = false
    private var idleResumeWatcher: Task<Void, Never>?

    /// Any long-running background work in flight: bulk ingest, per-file
    /// enrichment activity, or the idle maintenance scan.
    private var backgroundWorkInFlight: Bool {
        ingestRunState == .running || ingestActiveCount > 0 || idleMaintenanceScan != nil
    }

    /// True while a bulk (re)ingest is running (or files are still in flight, or a
    /// pre-count has set the planned total). The idle maintenance pass reads this
    /// to DEFER topic-building until the whole corpus is in: topics are a whole-
    /// archive derived layer, so building them mid-ingest stamps a partial,
    /// document-shaped set (owner Q 2026-09-21). The ingest path itself rebuilds
    /// topics at clean completion, so nothing is lost by waiting.
    public var isBulkIngestActive: Bool {
        ingestRunState == .running || ingestActiveCount > 0 || ingestPlannedFileTotal > 0
    }

    /// Owner decision 2026-08-15 (generalized): whenever the user RETURNS
    /// from ≥90s of inactivity while background work is running, raise the
    /// continue-or-stop card. This watcher covers the minutes-long work
    /// (ingest + enrichment) that the per-scan watcher was too narrow for.
    private func startIdleResumeWatcher() {
        idleResumeWatcher?.cancel()
        idleResumeWatcher = Task { [weak self] in
            var wasIdle = false
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard let self else { return }
                let idle = SystemActivity.isIdle(threshold: 90)
                let busy = self.backgroundWorkInFlight
                if !busy {
                    // Episode over — clear suppression and any stale card.
                    self.resumePromptSuppressed = false
                    if self.scanContinuePromptPending { self.scanContinuePromptPending = false }
                } else if wasIdle && !idle && !self.resumePromptSuppressed {
                    self.scanContinuePromptPending = true
                }
                wasIdle = idle
            }
        }
    }

    /// Shared memory-distillation core used by BOTH the on-demand "Distill
    /// memory now" button and the idle background pass. The ledger-first engine
    /// does no distillation at ingest (minimum-LLM promise), so this is the one
    /// place `memory_objects` gets built for the top subjects in the ledger.
    /// Safe to call repeatedly — a run already in progress is a no-op. Surfaces
    /// progress on the maintenance banner so the user sees it working. Returns
    /// the number of subjects distilled.
    @discardableResult
    public func distillMemory(maxPerKind: Int = 200) async -> Int {
        guard let distiller = memoryDistiller, !isDistillingMemory else { return 0 }
        isDistillingMemory = true
        let activity = beginProcess("Distilling memory")
        defer { finishProcess(activity) }
        let bannerWasActive = maintenanceActive
        maintenanceActive = true
        maintenanceStatus = String(localized: "Distilling memory…", bundle: L10n.bundle)
        maintenanceLastEventAt = Date()

        let produced = await distiller.distillTopSubjects(maxPerKind: maxPerKind)

        isDistillingMemory = false
        maintenanceActive = bannerWasActive
        maintenanceStatus = String(localized: "Memory distilled · \(produced.count) subject(s) refreshed", bundle: L10n.bundle)
        maintenanceLastEventAt = Date()
        KalsmritikoshLog.app.info("Memory distillation complete: \(produced.count, privacy: .public) subject(s)")
        return produced.count
    }

    // Storage
    public private(set) var database: Database?
    public private(set) var vectorStore: SQLiteVectorStore?
    public private(set) var files: FilesRepository?
    public private(set) var objects: KnowledgeObjectRepository?
    public private(set) var chunks: ChunksRepository?
    public private(set) var genericFacts: GenericFactRepository?
    /// OPS-003D — screen-level scope filter; resolves KO/chunk sensitivity for view layers.
    public private(set) var sensitiveScopes: SensitiveScopeRepository?
    /// OPS-003D.1 — fail-closed screen gate for all view layers, wired once here.
    public private(set) var screenAuthorizer: ScreenScopeAuthorizer?
    /// OPS-003D.1.2 — single production path for all SensitiveScope mutations.
    /// Callers must use this service; the architecture guard enforces the contract.
    public private(set) var mutationService: SensitiveScopeMutationService?
    /// OPS-003D.1.1 — bumped whenever a sensitive-scope assignment is created or revoked.
    /// SourceViewer, EvidenceViewer, and EventDetailSheet include this in their .task(id:)
    /// identity so open views revalidate immediately when policy changes.
    public private(set) var sensitiveScopeRevision: Int = 0

    /// Called automatically by the policyChanges observer wired in setup(). Bumps
    /// sensitiveScopeRevision so that AuthorizationTaskID-keyed tasks re-fire.
    public func notifyScopePolicyChanged() {
        sensitiveScopeRevision += 1
    }

    /// Exposed for the retrieval self-eval (recall@k on the user's own data).
    public private(set) var embedder: (any Embedder)?
    public private(set) var entities: EntitiesRepository?
    public private(set) var events: EventsRepository?
    public private(set) var summariesRepo: SummariesRepository?
    public private(set) var relationships: RelationshipsRepository?
    public private(set) var memoryRepo: MemoryRepository?
    /// Universal History program — canonical subject-scoped reconstruction engine
    /// and its versioned artifact store (both over the one ledger).
    public private(set) var historyEngine: HistoryReconstructionEngine?
    public private(set) var historyArtifacts: HistoryArtifactRepository?
    public private(set) var conversations: ConversationsRepository?
    /// Ledger-AI v28 — closed-corpus answer contract stores. A corpus
    /// snapshot is taken per answer; the answer + its claims + evidence
    /// are persisted so "Why this answer?" can reconstruct the ledger
    /// state each answer was produced against.
    public private(set) var corpusSnapshots: CorpusSnapshotRepository?
    public private(set) var answerLedger: AnswerLedgerRepository?
    /// System 2 (Hot/Warm/Cold) — per-document importance + tier.
    public private(set) var enrichment: EnrichmentStatusRepository?
    /// System 3 — inferred missing-evidence gap nodes.
    public private(set) var gapNodes: GapNodeRepository?
    public private(set) var monitorSnapshots: MonitorSnapshotRepository?

    // MARK: - Unified activity tracker
    /// Every long-running task the user should see — title, start time, progress,
    /// ETA. The live panel + dashboard render this. Determinate tasks set a total.
    public private(set) var activeProcesses: [ProcessActivity] = []

    /// True total files to process during a bulk (re)ingest, pre-counted by
    /// walking the bookmarked roots BEFORE ingesting — so the progress bar's
    /// denominator is the WHOLE corpus, not just the files discovered so far
    /// (which made it read ~100% while only ~12% done). 0 = no bulk pass active.
    public private(set) var ingestPlannedFileTotal: Int = 0

    /// Set/clear the pre-counted bulk-ingest total (MainActor mutator).
    public func setIngestPlannedTotal(_ n: Int) { ingestPlannedFileTotal = max(0, n) }

    // MARK: - Ingest run control (Pause / Resume / Stop)

    /// Pause the whole pipeline — the bulk-ingest loop idles between files and
    /// the background embedding drain idles between batches. Nothing in flight
    /// is interrupted, so no record is left half-written.
    public func pauseIngest() {
        ingestRunState = .paused
        Task { await ingestControl.pause(); await ingest?.setDrainPaused(true) }
    }

    /// Resume after a pause.
    public func resumeIngest() {
        ingestRunState = .running
        Task { await ingestControl.resume(); await ingest?.setDrainPaused(false) }
    }

    /// Stop the current bulk pass at the next safe checkpoint and halt the
    /// embedding drain. Already-ingested files stay; a later ingest resumes the
    /// remaining ones (content-hash dedup skips what's done).
    public func stopIngest() {
        ingestRunState = .stopping
        Task {
            await ingestControl.stop()
            await ingest?.setDrainPaused(false)
            await ingest?.stopEmbeddingDrain()
        }
    }

    /// True while any background task the user could want to halt is in flight:
    /// the bulk (re)ingest pass (running / paused / stopping), the embedding
    /// drain that rides it, or the idle maintenance scan. Drives the always-
    /// visible "Stop all" control and the mode-switch confirmation — the button
    /// only appears while there is actually something to stop.
    public var hasStoppableBackgroundWork: Bool {
        ingestRunState == .running
            || ingestRunState == .paused
            || ingestRunState == .stopping
            || idleMaintenanceScan != nil
    }

    /// STOP ALL — one action that halts every stoppable background task at its
    /// next safe checkpoint: the bulk ingest pass, its background embedding
    /// drain, and the idle maintenance scan. Nothing in flight is force-killed
    /// (a document's atomic commit always finishes, so the ledger is never left
    /// half-written); already-finished work stays and a later run resumes the
    /// remainder via content-hash dedup. Idempotent — safe to call when idle.
    public func stopAllBackgroundWork() {
        // Only drive the ingest stop when a bulk pass owns the run state, so its
        // `defer { ingestRunState = .idle }` resets us. Calling it while idle
        // would strand the UI at "Stopping…" with nothing to reset it.
        if ingestRunState == .running || ingestRunState == .paused {
            stopIngest()
        }
        idleMaintenanceScan?.cancel()
        idleMaintenanceScan = nil
        scanContinuePromptPending = false
    }

    // MARK: - Add files (user-initiated ingest)

    /// Ingest user-picked files (from an "Add files" button) into the private
    /// archive with the full pipeline, tracked on the live panel so the user sees
    /// progress. Picker URLs are sandbox security-scoped, so access is started per
    /// file for the read. Folders are handled by the Sources watcher, not here.
    /// W1-9 — the visible queue for added files (used when its module is on).
    public func noteIngestFile(current name: String?, finished: Bool = false) {
        if finished { ingestLastFile = name } else { ingestCurrentFile = name }
    }

    public func ingestFiles(_ urls: [URL]) async {
        guard let ingest, !urls.isEmpty else { return }
        guard PurchaseCenter.shared.allowPaidAction("add documents", importing: true) else { return }   // §11 — a paid action
        // Unified path AI-36 (owner 2026-11-22, round 2) — not tested yet. Once per import: AI for this import or not.
        if ImportAIPermission.scope == nil {
            let grant = await ImportAIConsent.decide(for: urls)
            await ImportAIPermission.$scope.withValue(grant) { await ingestFiles(urls) }
            return
        }
        if ProductModuleFlags.isEnabled(.importQueue) {
            importQueue.enqueue(urls, state: self)
            return
        }
        let activity = beginProcess("Adding \(urls.count) file(s)…", total: urls.count)
        defer { finishProcess(activity); ingestCurrentFile = nil }
        var done = 0
        var outcomes: [ImportOutcome] = []   // W1-3 import receipt
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            ingestCurrentFile = url.lastPathComponent
            do {
                _ = try await ingest.ingest(fileAt: url, intent: .fullAvailable)
                ingestLastFile = url.lastPathComponent
                outcomes.append(ImportOutcome(url: url, error: nil))
            } catch {
                KalsmritikoshLog.app.error("Add-files ingest failed for \(url.lastPathComponent, privacy: .private): \(error.localizedDescription, privacy: .private)")
                outcomes.append(ImportOutcome(url: url, error: error.localizedDescription))
            }
            done += 1
            updateProcess(activity, done: done)
        }
        await writeImportReceipt(outcomes)
        await runPostIngestChecksSinceLast()   // W3-4 / N-11
    }

    /// Sources ▸ Needs attention ▸ Read again — read one file whose last read failed. The file is
    /// opened under its folder's bookmark (or its own access, for a file added on its own); an
    /// unchanged file whose last read failed is re-parsed, not skipped. Returns what happened.
    public func readAgain(_ url: URL) async -> String {
        guard let ingest else { return "The ledger is not open yet." }
        guard PurchaseCenter.shared.allowPaidAction("read your folders", importing: true) else { return PaidUse.refusal("read your folders", importing: true)?.reason ?? "Reading documents needs a subscription." }
        var opened: URL?
        for root in bookmarks.roots {
            guard let r = try? bookmarks.resolve(root) else { continue }
            if url.standardizedFileURL.path.hasPrefix(r.standardizedFileURL.path + "/") { opened = r; break }
            bookmarks.stopAccessing(r)
        }
        defer { if let opened { bookmarks.stopAccessing(opened) } }
        let scoped = opened == nil && url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let r = try await IngestCoordinator.$explicitReread.withValue(true) {
                try await ingest.ingest(fileAt: url, intent: .fullAvailable)
            }
            await runPostIngestChecksSinceLast()
            if r.processingStatus == .failed { return "Still unreadable: \(r.processingDetail ?? "no reason recorded")" }
            return "Read \(url.lastPathComponent): \(r.chunkCount) passage\(r.chunkCount == 1 ? "" : "s")."
        } catch {
            KalsmritikoshLog.app.error("Read again failed for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .private)")
            return "Could not read \(url.lastPathComponent): \(error.localizedDescription)"
        }
    }

    /// A4 — Sources ▸ Needs attention ▸ Read with AI: a scan the Mac could not read is sent, page images
    /// in batches, to the Online provider (each batch previewed and consented). Evidence reading W2 (owner 2026-12-18):
    /// the transcription is kept as a draft reading of the original's pages for review (TranscriptionReviewRepository),
    /// not added as a separate document. Returns what happened.
    public func readWithAI(_ url: URL) async -> String {
        guard ingest != nil else { return "The ledger is not open yet." }
        guard PurchaseCenter.shared.allowPaidAction("read your folders", importing: true) else { return PaidUse.refusal("read your folders", importing: true)?.reason ?? "Reading documents needs a subscription." }
        guard OnlineSettings.cloudAllowed else {
            return AIRegion.current.explanation ?? "Read with AI needs Online mode: switch it on in Settings ▸ Modules and choose AI Included or your own provider."
        }
        guard let provider = onlineProvider, await provider.isAvailable() else { return OnlineCloudProvider.OnlineError.notAvailable.localizedDescription }
        var opened: URL?
        for root in bookmarks.roots {
            guard let r = try? bookmarks.resolve(root) else { continue }
            if url.standardizedFileURL.path.hasPrefix(r.standardizedFileURL.path + "/") { opened = r; break }
            bookmarks.stopAccessing(r)
        }
        defer { if let opened { bookmarks.stopAccessing(opened) } }
        let scoped = opened == nil && url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let (images, total, originalSHA) = try ScanRescue.pageImages(of: url)   // Speed PERF-24 (owner 2026-11-23) — not tested yet: one read
            // Evidence reading W2 (owner 2026-12-18) — the reading is attached to the original in the ledger, so the original
            // must be there: checked before anything is sent.
            guard let db = database else { return "The ledger is not open yet." }
            let review = TranscriptionReviewRepository(database: db)
            guard let target = try await review.versionForOriginal(sha256: originalSHA) else {
                return String(localized: "readWithAI.notInLedger",
                              defaultValue: "“\(url.lastPathComponent)” is not in the ledger yet, so its reading would have nowhere to go. Add the file first. Nothing was sent.",
                              table: "Shell", bundle: L10n.bundle, comment: "Read with AI: the original file is not in the ledger; nothing was sent to the AI.")
            }
            // Speed PERF-22 (owner 2026-11-23) — not tested yet. The page batches run under an AIMD limiter (start 2, capped
            // by the worker budget, halved on overload); each finished batch is checkpointed beside the rescue folder
            // (keyed by the original's SHA-256), so a retry after a failure sends only the batches still missing.
            let starts = Array(stride(from: 0, to: images.count, by: ScanRescue.pagesPerRequest))
            let fileName = url.lastPathComponent
            let checkpoint = (try? ScanRescue.folder()).map { $0.appendingPathComponent(".parts", isDirectory: true)
                .appendingPathComponent(originalSHA, isDirectory: true) }
            if let checkpoint {
                do { try FileManager.default.createDirectory(at: checkpoint, withIntermediateDirectories: true) } catch {
                    KalsmritikoshLog.app.error("Read with AI: no checkpoint folder (batches are not kept): \(error.localizedDescription, privacy: .private)")
                }
            }
            let parts = try await AdaptiveConcurrency.map(starts, cap: min(4, AdaptiveConcurrency.aiCap())) { start in
                let kept = checkpoint?.appendingPathComponent("\(start).txt")
                if let kept, let text = try? String(contentsOf: kept, encoding: .utf8) { return text }
                let batch = Array(images[start..<min(start + ScanRescue.pagesPerRequest, images.count)])
                let text = try await provider.readPageImages(batch, fileName: fileName)
                if let kept {
                    do { try text.write(to: kept, atomically: true, encoding: .utf8) } catch {
                        KalsmritikoshLog.app.error("Read with AI: batch not checkpointed: \(error.localizedDescription, privacy: .private)")
                    }
                }
                return text
            }
            if let checkpoint {
                do { try FileManager.default.removeItem(at: checkpoint) } catch {
                    KalsmritikoshLog.app.error("Read with AI: checkpoint not removed: \(error.localizedDescription, privacy: .private)")
                }
            }
            // Evidence reading W2 (owner 2026-12-18; Human Review brief §2 row 2) — each batch's reply is kept verbatim as a raw
            // reading of the ORIGINAL's pages (split by page when the reply marks its pages), a draft for review. It is not
            // imported as a separate document (no reimport, no double counting) and is case text only once a person approves it.
            guard parts.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
                return ScanRescue.RescueError.nothingReturned.localizedDescription
            }
            let model = OnlineSnapshot.current().model
            var kept = 0
            for (start, reply) in zip(starts, parts) {
                let pages = Array((start + 1)...min(start + ScanRescue.pagesPerRequest, images.count))
                let byPage = AIPageReadingPlan.split(reply, pages: pages)
                let readings: [(TranscriptionSpan, String)] = byPage.isEmpty
                    ? [(.pages(pages.first ?? 1, pages.last ?? 1), reply)]
                    : byPage.sorted { $0.key < $1.key }.map { (.page($0.key), $0.value) }
                for (span, text) in readings {
                    try await review.recordRawReading(sourceVersionID: target.sourceVersionID, objectID: target.objectID, span: span, method: .ai,
                                                      engine: model, origin: .scanRescue, text: text)
                    kept += 1
                }
            }
            return String(localized: "readWithAI.keptForReview",
                          defaultValue: "Kept the AI reading of “\(url.lastPathComponent)” as a draft for review (pages read: \(images.count) of \(total); readings kept: \(kept)). It is not used in any case until a person compares it with the original and approves it.",
                          table: "Shell", bundle: L10n.bundle,
                          comment: "Read with AI: the reply was kept as a draft transcription of the original, awaiting review; pages read, pages in the file, file name, number of readings kept.")
        } catch is CancellationError {
            return "Stopped. Nothing was added."
        } catch {
            KalsmritikoshLog.app.error("Read with AI failed for \(url.lastPathComponent, privacy: .private): \(error.localizedDescription, privacy: .private)")
            return "Not read with AI: \(error.localizedDescription)"
        }
    }

    // MARK: - Device-suitable model install (consent-gated)

    /// User declined the suggested lighter model — hide the prompt for this session.
    public func dismissModelSuggestion() { pendingModelSuggestion = nil }

    /// Pull the recommended device-suitable model via Ollama (only after the user
    /// consents in the UI), streaming progress, then register it as a provider so
    /// the resolver can prefer it over the heavy one. No download happens without
    /// this explicit call.
    public func installRecommendedModel() async {
        // Ollama is an internal/DEBUG-only provider path (GOV-001): the release
        // build must never download via or register a network-backed provider,
        // so this action compiles to a no-op outside DEBUG.
        #if DEBUG
        guard let sug = pendingModelSuggestion, let capabilities else { return }
        let base = URL(string: "http://localhost:11434")!
        let proc = beginProcess("Downloading \(sug.displayName)…")
        modelInstallProgress = 0
        let installer = OllamaInstaller(baseURL: base)
        var ok = false
        let stream = await installer.pull(modelTag: sug.modelTag)
        for await result in stream {
            switch result {
            case .success(let p):
                modelInstallProgress = p.fractionComplete
                if p.totalBytes > 0 { updateProcess(proc, done: Int(p.completedBytes), total: Int(p.totalBytes)) }
                if p.isComplete { ok = true }
            case .failure(let e):
                KalsmritikoshLog.app.error("Model pull failed: \(String(describing: e), privacy: .public)")
            }
        }
        finishProcess(proc)
        modelInstallProgress = nil
        if ok {
            await capabilities.register(OllamaProvider(
                id: "provider.local.network.\(sug.modelTag)",
                baseURL: base,
                modelTag: sug.modelTag,
                embeddingModelTag: "nomic-embed-text",
                enabled: true,
                displayName: "Ollama \(sug.modelTag)",
                tier: .medium
            ))
            KalsmritikoshLog.app.info("Installed + registered device-suitable model \(sug.modelTag, privacy: .public)")
            pendingModelSuggestion = nil
        }
        #endif
    }

    /// Count regular, non-hidden files under `urls` — a fast pre-pass (no file
    /// reads) so ingest progress has an honest denominator. Nonisolated: pure FS.
    /// Extensions ingestion skips (audio/video, deferred format) — excluded from
    /// the progress denominator so the honest bar still reaches 100%.
    private nonisolated static let mediaExtensions: Set<String> = [
        "mp3", "wav", "m4a", "aac", "aiff", "caf", "flac", "3gp", "3gpp",
        "mp4", "mov", "avi", "mkv", "m4v", "wmv", "flv", "webm"
    ]

    /// Pre-count the units of ingest work under `urls`: each non-media file is 1
    /// unit, but a mailbox (.mbox) is counted as its MESSAGE COUNT — because one
    /// 91 MB Sent.mbox expands into hundreds of messages, and treating it as "1
    /// file" made the bar sit at ~95% for the entire (long) mbox pass. Message
    /// count is a fast mmap'd scan of the "\nFrom " separators.
    nonisolated func countRegularFiles(in urls: [URL]) -> Int {
        let mboxSep: [UInt8] = [0x0A, 0x46, 0x72, 0x6F, 0x6D, 0x20]   // "\nFrom "
        var n = 0
        for url in urls {
            let e = FileManager.default.enumerator(
                at: url, includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            )
            while let next = e?.nextObject() as? URL {
                guard (try? next.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                let ext = next.pathExtension.lowercased()
                if Self.mediaExtensions.contains(ext) { continue }
                if ext == "mbox" || ext == "mbx" {
                    if let data = try? Data(contentsOf: next, options: .mappedIfSafe) {
                        n += max(1, Self.countPattern(mboxSep, in: data) + 1)  // +1: first message has no leading \n
                    } else { n += 1 }
                } else {
                    n += 1
                }
            }
        }
        return n
    }

    /// Count non-overlapping occurrences of a short byte pattern in `data`
    /// (mmap-friendly linear scan). Used to size a mailbox by its message count.
    private nonisolated static func countPattern(_ pattern: [UInt8], in data: Data) -> Int {
        guard !pattern.isEmpty, data.count >= pattern.count else { return 0 }
        return data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Int in
            let bytes = raw.bindMemory(to: UInt8.self)
            var count = 0, i = 0
            let n = bytes.count, m = pattern.count
            while i <= n - m {
                if bytes[i] == pattern[0] {
                    var k = 1
                    while k < m && bytes[i + k] == pattern[k] { k += 1 }
                    if k == m { count += 1; i += m; continue }
                }
                i += 1
            }
            return count
        }
    }

    /// Register a task. Returns its id for update/finish.
    @discardableResult
    public func beginProcess(_ title: String, total: Int? = nil, id: UUID = UUID()) -> UUID {
        let a = ProcessActivity(id: id, title: title, unitsTotal: total)
        activeProcesses.append(a)
        return a.id
    }

    public func updateProcess(_ id: UUID, done: Int, total: Int? = nil) {
        guard let i = activeProcesses.firstIndex(where: { $0.id == id }) else { return }
        activeProcesses[i].unitsDone = done
        if let total { activeProcesses[i].unitsTotal = total }
    }

    public func finishProcess(_ id: UUID) {
        activeProcesses.removeAll { $0.id == id }
    }
    /// System 3 — persisted conflicts between simultaneously-supported claims.
    public private(set) var contradictions: ContradictionsRepository?
    /// T17 — append-only human-review ledger over reconstructed facts.
    public private(set) var factReviews: FactReviewsRepository?
    /// T18 — append-only chain-of-custody ledger over source files.
    public private(set) var custody: CustodyRepository?
    /// AUD-CHAIN — tamper-evident hash chain sealing the custody + review
    /// ledgers; drives the Audit view's "Verify integrity" action.
    public private(set) var auditChain: AuditChainService?
    /// §16 — append-only derived-objects ledger (query-time extractions).
    public private(set) var derivedObjects: DerivedObjectsRepository?
    /// A2 — canonical structural evidence store (typed blocks + versions).
    public private(set) var evidenceStore: EvidenceStore?
    /// PERF.2 — durable deferred-enrichment job ledger.
    public private(set) var enrichmentJobs: EnrichmentJobRepository?
    /// TBJ-FINAL — durable time-bounded Job planning envelope over the existing task / deadline /
    /// workflow authorities. Live from boot; consumed by the persona shell's "My Work" surface in a
    /// later stage. It is NOT a second task or deadline system — see JobRepository.
    public private(set) var jobs: JobRepository?
    /// LAB-001 — the ONE canonical Workbench / DataLab dataset authority (supersedes the EvidenceDataset
    /// prototype). Live from boot over the shared ledger; consumed by the DataLab surfaces (LAB-004+).
    public private(set) var workbenchDatasets: WorkbenchDatasetRepository?
    /// LAB-002 — the safe transformation engine's authoritative writer/reader over the same dataset
    /// ledger. Computes with the pure WorkbenchTransformEngine (no `eval`) and persists reproducible,
    /// audited derived values. Live from boot; consumed by the DataLab surfaces (LAB-004+).
    public private(set) var workbenchTransforms: WorkbenchTransformRepository?
    /// LAB-003 — the scenario overlay authority (non-destructive what-if branches with undo/redo and
    /// reviewed promotion) over the same dataset ledger. Live from boot; consumed by the DataLab
    /// surfaces (LAB-004+). Never mutates canonical evidence.
    public private(set) var workbenchScenarios: WorkbenchScenarioRepository?
    /// LAB-005 — the deterministic evidence-quality analyzer over the dataset/scenario ledger (missing
    /// values, stale/inaccessible sources, unsupported transformations, unreviewed scenario values, …).
    /// Pure read-only analysis; never mutates canonical evidence. Live from boot once the dataset +
    /// scenario authorities are constructed.
    public private(set) var workbenchDataQuality: WorkbenchDataQualityAnalyzer?
    /// SHELL-001 — the shared macOS shell's durable navigation-session autosave/resume (browser-style
    /// Back/Forward location history, distinct from workflow Prev/Next). Live from boot; restores the
    /// exact location on relaunch. Pure shell state — touches no canonical evidence.
    public private(set) var shellSession: ShellSessionRepository?
    /// WORK-CENTER — the SAP-style guided workflow runner's numbered-document ledger (schema v105):
    /// WF- run documents plus the IMP/RPT/PRD/… documents each confirmed step posts, with transactional
    /// TYPE-YEAR-#### number ranges. Documents REFERENCE work done in the shared surfaces (soft refs);
    /// they fork no canonical evidence. Live from boot.
    public private(set) var workCenter: WorkCenterRepository?
    /// SHELL-003 — the ONE background-work gate: every optional/deferred worker asks this instead of
    /// checking idle independently. Composes the shared QueryPriorityGate + SystemActivity + the user's
    /// background preference into a single P0–P6 decision, so background maintenance never competes with
    /// foreground user work.
    public private(set) var backgroundWorkGate: BackgroundWorkGate?
    /// INV-01-A — the Investigator persona's durable case-intake & scope authority (schema v96). Records
    /// a case's purpose, scope framing, time window, the in-scope source set (the HARD evidence boundary),
    /// scope confirmation and any bound CONFIRMED deadline — surviving relaunch with append-only audit. A
    /// LENS over the one engine: it references canonical workspaces / sources / deadlines by id and forks
    /// no canonical evidence, task, deadline or SensitiveScope authority. Live from boot.
    public private(set) var investigationCases: InvestigationCaseRepository?
    /// Investigations Made Easy (v151) — the case file around each case: intake, triage, stage, plan,
    /// allegations, people, interviews, exhibits, holds, tasks and deadlines (over the one task engine).
    public private(set) var caseFiles: CaseFileService?
    /// Smart-map S8 (AUTO) — per-case automation over the existing automation engine: policies, the durable outbox,
    /// budgets, external effects and compensation. Deterministic; works with AI off.
    public private(set) var caseAutomation: CaseAutomationService?
    /// Case workflow (owner 2026-12-10) — "the way this case is worked" (plan, questions, tasks in order with their history,
    /// automation, saved views, templates used) and the person's own versioned templates.
    public private(set) var caseWorkflow: CaseWorkflowService?
    /// CS2 (owner 2026-12-10) — each case's professional context, resolved by case id from the ledger (every window, deep
    /// link, job, map and Work Center run), changed only with a preview and a recorded, numbered decision.
    public private(set) var caseContexts: CaseContextService?
    /// CS4 (owner 2026-12-10) — each case's procedure pack (or the general workflow, disclosed), its records and dates.
    public private(set) var caseProcedures: CaseProcedureService?
    /// Smart-map S10 (AI) — the case's AI assistant: modes off / suggestions / configured execution under the case's
    /// automation policy, proposals (never findings) with provenance, typed read-only tools, revalidation. It only runs
    /// on an explicit request and reuses the case's AI permission, the provider's meter and its outbound record.
    public private(set) var caseAIAssist: CaseAIAssistService?
    /// Smart-map IN-09 — opens a password-protected source version with the investigator's password (never
    /// stored) and adds a readable copy linked to the untouched original. Live from boot.
    public private(set) var protectedSourceUnlock: ProtectedSourceUnlockService?
    /// App Store completion §4 — the one door for case content leaving the app (file, clipboard,
    /// print, share): freeze, revalidate, protect, release, record.
    public private(set) var caseOutputs: CaseOutputService?
    /// A-6 — Competing-hypotheses (ACH) matrices in the ledger (v152).
    public private(set) var achMatrices: ACHRepository?
    /// Case bench 2026-10-20 — a case opened over a workspace takes in its documents (and their
    /// attachments / archive members) as recorded in-scope sources.
    public private(set) var investigationWorkspaceIntake: InvestigationWorkspaceIntake?
    /// v198 — team work over a shared folder (requests, submissions, shared work). Nil until the ledger is open.
    private(set) var caseTeam: CaseTeamService?
    /// INV-01-C1 — the Investigator "Ask" entry point. Orchestration only: it resolves the active case's
    /// authorized source scope and runs the SHARED MasterBrain over a SourceScopedRetriever so no
    /// unauthorized source can enter the evidence packet or citations. No persona engine. Live from boot.
    public private(set) var investigationAnswers: InvestigationAnswerService?
    /// INV-02 — the Investigator "Subject dossier" entry point: nominate a canonical entity as a case
    /// subject (only with in-scope evidence), record the human identity confirmation, and assemble a
    /// dossier that cites exact evidence within the case scope. A lens over the shared entity engine.
    public private(set) var investigationSubjectDossier: InvestigationSubjectDossierService?
    /// INV-03 — the Investigator "Identity resolution" entry point: propose/confirm/reject/reverse merges
    /// of canonical identities behind a human gate, over the SHARED reversible EntitiesRepository merge,
    /// recording every decision. No auto-merge. Live from boot.
    public private(set) var investigationIdentityResolution: InvestigationIdentityResolutionService?
    /// INV-04..07 — the Investigator analytical spine: Brainstorm board (leads → hypotheses), 5W1H
    /// worksheet (each cell cites evidence or is marked unknown), Evidence collection plan (requests for
    /// missing evidence), and the Hypothesis matrix (for/against evidence, human-confirmed, never auto-won).
    /// Case-scoped over canonical evidence. Live from boot.
    public private(set) var investigationAnalysis: InvestigationAnalysisService?
    /// INV-08 — the case Source Reliability desk: a schedule of reliability ratings over the case's
    /// authorized source versions, reusing the shared SourceReliabilityAssessmentRepository; a rating is a
    /// judgement, never a fact. Live from boot.
    public private(set) var investigationReliability: InvestigationReliabilityService?
    /// INV-12 — the case Contradiction & Gap desk: in-scope contradictions (both sides preserved) and gaps
    /// (absence is not proof) over the shared detectors, with case-scoped human dispositions. Live from boot.
    public private(set) var investigationContradictionGap: InvestigationContradictionGapService?
    /// INV-18 — the case Evidence vault & custody manifest: per-authorized-source-version content hash +
    /// the shared append-only custody chain; recording a custody entry is a case-scoped human decision.
    /// Reuses the shared CustodyRepository + EvidenceStore. Live from boot.
    public private(set) var investigationCustody: InvestigationCustodyService?
    /// INV-20 — the case Closure authority: a case is closed only by a recorded human decision, unresolved
    /// items are retained (honest closure), and reopening preserves the prior closure. Live from boot.
    public private(set) var investigationClosure: InvestigationClosureService?
    /// INV-19 — the case Findings & export authority: findings are a case-scoped work product over the
    /// SHARED assembly/run/receipt engines, restricted to `case-authorized ∩ SensitiveScope`, and become the
    /// case's findings only by an explicit recorded human approval. Live from boot.
    public private(set) var investigationFindings: InvestigationFindingsService?
    /// INV-01-C3 — the case DataLab authority: prepares authorized-only datasets over the shared Workbench,
    /// restricted to `case-authorized ∩ SensitiveScope`. Live from boot (also the DataLab persona job's target).
    public private(set) var investigationDataLab: InvestigationDataLabService?
    /// #143 — the case-scoped professional-method services, live from boot over the SHARED ProfessionalMethod
    /// engine (ProfessionalMethodRegistry + MethodRunRepository + canonical evidence gate). These make the
    /// Investigator method / causal / linkage / CAPA persona jobs route into the real engine (no serviceUnavailable).
    public private(set) var investigationMethods: InvestigationMethodService?
    public private(set) var investigationCausal: InvestigationCausalService?
    public private(set) var investigationLinkage: InvestigationLinkageService?
    public private(set) var investigationCAPA: InvestigationCAPAService?
    /// #146 — the persona-neutral Handoff / Review read-service. Aggregates a matter's findings-approval,
    /// closure, and custody state from the shared authorities above so the Handoff & Review UI can review a
    /// matter and record the human-only approve / close / reopen decisions. Reads only; forks no engine.
    public private(set) var workProductHandoff: WorkProductHandoffService?
    /// Conformance roadmap 1.0.x-A (v107) — recorded per-rule assessments with
    /// their frozen Sutra snapshots and signed seals, one append-only row per run.
    public private(set) var conformanceAssessments: ConformanceAssessmentRepository?
    /// Conformance roadmap 1.1 (v108) — signed offline protocol packs and the
    /// governed review records behind the assurance board.
    public private(set) var protocolRegistry: ProtocolRegistryRepository?
    /// Fifth audit (v111) — append-only governance ledger (approval, withdrawal,
    /// assessment recording, bundle export) sealed by the audit chain.
    public private(set) var governanceEvents: GovernanceEventsRepository?
    /// PHASE C (v112) — the atomic approval composer: approval decision +
    /// sealed assessment + governance event in ONE savepoint.
    public private(set) var approvalTransactions: ApprovalTransactionRepository?
    /// PHASE B (v113) — machine observation of SOP phase completion from the
    /// case's own ledgers.
    public private(set) var phaseObservation: PhaseObservationService?
    /// #142 — the ONE production PersonaJobCatalog (built once at boot) and the ONE live consumer that
    /// discovers a persona, enumerates its real jobs, and routes a selected job into the real implementation.
    public private(set) var personaJobCatalog: PersonaJobCatalog?
    public private(set) var personaJobs: PersonaJobService?
    /// PERF.2 — consumer of the ledger above. Live but INERT until per-kind
    /// handlers are registered (a kind with no handler is never drained), so it
    /// is a strict no-op today; this is the integration point the future
    /// embedding/typedFacts/… engines register into.
    public private(set) var enrichmentDrainer: EnrichmentDrainer?
    /// Count of open contradictions from the last proactive/maintenance scan.
    public private(set) var proactiveContradictionCount: Int = 0
    /// Schema objects the boot check could not add to this ledger (brief §11) — shown in Settings, never only logged.
    public private(set) var schemaUnrepaired: [String] = []
    /// B1 — erasure file steps not finished (per case id): kept on disk, retried at launch, shown in Settings.
    public internal(set) var pendingErasureWork: [String: [String]] = [:]
    /// SEC-07 — what the erasure register did when the ledger opened (before any worker started); merged into the
    /// restore notice by `applyErasureRegister` once the app is up.
    @ObservationIgnored var registerPassAtOpen: RegisterPass?

    // MARK: - Header search hand-off
    /// A query typed into the always-visible header search box. SearchView
    /// picks it up on appear / change, runs it, then clears this. Lets the
    /// user search from anywhere without first navigating to Search.
    public var pendingSearchQuery: String?
    /// Gap review E01 — a search or question handed to Search WITH the case it was asked in (the case's "Open in Search",
    /// the header box, the menu bar). Search runs it only in that case, or holds it until the person chooses.
    public var pendingSearchHandoff: SearchHandoff?
    /// W1-5 — a source opened from a kalsmritikosh:// link, and any message about a link that could not open.
    public var deepLinkTarget: CitationOpenTarget?
    /// S14 (SRC-01) — a linked passage whose cited version cannot be opened: the passage from the ledger, with why.
    var deepLinkPassage: OpenedSource?
    /// IN-02 — the evidence vault (sealed copies of originals), so every cited-source opener reads the kept copy
    /// with the vault key (CitedSourceResolver).
    @ObservationIgnored public private(set) var evidenceVault: EvidenceVault?
    public var deepLinkMessage: String?
    /// CS2 — a case opened from a kalsmritikosh://case/<id> link (its context is resolved from the ledger before it opens).
    public var deepLinkCaseID: UUID?
    /// W1-8 — why boot opened this Mac's copy instead of the relocated ledger.
    public var ledgerLocationNotice: String?
    /// Brief §11 — what the restore scheduled in Settings did at this launch.
    public var restoreNotice: String?
    /// O-5 — every online send, append-only.
    public private(set) var outboundLog: OutboundLogRepository?
    /// The person's own cloud AI (Online mode) — kept so the question interpreter's last step
    /// reaches it through the same masking, limit and consent as every other send.
    @ObservationIgnored var onlineProvider: OnlineCloudProvider?
    /// P1 — the one place holding the readers beside the rules (question interpreter and rewriter,
    /// verified record extractor, verified answer composer). Installed on the archive brain at boot and
    /// on every case-scoped brain `makeBrain` builds, so a case question is read the same way.
    @ObservationIgnored nonisolated let cloudReaderHolder = CloudReaderHolder()
    /// W1-9 — files waiting, running and finished in this session.
    public let importQueue = ImportQueue()
    /// Set by Home persona cards ("try asking"); AskView seeds its input from
    /// this on appear, then clears it. Lets a persona example open Ask ready
    /// to run.
    public var pendingAskQuestion: String?
    /// Set by a persona job's guided runner to hand off into the Work Center:
    /// the generated workflow's defID (e.g. "job.inv-01"). RootView navigates to
    /// the Work Center when this is set; WorkCenterView starts/opens that run and
    /// clears it. Lets a lazy user turn any job into its step-by-step workflow.
    public var pendingWorkCenterDefID: String?
    /// CS2 — the case the handed-off job belongs to: the run is bound to the case and to the context revision in force.
    public var pendingWorkCenterCaseID: UUID?

    // MARK: - Self-check (auto, zero-touch)
    /// Result of the fast self-check (deterministic logic + all Convert
    /// formats + all 3 system modes/MoE). Auto-run once when Settings first
    /// appears and cached here, so the verdict shows with no clicks and does
    /// not re-run on every navigation. `nil` until the first run completes.
    public private(set) var selfCheckReport: ReleaseReadiness.Report?

    /// Runs the fast (no-LLM, seconds) self-check once and caches it.
    /// Idempotent: returns immediately if already run this session.
    public func runFastSelfCheckIfNeeded() async {
        guard selfCheckReport == nil else { return }
        let report = await ReleaseReadiness.run(self, mode: .fast)
        selfCheckReport = report
    }

    /// Caches a self-check report produced by a manual run (Settings) so the
    /// always-visible verdict chip reflects it.
    public func recordSelfCheck(_ report: ReleaseReadiness.Report) {
        selfCheckReport = report
    }

    // MARK: - System-mode chooser (first run + manual)
    /// Drives the system-mode chooser sheet (RootView presents it).
    public var showModeChooser: Bool = false
    /// Documents the folder watcher took in as NEW this launch (distinct paths) — the sidebar's "new files added".
    public private(set) var newFilesSinceLaunch: Int = 0
    @ObservationIgnored private var newFilePathsSinceLaunch = Set<String>()
    /// Suspends first-run boot until the user picks a mode.
    private var modeSelectionContinuation: CheckedContinuation<Void, Never>?
    /// The one active system engine for this launch (built from SystemMode).
    /// Owns this system's background maintenance; see Knowledge/Ledger/SystemEngine.swift.
    public private(set) var systemEngine: (any SystemEngine)?
    /// Retains the context-prefix / document-card backfiller (Systems 1-3).
    public private(set) var contextPrefixBackfiller: ContextPrefixBackfiller?
    /// On-device idle name self-correction (mode-independent).
    public private(set) var entityReconciler: EntityReconciler?
    /// Idle background memory distillation (gated by the maintenance choice).
    public private(set) var backgroundMemoryDistiller: BackgroundMemoryDistiller?
    public private(set) var proactiveGapCount: Int = 0
    public private(set) var ledgerLastMaintainedAt: Date?
    /// G3.22 — exposed so smoke / eval rigs can assert against the
    /// typed-bond engine end-to-end.
    public private(set) var factBonds: FactBondsRepository?
    /// G2-SYNTHETIC-QUESTIONS — exposed so the Settings
    /// "Rebuild synthetic questions" button can re-run the generator
    /// over chunks that existed before this layer was wired.
    public private(set) var syntheticQuestions: SyntheticQuestionsRepository?
    /// Background queue that decouples synthetic-question generation
    /// from ingest. Owned by AppState so `shutdown()` can cancel its
    /// detached worker before the SQLite handle closes.
    public private(set) var syntheticQuestionQueue: SyntheticQuestionQueue?
    /// In-memory adjacency cache for the typed-bond graph. Warmed
    /// after the boot-time OntologyBackfill so BondWalker hits a
    /// hashmap instead of N SQL queries per hop. Optional — when nil
    /// (older boot paths, isolated test rigs), the SQL fallback runs.
    public private(set) var bondGraphCache: InMemoryBondGraph?
    /// In-memory cache for the Memory retrieval layer (first hop on
    /// every question).
    public private(set) var memoryCache: MemoryHashCache?
    /// In-memory per-entity sorted-by-date event index for Timeline
    /// range queries.
    public private(set) var entityTimeline: EntityTimeline?
    /// In-memory Trie + fuzzy index for entity hint resolution.
    public private(set) var entityTrie: EntityTrie?
    /// F12 — the memory-pressure governor (kernel signal → drains, lanes, caches).
    public private(set) var memoryPressure: MemoryPressureGovernor?
    /// The watcher's ingest lanes; kept so memory pressure can narrow them.
    private var laneScheduler: LaneScheduler?
    /// HNSW ANN index over the `vectors` table. Built at boot in
    /// parallel with the other caches. When built, SQLiteVectorStore
    /// .nearest takes the index path; brute-force is the fallback.
    public private(set) var hnswIndex: HNSWVectorIndex?

    // Knowledge
    public private(set) var timelineEngine: TimelineEngine?
    public private(set) var summarizer: (any Summarizer)?
    public private(set) var compression: NightlyCompressionScheduler?
    public private(set) var graph: GraphStore?
    public private(set) var memoryDistiller: MemoryDistiller?
    /// Unified path AI-28 (owner 2026-11-22) — not tested yet. nil when ingest-time distillation is
    /// off (Study deeper then distils directly).
    public private(set) var tier3Escalator: Tier3Escalator?
    /// Unified path HISTORY-09 (owner 2026-11-22) — not tested yet. The last reconstruction outline per
    /// subject this session, so the Dossier and the Ask story door can say what changed since.
    @ObservationIgnored var historyOutlinesThisSession: [String: HistoryOutline] = [:]
    /// ALCOA ALC-11 — the case open in the case file now (an original opened meanwhile is logged against it).
    @ObservationIgnored public var accessCaseID: UUID?
    /// ALCOA ALC-12 — this session's clock pairing and jump check.
    @ObservationIgnored public var clockMonitor: ClockMonitor?
    /// Unified path SRC-11 (owner 2026-11-22, round 2) — not tested yet. Versions whose reader refresh failed this launch.
    @ObservationIgnored var parserRefreshSkip: Set<UUID> = []
    /// Unified path PERF-20 (owner 2026-11-22, round 2) — not tested yet. The nearest-neighbour index coordinator, so a shard
    /// merge can bring the index up to date at once.
    @ObservationIgnored var annIndexCoordinator: ANNIndexCoordinator?
    public private(set) var retriever: HybridRetriever?
    public private(set) var weeklyBriefing: WeeklyBriefingGenerator?

    // Routing + Brain
    public private(set) var hardware: HardwareProfile?
    public private(set) var benchmark: PerformanceBenchmark?
    public private(set) var capabilities: CapabilityRegistry?
    /// G2-3 — model-choice advisor result computed at boot. Surfaced
    /// in SettingsView as a banner so the user is informed when their
    /// current model is a poor fit for the device. Nil while booting.
    public private(set) var modelChoiceAdvice: ModelChoiceRecommendation?
    /// G2-3 onboarding — present when the user needs to install
    /// Ollama and/or pull a model. Drives the "Setup" section in
    /// SettingsView. Nil when a reasoning model is already running.
    public private(set) var ollamaSetupSuggestion: OllamaSetupAdvisor.SetupSuggestion?
    /// G2-3 — persisted list of user-supplied .gguf files. SettingsView
    /// uses fileImporter to add new entries; AppState reloads on next
    /// boot. Public so the UI can read + write through the actor.
    public private(set) var ggufRegistry: GGUFRegistry?
    /// G2-3 — persisted list of user-supplied cloud endpoints (BYO
    /// API key + base URL + model name). API keys live in Keychain;
    /// metadata in JSON. PrivacyGate still gates whether these are
    /// callable.
    public private(set) var cloudEndpointRegistry: CloudEndpointRegistry?
    public private(set) var expertRegistry: ExpertRegistry?
    public private(set) var router: DeterministicRouter?
    public private(set) var workerPool: WorkerPool?
    public private(set) var executor: ParallelExecutor?
    public private(set) var intentDetector: RuleIntentDetector?
    public private(set) var verifier: EvidenceVerifier?

    // Concurrency
    public private(set) var backgroundScheduler: BackgroundTaskScheduler?
    public private(set) var folderWatcher: FolderWatcher?
    public private(set) var incrementalUpdater: IncrementalUpdater?

    public private(set) var ingest: IngestCoordinator?
    public private(set) var brain: MasterBrain
    /// HISTORY Phase E.2 — exposed so the LibraryView can list the
    /// Phase B.2 communities + their LLM summaries. Nil until boot
    /// completes; UI guards on it.
    public private(set) var topicRetriever: TopicRetriever?
    /// Phase G.4 follow-on — exposed so HistoryView can let the user
    /// promote / demote / reject causal links the discoverer emitted.
    /// User assertions land as superseding rows with source=.user; the
    /// Hume guard stays intact since only an explicit user click can
    /// upgrade a heuristic link to CAUSED.
    public private(set) var eventLinks: EventLinksRepository?
    /// Phase H — LLM-driven investigation runner. Decomposes a complex
    /// question into sub-questions, runs each via the brain, and
    /// synthesizes a final answer. Nil while booting; the UI's
    /// "Investigate" affordance only fires when this is non-nil.
    public private(set) var investigationRunner: InvestigationRunner?
    /// Phase I.A — versioned audit log over `events` (SCD2 + PROV-O
    /// light). Future LLM-enrichment and user-correction paths write
    /// to this to keep an auditable history of every event change.
    public private(set) var eventVersions: EventVersionsRepository?
    /// Phase I.B — persisted Plan-and-Solve investigations. The
    /// Notebook tab reads from this; the InvestigationRunner saves
    /// here automatically on `.finished`.
    public private(set) var investigations: InvestigationsRepository?
    /// Phase J.5 — Vol 17 §A9 ProvenanceTracer. Single entry point
    /// for walking a citation back through the full ledger chain
    /// (file → KO → chunks → entities → events → causal links).
    /// Future "trace this claim" UI + the audit appendix in the
    /// report builder both call it.
    public private(set) var provenance: ProvenanceTracer?
    /// Phase J.7 — Vol 28 §Core Workspace. Persisted question
    /// bookmarks: the AskView's "save" button appends a row, the
    /// Saved Queries view lists + re-runs them.
    public private(set) var savedQueries: SavedQueriesRepository?
    /// Phase J.8 — Vol 17 §A8 ConfidencePropagator. Recomputes the
    /// confidence of every non-superseded causal link touching a
    /// corrected event. Future user-correction surfaces call this
    /// after writing a new event version so the link layer stays
    /// in sync with the updated event payload.
    public private(set) var confidencePropagator: ConfidencePropagator?
    /// Phase J.11 — Vol 17 §A6 EventMutator. Merge and split events
    /// with SCD2 audit through `event_versions` and atomic
    /// re-targeting of `event_entities` + `event_links`. Exposed so
    /// a future Timeline-edit affordance can call merge/split
    /// directly.
    public private(set) var eventMutator: EventMutator?
    /// Phase J.19 — Vol 17 §A3 assertion substrate. User-asserted
    /// claims + future LLM extractions land here as
    /// (subject, predicate, object, confidence, evidence) triples
    /// without disturbing the existing event/entity tables.
    public private(set) var assertions: AssertionsRepository?
    /// A2 §7.7 — durable per-file ingest outcomes (Sources failure surface).
    public private(set) var ingestAttempts: IngestAttemptsRepository?
    /// PI.3 (ING-001/004) — durable RUN-level ingest state: each bulk pass and
    /// every file's transition, so an interrupted run resumes from its remaining
    /// files instead of restarting from scratch.
    public private(set) var ingestRuns: IngestRunRepository?
    /// A2 §7.6 — parent→child source provenance (email→attachment, …).
    public private(set) var sourceRelations: SourceRelationsRepository?
    /// Persona features Epic 1 (F1) — bounded workspaces (filtered views over
    /// the one ledger) + their source/entity membership.
    public private(set) var workspaces: WorkspaceRepository?
    /// PA-PROD B3 — the shared, single-flight projection actor. Boot runs a resumable full
    /// backfill; the ingest hook fires incremental per-source projections on this SAME instance
    /// (so a full pass and an incremental refresh never scan concurrently).
    public private(set) var claimProjection: ClaimProjectionBackfill?
    /// P3.2 — how many derived rows the background refresh is bringing up to
    /// the current rules (nil = no refresh running). Drives the Sources line.
    public var ledgerRefreshPending: Int?
    /// The detached, cancellable boot-backfill task. Held so a re-boot cancels the prior pass
    /// (the backfill is single-flight + resumable, so cancellation loses nothing).
    private var claimProjectionBackfillTask: Task<Void, Never>?
    /// PA-UI-001 — the service the Workspaces UI uses to add/remove ingested sources to a
    /// workspace (candidate listing, membership writes, projection + reconciliation).
    public private(set) var workspaceSourceCoordinator: WorkspaceSourceCoordinator?
    /// Persona features Epic 1 (F2) — shared review model: tags, the
    /// append-only review-decision ledger, and saved views.
    public private(set) var review: ReviewRepository?
    /// Persona features (F9) — research screening log + PRISMA-compatible counts.
    public private(set) var screening: ScreeningRepository?
    /// Persona features (F8) — timecoded transcript segments (on-demand).
    public private(set) var transcripts: TranscriptRepository?
    /// Phase J.13 — live observability. Per-stage ingest counters
    /// the pipeline bumps as files move through it; the Live tab
    /// reads these for the workflow strip.
    public private(set) var pipelineMetrics: PipelineMetrics?
    /// Phase J.13 — observable that polls the ledger + services
    /// every ~2s. The Live tab binds directly to its `current`
    /// sample and `throughput` window.
    public private(set) var liveMetrics: LiveMetrics?
    /// Phase J.13 — references to the four most user-visible
    /// background services so the Live tab can read each one's
    /// `currentStatus()`. Other services that don't yet expose a
    /// LastRunStatus are surfaced via the boolean health pill only.
    public private(set) var causalDiscovererService: CausalDiscoverer?
    public private(set) var cooccurrenceBuilderService: CooccurrenceGraphBuilder?
    public private(set) var communityDetectorService: AgglomerativeCommunityDetector?
    public private(set) var communitySummarizerService: CommunitySummarizer?

    private var watcherTask: Task<Void, Never>?

    // G2-SWIFT6 — the previous signature had `bookmarks: BookmarkStore
    // = .shared`. That default expression evaluates at the call site,
    // where Swift 6 strict concurrency saw "main-actor-isolated static
    // property cannot be referenced from a nonisolated context" even
    // though every real call site is @MainActor. Splitting into two
    // initialisers keeps the ergonomic default for the in-app case
    // while letting tests/eval explicitly pass an isolated store.
    /// P2.7 — best-effort model warm-up; respects the Fully-private switch.
    public nonisolated static func prewarmOnDeviceModel() {
        var fullyPrivate = UserDefaults.standard.bool(forKey: "kalsmritikosh.privacy.offlineNoLLM")
        #if DEBUG
        // Deep dive 2026-11-14 batch 1 — a test's task-local Fully-private switch counts here too.
        if let o = PrivacyGate.TestOverride.offlineNoLLM { fullyPrivate = o }
        #endif
        guard !fullyPrivate else { return }
        FoundationModelsProvider.prewarm()
    }

    /// P2.7 — how long optional query expansion may hold retrieval.
    nonisolated static let hydeDeadlineSeconds: Double = 6

    public init(bookmarks: BookmarkStore) {
        self.bookmarks = bookmarks
        self.brain = MasterBrain()
    }

    public convenience init() {
        self.init(bookmarks: BookmarkStore.shared)
    }

    /// Boots AppState. Eval / Gate1Baseline / smoke harnesses pass
    /// `suppressAutoReingest: true` when they want a clean isolated DB
    /// without re-ingesting the user's persisted bookmarked roots —
    /// without this flag, any tempdir-DB-based test cascaded into a
    /// full archive replay (the v6/v7/v8 memory-drift attempts each
    /// timed out for exactly this reason).
    ///
    /// GUI walk 2026-11-13 D1 — idempotent per AppState (the app holds one per process): a second call while a boot
    /// is running awaits that same boot, and a call once the ledger is open returns at once. Nothing is re-opened,
    /// re-created or re-ingested. A boot that stopped for a recovery key, failed, or was shut down may run again.
    public func boot(
        databaseURL: URL? = nil,
        suppressAutoReingest: Bool = false
    ) async {
        if let running = bootInFlight {
            // Deep dive 2026-11-14 batch 1 — a concurrent boot of a DIFFERENT ledger is refused (it would otherwise be
            // handed the one being opened); the same ledger waits for the running boot.
            guard bootInFlightURL?.standardizedFileURL == databaseURL?.standardizedFileURL else {
                KalsmritikoshLog.app.error("AppState: boot of a different ledger refused — another ledger is being opened in this process")
                return
            }
            KalsmritikoshLog.app.info("AppState: boot already running — waiting for it instead of starting another")
            await running.value
            return
        }
        if case .ready = phase, database != nil {
            KalsmritikoshLog.app.info("AppState: boot skipped — the ledger is already open in this process")
            return
        }
        let task = Task { @MainActor in
            await self.performBoot(databaseURL: databaseURL, suppressAutoReingest: suppressAutoReingest)
        }
        bootInFlight = task
        bootInFlightURL = databaseURL
        bootRunCount += 1
        await task.value
        bootInFlight = nil
        bootInFlightURL = nil
    }

    /// D1 — the app's whole launch sequence (fixture or real ledger), run once per AppState however many windows
    /// open. The first window's call runs `startup`; every later or concurrent call awaits the same run.
    public func startOnce(_ startup: @escaping @MainActor () async -> Void) async {
        if let started = startupTask {
            KalsmritikoshLog.app.info("AppState: another window opened — attaching to the running app state")
            await started.value
            return
        }
        let task = Task { @MainActor in await startup() }
        startupTask = task
        lastStartup = startup
        await task.value
        // Deep dive 2026-11-14 batch 1 — a launch that ended in failure may run again ("Try again"); a later window
        // starts it afresh instead of attaching to the failed one.
        if case .failed = phase { startupTask = nil }
    }

    /// Deep dive 2026-11-14 batch 1 — "Try again" on the failed screen: the launch sequence runs again (only after a
    /// failure; a launch that is running or succeeded is left alone).
    public func retryStartup() async {
        guard case .failed = phase, startupTask == nil, let startup = lastStartup else {
            KalsmritikoshLog.app.info("AppState: try again ignored — the launch did not fail or is running")
            return
        }
        phase = .starting
        await startOnce(startup)
    }

    private func performBoot(databaseURL: URL?, suppressAutoReingest: Bool) async {
        // N8 — a compiled text-recognition cache marked as incomplete is removed now, before any document
        // is read (never under a running recognition).
        VisionPerform.rebuildCompiledModelCacheIfMarked()
        // Deep dive 2026-11-14 batch 1 — the ledger this boot opened, closed again when the boot fails.
        var openedDB: Database?
        do {
            // ── Storage ──────────────────────────────────────────────
            // `databaseURL` lets callers (Gate1Baseline) point AppState
            // at a throwaway temp-dir DB so the eval can't read from
            // (or write to) the user's real archive. nil = production
            // path under Application Support.
            // W1-8 — follow a relocated ledger when its disk is present and current.
            let resolvedDBURL: URL
            if let databaseURL {
                resolvedDBURL = databaseURL
            } else {
                let boot = LedgerRelocation.bootURL()
                resolvedDBURL = boot.url
                ledgerLocationNotice = boot.notice
            }
            // K2 — a full erase interrupted during its file steps finishes now, before anything reads
            // the vector cache or the vault.
            Self.resumePendingFullErase(besideLedgerAt: resolvedDBURL)
            // W2-7 — open the encrypted ledger (creating the key, or converting a plaintext
            // ledger once). Off the main actor: converting a large ledger takes a while.
            var recoveryKey = bootRecoveryKey
            bootRecoveryKey = nil
            // S11 (RECOVERY-09) — a restore interrupted by a quit or crash is undone first; a still-scheduled restore then
            // runs again from the start.
            let undone = BackupService.recoverInterruptedRestores(ledgerFolder: resolvedDBURL.deletingLastPathComponent())
            if !undone.isEmpty { restoreNotice = undone.joined(separator: " ") }
            // Brief §11 — a restore chosen in Settings runs now, before the ledger opens.
            if databaseURL == nil {
                switch await PendingRestore.performIfScheduled(databaseURL: resolvedDBURL, recoveryKey: recoveryKey) {
                case .none: break
                case .restored(let note): restoreNotice = note
                case .failed(let note):
                    restoreNotice = note
                    recoveryKey = nil   // a key typed for the backup is not this ledger's
                case .needsKey(let why):
                    pendingBoot = (databaseURL, suppressAutoReingest)
                    self.phase = .needsRecoveryKey(why)
                    return
                }
            }
            if LedgerFileState.of(resolvedDBURL) == .plaintext {
                bootNote = String(localized: "Encrypting your ledger (one time — this can take a few minutes for a large archive)…", bundle: L10n.bundle)
            }
            defer { bootNote = nil }
            let opened = try await Task.detached { try LedgerOpener.open(at: resolvedDBURL, recoveryKey: recoveryKey) }.value
            let db: Database
            switch opened {
            case .opened(let d):
                db = d
                openedDB = d
            case .needsRecoveryKey(let why):
                pendingBoot = (databaseURL, suppressAutoReingest)
                self.phase = .needsRecoveryKey(why)
                return
            }
            await db.loadSqliteVecIfAvailable()
            // CS2 (owner 2026-12-10) — before an existing ledger is upgraded to a newer schema, a recoverable copy of it as it
            // was is kept beside it (Pre-update copy; restorable in Settings ▸ Backup like any backup).
            if let note = await PreUpgradeBackup.makeIfUpgrading(database: db, ledgerURL: resolvedDBURL, signingKey: LedgerKeychain.load()) {
                restoreNotice = [restoreNotice, note].compactMap { $0 }.joined(separator: " ")
            }
            try await SchemaMigrations.migrate(db)
            // Add anything an older upgrade left out (only adds; once per schema version).
            await SchemaConformance.checkAtBoot(db)
            do { schemaUnrepaired = try await SchemaConformance.unrepaired(db) } catch {
                schemaUnrepaired = ["the schema check result could not be read"]
                KalsmritikoshLog.storage.error("Schema conformance result unreadable: \(error.localizedDescription, privacy: .public)")
            }
            // SEC-07 / RECOVERY-06 — a restored backup made before an erasure brings the erased cases and people back:
            // they are erased again now (after the schema is complete), before any background worker, index or screen reads the ledger.
            registerPassAtOpen = await Self.reapplyErasureRegister(database: db, otherCopies: LedgerRelocation.otherCopies(of: resolvedDBURL))
            // A5 — a case erasure interrupted between its ledger commit and its file steps finishes now. Deep dive 2 (#9):
            // after the register pass, so a plan for a case a restored backup brought back is joined into its re-erasure
            // (not dropped as "never committed" while the case is back), and a crash before the register write is finished.
            pendingErasureWork = await Self.resumePendingCaseErasures(besideLedgerAt: resolvedDBURL, database: db)
            KalsmritikoshLog.storage.info("Database open at \(db.url.path, privacy: .private)")

            // HNSW ANN index — built lazily after boot. Pass it to
            // SQLiteVectorStore so `nearest()` takes the index path
            // once it's built (brute force remains the fallback).
            let hnsw = HNSWVectorIndex()
            // P6.2 — label the vector index by the ACTIVE embedder so the
            // model-aware chunk_embeddings store is honest (the bundled Core ML
            // BGE model, when present, is the real embedder — its 384-dim vectors
            // must not masquerade as 'apple.nl.v1'). isAvailable() is a cheap
            // file+tokenizer check. Reconciliation of any already-stored vectors
            // written under the placeholder label happens just below, after
            // migrate().
            let activeEmbeddingModelID = await CoreMLEmbedderProvider().isAvailable()
                ? EmbedderIdentity.bundledStoreID : EmbedderIdentity.localFallbackStoreID
            // P9.3 (GOV-005) — the strategy coordinator owns BOTH ANN
            // accelerators (in-memory HNSW + disk-backed IVF) and the
            // persisted decision; the store consumes only the coordinator,
            // so every retrieval caller is unchanged.
            let annDimension = activeEmbeddingModelID == EmbedderIdentity.bundledStoreID ? EmbedderIdentity.bundledDimension : NLEmbedder().dimension
            // Fix PERF-28 (owner 2026-11-23): the index reads only the active embedder's vectors (its label AND its size).
            let annRepo = ANNIndexRepository(database: db, dimension: annDimension)
            let annCoordinator = ANNIndexCoordinator(
                hnsw: hnsw,
                ivf: IVFDiskVectorIndex(repository: annRepo, modelID: activeEmbeddingModelID,
                                        dimension: annDimension),
                repository: annRepo,
                modelID: activeEmbeddingModelID,
                dimension: annDimension)
            // Fix PERF-28 (owner 2026-11-23): the store holds ONE embedder's vectors — its label AND its size.
            let vectors = SQLiteVectorStore(database: db, ann: annCoordinator, modelID: activeEmbeddingModelID, dimension: annDimension)
            self.annIndexCoordinator = annCoordinator   // Unified path PERF-20 (owner 2026-11-22, round 2) — not tested yet.
            let files = FilesRepository(database: db)
            let objects = KnowledgeObjectRepository(database: db)
            let chunks = ChunksRepository(database: db)
            let entities = EntitiesRepository(database: db)
            // L9 (owner 2026-12-07) — on-device speech recognition expects the names this ledger knows.
            SpeechVocabulary.install {
                do { return try await entities.speechVocabulary() } catch {
                    KalsmritikoshLog.ingestion.error("Speech vocabulary unreadable: \(String(describing: error), privacy: .public)")
                    return []
                }
            }
            let events = EventsRepository(database: db)
            let summariesRepo = SummariesRepository(database: db)
            let relationships = RelationshipsRepository(database: db)
            let memoryRepo = MemoryRepository(database: db)
            let conversationsRepo = ConversationsRepository(database: db)
            let corpusSnapshotsRepo = CorpusSnapshotRepository(database: db)
            let answerLedgerRepo = AnswerLedgerRepository(database: db)
            // AEE-M2 §27 — an app restart mid-answer must not leave a v89 answer silently
            // abandoned: mark any non-terminal progressive answer incomplete(interrupted),
            // preserving its last durable revision. Legacy pre-v89 answers are untouched.
            Task { try? await answerLedgerRepo.recoverInterruptedAnswers(reason: "interrupted") }
            let enrichmentRepo = EnrichmentStatusRepository(database: db)
            let gapNodesRepo = GapNodeRepository(database: db)
            let monitorSnapshotsRepo = MonitorSnapshotRepository(database: db)
            let contradictionsRepo = ContradictionsRepository(database: db)
            let factReviewsRepo = FactReviewsRepository(database: db)
            let custodyRepo = CustodyRepository(database: db)
            let sensitiveScopesRepo = SensitiveScopeRepository(database: db)
            let derivedObjectsRepo = DerivedObjectsRepository(database: db)
            // A2 — structural evidence store + parser registry (canonical typed
            // blocks, populated additively during ingest).
            let evidenceStoreRepo = EvidenceStore(database: db)
            // A5.1 — assertion ledger, constructed here so the ingest path can
            // derive directly-observed assertions from structural blocks.
            let assertionsRepo = AssertionsRepository(database: db)
            // SEM — durable domain-pack facts (derived projections carrying block
            // lineage), populated additively during ingest from structural blocks.
            let genericFactsRepo = GenericFactRepository(database: db)
            // EV-005 — managed-evidence vault, rooted next to the DB in the app container.
            // IN-02 (S2) — managed custody is the DEFAULT (FeatureFlags.managedEvidenceMode), and new copies are
            // SEALED (AES-GCM) under a key derived from the ledger key; no key (unencrypted ledger) = plain copies.
            let evidenceVault = EvidenceVault(
                root: resolvedDBURL.deletingLastPathComponent().appendingPathComponent("EvidenceVault", isDirectory: true),
                sealKey: LedgerKeychain.load()?.derivedKey(for: EvidenceVault.sealPurpose))
            self.evidenceVault = evidenceVault
            // K11 — copies stored before owner-only permissions are tightened once, off the boot path; IN-02 — any
            // opened (plaintext) copies of sealed originals left by the last session are removed.
            // S16 (SEC-03) — and the app's own temporary plaintext left by a crash or a hand-off (older than an hour).
            // ALCOA ALC-15 — the owner-only staging area beside the vault (the test host keeps its own, so parallel tests
            // never stage into another test's ledger folder); leftovers older than an hour are removed securely at launch.
            if !TestHost.isActive { SecureStaging.configure(besideLedgerAt: resolvedDBURL) }
            Task.detached(priority: .utility) {
                await evidenceVault.protectExisting(); await evidenceVault.removeOpenedCopies()
                TemporaryPlaintextSweep.run()
                SecureStaging.sweep()
            }
            // A2 §7.3 — durable per-file ingest outcome recorder.
            let ingestAttemptsRepo = IngestAttemptsRepository(database: db)
            // PERF.2 — durable deferred-enrichment job ledger. Boot recovery below
            // re-queues any job left `running` by a crash (idempotent stages).
            let enrichmentJobsRepo = EnrichmentJobRepository(database: db)
            // A2 §7.6 — parent→child source provenance recorder.
            let sourceRelationsRepo = SourceRelationsRepository(database: db)

            // ── Routing (CapabilityRegistry) ─────────────────────────
            let hardware = HardwareProbe.probe()
            KalsmritikoshLog.routing.info("Hardware: \(hardware.chipName, privacy: .public), tier \(hardware.tier.rawValue, privacy: .public), \(hardware.totalRAMBytes) bytes RAM")
            let benchmark = PerformanceBenchmark(hardwareProfile: hardware)
            let capabilities = CapabilityRegistry(
                hardware: hardware,
                benchmark: benchmark
            )
            // P1.3 — release/internal provider split. The v1 CONSUMER release
            // registers only on-device providers (Apple FoundationModels + the
            // bundled llama.cpp reasoning + local embedding/reranker). Cloud,
            // Ollama, MLX and user-BYO providers are INTERNAL-only: their code
            // stays compiled (so this file builds identically), but they are not
            // registered in release, so PrivacyGate/ReleaseReadiness can prove no
            // cloud/off-device path can resolve. DEBUG builds keep everything.
            #if DEBUG
            let internalProvidersEnabled = true
            #else
            let internalProvidersEnabled = false
            #endif
            // The developer local-model-server providers (Ollama daemon probe +
            // MLX reasoning download) are OFF even in DEBUG unless explicitly
            // opted in: `defaults write <bundle-id> devLocalModelServers -bool YES`.
            // Without the opt-in the sandboxed app would poll localhost:11434
            // every few seconds (DNS is denied, so every probe fails) and keep
            // logging a model-fit exclusion for a provider it can never use.
            // AI-42 (owner 2026-11-23, AI does the thinking): the on-device and local GENERATIVE providers are not
            // registered (Apple's system language model generation, MLX, Ollama, LlamaCpp, GGUF files) unless the
            // retired path is switched back on. The CoreML embedder stays: it is exact work (search), not thinking.
            let localGenerative = RetiredPaths.isOn(.localGenerativeProviders)
            let devLocalModelServersEnabled = internalProvidersEnabled && localGenerative
                && UserDefaults.standard.bool(forKey: "devLocalModelServers")

            if localGenerative { await capabilities.register(FoundationModelsProvider()) }
            // P6.2 — bundled on-device sentence embedder. Resolves over the
            // Apple NLEmbedding fallback ONLY when its Core ML model is bundled
            // (Resources/BGESmallEmbedder/); otherwise isAvailable() is false and
            // embedding behaviour is unchanged. See docs/EMBEDDER_SWAP.md.
            let coreMLEmbedder = CoreMLEmbedderProvider()
            await capabilities.register(coreMLEmbedder)
            if devLocalModelServersEnabled {
            await capabilities.register(
                MLXProvider(
                    id: "provider.local.mlx.reasoning",
                    manifest: ModelManifest(
                        id: "provider.local.mlx.reasoning",
                        displayName: "Local reasoning model",
                        capabilities: [
                            .textGeneration, .reasoning, .summarization,
                            .extraction, .longContext, .structuredOutput,
                            .expertLarge
                        ],
                        minRAMBytes: 12 * 1_073_741_824,
                        diskBytes: 5_500_000_000,
                        contextWindow: 32_768,
                        privacyLevel: .onDevice,
                        requiresDownload: true,
                        tier: .medium
                    ),
                    downloader: ModelDownloader()
                )
            )
            } // devLocalModelServersEnabled (MLX reasoning)
            // SIXTEENTH REVIEW — LlamaCpp is an INTENTIONAL NON-SHIPPING
            // PROVIDER STUB (SHIP_DECISIONS §4): registered in internal
            // builds only, so a Release capability resolution can never
            // surface an unavailable local-model path.
            if internalProvidersEnabled, localGenerative {
                await capabilities.register(LlamaCppProvider())
            }

            // G2-3 — register user-supplied .gguf files persisted
            // via SettingsView's file importer. Each entry becomes
            // its own LlamaCppProvider id so the advisor can rank it.
            let gguf = GGUFRegistry()
            let ggufEntries = localGenerative ? await gguf.load() : []
            if !ggufEntries.isEmpty {
                KalsmritikoshLog.app.info("GGUF registry: \(ggufEntries.count, privacy: .public) user file(s)")
                for entry in ggufEntries {
                    let manifest = ModelManifest(
                        id: entry.id,
                        displayName: entry.displayName,
                        capabilities: [.textGeneration, .reasoning],
                        minRAMBytes: entry.estimatedRAMBytes,
                        diskBytes: entry.sizeBytes,
                        contextWindow: entry.contextWindow,
                        privacyLevel: .onDevice,
                        requiresDownload: false,
                        tier: entry.tier
                    )
                    // LlamaCppProvider is a stub today; once its
                    // runtime ships, the manifest already carries
                    // the file path the runtime needs.
                    _ = manifest
                }
            }

            // G2-3 — discover user-supplied MLX checkpoints in the
            // app's user-models directory (~/Library/Application
            // Support/Kalsmritikosh/MLXModels/<model-folder>/).
            // Each subdirectory with config.json registers as one
            // MLXProvider so the advisor can rank it among the user's
            // other choices.
            let mlxModels = localGenerative ? MLXDiscovery.list() : []
            if !mlxModels.isEmpty {
                KalsmritikoshLog.app.info("MLX discovery: \(mlxModels.count, privacy: .public) user checkpoint(s)")
                for m in mlxModels {
                    let manifest = ModelManifest(
                        id: m.id,
                        displayName: m.displayName,
                        capabilities: [
                            .textGeneration, .reasoning, .summarization,
                            .extraction, .classification
                        ],
                        minRAMBytes: m.estimatedRAMBytes,
                        diskBytes: m.sizeBytes,
                        contextWindow: m.contextWindow,
                        privacyLevel: .onDevice,
                        requiresDownload: false,
                        tier: m.tier
                    )
                    if internalProvidersEnabled {
                        await capabilities.register(MLXProvider(
                            id: m.id,
                            manifest: manifest,
                            downloader: ModelDownloader()
                        ))
                    }
                }
            }
            // Ollama is opt-in but on by default — when `ollama serve` is
            // running locally with the named models pulled, the registry
            // will rank it alongside Apple's model. When the server isn't
            // up, isAvailable() fails fast (1.5s probe) and the registry
            // skips it without affecting the user-visible latency.
            // G2-3 "any model the device can run" — discover every
            // model the user has pulled in their local Ollama daemon
            // and register one provider per model. The advisor then
            // ranks them by device-fit, surfaces the best, and warns
            // when the user has picked something that won't run well.
            // When the daemon isn't reachable OR no model is pulled,
            // we compute an OllamaSetupSuggestion so SettingsView can
            // walk the user through installing + downloading.
            // The ENTIRE Ollama path (including the localhost:11434 reachability
            // probe and the model suggestion) is internal-only: a release build
            // must make zero network connections, so it never probes the daemon
            // and never surfaces a setup suggestion.
            var internalOllamaSetupSuggestion: OllamaSetupAdvisor.SetupSuggestion? = nil
            if devLocalModelServersEnabled {
            let ollamaBase = URL(string: "http://localhost:11434")!
            let detectedOllama = await OllamaDiscovery.list(baseURL: ollamaBase)
            let ollamaReachable: Bool
            if !detectedOllama.isEmpty {
                ollamaReachable = true
            } else {
                ollamaReachable = await OllamaDiscovery.isReachable(baseURL: ollamaBase)
            }
            let setupSuggestion = OllamaSetupAdvisor.advise(
                ollamaReachable: ollamaReachable,
                installedReasoningModels: detectedOllama.map(\.name),
                totalRAMBytes: hardware.totalRAMBytes
            )
            if setupSuggestion.action != .nothingNeeded {
                KalsmritikoshLog.app.info("Ollama setup needed: \(setupSuggestion.summary, privacy: .public)")
                internalOllamaSetupSuggestion = setupSuggestion
            }
            // Device-fit gate. Even when a reasoning model IS installed, if NONE
            // of them fits this Mac comfortably (≤70% RAM) — e.g. only a 26 GB
            // model on a 16 GB device — don't silently keep using the heavy one.
            // Surface a consent prompt recommending a device-suitable model; the
            // user keeps using what's there until they agree to pull the lighter one.
            if ollamaReachable {
                let ramBudget = Int64(Double(hardware.totalRAMBytes) * 0.7)
                let hasFittingModel = detectedOllama.contains {
                    $0.estimatedRAMBytes > 0 && $0.estimatedRAMBytes <= ramBudget
                }
                // Model-pull suggestions are a developer convenience: the release
                // app is fully private by default — it never proposes a download
                // (all shipped AI, including BGE search models, is in the bundle).
                #if DEBUG
                if !hasFittingModel {
                    let sug = OllamaSetupAdvisor.recommendModel(totalRAMBytes: hardware.totalRAMBytes)
                    self.pendingModelSuggestion = sug
                    KalsmritikoshLog.app.info("No comfortably-fitting reasoning model on \(hardware.totalRAMBytes / 1_073_741_824, privacy: .public)GB device — suggesting \(sug.modelTag, privacy: .public)")
                }
                #endif
            }
            if detectedOllama.isEmpty {
                await capabilities.register(OllamaProvider(
                    id: "provider.local.network",
                    baseURL: ollamaBase,
                    modelTag: "llama3:latest",
                    embeddingModelTag: "nomic-embed-text",
                    enabled: true,
                    displayName: "Local Ollama (llama3:latest)",
                    tier: .medium
                ))
            } else {
                KalsmritikoshLog.app.info("Ollama discovery: \(detectedOllama.count, privacy: .public) model(s) installed")
                for m in detectedOllama {
                    // Pull the actual context window from /api/show
                    // when available; fall back to a family default.
                    let ctx = await OllamaDiscovery.contextWindow(for: m.name, baseURL: ollamaBase)
                        ?? OllamaDiscovery.defaultContextWindow(forFamily: m.family)
                    let providerID = "provider.local.network.\(m.name)"
                    let displayName = "Ollama \(m.name)"
                    KalsmritikoshLog.app.info("Registering \(displayName, privacy: .public) — ram=\(m.estimatedRAMBytes, privacy: .public) tier=\(m.tier.rawValue, privacy: .public) ctx=\(ctx, privacy: .public)")
                    await capabilities.register(OllamaProvider(
                        id: providerID,
                        baseURL: ollamaBase,
                        modelTag: m.name,
                        embeddingModelTag: m.name.contains("embed") ? m.name : "nomic-embed-text",
                        enabled: true,
                        displayName: displayName,
                        tier: m.tier,
                        contextWindow: ctx,
                        minRAMBytes: m.estimatedRAMBytes
                    ))
                }
            }
            } // devLocalModelServersEnabled (Ollama probe + discovery + registration)
            if internalProvidersEnabled {
                await capabilities.register(CloudProvider())
            }
            // O-4 — the user's own cloud AI. Registered in every build but resolves
            // ONLY in Online mode with the network helper bundled (CapabilityRegistry
            // .cloudEligible); in Private mode it is never eligible.
            self.outboundLog = OutboundLogRepository(database: db)
            let online = OnlineCloudProvider(
                outboundLog: self.outboundLog,
                knownNames: { [db] in
                    let rows = (try? await db.query("""
                        SELECT value FROM entities
                        WHERE kind IN ('person','organization','vendor','client') AND merged_into IS NULL
                          AND LENGTH(value) >= 4;
                        """, [])) ?? []   // PERF-11 (2026-11-17): every known name is masked — the old 3,000 cap (no order) sent the rest unmasked
                    return rows.compactMap { $0.string(0) }
                },
                // Protected source identities (jrn.source-vault): masked in every send, whatever the
                // PII-masking setting; a send in which one survives is refused.
                // N7 — an unreadable register is an error the provider refuses on, never an empty list.
                protectedNames: { [db] in try await JobResultRepository(database: db).protectedIdentityNames() })
            // Re-review 2026-11-02: the in-memory register every synchronous export checks (nil = unreadable).
            ProtectedIdentityCache.set(try? await JobResultRepository(database: db).protectedIdentityNames())
            CertifiedCopy.ledger.set(db)   // ALCOA ALC-17 — exports that do not hold the ledger keep their certification in it
            self.onlineProvider = online
            await capabilities.register(online)
            // Unified path AI-39 (owner 2026-11-22, round 2) — not tested yet. Batch reads survive a quit: the journal,
            // then the batches still waiting are polled again (their results kept for the next run of the same read).
            CaseBatchJournal.set(AIBatchJobRepository(database: db))
            // Speed PERF-22 (owner 2026-11-23) — not tested yet: finished parts of a case read are kept (a retry re-reads only the rest).
            CasePartReplies.set(CasePartReplyRepository(database: db))
            // Speed PERF-34 torrent (owner 2026-11-23) — not tested yet: the content-addressed result cache (OCR, typed fields, AI replies).
            ContentResults.set(ContentResultCacheRepository(database: db))
            Task.detached(priority: .utility) { await online.resumeCaseBatches() }

            // G2-3 — load user-supplied cloud endpoints. Each one
            // already carries a Keychain-resident API key from when
            // the user added it via Settings. Register one
            // CloudProvider per endpoint so the advisor can rank
            // them and the resolver can route to a specific one.
            let cloudRegistry = CloudEndpointRegistry()
            let cloudEntries = await cloudRegistry.load()
            if internalProvidersEnabled, !cloudEntries.isEmpty {
                KalsmritikoshLog.app.info("Cloud BYO: \(cloudEntries.count, privacy: .public) endpoint(s)")
                for endpoint in cloudEntries {
                    guard let key = await cloudRegistry.apiKey(for: endpoint.id) else {
                        KalsmritikoshLog.app.warning("Cloud BYO: missing keychain entry for \(endpoint.id, privacy: .public); skipping")
                        continue
                    }
                    await capabilities.register(CloudProvider(endpoint: endpoint, apiKey: key))
                }
            }

            // Minimum-LLM (spec §15): the boot-time reasoning pre-warm
            // generation is REMOVED. It existed to page the model in before
            // ingest-time context_prefix generations — which the pinned
            // .ledgerEventDriven engine no longer runs. Under minimum-LLM the
            // app must make ZERO generative calls at startup; the first
            // generation happens only when the user asks a question. We still
            // resolve the provider (metadata only, no generation) so the
            // capability registry is warm.
            Task.detached(priority: .utility) { [capabilities] in
                let spec = CapabilitySpec.reasoning(contextTokens: 256, purpose: "appstate.boot.resolve")
                _ = try? await capabilities.resolve(spec)
            }

            // ── Knowledge ────────────────────────────────────────────
            // Embedder goes through the CapabilityRegistry — when an
            // Ollama embedding model is reachable it wins; otherwise
            // we fall back to NLEmbedder. CachedEmbedder LRUs the result.
            // Fix PERF-28 (owner 2026-11-23): the embedder knows which producer the store holds, so a fallback vector is
            // labelled as the fallback's (never the primary's) and a transient failure is retried, not fallen back from.
            let resolvedEmbedder = CapabilityResolvedEmbedder(
                capabilities: capabilities,
                primary: EmbeddingProducer(id: activeEmbeddingModelID, dimension: annDimension))
            let embedder: any Embedder = CachedEmbedder(
                wrapping: resolvedEmbedder,
                persistent: EmbeddingCacheRepository(database: db),
                modelID: "embedder-\(resolvedEmbedder.dimension)"
            )
            // PERF — pre-warm the embedder in the background at boot. The first
            // embed of a session pays a large ONE-TIME model-load cost (Apple's
            // NLEmbedding word-embedding asset load measured ~1–3 min cold on
            // some machines; warm calls are ~1–5 ms). Kicking a throwaway embed
            // here, off the main actor at utility QoS, means that cold-start
            // overlaps with launch/idle instead of blocking the first user query
            // or making the background vector drain look stuck.
            Task(priority: .utility) { _ = await embedder.embed("kalsmritikosh embedder warm-up") }
            let timelineEngine = TimelineEngine(events: events)
            let summarizer = LLMSummarizer(
                objects: objects,
                summaries: summariesRepo,
                events: events,
                capabilities: capabilities
            )
            let graph = GraphStore(relationships: relationships)
            // G2-SYNTHETIC-QUESTIONS + G2-QA-PAIRS — repos shared between
            // ingest (writes) and retrieval (reads). One Database actor
            // → one source of truth for both surfaces.
            let syntheticQuestionsRepo = SyntheticQuestionsRepository(database: db)
            // A4 — synthetic questions are OUT of the v1 consumer-release
            // ingest + retrieval path (no generative-adjacent projection during
            // normal ingest). Retained for INTERNAL/DEBUG builds only. This one
            // lever nils the repo everywhere it's wired (ingest generation,
            // retrieval FTS union), so release performs zero synthetic-question
            // work and the row count never grows on normal ingest.
            #if DEBUG
            let releaseSyntheticQuestions: SyntheticQuestionsRepository? = syntheticQuestionsRepo
            #else
            let releaseSyntheticQuestions: SyntheticQuestionsRepository? = nil
            #endif
            let qaPairsRepo = QAPairsRepository(database: db)
            // G3.10 — typed-bonds repo. Ingest writes per-KO bonds;
            // future schema-aware retrieval (Phase 4) and the
            // "Why this answer?" walk explainer (Phase 5) read them.
            let factBondsRepo = FactBondsRepository(database: db)
            // In-memory caches for the four hot paths. Created empty;
            // warmed asynchronously after OntologyBackfill finishes
            // (see Task.detached lower in this method). Each cache
            // exposes isWarm() so the consuming layer falls back to
            // SQL during the warm-up window.
            let bondCache = InMemoryBondGraph()
            let memoryHashCache = MemoryHashCache()
            let entityTimelineCache = EntityTimeline()
            let entityTrieCache = EntityTrie()
            // A4 — retrieval does not query synthetic-question projections in release.
            // R2 — the answer-path reranker: cheap keyword tier first, then the
            // bundled BGE cross-encoder (CoreML). Reorder-only over the final
            // chunk set, so recall is preserved; the cross-encoder passes through
            // (no-op) when its model isn't loadable.
            let answerReranker = RerankerLadder(tiers: [HeuristicKeywordTier(), CoreMLCrossEncoderTier()])
            // R4 — HyDE expander backed by the on-device reasoning capability.
            // Consulted only when a query's literal vector pass is weak; returns
            // nil (no expansion) when no reasoning model is available.
            let hydeExpander = HypotheticalQueryExpander(reason: { [capabilities] prompt in
                // P2.7 — HyDE is optional recall help, never a gate: on the owner
                // copy a cold on-device model held the FIRST question 4–7 minutes
                // here. Past the deadline, retrieval proceeds without expansion.
                await withDeadline(seconds: Self.hydeDeadlineSeconds) {
                    let spec = CapabilitySpec.reasoning(contextTokens: 1_000, purpose: "retrieval.hyde")
                    guard let provider = try? await capabilities.resolve(spec),
                          await provider.isAvailable() else { return nil }
                    return try? await provider.generate(
                        prompt: prompt, options: GenerationOptions(maxTokens: 120, temperature: 0.3))
                }
            })
            let retriever = HybridRetriever(
                memory: memoryRepo,
                events: events,
                entities: entities,
                chunks: chunks,
                summaries: summariesRepo,
                graph: graph,
                vectors: vectors,
                embedder: embedder,
                syntheticQuestions: releaseSyntheticQuestions,
                qaPairs: qaPairsRepo,
                bondWalker: BondWalker(repository: factBondsRepo, cache: bondCache),
                walkExplainer: WalkExplainer(entities: entities, events: events, cache: bondCache),
                memoryCache: memoryHashCache,
                entityTrie: entityTrieCache,
                entityTimeline: entityTimelineCache,
                objects: objects,   // T18 §21 — enables the privilege post-filter
                genericFacts: genericFactsRepo,   // SEM — facts ride the surfaced evidence
                // W-5.4 — thread copies collapse to one independent source
                // for corroboration (Fwd/Re/quoted copies of one message).
                independenceProvider: LedgerSourceIndependenceKeyProvider(objects: objects),
                reranker: answerReranker,
                hyde: hydeExpander
            )

            let expertRegistry = ExpertRegistry()
            await expertRegistry.register(EmailExpert())
            await expertRegistry.register(FinancialExpert())
            await expertRegistry.register(LegalExpert())
            await expertRegistry.register(ResearchExpert())
            await expertRegistry.register(OCRExpert())
            await expertRegistry.register(TimelineExpert())
            await expertRegistry.register(ProjectExpert())
            await expertRegistry.register(ReasoningExpert())   // generalist cross-source expert

            let router = DeterministicRouter(expertRegistry: expertRegistry)
            // G2-0 measurement (commit 0320a5a vs Gate 1 lock 4bcf4e5):
            // bumping this from 4 → 8 made lookup p50 +103% (concurrent
            // Ollama pressure with no breather between batches) and was
            // likely a contributor to a multihop recall regression
            // (0.67 → 0.54). Reverted to 4. Shared retrieval (the big
            // lever) is unchanged and keeps the temporal/multihop
            // ~15× wall-clock win. The retained 4+3 batching gives
            // Ollama small enqueue gaps that turned out to be load-
            // bearing for lookup latency.
            let workerPool = WorkerPool(maxConcurrentWorkers: 4)
            let executor = ParallelExecutor(pool: workerPool, experts: expertRegistry)
            let intentDetector = RuleIntentDetector()
            // G2-1 — Reranker shares the capability registry with the
            // experts. When a provider declares `.reranking` (today:
            // Ollama via prompted scoring) the verifier reorders
            // citation survivors by claim-relevance. When none is
            // available the Reranker returns identity scores and the
            // verifier falls back to pure scoreByObject — no regression.
            // Unified path AI-34 (owner 2026-11-22) — not tested yet: the prompted reranker is on with AI on.
            let reranker = Reranker(capabilities: capabilities,
                                    promptedWhenAIOn: ReleaseCapabilityProfile.current().promptedLLMRerankerEnabled)
            // G2-1.5 — per-session, in-memory question-meaning context.
            // MasterBrain records each turn; EvidenceVerifier reads the
            // snapshot at verify() time and hands it to the reranker so
            // follow-ups ("the same supplier", "by when?") resolve
            // against the prior turn instead of being re-interpreted
            // from scratch. Nothing here is persisted — privacy stays
            // on the ledger.
            let sessionProfile = SessionProfile()
            // T11 close-out — give the verifier a real ingest-coverage
            // readout: fraction of registered files that have at least one
            // KnowledgeObject in the store. While ingest is incomplete the
            // engine multiplies final confidence by max(coverage, 0.5).
            let verifier = EvidenceVerifier(
                ingestCoverageProvider: { [weak files, weak objects] in
                    // nil means "could not measure", which the verifier treats
                    // as the incomplete-ingest floor. Previously a throwing
                    // count or a deallocated repository returned 1.0 — "the
                    // whole archive is ingested" — which RAISED confidence on
                    // the strength of a failure.
                    guard let files, let objects else { return nil }
                    let fileCount = try? await files.count()
                    let koCount = try? await objects.count()
                    return EvidenceVerifier.ingestCoverage(
                        fileCount: fileCount, objectCount: koCount)
                },
                entityQualityGate: EntityQualityGate.bundled(),
                reranker: reranker,
                sessionProfile: sessionProfile,
                // P1 citation integrity (release gate F3) — citations must
                // resolve through the approved retrieval layers AND still
                // exist in the ledger. On probe error the resolver fails
                // OPEN to the union verdict (the ID already came from this
                // request's scope-filtered retrieval); failing closed here
                // would nuke every answer on a transient DB hiccup.
                citationResolver: CitationResolver(
                    ledgerObjectProbe: { [weak objects] ids in
                        guard let objects else { return ids }
                        return (try? await objects.existingIDs(ids)) ?? ids
                    },
                    ledgerEventProbe: { [weak events] ids in
                        guard let events else { return ids }
                        let found = (try? await events.findByIDs(Array(ids))) ?? []
                        return Set(found.map(\.id))
                    }
                ),
                // P3-U0 — the anchor register feed: subject resolution reads
                // the live identifier anchors (small; 6 on the owner's
                // archive) so "the patent" resolves deterministically.
                anchorsProvider: { [weak entities] in
                    guard let entities else { return [] }
                    return (try? await entities.allAnchors()) ?? []
                },
                // P5 residual — the shape-aware event fetch: existence/count/
                // timeline questions ask the event table directly by their
                // own vocabulary when retrieval carried no matching events.
                eventsByTitleTokens: { [weak events] tokens in
                    guard let events else { return [] }
                    return (try? await events.findByTitleTokens(tokens)) ?? []
                },
                // L5 — the resolved subject's own events (status shape).
                eventsForAnchors: { [weak events] ids in
                    guard let events else { return [] }
                    return (try? await events.eventsForAnchors(ids)) ?? []
                },
                // A1.2 — the abstention receipt's archive-wide scope.
                archiveTotals: { [weak db] in
                    guard let db else { return (0, 0) }
                    let docs = Int((try? await db.query("SELECT COUNT(*) FROM knowledge_objects;", []).first?.int(0)) ?? 0)
                    let passages = Int((try? await db.query("SELECT COUNT(*) FROM chunks WHERE review_status IS NULL;", []).first?.int(0)) ?? 0)
                    return (docs, passages)
                }
            )
            let memoryDistiller = MemoryDistiller(
                memory: memoryRepo,
                events: events,
                entities: entities,
                capabilities: capabilities,
                knowledgeObjects: objects
            )
            let weeklyBriefing = WeeklyBriefingGenerator(
                memory: memoryRepo,
                summarizer: summarizer,
                capabilities: capabilities
            )

            // ── Brain ────────────────────────────────────────────────
            // HISTORY Phase D.6 — narrative composer wired in. The
            // brain runs it for reconstructive intents and falls back
            // to the legacy expert pipeline for everything else. The
            // composer takes the chronological planner (B.2 topic
            // anchoring) and the capability registry; rule-based
            // fallback runs when no `.reasoning` provider clears the
            // privacy gate.
            let chronoPlanner = ChronologicalPlanner(database: db)
            // Phase G.3-G.5 — typed causal links between events. The
            // EventLinksRepository is shared by the discoverer (writes)
            // and the composers (reads).
            let eventLinksRepo = EventLinksRepository(database: db)
            let narrativeComposer: any NarrativeComposer = LLMNarrativeComposer(
                planner: chronoPlanner,
                capabilities: capabilities,
                links: eventLinksRepo
            )
            self.topicRetriever = TopicRetriever(database: db, entities: entities)
            // Phase G.4 — background discoverer that proposes typed
            // causal links between adjacent events. 4× per day; first
            // pass runs at boot so the History tab gets causal
            // chains immediately on a fresh ingest.
            let causalDiscoverer = CausalDiscoverer(
                database: db,
                events: events,
                entities: entities,
                objects: objects,
                links: eventLinksRepo
            )
            // AI-43 (owner 2026-11-23): the rule causal-link proposer is switched off as a decider (built, not started).
            if RetiredPaths.isOn(.causalDiscoverer) { await causalDiscoverer.start(); onShutdown { await causalDiscoverer.stop() } }

            // ING-006 — shared query-priority gate: the answer path holds it, the
            // background embedding drain yields to it (interactive pre-empts background).
            let priorityGate = QueryPriorityGate()
            // SHELL-003 — the one background-work gate, composing the shared priority gate + idle signal.
            self.backgroundWorkGate = BackgroundWorkGate(queryGate: priorityGate)
            // Case bench 2026-10-18 — a question naming a reference that is in the archive
            // (case, docket, complaint, inspection number) draws its evidence from the documents
            // carrying it, through the same scoped-retrieval machinery as case-scoped Ask.
            let anchoredRetriever = IdentifierAnchoredRetriever(
                base: retriever, database: db, evidence: evidenceStoreRepo,
                scopedRecall: SourceScopedRetriever.ScopedRecall(
                    chunks: chunks, sensitivePolicy: nil, vectors: vectors, embedder: embedder,
                    events: events, entities: entities, relationships: relationships),
                attachFacts: { [retriever] in await retriever.attachingFacts(to: $0) })
            let brain = MasterBrain(
                intentDetector: intentDetector,
                router: router,
                retriever: anchoredRetriever,
                executor: executor,
                capabilities: capabilities,
                verifier: verifier,
                weeklyBriefing: weeklyBriefing,
                sessionProfile: sessionProfile,
                memoryRepo: memoryRepo,
                narrativeComposer: narrativeComposer,
                eventsRepo: events,
                eventLinks: eventLinksRepo,
                onDemandDistiller: memoryDistiller,
                derivedObjects: derivedObjectsRepo,
                answerLedger: answerLedgerRepo,
                evidenceStore: evidenceStoreRepo,
                objects: objects,
                priorityGate: priorityGate,
                // MMI-FINAL — deterministic identity fast path over typed fields, SensitiveScope-gated.
                typedFields: TypedFieldRepository(database: db),
                sensitiveScope: sensitiveScopesRepo
            )

            // ── Ingestion ────────────────────────────────────────────
            // G2-SYNTHETIC-QUESTIONS — same repo as the retriever's
            // (see above), so the ingest write path and the retrieval
            // read path share one Database actor. The heuristic
            // generator runs by default (free, deterministic, NLTagger
            // entity-name driven). To switch to LLM-backed generation,
            // pass CapabilitySyntheticQuestionGenerator(capabilities:)
            // as the generator argument below.
            // Background queue for synthetic-question generation — keeps
            // the ingest activity banner short and lets a 42K-chunk
            // archive complete in minutes instead of hours. The queue
            // drains in its own detached Task; the ingest path enqueues
            // and moves on.
            // A4 — nil in release (releaseSyntheticQuestions is nil), so the
            // ingest path never enqueues or generates synthetic questions.
            let synthQueue: SyntheticQuestionQueue? = releaseSyntheticQuestions.map {
                SyntheticQuestionQueue(
                    generator: HeuristicSyntheticQuestionGenerator(),
                    repository: $0
                )
            }

            // G2-3 — derive chunk size from the resolved reasoning
            // provider's manifest (contextWindow + minRAMBytes) AND
            // the user's actual device RAM. Adaptive to ANY model
            // and ANY device. Defaults if no provider resolves:
            // 8K tokens, 8 GB required (llama3 8B baseline).
            let resolvedManifest: (tokens: Int, requiredRAM: Int) = await {
                let spec = CapabilitySpec.reasoning(
                    contextTokens: 1_500,
                    purpose: "appstate.chunker.sizing"
                )
                guard let p = try? await capabilities.resolve(spec) else {
                    return (8_192, 8 * 1_073_741_824)
                }
                return (p.manifest.contextWindow, Int(p.manifest.minRAMBytes))
            }()
            let sizing = Chunker.diagnose(
                modelContextTokens: resolvedManifest.tokens,
                modelRequiredRAMBytes: resolvedManifest.requiredRAM,
                totalRAMBytes: Int(hardware.totalRAMBytes)
            )
            KalsmritikoshLog.app.info("Chunker target=\(sizing.target, privacy: .public) chars (modelTokens=\(resolvedManifest.tokens, privacy: .public), modelRAM=\(resolvedManifest.requiredRAM, privacy: .public) bytes, deviceRAM=\(hardware.totalRAMBytes, privacy: .public) bytes)")
            for w in sizing.warnings {
                KalsmritikoshLog.app.warning("Sizing warning: \(w, privacy: .public)")
            }
            let dynamicChunker = Chunker(targetCharacterCount: sizing.target)

            // G2-3 — compute the user-facing model-choice
            // recommendation. Surfaced in SettingsView as a banner.
            let resolvedReasoningManifest: ModelManifest? = await {
                let spec = CapabilitySpec.reasoning(
                    contextTokens: 1_500,
                    purpose: "appstate.advisor"
                )
                guard let p = try? await capabilities.resolve(spec) else { return nil }
                return p.manifest
            }()
            let allReasoningManifests: [ModelManifest] = await capabilities.allManifests()
            let advice = ModelChoiceAdvisor.advise(
                hardware: hardware,
                currentReasoning: resolvedReasoningManifest,
                availableReasoning: allReasoningManifests,
                foundationModelsHint: FoundationModelsProvider.unavailabilityHint()
            )
            KalsmritikoshLog.app.info("ModelChoiceAdvice severity=\(advice.severity.rawValue, privacy: .public): \(advice.summary, privacy: .public)")

            // Phase J.13 — created before IngestCoordinator so it can
            // be passed in; LiveMetrics polls it once it starts.
            let pipelineMetricsActor = PipelineMetrics()

            // PA-PROD B3 — the shared Claim-projection substrate, built ONCE here so the boot
            // backfill and the ingest hook drive the SAME single-flight actor. Deterministic +
            // LLM-free: it only projects existing ledger rows into canonical Claims and
            // reconciles derived workspace membership; nothing here talks to a model.
            let workspacesRepo = WorkspaceRepository(database: db)
            let claimsRepo = ClaimRepository(database: db)
            let temporalClaimsRepo = TemporalClaimRepository(database: db)
            // A3 (module .proseSubjectBinding, default OFF) — resolve a prose fact's
            // subjectLabel to ONE canonical entity, else nil (never guess when a label
            // matches several distinct subjects). Consulted only when the module is on.
            let claimSubjectResolver: @Sendable (String) async -> Entity.ID? = { [entities] label in
                let hits = (try? await entities.find(byValue: label, limit: 8)) ?? []
                var canonicals = Set<Entity.ID>()
                for e in hits {
                    canonicals.insert((try? await entities.resolveCanonical(e.id)) ?? e.id)
                }
                return canonicals.count == 1 ? canonicals.first : nil
            }
            let claimProducer = ClaimProducer(
                genericFacts: genericFactsRepo, assertions: assertionsRepo,
                temporalClaims: temporalClaimsRepo, events: events,
                claims: claimsRepo, evidence: evidenceStoreRepo,
                subjectResolver: claimSubjectResolver)
            let membershipDeriver = WorkspaceMembershipDeriver(database: db, workspaces: workspacesRepo)
            let claimProjectionBackfill = ClaimProjectionBackfill(
                producer: claimProducer,
                progress: ClaimProjectionProgressRepository(database: db),
                membership: membershipDeriver,
                genericFacts: genericFactsRepo, temporalClaims: temporalClaimsRepo,
                assertions: assertionsRepo, events: events)
            // Clean cancellation across re-boots: stop any prior projection actor's in-flight scan
            // (and its internal task) BEFORE replacing it, so a stale pass can't keep writing under
            // the old system. cancel() awaits wind-down and never marks unfinished work complete.
            claimProjectionBackfillTask?.cancel()
            if let previousProjection = self.claimProjection { await previousProjection.cancel() }
            self.claimProjection = claimProjectionBackfill
            // PA-UI-001 — the workspace source-management service, over the same repos.
            self.workspaceSourceCoordinator = WorkspaceSourceCoordinator(
                files: files, objects: objects, workspaces: workspacesRepo,
                membership: membershipDeriver, projection: claimProjectionBackfill, database: db)

            // USF-M1 — the ONE production routing authority. Feature-gated parsers stay gated.
            let universalParserRegistry = try UniversalParserRegistryBuilder.standard(
                ocr: VisionOCR(),
                iMessageEnabled: FeatureFlags.shared.iMessageLoaderEnabled,
                browserHistoryEnabled: FeatureFlags.shared.browserHistoryLoaderEnabled,
                chatExportEnabled: FeatureFlags.shared.chatExportLoaderEnabled,
                mediaTranscriptionEnabled: KnowledgeModuleFlags.isEnabled(.mediaTranscription),
                // Unified path IN-23 (owner 2026-11-22) — not tested yet: on-device speech, then (Online mode,
                // an AI plan, the provider's preview and consent) the recording through the Online provider.
                transcriber: OnlineFallbackTranscriber(primary: PiecedTranscriber(base: SpeechTranscriber()),   // P2: long recordings in pieces
                                                       online: Self.onlineTranscription(online)))
            let ingest = IngestCoordinator(
                universalRegistry: universalParserRegistry,
                chunker: dynamicChunker,
                entityExtractor: NLEntityExtractor(),
                entityLinker: EntityLinker(),
                entityQualityGate: EntityQualityGate.bundled(),
                eventExtractor: RuleEventExtractor(),
                narrativeSlotExtractor: RuleNarrativeSlotExtractor(),
                relationshipExtractor: Tier1RelationshipExtractor(),
                embedder: embedder,
                files: files,
                objects: objects,
                chunks: chunks,
                entities: entities,
                events: events,
                relationships: relationships,
                vectors: vectors,
                syntheticQuestions: releaseSyntheticQuestions,
                syntheticQuestionGenerator: releaseSyntheticQuestions == nil ? nil : HeuristicSyntheticQuestionGenerator(),
                synthQueue: synthQueue,
                qaPairs: qaPairsRepo,
                qaPairExtractor: EmailThreadQAPairExtractor(),
                bondConstructor: BondConstructor(repository: factBondsRepo, cache: bondCache),
                // FOUND BY THE ENGINE-FIRING SWEEP, 2026-09-25. This was never
                // passed, so `emailParticipantRepository` defaulted to nil and
                // the whole participant lane was dead in the real app:
                // `EmailParticipantRepository` was constructed NOWHERE outside
                // its own unit test. Ten real .eml files produced 0 rows in
                // `email_participant_occurrences`, and on a 526-message mailbox
                // it would have produced none either — for a product whose
                // primary input is mail, that is the sender/recipient graph
                // silently missing. The repository worked; nobody handed it to
                // the coordinator.
                emailParticipantRepository: EmailParticipantRepository(database: db),
                // G2-3 — LLM is the final path. No silent heuristic
                // substitution; the row's context_prefix stays NULL
                // when the LLM doesn't answer in budget. Timeout sized
                // for warm Ollama on a modest model (llama3 8B Q4 hits
                // sub-2s per chunk warm; bigger reasoning models can
                // take 6–15s per chunk, which we accept by default).
                //
                // PITFALL — bigger models:
                //   * a 14B Q4 model needs ~10GB RAM; on a 16GB Mac
                //     this evicts everything else and ingest slows by
                //     5–10x
                //   * cold-start can be 30+ seconds for a 14B; the
                //     boot pre-warm only helps if the user keeps the
                //     model loaded between sessions
                //   * inference is roughly linear in active params;
                //     14B is ~2x slower per token than 8B and 4x
                //     slower than a 3B distill
                // Settings UI surfaces these trade-offs at model
                // selection time so the user makes an informed call.
                // 2026-06-28 throughput fix — inline LLMContextPrefix
                // generation was the dominant ingest cost (8-24 s per
                // chunk × thousands of chunks = many hours of wait
                // time on a small archive). The
                // ContextPrefixBackfiller wired below already catches
                // missing prefixes in the background; setting this to
                // nil makes the ingest path fly through (chunk +
                // entity + event + slot work only) and lets the
                // backfiller fill prefixes opportunistically while
                // the user is already querying. Quality-or-nothing
                // still holds — chunks land with NULL prefix and get
                // re-enriched later, never with heuristic noise.
                contextPrefixGenerator: nil,
                pipelineMetrics: pipelineMetricsActor,
                custody: custodyRepo,
                evidenceStore: evidenceStoreRepo,
                assertions: assertionsRepo,
                ingestAttempts: ingestAttemptsRepo,
                sourceRelations: sourceRelationsRepo,
                genericFacts: genericFactsRepo,
                evidenceVault: evidenceVault,   // EV-005 / IN-02 — copies while managed mode is on (the default)
                priorityGate: priorityGate,     // ING-006 — drain yields to interactive queries
                claimProjection: claimProjectionBackfill,  // PA-PROD B3 — incremental projection hook
                // USF-002 — the pipeline advances each source version's independent readiness dimensions.
                readiness: SourceReadinessRepository(database: db),
                // MMI-FINAL — deterministic typed identity/document fields from the persisted blocks.
                typedFields: TypedFieldRepository(database: db),
                // USF-M2 — safe container expansion records a durable coverage manifest per archive.
                containerInspection: ContainerInspectionRepository(database: db),
                // USF-001 — every accessible file receives canonical custody before any parser runs.
                intakeCoordinator: UniversalSourceIntakeCoordinator(
                    repository: CanonicalSourceIntakeRepository(database: db, vault: evidenceVault))
            )

            // USF-M3 / USF-FINAL — wire progressive on-demand upgrade + completion + reprocessing, and
            // recover any upgrade jobs stranded (running with an expired lease) by a prior crash/quit.
            let sourceUpgradeJobs = SourceUpgradeJobRepository(database: db)
            await ingest.configureUpgrades(database: db, jobs: sourceUpgradeJobs, priorityGate: priorityGate)
            _ = try? await sourceUpgradeJobs.recoverExpiredLeases(at: Date())
            // F20 — the supervised background worker that actually runs scheduled upgrades.
            await ingest.startUpgradeDrain()
            onShutdown { await ingest.stopUpgradeDrain(); await ingest.stopEmbeddingDrain() }

            // AEE-M1 — now that the upgrade subsystem is live, give the brain its adaptive
            // evidence bridge so a mission that needs evidence-ready DECISIVE sources can
            // raise ONLY those exact versions at query time (never the whole archive).
            await brain.attachAEEUpgradeBridge(IngestCoordinatorEvidenceUpgradeBridge(ingest: ingest))

            // PERF.1 — resume the resumable background embedding drain as soon
            // as the coordinator exists (embedder + vectors are set at init),
            // NOT at the end of boot. On a populated DB the tail of boot does
            // heavy work (HNSW rebuild, inventory); deferring the drain to then
            // left prior-session pending embeddings stranded until a new ingest.
            // Starting here guarantees they finish on any launch.
            //
            // P6.2 — honest model-aware label reconciliation. The bundled Core ML
            // BGE embedder (384-dim) has been the active embedder, but earlier
            // builds wrote its vectors under the default 'apple.nl.v1' label. When
            // BGE is active, relabel those 384-dim rows to their true model id so
            // a future embedder swap can COEXIST per the model-aware design
            // (never delete — the vectors are correct, only mislabeled). Genuine
            // 300-dim NLEmbedding rows are left as 'apple.nl.v1'. Idempotent.
            if activeEmbeddingModelID == EmbedderIdentity.bundledStoreID {
                let mislabeled = (try? await db.query(
                    "SELECT COUNT(*) FROM chunk_embeddings WHERE model_id = 'apple.nl.v1' AND dim = 384;", []
                ))?.first?.int(0) ?? 0
                if mislabeled > 0 {
                    try? await db.exec(
                        "UPDATE chunk_embeddings SET model_id = 'bge-small.v1' WHERE model_id = 'apple.nl.v1' AND dim = 384;", []
                    )
                    let cacheURL = resolvedDBURL
                        .deletingLastPathComponent()
                        .appendingPathComponent("hnsw-index.bin")
                    try? FileManager.default.removeItem(at: cacheURL)
                    KalsmritikoshLog.app.info("Embedder labels: relabeled \(mislabeled, privacy: .public) BGE vector(s) apple.nl.v1 → bge-small.v1; HNSW cache dropped for rebuild")
                }
            }
            // Fix PERF-28 (owner 2026-11-23) — the mislabel repair. Earlier builds fell back to the 300-d word embedder under
            // load and kept storing its vectors under the 384-d primary label, so the IVF training sample was empty (0 of N
            // indexed) and HNSW took whichever size came first. Those rows leave the primary label (kept under the
            // fallback's own label where they fit; chunks never touched) and the drain below re-embeds them with the
            // primary. The persistent embedding cache's old shared key ("embedder-<n>", both embedders mixed) is dropped:
            // it is derived data and every entry is now keyed by its producer.
            do {
                let moved = try await vectors.removeMislabeledVectors(
                    relabelTo: EmbeddingProducer(id: EmbedderIdentity.localFallbackStoreID, dimension: NLEmbedder().dimension))
                if moved > 0 {
                    let cacheURL = resolvedDBURL.deletingLastPathComponent().appendingPathComponent("hnsw-index.bin")
                    do { try FileManager.default.removeItem(at: cacheURL) } catch {
                        KalsmritikoshLog.app.debug("Embedder labels: no HNSW cache to drop (\(error.localizedDescription, privacy: .private))")
                    }
                    KalsmritikoshLog.app.notice("Embedder labels: \(moved, privacy: .public) mislabeled vector(s) left \(activeEmbeddingModelID, privacy: .public); re-embedding them")
                }
                try await db.exec("DELETE FROM embedding_cache WHERE model_id LIKE 'embedder-%';", [])
            } catch {
                KalsmritikoshLog.app.error("Embedder label repair failed (retried next launch): \(String(describing: error), privacy: .private)")
            }
            await ingest.startBackgroundEmbeddingDrain()

            // ── Concurrency + Live wiring ────────────────────────────
            let backgroundScheduler = BackgroundTaskScheduler()
            // P9.3 (GOV-005) — index-strategy maintenance runs OFF the query
            // path: decide (selector + hysteresis) → background rebuild →
            // flip the persisted strategy; also fires IVF retrains and the
            // steady-state posting reconcile.
            await backgroundScheduler.schedule(BackgroundTaskScheduler.Job(
                id: "ann.strategy.maintenance", interval: 300,
                body: { [annCoordinator] in await annCoordinator.maintain() }))
            let compression = NightlyCompressionScheduler(
                summarizer: summarizer,
                memoryRepo: memoryRepo,
                idleThreshold: {
                    // Read live from Settings so changes apply without a
                    // relaunch. UserDefaults read is thread-safe.
                    let minutes = FeatureFlags.maintenanceIdleMinutesValue()
                    return TimeInterval(max(1, minutes) * 60)
                },
                gate: { [weak self] in
                    await self?.maintenanceGate() ?? false
                },
                onEvent: { event in
                    // Strong self is intentional: AppState is the app-lifetime
                    // root, so the scheduler→closure→AppState reference is not a
                    // leak, and a strong Sendable capture avoids the weak-optional
                    // read that Swift 6 flags inside a @Sendable closure.
                    Task { @MainActor in self.applyMaintenanceEvent(event) }
                }
            )
            await compression.start()
            onShutdown { await compression.stop() }
            onShutdown { await backgroundScheduler.cancelAll() }

            // ── System engine (the three independent architectures) ──
            // Exactly one engine is built per launch from the active mode.
            // It owns this system's background maintenance; the ingest
            // plumbing below is generic and driven by `engine.ingestPolicy`.
            // Advanced FeatureFlags toggles are OR'd in as overrides. No
            // cross-mode gating lives in AppState any more — each engine is
            // self-contained (Knowledge/Ledger/*Engine.swift).
            let engine = SystemEngineFactory.make(FeatureFlags.systemModeValue())
            // Unified path AI-34 (owner 2026-11-22) — not tested yet. With AI on, the release profile's import
            // levers (memory distillation, chunk context labels, first-passage card) are added to the engine's policy.
            let basePolicy = ReleaseCapabilityProfile.effectiveIngestPolicy(engine.ingestPolicy)

            // Ingest-time memory distillation is governed solely by the
            // engine's policy. Single minimum-LLM engine → always OFF; memory
            // is warmed on demand. (The old user override that could force
            // ingest-time LLM back on was removed — it defeated the
            // minimum-LLM guarantee.)
            let distillOnIngest = basePolicy.eagerMemoryDistillation
            let updater = IncrementalUpdater(
                stream: ingest.invalidations,
                distiller: memoryDistiller,
                distillationEnabled: distillOnIngest
            )
            await updater.start()
            onShutdown { await updater.stop() }
            // Unified path AI-28 (owner 2026-11-22) — not tested yet. The on-demand deep study:
            // through the updater's stream when it distills; directly through the distiller when
            // ingest-time distillation is off (the person asked, so it is on demand).
            self.tier3Escalator = distillOnIngest ? ingest.makeTier3Escalator() : nil
            if !distillOnIngest {
                KalsmritikoshLog.app.info("Ingest-time memory distillation OFF (ledger-first default — memory warmed on demand)")
            }

            // Hand the engine everything its maintenance needs, then
            // activate it. Only this engine's promoter runs — the others
            // are never even constructed.
            let engineContext = SystemEngineContext(
                enrichment: enrichmentRepo,
                objects: objects,
                entities: entities,
                events: events,
                distiller: memoryDistiller,
                scanForGaps: { [weak self] in
                    guard let self else { return 0 }
                    // System 3 idle maintenance re-derives BOTH the gap layer
                    // and the contradiction layer (both rule-based). The pass
                    // is cancellable: if the user resumes activity while it
                    // runs, a sidebar card asks continue-or-stop (owner
                    // decision 2026-08-15); Stop cancels at the next rule
                    // boundary and the prior derived layers stay intact.
                    let scan = Task { () -> Int in
                        let gaps = await self.scanForGaps()
                        if !Task.isCancelled { await self.scanForContradictions() }
                        // L1 — topics are a derived layer, re-built on the same
                        // idle pass. Deterministic (dedup + minimize + spine):
                        // collapse duplicate facts, then rebuild the minimized
                        // topic set so answers lead with real, few topics without
                        // the owner pressing a button. The optional prose polish
                        // inside buildTopics runs only if a reasoning model is up.
                        // Gated by the .autoTopics module switch.
                        // Skip while a bulk (re)ingest is still running — topics are
                        // a whole-archive layer; building mid-ingest stamps a partial,
                        // document-shaped set. The ingest path rebuilds topics itself
                        // at clean completion (autoBuildTopicsAfterIngest).
                        let bulkIngestActive = await self.isBulkIngestActive
                        if !Task.isCancelled, KnowledgeModuleFlags.isEnabled(.autoTopics), !bulkIngestActive {
                            _ = await self.cleanUpLedger()
                            if !Task.isCancelled { _ = await self.buildTopics() }
                        }
                        // Unified path IN-17 (owner 2026-11-22) — not tested yet. The reader's cleaned
                        // text for rows missing it, in batches, then boilerplate compaction of that
                        // cleaned text (the original content is never changed).
                        if !Task.isCancelled, !bulkIngestActive {
                            _ = await self.backfillCleanContent()
                            if !Task.isCancelled { _ = await self.compactReaderBoilerplate() }
                            // Unified path IN-27 (owner 2026-11-22, round 2) — not tested yet. Older scanned fields re-checked.
                            if !Task.isCancelled { _ = await self.recheckOlderScannedFields() }
                            // Unified path SRC-11 / IN-24 (owner 2026-11-22, round 2) — not tested yet. Files read by an older
                            // reader version are re-read (Shimcache from registries already imported, and the other bumped readers).
                            if !Task.isCancelled { _ = await self.refreshOlderParserOutputs() }
                            // Unified path IN-27 (owner 2026-11-22, round 2) — not tested yet. Extraction counters kept.
                            if !Task.isCancelled, let db = self.database { await ExtractionTelemetryRepository(database: db).persist() }
                        }
                        // L2 — deterministic archive summary on the same idle pass.
                        if !Task.isCancelled, KnowledgeModuleFlags.isEnabled(.summariesAtIdle) {
                            _ = await self.buildSummaries()
                        }
                        // L3 — persist per-subject history for the top entities.
                        if !Task.isCancelled, KnowledgeModuleFlags.isEnabled(.historyAtIdle) {
                            _ = await self.buildHistories()
                        }
                        return gaps
                    }
                    await MainActor.run { self.idleMaintenanceScan = scan }
                    let watcher = Task {
                        while !Task.isCancelled {
                            try? await Task.sleep(nanoseconds: 1_500_000_000)
                            if Task.isCancelled { return }
                            if !SystemActivity.isIdle(threshold: 3) {
                                await MainActor.run {
                                    if self.idleMaintenanceScan != nil {
                                        self.scanContinuePromptPending = true
                                    }
                                }
                                return
                            }
                        }
                    }
                    let gaps = await scan.value
                    watcher.cancel()
                    await MainActor.run {
                        self.idleMaintenanceScan = nil
                        self.scanContinuePromptPending = false
                    }
                    return gaps
                },
                onGapScan: { count in
                    Task { @MainActor in
                        self.proactiveGapCount = count
                        self.ledgerLastMaintainedAt = Date()
                    }
                },
                bumpCitations: { [enrichmentRepo] ids in
                    for id in ids { await enrichmentRepo.bumpCitation(id) }
                }
            )
            await engine.activate(engineContext)
            onShutdown { await engine.deactivate() }
            KalsmritikoshLog.app.info("System engine active: \(engine.mode.rawValue, privacy: .public)")

            // On-device name self-correction — mode-independent, idle-gated.
            // Folds OCR/typo name variants into the corroborated spelling
            // (aliases + tier demotion; never deletes).
            let entityReconciler = EntityReconciler(
                reconcile: { [weak self] in await self?.reconcileEntityNames() ?? 0 }
            )
            await entityReconciler.start()
            onShutdown { await entityReconciler.stop() }

            // Background memory distillation — the idle half of the distill
            // pair (the on-demand button in Settings is the manual half). Gated
            // behind the maintenance choice: distillation can spend an LLM call,
            // so it only runs when the user has opted into background
            // maintenance (Ask / Notify / Automatic). With maintenance Off it is
            // a no-op, preserving the minimum-LLM default — memory is then only
            // warmed on demand (button or at query time).
            let backgroundDistiller = BackgroundMemoryDistiller(
                distill: { [weak self] in
                    guard let self else { return 0 }
                    guard await self.maintenanceGate() else { return 0 }
                    return await self.distillMemory()
                }
            )
            await backgroundDistiller.start()
            onShutdown { await backgroundDistiller.stop() }

            // G2-3 — periodic backfill that re-runs the LLM context-
            // prefix generator on chunks whose row landed with NULL
            // because the LLM timed out during ingest. Per the
            // "quality or nothing" rule, we never substitute heuristic
            // noise into the embedding at ingest; this catches the
            // misses retroactively when the system is idle. Source
            // label is "<source>-backfill" so the operator can
            // distinguish ingest-time from backfilled rows in the
            // data.
            // Ledger-AI v28 — OFF by default. When enabled, the
            // backfiller now writes the prefix AND re-embeds the chunk's
            // vector (prefix + text), so the LLM work actually improves
            // retrieval. Still opt-in because it's LLM-heavy; the archive
            // stays fully FTS + entity + event searchable regardless.
            // Context-prefix work is governed solely by the engine's ingest
            // policy. Single minimum-LLM engine → both are false, so the
            // backfiller never starts and ingest stays zero-LLM. (The old
            // user override that could force the LLM sweep on was removed.)
            let fullPrefixSweep = basePolicy.contextPrefixBackfill
            let firstChunkCardOnly = basePolicy.firstChunkCard && !fullPrefixSweep
            var startedBackfiller: ContextPrefixBackfiller? = nil
            if fullPrefixSweep || firstChunkCardOnly {
                let contextPrefixBackfiller = ContextPrefixBackfiller(
                    chunks: chunks,
                    objects: objects,
                    generator: LLMContextPrefixGenerator(
                        capabilities: capabilities,
                        initialTimeoutMs: 8_000,
                        maxTimeoutMs: 32_000,
                        maxAttempts: 3
                    ),
                    embedder: embedder,
                    vectors: vectors,
                    firstChunkPerObjectOnly: firstChunkCardOnly
                )
                await contextPrefixBackfiller.start()
                onShutdown { await contextPrefixBackfiller.stop() }
                startedBackfiller = contextPrefixBackfiller
                KalsmritikoshLog.app.info("ContextPrefixBackfiller started (mode: \(firstChunkCardOnly ? "document-card/file" : "full sweep", privacy: .public))")
            } else {
                KalsmritikoshLog.app.info("ContextPrefixBackfiller disabled")
            }

            // HISTORY Phase A.8 — periodic re-tier of pre-Phase-A
            // entity rows. Hourly cadence with 500-row batches;
            // demote-only (T2 → T3 when shape rules now flag the
            // value as noise). Never deletes; only updates the
            // quality_tier column.
            let qualityTierBackfiller = QualityTierBackfiller(database: db)
            await qualityTierBackfiller.start()
            onShutdown { await qualityTierBackfiller.stop() }

            // HISTORY Phase C follow-on — populate 5W+H slots for
            // events ingested before schema v21 landed. Without this
            // backfill, the reconstructive path retrieves events the
            // composer can barely describe (every old event's
            // narrative_slots_json is the default '{}'). 6-hour
            // cadence with 200-row batches; idempotent (only touches
            // events whose slot bundle is still empty).
            // L4 (module .eventSlotFill) — the backfiller runs the rule extractor,
            // then fills the empty why/where/how slots with the on-device model
            // under a fact-preserving guard (module-gated inside the composite;
            // off ⇒ rule-only). Reasoner resolves the reasoning capability; nil
            // when no model is up. This is the BACKGROUND path — the inline ingest
            // path at ~1615 stays rule-only (minimum-LLM).
            let slotExtractor = CompositeNarrativeSlotExtractor(reason: { [capabilities] prompt in
                let spec = CapabilitySpec.reasoning(contextTokens: 2_000, purpose: "event.slotFill")
                guard let provider = try? await capabilities.resolve(spec),
                      await provider.isAvailable() else { return nil }
                return try? await provider.generate(
                    prompt: prompt, options: GenerationOptions(maxTokens: 160, temperature: 0.2))
            })
            let narrativeSlotBackfiller = NarrativeSlotBackfiller(
                database: db,
                events: events,
                objects: objects,
                entities: entities,
                extractor: slotExtractor
            )
            await narrativeSlotBackfiller.start()
            onShutdown { await narrativeSlotBackfiller.stop() }

            // HISTORY Phase B.1 — entity co-occurrence graph
            // builder. Rebuilds 4× per day; community detection
            // (B.2) consumes the table. Skips T3 entities so the
            // topic graph doesn't get polluted by hostname-shape
            // noise.
            let cooccurrenceBuilder = CooccurrenceGraphBuilder(database: db)
            await cooccurrenceBuilder.start()
            onShutdown { await cooccurrenceBuilder.stop() }

            // HISTORY Phase B.2 — community detection on the
            // co-occurrence graph. Runs every 12h; greedy
            // agglomerative algorithm with deterministic edge
            // ordering. Communities capped at 100 members so a
            // hub entity (gmail.com, common signatures) doesn't
            // collapse the whole graph into one mega-cluster.
            let communityDetector = AgglomerativeCommunityDetector(database: db)
            await communityDetector.start()
            onShutdown { await communityDetector.stop() }

            // HISTORY Phase B.3 — per-community LLM
            // summarization. Runs 1× per day; produces a title +
            // 2-3 sentence summary per community detected in B.2.
            // Quality-or-nothing: leaves rows blank when the LLM
            // can't produce a clean response, never fabricates.
            let communitySummarizer = CommunitySummarizer(
                database: db,
                entities: entities,
                capabilities: capabilities
            )
            // P6.5 — do NOT run the daily unbounded community summarizer by
            // default: it is silent background LLM maintenance, which the v1
            // release profile forbids (silentLLMBackgroundMaintenanceEnabled =
            // false). Community summaries should be generated lazily when the
            // user opens a topic. Kept wired for internal builds only.
            // Unified path AI-34 (owner 2026-11-22) — not tested yet. The profile in force: on with AI on.
            if ReleaseCapabilityProfile.current().silentLLMBackgroundMaintenanceEnabled {
                await communitySummarizer.start()
                onShutdown { await communitySummarizer.stop() }
            }

            // G3.8 — one-shot ontology backfill. Walks every entity /
            // event row whose `fact_type` is NULL (post-v11 migration)
            // and labels it via the rule-based classifier. Idempotent:
            // safe to re-run; only touches NULL rows. Runs in a detached
            // Task so it doesn't block boot; logs counts when done.
            Task.detached(priority: .utility) { [entities, events, objects, capabilities, factBondsRepo, bondCache, memoryHashCache, entityTimelineCache, entityTrieCache, memoryRepo, vectors, hnsw] in
                let llm = LLMSlotExtractor(capabilities: capabilities)
                let backfill = OntologyBackfill(
                    entities: entities,
                    events: events,
                    llmSlotExtractor: llm,
                    knowledgeObjects: objects,
                    cache: bondCache
                )
                _ = await backfill.run()
                // Warm the five in-memory caches in parallel after
                // backfill: fact_type / memory / timeline / trie /
                // HNSW vector index. Each flips isWarm()/isBuilt()
                // at completion so its consumer stops falling back
                // to SQL.
                async let bondWarm: Void = bondCache.warm(
                    bonds: factBondsRepo,
                    entities: entities,
                    events: events
                )
                async let memoryWarm: Void = memoryHashCache.warm(memory: memoryRepo)
                async let timelineWarm: Void = entityTimelineCache.warm(events: events)
                async let trieWarm: Void = entityTrieCache.warm(entities: entities)
                // G4.2 — load from disk when the persisted graph matches
                // the ledger; otherwise build fresh from SQL and re-persist.
                // Cold-start at 10M vectors: ~30-60s build → ~100ms load.
                // Cache file lives next to knowledge.sqlite so a DB wipe
                // also wipes the index.
                async let hnswWarm: HNSWVectorIndex.BuildStats = {
                    // P9.3 — warm the persisted ANN strategy first (metadata +
                    // IVF centroid cache; milliseconds). The HNSW build below
                    // stays the in-memory strategy's boot job.
                    await annCoordinator.warm()
                    let cacheURL = resolvedDBURL
                        .deletingLastPathComponent()
                        .appendingPathComponent("hnsw-index.bin")
                    let liveCount = (try? await vectors.count()) ?? 0
                    // K11 — the cache is sealed under a key derived from this ledger's key.
                    let cacheKey = LedgerKeychain.load()?.derivedKey(for: "hnsw-cache")
                    // P9.3 — adaptive scale gate: only hold the in-memory HNSW when
                    // the corpus fits the device's RAM budget. Above the cap, skip
                    // the build; SQLiteVectorStore's memory-bounded path serves
                    // queries (correct, slower) instead of OOMing on a huge corpus.
                    let cap = HNSWVectorIndex.recommendedMaxInMemoryVectors
                    if liveCount > cap {
                        KalsmritikoshLog.app.info("HNSW skipped: \(liveCount, privacy: .public) vectors exceed the in-memory cap (\(cap, privacy: .public)); using the memory-bounded disk path.")
                        return HNSWVectorIndex.BuildStats(vectorsLoaded: 0, maxLayer: 0, buildSeconds: 0)
                    }
                    if liveCount > 0,
                       await hnsw.load(from: cacheURL, expectedCount: liveCount, sealedWith: cacheKey) {
                        return await hnsw.stats()
                            ?? HNSWVectorIndex.BuildStats(vectorsLoaded: 0, maxLayer: 0, buildSeconds: 0)
                    }
                    // Speed PERF-28 (owner 2026-11-23) — not tested yet: a long boot build saves a sealed partial graph so a restart resumes it.
                    let partial = cacheKey.map { HNSWVectorIndex.Checkpoint(url: cacheURL.appendingPathExtension("partial"), key: $0) }
                    let stats = await hnsw.build(from: vectors, checkpoint: partial)
                    _ = await hnsw.persist(to: cacheURL, sealedWith: cacheKey)
                    return stats
                }()
                _ = await (bondWarm, memoryWarm, timelineWarm, trieWarm, hnswWarm)
                KalsmritikoshLog.app.info("All five in-memory caches warmed (bond + memory + timeline + trie + HNSW)")
            }

            let watcher = FolderWatcher()
            // Capture weak — when AppState is deallocated the consumer
            // task observes that ingest/watcher are gone and exits.
            // G4.4 + lane-based ingest. The prior shared
            // `maxInFlight=4` capped all formats at one semaphore;
            // a 4-PDF burst could stall image OCR even though Vision
            // ran on a totally different resource (Neural Engine).
            // Lanes give each hardware resource its own cap:
            //   cpu          ≈ cores - 1   (text/PDF/DOCX/EML/...)
            //   neuralEngine = 1           (Vision OCR, Apple Speech)
            //   gpuModel     = 1..2        (future Whisper/PaddleOCR)
            //   llm          = 1           (Ollama context-prefix)
            //   diskIO       = 2..4        (PST/NSF B-tree walks)
            //   network      = 4           (cloud OCR / reasoning)
            // Mixed-format corpora hit ~3× speedup; same-format
            // bursts unchanged (still bounded by their own lane).
            let laneCapacities = LaneScheduler.defaultCapacities(
                processorCount: ProcessInfo.processInfo.activeProcessorCount,
                availableRAMBytes: hardware.totalRAMBytes
            )
            let laneScheduler = LaneScheduler(capacities: laneCapacities)
            let watcherInFlightLimit = BoundedFanOut.watcherLimit(capacities: laneCapacities)
            self.laneScheduler = laneScheduler
            // Phase L — chat + browser loaders are flag-gated for
            // App Store compatibility. Default OFF; user opts in via
            // Settings. Plain-text chat exports default ON since
            // they don't touch any other app's data.
            let flags = FeatureFlags.shared
            let loaderRegistry = LoaderRegistry.standard(
                iMessageEnabled: flags.iMessageLoaderEnabled,
                browserHistoryEnabled: flags.browserHistoryLoaderEnabled,
                chatExportEnabled: flags.chatExportLoaderEnabled
            )
            // 2026-06-28 focus-suspension fix — the watcher consumer
            // previously ran as a plain `Task { ... }` spawned from
            // boot()'s MainActor context. That task inherited
            // MainActor isolation, which meant the `for await event`
            // loop and every `withIngestActivity` continuation got
            // queued through the AppKit main run loop. When the user
            // backgrounded the window, App Nap throttled the main run
            // loop and ingest visibly idled at 0% CPU for minutes at
            // a time. `Task.detached` runs on the cooperative thread
            // pool, immune to MainActor scheduling pressure.
            self.watcherTask = Task.detached(priority: .utility) { [weak self, weak ingest, weak watcher, laneScheduler, loaderRegistry] in
                guard let watcher else { return }
                for await event in watcher.events {
                    guard let ingest, let self else { return }
                    // N4 — a background read is a paid import too: skipped silently (never a paywall from
                    // a background task) when nothing paid stands, or in the sample case.
                    if PaidUse.refusal("read your folders", importing: true) != nil { continue }
                    // F12 — bounded fan-out: only `watcherLimit` files resident at once.
                    await BoundedFanOut.forEach(event.urls, maxInFlight: watcherInFlightLimit) { [weak self, weak ingest] url in
                        guard let self, let ingest else { return }
                        let type = SourceType.detect(from: url)
                        let lane = loaderRegistry.loader(for: type).primaryLane
                        await laneScheduler.withLane(lane) {
                            await self.withIngestActivity(file: url.lastPathComponent) {
                                do {
                                    let result = try await ingest.ingest(fileAt: url)
                                    // GUI walk 2026-11-13 — the sidebar's "new files added" counts documents taken in
                                    // as NEW, once per path; not every change notification (93 for a 9-document ledger).
                                    if result.intakeOutcome == .newLogicalSource {
                                        let path = url.standardizedFileURL.path
                                        await MainActor.run { self.noteDiscoveredFiles([path]) }
                                    }
                                } catch {
                                    KalsmritikoshLog.ingestion.error("Watcher-triggered ingest failed for \(url.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .private)")
                                }
                            }
                        }
                    }
                }
            }
            // T8 — Root reachability sweep at boot. Unreachable roots have
            // their files flagged offline_root; reachable roots' files
            // get restored to .available.
            for root in bookmarks.roots {
                if let url = try? bookmarks.resolve(root) {
                    await watcher.watch(root: root, url: url)
                    if FileManager.default.fileExists(atPath: url.path) {
                        try? await files.markFilesUnderRoot(url, as: .available)
                    } else {
                        try? await files.markFilesUnderRoot(url, as: .offlineRoot)
                    }
                    bookmarks.stopAccessing(url)
                }
            }

            // Commit
            self.database = db
            #if DEBUG
            try await AppStateBootTestHook.failAfterOpen?(db)
            #endif
            self.enrichmentJobs = enrichmentJobsRepo
            // TBJ-FINAL — the time-bounded Job planning envelope, live from boot over the shared ledger.
            self.jobs = JobRepository(database: db)
            // LAB-001 — the canonical Workbench dataset authority, live from boot over the shared ledger.
            self.workbenchDatasets = WorkbenchDatasetRepository(database: db)
            // LAB-002 — the safe transformation engine's writer, live from boot over the shared ledger.
            self.workbenchTransforms = WorkbenchTransformRepository(database: db)
            // LAB-003 — the scenario overlay authority, live from boot over the shared ledger.
            self.workbenchScenarios = WorkbenchScenarioRepository(database: db)
            // LAB-005 — the read-only data-quality analyzer, composing the dataset + scenario authorities.
            if let wbDatasets = self.workbenchDatasets, let wbScenarios = self.workbenchScenarios {
                self.workbenchDataQuality = WorkbenchDataQualityAnalyzer(datasets: wbDatasets, scenarios: wbScenarios)
            }
            // SHELL-001 — the shell navigation-session autosave/resume, live from boot over the shared ledger.
            self.shellSession = ShellSessionRepository(database: db)
            // WORK-CENTER — the guided-workflow numbered-document ledger, live from boot over the shared ledger.
            self.workCenter = WorkCenterRepository(database: db)
            // Owner decision 2026-08-15 — the return-from-idle consent card
            // covers ALL long-running background work, not only the
            // seconds-long maintenance scan.
            startIdleResumeWatcher()
            // INV-01-A — the Investigator case-intake & scope authority, live from boot over the shared ledger.
            let investigationCasesRepo = InvestigationCaseRepository(database: db)
            self.investigationCases = investigationCasesRepo
            self.caseFiles = CaseFileService(database: db, cases: investigationCasesRepo, workspaces: workspacesRepo)
            // Smart-map IN-08 — a reprocess that activates a new reading re-verifies the case records citing that
            // version, once per case per reading, with the outcome in the case log.
            if let caseFiles = self.caseFiles {
                let reverifier = ReprocessedSourceReverifier(database: db, caseFiles: caseFiles)
                // Smart-map S8 (AUTO-01/03) — the automation engine, live from boot: a source whose newer version became
                // current triggers (through the durable outbox) a review of finished work that examined an earlier version.
                let automation = CaseAutomationService(database: db, caseFiles: caseFiles)
                self.caseAutomation = automation
                // Case workflow (owner 2026-12-10) — the way each case is worked, and the person's own templates.
                self.caseWorkflow = CaseWorkflowService(database: db, caseFiles: caseFiles, automation: automation)
                // CS2 (owner 2026-12-10) — each case's professional context, from the ledger.
                let contexts = CaseContextService(database: db)
                self.caseContexts = contexts
                // CS4 (owner 2026-12-10) — procedure packs over the case file and the context.
                self.caseProcedures = CaseProcedureService(caseFiles: caseFiles, contexts: contexts)
                await ingest.setDerivationActivatedHook { svid in
                    _ = await reverifier.reverify(sourceVersionID: svid)
                    _ = await automation.observeSourceVersion(svid)
                }
            }
            // Smart-map IN-09 / SRC-06 — the readable copy is ingested through the one pipeline, linked to its original.
            self.protectedSourceUnlock = ProtectedSourceUnlockService(
                database: db, byteResolver: SourceVersionByteResolver(database: db, vault: evidenceVault),
                ingestDerivative: { original, bytes, name in
                    try await ingest.ingestDerivative(of: original, bytesAt: bytes, filename: name, methodKey: "opened-with-password").sourceVersionID
                })
            self.achMatrices = ACHRepository(database: db)
            let workspaceIntake = InvestigationWorkspaceIntake(
                cases: investigationCasesRepo, workspaces: workspacesRepo,
                coverage: CaseCoverageRepository(database: db))
            self.investigationWorkspaceIntake = workspaceIntake
            // Team work over a shared folder (v198): a submitted file is read in full from the folder, as a file chosen in
            // Add sources is (the folder's access is held while a submission is decided), then taken in through the intake.
            if let caseFiles = self.caseFiles {
                self.caseTeam = CaseTeamService(file: caseFiles.file, intake: workspaceIntake) { url in
                    guard let version = try await ingest.ingest(fileAt: url, intent: .fullAvailable).sourceVersionID else {
                        throw TeamFolderError.missingInput(name: url.lastPathComponent)
                    }
                    return version
                }
            }
            // Speed PERF-40 torrent (owner 2026-11-23) — not tested yet: shared imports of cases that share run in the background.
            if self.caseFiles != nil { self.startTeamSwarmLoop() }
            // INV-01-C1 — the Investigator Ask entry point: composes the active case's authorized scope
            // over the SHARED retriever + SHARED MasterBrain (no persona engine). The brain is built per
            // request via this factory so the case-scoped retriever governs every retrieval pass while the
            // same shared collaborators are reused; building the actor only stores references.
            // Phase B-2 — the generic case-phase artifact ledger (v115): ask
            // answers and dataLab datasets become machine-observable.
            let casePhaseArtifactsRepo = CasePhaseArtifactRepository(database: db)
            self.investigationAnswers = InvestigationAnswerService(
                cases: investigationCasesRepo,
                resolver: CaseRetrievalScopeResolver(evidence: evidenceStoreRepo),
                baseRetriever: retriever,
                evidence: evidenceStoreRepo,
                // A case-scoped brain gets NO archive-wide lookups (setEmailLookup and the like): those
                // query the whole ledger, filtered for sensitivity and workspace but not for the case's
                // source scope. Without them the email/proceeding answerers read only the scoped
                // retrieval, so nothing outside the case can enter an answer.
                makeBrain: { [cloudReaderHolder] scoped in
                    MasterBrain(
                        intentDetector: intentDetector, router: router, retriever: scoped, executor: executor,
                        capabilities: capabilities, verifier: verifier, weeklyBriefing: weeklyBriefing,
                        sessionProfile: sessionProfile, memoryRepo: memoryRepo, narrativeComposer: narrativeComposer,
                        eventsRepo: events, eventLinks: eventLinksRepo, onDemandDistiller: memoryDistiller,
                        derivedObjects: derivedObjectsRepo, answerLedger: answerLedgerRepo, evidenceStore: evidenceStoreRepo,
                        objects: objects, priorityGate: priorityGate, typedFields: TypedFieldRepository(database: db),
                        sensitiveScope: sensitiveScopesRepo,
                        // P1 — the same readers as the archive brain; the service binds the case's cloud scope.
                        cloudReaders: cloudReaderHolder.current)
                },
                artifacts: casePhaseArtifactsRepo,
                // F08 — case-scoped recall on every lane (keyword, vector, events, entities, graph), the
                // scope inside each query before LIMIT. nil policy MIRRORS the shared HybridRetriever
                // (sensitivity is enforced downstream in ExpertContext for base and recovered items alike).
                scopedRecall: SourceScopedRetriever.ScopedRecall(
                    chunks: chunks, sensitivePolicy: nil, vectors: vectors, embedder: embedder,
                    events: events, entities: entities, relationships: relationships),
                objectVersions: { try await objects.sourceVersionsByObject(inSourceVersionIDs: $0) },
                // Plan A — the whole-case AI reader, asked once per case (App/AppState+CaseReading.swift).
                caseReading: caseWholeReading(objects: objects, sensitiveScopes: sensitiveScopesRepo),
                // Unified path REASON-17 (owner 2026-11-22) — not tested yet.
                scopeLedger: InvestigationScopeLedger(database: db))
            // Owner decision 2026-11-30 — the second AI check reports to the front of the app and the ledger; every other
            // background process reports into the same activity list.
            Task { await self.installAnswerCheckSink() }
            installBackgroundActivity()
            // Smart-map S10 (AI) — the case's AI assistant over the same whole-case reading, permission and provider. The
            // identity it records is the person's own settings (provider kind and model), read at run time.
            if let caseFiles = self.caseFiles {
                self.caseAIAssist = CaseAIAssistService(
                    database: db, caseFiles: caseFiles, plan: caseWholeReading(objects: objects, sensitiveScopes: sensitiveScopesRepo),
                    search: CaseSearchService(sources: CaseSearchSources.live(database: db)),
                    identity: { CaseAIAssistService.Identity(provider: OnlineSettings.kind.rawValue, model: OnlineSettings.model) })
            }
            // INV-02 / INV-03 — Subject dossier + Identity resolution, live from boot. Both are persona
            // LENSES over the SHARED canonical entity engine (EntitiesRepository merge/unmerge) bounded to
            // the active case's authorized scope via the ONE CaseRetrievalScopeResolver + CaseScopedEntityResolver.
            let investigationSubjectsRepo = InvestigationSubjectRepository(database: db)
            let caseScopedEntities = CaseScopedEntityResolver(entities: entities, evidence: evidenceStoreRepo)
            self.investigationSubjectDossier = InvestigationSubjectDossierService(
                cases: investigationCasesRepo,
                resolver: CaseRetrievalScopeResolver(evidence: evidenceStoreRepo),
                subjects: investigationSubjectsRepo, entities: entities, scopedEntities: caseScopedEntities)
            self.investigationIdentityResolution = InvestigationIdentityResolutionService(
                cases: investigationCasesRepo,
                resolver: CaseRetrievalScopeResolver(evidence: evidenceStoreRepo),
                scopedEntities: caseScopedEntities, entities: entities,
                decisions: InvestigationIdentityDecisionRepository(database: db))
            // INV-04..07 — the analytical spine (Brainstorm / 5W1H / Evidence collection plan / Hypothesis
            // matrix), live from boot. Case-scoped reasoning over canonical evidence: every citation is
            // checked against the case's authorized scope; a hypothesis is confirmed only when its counted
            // evidence profile supports it; unknowns are never fabricated. Forks no Claim/gap/contradiction
            // authority.
            self.investigationAnalysis = InvestigationAnalysisService(
                cases: investigationCasesRepo,
                resolver: CaseRetrievalScopeResolver(evidence: evidenceStoreRepo),
                evidence: evidenceStoreRepo,
                analysis: InvestigationAnalysisRepository(database: db))
            // INV-08 + INV-12 — the case review desks (Source reliability + Contradiction & gap), live from
            // boot. Both REUSE the shared canonical authorities (SourceReliabilityAssessmentRepository /
            // ContradictionsRepository / GapNodeRepository) bounded to the case scope, and record the case's
            // human disposition in the thin InvestigationDeskReviewRepository — forking none of them and
            // mutating no shared item's global status.
            let investigationDeskReviews = InvestigationDeskReviewRepository(database: db)
            self.investigationReliability = InvestigationReliabilityService(
                cases: investigationCasesRepo,
                resolver: CaseRetrievalScopeResolver(evidence: evidenceStoreRepo),
                reliability: SourceReliabilityAssessmentRepository(database: db), reviews: investigationDeskReviews)
            self.investigationContradictionGap = InvestigationContradictionGapService(
                cases: investigationCasesRepo,
                resolver: CaseRetrievalScopeResolver(evidence: evidenceStoreRepo),
                evidence: evidenceStoreRepo, contradictions: contradictionsRepo, gaps: gapNodesRepo,
                reviews: investigationDeskReviews,
                pass: Self.caseContradictionPass(objects: objects, sensitiveScopes: sensitiveScopesRepo, claims: claimsRepo,
                                                 links: ClaimContradictionRepository(database: db),
                                                 answers: self.investigationAnswers, readers: cloudReaderHolder,
                                                 caseReading: caseWholeReading(objects: objects, sensitiveScopes: sensitiveScopesRepo),
                                                 caseFiles: self.caseFiles?.file,
                                                 conflictDetails: CaseConflictDetailsRepository(database: db)))
            // INV-18 — the case Evidence vault & custody manifest, live from boot. REUSES the shared
            // append-only CustodyRepository + the EvidenceStore per-version content hashes, bounded to the
            // case's authorized source versions. Custody is never broken silently: every entry is a new
            // append-only row in the shared ledger. Forks no custody authority.
            self.investigationCustody = InvestigationCustodyService(
                cases: investigationCasesRepo,
                resolver: CaseRetrievalScopeResolver(evidence: evidenceStoreRepo),
                evidence: evidenceStoreRepo, custody: custodyRepo, database: db)
            // App Store completion §4 — every case output route goes through one service; a release
            // that could not be recorded keeps a pending record beside the ledger and lands at launch.
            if let caseFiles, let custodyService = self.investigationCustody {
                let outputs = CaseOutputService(database: db, caseFiles: caseFiles,
                                                custody: { caseID in try await custodyService.manifest(caseID: caseID) },
                                                pendingDirectory: resolvedDBURL.deletingLastPathComponent().appendingPathComponent("case-output-pending", isDirectory: true))
                self.caseOutputs = outputs
                Task { await outputs.resumePending() }
            }
            // INV-20 — the case Closure authority, live from boot. A case is CLOSED only by a recorded human
            // decision (never auto-closed); the accepted unresolved items are retained (honest closure); a
            // reopen is a new decision that preserves the prior closure. The closure + case status transition
            // are atomic in the durable log.
            self.investigationClosure = InvestigationClosureService(
                cases: investigationCasesRepo,
                resolver: CaseRetrievalScopeResolver(evidence: evidenceStoreRepo),
                closures: InvestigationClosureRepository(database: db))
            // INV-19 — the case Findings & export authority, live from boot. Findings are a case-scoped work
            // product over the SHARED WorkProductAssemblyService (the ONE composition/receipt/run engine),
            // restricted to `case-authorized ∩ SensitiveScope` via the ONE CaseRetrievalScopeResolver; they
            // become the case's findings only by an explicit recorded human approval (never inferred).
            self.investigationFindings = InvestigationFindingsService(
                cases: investigationCasesRepo,
                resolver: CaseRetrievalScopeResolver(evidence: evidenceStoreRepo),
                workspaces: workspacesRepo,
                assembly: try WorkProductAssemblyService(
                    database: db, events: events, contradictions: contradictionsRepo, gaps: gapNodesRepo,
                    workspaces: workspacesRepo),
                runs: WorkProductRunRepository(database: db),
                approvals: InvestigationFindingsApprovalRepository(database: db),
                prepare: Self.caseRolePass(objects: objects, sensitiveScopes: sensitiveScopesRepo, claims: claimsRepo,
                                           reviews: ClaimReviewRepository(database: db),
                                           answers: self.investigationAnswers, readers: cloudReaderHolder,
                                           caseReading: caseWholeReading(objects: objects, sensitiveScopes: sensitiveScopesRepo)))
            // INV-01-C3 — the case DataLab authority, live from boot (also the DataLab persona job's target).
            let investigationDataLabService = InvestigationDataLabService(
                cases: investigationCasesRepo,
                resolver: CaseRetrievalScopeResolver(evidence: evidenceStoreRepo),
                datasets: WorkbenchDatasetRepository(database: db),
                scopes: SensitiveScopeRepository(database: db), artifacts: casePhaseArtifactsRepo)
            self.investigationDataLab = investigationDataLabService
            // #143 — boot the SHARED ProfessionalMethod engine ONCE (registry + run store + canonical evidence
            // gate) and wire the case-scoped method services so the Investigator method / causal / linkage /
            // CAPA persona jobs route into the REAL engine. Every persona resolves this SAME method runtime.
            let sharedMethodCatalog = try ProfessionalMethodCatalog.standard()
            let sharedMethodRuns = MethodRunRepository(database: db)
            let sharedMethodGate = CanonicalWorkflowEvidenceReferenceGate(database: db, scopeRepository: sensitiveScopesRepo)
            let investigationMethodsService = InvestigationMethodService(
                cases: investigationCasesRepo,
                resolver: CaseRetrievalScopeResolver(evidence: evidenceStoreRepo),
                evidence: evidenceStoreRepo,
                methodRuns: sharedMethodRuns, registry: sharedMethodCatalog.methods, gate: sharedMethodGate)
            self.investigationMethods = investigationMethodsService
            let investigationCausalService = InvestigationCausalService(
                cases: investigationCasesRepo, registry: sharedMethodCatalog.methods, methods: investigationMethodsService)
            self.investigationCausal = investigationCausalService
            let investigationLinkageService = InvestigationLinkageService(
                cases: investigationCasesRepo, registry: sharedMethodCatalog.methods, methods: investigationMethodsService)
            self.investigationLinkage = investigationLinkageService
            let investigationCAPAService = InvestigationCAPAService(
                cases: investigationCasesRepo, registry: sharedMethodCatalog.methods, methods: investigationMethodsService)
            self.investigationCAPA = investigationCAPAService
            // #146 — the persona-neutral Handoff / Review read-service, live from boot. It composes the SHARED
            // case authorities (findings approval + closure + custody + case header) into one snapshot so the
            // Handoff & Review UI can review a matter and record the human-only approve / close / reopen
            // decisions. Reads only; forks no authority.
            if let handoffFindings = self.investigationFindings,
               let handoffClosure = self.investigationClosure,
               let handoffCustody = self.investigationCustody {
                self.workProductHandoff = WorkProductHandoffService(
                    cases: investigationCasesRepo, findings: handoffFindings,
                    closure: handoffClosure, custody: handoffCustody)
            }
            // Conformance roadmap 1.0.x-A — run-bound assessment persistence (v107).
            self.conformanceAssessments = ConformanceAssessmentRepository(database: db)
            // Conformance roadmap 1.1 — offline protocol packs + governed reviews (v108).
            self.protocolRegistry = ProtocolRegistryRepository(database: db)
            // Fifth audit — governance ledger (v111), sealed into the audit chain below.
            let governanceRepo = GovernanceEventsRepository(database: db)
            self.governanceEvents = governanceRepo
            // Phase C — atomic approval composer (v112).
            self.approvalTransactions = ApprovalTransactionRepository(database: db)
            // Phase B — machine observation of SOP phases from the case's own
            // ledgers (v113 case↔method-run linkage + the desk services).
            self.phaseObservation = PhaseObservationService(
                analysis: self.investigationAnalysis,
                reliability: self.investigationReliability,
                contradictionGap: self.investigationContradictionGap,
                dossier: self.investigationSubjectDossier,
                identity: self.investigationIdentityResolution,
                methodRuns: sharedMethodRuns,
                artifacts: casePhaseArtifactsRepo)
            // #142 — the ONE production PersonaJobCatalog + the ONE live consumer. The catalog makes the
            // Investigator persona DISCOVERABLE; PersonaJobService ENUMERATES its real jobs and ROUTES a
            // selected job into the real implementation (the case-scoped services wired above). This is the
            // single production composition + consumer — before it, the catalog was exercised only in tests.
            let composedCatalog = try PersonaJobCatalogComposer.composeProduction()
            self.personaJobCatalog = composedCatalog
            self.personaJobs = PersonaJobService(
                catalog: composedCatalog,
                cases: investigationCasesRepo,
                answers: self.investigationAnswers,
                subjectDossier: self.investigationSubjectDossier,
                identityResolution: self.investigationIdentityResolution,
                analysis: self.investigationAnalysis,
                reliability: self.investigationReliability,
                contradictionGap: self.investigationContradictionGap,
                custody: self.investigationCustody,
                closure: self.investigationClosure,
                findings: self.investigationFindings,
                dataLab: investigationDataLabService,
                methods: investigationMethodsService,
                causal: investigationCausalService,
                linkage: investigationLinkageService,
                capa: investigationCAPAService,
                workspaceIntake: workspaceIntake,
                caseFacts: { [investigationDataLabService, genericFactsRepo, events, objects, entities, db] caseID, access in
                    // The case's evidence for a shared executor, under the job's own access context.
                    let (included, withheld) = try await investigationDataLabService.eligibleSourceVersions(caseID: caseID, access: access)
                    let reader = StudioCaseFactsReader(facts: genericFactsRepo, events: events, objects: objects, entities: entities)
                    let facts = try await reader.read(caseTitle: "", sourceVersionIDs: Set(included))
                    // Each admitted document's text, for the executors that quote it verbatim.
                    // Speed PERF-29 (owner 2026-11-23) — not tested yet. Texts, hashes and replaced versions in batched IN
                    // reads (500 ids a query) instead of one query per document / version.
                    let texts = try await objects.fetchContents(ids: facts.documents.map(\.objectID))
                    // Content hashes of the admitted versions, and the case's produced exports.
                    var hashes: [UUID: String] = [:]
                    var replaced: Set<UUID> = []
                    let versionList = Array(Set(included))
                    for start in stride(from: 0, to: versionList.count, by: 500) {
                        let part = versionList[start..<min(start + 500, versionList.count)]
                        let marks = part.map { _ in "?" }.joined(separator: ",")
                        let binds = part.map { SQLValue.uuid($0) }
                        for r in try await db.query("SELECT id, content_hash FROM source_versions WHERE id IN (\(marks));", binds) {
                            if let id = r.uuid(0), let h = r.string(1) { hashes[id] = h }
                        }
                        // B3 — versions a newer version of the same document replaces (an exhibit is flagged).
                        for r in try await db.query("SELECT DISTINCT supersedes FROM source_versions WHERE supersedes IN (\(marks));", binds) {
                            if let id = r.uuid(0) { replaced.insert(id) }
                        }
                    }
                    let exports: [(title: String, text: String)] = try await db.query("""
                        SELECT r.title, x.format, x.exported_at, x.snapshot_text FROM studio_record_exports x
                        JOIN studio_records r ON r.id = x.record_id WHERE r.case_id = ? AND x.snapshot_text <> '' ORDER BY x.exported_at;
                        """, [.uuid(caseID)]).compactMap { r in
                            guard let text = r.string(3) else { return nil }
                            return (title: "\(r.string(0) ?? "Export") (\(r.string(1) ?? "file"), \(r.date(2)?.formatted() ?? ""))", text: text)
                        }
                    // The case's confirmed (unreversed) identity merges: the only way two name forms
                    // become one party in a result (law.parties-issues).
                    let decisions = try await InvestigationIdentityDecisionRepository(database: db).decisions(caseID: caseID)
                    var merged: [MergedIdentity] = []
                    for pair in MergedIdentity.confirmedPairs(decisions) {
                        guard let winner = try await entities.find(byID: pair.winner)?.value,
                              let loser = try await entities.find(byID: pair.loser)?.value else { continue }
                        merged.append(MergedIdentity(canonical: winner, aliases: [loser], decidedBy: pair.actor, decidedAt: pair.at))
                    }
                    return JobEvidence(facts: facts, texts: texts, withheld: withheld, versionHashes: hashes, exports: exports,
                                       replacedVersions: replaced, mergedIdentities: MergedIdentity.grouped(merged))
                },
                jobResults: JobResultRepository(database: db))
            // Unified path AUTO-13 (owner 2026-11-22) — not tested yet: jobs run through the workflow engine.
            await self.personaJobs?.setWorkflowRunner(PersonaJobWorkflowRunner(database: db))
            // PERF.2 — the drainer yields to interactive queries via the same
            // priority gate the brain/ingest use (ING-006). No handlers are
            // registered yet, so drainAll() below is a no-op until the per-kind
            // engines plug in.
            self.enrichmentDrainer = EnrichmentDrainer(jobs: enrichmentJobsRepo, priorityGate: priorityGate)
            // Unified path IN-16 (owner 2026-11-22) — not tested yet. Handlers for queued deep study.
            await self.registerEnrichmentHandlers()
            self.vectorStore = vectors
            self.files = files
            self.objects = objects
            self.chunks = chunks
            self.genericFacts = genericFactsRepo
            self.embedder = embedder
            self.entities = entities
            self.events = events
            self.summariesRepo = summariesRepo
            self.relationships = relationships
            self.memoryRepo = memoryRepo
            self.conversations = conversationsRepo
            self.corpusSnapshots = corpusSnapshotsRepo
            self.answerLedger = answerLedgerRepo
            self.enrichment = enrichmentRepo
            self.gapNodes = gapNodesRepo
            self.monitorSnapshots = monitorSnapshotsRepo
            self.contradictions = contradictionsRepo
            self.factReviews = factReviewsRepo
            self.custody = custodyRepo
            // AUD-CHAIN — seal the three append-only ledgers into a verifiable
            // hash chain. Secret in the Keychain (falls back to a per-run
            // secret if unavailable — still detects corruption). The provider
            // reads ALL ledgers' ordered canonical events at seal/verify time:
            // custody + fact reviews + governance acts (fifth audit — the chain
            // covers approval/assessment/export history, not just evidence).
            // ALCOA ALC-06 — new seals use a key derived from the ledger key (the key backups and the recovery key carry), so a
            // restore or a new Mac verifies them; the device-only secret is kept (never overwritten) to verify older seals.
            let ledgerChainKey = LedgerKeychain.load().map(AuditChainSecret.ledgerKey(from:))
            let deviceSecret = ledgerChainKey == nil ? AuditChainSecret.loadOrGenerate() : AuditChainSecret.loadExisting()
            var chainKeys: [String: Data] = [:]
            if let deviceSecret { chainKeys[AuditChainSecret.deviceKeyID] = deviceSecret }
            // ALCOA ALC-21 — chain keys retired by a key rotation (kept in the encrypted ledger) still verify older seals.
            do { for (id, secret) in try await KeyRotation.retiredChainKeys(db) { chainKeys[id] = secret } } catch {
                KalsmritikoshLog.storage.error("Retired audit-chain keys not read: \(String(describing: error), privacy: .private)")
            }
            if let ledgerChainKey { chainKeys[ledgerChainKey.id] = ledgerChainKey.secret }
            if !chainKeys.isEmpty {
                // EIGHTH AUDIT — the provider THROWS on any ledger-read
                // failure instead of substituting []. A partial event set
                // would let a truncated chain verify as intact; a thrown
                // error makes seal/verify fail, which strict approval
                // treats as a refusal.
                let auditChainService = AuditChainService(
                    database: db, keys: chainKeys, sealingKeyID: ledgerChainKey?.id ?? AuditChainSecret.deviceKeyID,
                    eventProvider: { [weak custodyRepo, weak factReviewsRepo, weak governanceRepo, weak self, db] in
                        var out = try await custodyRepo?.auditChainEvents() ?? []
                        out += try await factReviewsRepo?.auditChainEvents() ?? []
                        out += try await governanceRepo?.auditChainEvents() ?? []
                        // The case-file action log (allegation decisions, interview revisions and
                        // attestations, exhibits, holds, exports, closure and reopening) — brief §5.
                        if let caseFile = await self?.caseFiles?.file { out += try await caseFile.auditChainEvents() }
                        // Case source membership and reopening, findings approvals and withdrawals,
                        // hypothesis decisions — the rest of a case's history (brief §5).
                        out += try await InvestigationCaseRepository(database: db).auditChainEvents()
                        out += try await InvestigationFindingsApprovalRepository(database: db).auditChainEvents()
                        out += try await InvestigationAnalysisRepository(database: db).auditChainEvents()
                        // S5 (TIME-07): investigator-drawn map links, case review decisions and produced outputs.
                        out += try await CaseAuditSources.events(db)
                        // ALCOA ALC-07: AI records/runs/decisions, outbound record, source versions, erasures, revisions.
                        out += try await AuditChainLedgerSources.events(db)
                        // ALCOA ALC-11: the view log (content-free access events).
                        out += try await CaseAccessLog.auditChainEvents(db)
                        // ALCOA ALC-12: recorded clock jumps.
                        out += try await ClockMonitor.auditChainEvents(db)
                        // ALCOA ALC-21: key rotations.
                        out += try await KeyRotation.auditChainEvents(db)
                        return out
                    })
                self.auditChain = auditChainService
                // Seal off the query path, then keep it current on a slow cadence.
                await backgroundScheduler.schedule(BackgroundTaskScheduler.Job(
                    id: "audit.chain.seal", interval: 600,
                    body: { [weak auditChainService] in _ = try? await auditChainService?.seal() }))
                // ALCOA ALC-12 — this session's wall clock paired with the monotonic clock; a check every minute records a
                // jump over two minutes (sealed) and marks the rows recorded since.
                let clock = ClockMonitor(database: db)
                self.clockMonitor = clock
                await clock.start()
                await backgroundScheduler.schedule(BackgroundTaskScheduler.Job(
                    id: "clock.check", interval: 60, body: { [weak clock] in _ = await clock?.check() }))
                // ALCOA ALC-16 — a practice restore of the latest backup once a month (checked every six hours; the test host
                // never runs it on its own).
                if !TestHost.isActive {
                    let ledger = db.url
                    await backgroundScheduler.schedule(BackgroundTaskScheduler.Job(id: "backup.practice", interval: 6 * 3600, body: {
                        guard PracticeRestore.isDue(besideLedgerAt: ledger) else { return }
                        let key = LedgerKeychain.load()
                        _ = await Task.detached(priority: .background) {
                            PracticeRestore.run(besideLedgerAt: ledger, ledgerKey: key, trigger: "scheduled")
                        }.value
                    }))
                }
            } else {
                // Strict approval REFUSES without a chain (fail-closed), so a
                // missing Keychain secret must be loud, not a silent nil.
                KalsmritikoshLog.app.fault("audit-chain secret unavailable — no chain wired; strict-mode approvals will refuse until this is resolved")
            }
            self.sensitiveScopes = sensitiveScopesRepo
            self.screenAuthorizer = ScreenScopeAuthorizer(repository: sensitiveScopesRepo)
            let svc = SensitiveScopeMutationService(repository: sensitiveScopesRepo)
            self.mutationService = svc
            // Observe policy mutations and bump sensitiveScopeRevision on the MainActor
            // so SourceViewer / EvidenceViewer / EventDetailSheet .task(id:) re-fire.
            Task { @MainActor [weak self] in
                for await _ in svc.policyChanges {
                    self?.notifyScopePolicyChanged()
                }
            }
            self.derivedObjects = derivedObjectsRepo
            self.evidenceStore = evidenceStoreRepo
            self.factBonds = factBondsRepo
            self.eventLinks = eventLinksRepo
            let investigationsRepo = InvestigationsRepository(database: db)
            self.investigations = investigationsRepo
            // AI split AI-49 — each step's sub-question is read by the archive agent; one permission for the investigation.
            self.investigationRunner = makeInvestigationRunner(capabilities: capabilities, investigations: investigationsRepo)
            self.eventVersions = EventVersionsRepository(database: db)
            self.provenance = ProvenanceTracer(
                objects: objects,
                chunks: chunks,
                entities: entities,
                events: events,
                links: eventLinksRepo
            )
            self.savedQueries = SavedQueriesRepository(database: db)
            self.workspaces = workspacesRepo
            self.review = ReviewRepository(database: db)
            self.screening = ScreeningRepository(database: db)
            self.transcripts = TranscriptRepository(database: db)
            let confidencePropagatorActor = ConfidencePropagator(
                links: eventLinksRepo,
                events: events,
                database: db
            )
            self.confidencePropagator = confidencePropagatorActor
            let eventVersionsRepo = EventVersionsRepository(database: db)
            // Phase J.15 — Vol 25 ¶10. When any event version lands
            // (user correction, ontology backfill, future LLM
            // refiner), automatically recompute the confidence of
            // every causal link touching that event. The propagator
            // logs its own outcomes; this wiring just connects the
            // two actors.
            await eventVersionsRepo.setOnVersionRecorded { [weak confidencePropagatorActor] eventID in
                await confidencePropagatorActor?.propagate(forEvent: eventID)
            }
            self.eventMutator = EventMutator(
                database: db,
                events: events,
                versions: eventVersionsRepo
            )
            self.assertions = assertionsRepo
            self.ingestAttempts = ingestAttemptsRepo
            self.ingestRuns = IngestRunRepository(database: db)
            // Universal History program (Phase 10 wiring) — the canonical
            // reconstruction engine + its versioned artifact store, over the SAME
            // ledger. Deterministic; no LLM required.
            self.historyEngine = HistoryReconstructionEngine(
                entities: entities, events: events, assertions: assertionsRepo,
                genericFacts: genericFactsRepo, relationships: relationships,
                blockResolver: evidenceStoreRepo,
                // P4-U2 — the H-law source context: email episodes + document
                // classes read from the ledger for the story's own evidence.
                storyContext: { [weak objects] ids in
                    (try? await objects?.storySourceContext(for: ids)) ?? .empty
                })
            self.historyArtifacts = HistoryArtifactRepository(database: db)
            self.sourceRelations = sourceRelationsRepo
            // Phase J.13 — live observability. The pipeline-metrics
            // actor was created earlier (above the IngestCoordinator)
            // so the ingest path could be wired with it; here we just
            // stash a reference and start the polling task.
            self.pipelineMetrics = pipelineMetricsActor
            let live = LiveMetrics(appState: self, pipeline: pipelineMetricsActor)
            self.liveMetrics = live
            self.causalDiscovererService = causalDiscoverer
            self.cooccurrenceBuilderService = cooccurrenceBuilder
            self.communityDetectorService = communityDetector
            self.communitySummarizerService = communitySummarizer
            // Phase J.13 — polling is on-demand. LiveDashboardView
            // calls `live.start()` from `.onAppear` and `live.stop()`
            // from `.onDisappear`, so the 13 COUNT queries only fire
            // while the user is actually on the Live tab.
            self.syntheticQuestions = syntheticQuestionsRepo
            self.syntheticQuestionQueue = synthQueue
            // Exposed so smoke / DataHealthCheck can poke stats; warm
            // completion is async (chained off the OntologyBackfill
            // detached task below).
            self.bondGraphCache = bondCache
            self.memoryCache = memoryHashCache
            self.entityTimeline = entityTimelineCache
            self.entityTrie = entityTrieCache
            // F12 — memory pressure pauses background drains, narrows the ingest lanes, and at
            // critical sheds the retrieval caches (retrieval falls back to SQL).
            let pressure = MemoryPressureGovernor()
            await MemoryPressureResponse.install(on: pressure, ingest: ingest, lanes: laneScheduler,
                                                 memory: memoryHashCache, timeline: entityTimelineCache,
                                                 trie: entityTrieCache,
                                                 rewarm: .init(
                                                    memory: { await memoryHashCache.warm(memory: memoryRepo) },
                                                    timeline: { await entityTimelineCache.warm(events: events) },
                                                    trie: { await entityTrieCache.warm(entities: entities) }))
            await pressure.startMonitoring()
            self.memoryPressure = pressure
            self.hnswIndex = hnsw
            self.timelineEngine = timelineEngine
            self.summarizer = summarizer
            self.compression = compression
            self.graph = graph
            self.memoryDistiller = memoryDistiller
            self.retriever = retriever
            self.weeklyBriefing = weeklyBriefing
            self.hardware = hardware
            self.benchmark = benchmark
            self.capabilities = capabilities
            self.modelChoiceAdvice = advice
            self.ollamaSetupSuggestion = internalOllamaSetupSuggestion
            self.ggufRegistry = gguf
            self.cloudEndpointRegistry = cloudRegistry
            self.expertRegistry = expertRegistry
            self.router = router
            self.workerPool = workerPool
            self.executor = executor
            self.intentDetector = intentDetector
            self.verifier = verifier
            self.backgroundScheduler = backgroundScheduler
            self.folderWatcher = watcher
            self.incrementalUpdater = updater
            self.systemEngine = engine
            self.contextPrefixBackfiller = startedBackfiller
            self.entityReconciler = entityReconciler
            self.backgroundMemoryDistiller = backgroundDistiller
            self.brain = brain
            self.ingest = ingest
            // UNIT C-ii — the receipt's ledger-state stamp reads SQLite's
            // data_version (a mutation counter, nearly free) at ask start.
            // P4-U4 rung 3 — the story door: story-shaped questions go to the
            // reconstruction engine + renderer + durable artifact persistence.
            await brain.setStoryComposer { [weak self] question, access in
                await self?.composeStoryAnswer(question: question, access: access)
            }
            // Unified path HISTORY-09 (owner 2026-11-22) — not tested yet: Ask's reconstructed histories are saved.
            await brain.setHistoryAnswered { [weak self] question, access in
                await self?.persistAskHistory(question: question, access: access)
            }
            // L5 — the subject-first door (status / subject-event questions).
            await brain.setSubjectEventAnswer { [weak self] question, access in
                await self?.composeSubjectEventAnswer(question: question, access: access)
            }
            // The cloud readers (question interpreter, document readers, whole-case reader): installed here
            // and again whenever the person turns AI reading on (AISetup.enable), so no relaunch is needed.
            await installCloudReaders()
            // Emails by exact subject, or sent by one person to another, straight from the ledger.
            let participants = EmailParticipantRepository(database: db)
            await brain.setEmailLookup { [weak chunks] lookup in
                switch lookup {
                case .subject(let subject):
                    let phrase = "\"" + subject.replacingOccurrences(of: "\"", with: " ") + "\""
                    do { return (try await chunks?.searchFTS(phrase, limit: 80) ?? []).map(\.objectID) } catch {
                        KalsmritikoshLog.brain.error("email lookup by subject failed: \(String(describing: error), privacy: .public)")
                        return []
                    }
                case .between(let a, let b):
                    do { return try await participants.messageIDs(from: a, to: b, limit: MasterBrain.emailLookupCap) } catch {
                        KalsmritikoshLog.brain.error("email lookup between people failed: \(String(describing: error), privacy: .public)")
                        return []
                    }
                }
            }
            // Documents naming a person, for exact document counts (brief §7). Archive-wide brain only:
            // case-scoped brains never get this lookup (see makeBrain).
            await brain.setNameLookup { [weak chunks] name in
                let phrase = "\"" + name.replacingOccurrences(of: "\"", with: " ") + "\""
                do {
                    let hits = try await chunks?.searchFTS(phrase, limit: MasterBrain.nameLookupCap) ?? []
                    // The index search matches ANY of the name's words ("Taylor" alone finds "Brock Taylor"):
                    // only passages holding both the given name and the surname are candidates.
                    let naming = hits.filter { ProceedingAnswerer.hasNameWords($0.text, person: name) }
                    let ids = NSOrderedSet(array: naming.map(\.objectID)).compactMap { $0 as? UUID }
                    return (ids, hits.count < MasterBrain.nameLookupCap)
                } catch {
                    KalsmritikoshLog.brain.error("name lookup failed: \(String(describing: error), privacy: .public)")
                    return ([], false)
                }
            }
            // A document count says when further files are exact copies of the documents counted
            // (same bytes: stored once, so they are not separate documents).
            await brain.setIdenticalCopyCount { [weak database] objectIDs in
                guard let database, !objectIDs.isEmpty else { return 0 }
                let marks = objectIDs.map { _ in "?" }.joined(separator: ",")
                do {
                    let rows = try await database.query("""
                    SELECT COUNT(DISTINCT f.id) FROM files f
                    JOIN files c ON c.content_hash = f.content_hash AND c.id <> f.id
                    WHERE f.alias_of IS NOT NULL AND f.content_hash IS NOT NULL
                      AND c.id IN (SELECT file_id FROM knowledge_objects WHERE id IN (\(marks)));
                    """, objectIDs.map { .uuid($0) })
                    return Int(rows.first?.int(0) ?? 0)
                } catch {
                    KalsmritikoshLog.brain.error("identical copy count failed: \(String(describing: error), privacy: .public)")
                    return 0
                }
            }
            // A3 — the tool-grounded middle floor.
            await brain.setToolGroundedFallback { [weak self] question, access in
                await self?.composeToolGroundedAnswer(question: question, access: access)
            }
            // The absent-subject gate. Wired HERE because AppState owns the
            // ledger and MasterBrain deliberately does not: the gate needs one
            // existence query, and the brain stays free of a Database handle.
            //
            // Found by running the answer harness over the owner's real
            // archive: a question about a randomly generated case reference was
            // answered in 1,159 words with THREE CITATIONS, composed from
            // documents about a DIFFERENT case that merely shared the question's
            // shape. See AbsentSubjectGate for the full account.
            await brain.setAbsentSubjectCheck { [weak database] question in
                guard let database else { return nil }
                guard let absence = await AbsentSubjectGate.absence(
                    in: question, database: database) else { return nil }
                return AbsentSubjectGate.notFoundAnswer(
                    for: absence,
                    intent: UserIntent(kind: .factualLookup, scope: .global,
                                       rawQuestion: question))
            }
            await brain.setLedgerStateProvider { [weak database] in
                // C-ii: begin the ask's read snapshot; the returned stamp is
                // data_version read ON the snapshot connection at ask start.
                await database?.beginAskSnapshot()
            }
            await brain.setAskSnapshotEnd { [weak database] in
                await database?.endAskSnapshot()
            }
            // RECOVERY-06 — whatever was erased and came back with a restored (older) backup is erased again
            // before anything is shown.
            if let note = await applyErasureRegister() { restoreNotice = [restoreNotice, note].compactMap { $0 }.joined(separator: " ") }
            self.phase = .ready
            KalsmritikoshLog.app.info("AppState booted successfully")
            // P2.7 — load the on-device model now, not on the first question.
            Self.prewarmOnDeviceModel()

            // W-4b — THE DRAIN RUNS IN THE APP: when any derived row is
            // behind its producer era (a fix shipped since it was written),
            // the ledger drain re-derives it in the background — facts
            // re-extracted, anchors re-minted, orphans swept, milestones
            // rebuilt. This is the "no re-ingest" promise made real for the
            // LIVE app, not only the harness. Idempotent; era-stamped rows
            // skip; suppressed during isolated eval boots.
            if !suppressAutoReingest {
                let drainDB = db
                let drainObjects = objects
                let drainEntities = entities
                let drainEvents = events
                let drainFacts = genericFactsRepo
                let drainEvidence = evidenceStoreRepo
                let drainCapabilities = capabilities
                let drainProjection = self.claimProjection
                Task.detached(priority: .utility) { [weak self] in
                    do {
                        let stale = try await drainDB.query("""
                        SELECT (SELECT COUNT(*) FROM generic_facts WHERE COALESCE(producer_version,0) != \(DerivedProducerVersions.facts) OR \(DomainPackVersions.staleSQLPredicate))   -- Unified path IN-25 (owner 2026-11-22) — not tested yet: per-pack re-extraction
                             + (SELECT COUNT(*) FROM events WHERE COALESCE(producer_version,0) != \(DerivedProducerVersions.events))
                             + (SELECT COUNT(*) FROM entities WHERE COALESCE(producer_version,0) != \(DerivedProducerVersions.entities));
                        """, []).first?.int(0) ?? 0
                        // P3.3 — the drain is also how induction reaches an
                        // archive, and era-staleness alone would never trigger
                        // it: on a freshly ingested archive nothing is stale, so
                        // a switched-on inducer would have sat there doing
                        // nothing. An EMPTY attempt ledger means induction has
                        // never run here, which is its own reason to drain once.
                        // Self-limiting: the first pass writes attempt rows, so
                        // this stops being true immediately afterwards.
                        var inductionNeverRan = false
                        if KnowledgeModuleFlags.isEnabled(.inducedSchema) {
                            let attempts = (try? await drainDB.query(
                                "SELECT COUNT(*) FROM induced_schema_attempts;", []
                            ).first?.int(0)) ?? 0
                            inductionNeverRan = (attempts ?? 0) == 0
                        }
                        if stale > 0 || inductionNeverRan {
                            KalsmritikoshLog.app.info("Ledger drain: \(stale) derived row(s) behind their era\(inductionNeverRan ? " · schema induction has not run yet" : "") — refreshing in the background")
                            let pending = Int(stale)
                            await MainActor.run { self?.ledgerRefreshPending = pending }
                            let coordinator = LedgerDrainCoordinator(
                                database: drainDB, objects: drainObjects, entities: drainEntities,
                                events: drainEvents, facts: drainFacts, evidence: drainEvidence,
                                inducer: InducedSchemaExtractor(capabilities: drainCapabilities),
                                inductionAttempts: InducedSchemaAttemptRepository(database: drainDB))
                            let receipt = try await coordinator.drain()
                            // P1.5 — sources rewritten → re-project their claims
                            // now (the drain reset the cursor), not next launch.
                            if receipt.eventKOsRewritten > 0 || receipt.factsSourcesRewritten > 0 {
                                await drainProjection?.run(at: Date())
                            }
                            await MainActor.run { self?.ledgerRefreshPending = nil }
                        }
                    } catch {
                        await MainActor.run { self?.ledgerRefreshPending = nil }
                        KalsmritikoshLog.app.error("Ledger drain failed (will retry next launch): \(error)")
                    }
                    // SPEC A1.4 (the reachability lesson, applied) — the rest
                    // of the derived-data producers run in the SAME boot pass,
                    // each idempotent and self-skipping when current:
                    // chunk reindex → term salience → topic tree (the Big
                    // Picture's input) → the advisory twins (budgeted).
                    do {
                        _ = try await ChunkReindexCoordinator(database: drainDB).run()
                        // Subject spine BEFORE salience + tree: the anchor
                        // mentions it records are what let one patent's number
                        // link its hearing notice, grant letter and emails.
                        if KnowledgeModuleFlags.isEnabled(.subjectSpine) {
                            _ = try await SubjectSpine(database: drainDB).run()
                        }
                        _ = try await TermSalienceComputer(database: drainDB).run()
                        _ = try await TopicTreeBuilder(database: drainDB).run()
                        // P1.9 — EmailParticipantBackfill existed with ZERO app
                        // callers: mail ingested before OPS-005 never got its
                        // participant occurrences (owner copy: 0 rows). It skips
                        // any email that already has them, so a later boot
                        // writes nothing.
                        let participants = await EmailParticipantBackfill(
                            occurrences: EmailParticipantRepository(database: drainDB),
                            entities: drainEntities, database: drainDB).run(pageSize: 10_000)
                        if participants > 0 {
                            KalsmritikoshLog.app.info("Boot maintenance: \(participants, privacy: .public) email participant occurrence(s) backfilled")
                        }
                        // A6 idempotence (parity finding #2): a per-boot twin
                        // BUDGET means every boot writes until the frontier
                        // drains (~50 docs/200 entities a launch). Loop each
                        // twin to frontier-empty in THIS one pass — later
                        // boots write nothing and the world stands still.
                        while try await EntityPlausibilityTwin(database: drainDB)
                            .runOnce(gate: EntityQualityGate.bundled()).scanned > 0 {}
                        while try await EventRecordTwin(database: drainDB)
                            .runOnce().documentsExamined > 0 {}
                        KalsmritikoshLog.app.info("Boot maintenance pass complete (reindex, terms, tree, twins)")
                        // L4 — the ledger contract over the user's own ledger,
                        // read-only: a violation is logged loudly, never "fixed" here.
                        let violations = try await LedgerContractCheck(database: drainDB).violations()
                        let report = LedgerContractCheck.render(violations)
                        if violations.isEmpty {
                            KalsmritikoshLog.app.info("\(report, privacy: .public)")
                        } else {
                            KalsmritikoshLog.app.error("\(report, privacy: .public)")
                        }
                    } catch {
                        KalsmritikoshLog.app.error("Boot maintenance pass failed (will retry next launch): \(error)")
                    }
                }
            }

            // One-time catch-up: apply the legal/patent milestone extractor to
            // documents ingested BEFORE it existed. New documents already get
            // milestones inline at ingest, so this runs once (flag-guarded) and
            // never blocks boot. Idempotent (backfill clears+regenerates), and
            // suppressed during isolated eval boots to keep them deterministic.
            // §1.1 — never in the sample ledger: this flag is global, and
            // consuming it there would skip the backfill on the user's archive.
            if !suppressAutoReingest, !SampleArchiveMode.isActive,
               !UserDefaults.standard.bool(forKey: "kalsmritikosh.milestones.backfilled.v1") {
                Task { [weak self] in
                    _ = await self?.backfillLegalMilestones()
                    UserDefaults.standard.set(true, forKey: "kalsmritikosh.milestones.backfilled.v1")
                }
            }

            // Post-boot auto-reingest: if a bookmark exists but the DB
            // has zero file rows under that root (recovered from a wiped
            // DB, fresh install on a backed-up machine, or schema migration
            // that dropped rows), kick off a one-shot ingest for that root
            // so the user doesn't have to re-pick the same folder. Runs
            // detached so boot completes immediately.
            //
            // Eval / Gate1Baseline / smoke harnesses skip this — they
            // run against an isolated tempdir DB and don't want the
            // user's persisted bookmarks pulled in (that cascade was
            // the v6/v7/v8 memory-drift timeout root cause).
            if !suppressAutoReingest {
                // PA-PROD B3 — resumable full Claim-projection backfill. Boot is already
                // `.ready`; this runs detached at utility priority and never flips readiness.
                // Single-flight + durable keyset cursor → an interrupted pass resumes where it
                // left off, and the ingest hook drives the SAME actor, so a live incremental
                // projection never scans concurrently with this pass. run() logs its own
                // failures and never throws. Cancelled + restarted cleanly on a re-boot.
                claimProjectionBackfillTask?.cancel()
                claimProjectionBackfillTask = Task.detached(priority: .utility) { [weak self] in
                    guard let backfill = await self?.claimProjection else { return }
                    await backfill.run(at: Date())
                }
                // Detached so the bulk re-ingest pass runs on the
                // cooperative pool, not on MainActor. Pairs with the
                // watcherTask fix above — both are long-running ingest
                // dispatchers that the focus-suspension bug stalled.
                Task.detached(priority: .utility) { [weak self] in
                    // Unified path AI-36 (owner 2026-11-22, round 2) — not tested yet. Detached work loses the task-local
                    // import decision; since legal review LS35 it runs without AI (an earlier import's choice never covers it).
                    await ImportAIPermission.underLastDecision {
                        // PERF-17 — shards a quit or crash left unmerged are merged first.
                        await self?.resumeInterruptedShardMerges()
                        await self?.autoReingestEmptyRoots()
                    }
                }
                // v54 resume — re-ingest any file whose last attempt is still
                // `.started` (a crash/quit interrupted it). Detached + best-
                // effort; idempotent via content-hash + the per-document atomic
                // commit (no partial KO can survive a crash).
                if let ingest = self.ingest {
                    // PI.3 — only runs an earlier launch left mid-flight; a run this launch starts meanwhile is live.
                    let launchMillis = Self.nowMillis()
                    let launch = Date(timeIntervalSince1970: launchMillis / 1000)
                    Task.detached(priority: .utility) { [weak self] in
                        // Unified path AI-36 (owner 2026-11-22, round 2) — not tested yet. Without AI since legal review LS35 (a resumed import asks nothing).
                        let n = await ImportAIPermission.underLastDecision { await ingest.resumeIncompleteIngests(startedBefore: launch) }
                        if n > 0 {
                            KalsmritikoshLog.app.info("AppState: resumed \(n, privacy: .public) interrupted ingest(s)")
                            _ = self
                        }
                        // PERF.2 — re-queue any deferred-enrichment job stranded `running`
                        // by a crash so a fresh drainer picks it up (idempotent stages).
                        if let requeued = try? await self?.enrichmentJobs?.requeueStuckRunning(),
                           requeued > 0 {
                            KalsmritikoshLog.app.info("AppState: re-queued \(requeued, privacy: .public) stuck enrichment job(s)")
                        }
                        // PI.3 — resume any bulk run left mid-flight (its remaining
                        // files only). After the per-file resume so mid-commit files
                        // are already handled; idempotent, so any overlap is a no-op.
                        await self?.resumeInterruptedRuns(startedBefore: launchMillis)
                        // PERF.2 — drain any pending deferred-enrichment jobs (crash-
                        // requeued above). A strict no-op until per-kind handlers are
                        // registered; wired here so the consumer is live infrastructure.
                        _ = await self?.enrichmentDrainer?.drainAll()
                    }
                }
            } else {
                KalsmritikoshLog.app.info("AppState: auto-reingest suppressed (eval / smoke boot)")
            }
        } catch {
            KalsmritikoshLog.app.error("AppState boot failed: \(String(describing: error), privacy: .public)")
            #if DEBUG
            KalsmritikoshLog.app.error("BOOT-FAILURE-CONTEXT ledger: \(databaseURL == nil ? "this Mac's own (default)" : "given by the launch", privacy: .public); ui-test argument: \(UITestIsolation.isActive, privacy: .public); arguments: \(CommandLine.arguments.count, privacy: .public)")
            // A Debug build logs the whole error in pieces (the unified log cuts a long message, and the SQLite reason
            // comes last; the sandbox container is not readable from outside the app).
            do {
                let whole = Array(String(describing: error))
                let size = 700
                let count = (whole.count + size - 1) / size
                for i in 0..<count {
                    let piece = String(whole[(i * size)..<min(whole.count, (i + 1) * size)])
                    KalsmritikoshLog.app.error("BOOT-FAILURE \(i + 1, privacy: .public)/\(count, privacy: .public): \(piece, privacy: .public)")
                }
            }
            #endif
            await abandonFailedBoot(opened: openedDB)
            self.phase = .failed("\(error)")
        }
    }

    /// Deep dive 2026-11-14 batch 1 — a failed boot leaves no open ledger behind: the watcher and the question queue it
    /// started stop, the ledger it opened is closed and cleared (with the coordinator built over it), so "Try again"
    /// opens exactly one ledger. Services built over the closed ledger are replaced by the next boot.
    private func abandonFailedBoot(opened: Database?) async {
        watcherTask?.cancel()
        watcherTask = nil
        await syntheticQuestionQueue?.shutdown()
        syntheticQuestionQueue = nil
        ingest = nil
        let current = database
        database = nil
        await current?.close()
        if let opened, opened !== current { await opened.close() }
    }

    /// Bumps the in-flight counter for the duration of `body`. Caller
    /// passes a display name so the banner can show "last: <file>"
    /// after the work finishes.
    ///
    /// `nonisolated` so detached ingest dispatchers (watcherTask,
    /// autoReingest, boostIngestForQuestion) can wrap their per-file
    /// work without re-pinning the closure body to MainActor. The
    /// counter mutations explicitly hop to MainActor via
    /// `MainActor.run`; the actual ingest work in `body` runs on
    /// whichever executor its caller is on (usually the cooperative
    /// pool, or the IngestCoordinator actor's own queue).
    public nonisolated func withIngestActivity<T>(
        file displayName: String,
        body: () async throws -> T
    ) async rethrows -> T {
        await MainActor.run {
            self.ingestActiveCount += 1
            // Surface the file being worked on RIGHT NOW so a slow/stuck file is
            // visible to the user (e.g. a 91 MB mailbox that legitimately takes
            // minutes). Set before body(); cleared when the last file finishes.
            self.ingestCurrentFile = displayName
        }
        defer {
            // The end-state mutation is scheduled on MainActor but
            // doesn't block the caller — once `body` returns the
            // counter eventually decrements and the banner clears.
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.ingestActiveCount = max(0, self.ingestActiveCount - 1)
                self.ingestLastFile = displayName
                if self.ingestActiveCount == 0 {
                    self.ingestCurrentFile = nil
                    // Clear "last file" after a brief delay so the user
                    // sees it for a beat once everything finishes.
                    try? await Task.sleep(nanoseconds: 4_000_000_000)
                    if self.ingestActiveCount == 0 {
                        self.ingestLastFile = nil
                    }
                }
            }
        }
        return try await body()
    }

    /// Maximum files boosted into ingestion per question. Prevents a
    /// vague question ("what's in my archive?") from drowning the queue.
    public static let maxBoostedFilesPerQuestion = 25

    /// Query-driven priority ingest. When the user asks a question
    /// — especially while bulk ingest is still running or hasn't
    /// started — pull the high-signal nouns out of the question and
    /// hand any filename-matching files in the watched roots straight
    /// to the IngestCoordinator. The actor's serialized queue runs them
    /// next, and T8's hash-idempotent path no-ops on files already
    /// ingested. Fire-and-forget — the brain's own answer call runs in
    /// parallel and gets refined on the user's next question.
    /// Ledger-AI v28 — take a fresh corpus snapshot and persist the
    /// answer (with its claims + citation evidence) against it. Called
    /// after every user-facing answer so the ledger records what the
    /// archive looked like when each answer was produced. Best-effort:
    /// failures are logged, never surfaced to the user.
    /// Persist the shipped answer to the durable ledger. G2/Stage-3: returns
    /// the ledger answer id so the caller can bind the conversation turn to
    /// this durable revision (for evidence restoration on reopen). nil when
    /// no ledger is wired or persistence failed.
    @discardableResult
    /// `originScopeID` (LS24) — the case the question was asked in, stamped on the saved answer so erasing the
    /// case removes it; nil for a library question.
    public func recordAnswer(question: String, answer: VerifiedAnswer, originScopeID: UUID? = nil) async -> UUID? {
        // The brain already committed this answer's durable revision (AEE-M2): writing it again made
        // every answer appear twice in the Answer Journal (user evaluation 2026-11-02, minor 4).
        if let committed = answer.ledgerAnswerID {
            await systemEngine?.onAnswer(answer)
            return committed
        }
        guard let snapshots = corpusSnapshots, let ledger = answerLedger else { return nil }
        let snapshot = await currentCorpusSnapshot()
        var persistedID: UUID?
        do {
            if let snapshot { try await snapshots.insert(snapshot) }
            persistedID = try await ledger.persist(
                question: question,
                answer: answer,
                corpusSnapshotID: snapshot?.id,
                originScopeID: originScopeID
            )
        } catch {
            KalsmritikoshLog.app.error("recordAnswer failed: \(String(describing: error), privacy: .public)")
        }

        // Hand the shipped answer to the active system engine. System 2
        // (Hot/Warm/Cold) folds the citation signal into importance on its
        // next idle scoring pass; the other engines no-op. All mode-
        // specific behaviour now lives in the engine, not here.
        await systemEngine?.onAnswer(answer)
        return persistedID
    }

    /// Build a point-in-time census of the archive from the live repos.
    /// FTS is populated synchronously at chunk insert, so parsed KOs are
    /// immediately searchable — indexedCount tracks parsedCount. Returns
    /// nil if the core repos aren't booted.
    public func currentCorpusSnapshot() async -> CorpusSnapshot? {
        guard let files, let objects else { return nil }
        let fileCount = (try? await files.count()) ?? 0
        let parsed = (try? await objects.count()) ?? 0
        let eventCount = (try? await events?.count() ?? 0) ?? 0
        // Ledgered = parsed KOs that have contributed structured facts.
        // Approximate as parsed when any events exist (the extractor ran);
        // 0 before the first extraction pass.
        let ledgered = eventCount > 0 ? parsed : 0
        return CorpusSnapshot(
            schemaVersion: SchemaMigrations.latestVersion,
            fileCount: fileCount,
            parsedCount: parsed,
            indexedCount: parsed,      // FTS is synchronous at insert
            ledgeredCount: ledgered,
            failedCount: 0
        )
    }

    // MARK: - System-mode selection

    /// Called from the app entry BEFORE `boot()`. On a fresh install this
    /// suspends until the user picks a mode, so the engine boots in the
    /// chosen mode with no relaunch. On later launches it returns at once.
    public func awaitModeSelectionIfNeeded() async {
        // Zero mode choices (owner 2026-09-16): the system mode is pinned to the
        // single minimum-LLM ledger engine (FeatureFlags.systemMode is fixed),
        // so there is nothing for the user to choose. Mark it chosen and boot
        // straight through — the chooser is never presented.
        if !FeatureFlags.shared.systemModeChosen { FeatureFlags.shared.systemModeChosen = true }
    }

    /// Persist the chosen mode and dismiss the chooser. On first run this
    /// unblocks `boot()`. After boot, the change is saved but the running
    /// engine keeps its mode until the next launch (the ingest stream has a
    /// single consumer, so mode is a boot-time decision) — the chooser
    /// surfaces that via `modeAppliesNextLaunch`.
    public func chooseMode(_ mode: SystemMode) {
        FeatureFlags.shared.systemMode = mode
        FeatureFlags.shared.systemModeChosen = true
        showModeChooser = false
        if let cont = modeSelectionContinuation {
            modeSelectionContinuation = nil
            cont.resume()
        }
    }

    /// True once the engine has already booted, so a mode change now only
    /// takes effect on the next launch.
    public var modeAppliesNextLaunch: Bool {
        if case .ready = phase { return true }
        return false
    }

    /// Folder watcher hook — record files the watcher took in as new documents, for the badge. Each path counts once
    /// (FSEvents reports a file several times: created, modified, renamed); a change to a document already held is not new.
    public func noteDiscoveredFiles(_ paths: [String]) {
        for p in paths { newFilePathsSinceLaunch.insert(p) }
        newFilesSinceLaunch = newFilePathsSinceLaunch.count
    }

    // MARK: - Entity name self-correction (on-device, non-destructive)

    /// Fold single-occurrence OCR/typo name variants into the corroborated
    /// spelling — e.g. a garbled signature-line "Thirshendus Sasmal" becomes
    /// an alias of "Shirshendu Sasmal" (seen cleanly several times). Rule-
    /// based, no LLM, no deletes: the variant is aliased + demoted in trust
    /// (T3 / low confidence), so lookups + answers resolve to the winner
    /// while the original row is preserved. Returns how many were folded.
    @discardableResult
    public func reconcileEntityNames() async -> Int {
        guard let entities else { return 0 }
        let people = (try? await entities.canonicalsWithMentionCounts(kind: .person, limit: 2_000)) ?? []
        guard people.count > 1 else { return 0 }
        // Most-corroborated names first — they become the winners.
        let ranked = people.sorted { $0.mentionCount > $1.mentionCount }
        var claimed = Set<UUID>()
        var folded = 0
        // V3 3b — GATE-THEN-FOLD at the reconcile chokepoint: a canonical that
        // fails the quality gate never folds (neither as a winner nor a variant),
        // so "Nil Nil" can't become anyone's name. gateRejected counts the live
        // 4,343's junk blocked each idle pass — climbing pre-drain is the gate
        // WORKING (owner expectation, beside "staleness lights to 716"), a free
        // preview of the inventory V5 retires. No delete: folds are refused only.
        let gate = EntityQualityGate.bundled()
        func gatePasses(_ value: String) -> Bool {
            gate.shouldKeep(Entity(kind: .person, value: value, sourceObjectID: UUID()))
        }
        var gateRejected = 0
        // AI split AI-48 (owner 2026-11-23): the app proposes alias candidates (the OCR-variant rule below); the AI decides.
        // A candidate folds only when the AI's quote-checked records name both spellings as one person (an entity record
        // with the other as "also written as"); otherwise it stays a candidate. RetiredPaths.ruleUnderstanding restores the
        // rule fold.
        let aiDecides = !CaseAIUnderstanding.rulesDecide
        let aiRecords = aiDecides ? await archiveAIRecords() : []
        var undecided = 0
        for i in 0..<ranked.count {
            let winner = ranked[i]
            if claimed.contains(winner.id) { continue }
            guard winner.mentionCount >= 2 else { break }   // list is sorted; rest are <2 too
            guard gatePasses(winner.value) else { gateRejected += 1; continue }
            for j in (i + 1)..<ranked.count {
                let loser = ranked[j]
                if claimed.contains(loser.id) { continue }
                guard loser.mentionCount <= 1 else { continue }   // only lone slips fold in
                guard gatePasses(loser.value) else { gateRejected += 1; continue }
                guard Self.plausibleOCRVariant(winner: winner.normalized, loser: loser.normalized) else { continue }
                if aiDecides, CaseAIUnderstanding.mergeDecision(winner.value, loser.value, records: aiRecords) != .same {
                    undecided += 1
                    continue
                }
                do {
                    // Unified path IN-18 (owner 2026-11-22, round 2) — not tested yet. The fold is recorded in the
                    // reconciliation audit with the tier/confidence it overwrites, so the undo screen can restore them.
                    let before = try await entities.tierAndConfidence(loser.id)
                    try await entities.markOCRVariant(
                        loserID: loser.id,
                        winnerID: winner.id,
                        loserNormalized: loser.normalized
                    )
                    claimed.insert(loser.id)
                    folded += 1
                    if let database {
                        let origin = "ocrVariant:\(before?.tier ?? "T2"):\(before?.confidence ?? 0.5)"
                        do {
                            try await EntityReconciliationAuditRepository(database: database).record(
                                ReconciliationEvent(op: .merge(winner: winner.id, losers: [loser.id]), initiatedByHuman: false,
                                                    atMillis: Int64(Date().timeIntervalSince1970 * 1000)), origin: origin)
                        } catch {
                            KalsmritikoshLog.knowledge.error("Reconcile: fold not audited: \(String(describing: error), privacy: .public)")
                        }
                    }
                    KalsmritikoshLog.knowledge.info("Reconcile: '\(loser.value, privacy: .private)' → variant of '\(winner.value, privacy: .private)'")
                } catch {
                    KalsmritikoshLog.knowledge.error("Reconcile failed: \(String(describing: error), privacy: .public)")
                }
            }
        }
        if undecided > 0 {
            KalsmritikoshLog.knowledge.info("Reconcile: \(undecided, privacy: .public) alias candidate(s) left for the AI to decide (not folded)")
        }
        if gateRejected > 0 {
            KalsmritikoshLog.knowledge.info("Reconcile gate refused \(gateRejected, privacy: .public) junk canonical(s) from folding (pre-drain live noise — gate working)")
        }
        return folded
    }

    /// Conservative same-person test: identical surname, both multi-token,
    /// high Jaro-Winkler. Tuned to catch "thirshendus sasmal" ≈
    /// "shirshendu sasmal" while never merging two genuinely different people.
    nonisolated static func plausibleOCRVariant(winner: String, loser: String) -> Bool {
        guard winner != loser else { return false }
        let w = winner.split(separator: " ")
        let l = loser.split(separator: " ")
        guard w.count >= 2, l.count >= 2 else { return false }
        let ws = String(w.last!), ls = String(l.last!)
        let jw = NameSimilarity.jaroWinkler(winner, loser)
        if ws == ls {
            // Same surname → given-name OCR variant ("thirshendus"/"shirshendu"
            // sasmal). Full-name similarity qualifies.
            return jw >= 0.88
        }
        // V3 3d (F2) — surnames DIFFER: fold ONLY when the given name matches
        // EXACTLY and the surname delta is FULLY EXPLAINED by ≤1 OCR letter-group
        // substitution (mechanism). Jaro-Winkler rides ONLY as a veto FLOOR here,
        // never the qualifying test — so "Sasmal"/"Sasrnal" folds (rn↔m) while
        // "Nair"/"Singh" and "Sharma"/"Verma" never do.
        let wGiven = w.dropLast().joined(separator: " ")
        let lGiven = l.dropLast().joined(separator: " ")
        guard wGiven == lGiven else { return false }
        guard NameOCRConfusion.surnameExplainable(ws, ls) else { return false }
        return jw >= 0.85
    }

    // MARK: - System 3: gap detection + investigation (rule-based)

    /// Scan the ledger for expected-but-missing evidence and persist
    /// GapNodes. Rule-based, no LLM. Runs all three GapDetector rules:
    ///   1. sequence holes in numbered IDs (invoice / payment),
    ///   2. dangling references ("invoice #42" with no such invoice ingested),
    ///   3. reply threads whose original message wasn't ingested.
    /// Returns the count found.
    @discardableResult
    public func scanForGaps() async -> Int {
        guard let entities, let gapNodes else { return 0 }
        let activity = beginProcess("Scanning for evidence gaps")
        defer { finishProcess(activity) }
        // The prior layer is REPLACED only at the very end (clear + insert
        // together): a pass cancelled mid-way (the user's continue-or-stop
        // card) leaves the previous complete derivation intact rather than
        // an empty or partial gap layer.
        let detector = GapDetector()
        var found: [GapNode] = []

        // Rule 1 — holes in numbered sequences. Also collect the known
        // invoice numbers to feed the dangling-reference rule below.
        let numbered: [(Entity.Kind, String)] = [
            (.invoiceNumber, "Invoice"),
            (.paymentID, "Payment")
        ]
        var knownInvoiceNumbers = Set<Int>()
        for (kind, hint) in numbered {
            let rows = (try? await entities.list(kind: kind, limit: 500)) ?? []
            let labels = rows.map(\.value)
            found += detector.detectSequenceGaps(labels: labels, kindHint: hint)
            if kind == .invoiceNumber {
                for label in labels { knownInvoiceNumbers.formUnion(Self.integers(in: label)) }
            }
        }

        if Task.isCancelled { return found.count }   // stopped by the user — prior layer stands

        // Rules 2 & 3 need document bodies + subjects. Load a bounded
        // sample so one huge archive can't make an idle scan expensive.
        if let objects {
            let sample = await loadObjectSample(objects: objects, limit: 300)

            // Rule 2 — dangling references to invoices not in the archive.
            let texts = sample.map { (objectID: $0.id, text: $0.content) }
            found += detector.detectDanglingReferences(
                texts: texts,
                knownNumbers: knownInvoiceNumbers,
                referenceKeyword: "invoice"
            )

            // Rule 10 (A5.7) — masked / redacted values present in the text.
            found += detector.detectRedactedValues(texts: texts)

            // Rule 11 — steps of a person's proceeding implied but not on file.
            found += detector.detectProceedingGaps(texts: texts)

            // Rule 3 — replies whose original (thread root) wasn't ingested.
            // A message is a "root" if its subject carries no reply prefix;
            // a reply hasParent iff some root shares its normalized subject.
            let rootSubjects = Set(
                sample.compactMap { row -> String? in
                    guard let s = row.subject, !s.isEmpty, !Self.isReplySubject(s) else { return nil }
                    let n = Self.normalizeSubject(s)
                    return n.isEmpty ? nil : n
                }
            )
            let replySubjects: [(objectID: UUID, subject: String, hasParent: Bool)] =
                sample.compactMap { row in
                    guard let s = row.subject, !s.isEmpty else { return nil }
                    let hasParent = rootSubjects.contains(Self.normalizeSubject(s))
                    return (objectID: row.id, subject: s, hasParent: hasParent)
                }
            found += detector.detectThreadParent(replySubjects: replySubjects)

            // Rule 4 (A5.7) — messages that reference an attachment that
            // wasn't ingested with them.
            let emailRows = sample
                .filter(\.isEmail)
                .map { (objectID: $0.id, body: $0.content, hasAttachment: $0.hasAttachment) }
            found += detector.detectMissingAttachments(emails: emailRows)

            // Rule 8 (A5.7) — messages that request a reply with none in the
            // archive. A root message has a reply iff some Re:-prefixed message
            // shares its normalized subject.
            let repliedSubjects = Set(
                sample.compactMap { row -> String? in
                    guard let s = row.subject, !s.isEmpty, Self.isReplySubject(s) else { return nil }
                    let n = Self.normalizeSubject(s)
                    return n.isEmpty ? nil : n
                }
            )
            let awaiting: [(objectID: UUID, subject: String, body: String, hasReply: Bool)] =
                sample.compactMap { row in
                    guard row.isEmail, let s = row.subject, !s.isEmpty, !Self.isReplySubject(s) else { return nil }
                    let hasReply = repliedSubjects.contains(Self.normalizeSubject(s))
                    return (objectID: row.id, subject: s, body: row.content, hasReply: hasReply)
                }
            found += detector.detectExpectedResponses(messages: awaiting)

            // Rule 9 (A5.7) — documents present only as a draft (no final).
            let documents = sample
                .filter { !$0.isEmail }
                .map { (objectID: $0.id, filename: $0.filename) }
            found += detector.detectMissingFinalVersion(documents: documents)
        }

        if Task.isCancelled { return found.count }   // stopped by the user — prior layer stands

        // Rule 5 (A5.7) — unreadable regions from the structural layer: sources
        // whose parse was partial / corrupt / encrypted / unsupported / failed.
        if let evidenceStore {
            let issues = (try? await evidenceStore.documentsWithExtractionIssues(limit: 200)) ?? []
            found += detector.detectUnreadableRegions(
                regions: issues.map { (filename: $0.filename, status: $0.status, warningCount: $0.warningCount) }
            )
        }

        // Rule 6 (A5.7) — invoices issued with no matching payment (same amount).
        if let events {
            let recent = (try? await events.recent(limit: 2_000)) ?? []
            let issued = recent.filter { $0.kind == .invoiceIssued }.compactMap { e -> (amount: Double, currency: String, objectID: UUID)? in
                guard let m = ContradictionDetector.amount(of: e) else { return nil }
                return (m.value, m.currency, e.sourceObjectID)
            }
            let paid = recent.filter { $0.kind == .invoicePaid }.compactMap { e -> (amount: Double, currency: String)? in
                guard let m = ContradictionDetector.amount(of: e) else { return nil }
                return (m.value, m.currency)
            }
            found += detector.detectMissingPaymentProof(issued: issued, paid: paid)

            // Rule 10 (A5.7) — cadence breaks: a skipped period in a regular
            // series (recurring event titles arriving weekly/monthly).
            let series = recent.map {
                (seriesKey: GapDetector.normalizeSeriesKey($0.title), date: $0.date, objectID: $0.sourceObjectID)
            }
            found += detector.detectCadenceBreaks(items: series)
        }

        // Rule 7 (A5.7) — custody breaks: files whose bytes changed since first ingest.
        if let custody {
            let mismatches = (try? await custody.recentMismatches(limit: 200)) ?? []
            found += detector.detectCustodyBreaks(
                mismatches: mismatches.map { (detail: $0.detail, fileID: $0.fileID) }
            )
        }

        if Task.isCancelled { return found.count }   // stopped by the user — prior layer stands
        // Atomic-enough replace: clear + insert back-to-back at the end.
        await gapNodes.clear()
        await gapNodes.insertMany(found)
        KalsmritikoshLog.knowledge.info("Gap scan found \(found.count, privacy: .public) likely-missing items (sequence + dangling-ref + thread-parent + missing-attachment + unreadable-region + payment-proof + custody-break + expected-response + final-version + cadence-break)")
        return found.count
    }

    /// Scan the ledger for CONTRADICTIONS — conflicts the archive
    /// supports simultaneously (currently: the same event dated
    /// differently by two independent sources). Rule-based, no LLM.
    /// Persists the open set (replacing the prior scan) and returns the count.
    @discardableResult
    public func scanForContradictions() async -> Int {
        guard let events, let contradictions else { return 0 }
        let activity = beginProcess("Scanning for contradictions")
        defer { finishProcess(activity) }
        let recent = await withSubjectReferences((try? await events.recent(limit: 2_000)) ?? [])
        let detector = ContradictionDetector()
        // A5.6 — date + amount detectors over the same event set.
        var found = detector.detectEventDateConflicts(recent)
            + detector.detectEventAmountConflicts(recent)
            + detector.detectEventLocationConflicts(recent)
            + detector.detectEventSignatureConflicts(recent)
        // A5.6 — causal conflicts over the causal-link graph, when wired.
        if let eventLinks {
            let links = (try? await eventLinks.links(in: recent.map(\.id))) ?? []
            if !links.isEmpty {
                let titles = Dictionary(recent.map { ($0.id, $0.title) }, uniquingKeysWith: { a, _ in a })
                found += detector.detectCausalConflicts(links, title: titles)
            }
        }
        // A5.6 — testimony / statement conflicts over attributed statements.
        if let assertions {
            let asserts = (try? await assertions.recent(limit: 4_000)) ?? []
            if !asserts.isEmpty {
                found += detector.detectStatementConflicts(asserts)
            }
        }
        if Task.isCancelled { return found.count }   // stopped by the user — prior layer stands
        // P3 — the case contradiction check's rows are not this scan's to replace.
        await contradictions.clearKeepingCaseChecks()
        // Stable ids: decisions, map items and the change feed keep matching the same finding after a rescan.
        await contradictions.insertMany(Contradiction.stableIdentities(found))
        let openCount = await contradictions.count()
        self.proactiveContradictionCount = openCount
        KalsmritikoshLog.knowledge.info("Contradiction scan found \(found.count, privacy: .public) conflict(s) (date + amount + location + signature + causal + statement)")
        return found.count
    }

    /// Candidate UI run (A4) — events extracted before SubjectReference existed carry no subject
    /// identifier, so the detector could not tell invoice 401 from invoice 432. Read it from the
    /// event's own source now (only for kinds that name an identified subject, once per source).
    private func withSubjectReferences(_ events: [Event]) async -> [Event] {
        guard let objects else { return events }
        var contentBySource: [KnowledgeObject.ID: String] = [:]
        var out: [Event] = []
        out.reserveCapacity(events.count)
        for event in events {
            guard SubjectReference.reference(of: event) == nil,
                  SubjectReference.family(for: event.kind) != nil else { out.append(event); continue }
            if contentBySource[event.sourceObjectID] == nil {
                do {
                    contentBySource[event.sourceObjectID] = try await objects.load(id: event.sourceObjectID)?.content ?? ""
                } catch {
                    KalsmritikoshLog.knowledge.error("Subject reference: source load failed: \(error.localizedDescription, privacy: .public)")
                    contentBySource[event.sourceObjectID] = ""
                }
            }
            let content = contentBySource[event.sourceObjectID] ?? ""
            if let ref = SubjectReference.reference(for: event.kind, marker: event.summary, in: content) {
                out.append(event.addingAttributes([SubjectReference.attributeKey: AnyCodable(.string(ref))]))
            } else {
                out.append(event)
            }
        }
        return out
    }

    /// Data-grounded "questions from your archive" (NotebookLM-style suggestions,
    /// done the evidence-ledger way). Derived from what's ACTUALLY in the ledger —
    /// top people/organizations/projects, recent events, open contradictions, and
    /// missing-evidence gaps — persona-weighted. Deterministic; no LLM, so it
    /// works even without a reasoning model. Empty until there's data to ground it.
    public func suggestedQuestions(for persona: String, limit: Int = 8) async -> [SuggestedQuestion] {
        var inputs = SuggestedQuestionBuilder.Inputs()
        if let entities {
            inputs.people = ((try? await entities.canonicalsWithMentionCounts(kind: .person, limit: 5)) ?? []).map(\.value)
            inputs.organizations = ((try? await entities.canonicalsWithMentionCounts(kind: .organization, limit: 4)) ?? []).map(\.value)
            inputs.projects = ((try? await entities.canonicalsWithMentionCounts(kind: .project, limit: 4)) ?? []).map(\.value)
        }
        if let events {
            inputs.events = ((try? await events.recent(limit: 6)) ?? []).map(\.title)
        }
        if let contradictions {
            inputs.contradictions = (await contradictions.open(limit: 5)).map(\.description)
        }
        if let gapNodes {
            inputs.gaps = (await gapNodes.all(includeDismissed: false, limit: 5)).map(\.description)
        }
        guard !inputs.isEmpty else { return [] }
        return SuggestedQuestionBuilder().build(persona: persona, inputs: inputs, limit: limit)
    }

    /// Cross-document matrix: for a query, the best-matching verbatim passage from
    /// EACH source document, with citation metadata. Deterministic (FTS + in-memory
    /// grouping), no LLM — the "what does every document say about X?" review a
    /// lawyer/journalist needs, with nothing summarized-away.
    public func crossDocumentMatrix(query: String, maxSources: Int = 40) async -> [CrossDocMatrixRow] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2, let chunks, let objects else { return [] }
        let hits = (try? await chunks.searchFTS(trimmed, limit: 400)) ?? []
        let best = CrossDocumentMatrix.pickBestPerSource(hits, maxSources: maxSources)
        var rows: [CrossDocMatrixRow] = []
        for chunk in best {
            let ko = try? await objects.load(id: chunk.objectID)
            let url = ko?.sourceFile
            let filename = url?.lastPathComponent ?? "Source \(chunk.objectID.uuidString.prefix(8))"
            rows.append(CrossDocMatrixRow(
                objectID: chunk.objectID,
                filename: filename,
                url: url,
                date: ko?.createdAt,
                passage: CrossDocumentMatrix.snippet(chunk.text, query: trimmed),
                ordinal: chunk.ordinal,
                pageNumber: chunk.pageNumber,
                sourceVersionID: chunk.sourceVersionID,
                evidenceBlockID: chunk.evidenceBlockID
            ))
        }
        return rows
    }

    /// "How are these two connected?" — the shortest chain of relationships
    /// linking two entities, each hop with its citation. Bounded breadth-first
    /// expansion over the evidence-backed relationship graph (reusing
    /// RelationshipsRepository.neighbors), then a deterministic shortest path.
    /// Returns nil when no connection is found within `maxHops`.
    public func connectionPath(
        from source: Entity.ID, to target: Entity.ID, maxHops: Int = 5
    ) async -> ResolvedConnection? {
        await connectionSearch(from: source, to: target, maxHops: maxHops, nodeCap: 800).connection
    }

    /// Unified path GRAPH-13 (owner 2026-11-22) — not tested yet. The same bounded breadth-first search,
    /// reporting how far it looked: the hop limit, the node cap, how many people/organisations it reached,
    /// and whether it stopped at the cap — so "no link found" can say what was searched.
    public struct ConnectionSearchOutcome: Sendable {
        public let connection: ResolvedConnection?
        public let maxHops: Int
        public let nodeCap: Int
        public let nodesReached: Int
        public let stoppedAtCap: Bool
    }

    public func connectionSearch(
        from source: Entity.ID, to target: Entity.ID, maxHops: Int, nodeCap: Int
    ) async -> ConnectionSearchOutcome {
        func outcome(_ c: ResolvedConnection?, _ reached: Int, _ capped: Bool) -> ConnectionSearchOutcome {
            ConnectionSearchOutcome(connection: c, maxHops: maxHops, nodeCap: nodeCap, nodesReached: reached, stoppedAtCap: capped)
        }
        guard source != target, let relationships, let entities, let objects else { return outcome(nil, 0, false) }

        // 1. Bounded BFS expansion from the source, collecting undirected edges.
        var adjacency: [Entity.ID: [ConnectionEdge]] = [:]
        var visited: Set<Entity.ID> = [source]
        var frontier: [Entity.ID] = [source]
        let nodeBudget = max(2, nodeCap)
        var hops = 0
        while !frontier.isEmpty, hops < maxHops, visited.count < nodeBudget {
            var next: [Entity.ID] = []
            for node in frontier {
                // Unified path GRAPH-13 (owner 2026-11-22, round 2) — not tested yet. Fan-out bounded by the node cap, not a fixed 80.
                let rels: [Relationship]
                do { rels = try await relationships.neighbors(of: node, limit: max(80, nodeBudget)) } catch {
                    KalsmritikoshLog.app.error("Connection search: neighbours not read: \(error.localizedDescription, privacy: .public)")
                    rels = []
                }
                for r in rels {
                    let nb = r.fromEntityID == node ? r.toEntityID : r.fromEntityID
                    guard nb != node else { continue }
                    let label = r.kind.rawValue.replacingOccurrences(of: "_", with: " ")
                    adjacency[node, default: []].append(
                        ConnectionEdge(neighbor: nb, label: label, evidenceObjectID: r.sourceObjectID)
                    )
                    if !visited.contains(nb) { visited.insert(nb); next.append(nb) }
                }
            }
            if visited.contains(target) { break }
            frontier = next
            hops += 1
        }

        let stoppedAtCap = visited.count >= nodeBudget && !visited.contains(target)
        // 2. Deterministic shortest path over the collected graph.
        guard let path = ConnectionFinder.shortestPath(from: source, to: target, adjacency: adjacency),
              !path.hops.isEmpty else { return outcome(nil, visited.count, stoppedAtCap) }

        // 3. Resolve names + evidence citations.
        let nameByID = Dictionary(
            uniqueKeysWithValues: ((try? await entities.findByIDs(path.nodes)) ?? [])
                .map { ($0.id, ($0.value, $0.kind.rawValue)) }
        )
        let evidenceIDs = Set(path.hops.compactMap(\.evidenceObjectID))
        let filenames = (try? await objects.sourceFilenames(for: evidenceIDs)) ?? [:]
        var urls: [KnowledgeObject.ID: URL] = [:]
        for id in evidenceIDs { if let u = try? await objects.fetchSourceURL(id: id) { urls[id] = u } }

        func name(_ id: Entity.ID) -> String { nameByID[id]?.0 ?? "an entity" }
        let nodes = path.nodes.map { ConnectionNode(id: $0, name: name($0), kind: nameByID[$0]?.1 ?? "") }
        let resolvedHops = path.hops.enumerated().map { (i, h) in
            ResolvedConnectionHop(
                id: i, label: h.label, fromName: name(h.from), toName: name(h.to),
                evidenceFilename: h.evidenceObjectID.flatMap { filenames[$0] },
                evidenceURL: h.evidenceObjectID.flatMap { urls[$0] },
                evidenceObjectID: h.evidenceObjectID
            )
        }
        return outcome(ResolvedConnection(nodes: nodes, hops: resolvedHops), visited.count, stoppedAtCap)
    }

    /// "The whole story of X, in one cited file." Assembles a chronological,
    /// source-cited dossier for a subject (a patent number, person, project…)
    /// from the ledger: overview passages, parties, dated timeline, key clauses,
    /// roadblocks (contradictions), and gaps. Deterministic; every line cites a
    /// source. Returns nil when nothing matches. Renders markdown for export.
    public func subjectDossier(term rawTerm: String) async -> String? {
        let term = rawTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term.count >= 2 else { return nil }
        let lower = term.lowercased()
        var input = SubjectDossierInput(subject: term)
        var filenames: Set<String> = []

        // 1. Matching passages → overview + clause-flavored terms.
        let hits = (try? await chunks?.searchFTS(term, limit: 40)) ?? []
        let koIDs = Array(Set(hits.map(\.objectID)))
        let names = (try? await objects?.sourceFilenames(for: Set(koIDs))) ?? [:]
        func fn(_ id: KnowledgeObject.ID) -> String { names[id] ?? "source \(id.uuidString.prefix(8))" }
        let clauseTerms = ["clause", "grant", "claim", "right", "licen", "provision", "royalt", "assign", "term"]
        for c in hits {
            let f = fn(c.objectID); filenames.insert(f)
            let p = SubjectDossierInput.Passage(text: c.text, filename: f)
            let lc = c.text.lowercased()
            if clauseTerms.contains(where: { lc.contains($0) }), input.clauses.count < 8 {
                input.clauses.append(p)
            } else if input.overview.count < 6 {
                input.overview.append(p)
            }
        }

        // 2. Parties — entities appearing in the matched source documents.
        if let entities, !koIDs.isEmpty {
            let ents = (try? await entities.findInObjects(koIDs, limit: 40)) ?? []
            input.parties = ents.map(\.0)
                .filter { [.person, .organization, .vendor, .client].contains($0.kind) }
                .prefix(15).map(\.value)
        }
        if input.parties.isEmpty, let entities {
            input.parties = ((try? await entities.search(value: term, limit: 10)) ?? []).map(\.value)
        }

        // 3. Timeline — events whose title/summary mentions the term or that come
        //    from a matched source document.
        if let events {
            let koSet = Set(koIDs)
            let recent = (try? await events.recent(limit: 2_000)) ?? []
            let matched = recent.filter { ev in
                ev.title.lowercased().contains(lower)
                || (ev.summary?.lowercased().contains(lower) ?? false)
                || koSet.contains(ev.sourceObjectID)
            }
            let efns = (try? await events.sourceFilenames(forEventIDs: matched.map(\.id))) ?? [:]
            for ev in matched.prefix(60) {
                let f = efns[ev.id] ?? fn(ev.sourceObjectID); filenames.insert(f)
                input.timeline.append(.init(
                    date: ev.date, datePhrase: ev.datePrecision.renderPhrase(date: ev.date),
                    title: ev.title, summary: ev.summary, filename: f
                ))
            }
        }

        // 4. Roadblocks + gaps mentioning the term.
        if let contradictions {
            input.contradictions = (await contradictions.all())
                .filter { $0.description.lowercased().contains(lower) || $0.claimA.lowercased().contains(lower) || $0.claimB.lowercased().contains(lower) }
                .prefix(20).map { "\($0.description) — \($0.claimA) / \($0.claimB)" }
        }
        if let gapNodes {
            input.gaps = (await gapNodes.all(includeDismissed: false))
                .filter { $0.description.lowercased().contains(lower) || $0.reason.lowercased().contains(lower) }
                .prefix(20).map(\.description)
        }
        input.sourceFiles = Array(filenames)

        guard !input.isEmpty else { return nil }
        return SubjectDossier.markdown(input)
    }

    /// Backfill legal/patent MILESTONE events over already-ingested documents
    /// (new ingests get them automatically via the coordinator). Runs the
    /// deterministic PatentLegalEventExtractor across every object's content and
    /// inserts the dated milestone events — the "story spine" for legal matters.
    /// Returns the number of milestone events created.
    @discardableResult
    /// Phase 2 recovery — re-ingest legacy .doc/.xls files that failed before the
    /// real OLE2 parsers landed. Returns a human-readable summary line. Reports
    /// progress via the activity tracker.
    public func recoverLegacyDocuments() async -> String {
        guard let ingest else { return "Ingest not ready." }
        let activity = beginProcess("Recovering legacy .doc / .xls")
        defer { finishProcess(activity) }
        let r = await ingest.reingestFailedLegacy()
        if r.attempted == 0 && r.missing == 0 {
            return "No previously-failed .doc/.xls files found."
        }
        var msg = "✓ Recovered \(r.recovered) of \(r.attempted) legacy file(s)."
        if r.missing > 0 {
            msg += " \(r.missing) were extracted email/zip attachments no longer on disk — re-ingest their source folder (or the mailbox) to recover them through the new parsers."
        }
        return msg
    }

    public func backfillLegalMilestones() async -> Int {
        guard let objects, let events else { return 0 }
        // Idempotent: clear prior milestone events first so re-runs (and the
        // auto-run at boot) never duplicate. Milestones are derived data.
        try? await events.deleteMilestoneEvents()

        // V3 3d (I-5) — scan for OCR-near-duplicate split-suspects, persist the
        // reversible proposed merges, and get the suspect id set: a split-suspect
        // anchor NEVER threads a milestone chain (its identity is under review).
        let suspectAnchors = await reviewAnchorSplitSuspects()

        // Gather all object ids up front (cheap — just UUIDs) so the activity
        // has a real total → % + ETA.
        // Speed PERF-23 (owner 2026-11-23) — not tested yet: keyset pages, not OFFSET.
        var allObjectIDs: [KnowledgeObject.ID] = []
        do { allObjectIDs = try await objects.everyID(pageSize: 500) } catch {
            KalsmritikoshLog.app.error("Legal milestones: KO enumerate failed — \(String(describing: error), privacy: .public)")
        }

        let activity = beginProcess("Rebuilding legal milestones", total: allObjectIDs.count)
        defer { finishProcess(activity) }
        var created = 0
        for (i, id) in allObjectIDs.enumerated() {
            if let content = try? await objects.fetchContent(id: id), !content.isEmpty {
                // V3 3c — thread milestones onto the identifier ANCHOR so the
                // patent's filed→hearing→objection→grant chain lands on ONE
                // subject id, not just the NER participants.
                let anchorIDs = await identifierAnchorIDs(inContent: content, sourceObjectID: id)
                    .filter { !suspectAnchors.contains($0) }   // I-5: split-suspects never thread
                // P4.2 — same collapse + stable ids as the drain's rebuild.
                let milestones = EventDeduper.collapse(PatentLegalEventExtractor.extract(
                    text: content, sourceObjectID: id, entityIDs: anchorIDs)).map(EventDeduper.withStableID)
                if !milestones.isEmpty {
                    try? await events.insertBatch(milestones)
                    created += milestones.count
                }
            }
            if i % 20 == 0 { updateProcess(activity, done: i + 1) }
        }
        updateProcess(activity, done: allObjectIDs.count)
        KalsmritikoshLog.knowledge.info("Legal-milestone backfill created \(created, privacy: .public) event(s)")
        return created
    }

    /// V3 3c — the identifier ANCHORS a document references, resolve-or-created
    /// (idempotent) so milestone events thread onto the canonical patent /
    /// application subject. Deterministic; reuses the single DomainFactExtractor
    /// for identifier detection so backfill and ingest agree on what an anchor is.
    /// Empty when the entities repo is absent — the caller then threads no anchors.
    private func identifierAnchorIDs(inContent content: String, sourceObjectID: UUID) async -> [UUID] {
        guard let entities else { return [] }
        let facts = DomainFactExtractor().extract(fromText: content, subjectLabel: "", blockID: UUID())
        var seen = Set<String>()
        var ids: [UUID] = []
        for f in facts where FactSchemaRegistry.expectedShape(of: f.field) == .identifier {
            guard !f.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            let key = IdentifierAnchor.identityKey(field: f.field, value: f.value)
            guard seen.insert(key).inserted else { continue }
            if let anchorID = try? await entities.resolveOrCreateAnchor(
                field: f.field, value: f.value, sourceObjectID: sourceObjectID) {
                ids.append(anchorID)
            }
        }
        return ids
    }

    /// V3 3d (I-5) — scan the anchor set for OCR-near-duplicate SPLIT-SUSPECTS,
    /// persist a REVERSIBLE proposed-merge review event for each new one, and
    /// return the set of split-suspect anchor ids (the suspect `from` sides) so
    /// callers can exclude them (a split-suspect never threads a milestone chain).
    ///
    /// The proposal is a FactReview(action: .merge, reviewer: "system") — reusing
    /// the existing reversible review vocabulary, NOT a parallel status. Recording
    /// it is only a SUGGESTION: it never calls the entity merge, so the two anchors
    /// stay distinct until a human accepts. Idempotent (an existing proposal for a
    /// pair is not re-recorded), so the boot/backfill re-run never duplicates.
    @discardableResult
    public func reviewAnchorSplitSuspects() async -> Set<UUID> {
        guard let entities else { return [] }
        let anchors = (try? await entities.allAnchors()) ?? []
        let proposals = IdentifierAnchorReview.proposedMerges(among: anchors)
        if let factReviews {
            for p in proposals {
                let existing = (try? await factReviews.history(forSubject: p.fromAnchorID)) ?? []
                let already = existing.contains { $0.action == .merge && $0.newValue == p.toAnchorID.uuidString }
                if already { continue }
                let review = FactReview(
                    subjectKind: .entity, subjectID: p.fromAnchorID, action: .merge,
                    priorValue: p.fromValue, newValue: p.toAnchorID.uuidString,
                    reviewer: "system", reason: p.evidence)
                _ = try? await factReviews.record(review)
            }
            if !proposals.isEmpty {
                KalsmritikoshLog.knowledge.info("I-5: \(proposals.count, privacy: .public) anchor split-suspect merge(s) proposed for review")
            }
        }
        return Set(proposals.map(\.fromAnchorID))
    }

    /// Retrieval self-eval: recall@k measured by querying the vector index with
    /// text drawn from stored chunks and checking whether each chunk comes back.
    /// Label-free quality signal on the user's own data (not the human-labelled
    /// answer benchmark). Returns nil when the vector layer isn't wired.
    public func runRetrievalSelfEval(sampleSize: Int = 200) async -> RetrievalSelfEvalReport? {
        guard let chunks, let embedder, let vectorStore else { return nil }
        let activity = beginProcess("Retrieval self-check", total: sampleSize)
        defer { finishProcess(activity) }
        let report = await RetrievalSelfEval.run(
            chunks: chunks, embedder: embedder, vectors: vectorStore, sampleSize: sampleSize,
            progress: { [weak self] done, total in
                Task { @MainActor in self?.updateProcess(activity, done: done, total: total) }
            }
        )
        KalsmritikoshLog.app.info("Retrieval self-eval: \(report.summary, privacy: .public)")
        return report
    }

    /// Proactive change-monitoring: what contradictions/gaps are NEW or RESOLVED
    /// since the last acknowledged snapshot. Reads the currently-stored ledger
    /// sets (run the scans first for freshest results); deterministic, no LLM.
    public func changeDigest() async -> ChangeReport {
        let contradictions = (await self.contradictions?.all()) ?? []
        let gaps = (await self.gapNodes?.all(includeDismissed: false)) ?? []
        let cSig = Dictionary(contradictions.map { (ChangeDigest.signature($0), $0) }, uniquingKeysWith: { a, _ in a })
        let gSig = Dictionary(gaps.map { (ChangeDigest.signature($0), $0) }, uniquingKeysWith: { a, _ in a })
        let current = Set(cSig.keys).union(gSig.keys)

        let baseline = await monitorSnapshots?.latest()
        let previous = Set(baseline?.signatures ?? [])
        let (added, removed) = ChangeDigest.diff(previous: previous, current: current)

        let newContras = added.compactMap { cSig[$0] }
            .sorted { $0.severity.rawValue > $1.severity.rawValue }
        let newGaps = added.compactMap { gSig[$0] }
        let resolvedContra = removed.filter { $0.hasPrefix("contradiction|") }.count
        let resolvedGap = removed.filter { $0.hasPrefix("gap|") }.count

        return ChangeReport(
            previousDate: baseline?.createdAt,
            newContradictions: newContras,
            resolvedContradictionCount: resolvedContra,
            newGaps: newGaps,
            resolvedGapCount: resolvedGap,
            currentSignatures: Array(current),
            currentContradictionCount: contradictions.count,
            currentGapCount: gaps.count
        )
    }

    /// Mark the current state as reviewed: save it as the new baseline so the
    /// next digest diffs against it. Prunes old snapshots.
    public func acknowledgeChanges(_ report: ChangeReport) async {
        guard let monitorSnapshots else { return }
        await monitorSnapshots.save(MonitorSnapshot(
            createdAt: Date(),
            signatures: report.currentSignatures,
            contradictionCount: report.currentContradictionCount,
            gapCount: report.currentGapCount
        ))
        await monitorSnapshots.prune()
    }

    /// "Where do these two both appear?" — the documents that mention BOTH
    /// entities, plus each entity's footprint (mentions, distinct docs).
    /// Deterministic set intersection over the mention ledger; no model.
    public func compareEntities(a: Entity.ID, b: Entity.ID) async -> EntityComparison? {
        guard a != b, let entities else { return nil }
        let names = Dictionary(
            uniqueKeysWithValues: ((try? await entities.findByIDs([a, b])) ?? []).map { ($0.id, $0.value) }
        )
        let aMentions = (try? await entities.mentions(forEntityID: a, limit: 1000)) ?? []
        let bMentions = (try? await entities.mentions(forEntityID: b, limit: 1000)) ?? []

        func docMap(_ rows: [EntityMentionRow]) -> EntityOverlap.DocMap {
            var m: EntityOverlap.DocMap = [:]
            for r in rows where m[r.objectID] == nil {
                m[r.objectID] = (r.sourceFile.lastPathComponent, r.createdAt, r.sourceFile)
            }
            return m
        }
        let aDocs = docMap(aMentions), bDocs = docMap(bMentions)
        return EntityComparison(
            a: EntityFootprint(name: names[a] ?? "First", mentionCount: aMentions.count, documentCount: aDocs.count),
            b: EntityFootprint(name: names[b] ?? "Second", mentionCount: bMentions.count, documentCount: bDocs.count),
            shared: EntityOverlap.shared(aDocs, bDocs)
        )
    }

    /// Load a bounded sample of objects with their body + email subject
    /// (from metadata) for the rule-based gap detectors. No LLM.
    private func loadObjectSample(
        objects: KnowledgeObjectRepository,
        limit: Int
    ) async -> [(id: UUID, content: String, subject: String?, isEmail: Bool, hasAttachment: Bool, filename: String)] {
        let ids = (try? await objects.allIDs(pageSize: limit)) ?? []
        var out: [(id: UUID, content: String, subject: String?, isEmail: Bool, hasAttachment: Bool, filename: String)] = []
        out.reserveCapacity(ids.count)
        for id in ids {
            guard let obj = (try? await objects.load(id: id)) ?? nil else { continue }
            var subject: String?
            if case .string(let s)? = obj.metadata["subject"]?.value { subject = s }
            // A5.7 — attachment presence: EmailLoader stores ingested attachment
            // URLs as a JSON array under this key; a non-"[]" value means ≥1.
            var hasAttachment = false
            if case .string(let json)? = obj.metadata[EmailLoader.attachmentURLsMetaKey]?.value {
                let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
                hasAttachment = !trimmed.isEmpty && trimmed != "[]"
            }
            out.append((id: obj.id, content: obj.content, subject: subject,
                        isEmail: obj.sourceType.category == .email, hasAttachment: hasAttachment,
                        filename: obj.sourceFile.lastPathComponent))
        }
        return out
    }

    /// True if a subject line is a reply / forward.
    private static func isReplySubject(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return t.hasPrefix("re:") || t.hasPrefix("re ")
            || t.hasPrefix("fwd:") || t.hasPrefix("fwd ")
            || t.hasPrefix("fw:") || t.hasPrefix("fw ")
    }

    /// Strip leading reply / forward prefixes and normalize for matching.
    private static func normalizeSubject(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var changed = true
        while changed {
            changed = false
            for p in ["re:", "fwd:", "fw:", "re ", "fwd ", "fw "] where t.hasPrefix(p) {
                t = String(t.dropFirst(p.count)).trimmingCharacters(in: .whitespaces)
                changed = true
            }
        }
        return t
    }

    /// Every run of digits in a string, parsed to Int (for known-number sets).
    private static func integers(in s: String) -> [Int] {
        var out: [Int] = []
        var current = ""
        for ch in s {
            if ch.isNumber { current.append(ch) }
            else if let n = Int(current) { out.append(n); current = "" }
            else { current = "" }
        }
        if let n = Int(current) { out.append(n) }
        return out
    }

    /// Fishbone (Ishikawa) cause-and-effect for one event — deterministic
    /// graph query over the causal-link ledger. No LLM.
    public func fishbone(forEventID id: Event.ID) async -> Fishbone? {
        guard let events, let eventLinks else { return nil }
        guard let effect = (try? await events.findByIDs([id]))?.first else { return nil }
        let incoming = (try? await eventLinks.incoming(to: id)) ?? []
        let sourceIDs = incoming.map(\.sourceEventID)
        let causeEvents = (try? await events.findByIDs(sourceIDs)) ?? []
        return FishboneAnalyzer().analyze(effect: effect, links: incoming, events: causeEvents)
    }

    /// 5-Whys root-cause chain for one event — walks the causal graph.
    public func fiveWhys(forEventID id: Event.ID, maxDepth: Int = 5) async -> FiveWhysResult? {
        guard let events, let eventLinks else { return nil }
        guard let effect = (try? await events.findByIDs([id]))?.first else { return nil }
        // Pull a generous slice of links + events to walk. For a modest
        // archive this is fine; a huge one would page this.
        let allEvents = (try? await events.recent(limit: 2_000)) ?? []
        let ids = allEvents.map(\.id)
        let links = (try? await eventLinks.links(in: ids)) ?? []
        return FiveWhysAnalyzer().analyze(effect: effect, links: links, events: allEvents, maxDepth: maxDepth)
    }

    public func boostIngestForQuestion(_ question: String) async {
        guard PaidUse.refusal("read your folders", importing: true) == nil else { return }   // N4 — silent in the background
        guard let ingest else { return }
        let nouns = Self.extractNouns(from: question)
        guard !nouns.isEmpty else { return }
        KalsmritikoshLog.ingestion.info("Boost ingest for nouns: \(nouns.joined(separator: ", "), privacy: .public)")
        var collected: [URL] = []
        for root in bookmarks.roots {
            if collected.count >= Self.maxBoostedFilesPerQuestion { break }
            guard let url = try? bookmarks.resolve(root) else { continue }
            defer { bookmarks.stopAccessing(url) }
            let matches = Self.scanFiles(at: url, matching: nouns,
                                         remaining: Self.maxBoostedFilesPerQuestion - collected.count)
            collected.append(contentsOf: matches)
        }
        guard !collected.isEmpty else {
            KalsmritikoshLog.ingestion.info("Boost: no filename matches found")
            return
        }
        KalsmritikoshLog.ingestion.info("Boost: queueing \(collected.count, privacy: .public) file(s) for priority ingest")
        for matchURL in collected {
            // Detached so the per-file ingest runs on the cooperative
            // pool and the boost path doesn't pile MainActor tasks
            // behind any in-flight SwiftUI work. The IngestCoordinator
            // is its own actor, so the actual work runs on its queue
            // regardless of how the caller is scheduled.
            Task.detached(priority: .utility) { [weak self] in
                guard let self else { return }
                await self.withIngestActivity(file: matchURL.lastPathComponent) {
                    // Unified path AI-36 (owner 2026-11-22, round 2) — not tested yet. Without AI since legal review LS35 (a resumed import asks nothing).
                    _ = try? await ImportAIPermission.underLastDecision { try await ingest.ingest(fileAt: matchURL) }
                }
            }
        }
    }

    /// Pull noun-shaped tokens from the raw question via NLTagger
    /// (on-device, English-tuned). Filters common stopwords / weekday
    /// names so generic question vocabulary doesn't trigger boost.
    /// Exposed (internal, not private) so SmokeTest can verify the
    /// extraction is sane on representative questions.
    static func extractNouns(from question: String) -> [String] {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else { return [] }
        let tagger = NLTagger(tagSchemes: [.lexicalClass, .nameType])
        tagger.string = trimmed
        // English-only product — pin the language so NLTagger doesn't
        // emit "Unsupported language X detected." when a question
        // contains pasted non-English fragments.
        tagger.setLanguage(.english, range: trimmed.startIndex..<trimmed.endIndex)
        var nouns = Set<String>()
        let options: NLTagger.Options = [.omitWhitespace, .omitPunctuation, .joinNames]
        tagger.enumerateTags(
            in: trimmed.startIndex..<trimmed.endIndex,
            unit: .word,
            scheme: .lexicalClass,
            options: options
        ) { tag, range in
            if tag == .noun || tag == .otherWord {
                let token = String(trimmed[range])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                if token.count >= 3, !Self.questionStopwords.contains(token) {
                    nouns.insert(token)
                }
            }
            return true
        }
        // Also pick up proper names (people / orgs / places) as
        // first-class boost terms even if NLTagger classified them as
        // something other than `.noun`.
        tagger.enumerateTags(
            in: trimmed.startIndex..<trimmed.endIndex,
            unit: .word,
            scheme: .nameType,
            options: options
        ) { tag, range in
            if tag == .personalName || tag == .organizationName || tag == .placeName {
                let token = String(trimmed[range])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                if token.count >= 3 { nouns.insert(token) }
            }
            return true
        }
        return Array(nouns)
    }

    /// Common question vocabulary that NLTagger sometimes tags as
    /// noun but should never trigger file boosting.
    private static let questionStopwords: Set<String> = [
        "what", "when", "where", "who", "why", "how", "which",
        "tell", "show", "list", "give", "find", "search",
        "thing", "things", "stuff", "item", "items",
        "anyone", "anything", "something", "nothing",
        "today", "yesterday", "tomorrow", "week", "month", "year",
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
        "january", "february", "march", "april", "may", "june",
        "july", "august", "september", "october", "november", "december",
        "kalsmritikosh", "archive", "files", "file", "document", "documents",
        "answer", "question", "questions", "data"
    ]

    /// Walk the file tree under `root` collecting up to `remaining` URLs
    /// whose lowercased lastPathComponent contains ANY of the nouns.
    /// Cheap O(N) filesystem walk — no content reads. Exposed
    /// (internal, not private) so SmokeTest can verify matching.
    static func scanFiles(at root: URL, matching nouns: [String], remaining: Int) -> [URL] {
        guard remaining > 0 else { return [] }
        let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )
        var out: [URL] = []
        while let next = enumerator?.nextObject() as? URL {
            if out.count >= remaining { break }
            let isRegular = (try? next.resourceValues(forKeys: [.isRegularFileKey])
                .isRegularFile) ?? false
            guard isRegular else { continue }
            let name = next.lastPathComponent.lowercased()
            if nouns.contains(where: { name.contains($0) }) {
                out.append(next)
            }
        }
        return out
    }

    /// T8 — Root removal with explicit knowledge-preservation choice.
    /// .stopWatching keeps every learned KO, chunk, entity, event, etc.
    /// .stopAndForget performs the explicit cascading delete of every
    /// file under that root (and via FK cascade, all dependent rows).
    public enum RootRemovalStrategy: Sendable {
        case stopWatching
        case stopAndForget
    }

    public func countFiles(underRoot root: BookmarkStore.Root) async -> Int {
        guard let files,
              let url = try? bookmarks.resolve(root) else { return 0 }
        defer { bookmarks.stopAccessing(url) }
        return (try? await files.countUnderRoot(url)) ?? 0
    }

    /// True while a full erase is in flight (drives the Settings button state).
    public private(set) var deletingAllData = false
    /// W2-5 — set when a legal hold refused a destructive action; the UI shows it and clears it.
    public var legalHoldBlock: String?
    /// LS26 — what the last "Stop and forget" did (files forgotten, stored copies removed or kept); the UI shows it and clears it.
    public var forgetFolderReport: String?

    static let legalHoldCountSQL = """
        SELECT COUNT(*) FROM legal_hold_items i JOIN legal_holds h ON h.id = i.hold_id
        WHERE h.released_at IS NULL AND i.removed_at IS NULL;
        """

    /// Preferences that hold case content (`docs/DATA_FLOW_INVENTORY.md` L15): the studio stores from
    /// before the move into the ledger, the self-score questions/answers and per-case job logs. SOP
    /// drafts and reviews are method authoring, not case content, and stay. The per-case workspace state
    /// (`CaseWorkspaceStore`, candidate review LB3) holds identifiers and the person's search text, and
    /// goes with the case data.
    nonisolated static let caseContentPreferenceKeys = [
        "kalsmritikosh.fa.store", "kalsmritikosh.jn.store", "kalsmritikosh.pl.store", "kalsmritikosh.rca.store",
        "kalsmritikosh.siu.store", "kalsmritikosh.wi.store", "kalsmritikosh.cc.store", "kalsmritikosh.ds.store",
        "kalsmritikosh.gn.store", "kalsmritikosh.in.store", "kalsmritikosh.rs.store", "kalsmritikosh.selfscore.latest",
    ]
    nonisolated static let caseContentPreferencePrefixes = ["kalsmritikosh.jobs.log.", "kalsmritikosh.jobs.ran.", "kalsmritikosh.jobs.na.", CaseWorkspaceStore.keyPrefix]
    /// The preferences a full erase clears. In the test host (same bundle id as the app) this is a
    /// separate suite, so a test erase can never remove the owner's real preferences.
    nonisolated static let erasePreferences: UserDefaults =
        TestHost.isActive
            // Per process: CI runs test hosts in parallel processes, and one host's erase must not
            // clear the preferences another host's test just wrote.
            ? (UserDefaults(suiteName: "kalsmritikosh.tests.erase.\(ProcessInfo.processInfo.processIdentifier)") ?? .standard) : .standard

    /// User-initiated FULL ERASE of all ingested + derived data — the global
    /// "Delete all my data" the app was missing. Removes every watched folder
    /// and empties every ledger table; the on-disk vector-index cache and the
    /// managed-evidence vault copies are dropped too. Your ORIGINAL files on
    /// disk (outside the app container) are NOT touched. This is a deliberate
    /// user action — the preserve-everything directive guards against SILENT
    /// loss, not an explicit erase. Returns the number of tables cleared.
    @discardableResult
    public func deleteAllData() async -> Int {
        guard let db = database, !deletingAllData else { return 0 }
        // W2-5 — an active legal hold blocks erasing the ledger. Fail closed (K2): a hold check that
        // cannot be read is not "no hold".
        let held: Int
        do { held = Int(try await db.query(Self.legalHoldCountSQL, []).first?.int(0) ?? 0) } catch {
            legalHoldBlock = "Not erased: the legal-hold check could not be read (\(error.localizedDescription)). Nothing was deleted."
            KalsmritikoshLog.app.error("Erase refused: legal-hold check unreadable: \(error.localizedDescription, privacy: .public)")
            return 0
        }
        if held > 0 {
            legalHoldBlock = "Not erased: \(held) document\(held == 1 ? " is" : "s are") under a legal hold. Release the hold first (Tools → Legal holds)."
            KalsmritikoshLog.app.notice("Erase refused: \(held, privacy: .public) documents under legal hold")
            return 0
        }
        // The table inventory must be read before anything is touched: an unreadable inventory is an
        // incomplete erase, never an empty one.
        let tables: [String]
        do {
            tables = try await db.query(
                Self.fullEraseTablesSQL, [])
                .compactMap { $0.string(0) }.filter { $0 != "ledger_full_erase" }
        } catch {
            eraseResidue = [(table: "table inventory (unreadable: \(error.localizedDescription))", rows: -1)]
            KalsmritikoshLog.app.fault("FULL ERASE NOT STARTED — the table inventory could not be read")
            return 0
        }
        guard !tables.isEmpty else {
            eraseResidue = [(table: "table inventory (empty)", rows: -1)]
            KalsmritikoshLog.app.fault("FULL ERASE NOT STARTED — the table inventory is empty")
            return 0
        }
        deletingAllData = true
        defer { deletingAllData = false }

        // 1. Forget every watched root so nothing re-ingests. (Copy the list —
        //    removeRoot mutates bookmarks.roots.)
        for root in Array(bookmarks.roots) {
            await removeRoot(root, strategy: .stopAndForget)
        }
        // Stop the background Claim-projection pass and await its wind-down: a pass still
        // running after the wipe writes its cursor rows back and the erase reads as incomplete.
        // The actor stays usable; the next ingest drives it again over the empty ledger.
        claimProjectionBackfillTask?.cancel()
        claimProjectionBackfillTask = nil
        await claimProjection?.cancel()
        // Background writers that hold pre-erase content (the idle maintenance scan: topics,
        // summaries, histories; the idle compression pass) are stopped and awaited, so nothing
        // erased is written back after the wipe. Compression restarts after the erase.
        idleMaintenanceScan?.cancel()
        _ = await idleMaintenanceScan?.value
        idleMaintenanceScan = nil
        await compression?.stop()
        defer { Task { [compression] in await compression?.start() } }
        // Open studio screens: their pending writes are dropped and they write nothing more until
        // reopened — a queued save must not recreate an erased draft (K2 writer barrier).
        await StudioStorage.invalidateAllForErase()

        // 2. Empty every user table in one savepoint. Nothing interleaves with the wipe, and the
        //    count-back sees exactly what the wipe left. The legal-hold check is repeated INSIDE the
        //    destructive boundary: a hold placed meanwhile rolls the whole wipe back. The full-erase
        //    marker lets the append-only guards stand aside (v161) for this act only. AFTER DELETE
        //    triggers can refill an emptied table (deleting chunks writes evidence_revisions), so the
        //    pass repeats until every table is empty. FK off so delete order does not matter.
        struct HoldArrived: Error { let count: Int }
        try? await db.exec("PRAGMA foreign_keys=OFF;", [])
        let atomicResidue: [EraseResidueRow]?
        do {
            atomicResidue = try await db.withSavepoint("full_erase") { db in
                let heldNow = Int(try db.query(AppState.legalHoldCountSQL, []).first?.int(0) ?? 0)
                if heldNow > 0 { throw HoldArrived(count: heldNow) }
                try db.exec("INSERT INTO ledger_full_erase (started_at) VALUES (?);", [.date(Date())])
                var left: [EraseResidueRow] = []
                for _ in 0..<3 {
                    for t in tables { try? db.exec("DELETE FROM \"\(t)\";", []) }
                    left = []
                    for t in tables {
                        let n = (try? db.query("SELECT COUNT(*) FROM \"\(t)\";", []).first?.int(0)).flatMap { $0 }.map { Int($0) } ?? -1
                        if n != 0 { left.append(EraseResidueRow(table: t, rows: n)) }
                    }
                    if left.isEmpty { break }
                }
                // Unified path SEARCH-17 (owner 2026-11-22, round 2) — not tested yet. The reference shelf: its tables
                // are emptied above (they are user tables); its search index (an FTS table, skipped by the inventory)
                // is emptied here and counted back, so no shelf text survives a full erase.
                do {
                    try db.exec("INSERT INTO reference_shelf_fts(reference_shelf_fts) VALUES('delete-all');", [])
                    let n = Int(try db.query("SELECT COUNT(*) FROM reference_shelf_fts;", []).first?.int(0) ?? 0)
                    if n != 0 { left.append(EraseResidueRow(table: "reference_shelf_fts", rows: n)) }
                } catch {
                    KalsmritikoshLog.app.error("Full erase: the reference shelf index could not be emptied: \(error.localizedDescription, privacy: .public)")
                    left.append(EraseResidueRow(table: "reference_shelf_fts", rows: -1))
                }
                try db.exec("DELETE FROM ledger_full_erase;", [])
                return left
            }
        } catch let hold as HoldArrived {
            try? await db.exec("PRAGMA foreign_keys=ON;", [])
            legalHoldBlock = "Not erased: a legal hold was placed while the erase was starting (\(hold.count) document\(hold.count == 1 ? "" : "s")). Nothing was deleted."
            KalsmritikoshLog.app.notice("Erase rolled back: a legal hold arrived during the erase")
            return 0
        } catch {
            KalsmritikoshLog.app.error("Full-erase savepoint failed: \(error.localizedDescription, privacy: .public)")
            atomicResidue = nil
        }
        try? await db.exec("PRAGMA foreign_keys=ON;", [])
        // 3. Managed files beside the ledger (vector-index cache, managed-evidence vault): removed
        //    under an operation record, then checked. A database savepoint cannot make file deletion
        //    atomic; the record lets an interrupted removal finish at the next launch, and anything
        //    that is still there is reported, never assumed gone.
        let fileResidue = Self.removeManagedFiles(besideLedgerAt: db.url)
        // 4. Preferences that hold case content.
        let defaults = Self.erasePreferences
        for key in Self.caseContentPreferenceKeys { defaults.removeObject(forKey: key) }
        for key in defaults.dictionaryRepresentation().keys where Self.caseContentPreferencePrefixes.contains(where: { key.hasPrefix($0) }) {
            defaults.removeObject(forKey: key)
        }
        // 4b. SEC-07 — every case reminder (pending and shown) goes; RECOVERY-06 — the erase is remembered
        //     outside the ledger, so a backup made before it is refused rather than silently restored.
        await CaseReminders.remove(caseID: nil)
        // 4c. S18 (SEC-07) — macOS's Spotlight index keeps nothing this app put there; a configured sync folder is no
        //     longer synced (it would refill the emptied ledger from the other devices' changes) and is named as kept:
        //     its batches are sealed and signed by each device, so the app cannot empty them — removing the folder does.
        await refreshSpotlightAfterErasure()
        var registerResidue: [String] = []
        if SyncSettings.isConfigured {
            let name = SyncSettings.folder()?.lastPathComponent ?? "the sync folder"
            stopSyncing()
            registerResidue.append("sync folder “\(name)” (no longer synced on this Mac; its encrypted changes stay in the folder until it is removed)")
        }
        let fullErasedAt = Date().timeIntervalSince1970
        if let left = ErasureRegister.recordReporting(.init(kind: .full, idHash: nil, eraseSources: nil, erasedAt: fullErasedAt),
                                                      besideLedgerAt: db.url) {
            registerResidue.append(left)
        }
        // SEC-07 — backups this Mac made before the erase still hold everything (a restore of one is refused here):
        // named, never deleted by the erase. The Keychain keeps the ledger key (the emptied ledger stays encrypted with it).
        let backups = Self.backupsBefore(fullErasedAt, besideLedgerAt: db.url)
        if !backups.entries.isEmpty {
            registerResidue.append("\(backups.entries.count) backup(s) made before this erase still hold the data (restoring one here is refused; delete them to remove it): "
                                   + backups.entries.map(BackupLog.line).joined(separator: "; "))
        }
        if let problem = backups.problem { registerResidue.append(problem) }
        // 5. Return the freed pages to the filesystem. Without VACUUM the
        //    emptied knowledge.sqlite keeps its full pre-erase size on disk
        //    (owner witness: 121 MB with every table at 0 rows), which reads
        //    as "my data wasn't deleted" — a promise breach for an erase.
        try? await db.exec("VACUUM;", [])

        // 6. P4.3 — PROVE IT. Count the rows back; a residue is reported, logged as a fault and left
        //    VISIBLE rather than folded into the success number. The savepoint's own count is the
        //    verdict; a savepoint that could not run is re-counted. Files that survived are residue too.
        var residue: [(table: String, rows: Int)]
        if let atomicResidue {
            residue = atomicResidue.map { (table: $0.table, rows: $0.rows) }
        } else {
            residue = await Self.eraseResidue(db: db, tables: tables)
        }
        residue += fileResidue.map { (table: "file: \($0)", rows: -1) }
        residue += registerResidue.map { (table: $0, rows: -1) }
        residue.sort { $0.rows == $1.rows ? $0.table < $1.table : $0.rows > $1.rows }
        eraseResidue = residue
        newFilesSinceLaunch = 0
        newFilePathsSinceLaunch.removeAll()
        if residue.isEmpty {
            KalsmritikoshLog.app.info("Deleted all ingested data — \(tables.count, privacy: .public) table(s) cleared and VERIFIED EMPTY, managed files removed (user-initiated full erase)")
        } else {
            let residueCount = residue.count
            KalsmritikoshLog.app.fault("FULL ERASE INCOMPLETE — \(residueCount, privacy: .public) item(s) still hold data after the wipe")
        }
        return tables.count
    }

    /// S18 (SEC-07) — the tables a full erase empties. `_` is a LIKE wildcard: the old unescaped '%_fts%' also skipped
    /// every table whose name holds "fts" after its first letter (a "…drafts…" or "…shifts…" store), so a full erase
    /// left those rows and did not count them back. Escaped, as CaseEraser.userTables is (S16).
    nonisolated static let fullEraseTablesSQL =
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite\\_%' ESCAPE '\\' AND name NOT LIKE '%\\_fts%' ESCAPE '\\';"

    /// The operation record of a full erase's file steps (beside the ledger).
    nonisolated static let fullEraseRecordName = "full-erase-pending.json"

    /// Remove the app-managed files beside the ledger under an operation record; returns the names
    /// still present afterwards. Safe to call again: an interrupted removal finishes on the next call.
    @discardableResult
    nonisolated static func removeManagedFiles(besideLedgerAt ledgerURL: URL) -> [String] {
        let dir = ledgerURL.deletingLastPathComponent()
        // Speed PERF-28 (owner 2026-11-23) — not tested yet: the saved partial HNSW build is erased too.
        let targets = ["hnsw-index.bin", "hnsw-index.bin.partial", "EvidenceVault", "EvidenceVault-open", SecureStaging.folderName]
        let fm = FileManager.default
        let record = dir.appendingPathComponent(fullEraseRecordName)
        if let data = try? JSONSerialization.data(withJSONObject: ["targets": targets, "startedAt": Date().timeIntervalSince1970]) {
            do { try data.write(to: record, options: .atomic) } catch {
                KalsmritikoshLog.app.error("Full-erase operation record not written: \(error.localizedDescription, privacy: .private)")
            }
        }
        var left: [String] = []
        for name in targets {
            let url = dir.appendingPathComponent(name)
            guard fm.fileExists(atPath: url.path) else { continue }
            do { try fm.removeItem(at: url) } catch {
                KalsmritikoshLog.app.error("Full erase could not remove \(name, privacy: .public): \(error.localizedDescription, privacy: .private)")
            }
            if fm.fileExists(atPath: url.path) { left.append(name) }
        }
        if left.isEmpty { try? fm.removeItem(at: record) }
        return left
    }

    /// At launch: finish the file steps of a full erase that was interrupted.
    nonisolated static func resumePendingFullErase(besideLedgerAt ledgerURL: URL) {
        let record = ledgerURL.deletingLastPathComponent().appendingPathComponent(fullEraseRecordName)
        guard FileManager.default.fileExists(atPath: record.path) else { return }
        let left = removeManagedFiles(besideLedgerAt: ledgerURL)
        KalsmritikoshLog.app.notice("Resumed an interrupted full erase: \(left.isEmpty ? "files removed" : "still present: " + left.joined(separator: ", "), privacy: .public)")
    }

    struct EraseResidueRow: Sendable { let table: String; let rows: Int }

    /// Tables that still held rows after the last full erase. EMPTY is the
    /// expected state; anything here means the erase did not finish and the
    /// slate is NOT clean. Surfaced in Settings so it cannot only live in a log.
    public private(set) var eraseResidue: [(table: String, rows: Int)] = []

    /// Count rows back after a wipe. A table whose COUNT cannot be read is
    /// reported as residue with `rows = -1`: unreadable is not the same as
    /// empty, and treating it as empty is how an unverified erase passes for a
    /// verified one.
    nonisolated static func eraseResidue(
        db: Database, tables: [String]
    ) async -> [(table: String, rows: Int)] {
        var residue: [(table: String, rows: Int)] = []
        for t in tables {
            guard let rows = try? await db.query("SELECT COUNT(*) FROM \"\(t)\";", []) else {
                residue.append((table: t, rows: -1))
                continue
            }
            let n = Int(rows.first?.int(0) ?? 0)
            if n != 0 { residue.append((table: t, rows: n)) }
        }
        return residue.sorted { $0.rows == $1.rows ? $0.table < $1.table : $0.rows > $1.rows }
    }

    /// One-click "start fresh": erase every ingested row IN PLACE (works even
    /// while the DB is open — no file-handle games) and then force a full
    /// re-ingest of all bookmarked roots through the current pipeline. This is
    /// the reliable wipe: a file-level delete of knowledge.sqlite is defeated by
    /// the app's open handle, and the boot auto-reingest only fires when a root
    /// has ZERO files — so once any rows survive, it silently skips. Returns a
    /// human-readable summary. Progress shows on the live panel + activity tracker.
    @discardableResult
    public func wipeAndReingestEverything() async -> String {
        let wipe = beginProcess("Erasing all ingested data")
        let cleared = await deleteAllData()
        finishProcess(wipe)
        if let block = legalHoldBlock { return block }
        // Let boot-time one-shots (milestone spine) re-run over the fresh corpus.
        UserDefaults.standard.removeObject(forKey: "kalsmritikosh.milestones.backfilled.v1")
        let n = await ingestAllRoots()
        let mile = beginProcess("Building timeline milestones…")
        _ = await backfillLegalMilestones()
        finishProcess(mile)
        return "✓ Erased \(cleared) tables, re-ingested \(n) file(s) with the evidence-first pipeline. Vectors deepen in the background."
    }

    /// A cheap progress snapshot for the live-activity panel's bars: how many
    /// files are parsed and how many chunks are embedded, each with its total.
    /// One query, four COUNTs — safe to poll every couple of seconds.
    public struct IngestProgress: Sendable, Equatable {
        public var filesDone = 0, filesTotal = 0
        public var embedDone = 0, embedTotal = 0
        /// UI journey 2026-10-30b/c: files whose last ingest attempt failed. They count as processed
        /// (the pass is over for them) and are shown as failed, so the indicator reaches a terminal
        /// state instead of "1 item remaining" forever.
        public var filesFailed = 0
        /// A10 (2026-12-22): files whose pass ended with no text (a blank scan kept, a deferred recording) — processed.
        public var filesKeptNoText = 0
        public var parsing: Bool { filesTotal > 0 && filesDone < filesTotal }
        public var embedding: Bool { embedTotal > 0 && embedDone < embedTotal }
        public var idle: Bool { !parsing && !embedding }
    }

    /// Live ACTIVITY only (library objects, planned units and failures mixed — a bar, not an account). W5 (owner 2026-12-18):
    /// what each import did, item by item, is its receipt (ImportReceipt, AppState+ImportReceipt), never this aggregate.
    public func ingestProgress() async -> IngestProgress {
        guard let db = database else { return IngestProgress() }
        let rows = (try? await db.query("""
        SELECT (SELECT COUNT(*) FROM knowledge_objects),
               (SELECT COUNT(*) FROM files),
               (SELECT COUNT(*) FROM chunks WHERE admit_embedding = 1),
               (SELECT COUNT(DISTINCT chunk_id) FROM chunk_embeddings);
        """, [])) ?? []
        guard let r = rows.first else { return IngestProgress() }
        // Numerator = knowledge objects, which grows per ingested UNIT (one per
        // email message + one per file/attachment) — so the bar advances smoothly
        // through a big mailbox instead of jumping only when the whole mbox ends.
        let koDone = Int(r.int(0) ?? 0)
        let dbFileCount = Int(r.int(1) ?? 0)
        // A file whose last attempt failed produced no knowledge object; the pass is still over for
        // it, so it counts as processed — and is reported as failed, never hidden in "remaining".
        let failed = await ingestAttempts?.failedCount() ?? 0
        let keptNoText = await ingestAttempts?.keptWithoutTextCount() ?? 0
        // Denominator = the pre-counted units (files + mailbox messages). Outside
        // a bulk pass, fall back to whatever's larger so the bar reads 100% idle.
        let planned = max(ingestPlannedFileTotal, dbFileCount)
        let filesTotal = max(planned, koDone + failed + keptNoText)   // cap at 100% (attachments add extra KOs)
        return IngestProgress(
            filesDone: min(koDone + failed + keptNoText, filesTotal), filesTotal: filesTotal,
            embedDone: Int(r.int(3) ?? 0), embedTotal: Int(r.int(2) ?? 0),
            filesFailed: failed, filesKeptNoText: keptNoText
        )
    }

    /// USF-002 — the DURABLE, multi-dimensional readiness of every source version: how many are
    /// searchable, evidence-ready, analytically ready, preserved-only, deferred, or need attention.
    /// This consumes the authoritative readiness ledger (not the live `IngestProgress` counters,
    /// which describe activity, not durable readiness). Never a single overall percentage.
    public func sourceReadinessSummary() async -> SourceReadinessSummary {
        guard let db = database else { return SourceReadinessSummary(snapshots: []) }
        let repo = SourceReadinessRepository(database: db)
        let ids = ((try? await db.query("SELECT source_version_id FROM source_readiness_aggregates;", [])) ?? [])
            .compactMap { $0.uuid(0) }
        var snapshots: [SourceReadinessSnapshot] = []
        for id in ids { if let s = try? await repo.snapshot(sourceVersionID: id) { snapshots.append(s) } }
        return SourceReadinessSummary(snapshots: snapshots)
    }

    public func removeRoot(_ root: BookmarkStore.Root, strategy: RootRemovalStrategy) async {
        let url = try? bookmarks.resolve(root)
        defer { if let url { bookmarks.stopAccessing(url) } }
        switch strategy {
        case .stopWatching:
            // Knowledge survives; files become offline_root since we no
            // longer watch them.
            if let url, let files {
                try? await files.markFilesUnderRoot(url, as: .offlineRoot)
            }
        case .stopAndForget:
            if let url, let files {
                // W2-5 — a legal hold blocks forgetting held documents: nothing is removed.
                if let db = database,
                   let held = try? await LegalProductionRepository(database: db).heldCount(underRoot: url), held > 0 {
                    legalHoldBlock = "Not forgotten: \(held) document\(held == 1 ? "" : "s") from this folder \(held == 1 ? "is" : "are") under a legal hold. Release the hold first (Tools → Legal holds)."
                    KalsmritikoshLog.app.notice("Forget refused: \(held, privacy: .public) held documents under root")
                    return
                }
                // LS26 — the folder's vault copies (and their opened copies) go with its rows, unless another
                // remaining source or a case still uses them; the count-back is reported to the person.
                if let db = database {
                    do {
                        let outcome = try await Self.forgetFolder(rootURL: url, ledgerURL: db.url, database: db, files: files)
                        if let id = outcome.pendingID { pendingErasureWork[id] = outcome.files.left }
                        forgetFolderReport = outcome.summary
                    } catch {
                        KalsmritikoshLog.app.error("Forget folder failed: \(error.localizedDescription, privacy: .private)")
                        forgetFolderReport = "Not forgotten: the folder's files could not be removed from the ledger (\(error.localizedDescription)). Nothing was removed."
                    }
                } else {
                    do { try await files.deleteAllUnderRoot(url) } catch {
                        KalsmritikoshLog.app.error("Forget folder failed: \(error.localizedDescription, privacy: .private)")
                    }
                }
            }
        }
        bookmarks.remove(root)
        // FolderWatcher has no unwatch entry point in v1; the bookmark
        // removal alone prevents further re-ingest because resolution
        // fails the next time the watcher fires for that root.
    }

    /// Re-ingest any bookmarked root whose file rows are absent from the
    /// DB. Called once at the end of boot(). Each root with > 0 existing
    /// file rows is left alone — FolderWatcher handles the incremental
    /// case. Idempotent at the ingestor level (content-hash dedup).
    ///
    /// The function itself stays on MainActor (BookmarkStore lives
    /// there), but the per-file enumeration + ingest loop is handed
    /// off to a nonisolated helper so it runs on the cooperative pool.
    /// Without this the per-file `await ingest.ingest()` continuations
    /// queued back through the AppKit main run loop and stalled under
    // MARK: - Universal History program (Phase 10 wiring)

    /// Resolve a free-text subject to a canonical entity (or ambiguity/notFound) so
    /// the Dossier never sends a bare name to a global search (trust rule 3).
    public func resolveHistorySubject(_ text: String) async -> HistoryResolution? {
        guard let entities else { return nil }
        return try? await HistorySubjectResolver(entities: entities).resolve(freeText: text)
    }

    /// Stream a reconstruction for a canonical subject via the engine.
    public func reconstructHistory(subject: HistorySubject) -> AsyncStream<HistoryUpdate> {
        guard let engine = historyEngine else { return AsyncStream { $0.finish() } }
        return engine.reconstruct(subject: subject, request: HistoryRequest())
    }

    /// Persist a verified reconstruction as a versioned artifact (best-effort).
    @discardableResult
    public func persistHistory(_ result: HistoryReconstructionResult, narrative: HistoryNarrative?) async -> UUID? {
        guard let repo = historyArtifacts else { return nil }
        return try? await repo.save(result, narrative: narrative, at: Date())
    }

    /// P4-U1 — the SECOND door: persist a story built straight from a question.
    /// Lands as `unreviewed` (the Dossier's door keeps `verified`), stamped with
    /// the ledger state it was built on, and dedup'd by (anchor, request-shape,
    /// ledger stamp): the same story asked again on an unchanged ledger returns
    /// the existing artifact instead of a new row. Only a COMPLETED
    /// reconstruction reaches this door — a cancelled stream never yields a
    /// result, so it persists nothing.
    @discardableResult
    public func persistStoryFromAsk(_ result: HistoryReconstructionResult,
                                    narrative: HistoryNarrative?,
                                    anchorKey: String) async -> UUID? {
        guard let repo = historyArtifacts else { return nil }
        guard let stamp = try? await repo.currentLedgerStamp() else { return nil }
        if let existing = try? await repo.existingCurrent(
            anchorKey: anchorKey, requestShape: "story", ledgerStamp: stamp) {
            // A4 — the cached-history receipt: the same subject on an
            // unchanged ledger reuses the persisted structure.
            KalsmritikoshLog.app.info("history: cached (artifact \(existing.uuidString.prefix(8), privacy: .public) reused — same subject, same ledger)")
            return existing
        }
        let saved = try? await repo.save(result, narrative: narrative, at: Date(),
                                         reviewState: "unreviewed", anchorKey: anchorKey,
                                         requestShape: "story", ledgerStamp: stamp)
        // L3 — a rebuild on a changed ledger REPLACES the subject's previous
        // history (superseded, not deleted); the older rows stay reopenable.
        if let saved {
            _ = try? await repo.supersedePrevious(anchorKey: anchorKey, requestShape: "story",
                                                  keeping: saved, at: Date())
        }
        // P4-U2 — the placement twin re-checks the outline against the H-laws
        // AFTER persistence. Checker, never writer: its only output is
        // advisory review rows; the artifact is untouched either way.
        if let saved, let db = database {
            let findings = PlacementTwin.check(outline: result.outline)
            await PlacementTwin.record(findings: findings, artifactID: saved, database: db)
        }
        return saved
    }

    /// P4-U4 rung 3 — the STORY ANSWER, end to end: subject resolved via
    /// identifier anchors (never guessed), reconstructed by the engine,
    /// chaptered under the H-laws, rendered with gists and span citations,
    /// PERSISTED through the unreviewed door (dedup'd + stamped), gaps listed
    /// by kind. Ambiguity lists the candidates; no anchor refuses with the
    /// honest message; an engine failure returns nil so the normal pipeline
    /// carries (never a dead end).
    public func composeStoryAnswer(question: String, access: SensitiveAccessContext) async -> VerifiedAnswer? {
        // G1 (Stage 1) — FAIL-CLOSED scope gate. This path reads the ledger
        // through unscoped repositories, so it may run ONLY under the global
        // owner scope. Any narrower scope (a case/workspace) refuses here
        // rather than falling through to unscoped global reads (§5 case 5).
        // Scoped repository variants are the tracked follow-up that lifts
        // this restriction for the investigator edition.
        guard access.scope.isGlobalOwnerBypass else {
            KalsmritikoshLog.brain.info("composeStoryAnswer: refusing — story path not yet scope-enforced for a narrowed access context")
            return nil
        }
        guard let entities, let engine = historyEngine else { return nil }
        let anchors = (try? await entities.allAnchors()) ?? []
        // Unified path HISTORY-10 (owner 2026-11-22) — not tested yet. A question naming two or more
        // subjects gets one story whose chapters are merged in date order, each labelled with its subject.
        var named = MultiTopicStory.namedAnchors(in: question, anchors: anchors)
        // Unified path HISTORY-10 (owner 2026-11-22, round 2) — not tested yet. Subjects named by their NAME too (a person,
        // organisation, place…), kept only when a phrase exactly equals an entity's value or alias — never a guess.
        // Only when the question joins subjects ("and", "&", "between", "vs"), so "Acme in London" stays one story.
        let joins = [" and ", " & ", "between ", " vs ", " versus "].contains { question.lowercased().contains($0) }
        for phrase in (joins ? MultiTopicStory.namePhrases(in: question) : []) where named.count < 6 {
            do {
                let hits = try await entities.find(byValue: phrase, limit: 10)
                let opts: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
                if let e = hits.first(where: { $0.value.compare(phrase, options: opts) == .orderedSame
                                              || ($0.normalizedValue ?? "").compare(phrase, options: opts) == .orderedSame }),
                   !named.contains(where: { $0.id == e.id }) {
                    named.append(e)
                }
            } catch {
                KalsmritikoshLog.brain.error("Story subjects: name lookup failed: \(String(describing: error), privacy: .public)")
            }
        }
        if named.count >= 2, let multi = await composeMultiTopicStory(anchors: Array(named.prefix(6)), entities: entities, engine: engine) {
            return multi
        }
        guard let resolution = try? await HistorySubjectResolver(entities: entities)
            .resolveStory(question: question, anchors: anchors) else { return nil }

        switch resolution {
        case .notResolvable(let message):
            return VerifiedAnswer(body: "", citations: [], confidence: .zero,
                                  refused: true, refusalReason: message)
        case .ambiguous(let message):
            return VerifiedAnswer(body: message, citations: [], confidence: Confidence(0.5),
                                  source: .historical)
        case .resolved(let subject, let anchorKey):
            var result: HistoryReconstructionResult?
            for await update in engine.reconstruct(subject: subject.subject, request: HistoryRequest()) {
                if case .verified(let r) = update { result = r }
            }
            guard let result else { return nil }
            let narrative = HistoryNarrativeRenderer().render(outline: result.outline)
            let artifactID = await persistStoryFromAsk(result, narrative: narrative, anchorKey: anchorKey)

            var body = narrative.summary
            for (index, chapter) in narrative.chapters.enumerated() {
                body += "\n\n## \(chapter.title)\n"
                if let gist = chapter.gist { body += gist + "\n" }
                // Unified path AI-27 (owner 2026-11-22) — not tested yet. With AI on (the capability
                // registry resolves a reasoning provider), each chapter's prose is reworded by the AI
                // under the grounding gate (every number and date kept exactly, no new names); any
                // failure or gate rejection keeps the deterministic prose. Bounded to 8 chapters.
                if index < 8, let caps = capabilities,
                   let reworded = await StoryProseRephraser.rephrase(gist: chapter.gist ?? "", sentences: chapter.prose,
                                                                     capabilities: caps) {
                    body += reworded
                } else {
                    body += chapter.prose
                }
            }
            // Gaps by kind, plain-language, deterministic order.
            let gaps = result.outline.gaps
            if !gaps.isEmpty {
                let byKind = Dictionary(grouping: gaps, by: \.kind)
                    .map { (Self.plainGapKind($0.key), $0.value.count) }
                    .sorted { $0.0 < $1.0 }
                body += "\n\nOpen questions: " + byKind.map { "\($0.0) (\($0.1))" }.joined(separator: " · ")
            }
            var cached = false
            if let artifactID, let stampNow = try? await historyArtifacts?.currentLedgerStamp() {
                let hit = try? await historyArtifacts?.existingCurrent(
                    anchorKey: anchorKey, requestShape: "story", ledgerStamp: stampNow)
                cached = (hit == artifactID)
            }
            // Unified path HISTORY-09 (owner 2026-11-22) — not tested yet. What changed since this
            // subject's previous reconstruction this session, and where to look for missing chapters.
            if let previous = previousHistoryOutline(for: anchorKey) {
                let d = HistoryDiffEngine().diff(old: previous, new: result.outline)
                body += d.isEmpty ? "\n\nSince the previous history: nothing changed."
                    : "\n\nSince the previous history: \(d.newItems.count) new, \(d.retractedItems.count) no longer supported, \(d.changedItems.count) changed."
            } else if let c = await changeSincePersistedHistory(result.outline, excluding: artifactID) {
                // Unified path HISTORY-09 (owner 2026-11-22, round 2) — not tested yet. Across sessions: the saved history.
                let when = c.at.formatted(date: .abbreviated, time: .shortened)
                body += (c.new + c.retracted + c.changed) == 0 ? "\n\nSince the history saved \(when): nothing changed."
                    : "\n\nSince the history saved \(when): \(c.new) new, \(c.retracted) no longer supported, \(c.changed) changed."
            }
            rememberHistoryOutline(result.outline, for: anchorKey)
            let steps = MissingChapterEngine().actions(for: gaps, persona: .investigator).prefix(3)
            if !steps.isEmpty { body += "\n\nWhere to look next: " + steps.map(\.prompt).joined(separator: " · ") }
            // Test phase T3: say "saved" only when it was (a failed save used to read "This story was saved to your archive.").
            body += artifactID != nil ? "\n\nThis story was saved to your archive and awaits your review."
                : "\n\nThis story could not be saved to your archive this time; it is shown here only."
            if cached { body += " (History: reused — built earlier on this same ledger.)" }

            // Citations: the items' distinct source documents, deterministic order.
            var seen = Set<KnowledgeObject.ID>()
            let citations = result.outline.items
                .flatMap(\.evidence).map(\.objectID)
                .filter { seen.insert($0).inserted }
                .sorted { $0.uuidString < $1.uuidString }
                .prefix(10)
                .map { VerifiedAnswer.Citation(objectID: $0, snippet: "Story evidence") }
            return VerifiedAnswer(body: body, answerText: body, citations: Array(citations),
                                  confidence: Confidence(0.75), source: .historical)
        }
    }

    /// Unified path HISTORY-10 (owner 2026-11-22) — not tested yet. Reconstructs each named subject with
    /// the one history engine, then merges the chapters chronologically with each chapter's subject named.
    /// Each subject's own story is persisted through the same unreviewed door as a single-subject story.
    /// nil when fewer than two subjects produced a story (the single-subject path then answers).
    private func composeMultiTopicStory(anchors: [Entity], entities: EntitiesRepository,
                                        engine: HistoryReconstructionEngine) async -> VerifiedAnswer? {
        let resolver = HistorySubjectResolver(entities: entities)
        var topics: [MultiTopicStory.Topic] = []
        var results: [HistoryReconstructionResult] = []
        for anchor in anchors {
            let resolved: ResolvedHistorySubject?
            do { resolved = try await resolver.resolve(entityID: anchor.id) } catch {
                KalsmritikoshLog.brain.error("Multi-subject story: subject could not be loaded: \(String(describing: error), privacy: .public)")
                continue
            }
            guard let resolved else { continue }
            var result: HistoryReconstructionResult?
            for await update in engine.reconstruct(subject: resolved.subject, request: HistoryRequest()) {
                if case .verified(let r) = update { result = r }
            }
            guard let result, !result.outline.items.isEmpty else { continue }
            let narrative = HistoryNarrativeRenderer().render(outline: result.outline)
            if let key = anchor.normalizedValue, !key.isEmpty {
                _ = await persistStoryFromAsk(result, narrative: narrative, anchorKey: key)
            }
            topics.append(MultiTopicStory.Topic(label: SubjectResolver.displayLabel(for: anchor),
                                                outline: result.outline, narrative: narrative))
            results.append(result)
        }
        guard topics.count >= 2 else { return nil }
        var body = MultiTopicStory.render(topics)
        let gapCount = results.reduce(0) { $0 + $1.outline.gaps.count }
        if gapCount > 0 { body += "\n\nOpen questions across these subjects: \(gapCount)." }
        body += "\n\nEach subject's story was saved to your archive and awaits your review."
        var seen = Set<KnowledgeObject.ID>()
        let citations = results.flatMap { $0.outline.items }
            .flatMap(\.evidence).map(\.objectID)
            .filter { seen.insert($0).inserted }
            .sorted { $0.uuidString < $1.uuidString }
            .prefix(12)
            .map { VerifiedAnswer.Citation(objectID: $0, snippet: "Story evidence") }
        return VerifiedAnswer(body: body, answerText: body, citations: Array(citations),
                              confidence: Confidence(0.7), source: .historical)
    }

    /// "missingEndDate" → "missing end date" (RC-8 plain language, no jargon).
    nonisolated static func plainGapKind(_ kind: HistoryGapKind) -> String {
        kind.rawValue.map { $0.isUppercase ? " \($0.lowercased())" : String($0) }.joined()
    }

    /// A3 — the Ask-the-Ledger fallback: derive the plan deterministically,
    /// gather small id-bearing tool results (the loop law: history + field
    /// lookup + one span fetch), compose via the on-device AI, SWEEP every
    /// sentence against the result it cites. nil at any failure — the
    /// ladder falls through, never a dead end. The receipt carries the
    /// plan, the tools, the model + build stamps, and — when the subject's
    /// anchor lives in a topic node — "scoped to ‹node›" (A2.2).
    public func composeToolGroundedAnswer(question: String, access: SensitiveAccessContext) async -> VerifiedAnswer? {
        // G1 (Stage 1) — FAIL-CLOSED scope gate (see composeStoryAnswer). The
        // tool path reads anchors, facts, events and FTS chunks through
        // unscoped repositories; under any narrowed scope it refuses rather
        // than leak unauthorized rows into the model prompt (§5 cases 1–5).
        guard access.scope.isGlobalOwnerBypass else {
            KalsmritikoshLog.brain.info("composeToolGroundedAnswer: refusing — tool path not yet scope-enforced for a narrowed access context")
            return nil
        }
        guard let entities, let events, let genericFacts = self.genericFacts,
              let chunks, let caps = capabilities, let db = database else { return nil }
        let anchors = (try? await entities.allAnchors()) ?? []
        let plan = QuestionPlan.derive(question: question, anchors: anchors)
        guard plan.shape != QuestionShape.outOfScope.rawValue else { return nil }

        var tools = LedgerTools(
            events: { [weak events] tokens in (try? await events?.findByTitleTokens(tokens)) ?? [] },
            facts: { [weak genericFacts] field in (try? await genericFacts?.facts(field: field)) ?? [] },
            chunksForQuestion: { [weak chunks] q in
                let hits = (try? await chunks?.searchFTS(SlotFieldResolver.expandAliases(q), limit: 15)) ?? []
                return hits.map { RetrievedChunk(chunk: $0, score: 1.0, viaLayer: .metadata) }
            })
        // F06 — field results cite the document that owns their source blocks.
        if let evidenceStore { tools.blockOwners = LedgerTools.blockOwners(using: evidenceStore) }
        // The loop law: history → field lookup → ONE span fetch.
        let shape = QuestionShape(rawValue: plan.shape) ?? .unresolved
        var results: [ToolResult]
        // R1 — a timeline question with ANY time expression (a year, "between
        // 2013 and 2015", "since 2020", "before 2016", "last year") gets the
        // date-windowed slice; TemporalGrammar is the primary parser, the
        // year-only helper the fallback; otherwise the full history. Bounded to
        // timeline questions, so nothing else changes.
        if shape == .timeline, let w = TemporalGrammar.parse(question, now: Date()),
           w.from != nil || w.to != nil {
            results = await tools.timelineSlice(question: question, from: w.from, to: w.to)
        } else if shape == .timeline, let (from, to) = Self.yearWindow(in: question) {
            results = await tools.timelineSlice(question: question, from: from, to: to)
        } else {
            results = await tools.historyOf(question: question)
        }
        if let field = plan.field { results += await tools.lookupField(field) }
        results += await tools.fetchSpans(question: question, shape: shape)
        // U-7 — the reference-shelf lane: a no-op until a shelf reader is
        // injected (tools.shelf == nil), so archive answers are unchanged
        // today; the call sits in the loop for when the shelf lands.
        if plan.needsGeneralKnowledge {
            results += await tools.shelfLookup(question)
        }
        guard let grounded = await ToolGroundedComposer.compose(
            question: question, plan: plan, results: results, capabilities: caps,
            allowUnverified: UnverifiedAnswerPolicy.showBadged) else { return nil }

        // U-1 — the sweep confirmed nothing but the policy says show-badged:
        // ship the reading marked Unverified, zero citations, low confidence.
        // Never enters the sealed envelope (policy defaults off).
        if !grounded.verified {
            let text = grounded.sentences.map(\.text).joined(separator: " ")
            let body = text + "\n\n(" + grounded.receiptLines.joined(separator: " · ") + ")"
            KalsmritikoshLog.brain.info("ledger.compose: shipped UNVERIFIED reading (\(grounded.sentences.count) sentence(s))")
            return VerifiedAnswer(body: body, answerText: text, citations: [],
                                  confidence: Confidence(0.2), answerState: .unverified)
        }

        var receipt = grounded.receiptLines
        // A2.2 — the scoping receipt: the anchor's topic node, when one holds it.
        if let anchorCanon = plan.subjectMention,
           let anchor = anchors.first(where: { SubjectResolver.canon($0) == anchorCanon }),
           let node = (try? await db.query("""
           SELECT cs.title FROM entity_communities ec
           JOIN community_summaries cs ON cs.community_id = ec.community_id AND cs.level = 1
           WHERE ec.entity_id = ? AND ec.level = 1 LIMIT 1;
           """, [.uuid(anchor.id)]).first?.string(0)) {
            receipt.append("Scoped to: \(node)")
        }
        let body = grounded.sentences.map(\.text).joined(separator: " ")
            + "\n\n(" + receipt.joined(separator: " · ") + ")"
        // G1/Stage-2.1 — the citation snippet is the ACTUAL cited tool-result
        // text (the passage/field the sweep verified), never a generic
        // "Ledger result" label. Map each cited object id back to the result
        // that carried it.
        var snippetByObjectID: [UUID: String] = [:]
        for r in results {
            for oid in r.objectIDs where snippetByObjectID[oid] == nil {
                snippetByObjectID[oid] = r.text
            }
        }
        let citations = grounded.citedObjectIDs.prefix(8).map {
            VerifiedAnswer.Citation(objectID: $0, snippet: snippetByObjectID[$0] ?? "Cited ledger passage")
        }
        KalsmritikoshLog.brain.info("ledger.compose: shipped \(grounded.sentences.count) swept sentence(s)")
        return VerifiedAnswer(body: body,
                              answerText: grounded.sentences.map(\.text).joined(separator: " "),
                              citations: Array(citations), confidence: Confidence(0.6))
    }

    /// P4-U2 (B-4) — budgeted, advisory LEADS for a story's open gaps: each
    /// gap's expected-evidence targets run as archive searches; candidate
    /// documents surface for review. A lead never closes a gap and never
    /// touches the outline; a gap with no hits stays honestly open.
    public func storyGapLeads(for gaps: [HistoryGap]) async -> [GapLead] {
        guard let chunks else { return [] }
        let result = await GapLeadFinder().findLeads(for: gaps) { [weak chunks] query in
            let hits = (try? await chunks?.searchFTS(query, limit: 10)) ?? []
            return hits.map(\.objectID)
        }
        if result.gapsDeferred > 0 {
            KalsmritikoshLog.app.info("story gap leads: \(result.gapsTried) gap(s) tried, \(result.gapsDeferred) deferred to the next pass")
        }
        return result.leads
    }

    /// PI.3 — resume runs left mid-flight by a crash/quit/power-loss. Re-drives
    /// ONLY each interrupted run's not-done files (content-hash idempotent, so a
    /// file that actually finished is a cheap no-op), then finalizes the run.
    /// Complements the per-file `.started` resume (`resumeIncompleteIngests`):
    /// that catches files interrupted mid-commit; this catches files a bulk pass
    /// planned but never reached. Best-effort; the caller gates it out of
    /// eval/smoke boots. The bulk of the work runs during `await ingest.ingest`,
    /// which releases MainActor, so the UI is not blocked.
    public func resumeInterruptedRuns(startedBefore launchMillis: Double? = nil) async {
        guard PaidUse.refusal("read your folders", importing: true) == nil else { return }   // N4 — silent in the background
        guard let runs = ingestRuns, let ingest else { return }
        // A run started by this launch (still reading) is not interrupted: resuming it would ingest its files twice.
        let resumable = (try? await runs.resumableRuns(startedBefore: launchMillis ?? Self.nowMillis())) ?? []
        let receipts = database.map { IntakeReceiptRepository(database: $0) }
        guard !resumable.isEmpty else { return }
        // Hold security scope for every root so the pending file URLs open.
        var scoped: [URL] = []
        for root in bookmarks.roots {
            if let url = try? bookmarks.resolve(root) { scoped.append(url) }
        }
        defer { for url in scoped { bookmarks.stopAccessing(url) } }
        for run in resumable {
            let pending = (try? await runs.pendingFiles(run: run.id)) ?? []
            guard !pending.isEmpty else {
                try? await runs.finish(run: run.id, status: .completed, atMillis: Self.nowMillis())
                continue
            }
            KalsmritikoshLog.app.info("PI.3: resuming run \(run.id.uuidString, privacy: .public) — \(pending.count, privacy: .public) file(s) remaining")
            for path in pending {
                guard await ingestControl.checkpoint() else { break }   // honor a fresh Stop/Pause
                let fileURL = URL(fileURLWithPath: path)
                do {
                    let result = try await ingest.ingest(fileAt: fileURL)
                    try? await runs.setFileState(run: run.id, path: path, state: .done, atMillis: Self.nowMillis())
                    // IN-12 — the resumed file's outcome completes the batch receipt (its channel is kept).
                    await receipts?.recordResumed(run: run.id, path: path, sourceVersionID: result.sourceVersionID, intakeOutcome: result.intakeOutcome)
                } catch {
                    KalsmritikoshLog.ingestion.error("PI.3: resumed file failed: \(String(describing: error), privacy: .private)")
                    try? await runs.setFileState(run: run.id, path: path, state: .failed,
                                                 error: String(describing: error).prefix(200).description, atMillis: Self.nowMillis())
                    await receipts?.recordResumeFailed(run: run.id, path: path)
                }
            }
            try? await runs.finish(run: run.id, status: .completed, atMillis: Self.nowMillis())
        }
    }

    /// App Nap when the window lost focus.
    public func autoReingestEmptyRoots() async {
        // N4 — silent in the background. In the sample archive only the sample's own bundled folder is read
        // (SampleReading); the person's folders stay refused there.
        let sampleActive = SampleArchiveMode.isActive
        let paidRefused = PaidUse.refusal("read your folders", importing: true) != nil
        guard sampleActive || !paidRefused else { return }
        let demo = sampleActive ? DemoArchive.url() : nil
        guard let ingest, let files else { return }
        // Fresh pass — clear any prior Stop/Pause and mark running for the
        // live Pause/Resume/Stop controls.
        await ingestControl.reset()
        await ingest.setDrainPaused(false)
        ingestRunState = .running
        defer { ingestRunState = .idle }
        // Snapshot the URLs that need a fresh pass while we're still on
        // MainActor (bookmarks resolution requires it). Each URL keeps
        // its security-scoped access live until the detached worker
        // releases it below.
        var rootsToIngest: [(displayName: String, url: URL)] = []
        var sampleRoots: [URL] = []   // the sample folder as its bookmark resolves (the address its files were stored under)
        for root in bookmarks.roots {
            guard let url = try? bookmarks.resolve(root) else { continue }
            guard SampleReading.mayAutoRead(url, sampleActive: sampleActive, demo: demo, paidRefusal: paidRefused) else {
                bookmarks.stopAccessing(url)
                continue
            }
            if sampleActive { sampleRoots.append(url) }
            let existing = (try? await files.countUnderRoot(url)) ?? 0
            // The sample is re-read until all its bundled files are in (a read stopped part-way left it half-filled).
            if existing > 0, !sampleActive || existing >= SampleReading.bundledFileCount(at: url) {
                bookmarks.stopAccessing(url)
                continue
            }
            KalsmritikoshLog.app.info("Auto-reingest: root \(root.displayName, privacy: .public) has 0 files in DB — kicking off bulk ingest")
            rootsToIngest.append((root.displayName, url))
        }

        // Pre-count the whole corpus so the progress bar's denominator is honest
        // (fixes the "100% while only 12% done" bar). Cleared when the pass ends.
        // Count OFF the MainActor — reading + byte-scanning a 91 MB mailbox to size
        // the bar must NOT run on the main thread (it froze the live panel at the
        // very start of a re-ingest, so the status looked dead). Detached + utility.
        // GUI walk D3 — a folder listed twice, or inside another listed folder, is read once.
        let keepRoots = BookmarkStore.distinctFolderIndices(rootsToIngest.map(\.url))
        for (i, entry) in rootsToIngest.enumerated() where !keepRoots.contains(i) { bookmarks.stopAccessing(entry.url) }
        rootsToIngest = keepRoots.map { rootsToIngest[$0] }
        let scanURLs = rootsToIngest.map(\.url)
        let scanProc = beginProcess("Scanning your files…")
        // Speed PERF-26 (owner 2026-11-23) — not tested yet: one walk for the count and the file list.
        let walked = await Task.detached(priority: .utility) { [weak self] in
            self?.collectRegularFiles(in: scanURLs) ?? (files: [], planned: 0)
        }.value
        setIngestPlannedTotal(walked.planned)
        finishProcess(scanProc)

        // Hold an activity assertion for the whole pass so macOS App Nap doesn't
        // suspend the background ingest when the window loses focus — the real
        // cause of the multi-minute stalls (a full bulk re-ingest froze at ~12%
        // for 73 minutes when unfocused). .userInitiated keeps the app at full
        // scheduling priority + blocks sudden termination until the pass ends.
        let napGuard = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .automaticTerminationDisabled],
            reason: "Ingesting documents"
        )
        defer { ProcessInfo.processInfo.endActivity(napGuard) }

        // Hand each root to the nonisolated enumerator so the
        // per-file loop runs without MainActor scheduling pressure.
        // Speed PERF-26 (owner 2026-11-23) — not tested yet: work stealing over the files of every root.
        await ingestFilesStealing(walked.files, ingest: ingest, label: "Auto-reingest")
        for (_, url) in rootsToIngest { bookmarks.stopAccessing(url) }
        setIngestPlannedTotal(0)
        KalsmritikoshLog.app.info("Auto-reingest pass complete")
        // The sample's documents in a workspace a new case can take them from (SampleReading.seedWorkspace) — right after
        // reading, before the slower topic build, so a case made meanwhile finds them; not after a stopped read.
        if sampleActive, let workspaces, !(await ingestControl.isStopped) {
            for url in sampleRoots + (demo.map { [$0] } ?? []) {
                do {
                    if try await SampleReading.seedWorkspace(files: files, workspaces: workspaces, demo: url) != nil {
                        KalsmritikoshLog.app.info("Sample: its documents are in the workspace \(SampleReading.sampleWorkspaceTitle, privacy: .public)")
                        break
                    }
                } catch {
                    KalsmritikoshLog.app.error("Sample: the sample workspace could not be made: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
        // Whole corpus is in — build the topic layer now on the FULL ledger
        // (dedup + AI subject resolution + minimization + prose), so the archive
        // is answer-ready without a manual button. No-op if the run was stopped.
        if !(await ingestControl.isStopped) { await autoBuildTopicsAfterIngest() }
        if !(await ingestControl.isStopped) { await runPostIngestChecksSinceLast() }   // W3-4 / N-11
    }

    @discardableResult
    public func ingestAllRoots(arrivals: IntakeArrivalHint = .folderReread) async -> Int {
        guard let ingest else { return 0 }
        guard PurchaseCenter.shared.allowPaidAction("read your folders", importing: true) else { return 0 }   // §11 — a paid action
        // Unified path AI-36 (owner 2026-11-22, round 2) — not tested yet. Once per import: AI for this import or not
        // (the folders the run reads; the estimate counts them).
        if ImportAIPermission.scope == nil {
            var roots: [URL] = []
            for root in bookmarks.roots { if let url = try? bookmarks.resolve(root) { roots.append(url) } }
            let grant = await ImportAIConsent.decide(for: roots)
            for url in roots { bookmarks.stopAccessing(url) }
            return await ImportAIPermission.$scope.withValue(grant) { await ingestAllRoots(arrivals: arrivals) }
        }
        // Fresh pass — clear any prior Stop/Pause and mark running for the
        // live Pause/Resume/Stop controls.
        await ingestControl.reset()
        await ingest.setDrainPaused(false)
        ingestRunState = .running
        defer { ingestRunState = .idle }
        // Snapshot URLs on MainActor (BookmarkStore is MainActor-isolated).
        var resolved: [URL] = []
        for root in bookmarks.roots {
            guard let url = try? bookmarks.resolve(root) else { continue }
            resolved.append(url)
        }
        // GUI walk D3 — each folder is read (and counted in the plan) once: a twin row or a folder inside another
        // registered folder used to double the planned count, so the receipt said "not reached" for files never missed.
        let keep = BookmarkStore.distinctFolderIndices(resolved)
        for (i, url) in resolved.enumerated() where !keep.contains(i) { bookmarks.stopAccessing(url) }
        let urls = keep.map { resolved[$0] }
        let bookmarksRef = bookmarks
        // Honest progress denominator across the whole corpus. Count OFF the
        // MainActor — scanning a 91 MB mailbox on the main thread froze the live
        // panel at the start of a wipe+re-ingest, so the status showed nothing.
        let scanURLs = urls
        let scanProc = beginProcess("Scanning your files…")
        // Speed PERF-26 (owner 2026-11-23) — not tested yet: ONE walk gives the denominator AND the file list the
        // single-batch path reads (was: a counting walk, then a second walk per folder while reading).
        let walked = await Task.detached(priority: .utility) { [weak self] in
            self?.collectRegularFiles(in: scanURLs) ?? (files: [], planned: 0)
        }.value
        let plannedTotal = walked.planned
        setIngestPlannedTotal(plannedTotal)
        finishProcess(scanProc)
        // Keep macOS App Nap from suspending the ingest when unfocused.
        let napGuard = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .automaticTerminationDisabled],
            reason: "Ingesting documents"
        )
        defer { ProcessInfo.processInfo.endActivity(napGuard) }
        // Counter must be Sendable + actor-safe; a tiny actor is enough.
        let counter = IngestCounter()
        // ING-002 — collect per-file failures/timeouts across the parallel group so
        // the run reports which files didn't make it, not just how many did.
        let failures = IngestFailureLog()
        // PI.3 — open a durable run so an interrupted bulk pass (crash/quit) is
        // recoverable from its remaining files. Best-effort: a nil runID just
        // means no run row (ingest proceeds unchanged).
        let runsRepo = self.ingestRuns
        let runID = try? await runsRepo?.startRun(totalFiles: plannedTotal, atMillis: Self.nowMillis())
        // Smart-map IN-12 — the run is the batch receipt: each selected file records what happened to it and its channel.
        let receiptsRepo = database.map { IntakeReceiptRepository(database: $0) }
        if let runID, let receiptsRepo { await receiptsRepo.setChannel(run: runID, channel: arrivals.channel) }
        // PERF-14…17 (owner 2026-11-22) — an import the planner splits into more than one memory-sized batch runs on
        // shard workers (each its own ledger, merged into this one afterwards); one batch keeps the path below.
        if let shardPlan = await shardImportPlan(for: urls) {
            await runShardImport(plan: shardPlan, ingest: ingest, counter: counter, failures: failures, run: runID,
                                 runs: runsRepo, receipts: receiptsRepo, arrivals: arrivals)
            for url in urls { bookmarksRef.stopAccessing(url) }
        } else {
        // Speed PERF-26 (owner 2026-11-23) — not tested yet: work stealing over the FILES of every folder (not one
        // worker per folder walking its files one at a time).
        await ingestFilesStealing(walked.files, ingest: ingest, label: "Bulk ingest", counter: counter, failures: failures,
                                  run: runID, runs: runsRepo, receipts: receiptsRepo, arrivals: arrivals)
        for url in urls { bookmarksRef.stopAccessing(url) }
        }
        // Finalize the run: a user Stop leaves it resumable (paused); a clean
        // sweep completes it. A crash leaves it `running` → recovered at boot.
        if let runID {
            let stopped = await ingestControl.isStopped
            try? await runsRepo?.finish(run: runID, status: stopped ? .paused : .completed, atMillis: Self.nowMillis())
            // IN-06 / IN-05 — what this batch received: text digests (content equivalence) and trusted-source policies.
            await afterIntakeBatch(run: runID)
        }
        setIngestPlannedTotal(0)
        let succeeded = await counter.value
        let summary = IngestBatchSummary(succeeded: succeeded, failures: await failures.all())
        lastIngestSummary = summary
        if !summary.failures.isEmpty {
            KalsmritikoshLog.ingestion.notice("Bulk ingest: \(summary.headline, privacy: .public)")
        }
        // Whole corpus is in — build the topic layer now on the FULL ledger
        // (dedup + AI subject resolution + minimization + prose), so the archive
        // is answer-ready without a manual button. Skipped if the user stopped the
        // run (a later resume will rebuild). ingestRunState is still `.running`
        // here (the function's defer resets it), so the idle pass stays deferred
        // through the build and won't race it.
        if !(await ingestControl.isStopped) { await autoBuildTopicsAfterIngest() }
        if !(await ingestControl.isStopped) { await runPostIngestChecksSinceLast() }   // W3-4 / N-11
        return succeeded
    }

    /// Per-root walker. `nonisolated` so the loop runs on whatever
    /// executor the caller picks (autoReingest uses a TaskGroup child
    /// from MainActor, which inherits a nonisolated context). Without
    /// this opt-out, the `while let next = enumerator?.nextObject()`
    /// loop pinned to MainActor and stalled under App Nap.
    nonisolated func enumerateAndIngest(
        url: URL,
        ingest: IngestCoordinator,
        label: String,
        counter: IngestCounter? = nil,
        failures: IngestFailureLog? = nil,
        run: UUID? = nil,
        runs: IngestRunRepository? = nil,
        receipts: IntakeReceiptRepository? = nil,
        arrivals: IntakeArrivalHint = .folderReread
    ) async {
        let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )
        while let next = enumerator?.nextObject() as? URL {
            // Live Pause/Stop checkpoint — between files, so a Stop never
            // interrupts a document mid-commit and a Pause idles cleanly.
            guard await ingestControl.checkpoint() else {
                KalsmritikoshLog.ingestion.info("\(label, privacy: .public): stopped by user")
                break
            }
            let isRegular = (try? next.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
            guard isRegular else { continue }
            await ingestOneFile(next, ingest: ingest, label: label, counter: counter, failures: failures,
                                run: run, runs: runs, receipts: receipts, arrivals: arrivals)
        }
    }

    /// Speed PERF-26 (owner 2026-11-23) — not tested yet. One file of a folder pass (the body the walker ran per file).
    nonisolated func ingestOneFile(
        _ fileURL: URL,
        ingest: IngestCoordinator,
        label: String,
        counter: IngestCounter?,
        failures: IngestFailureLog?,
        run: UUID?,
        runs: IngestRunRepository?,
        receipts: IntakeReceiptRepository?,
        arrivals: IntakeArrivalHint
    ) async {
        do {
            // PI.3 — durable run state: mark this file in-flight before work so a
            // crash/quit leaves it as a resumable `running`/`pending` slot. All
            // run bookkeeping is best-effort (`try?`) — it must never alter the
            // ingest control flow or fail a file.
            if let run { try? await runs?.setFileState(run: run, path: fileURL.path, state: .running, atMillis: Self.nowMillis()) }
            await self.withIngestActivity(file: fileURL.lastPathComponent) {
                do {
                    // Per-file wall-clock timeout so ONE hung file can't freeze
                    // the whole corpus ingest (a .3gp video attachment blocked the
                    // re-ingest at 0% CPU). CONTAINERS (mbox/pst/nsf/zip) legitimately
                    // process HUNDREDS of nested messages + attachments in one
                    // ingest() call — a 91 MB Sent.mbox with 526 messages takes many
                    // minutes — so they get a large budget (1h); regular files get
                    // 180s (generous for a big PDF's OCR). A true hang still exceeds
                    // these and the loop moves on.
                    let ext = fileURL.pathExtension.lowercased()
                    let isContainer = ["mbox", "pst", "ost", "olm", "nsf", "zip", "mbx", "rar", "7z"].contains(ext)
                    // P2 (2026-12-06): a recording's budget grows with its length (an hour-long interview is not cut off).
                    let budget: Double = isContainer ? 3600 : await PiecedTranscriber.ingestBudget(for: fileURL, fallback: 180)
                    let result = try await Self.withFileTimeout(budget) { try await ingest.ingest(fileAt: fileURL) }
                    if let counter { await counter.increment() }
                    if let run { try? await runs?.setFileState(run: run, path: fileURL.path, state: .done, atMillis: Self.nowMillis()) }
                    // IN-12 — after the run's own row (it replaces the row): received / already held / duplicate, and the version.
                    if let run, let receipts {
                        await receipts.recordReceived(run: run, path: fileURL.path, channel: arrivals.channel(for: fileURL),
                                                      sourceVersionID: result.sourceVersionID, intakeOutcome: result.intakeOutcome)
                    }
                } catch is IngestTimeout {
                    KalsmritikoshLog.ingestion.error("\(label, privacy: .public): TIMEOUT after 180s on \(fileURL.lastPathComponent, privacy: .private) — skipped so the ingest can continue")
                    await failures?.record(IngestFailure(
                        fileName: fileURL.lastPathComponent, stage: .timeout,
                        reason: "exceeded the per-file time budget"))
                    if let run { try? await runs?.setFileState(run: run, path: fileURL.path, state: .failed, error: "timeout", atMillis: Self.nowMillis()) }
                    if let run, let receipts { await receipts.recordFailed(run: run, path: fileURL.path, channel: arrivals.channel(for: fileURL), timedOut: true) }
                } catch {
                    KalsmritikoshLog.ingestion.error("\(label, privacy: .public) failed for \(fileURL.lastPathComponent, privacy: .private): \(String(describing: error), privacy: .private)")
                    await failures?.record(IngestFailure(
                        fileName: fileURL.lastPathComponent, stage: .failed,
                        reason: String(describing: error).prefix(200).description))
                    if let run { try? await runs?.setFileState(run: run, path: fileURL.path, state: .failed, error: String(describing: error).prefix(200).description, atMillis: Self.nowMillis()) }
                    if let run, let receipts { await receipts.recordFailed(run: run, path: fileURL.path, channel: arrivals.channel(for: fileURL), timedOut: false) }
                }
            }
        }
    }

    /// Speed PERF-26 (owner 2026-11-23) — not tested yet. ONE walk of every folder: the files to read (in walk order)
    /// and the progress denominator (as `countRegularFiles` counts it: media skipped, a mailbox counted by its
    /// messages). Before, the folders were walked once to count and again to read.
    nonisolated func collectRegularFiles(in urls: [URL]) -> (files: [URL], planned: Int) {
        let mboxSep: [UInt8] = [0x0A, 0x46, 0x72, 0x6F, 0x6D, 0x20]
        var files: [URL] = []
        var n = 0
        for url in urls {
            let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey],
                                                   options: [.skipsHiddenFiles, .skipsPackageDescendants])
            while let next = e?.nextObject() as? URL {
                guard (try? next.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                files.append(next)
                let ext = next.pathExtension.lowercased()
                if Self.mediaExtensions.contains(ext) { continue }
                if ext == "mbox" || ext == "mbx" {
                    if let data = try? Data(contentsOf: next, options: .mappedIfSafe) {
                        n += max(1, Self.countPattern(mboxSep, in: data) + 1)
                    } else { n += 1 }
                } else {
                    n += 1
                }
            }
        }
        return (files, n)
    }

    /// Speed PERF-26 (owner 2026-11-23) — not tested yet. Work stealing over FILES, not folders: every file of every
    /// folder goes into one range that `workers` workers share (an idle worker splits the largest remaining run), so a
    /// folder with one huge mailbox and a folder of a thousand notes finish together and a single folder is no longer
    /// read one file at a time. The worker count follows the import memory budget (IngestWorkerPool); Pause/Stop are
    /// checked before each file.
    nonisolated func ingestFilesStealing(
        _ files: [URL], ingest: IngestCoordinator, label: String, counter: IngestCounter? = nil,
        failures: IngestFailureLog? = nil, run: UUID? = nil, runs: IngestRunRepository? = nil,
        receipts: IntakeReceiptRepository? = nil, arrivals: IntakeArrivalHint = .folderReread
    ) async {
        guard !files.isEmpty else { return }
        // Speed PERF-38 torrent (owner 2026-11-23) — not tested yet: files dealt over their disks, each read in its disk's lane.
        let files = VolumeReadLanes.interleaved(files)
        let governor = await MainActor.run { self.memoryPressure }
        let pool = IngestWorkerPool(pressure: { await governor?.latestReportedLevel() })
        let workers = max(1, min(8, await pool.workerCount()))
        let stopped = OSAllocatedUnfairLock(initialState: false)
        // Speed PERF-36 torrent (owner 2026-11-23) — not tested yet: the open case's / current question's files first.
        await WorkStealingQueue.forEach(count: files.count, workers: workers,
                                        priority: { PriorityPieces.isPriority(file: files[$0]) }) { [weak self] i in
            guard let self, !stopped.withLock({ $0 }) else { return }
            guard await self.ingestControl.checkpoint() else {
                if stopped.withLock({ let was = $0; $0 = true; return !was }) {
                    KalsmritikoshLog.ingestion.info("\(label, privacy: .public): stopped by user")
                }
                return
            }
            await VolumeReadLanes.withRead(files[i]) {
                await self.ingestOneFile(files[i], ingest: ingest, label: label, counter: counter, failures: failures,
                                         run: run, runs: runs, receipts: receipts, arrivals: arrivals)
            }
        }
    }

    /// Run `op` with a wall-clock timeout; throws `IngestTimeout` if it exceeds
    /// `seconds`. If `op` ignores cancellation (a blocking Speech/AV call), its
    /// task keeps running detached — but the caller is unblocked, so one hung
    /// file can't stall the whole ingest.
    struct IngestTimeout: Error {}

    /// Wall-clock milliseconds for the durable ingest-run ledger (the repository
    /// is deterministic and takes caller-supplied timestamps).
    nonisolated static func nowMillis() -> Double { Date().timeIntervalSince1970 * 1000 }

    /// U-7 — parse an explicit 4-digit year (1900–2099) from a question and
    /// return its [Jan 1, Dec 31] UTC window for timelineSlice. nil when no
    /// year is named, so a plain "timeline of X" keeps the full chain.
    nonisolated static func yearWindow(in question: String) -> (from: Date, to: Date)? {
        guard let m = question.range(of: #"\b(19|20)\d{2}\b"#, options: .regularExpression),
              let year = Int(question[m]) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        guard let from = cal.date(from: DateComponents(year: year, month: 1, day: 1)),
              let to = cal.date(from: DateComponents(year: year, month: 12, day: 31)) else { return nil }
        return (from, to)
    }

    nonisolated static func withFileTimeout<T: Sendable>(
        _ seconds: Double, _ op: @Sendable @escaping () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await op() }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                throw IngestTimeout()
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else { throw IngestTimeout() }
            return result
        }
    }

    /// Deterministically release every resource the boot() flow opened.
    /// The eval harness (Gate1Baseline) MUST call this before its
    /// `defer` removes the temp directory; otherwise the SQLite handle
    /// stays open against an unlinked file and macOS raises
    /// `vnode unlinked while in use` / `invalidated open fd: N` per
    /// open descriptor. Idempotent: safe to call more than once.
    public func shutdown() async {
        // Fix (AI-50 hard eval, 2026-11-24): every background loop started at boot is stopped BEFORE the ledger closes.
        // They used to outlive shutdown() (each loop holds its service strongly), waking on their timers against the
        // closed ledger ("database not open" from the community detector, co-occurrence builder, ANN maintenance, the
        // upgrade and embedding drains, idle maintenance). Each stop only cancels — nothing here waits for a job to end.
        isShutDown = true
        if let database { CertifiedCopy.ledger.clear(ifSame: database) }
        watcherTask?.cancel()
        watcherTask = nil
        idleResumeWatcher?.cancel()
        idleResumeWatcher = nil
        claimProjectionBackfillTask?.cancel()
        claimProjectionBackfillTask = nil
        await investigationAnswers?.cancelBackgroundWork()
        AnswerCheckCenter.shared.forget(caseID: nil, app: self)
        let stops = backgroundStops
        backgroundStops = []
        for stop in stops { await stop() }
        await backgroundScheduler?.cancelAll()
        // Cancel synth-q queue worker before closing the DB so it
        // doesn't try to insert into a closed handle.
        await syntheticQuestionQueue?.shutdown()
        await database?.close()
        phase = .starting
    }

    /// Fix (AI-50 hard eval, 2026-11-24) — the stops of the background loops boot started, run by `shutdown()`.
    @ObservationIgnored private var backgroundStops: [@Sendable () async -> Void] = []
    /// True once `shutdown()` began: loops not owned by a service (the team-swarm pass) end at their next tick.
    @ObservationIgnored public private(set) var isShutDown = false
    /// How many background stops are registered (tests: boot registers them, shutdown runs and clears them).
    public var registeredBackgroundStops: Int { backgroundStops.count }

    func onShutdown(_ stop: @escaping @Sendable () async -> Void) { backgroundStops.append(stop) }

    /// ALCOA ALC-21 — the ledger is opened again in this process (after a key rotation closed it).
    func prepareReopen() { isShutDown = false }
}

#if DEBUG
/// Deep dive 2026-11-14 batch 1 — tests only: a failure injected right after the ledger opened (a task-local value, so
/// no other test's boot sees it).
nonisolated enum AppStateBootTestHook {
    @TaskLocal static var failAfterOpen: (@Sendable (Database) async throws -> Void)?
}
#endif
