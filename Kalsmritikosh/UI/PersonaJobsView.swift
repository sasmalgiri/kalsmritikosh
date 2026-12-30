//
//  PersonaJobsView.swift
//  Kalsmritikosh
//
//  The cross-persona production UI surface (owner Decision 1). Closes the "job registered but no screen" gap:
//  it DISCOVERS the shipped personas from the ONE production PersonaJobCatalog, ENUMERATES each persona's real
//  jobs, and LAUNCHES a selected job into the real implementation via the ONE live PersonaJobService — the same
//  path the acceptance suites drive. One shared surface for every persona; no per-persona bespoke screen.
//
//  Flow: pick a persona → start a matter (the persona's intake job creates a real case in a chosen workspace)
//  → run any of the persona's jobs against that matter. Every launch reaches a real shared service and reports
//  its real outcome; nothing here is a placeholder.
//

import SwiftUI
import os

// MARK: - Model (testable, @Observable)

@MainActor
@Observable
public final class PersonaJobsModel {
    private let service: PersonaJobService
    private let catalog: PersonaJobCatalog
    private let workspaces: WorkspaceRepository

    public private(set) var personas: [PersonaApplicationDefinition] = []
    public var selectedPersona: ApplicationDefinitionID?
    public private(set) var jobs: [PersonaJob] = []
    public private(set) var workspaceList: [Workspace] = []
    public var selectedWorkspace: Workspace.ID?
    public var matterTitle: String = ""
    /// Ease fixes B — the question the new case is to answer (optional; recorded as the case's purpose).
    public var matterQuestion: String?
    /// CS2 — the professional context the next new matter is opened with (confirmed in the New case sheet).
    public var matterContext: CaseContextProposal?
    public private(set) var activeCaseID: UUID?
    public private(set) var activeMatterTitle: String?
    public private(set) var lastOutcome: String?
    public private(set) var lastError: String?
    public private(set) var busy = false
    /// Package B (P1-E) — the job running now (its progress line and Cancel), what the last AI read cost,
    /// and after a failed AI read its named cause with the one fix.
    public private(set) var runningJob: PersonaJob?
    public private(set) var costNote: String?
    public private(set) var recovery: CaseReadRecovery?
    private var runTask: Task<Void, Never>?
    private var cancelled = false

    /// Start a job so it can be cancelled (the card's Run button).
    public func start(_ job: PersonaJob, actor: String, at date: Date) {
        guard !busy else { return }
        runTask = Task { [weak self] in await self?.run(job, actor: actor, at: date) }
    }

    /// Stop waiting for the running job. The AI service settles on its own: only what was used is charged.
    public func cancelRun() {
        guard runTask != nil else { return }
        cancelled = true
        runTask?.cancel()
        lastOutcome = CaseReadCostLines.cancelled; lastError = nil; recovery = nil
    }

    /// The last Ask job started (the recovery's "Try again" runs it again with the same question).
    public private(set) var lastAskJob: PersonaJob?
    public func clearRecovery() { recovery = nil }

    /// After an Ask job: the cost reported by the relay, or the cause and fix of a failed AI read.
    func noteAIOutcome(since started: Date) {
        let meter = AICreditMeter.shared, status = OnlineStatus.shared
        if let at = meter.lastChargedAt, at >= started, let c = meter.lastCharged {
            costNote = CaseReadCostLines.charged(c, balance: meter.balance)
        }
        if let at = status.lastFailureAt, at >= started {
            recovery = CaseReadRecovery.make(kind: status.lastFailureKind, reason: status.lastFailure ?? "", offers: status.lastFailureOffers)
        }
    }
    /// JOB-JOURNEY — job ids already run against the active matter. UI journey
    /// state (drives the phase progress + per-card checkmarks), persisted per
    /// case in UserDefaults; the durable truth of what actually happened stays
    /// in the ledger (case events / work products).
    public private(set) var ranJobs: Set<String> = []

    private func ranKey(_ caseID: UUID) -> String { "kalsmritikosh.jobs.ran.\(caseID.uuidString)" }
    private func loadRanJobs() {
        guard let caseID = activeCaseID else { ranJobs = []; return }
        ranJobs = Set(UserDefaults.standard.stringArray(forKey: ranKey(caseID)) ?? [])
    }
    private func markRan(_ jobID: String, in caseID: UUID) {
        var ran = Set(UserDefaults.standard.stringArray(forKey: ranKey(caseID)) ?? [])
        ran.insert(jobID)
        UserDefaults.standard.set(Array(ran).sorted(), forKey: ranKey(caseID))
        if caseID == activeCaseID { ranJobs = ran }
    }

    /// A1 — each job's current saved result in the active matter (state, size), from the ledger.
    public private(set) var results: [String: JobResultRecord] = [:]
    /// A1 — the question typed for each Ask job.
    public var questions: [String: String] = [:]
    public let resultsRepository: JobResultRepository?
    /// I1 — the explicit, auditable inclusion path (nil: the app has no intake wired; the scope strip hides).
    private let intake: InvestigationWorkspaceIntake?
    /// I2 — the case file (its next steps are the one guide) and custody (its manifest feeds the snapshot).
    private let caseFiles: CaseFileService?
    private let custody: InvestigationCustodyService?

    public init(service: PersonaJobService, catalog: PersonaJobCatalog, workspaces: WorkspaceRepository,
                cases: InvestigationCaseRepository? = nil, results: JobResultRepository? = nil,
                intake: InvestigationWorkspaceIntake? = nil,
                caseFiles: CaseFileService? = nil, custody: InvestigationCustodyService? = nil,
                personaWork: PersonaWorkStore? = nil, procedures: CaseProcedureService? = nil) {
        self.service = service; self.catalog = catalog; self.workspaces = workspaces; self.cases = cases
        self.resultsRepository = results
        self.intake = intake
        self.caseFiles = caseFiles; self.custody = custody
        self.personaWork = personaWork; self.procedures = procedures
    }

    /// CS5b — the persona slices' saved work (a job whose product is a slice record reads it) and the case's procedure
    /// (the investigator's enquiry opened from a contradiction).
    private let personaWork: PersonaWorkStore?
    private let procedures: CaseProcedureService?
    /// CS5b — the newest saved slice work in the open matter, by job id.
    public private(set) var sliceWork: [String: PersonaWorkSnapshot] = [:]

    /// CS5b — read the open matter's slice work (and the investigator's enquiry from a contradiction).
    public func reloadSliceWork() async {
        guard let caseID = activeCaseID else { sliceWork = [:]; return }
        var out: [String: PersonaWorkSnapshot] = [:]
        if let personaWork {
            do { out = try await personaWork.snapshots(caseID: caseID) } catch {
                KalsmritikoshLog.ui.error("Slice work not read: \(error.localizedDescription, privacy: .public)")
            }
        }
        if let procedures {
            do {
                let fromContradiction = Set(try await procedures.activeRecords(caseID: caseID, kind: .enquiry)
                    .filter { $0.fields["fromContradiction"] != nil }.compactMap(\.subjectID))
                if !fromContradiction.isEmpty,
                   let s = PersonaWorkSnapshot.investigator(caseID: caseID, register: try await procedures.register(caseID: caseID), fromContradiction: fromContradiction) {
                    out[s.jobID] = s
                }
            } catch {
                KalsmritikoshLog.ui.error("Enquiry register not read for the jobs: \(error.localizedDescription, privacy: .public)")
            }
        }
        if caseID == activeCaseID { sliceWork = out }
    }

    // MARK: I2 — progress is the state of the work, not the count of launches

    /// The person's "not applicable" decisions for the active matter: job id → reason. UI journey
    /// state per case (UserDefaults); each decision is also written to the case's log.
    public private(set) var notApplicable: [String: String] = [:]
    private func naKey(_ caseID: UUID) -> String { "kalsmritikosh.jobs.na.\(caseID.uuidString)" }
    private func loadNotApplicable() {
        guard let caseID = activeCaseID else { notApplicable = [:]; return }
        notApplicable = (UserDefaults.standard.dictionary(forKey: naKey(caseID)) as? [String: String]) ?? [:]
    }
    private func storeNotApplicable(_ map: [String: String], in caseID: UUID) {
        UserDefaults.standard.set(map, forKey: naKey(caseID))
        if caseID == activeCaseID { notApplicable = map }
    }

    /// Record that a job does not apply to this matter, with the reason. Refused without a reason.
    /// Recorded in the case's log, so the decision is part of the record, not a hidden tick.
    public func markNotApplicable(_ job: PersonaJob, reason: String, actor: String, at date: Date) async {
        do { try PaidUse.require("record a job as not applicable") } catch { lastError = error.localizedDescription; return }   // N4
        guard let caseID = activeCaseID else { lastError = String(localized: "Open a matter first.", bundle: L10n.bundle); return }
        let r = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let jobTitle = job.title
        guard !r.isEmpty else {
            lastError = String(localized: "\(jobTitle): say why it does not apply to this matter.", bundle: L10n.bundle, comment: "Jobs screen error. Argument: the job's title.")
            return
        }
        var map = (UserDefaults.standard.dictionary(forKey: naKey(caseID)) as? [String: String]) ?? [:]
        map[job.id] = r
        storeNotApplicable(map, in: caseID)
        appendLog(jobTitle: job.title, summary: String(localized: "Marked not applicable — \(r)", bundle: L10n.bundle, comment: "Work log entry. Argument: the reason typed by the person."), at: date, in: caseID)
        if let caseFiles {
            do { try await caseFiles.file.logAction(caseID: caseID, action: "job.notApplicable", detail: "\(job.title) — \(r)", actor: actor, at: date) }
            catch { KalsmritikoshLog.ui.error("Not-applicable log failed: \(error.localizedDescription, privacy: .public)") }
        }
        if caseID == activeCaseID {
            lastOutcome = String(localized: "\(jobTitle) marked not applicable: \(r)", bundle: L10n.bundle, comment: "Jobs screen status. Arguments: the job's title, the reason typed by the person.")
            lastError = nil
        }
    }

    /// Reverse a not-applicable decision (recorded too); the job is open work again.
    public func markApplicable(_ job: PersonaJob, actor: String, at date: Date) async {
        guard let caseID = activeCaseID else { return }
        var map = (UserDefaults.standard.dictionary(forKey: naKey(caseID)) as? [String: String]) ?? [:]
        guard map.removeValue(forKey: job.id) != nil else { return }
        storeNotApplicable(map, in: caseID)
        appendLog(jobTitle: job.title, summary: String(localized: "Applicable again", bundle: L10n.bundle, comment: "Work log entry: a job marked not applicable is open work again."), at: date, in: caseID)
        if let caseFiles {
            do { try await caseFiles.file.logAction(caseID: caseID, action: "job.applicable", detail: job.title, actor: actor, at: date) }
            catch { KalsmritikoshLog.ui.error("Applicable log failed: \(error.localizedDescription, privacy: .public)") }
        }
        if caseID == activeCaseID {
            let jobTitle = job.title
            lastOutcome = String(localized: "\(jobTitle) is open work again.", bundle: L10n.bundle, comment: "Jobs screen status. Argument: the job's title.")
            lastError = nil
        }
    }

    /// The state of one job's work in the open matter.
    public func progress(of job: PersonaJob) -> JobProgress {
        JobProgress.of(result: results[job.id], ran: ranJobs.contains(job.id), notApplicable: notApplicable[job.id], lastScopeChange: lastScopeChange)
    }
    /// Honest counts over the persona's runnable jobs.
    public var progressSummary: JobProgressSummary { JobProgressSummary(runnableJobs.map { progress(of: $0) }) }

    /// The case file's own next steps (CaseNextSteps) for the open matter; empty without a case file service.
    public private(set) var caseSteps: [CaseNextStep] = []
    public func refreshCaseSteps() async {
        guard let caseID = activeCaseID, let caseFiles else { caseSteps = []; return }
        do {
            var manifest: [CustodyManifestEntry] = []
            var custodyFailed = false
            if let custody { do { manifest = try await custody.manifest(caseID: caseID) } catch { custodyFailed = true } } else { custodyFailed = true }
            guard let snapshot = try await caseFiles.snapshot(caseID: caseID, custody: manifest) else { caseSteps = []; return }
            let unresolved = (try? await caseFiles.file.unresolvedReferences(caseID: caseID).count) ?? 0
            let steps = CaseNextSteps.compute(snapshot, unresolvedReferences: unresolved, custodyReadFailed: custodyFailed)
            if caseID == activeCaseID { caseSteps = steps }
        } catch {
            KalsmritikoshLog.ui.error("Case next steps failed: \(error.localizedDescription, privacy: .public)")
            if caseID == activeCaseID { caseSteps = [] }
        }
    }

    /// What to do next: the case's steps, then the jobs' blockers and reviews.
    public var recommendations: [JobRecommendation] {
        JobRecommendations.compute(caseSteps: caseSteps, jobs: runnableJobs.map { ($0, progress(of: $0)) })
    }

    // MARK: I1 — documents in the case (scope), reviewed and approved explicitly

    /// What the open matter's workspace holds versus what the case has decided: in scope, excluded,
    /// and new (undecided). Read-only until the person approves an inclusion.
    public private(set) var scopePreview: CaseInclusionPreview?
    /// When the case's scope last changed (a source included or excluded) — results saved before
    /// then were produced over an earlier scope.
    public private(set) var lastScopeChange: Date?
    /// The preview the review sheet is showing (nil: closed).
    public var inclusionReview: CaseInclusionPreview?
    public var canReviewScope: Bool { intake != nil && activeCaseID != nil }

    /// Reload the scope summary for the open matter. Reads only; never includes anything.
    public func refreshScope() async {
        guard let caseID = activeCaseID else { scopePreview = nil; lastScopeChange = nil; return }
        if let cases, let record = try? await cases.fetch(caseID: caseID) {
            let change = record.events.filter { [.sourceIncluded, .sourceExcluded].contains($0.action) }.map(\.occurredAt).max()
            if caseID == activeCaseID { lastScopeChange = change }
        }
        guard let intake else { scopePreview = nil; return }
        do {
            let p = try await intake.preview(caseID: caseID)
            if caseID == activeCaseID { scopePreview = p }
        } catch {
            KalsmritikoshLog.ui.error("Scope preview failed: \(error.localizedDescription, privacy: .public)")
            if caseID == activeCaseID { lastError = String(localized: "Couldn't read the case's documents: \(error.localizedDescription)", bundle: L10n.bundle) }
        }
    }

    /// Open the review: what approval would add, what stays excluded. Nothing is included here.
    public func reviewNewDocuments() async {
        await refreshScope()
        inclusionReview = scopePreview
    }

    /// Approve the inclusion of the chosen new documents (a subset of the preview's pending list).
    /// Each inclusion is a recorded case event; excluded sources stay excluded; the case revision
    /// moves, so approvals bound to the earlier scope are stale from here on.
    public func approveInclusion(_ approved: Set<UUID>, actor: String, at date: Date) async {
        do { try PaidUse.require("change a case's documents") } catch { lastError = error.localizedDescription; return }   // N4
        guard let caseID = activeCaseID, let intake else { lastError = String(localized: "Open a matter first.", bundle: L10n.bundle); return }
        guard !approved.isEmpty else { inclusionReview = nil; return }
        busy = true; defer { busy = false }
        do {
            let (c, included) = try await intake.include(caseID: caseID, approved: approved, actor: actor, at: date)
            let summary = String(localized: "Documents added to the case's scope: \(included) (revision \(c.revision)). Results and approvals made before this were produced over the earlier scope — run the jobs again to cover the new documents.", bundle: L10n.bundle)
            appendLog(jobTitle: String(localized: "Documents added to case", bundle: L10n.bundle, comment: "Work log entry title."), summary: summary, at: date, in: caseID)
            if caseID == activeCaseID {
                lastOutcome = summary; lastError = nil
                inclusionReview = nil
                await refreshScope()
                await reloadResults()
                await refreshCaseSteps()   // UI journey 2026-10-30b, D-6: the "Next" list follows the new scope at once
            }
        } catch {
            lastError = String(localized: "Couldn't add the documents: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    /// IN-05 — exclude the chosen pending documents from the case, with the reason. The exclusion persists: no review or
    /// trusted-source policy includes them again.
    public func excludeFromCase(_ chosen: Set<UUID>, reason: String, actor: String, at date: Date) async {
        do { try PaidUse.require("change a case's documents") } catch { lastError = error.localizedDescription; return }   // N4
        guard let caseID = activeCaseID, let intake else { lastError = String(localized: "Open a matter first.", bundle: L10n.bundle); return }
        guard !chosen.isEmpty else { return }
        busy = true; defer { busy = false }
        do {
            let (c, excluded) = try await intake.exclude(caseID: caseID, versions: chosen, note: reason, actor: actor, at: date)
            let summary = String(localized: "Documents excluded from the case: \(excluded) (revision \(c.revision)): \(reason)", bundle: L10n.bundle)
            appendLog(jobTitle: String(localized: "Documents excluded from case", bundle: L10n.bundle, comment: "Work log entry title."), summary: summary, at: date, in: caseID)
            if caseID == activeCaseID {
                lastOutcome = summary; lastError = nil
                inclusionReview = nil
                await refreshScope()
            }
        } catch {
            lastError = String(localized: "Couldn't exclude the documents: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    /// A1 — reload every job's current result for the active matter.
    public func reloadResults() async {
        guard let caseID = activeCaseID, let resultsRepository else { results = [:]; resultRevisions = [:]; return }
        let loaded = (try? await resultsRepository.latestByJob(caseID: caseID)) ?? [:]
        // CS5 §6 — the revision number of each current product (its position in the job's history in this case).
        var revs: [String: Int] = [:]
        for jobID in loaded.keys {
            do { revs[jobID] = try await resultsRepository.history(caseID: caseID, jobID: jobID).count }
            catch { KalsmritikoshLog.ui.error("Result history failed: \(error.localizedDescription, privacy: .public)") }
        }
        // A reload that finishes after a matter switch is dropped (the newer matter's reload wins).
        if caseID == activeCaseID { results = loaded; resultRevisions = revs }
        await reloadSliceWork()
    }

    /// CS5 §6 — each current result's revision number in the open matter.
    public private(set) var resultRevisions: [String: Int] = [:]

    /// CS5 §6 — the job's completion against its declared rule: the specific product (id, revision, case) for a
    /// work-product job, a scoped answer or documented no-result search for a lookup. The ran marker is activity only.
    public func completion(of job: PersonaJob) -> JobCompletionStatus? {
        guard let caseID = activeCaseID, let rule = JobCompletionRules.rule(forJob: job.id) else { return nil }
        // CS5b — a job whose product is a slice record is read from that record (its id, revision and case).
        if let s = JobCompletionResolver.resolveSlice(jobID: job.id, caseID: caseID, rule: rule, work: sliceWork[job.id], notApplicable: notApplicable[job.id]) {
            return s
        }
        return JobCompletionResolver.resolve(jobID: job.id, caseID: caseID, rule: rule, current: results[job.id],
                                             revision: resultRevisions[job.id] ?? 1, ran: ranJobs.contains(job.id),
                                             eligibleSources: scopePreview?.inScope, notApplicable: notApplicable[job.id])
    }

    /// I1 — a saved result produced before the case's scope last changed.
    public func isFromEarlierScope(_ job: PersonaJob) -> Bool {
        guard let r = results[job.id], let change = lastScopeChange else { return false }
        return r.createdAt < change
    }

    /// A1/I2 — what a job card says: the state of its work (nil when nothing has happened yet).
    public func status(of job: PersonaJob) -> String? {
        let p = progress(of: job)
        if case .notStarted = p.state { return nil }
        return p.label
    }

    // JOB-RESUME — matters are durable; the page must let the user return to
    // them (the whole point of a jobs system). Open matters for the selected
    // workspace, newest first.
    private let cases: InvestigationCaseRepository?
    public private(set) var openMatters: [InvestigationCase] = []

    public func reloadMatters() async {
        guard let cases, let wsID = selectedWorkspace else { openMatters = []; return }
        let all = (try? await cases.listCases(workspaceID: wsID)) ?? []
        openMatters = all.filter { $0.status == .open }.sorted { $0.createdAt > $1.createdAt }
    }

    /// Reopen an existing matter: all job runs, phase progress, work log, and
    /// guided-walkthrough positions come back exactly as left. Reopening never widens the case's
    /// scope: documents added to the workspace since are shown as new, and included only when the
    /// person approves them (I1).
    public func openMatter(_ matter: InvestigationCase) {
        activeCaseID = matter.id
        UserDefaults.standard.set(matter.id.uuidString, forKey: Self.lastMatterKey)
        activeMatterTitle = matter.title
        let resumedTitle = matter.title
        lastOutcome = String(localized: "Resumed matter \"\(resumedTitle)\"", bundle: L10n.bundle, comment: "Jobs screen status. Argument: the matter's title.")
        lastError = nil
        loadRanJobs()
        loadNotApplicable()
        loadWorkLog()
        // UI run i, I-7: a matter opened under one profession came back with another's job catalogue
        // after a relaunch. CS2 (owner 2026-12-10): the matter's recorded professional context (by case id, from the
        // ledger) decides; the profession remembered in the preferences and the jobs already run are only the fallback for
        // a matter recorded before contexts were kept.
        let recorded = CaseContextBook.shared.resolution(for: matter.id)?.context?.persona?.applicationID
        let remembered = recorded ?? Self.rememberedPersona(for: matter.id)
            ?? PersonaJobCatalogComposer.allJobs.first { ranJobs.contains($0.id) }.map { ApplicationDefinitionID(rawValue: $0.persona) }
        let switched = remembered != nil && remembered != selectedPersona && personas.contains { $0.id == remembered }
        if let remembered, switched {
            selectedPersona = remembered
            let professionLabel = personas.first { $0.id == remembered }?.label ?? remembered.rawValue
            lastOutcome = String(localized: "Resumed matter \"\(resumedTitle)\" under \(professionLabel)", bundle: L10n.bundle,
                                 comment: "Jobs screen status. Arguments: the matter's title, the profession it was opened under.")
        }
        Task {
            if switched { await reloadJobs() }
            // CS2 — the context read from the ledger now (the book may not have had it yet).
            if let cases {
                do {
                    let r = try await CaseContextService(database: cases.intakeDatabase).resolve(caseID: matter.id)
                    if let p = r.context?.persona?.applicationID, p != selectedPersona, personas.contains(where: { $0.id == p }), activeCaseID == matter.id {
                        selectedPersona = p
                        await reloadJobs()
                    }
                } catch {
                    KalsmritikoshLog.app.error("Professional Jobs: the matter's context could not be read: \(error.localizedDescription, privacy: .public)")
                }
            }
            await reloadResults()   // A1 — each job's saved result comes back with the matter
            await refreshScope()
            await refreshCaseSteps()
            if let p = scopePreview, p.hasChanges, activeCaseID == matter.id {
                let pendingCount = p.pending.count
                lastOutcome = String(localized: "Resumed matter \"\(resumedTitle)\" — \(pendingCount) new documents in its workspace are not in the case yet. Use “Review new documents” to add them.",
                                     bundle: L10n.bundle, comment: "Jobs screen status. Arguments: the matter's title, the number of new documents.")
            }
        }
    }

    // JOB-LOG (maxmailin pattern) — the work and its results live TOGETHER:
    // every job run against the matter is recorded with its outcome summary
    // and shown on this page, so returning to a matter shows what was done,
    // when, and what it found. UI journey state (UserDefaults per case); the
    // durable evidence itself stays in the ledger the services wrote to.
    public struct MatterLogEntry: Codable, Identifiable, Sendable {
        public var id: UUID = UUID()
        public let jobTitle: String
        public let summary: String
        public let at: Date
    }
    public private(set) var workLog: [MatterLogEntry] = []

    private func logKey(_ caseID: UUID) -> String { "kalsmritikosh.jobs.log.\(caseID.uuidString)" }
    private func loadWorkLog() {
        guard let caseID = activeCaseID,
              let data = UserDefaults.standard.data(forKey: logKey(caseID)),
              let entries = try? JSONDecoder().decode([MatterLogEntry].self, from: data) else {
            workLog = []; return
        }
        workLog = entries
    }
    private func appendLog(jobTitle: String, summary: String, at date: Date, in caseID: UUID) {
        var log = (UserDefaults.standard.data(forKey: logKey(caseID)).flatMap { try? JSONDecoder().decode([MatterLogEntry].self, from: $0) }) ?? []
        log.append(MatterLogEntry(jobTitle: jobTitle, summary: summary, at: date))
        if let data = try? JSONEncoder().encode(log) {
            UserDefaults.standard.set(data, forKey: logKey(caseID))
        }
        if caseID == activeCaseID { workLog = log }
    }

    /// The persona-neutral intake job (the one job that opens a matter) for the selected persona.
    public var intakeJob: PersonaJob? { jobs.first { $0.kind == .caseIntake } }
    /// Every non-intake job — runnable only once a matter is open.
    public var runnableJobs: [PersonaJob] { jobs.filter { $0.kind != .caseIntake && (showAllJobs || listed($0)) } }
    /// Ease fixes B — "Show all jobs": also list the jobs the persona's catalog puts outside its own work (CAPA, Data Lab…).
    /// Off by default; nothing is removed, and the list says how many are left out and why.
    public var showAllJobs = false
    /// The persona's jobs left out of its list while "Show all jobs" is off, each with why.
    public var hiddenJobs: [(job: PersonaJob, reason: String)] {
        guard !showAllJobs, let p = selectedPersona else { return [] }
        return jobs.compactMap { j in PersonaJobCatalogComposer.notListedReason(j, forPersona: p).map { (j, $0) } }
    }
    private func listed(_ job: PersonaJob) -> Bool {
        guard let p = selectedPersona else { return true }
        return PersonaJobCatalogComposer.notListedReason(job, forPersona: p) == nil
    }

    public func load() async {
        // A5 — the Content creator persona stays hidden unless its module is on.
        personas = await service.personas().filter {
            ProductModuleFlags.isEnabled(.contentCreatorPersona) || $0.id != ContentCreatorPersonaPackage.applicationID
        }
        if selectedPersona == nil {
            // User evaluation 2026-11-02, M5: leaving Professional Jobs and coming back reset the profession
            // the person had picked (and with it the job they were on). The last profession picked here
            // comes back; failing that, D1 — the persona onboarding chose for the first case.
            // (The unit-test host shares one defaults domain across suites, so it never restores.)
            let last = TestHost.isActive ? nil : UserDefaults.standard.string(forKey: Self.lastPersonaKey)
            // Persona walk 2026-12-07 — then the persona chosen in Your work (read from AppDefaults.store, the test host's own).
            let chosen = WorkProfile.persona(AppDefaults.store)?.applicationID.rawValue
                ?? UserDefaults.standard.string(forKey: AppState.investigationPersonaKey)
            selectedPersona = personas.first { $0.id.rawValue == last }?.id
                ?? personas.first { $0.id.rawValue == chosen }?.id ?? personas.first?.id
        }
        workspaceList = (try? await workspaces.all(includeArchived: false)) ?? []
        if selectedWorkspace == nil { selectedWorkspace = workspaceList.first?.id }
        await reloadJobs()
        await reloadMatters()
        // The matter that was open comes back open too.
        if activeCaseID == nil, !TestHost.isActive, let raw = UserDefaults.standard.string(forKey: Self.lastMatterKey),
           let matter = openMatters.first(where: { $0.id.uuidString == raw }) {
            openMatter(matter)
        }
    }

    /// The sidebar focus (GuideContent.personas) closest to a Professional Jobs profession.
    static func guidePersona(for id: ApplicationDefinitionID) -> String? {
        switch id.rawValue.components(separatedBy: ".").last ?? "" {
        case "lawyer": return "legal"
        case "investigator", "siu", "compliance", "forensicaccountant": return "investigation"
        case "journalist": return "journalism"
        case "researcher", "genealogist": return "research"
        case "individual", "contentcreator": return "general"
        default: return nil
        }
    }

    static let lastPersonaKey = "kalsmritikosh.jobs.lastPersona"
    static let lastMatterKey = "kalsmritikosh.jobs.lastMatter"

    /// P1-A — "Find a job": every word of the query appears in the job's title, description or kind.
    public nonisolated static func jobMatches(_ job: PersonaJob, query: String) -> Bool {
        let words = query.lowercased().split { $0 == " " }.map(String.init)
        guard !words.isEmpty else { return true }
        let hay = [job.title, job.detail, job.kind.rawValue].joined(separator: " ").lowercased()
        return words.allSatisfy { hay.contains($0) }
    }

    public func select(persona id: ApplicationDefinitionID) async {
        selectedPersona = id
        UserDefaults.standard.set(id.rawValue, forKey: Self.lastPersonaKey)
        UserDefaults.standard.removeObject(forKey: Self.lastMatterKey)
        // The sidebar's "PERSONA · …" label follows the profession picked here; it kept reading
        // "RESEARCHER" whatever was chosen (user evaluation 2026-11-02, minor 9).
        if !TestHost.isActive, let guide = Self.guidePersona(for: id) {
            UserDefaults.standard.set(guide, forKey: "kalsmritikosh.persona")
        }
        activeCaseID = nil; activeMatterTitle = nil; lastOutcome = nil; lastError = nil
        ranJobs = []
        scopePreview = nil; lastScopeChange = nil; inclusionReview = nil
        notApplicable = [:]; caseSteps = []
        await reloadJobs()
    }

    private func reloadJobs() async {
        guard let id = selectedPersona else { jobs = []; return }
        jobs = await service.jobs(forPersona: id)
    }

    // MARK: Which profession a matter belongs to (I-7)

    static let matterPersonaKey = "kalsmritikosh.matterPersona"

    /// Remember the profession a matter was opened under (per case id, in the preference store).
    static func rememberPersona(_ persona: ApplicationDefinitionID, for caseID: UUID) {
        var map = AppDefaults.store.dictionary(forKey: matterPersonaKey) as? [String: String] ?? [:]
        map[caseID.uuidString] = persona.rawValue
        AppDefaults.store.set(map, forKey: matterPersonaKey)
    }

    static func rememberedPersona(for caseID: UUID) -> ApplicationDefinitionID? {
        guard let map = AppDefaults.store.dictionary(forKey: matterPersonaKey) as? [String: String],
              let raw = map[caseID.uuidString] else { return nil }
        return ApplicationDefinitionID(rawValue: raw)
    }

    /// First run: no workspace exists yet — create the default one rather
    /// than dead-ending a brand-new user on a disabled button.
    public func ensureWorkspace() async {
        guard selectedWorkspace == nil else { return }
        // In the sample the sample's own workspace (its documents), never a new empty "General".
        if SampleArchiveMode.isActive {
            workspaceList = (try? await workspaces.all(includeArchived: false)) ?? workspaceList
            if let sample = workspaceList.first(where: { $0.title == SampleReading.sampleWorkspaceTitle }) {
                selectedWorkspace = sample.id
                return
            }
        }
        if workspaceList.isEmpty {
            let ws = Workspace(title: "General")
            try? await workspaces.upsert(ws)
            workspaceList = (try? await workspaces.all(includeArchived: false)) ?? [ws]
        }
        selectedWorkspace = workspaceList.first?.id
    }

    /// Open a matter by launching the selected persona's intake job in the chosen workspace.
    public func startMatter(actor: String, at date: Date) async {
        guard PurchaseCenter.shared.allowPaidAction("start a matter") else { return }   // §11 — a paid action
        await ensureWorkspace()
        guard let intake = intakeJob, let wsID = selectedWorkspace else {
            lastError = String(localized: "Choose a workspace and a profession first.", bundle: L10n.bundle); return
        }
        let title = matterTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { lastError = String(localized: "Give the matter a title.", bundle: L10n.bundle); return }
        busy = true; defer { busy = false }
        do {
            // CS2 — the case is opened with its professional context (the one confirmed in the sheet, else this profession's,
            // pre-filled from the person's preferences), written with the case in one transaction.
            let context = matterContext ?? CaseContextProposal.forNewWork(persona: selectedPersona.flatMap(WorkPersona.init(applicationID:)))
            let out = try await service.launch(intake, context: PersonaJobLaunchContext(
                workspaceID: wsID, title: title, actor: actor, question: matterQuestion, at: date, caseContext: context))
            matterContext = nil
            activeCaseID = out.producedID
            activeMatterTitle = title
            if let c = out.producedID, let p = selectedPersona { Self.rememberPersona(p, for: c) }
            // UI journey 2026-10-30: a matter opened in an empty workspace has nothing in scope and every
            // job blocks; say so here, with the way to fix it, instead of letting each job say it.
            // (The intake launch itself says when nothing is in scope yet, with the way to fix it — one complete sentence.)
            lastOutcome = out.summary
            lastError = nil
            loadRanJobs()
            loadNotApplicable()
            if let intakeID = intakeJob?.id, let c = out.producedID { markRan(intakeID, in: c) }   // intake IS phase 1, done
            await reloadResults()
            await refreshScope()
            await refreshCaseSteps()
            if let c = out.producedID { appendLog(jobTitle: String(localized: "Matter opened", bundle: L10n.bundle, comment: "Work log entry title."), summary: out.summary, at: date, in: c) }
            await reloadMatters()
        } catch { lastError = "\(error)"; lastOutcome = nil }
    }

    /// Run a job against the open matter, reaching the real shared service.
    public func run(_ job: PersonaJob, actor: String, at date: Date) async {
        guard PurchaseCenter.shared.allowPaidAction("run jobs") else { return }   // §11 — a paid action
        guard let caseID = activeCaseID, let wsID = selectedWorkspace else {
            lastError = String(localized: "Open a matter first.", bundle: L10n.bundle); return
        }
        let access = SensitiveAccessContext(scope: SensitiveScope(
            workspaceID: wsID, maximumSensitivity: .restricted, permitsPrivilegedMaterial: false, purpose: .export))
        // A1 — an Ask job needs the person's question.
        let question = questions[job.id]?.trimmingCharacters(in: .whitespacesAndNewlines)
        if job.kind == .ask, (question ?? "").isEmpty {
            let jobTitle = job.title
            lastError = String(localized: "\(jobTitle): type the question to ask first.", bundle: L10n.bundle, comment: "Jobs screen error. Argument: the job's title.")
            lastOutcome = nil; return
        }
        busy = true; runningJob = job; cancelled = false; costNote = nil; recovery = nil
        if job.kind == .ask { lastAskJob = job }
        let started = Date()
        defer { busy = false; runningJob = nil; runTask = nil }
        do {
            let out = try await service.launch(job, context: PersonaJobLaunchContext(
                caseID: caseID, access: access, actor: actor, question: job.kind == .ask ? question : nil, at: date))
            if job.kind == .ask { noteAIOutcome(since: started) }
            if cancelled { lastOutcome = CaseReadCostLines.cancelled; lastError = nil; return }
            // T1 race 1 — the result belongs to the matter it was asked in (the service saved it
            // there). If the person switched matters meanwhile, it is logged under the asking matter
            // and never shown as the open matter's result.
            markRan(job.id, in: caseID)
            appendLog(jobTitle: job.title, summary: out.summary, at: date, in: caseID)
            if caseID == activeCaseID {
                let jobTitle = job.title
                let summary = out.summary
                lastOutcome = String(localized: "\(jobTitle): \(summary)", bundle: L10n.bundle, comment: "Jobs screen status: a job finished. Arguments: the job's title, what it produced.")
                lastError = nil
                await reloadResults()
                await refreshCaseSteps()
            } else {
                let jobTitle = job.title
                lastOutcome = String(localized: "\(jobTitle) finished for another matter; its result is saved there.", bundle: L10n.bundle, comment: "Jobs screen status. Argument: the job's title.")
                lastError = nil
            }
        } catch {
            if cancelled || error is CancellationError { lastOutcome = CaseReadCostLines.cancelled; lastError = nil; return }
            if job.kind == .ask { noteAIOutcome(since: started) }
            let jobTitle = job.title
            let reason = error.localizedDescription
            if caseID == activeCaseID {
                lastError = String(localized: "\(jobTitle): \(reason)", bundle: L10n.bundle, comment: "Jobs screen error. Arguments: the job's title, the error.")
            } else {
                lastError = String(localized: "\(jobTitle) (another matter): \(reason)", bundle: L10n.bundle, comment: "Jobs screen error for a job run in another matter. Arguments: the job's title, the error.")
            }
            lastOutcome = nil
        }
    }
}

// MARK: - View

public struct PersonaJobsView: View {
    @Environment(AppState.self) private var appState
    @State private var model: PersonaJobsModel?
    @State private var docJob: PersonaJob?          // JOB-DOC: job whose documentation sheet is open
    @State private var runnerJob: PersonaJob?       // JOB-RUN: job whose guided walkthrough is open
    /// "Run job now" closes the walkthrough; the job starts once the sheet has gone, so an AI permission it asks for is
    /// shown by the window (a window shows one sheet at a time). Audit 2026-12-15.
    @State private var runAfterRunner: PersonaJob?
    @State private var resultJob: PersonaJob?       // A1: job whose saved result is open
    /// CS5b — a job whose product is a persona slice's record: its working screen for the open matter.
    @State private var sliceJob: PersonaJob?
    @State private var naJob: PersonaJob?           // I2: job being marked not applicable (reason prompt)
    /// Nine-persona audit 2026-12-30 — the Lawyer's production set is made in Legal production (a tool sheet, not a screen).
    @State private var showProduction = false
    @State private var naReason = ""
    /// SURFACE STYLE switch (Settings): classic fixed Analyze launchers vs the
    /// newer catalog-driven ones. Reactive via the shared FeatureFlags key.
    @AppStorage(FeatureFlags.preferClassicSurfacesKey) private var preferClassicSurfaces = false
    /// P1-A — progressive disclosure: the jobs of the next step are shown; every other phase is one
    /// click away, and "Find a job" searches the whole catalogue (every persona job stays reachable).
    @State private var jobQuery = ""
    @State private var expandedPhases: Set<Int> = []
    @AppStorage("kalsmritikosh.jobs.showAll") private var showAllJobs = false
    /// Ease fixes B — the "New case…" sheet.
    @State private var showNewCase = false
    /// Persona walk 2026-12-07 — the full list of professions, opened from "Other professions…".
    @State private var showOtherProfessions = false
    @Environment(\.personaOverride) private var personaOverride
    @FocusState private var jobSearchFocused: Bool

    public init() {}

    public var body: some View {
        Group {
            if let model {
                content(model)
                    .sheet(isPresented: $showProduction) {
                        NavigationStack {
                            LegalProductionView()
                                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showProduction = false } } }
                        }
                        .platformFrame(minWidth: 760, minHeight: 560)
                    }
                    .sheet(item: $docJob) { job in
                        JobDocumentationDetail(
                            job: job,
                            personaLabel: model.personas.first { $0.id == model.selectedPersona }?.label ?? "")
                    }
                    .sheet(item: $sliceJob, onDismiss: { Task { await model.reloadSliceWork() } }) { job in
                        if let caseID = model.activeCaseID {
                            if let slice = PersonaSlice.forJob(job.id) {
                                PersonaSliceSheet(caseID: caseID, slice: slice) { sliceJob = nil }.environment(appState)
                            } else {
                                CaseProcedurePanel(caseID: caseID) { sliceJob = nil }.environment(appState)
                            }
                        }
                    }
                    .sheet(item: $resultJob, onDismiss: { Task { await model.reloadResults() } }) { job in
                        if let repo = model.resultsRepository, let caseID = model.activeCaseID {
                            JobResultView(model: JobResultModel(repo: repo, caseID: caseID, jobID: job.id, jobTitle: job.title), actor: InvestigatorProfile.name,
                                          onRerun: { await model.run(job, actor: InvestigatorProfile.name, at: Date()) })
                            .modifier(ConsentSheets(nested: true))   // "Save query and re-run" asks its permission here
                        }
                    }
                    .sheet(item: $runnerJob, onDismiss: {
                        guard let job = runAfterRunner else { return }
                        runAfterRunner = nil
                        Task { await model.run(job, actor: InvestigatorProfile.name, at: Date()) }
                    }) { job in
                        // JOB-RUN — guided Previous/Next walkthrough over the job's
                        // documented workflow; "Run job now" uses the SAME launch path.
                        if let doc = JobDocumentationCatalog.doc(forJob: job) {
                            JobRunnerView(
                                job: job, doc: doc,
                                canRun: !model.busy && model.activeCaseID != nil,
                                onRun: { runAfterRunner = job },
                                onClose: { runnerJob = nil },
                                onStartWorkflow: {
                                    // Hand off to the Work Center as a full guided
                                    // workflow; RootView navigates there and it starts.
                                    runnerJob = nil
                                    if let def = WCCatalog.jobWorkflow(forJob: job) {
                                        appState.pendingWorkCenterCaseID = model.activeCaseID
                                        appState.pendingWorkCenterDefID = def.defID
                                    }
                                })
                        }
                    }
            } else if appState.personaJobs != nil {
                ProgressView().task { await setup() }
            } else {
                ContentUnavailableView("Jobs are still starting…",
                                       systemImage: "person.crop.rectangle.stack")
            }
        }
    }

    private func setup() async {
        guard let service = appState.personaJobs, let catalog = appState.personaJobCatalog,
              let ws = appState.workspaces else { return }
        let m = PersonaJobsModel(service: service, catalog: catalog, workspaces: ws,
                                 cases: appState.investigationCases,
                                 results: appState.database.map { JobResultRepository(database: $0) },
                                 intake: appState.investigationWorkspaceIntake,
                                 caseFiles: appState.caseFiles, custody: appState.investigationCustody,
                                 personaWork: appState.personaWorkStore, procedures: appState.caseProcedures)
        // An off-screen render or preview speaks for its own persona (personaOverride), never the shared preference.
        if let o = personaOverride { m.selectedPersona = o.applicationID }
        await m.load()
        model = m
    }

    /// Package B (P1-E) — while a job runs: what it is doing and Cancel; after an AI read: its cost, or
    /// the named cause of a failure with its one fix.
    @ViewBuilder
    private func runStatus(_ model: PersonaJobsModel) -> some View {
        if let job = model.runningJob {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(job.kind == .ask
                     ? CaseReadCostLines.progress(planBalance: AICreditMeter.shared.balance, onPlan: OnlineSettings.kind == .included,
                                                packsOnly: AICreditMeter.shared.tier == nil && AICreditMeter.shared.payAsYouGo)
                     : "Running “\(job.title)”…")
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Cancel") { model.cancelRun() }
                    .keyboardShortcut(.cancelAction)
                    .help("Stop waiting for this job. On an AI plan only what the AI already used is charged.")
                    .accessibilityIdentifier("jobs.cancelRun")
            }
            .accessibilityElement(children: .contain)
        }
        if let note = model.costNote {
            Label(note, systemImage: "creditcard").font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("jobs.costNote")
        }
        if let r = model.recovery {
            VStack(alignment: .leading, spacing: 4) {
                Label(r.cause, systemImage: "exclamationmark.circle").font(.callout)
                Text(r.charge).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button(r.fix.title) { recover(r.fix, model) }
                    .accessibilityIdentifier("jobs.recoveryFix")
            }
            .padding(8)
            .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
            .accessibilityIdentifier("jobs.recovery")
        }
    }

    private func recover(_ fix: CaseReadFix, _ model: PersonaJobsModel) {
        switch fix {
        case .buyCredits:
            if AIRegion.sellsAIProducts, let pack = PurchaseProducts.creditPacks.first {
                Task { await PurchaseCenter.shared.buyCredits(pack) }
            }
        case .upgrade:
            PurchaseCenter.shared.paywallRequested = "read larger cases with AI Pro"
        case .retry:
            if let job = model.lastAskJob { model.start(job, actor: InvestigatorProfile.name, at: Date()) }
        case .openSettings:
            NotificationCenter.default.post(name: .kalsmritikoshPaletteEntry, object: "go.\(Destination.settings.rawValue)")
        case .tryLater:
            break
        }
        model.clearRecovery()
    }

    @ViewBuilder
    private func content(_ model: PersonaJobsModel) -> some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                personaPicker(model)
                Divider()
                matterBar(model)
                if let outcome = model.lastOutcome {
                    Label(outcome, systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.callout)
                }
                if let err = model.lastError {
                    Label(err, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.callout)
                }
                runStatus(model)
                workLogSection(model)
                jobGrid(model)
            }
            .padding(20)
        }
        // JOB-RESUME — the resumable-matters list follows the chosen workspace.
        .onChange(of: model.selectedWorkspace) { _, _ in
            Task { await model.reloadMatters() }
        }
        // I2 — the not-applicable decision needs its reason.
        .alert("Not applicable to this matter", isPresented: Binding(get: { naJob != nil }, set: { if !$0 { naJob = nil } }), presenting: naJob) { job in
            TextField("Why it does not apply", text: $naReason)
            Button("Record") { let r = naReason; Task { await model.markNotApplicable(job, reason: r, actor: InvestigatorProfile.name, at: Date()) }; naJob = nil }
                .disabled(naReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) { naJob = nil }
        } message: { job in
            Text("\(job.title) will stop holding its phase open. The reason is written to the case's log and the decision can be reversed.")
        }
    }

    /// Persona walk 2026-12-07: the profession chosen in Your work comes first, on one row; the other professions stay
    /// one click away ("Other professions…") and are listed in full when another one is picked here.
    @ViewBuilder
    private func personaPicker(_ model: PersonaJobsModel) -> some View {
        let mine = personaOverride ?? WorkProfile.persona(AppDefaults.store)
        if !showOtherProfessions, let mine, let p = model.personas.first(where: { $0.id == mine.applicationID }), model.selectedPersona == p.id {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    // Persona walk follow-up 2026-12-08: someone sorting out their own dispute has no profession.
                    Text(mine == .individual ? "Your work" : "Your profession").font(.headline)
                    Text(p.label).font(.callout.weight(.semibold)).foregroundStyle(Theme.brand)
                    Spacer()
                    Button("Other professions…") { showOtherProfessions = true }
                        .controlSize(.small)
                        .help("Lists every profession's jobs. Your choice in Settings ▸ Your work does not change.")
                        .accessibilityIdentifier("jobs.otherProfessions")
                }
                Text(PersonaEveryday.jobsLead(mine)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier("jobs.yourProfession")
        } else {
            professionGrid(model)
        }
    }

    private func professionGrid(_ model: PersonaJobsModel) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Choose a professional focus").font(.headline)
            // A wrapping grid: in a sideways scroller most professions started out of view with no sign they
            // were there (user evaluation 2026-11-02, minor 8).
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 260), spacing: 10, alignment: .leading)],
                      alignment: .leading, spacing: 10) {
                ForEach(model.personas, id: \.id) { p in
                    let selected = model.selectedPersona == p.id
                    Button {
                        Task { await model.select(persona: p.id) }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.label).font(.callout.weight(.semibold))
                            if let d = p.detail {
                                Text(d).font(.caption2).foregroundStyle(.secondary).lineLimit(2).frame(maxWidth: 220, alignment: .leading)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(selected ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.04),
                                    in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10)
                            .stroke(selected ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // JOB-JOURNEY — the matter card is the journey's front door. No matter
    // open → a prominent "Start here" card (this IS phase 1, Intake). Matter
    // open → the matter header with whole-journey progress.
    /// Ease fixes B — what "New case…" does here: open the case for the chosen profession (its intake job) with the title,
    /// the question and the workspace from the sheet.
    private func professionStart(_ model: PersonaJobsModel) -> ProfessionCaseStart {
        let name = model.personas.first { $0.id == model.selectedPersona }?.label ?? "this profession"
        return ProfessionCaseStart(professionName: name, persona: model.selectedPersona.flatMap(WorkPersona.init(applicationID:))) { title, question, workspaceID, context in
            model.matterTitle = title
            model.matterQuestion = question
            model.matterContext = context
            if let workspaceID { model.selectedWorkspace = workspaceID }
            await model.startMatter(actor: InvestigatorProfile.name, at: Date())
            return model.activeCaseID == nil ? (model.lastError ?? "The case was not opened.") : nil
        }
    }

    @ViewBuilder
    private func matterBar(_ model: PersonaJobsModel) -> some View {
        @Bindable var model = model
        // Persona walk 2026-12-07 — the selected profession's own word for a case ("New matter…"); the sheet is the same.
        let persona = model.selectedPersona.flatMap(WorkPersona.init(applicationID:))
        let words = ShellWords.for(persona)
        if let title = model.activeMatterTitle, model.activeCaseID != nil {
            let summary = model.progressSummary
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill.badge.person.crop").foregroundStyle(Theme.brand)
                    Text(title).font(.headline)
                    Spacer()
                    Text("\(summary.resolved) of \(summary.total) jobs resolved")
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        .help("Resolved = completed, or marked not applicable with a reason. A blocked, empty or unreviewed result is not resolved.")
                        .accessibilityIdentifier("jobs.progress.resolved")
                }
                ProgressView(value: summary.fraction).tint(Theme.brand)
                Text(summary.text).font(.caption2).foregroundStyle(.secondary).accessibilityIdentifier("jobs.progress.summary")
                recommendationList(model)
                scopeStrip(model)
            }
            .padding(14)
            .background(Theme.brand.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.brand.opacity(0.25), lineWidth: 1))
            .sheet(item: $model.inclusionReview) { preview in
                ScopeReviewSheet(preview: preview,
                                 onApprove: { chosen in Task { await model.approveInclusion(chosen, actor: InvestigatorProfile.name, at: Date()) } },
                                 onCancel: { model.inclusionReview = nil },
                                 onExclude: { chosen, reason in Task { await model.excludeFromCase(chosen, reason: reason, actor: InvestigatorProfile.name, at: Date()) } })
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    stepBadge(1, done: false, active: true)
                    Text(words.noun.startHere()).font(.headline)
                }
                Text("Every job runs against \(PersonaEveryday.oneCase(persona ?? .investigator)). Press “\(words.newLabel)”, type its question or title, and pick the workspace holding its documents.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                // JOB-RESUME — matters are durable; come back to them any time.
                if !model.openMatters.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Resume where you left off")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(model.openMatters.prefix(5)) { matter in
                            HStack(spacing: 8) {
                                Image(systemName: "folder.badge.person.crop")
                                    .foregroundStyle(Theme.brand)
                                    .imageScale(.small)
                                Text(matter.title).font(.callout)
                                Text(matter.createdAt.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption2).foregroundStyle(.secondary)
                                Spacer()
                                Button("Open") { model.openMatter(matter) }
                                    .controlSize(.small)
                                    .buttonStyle(.bordered)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
                    Text("Or start a new one:")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                // Ease fixes B — the one way to start a case: "New case…" (the same sheet as Cases and the File menu).
                Button { showNewCase = true } label: { Label(words.newLabel, systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.brand)
                    .disabled(model.busy || model.intakeJob == nil)
                    .caseMapControlHelp("New case…")
                    .accessibilityIdentifier("jobs.newCase")
                    .sheet(isPresented: $showNewCase) {
                        NewCaseSheet(profession: professionStart(model)) { _ in showNewCase = false }
                            .environment(appState)
                    }
                if model.workspaceList.isEmpty {
                    Text("No workspace yet — starting your first matter creates one named \u{201C}General\u{201D} automatically.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .background(Theme.brand.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.brand.opacity(0.35), lineWidth: 1))
        }
    }

    // I2 — what to do next, from the case's own state (CaseNextSteps) and the jobs' blockers and
    // reviews. Each line names the fact behind it and opens the record it is about.
    @ViewBuilder
    private func recommendationList(_ model: PersonaJobsModel) -> some View {
        let recs = model.recommendations
        if recs.isEmpty {
            Text("Nothing is waiting: no case step is open and no job is blocked or awaiting review. Run the jobs the matter needs; mark the rest not applicable with a reason.")
                .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Next").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(recs.prefix(5)) { rec in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: icon(for: rec.kind)).foregroundStyle(rec.kind == .blockedJob ? Color.orange : Theme.brand).imageScale(.small)
                        Text(rec.text).font(.caption).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if let jobID = rec.jobID, let job = model.jobs.first(where: { $0.id == jobID }) {
                            if model.results[jobID] != nil {
                                Button("Open") { resultJob = job }.controlSize(.mini)
                            } else {
                                Button("Run") { Task { await model.run(job, actor: InvestigatorProfile.name, at: Date()) } }.controlSize(.mini).disabled(reason: model.busy ? "Another job is running." : nil, remedy: "Wait for it to finish; this button comes back by itself.")
                            }
                        } else if case .caseStep(let place) = rec.kind {
                            Text(place.rawValue.capitalized).font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                }
                if recs.count > 5 { Text("and \(recs.count - 5) more").font(.caption2).foregroundStyle(.tertiary) }
            }
            .accessibilityIdentifier("jobs.recommendations")
        }
    }

    private func icon(for kind: JobRecommendation.Kind) -> String {
        switch kind {
        case .caseStep: return "arrow.right.circle"
        case .blockedJob: return "exclamationmark.octagon"
        case .reviewJob: return "eye"
        case .earlierScope: return "arrow.triangle.2.circlepath"
        case .emptyResult: return "tray"
        }
    }

    // I1 — the documents in the case: what is in scope, what is excluded, what is new in the
    // workspace and not yet in the case. The only way in is the explicit review and approval.
    @ViewBuilder
    private func scopeStrip(_ model: PersonaJobsModel) -> some View {
        if model.canReviewScope {
            HStack(spacing: 10) {
                Image(systemName: "doc.on.doc").foregroundStyle(.secondary).imageScale(.small)
                if let p = model.scopePreview {
                    Text("Documents: \(p.inScope) in scope" + (p.excluded.isEmpty ? "" : " · \(p.excluded.count) excluded")
                         + (p.pending.isEmpty ? " · nothing new in the workspace" : " · \(p.pending.count) new in the workspace, not in the case"))
                        .font(.caption)
                        .foregroundStyle(p.pending.isEmpty ? .secondary : .primary)
                        .accessibilityIdentifier("jobs.scope.summary")
                } else {
                    Text("Documents: reading the case's scope…").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                let pending = model.scopePreview?.pending.count ?? 0
                let reviewLabel = Label(pending > 0 ? "Review new documents (\(pending))" : "Review new documents",
                                        systemImage: "plus.rectangle.on.folder")
                Group {
                    if pending > 0 {
                        Button { Task { await model.reviewNewDocuments() } } label: { reviewLabel }.buttonStyle(.borderedProminent)
                    } else {
                        Button { Task { await model.reviewNewDocuments() } } label: { reviewLabel }.buttonStyle(.bordered)
                    }
                }
                .controlSize(.small)
                .tint(Theme.brand)
                .disabled(reason: model.busy ? "Another job is running." : nil, remedy: "Wait for it to finish; this button comes back by itself.",
                          help: "See the documents added to this matter's workspace that are not yet in the case, and approve which to include. Reopening the matter never adds them on its own.")
                .accessibilityIdentifier("jobs.scope.review")
            }
            .padding(.top, 4)
            // §6.9 — nothing in the case yet, documents waiting in the workspace: say which is true.
            if let p = model.scopePreview, p.inScope == 0, !p.pending.isEmpty {
                EmptyStateView(.outsideScope(available: p.pending.count))
                    .frame(maxWidth: .infinity, minHeight: 160)
            }
        }
    }

    // JOB-LOG (maxmailin pattern) — what was done against this matter, when,
    // and what it found: the results live on the same page as the work.
    @ViewBuilder
    private func workLogSection(_ model: PersonaJobsModel) -> some View {
        if model.activeCaseID != nil, !model.workLog.isEmpty {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(model.workLog.suffix(12).reversed()) { entry in
                        HStack(alignment: .top, spacing: 8) {
                            Text(entry.at.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption2).foregroundStyle(.secondary)
                                .monospacedDigit()
                                .frame(width: 118, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.jobTitle).font(.caption.weight(.semibold))
                                Text(entry.summary).font(.caption).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                .padding(.top, 6)
            } label: {
                Label("Work log — \(model.workLog.count) actions on this matter",
                      systemImage: "list.bullet.clipboard")
                    .font(.callout.weight(.medium))
            }
            .padding(12)
            .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08), lineWidth: 1))
        }
    }

    private func stepBadge(_ n: Int, done: Bool, active: Bool) -> some View {
        ZStack {
            Circle()
                .fill(done ? Color.green : (active ? Theme.brand : Color.primary.opacity(0.15)))
                .frame(width: 22, height: 22)
            if done {
                Image(systemName: "checkmark").scaledFont(11, weight: .bold, relativeTo: .caption).foregroundStyle(.white)
            } else {
                Text("\(n)").font(.caption.weight(.bold)).foregroundStyle(active ? .white : .secondary)
            }
        }
    }

    // JOB-JOURNEY — the persona's work as ordered PHASES (Intake → Collect →
    // Analyze → Act → Deliver) instead of one flat grid. The first phase with
    // unrun jobs is highlighted as the next step; each phase shows its own
    // progress; run jobs get a checkmark.
    private enum JobPhase: Int, CaseIterable, Identifiable {
        case intake, collect, analyze, act, deliver
        var id: Int { rawValue }
        var label: String {
            switch self {
            case .intake:  return "Intake & scope"
            case .collect: return "Collect & organize"
            case .analyze: return "Analyze"
            case .act:     return "Act & verify"
            case .deliver: return "Deliver & close"
            }
        }
        var icon: String {
            switch self {
            case .intake:  return "tray.and.arrow.down.fill"
            case .collect: return "shippingbox.fill"
            case .analyze: return "brain.head.profile"
            case .act:     return "checkmark.seal.fill"
            case .deliver: return "paperplane.fill"
            }
        }
        static func phase(of kind: PersonaJobKind) -> JobPhase {
            switch kind {
            case .caseIntake:
                return .intake
            case .dataLab, .evidenceCustody, .sourceReliability, .identityResolution:
                return .collect
            case .ask, .analysis, .methods, .causalAnalysis, .linkage, .contradictionGap, .subjectDossier:
                return .analyze
            case .capaRegister, .effectivenessReview:
                return .act
            case .findings, .closure:
                return .deliver
            }
        }
    }

    /// The analytic canvases to offer in the Analyze phase — derived from the
    /// Sūtra tooling catalog (analyze-tier jobs that name a real surface).
    private var analyticLaunchers: [(dest: Destination, help: String)] {
        JobToolingCatalog.analyticKinds.compactMap { kind in
            guard let p = JobToolingCatalog.profile(for: kind),
                  let s = p.surface, let d = Destination(rawValue: s) else { return nil }
            return (d, p.rationale)
        }
    }

    /// The analytic canvas a job earns, per the Sūtra tooling catalog — only
    /// analyze-tier jobs that name a real surface. nil = a Work Center form/service
    /// is the right depth. Honours the classic-surfaces switch (hidden when on).
    private func analyticCanvas(_ kind: PersonaJobKind) -> Destination? {
        guard !preferClassicSurfaces,
              let p = JobToolingCatalog.profile(for: kind), p.tier == .analyze,
              let s = p.surface, let d = Destination(rawValue: s) else { return nil }
        return d
    }

    private func jobGrid(_ model: PersonaJobsModel) -> some View {
        let allPhased: [(JobPhase, [PersonaJob])] = JobPhase.allCases.compactMap { phase in
            let inPhase = model.runnableJobs.filter { JobPhase.phase(of: $0.kind) == phase }
            return inPhase.isEmpty ? nil : (phase, inPhase)
        }
        // The journey pointer: the first phase with unresolved work (completed or not-applicable
        // resolve a job; a launch, a blocked or an unreviewed result does not).
        let nextPhase = allPhased.first { !$0.1.allSatisfy { model.progress(of: $0).state.isResolved } }?.0
        let query = jobQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let phased = query.isEmpty ? allPhased : allPhased.compactMap { entry -> (JobPhase, [PersonaJob])? in
            let hits = entry.1.filter { PersonaJobsModel.jobMatches($0, query: query) }
            return hits.isEmpty ? nil : (entry.0, hits)
        }
        return VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                TextField("Find a job", text: $jobQuery)
                    .textFieldStyle(.roundedBorder).frame(maxWidth: 260)
                    .focused($jobSearchFocused)
                    .accessibilityIdentifier("jobs.find")
                Toggle("Show all jobs", isOn: $showAllJobs).toggleStyle(.platformCheckbox)
                    .caseMapControlHelp("Show all jobs")
                    .onChange(of: showAllJobs, initial: true) { _, on in model.showAllJobs = on }
                Button("Find a job") { jobSearchFocused = true }
                    .keyboardShortcut("f", modifiers: [.command, .option])
                    .frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
                Spacer()
            }
            Text(query.isEmpty
                 ? (showAllJobs ? "Showing all \(model.runnableJobs.count) jobs." : "Showing the jobs for the next step; every other phase is one click away. ⌥⌘F finds any job by name.")
                 : "\(phased.reduce(0) { $0 + $1.1.count }) of \(model.runnableJobs.count) jobs match “\(query)”.")
                .font(.caption).foregroundStyle(.secondary)
            hiddenJobsNote(model)
            ForEach(Array(phased.enumerated()), id: \.element.0.id) { index, entry in
                let (phase, phaseJobs) = entry
                let done = phaseJobs.filter { model.progress(of: $0).state.isResolved }.count
                let isNext = phase == nextPhase && model.activeCaseID != nil
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        stepBadge(index + 2, done: done == phaseJobs.count && model.activeCaseID != nil, active: isNext)
                        Image(systemName: phase.icon).foregroundStyle(Theme.brand).imageScale(.small)
                        Text(phase.label).font(.headline)
                        if isNext {
                            Text("Next up")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Theme.brand.opacity(0.15), in: Capsule())
                                .foregroundStyle(Theme.brand)
                        }
                        Spacer()
                        if phase == .analyze {
                            // The new/classic SWITCH, in the place it acts (also in
                            // Settings ▸ Answering & modes ▸ "Prefer classic surfaces").
                            Toggle(isOn: $preferClassicSurfaces) {
                                Text("Classic").font(.caption2)
                            }
                            .toggleStyle(.switch).controlSize(.mini)
                            .help("Switch between the classic fixed launchers and the newer catalog-driven ones. Also in Settings ▸ Answering & modes.")
                            if preferClassicSurfaces {
                                // CLASSIC — the previous fixed Analyze launchers (Settings switch).
                                Button { SurfaceOpener.open(.hypotheses) } label: {
                                    Label("Hypotheses (ACH)", systemImage: "tablecells").font(.caption)
                                }
                                .buttonStyle(.bordered).controlSize(.small)
                                .help("Open the Analysis of Competing Hypotheses matrix — rate evidence against rival explanations and rank by fewest inconsistencies.")
                                Button { SurfaceOpener.open(.reasoning) } label: {
                                    Label("Reasoning Studio", systemImage: "brain.head.profile").font(.caption)
                                }
                                .buttonStyle(.bordered).controlSize(.small)
                                .help("Open the Reasoning Studio — brainstorm, 5 Whys and a fishbone diagram to a root-cause conclusion and an approval-ready report.")
                            } else {
                                // NEW — the analytic canvases DERIVED from the Sūtra tooling catalog
                                // (JobToolingCatalog), not hard-coded — the constitution drives the UI.
                                ForEach(analyticLaunchers, id: \.dest) { item in
                                    Button { SurfaceOpener.open(item.dest) } label: {
                                        Label(item.dest.title, systemImage: item.dest.icon).font(.caption)
                                    }
                                    .buttonStyle(.bordered).controlSize(.small)
                                    .help(item.help)
                                }
                            }
                        }
                        Text("\(done)/\(phaseJobs.count) resolved")
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                    if !query.isEmpty || showAllJobs || phase == nextPhase || (nextPhase == nil && index == 0)
                        || expandedPhases.contains(phase.rawValue) {
                        jobCards(model, jobs: phaseJobs)
                    } else {
                        Button {
                            expandedPhases.insert(phase.rawValue)
                        } label: {
                            Label("Show all \(phaseJobs.count) jobs in this phase", systemImage: "chevron.down.circle")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("jobs.phase.show")
                    }
                }
                .padding(12)
                .background(isNext ? Theme.brand.opacity(0.05) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12)
                    .stroke(isNext ? Theme.brand.opacity(0.35) : Color.primary.opacity(0.06), lineWidth: 1))
            }
        }
    }

    /// Ease fixes B — the jobs this profession's list leaves out (other professions' routine work), named with why; "Show
    /// all jobs" lists them. Nothing is hidden without saying so.
    @ViewBuilder
    private func hiddenJobsNote(_ model: PersonaJobsModel) -> some View {
        let hidden = model.hiddenJobs
        if !hidden.isEmpty {
            let names = hidden.map { "“\($0.job.title)” (\($0.reason))" }.joined(separator: ", ")
            Text("Not in this profession's list: \(names). Tick “Show all jobs” to list them too.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("jobs.hiddenJobs")
        }
    }

    private func jobCards(_ model: PersonaJobsModel, jobs: [PersonaJob]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], alignment: .leading, spacing: 12) {
                ForEach(jobs) { job in
                    let progress = model.progress(of: job)
                    let ran = progress.state.isResolved
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 4) {
                            if case .completed = progress.state {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).imageScale(.small)
                                    .help("Completed and reviewed for this matter — run again any time.")
                            } else if case .notApplicable = progress.state {
                                Image(systemName: "minus.circle.fill").foregroundStyle(.secondary).imageScale(.small)
                                    .help("Marked not applicable to this matter, with the reason recorded.")
                            } else if case .blocked = progress.state {
                                Image(systemName: "exclamationmark.octagon.fill").foregroundStyle(.orange).imageScale(.small)
                                    .help("Blocked — the case gave this job nothing to work from; see what is missing.")
                            }
                            Text(job.title).font(.callout.weight(.semibold))
                            Spacer(minLength: 0)
                            // JOB-DOC — SAP-style documentation for this job.
                            if JobDocumentationCatalog.doc(forJob: job) != nil {
                                Button { docJob = job } label: { Label("More information", systemImage: "info.circle").labelStyle(.iconOnly) }
                                .buttonStyle(.borderless)
                                .help("What this job does, needs, produces, and must not conclude")
                            }
                        }
                        Text(job.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        // A1/I2 — the job's real state of work (not a launch count).
                        if let status = model.status(of: job) {
                            Text(status).font(.caption2.weight(.medium))
                                .foregroundStyle({ () -> Color in
                                    switch progress.state {
                                    case .completed: return .green
                                    case .blocked: return .orange
                                    default: return progress.fromEarlierScope ? .orange : .secondary
                                    }
                                }())
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        // CS5 §6 — what the job must produce, against that product (ran ≠ produced ≠ reviewed).
                        if let completion = model.completion(of: job) {
                            Text(completion.label).font(.caption2)
                                .foregroundStyle(completion.isFinished ? Color.green : Color.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("jobs.completion.\(job.id)")
                        }
                        if job.kind == .ask, model.activeCaseID != nil {
                            TextField("Question for this case", text: Binding(get: { model.questions[job.id] ?? "" },
                                                                              set: { model.questions[job.id] = $0 }))
                                .textFieldStyle(.roundedBorder).font(.caption)
                        }
                        Spacer(minLength: 0)
                        HStack(spacing: 8) {
                            if model.activeCaseID != nil {
                                Button("Run") { model.start(job, actor: InvestigatorProfile.name, at: Date()) }
                                    .controlSize(.small)
                                    .disabled(reason: model.busy ? "Another job is running." : nil, remedy: "Wait for it to finish; this button comes back by itself.",
                                              help: "Run this job against the open matter now; its result is saved for review.")
                                // CS5b — the slice's working record: where this job's product is prepared, decided and issued.
                                if PersonaSlice.forJob(job.id) != nil || job.id == PersonaWorkSnapshot.investigatorJobID {
                                    Button(CaseContextText.text("slice.ui.jobs.open", "Open the case's work")) { sliceJob = job }
                                        .controlSize(.small)
                                        .help(CaseContextText.text("slice.ui.jobs.open.help", "The working record this job produces, saved with the case; its state is the line above."))
                                        .accessibilityIdentifier("jobs.slice.\(job.id)")
                                }
                                // Nine-persona audit 2026-12-30 — a job whose work product is made in a studio (reply log,
                                // screening, tracing schedule, privilege log, proof argument …): running it gives the case's
                                // shared rows; the product itself is made there, so the job leads to it.
                                if let studio = JobStudioLink.destination(for: job.id) {
                                    Button("Open \(studio.title)") { SurfaceOpener.open(studio) }
                                        .controlSize(.small)
                                        .help("This job's work product is made in \(studio.title), filled from the case.")
                                        .accessibilityIdentifier("jobs.studio.\(job.id)")
                                } else if job.id == "law.production" {
                                    Button("Open Legal production") { showProduction = true }
                                        .controlSize(.small)
                                        .help("This job's production set (Bates numbers, load files, slip sheets) is made in Legal production.")
                                        .accessibilityIdentifier("jobs.studio.\(job.id)")
                                }
                                if model.results[job.id] != nil {
                                    Button("Open result") { resultJob = job }
                                        .controlSize(.small)
                                        .help("See every row with its sources, decide and note each, correct, complete or export.")
                                }
                                // I2 — the explicit "does not apply" decision, with its reason, reversible.
                                if case .notApplicable = progress.state {
                                    Button("Applicable again") { Task { await model.markApplicable(job, actor: InvestigatorProfile.name, at: Date()) } }
                                        .controlSize(.small)
                                } else if !ran {
                                    Button("Not applicable…") { naJob = job; naReason = "" }
                                        .controlSize(.small)
                                        .help("Record that this job does not apply to this matter, with the reason. It then stops holding the phase open.")
                                }
                            }
                            // ONE action per job (owner decision 2026-08-20): open the
                            // guided Work Center workflow — gated steps, typed fields,
                            // and a numbered document per confirmed step. Replaces the
                            // separate instant-Run and Guide buttons.
                            Button {
                                if let def = WCCatalog.jobWorkflow(forJob: job) {
                                    appState.pendingWorkCenterCaseID = model.activeCaseID
                                    appState.pendingWorkCenterDefID = def.defID
                                }
                            } label: {
                                Label("Run workflow", systemImage: "list.bullet.clipboard")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Theme.brand)
                            .controlSize(.small)
                            .help("Open this job as a step-by-step guided workflow — gated steps, typed fields, and a numbered document for every step you confirm.")
                            // Analyze-tier jobs earn a direct canvas launch — decided by the
                            // Sūtra tooling catalog, not hard-coded (Step 2).
                            if let canvas = analyticCanvas(job.kind) {
                                Button { SurfaceOpener.open(canvas) } label: {
                                    Label(canvas.title, systemImage: canvas.icon).font(.caption)
                                }
                                .buttonStyle(.bordered).controlSize(.small)
                                .help("This is an analysis job — open its canvas directly (\(canvas.title)). Derived from the tooling map.")
                            }
                        }
                    }
                    .padding(12)
                    .frame(minHeight: 150, alignment: .topLeading)
                    .background(ran ? Color.green.opacity(0.05) : Color.primary.opacity(0.03),
                                in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(ran ? Color.green.opacity(0.25) : Color.primary.opacity(0.08), lineWidth: 1))
                }
            }
        }
    }
}

// MARK: - JOB-DOC — SAP-style job documentation sheet

private struct JobDocumentationDetail: View {
    let job: PersonaJob
    let personaLabel: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let doc = JobDocumentationCatalog.doc(forJob: job)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.title).font(.title3.weight(.semibold))
                    if let doc { Text("\(doc.persona) · \(doc.jobID)").font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let doc {
                        section("Purpose", systemImage: "target") {
                            Text(job.detail).font(.callout)
                        }
                        section("Workflow", systemImage: "list.number") {
                            Text(doc.workflow).font(.callout)
                        }
                        bulletSection("Required inputs", systemImage: "tray.and.arrow.down", items: doc.requiredInputs)
                        bulletSection("Methods", systemImage: "flask", items: doc.methods)
                        bulletSection("Work products", systemImage: "doc.richtext", items: doc.workProducts)
                        bulletSection("Human decisions", systemImage: "person.crop.circle.badge.checkmark", items: doc.humanDecisions)
                        // The SAP-style guardrail: what this job must NOT assert.
                        bulletSection("Must NOT conclude", systemImage: "hand.raised", items: doc.prohibitedConclusions, tint: .red)
                    } else {
                        Text(job.detail).font(.callout)
                        Text("No structured documentation is recorded for this job yet; its description above says what it does.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
        }
        .platformFrame(minWidth: 460, minHeight: 420)
    }

    @ViewBuilder
    private func section<Content: View>(_ title: String, systemImage: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage).font(.subheadline.weight(.semibold))
            content().foregroundStyle(.primary)
        }
    }

    @ViewBuilder
    private func bulletSection(_ title: String, systemImage: String, items: [String], tint: Color = .primary) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: systemImage).font(.subheadline.weight(.semibold)).foregroundStyle(tint)
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .top, spacing: 6) {
                        Text("•").foregroundStyle(tint.opacity(0.7))
                        Text(item).font(.callout)
                    }
                }
            }
        }
    }
}

// MARK: - I1: review and approve the documents coming into the case

/// What approving would add to the case, shown before anything is authorised: each new document
/// (and what it was found inside), ticked by default; what stays excluded; one confirm button that
/// names the count. Cancel includes nothing.
struct ScopeReviewSheet: View {
    let preview: CaseInclusionPreview
    let onApprove: (Set<UUID>) -> Void
    let onCancel: () -> Void
    /// IN-05 — exclude the ticked documents with a reason (nil: not offered).
    let onExclude: ((Set<UUID>, String) -> Void)?
    @State private var chosen: Set<UUID>
    @State private var excludeReason = ""

    init(preview: CaseInclusionPreview, onApprove: @escaping (Set<UUID>) -> Void, onCancel: @escaping () -> Void,
         onExclude: ((Set<UUID>, String) -> Void)? = nil) {
        self.preview = preview; self.onApprove = onApprove; self.onCancel = onCancel; self.onExclude = onExclude
        _chosen = State(initialValue: Set(preview.pending.filter { !$0.offeredFromChannel }.map(\.id)))
    }

    /// Where a pending document came from, in words.
    private func origin(_ item: PendingCaseSource) -> String {
        if item.offeredFromChannel {
            let channel = item.channel?.label ?? String(localized: "Sent to the app", bundle: L10n.bundle, comment: "Where a new document came from (no channel named).")
            return String(localized: "\(channel) — not in the workspace yet; adding it adds it to the workspace too", bundle: L10n.bundle,
                          comment: "Where a new document came from. Argument: the channel it arrived through.")
        }
        let place: String
        if item.isRoot {
            place = String(localized: "In the workspace", bundle: L10n.bundle, comment: "Where a new document is.")
        } else {
            let parent = item.parentLabel ?? String(localized: "a workspace document", bundle: L10n.bundle, comment: "Stands in for an unnamed parent document.")
            place = String(localized: "Inside \(parent) (attachment, archive member or message)", bundle: L10n.bundle, comment: "Where a new document is. Argument: the document that holds it.")
        }
        guard let channel = item.channel else { return place }
        let channelLabel = channel.label
        return String(localized: "\(place) · arrived: \(channelLabel)", bundle: L10n.bundle, comment: "Where a new document is, and the channel it arrived through.")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text("Add documents to this case").font(.title3.weight(.semibold))
                InfoPopoverButton(topic: "task-review-approve-export")   // §6.8 — document authorisation
                InfoPopoverButton(topic: "task-case-intake")   // IN-01 / IN-05 — channels, policies, exclusions
            }
            Text("The case answers only from documents in its scope. Below is what its workspace holds that the case has not decided on. Nothing is added until you confirm; what you leave unticked stays out, and excluded documents stay excluded.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                Label("\(preview.inScope) in scope now", systemImage: "checkmark.circle").font(.caption)
                if !preview.excluded.isEmpty { Label("\(preview.excluded.count) excluded (stay excluded)", systemImage: "minus.circle").font(.caption) }
                Label("\(preview.pending.count) new", systemImage: "plus.circle").font(.caption)
            }
            .foregroundStyle(.secondary)
            if preview.pending.isEmpty {
                ContentUnavailableView("Nothing new to add", systemImage: "doc.on.doc",
                                       description: Text("Every document in the workspace is already decided for this case. Add files straight into the case with “Add documents…” on the case, or add them to the workspace (Projects → Add sources…) and review again."))
                    .frame(minHeight: 160)
            } else {
                List {
                    Section("New documents — tick what to include") {
                        ForEach(preview.pending) { item in
                            Toggle(isOn: Binding(get: { chosen.contains(item.id) },
                                                 set: { on in if on { chosen.insert(item.id) } else { chosen.remove(item.id) } })) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.label).font(.callout)
                                    Text(origin(item))
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            .toggleStyle(.platformCheckbox)
                        }
                    }
                    if !preview.excluded.isEmpty {
                        Section("Excluded — stay excluded") {
                            ForEach(preview.excluded) { item in
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.label).font(.callout).foregroundStyle(.secondary)
                                    if let n = item.note { Text(n).font(.caption2).foregroundStyle(.tertiary) }
                                }
                            }
                        }
                    }
                }
                .frame(minHeight: 220, maxHeight: 360)
                HStack {
                    Button("Tick all") { chosen = Set(preview.pending.map(\.id)) }.controlSize(.small)
                    Button("Untick all") { chosen = [] }.controlSize(.small)
                    Spacer()
                }
                if let onExclude {
                    HStack {
                        TextField("Reason to exclude the ticked documents", text: $excludeReason).textFieldStyle(.roundedBorder)
                        Button("Exclude ticked") { onExclude(chosen, excludeReason) }
                            .controlSize(.small)
                            .disabled(chosen.isEmpty || excludeReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("jobs.scope.exclude")
                    }
                }
            }
            if !preview.activePolicies.isEmpty {
                let policyList = preview.activePolicies.map { "“\($0.name)”" }.joined(separator: ", ")
                Text(String(localized: "Included without this review, by trusted-source policy: \(policyList). Each inclusion names its policy in the case's log.",
                            bundle: L10n.bundle, comment: "Add documents sheet. Argument: the trusted-source policies, each in quotes."))
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Text("After adding, results and approvals saved earlier were produced over the earlier scope; run the jobs again to cover the new documents. Each inclusion is recorded in the case's log.")
                .font(.caption2).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Cancel", role: .cancel) { onCancel() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(chosen.count == 1 ? "Add 1 document to this case" : "Add \(chosen.count) documents to this case") { onApprove(chosen) }
                    .buttonStyle(.borderedProminent).tint(Theme.brand)
                    .disabled(reason: chosen.isEmpty ? "No document is ticked." : nil, remedy: "Tick the documents this case may use.")
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("jobs.scope.approve")
            }
        }
        .padding(20)
        .platformFrame(minWidth: 560, idealWidth: 640)
    }
}

#if DEBUG
#Preview("Professional Jobs") {
    PersonaJobsView()
        .environment(AppState())
        .platformFrame(width: 1040, height: 720)
}
#endif

/// Nine-persona audit 2026-12-30 — the screen where a studio job's work product is made (its contract status is `.studio`).
enum JobStudioLink {
    static func destination(for jobID: String) -> Destination? {
        guard JobContracts.contract(for: jobID)?.status == .studio else { return nil }
        switch jobID {
        case "inv.analysis", "inv.causal-analysis", "hr.root-cause", "fa.root-cause": return .reasoning
        case "law.privilege": return .privilegeStudio
        case "hr.findings-memo": return .hrStudio
        case "siu.referral-report": return .siuStudio
        default: break
        }
        switch jobID.split(separator: ".").first {
        case "fa": return .faStudio
        case "jrn": return .jnStudio
        case "res": return .rsStudio
        case "gen": return .gnStudio
        case "ind": return .inStudio
        default: return nil
        }
    }
}
