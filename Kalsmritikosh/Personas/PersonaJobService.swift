//
//  PersonaJobService.swift
//  Kalsmritikosh
//
//  #142 — the ONE live consumer of the production PersonaJobCatalog. It closes the test-only-catalog gap: a
//  real component that (1) DISCOVERS a persona from the production catalog, (2) ENUMERATES that persona's real
//  jobs, and (3) ROUTES a selected job into its REAL implementation — the already-shipped Investigator
//  services. The router is an EXPLICIT per-kind dispatch (not a uniform stub): every branch calls a real,
//  case-scoped service method and returns the real outcome. Jobs whose backing engine is not booted in this
//  build fail closed with `serviceUnavailable` — an honest signal, never a fabricated success.
//

import Foundation
import os

public actor PersonaJobService {
    private let catalog: PersonaJobCatalog

    // The REAL Investigator services this consumer routes into. Optional == not wired in this build (the job
    // enumerates but its launch fails closed). Injected from AppState's single boot.
    private let cases: InvestigationCaseRepository?
    private let answers: InvestigationAnswerService?
    private let subjectDossier: InvestigationSubjectDossierService?
    private let identityResolution: InvestigationIdentityResolutionService?
    private let analysis: InvestigationAnalysisService?
    private let reliability: InvestigationReliabilityService?
    private let contradictionGap: InvestigationContradictionGapService?
    private let custody: InvestigationCustodyService?
    private let closure: InvestigationClosureService?
    private let findings: InvestigationFindingsService?
    private let dataLab: InvestigationDataLabService?
    // #143 — the case-scoped method-engine services (shared ProfessionalMethod engine).
    private let methods: InvestigationMethodService?
    private let causal: InvestigationCausalService?
    private let linkage: InvestigationLinkageService?
    private let capa: InvestigationCAPAService?
    private let workspaceIntake: InvestigationWorkspaceIntake?
    /// §3 — shared executors: the case's evidence read under the job's access context, and the store
    /// their typed results are persisted to.
    public typealias CaseFactsLoader = @Sendable (UUID, SensitiveAccessContext) async throws -> JobEvidence?
    private let caseFacts: CaseFactsLoader?

    /// B3 — the case's evidence as the executors see it (for checks run outside a job launch, such
    /// as validating a produced file against the case's protected identifiers).
    public func evidence(caseID: UUID, access: SensitiveAccessContext) async throws -> JobEvidence? {
        try await caseFacts?(caseID, access)
    }
    private let jobResults: JobResultRepository?

    public init(catalog: PersonaJobCatalog,
                cases: InvestigationCaseRepository?,
                answers: InvestigationAnswerService?,
                subjectDossier: InvestigationSubjectDossierService?,
                identityResolution: InvestigationIdentityResolutionService?,
                analysis: InvestigationAnalysisService?,
                reliability: InvestigationReliabilityService?,
                contradictionGap: InvestigationContradictionGapService?,
                custody: InvestigationCustodyService?,
                closure: InvestigationClosureService?,
                findings: InvestigationFindingsService?,
                dataLab: InvestigationDataLabService?,
                methods: InvestigationMethodService? = nil,
                causal: InvestigationCausalService? = nil,
                linkage: InvestigationLinkageService? = nil,
                capa: InvestigationCAPAService? = nil,
                workspaceIntake: InvestigationWorkspaceIntake? = nil,
                caseFacts: CaseFactsLoader? = nil,
                jobResults: JobResultRepository? = nil) {
        self.catalog = catalog
        self.cases = cases; self.answers = answers; self.subjectDossier = subjectDossier
        self.identityResolution = identityResolution; self.analysis = analysis; self.reliability = reliability
        self.contradictionGap = contradictionGap; self.custody = custody; self.closure = closure
        self.findings = findings; self.dataLab = dataLab
        self.methods = methods; self.causal = causal; self.linkage = linkage; self.capa = capa
        self.workspaceIntake = workspaceIntake
        self.caseFacts = caseFacts
        self.jobResults = jobResults
    }

    // MARK: - Discovery

    /// Every persona present in the production catalog (discoverable). Deterministic order.
    public func personas() -> [PersonaApplicationDefinition] { catalog.allApplications }

    /// Enumerate one persona's REAL jobs. Empty if the persona is not in the production catalog (never
    /// enumerates jobs for a persona the catalog does not carry — discovery and enumeration cannot diverge).
    public func jobs(forPersona applicationID: ApplicationDefinitionID) -> [PersonaJob] {
        guard catalog.latestApplication(id: applicationID) != nil else { return [] }
        return PersonaJobCatalogComposer.jobs(forPersona: applicationID)
    }

    // MARK: - Routing (into the real implementation)

    /// Route a selected job into its persona's real service. Verifies the persona is discoverable and the job
    /// is one the persona actually declares, then dispatches by kind to the real implementation.
    @discardableResult
    public func launch(_ job: PersonaJob, context: PersonaJobLaunchContext) async throws -> PersonaJobLaunch {
        // Unified path AUTO-13 (owner 2026-11-22) — not tested yet. With a workspace to record it in, the job runs
        // as a workflow run whose step executor is the direct path below (attachments + provenance check after).
        if let workflowRunner, let ws = context.workspaceID ?? context.access?.scope.workspaceID {
            try PaidUse.require("run jobs")
            return try await workflowRunner.run(job: job, context: context, workspaceID: ws) { [self] in
                try await self.launchDirect(job, context: context)
            }
        }
        return try await launchDirect(job, context: context)
    }

    /// Unified path AUTO-13 — the old job path, now the workflow step's executor implementation.
    private var workflowRunner: PersonaJobWorkflowRunner?
    public func setWorkflowRunner(_ runner: PersonaJobWorkflowRunner?) { workflowRunner = runner }

    func launchDirect(_ job: PersonaJob, context: PersonaJobLaunchContext) async throws -> PersonaJobLaunch {
        try PaidUse.require("run jobs")
        let appID = ApplicationDefinitionID(rawValue: job.persona)
        guard catalog.latestApplication(id: appID) != nil else { throw PersonaJobError.unknownPersona(job.persona) }
        guard jobs(forPersona: appID).contains(where: { $0.id == job.id && $0.kind == job.kind }) else {
            throw PersonaJobError.unknownJob(job.id)
        }
        // §3 — a job with a shared executor produces its own typed, persisted result.
        if let executor = JobExecutorKind.assignments[job.id], let caseFacts, let jobResults {
            return try await runExecutor(executor, job: job, context: context, caseFacts: caseFacts, results: jobResults)
        }
        switch job.kind {

        case .caseIntake:
            guard let cases else { throw PersonaJobError.serviceUnavailable(.caseIntake) }
            if let ws = context.workspaceID, let title = context.title {
                // Ease fixes B — the question typed in "New case…" is the case's purpose.
                let purpose = context.question?.trimmingCharacters(in: .whitespacesAndNewlines)
                // CS2 — the case's professional context is written with it (one transaction): the one the person confirmed,
                // else this job's profession pre-filled from their preferences.
                let caseContext = context.caseContext
                    ?? CaseContextProposal.forNewWork(persona: WorkPersona(applicationID: ApplicationDefinitionID(rawValue: job.persona)))
                var c = try await cases.createCase(workspaceID: ws, title: title, purpose: (purpose?.isEmpty ?? true) ? nil : purpose,
                                                   context: caseContext, actor: context.actor, at: context.at)
                // The workspace's documents (and their attachments) come into the case's scope, each
                // inclusion recorded — without this the new case had nothing to answer from.
                var included = 0
                if let workspaceIntake {
                    (c, included) = try await workspaceIntake.includeWorkspaceSources(caseID: c.id, actor: context.actor, at: context.at)
                }
                let revision = c.revision
                let summary: String
                if included == 0 {
                    // UI journey 2026-10-30: a matter opened in an empty workspace has nothing in scope and every job blocks;
                    // the launch says so, with the way to fix it (one complete sentence, not a suffix glued on in the jobs screen).
                    summary = String(localized: "Created case \"\(title)\" (rev \(revision)) with 0 sources in scope — nothing is in scope yet: open the case in Cases and press “Add documents…” to bring files straight into it (or add them to this workspace and use “Review new documents”); until then every job will report that the case has no documents.",
                                     bundle: L10n.bundle, comment: "Jobs screen: a new case was opened with no documents. Arguments: the case title, its revision number.")
                } else {
                    summary = String(localized: "Created case \"\(title)\" (rev \(revision)) with \(included) sources in scope",
                                     bundle: L10n.bundle, comment: "Jobs screen: a new case was opened. Arguments: the case title, its revision number, the number of documents in scope.")
                }
                return PersonaJobLaunch(job: job, summary: summary, producedID: c.id)
            }
            let caseID = try requireCase(context)
            guard let record = try await cases.fetch(caseID: caseID) else { throw PersonaJobError.missingContext("case not found") }
            let caseTitle = record.caseHeader.title
            let caseStatus = record.caseHeader.status.rawValue
            let summary = String(localized: "Case \"\(caseTitle)\" — status \(caseStatus)", bundle: L10n.bundle,
                                 comment: "Jobs screen: the open case. Arguments: the case title, its status code.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID)

        case .ask:
            guard let answers else { throw PersonaJobError.serviceUnavailable(.ask) }
            let caseID = try requireCase(context)
            guard let question = context.question, let access = context.access else {
                throw PersonaJobError.missingContext("ask requires a question and an access context")
            }
            let answer = try await answers.answer(caseID: caseID, question: question, access: access)
            return try await askLaunch(job, answer: answer.verified, question: question, caseID: caseID, context: context)

        case .dataLab:
            guard let dataLab else { throw PersonaJobError.serviceUnavailable(.dataLab) }
            let caseID = try requireCase(context)
            guard let access = context.access else { throw PersonaJobError.missingContext("dataLab requires an access context") }
            let (included, withheld) = try await dataLab.eligibleSourceVersions(caseID: caseID, access: access)
            let items = included.map { PersonaWorkItem(id: $0.uuidString, title: "Eligible source", sourceVersionIDs: [$0]) }
            let includedCount = included.count
            let summary = String(localized: "Eligible sources: \(includedCount) included, \(withheld) withheld by sensitivity", bundle: L10n.bundle,
                                 comment: "Jobs screen: Data Lab sources. Arguments: sources included, sources withheld.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: items)

        case .subjectDossier:
            guard let subjectDossier else { throw PersonaJobError.serviceUnavailable(.subjectDossier) }
            let caseID = try requireCase(context)
            let subjects = try await subjectDossier.subjects(caseID: caseID)
            let items = subjects.map { PersonaWorkItem(id: $0.id.uuidString, title: $0.label, detail: "Identity \($0.identityStatus.rawValue)") }
            let subjectCount = subjects.count
            let summary = String(localized: "\(subjectCount) subjects in scope", bundle: L10n.bundle, comment: "Jobs screen: subjects in the case's scope.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: items)

        case .identityResolution:
            guard let identityResolution else { throw PersonaJobError.serviceUnavailable(.identityResolution) }
            let caseID = try requireCase(context)
            let log = try await identityResolution.decisionLog(caseID: caseID)
            let items = log.map { PersonaWorkItem(id: $0.id.uuidString, title: "Identity decision #\($0.sequence): \($0.kind.rawValue)",
                                                  detail: $0.rationale ?? "by \($0.actor)") }
            let decisionCount = log.count
            let summary = String(localized: "\(decisionCount) identity decisions recorded", bundle: L10n.bundle, comment: "Jobs screen: identity decisions in the case.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: items)

        case .analysis:
            guard let analysis else { throw PersonaJobError.serviceUnavailable(.analysis) }
            let caseID = try requireCase(context)
            let hypotheses = try await analysis.hypotheses(caseID: caseID)
            let items = hypotheses.map { PersonaWorkItem(id: $0.id.uuidString, title: $0.statement,
                                                         detail: "\($0.kind.rawValue), \($0.status.rawValue)") }
            let hypothesisCount = hypotheses.count
            let summary = String(localized: "\(hypothesisCount) lead/hypothesis items", bundle: L10n.bundle, comment: "Jobs screen: leads and hypotheses in the case.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: items)

        case .sourceReliability:
            guard let reliability else { throw PersonaJobError.serviceUnavailable(.sourceReliability) }
            let caseID = try requireCase(context)
            let schedule = try await reliability.schedule(caseID: caseID)
            let items = schedule.map { e in
                PersonaWorkItem(id: e.sourceVersionID.uuidString,
                                title: e.assessment.map { "Reliability \($0.reliability.rawValue), independence \($0.independence.rawValue)" } ?? "Not yet assessed",
                                detail: e.isSingleSource ? "Single source — corroboration needed" : e.assessment?.rationale,
                                sourceVersionIDs: [e.sourceVersionID])
            }
            let scheduleCount = schedule.count
            let summary = String(localized: "\(scheduleCount) sources on the reliability schedule", bundle: L10n.bundle, comment: "Jobs screen: sources on the case's reliability schedule.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: items)

        case .contradictionGap:
            guard let contradictionGap else { throw PersonaJobError.serviceUnavailable(.contradictionGap) }
            let caseID = try requireCase(context)
            // P3 — the job compares the case's documents by the rules first (nothing is sent: the AI look needs its estimate
            // shown and is run from the case's Contradictions screen), then lists what is in scope.
            do { try await contradictionGap.findContradictions(caseID: caseID, at: context.at) } catch {
                KalsmritikoshLog.knowledge.info("contradiction job: the case check did not run: \(String(describing: error), privacy: .public)")
            }
            let contradictions = try await contradictionGap.contradictions(caseID: caseID)
            let gaps = try await contradictionGap.gaps(caseID: caseID)
            let items = contradictions.map { c in
                PersonaWorkItem(id: c.contradiction.id.uuidString, title: "Contradiction: \(c.contradiction.description)",
                                detail: "\u{201C}\(c.contradiction.claimA)\u{201D} vs \u{201C}\(c.contradiction.claimB)\u{201D}",
                                objectIDs: [c.contradiction.evidenceA, c.contradiction.evidenceB].compactMap { $0 })
            } + gaps.map { g in
                PersonaWorkItem(id: g.gap.id.uuidString, title: "Gap: \(g.gap.description)", detail: g.gap.reason,
                                objectIDs: [g.gap.evidenceObjectID].compactMap { $0 })
            }
            let contradictionCount = contradictions.count
            let gapCount = gaps.count
            let summary = String(localized: "In scope — contradictions: \(contradictionCount), gaps: \(gapCount)", bundle: L10n.bundle,
                                 comment: "Jobs screen: contradictions and gaps found in the case. Arguments: the two counts.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: items)

        case .evidenceCustody:
            guard let custody else { throw PersonaJobError.serviceUnavailable(.evidenceCustody) }
            let caseID = try requireCase(context)
            let manifest = try await custody.manifest(caseID: caseID)
            let items = manifest.map { m in
                PersonaWorkItem(id: m.sourceVersionID.uuidString,
                                title: m.contentHash.map { "SHA-256 \($0.prefix(16))…" } ?? "No content hash",
                                detail: m.custodyEvents.map(\.kind.rawValue).joined(separator: " → "),
                                sourceVersionIDs: [m.sourceVersionID])
            }
            let manifestCount = manifest.count
            let summary = String(localized: "\(manifestCount) custody manifest entries", bundle: L10n.bundle, comment: "Jobs screen: entries in the case's custody manifest.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: items)

        case .findings:
            guard let findings else { throw PersonaJobError.serviceUnavailable(.findings) }
            let caseID = try requireCase(context)
            guard let access = context.access else { throw PersonaJobError.missingContext("findings requires an access context") }
            let f = try await findings.buildFindings(caseID: caseID, access: access, actor: context.actor, at: context.at)
            let items = f.authorizedSourceVersionIDs.map { PersonaWorkItem(id: $0.uuidString, title: "Source in the findings", sourceVersionIDs: [$0]) }
            let versionCount = f.authorizedSourceVersionIDs.count
            let summary = String(localized: "Built findings over \(versionCount) authorized source versions", bundle: L10n.bundle, comment: "Jobs screen: findings were built.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: f.run.id, items: items)

        case .closure:
            guard let closure else { throw PersonaJobError.serviceUnavailable(.closure) }
            let caseID = try requireCase(context)
            let latest = try await closure.latestClosure(caseID: caseID)
            let items = latest.map { d in
                [PersonaWorkItem(id: d.id.uuidString, title: "Closure #\(d.sequence): \(d.decision.rawValue)", detail: d.rationale)]
                    + d.unresolvedItems.enumerated().map { PersonaWorkItem(id: "\(d.id.uuidString)-open-\($0.offset)", title: "Unresolved: \($0.element)") }
            } ?? []
            let summary: String
            if let latest {
                let decision = latest.decision.rawValue
                summary = String(localized: "Latest closure decision: \(decision)", bundle: L10n.bundle, comment: "Jobs screen: the case's latest closure decision (its code).")
            } else {
                summary = String(localized: "No closure decision yet", bundle: L10n.bundle, comment: "Jobs screen: the case has no closure decision.")
            }
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: items)

        // Method-engine-backed jobs — route into the SHARED ProfessionalMethod engine (booted in production).
        // Each launch resolves the case-scoped recommended methods, proving the real engine is reachable; the
        // full run (evidence selection + validation + human review) is exercised by the persona acceptance.
        case .methods:
            guard let methods else { throw PersonaJobError.serviceUnavailable(.methods) }
            let caseID = try requireCase(context)
            let recs = try await methods.recommendedMethods(caseID: caseID)
            let methodCount = recs.count
            let summary = String(localized: "\(methodCount) professional methods available for this case", bundle: L10n.bundle, comment: "Jobs screen: methods that apply to the case.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: Self.methodItems(recs))

        case .causalAnalysis:
            guard let causal else { throw PersonaJobError.serviceUnavailable(.causalAnalysis) }
            let caseID = try requireCase(context)
            let recs = try await causal.recommendedCausalMethods(caseID: caseID)
            let methodCount = recs.count
            let summary = String(localized: "\(methodCount) causal methods available (Five Whys / Fishbone / Root-cause)", bundle: L10n.bundle, comment: "Jobs screen: causal-analysis methods that apply to the case.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: Self.methodItems(recs))

        case .linkage:
            guard let linkage else { throw PersonaJobError.serviceUnavailable(.linkage) }
            let caseID = try requireCase(context)
            let recs = try await linkage.recommendedLinkageMethods(caseID: caseID)
            let methodCount = recs.count
            let summary = String(localized: "\(methodCount) linkage methods available (Timeline / Relationship / Transaction)", bundle: L10n.bundle, comment: "Jobs screen: linkage methods that apply to the case.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: Self.methodItems(recs))

        case .capaRegister:
            guard let capa else { throw PersonaJobError.serviceUnavailable(.capaRegister) }
            let caseID = try requireCase(context)
            let recs = try await capa.recommendedCAPAMethods(caseID: caseID)
            let methodCount = recs.count
            let summary = String(localized: "\(methodCount) CAPA / effectiveness methods available", bundle: L10n.bundle, comment: "Jobs screen: CAPA methods that apply to the case.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: Self.methodItems(recs))

        case .effectivenessReview:
            guard let capa else { throw PersonaJobError.serviceUnavailable(.effectivenessReview) }
            let caseID = try requireCase(context)
            let recs = try await capa.recommendedCAPAMethods(caseID: caseID)
            let methodCount = recs.count
            let summary = String(localized: "Effectiveness review available among \(methodCount) CAPA methods", bundle: L10n.bundle, comment: "Jobs screen: CAPA methods that apply to the case.")
            return PersonaJobLaunch(job: job, summary: summary, producedID: caseID, items: Self.methodItems(recs))
        }
    }

    // MARK: - Internals

    /// Methods as rows: what each needs from the case and must be reviewed by, so the investigator
    /// can start one from the list.
    nonisolated static func methodItems(_ methods: [ProfessionalMethodDefinition]) -> [PersonaWorkItem] {
        methods.map { m in
            let needs = m.requiredInputRoles.map { String(describing: $0) }.joined(separator: ", ")
            return PersonaWorkItem(id: "\(m.id.rawValue)@\(m.version)", title: m.label,
                                   detail: String(localized: "Needs: \(needs)", bundle: L10n.bundle, comment: "A method's row: the inputs it needs from the case (a list of codes)."))
        }
    }

    private func requireCase(_ context: PersonaJobLaunchContext) throws -> UUID {
        guard let caseID = context.caseID else { throw PersonaJobError.missingContext("this job requires a caseID") }
        return caseID
    }

    // MARK: - Shared executors (§3)

    private func runExecutor(_ executor: JobExecutorKind, job: PersonaJob, context: PersonaJobLaunchContext,
                             caseFacts: CaseFactsLoader, results: JobResultRepository) async throws -> PersonaJobLaunch {
        let caseID = try requireCase(context)
        guard let access = context.access else { throw PersonaJobError.missingContext("\(job.id) requires an access context") }
        var run: JobRun
        switch executor {
        case .actionReview:
            var register: JobResultRecord?
            if let registerJob = JobExecutorKind.reviewedRegister[job.id] { register = try await results.latest(caseID: caseID, jobID: registerJob) }
            run = ActionExecutor.review(register: register)
        case .methodReadiness:
            guard let methods else { throw PersonaJobError.serviceUnavailable(.methods) }
            run = Self.methodReadiness(try await methods.recommendedMethods(caseID: caseID))
        case .configurableAnalysis:
            // inv.data-lab — the analysis the person defined on the previous result's "Analysis" row
            // (filter, grouping, total) is applied to this run; the earlier run stays in the history.
            guard let evidence = try await caseFacts(caseID, access) else { throw PersonaJobError.missingContext("the case's evidence could not be read") }
            let query = DataAnalysisQuery.from(rows: try await results.latest(caseID: caseID, jobID: job.id)?.content.rows ?? [])
            let r = ConfigurableAnalysisExecutor.run(evidence, query: query)
            run = (r.state, JobResultContent(rows: JobFields.prefill(job: job.id, rows: r.content.rows, evidence: evidence),
                                             limitations: r.content.limitations, nextActions: r.content.nextActions))
        default:
            guard let evidence = try await caseFacts(caseID, access) else { throw PersonaJobError.missingContext("the case's evidence could not be read") }
            guard let r = JobExecutorKind.run(executor, evidence) else { throw PersonaJobError.missingContext("\(job.id) has no evidence executor") }
            run = (r.state, JobResultContent(rows: JobFields.prefill(job: job.id, rows: r.content.rows, evidence: evidence),
                                             limitations: r.content.limitations, nextActions: r.content.nextActions))
        }
        if executor == .actionReview || executor == .methodReadiness {
            run = (run.state, JobResultContent(rows: JobFields.prefill(job: job.id, rows: run.content.rows, evidence: nil),
                                               limitations: run.content.limitations, nextActions: run.content.nextActions))
        }
        return try await persist(run, job: job, caseID: caseID, context: context, results: results)
    }

    /// Save a run as the job's current result and hand it back as work items.
    private func persist(_ run: JobRun, job: PersonaJob, caseID: UUID, context: PersonaJobLaunchContext,
                         results: JobResultRepository) async throws -> PersonaJobLaunch {
        let family = JobContracts.contract(for: job.id)?.family ?? .chronologyLinkage
        // CHANGE-07 (2026-12-09): a closed case's results are not replaced by a new run; the run waits as a late contribution.
        let id: UUID
        switch try await results.saveOrQueue(caseID: caseID, jobID: job.id, family: family, state: run.state, content: run.content,
                                             actor: context.actor, at: context.at) {
        case .saved(let saved): id = saved
        case .queued:
            return PersonaJobLaunch(job: job, summary: String(localized: "The case is closed, so this run did not replace its result. It waits under Case tools ▸ Closing and reopening: reopen the case and run the job again to use it.", bundle: L10n.bundle))
        }
        let items = run.content.rows.enumerated().map { i, row in
            PersonaWorkItem(id: "\(id.uuidString)#\(i)", title: [row.date, row.title].compactMap { $0 }.joined(separator: " — "),
                            detail: ([row.detail] + row.flags.map { "⚑ " + $0 }).compactMap { $0 }.joined(separator: " · ").nilIfEmpty,
                            sourceVersionIDs: row.refs.compactMap(\.sourceVersionID), objectIDs: row.refs.compactMap(\.objectID))
        }
        let state = run.state.rawValue
        let rowCount = run.content.rows.count
        let summary: String
        if run.content.limitations.isEmpty {
            summary = String(localized: "\(state): \(rowCount) rows", bundle: L10n.bundle, comment: "Jobs screen: a job's result. Arguments: the result's state code, its number of rows.")
        } else {
            let limits = run.content.limitations.joined(separator: " ")
            summary = String(localized: "\(state): \(rowCount) rows — \(limits)", bundle: L10n.bundle,
                             comment: "Jobs screen: a job's result. Arguments: the result's state code, its number of rows, its limitations (sentences).")
        }
        return PersonaJobLaunch(job: job, summary: summary, producedID: id, items: items)
    }

    /// §3 — the ask job hands back what was answered (or why it was refused) with its citations, and
    /// keeps it as the job's result when the result store is wired.
    private func askLaunch(_ job: PersonaJob, answer v: VerifiedAnswer, question: String, caseID: UUID,
                           context: PersonaJobLaunchContext) async throws -> PersonaJobLaunch {
        let text: String
        if v.refused {
            let reason = v.refusalReason ?? String(localized: "the case's documents do not support an answer", bundle: L10n.bundle, comment: "Why a question was refused (default reason).")
            text = String(localized: "Refused: \(reason)", bundle: L10n.bundle, comment: "An Ask job's result row: the question was refused. Argument: why.")
        } else {
            text = v.answerText ?? v.body
        }
        let flags: [String]
        if v.refused {
            flags = ["refused"]   // a marker read by JobCompletion, not shown as a sentence
        } else if v.contradictions.isEmpty {
            flags = []
        } else {
            let conflictCount = v.contradictions.count
            flags = [String(localized: "\(conflictCount) conflicts shown", bundle: L10n.bundle, comment: "A flag on an answer: conflicting passages shown with it.")]
        }
        var rows = [JobResultRow(title: text, detail: String(localized: "Question: \(question)", bundle: L10n.bundle, comment: "An Ask job's result row: the question asked."),
                                 flags: flags)]
        rows += v.citations.map { c in JobResultRow(title: String(c.snippet.prefix(300)), flags: ["citation"], refs: [StudioEvidenceRef(objectID: c.objectID, quote: c.snippet)]) }
        let run: JobRun = (v.refused ? .blocked : .draft,
                           JobResultContent(rows: rows, limitations: v.refused ? [String(localized: "No supporting passage in the case's authorised sources.", bundle: L10n.bundle)] : [],
                                            nextActions: [String(localized: "Read the answer against its citations; the judgement is yours.", bundle: L10n.bundle)]))
        if let jobResults { return try await persist(run, job: job, caseID: caseID, context: context, results: jobResults) }
        let answerText = String(text.prefix(160))
        let askSummary: String
        if v.refused {
            askSummary = String(localized: "Refused over the case's authorized scope: \(answerText)", bundle: L10n.bundle, comment: "Jobs screen: a question was refused. Argument: the refusal text.")
        } else {
            askSummary = String(localized: "Answered over the case's authorized scope: \(answerText)", bundle: L10n.bundle, comment: "Jobs screen: a question was answered. Argument: the answer text itself.")
        }
        return PersonaJobLaunch(job: job, summary: askSummary,
                                producedID: caseID, items: rows.enumerated().map { PersonaWorkItem(id: "\(caseID.uuidString)#\($0.offset)", title: $0.element.title,
                                                                                                    objectIDs: $0.element.refs.compactMap(\.objectID)) })
    }

    /// The case's applicable methods with what each needs and who must review it; running one is the
    /// person's choice (the run itself is saved by the method engine).
    nonisolated static func methodReadiness(_ methods: [ProfessionalMethodDefinition]) -> JobRun {
        guard !methods.isEmpty else {
            return JobText.blocked(String(localized: "No professional method applies to this case's evidence yet.", bundle: L10n.bundle),
                                   String(localized: "Add evidence to the case, or choose a method from the catalog.", bundle: L10n.bundle))
        }
        let rows = methods.map { m in
            let needs = m.requiredInputRoles.map { String(describing: $0) }.joined(separator: ", ")
            return JobResultRow(title: "\(m.label) (v\(m.version))",
                         detail: String(localized: "Needs: \(needs)", bundle: L10n.bundle, comment: "A method's row: the inputs it needs from the case (a list of codes)."),
                         flags: ["not run"], fields: ["methodID": m.id.rawValue])
        }
        return (.draft, JobResultContent(rows: rows, limitations: [String(localized: "A method's outcome exists only once it is run and reviewed; none is implied here.", bundle: L10n.bundle)],
                                         nextActions: [String(localized: "Accept the methods you ran, record inputs, steps and outcome; completing saves each as a method run in the case.", bundle: L10n.bundle)]))
    }

}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
