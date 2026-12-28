//
//  CaseFileView.swift
//  Kalsmritikosh
//
//  Investigations Made Easy — one case, intake to closure: overview (stage, triage, owner, intake,
//  conflict check, retention, close), plan & allegations (with the evidence grid and dispositions),
//  tasks & deadlines, people & interviews (statement, attestation, credibility), evidence (exhibits,
//  custody, holds, redactions, review batches), chronology & journal, and the case log with exports.
//  Every change goes through CaseFileRepository / CaseFileService and is recorded in the case log.
//

import SwiftUI
import PDFKit
import UniformTypeIdentifiers
import os

@MainActor @Observable
final class CaseFileModel {
    let caseID: UUID
    let workspaceID: UUID
    var snapshot: CaseFileSnapshot?
    var labels: [UUID: String] = [:]
    /// I4 — the document (knowledge object) each in-scope source version was read into, so a passage
    /// link made here opens the exact passage (UI journey 2026-10-30b, D-4).
    var objectByVersion: [UUID: UUID] = [:]
    /// Unified path TIME-11 (owner 2026-11-22) — not tested yet: undated chronology entries ordered by
    /// evidence only (references, thread/document order, source-version order). Never a date.
    var undatedOrder: UndatedOrder.Result?
    /// Unified path SRC-11 (owner 2026-11-22) — not tested yet: the machine artifacts among the case's documents.
    var hostArtifacts: [HostArtifactRepository.Row] = []
    /// What the case documents name and the amounts they state (each with its sentence).
    var named: StudioCaseFacts?
    /// A7 (owner 2026-12-06): the case's money, for the report.
    var money: CaseMoneyLedger?
    var error: String?
    /// §4 — what happened to the last release (exported and recorded, refused, pending record…).
    var outputNotice: String?
    /// CS6 — the receipt behind the notice of the last "Add documents…" (its files and reasons), while that notice shows.
    var addNotice: CaseAddNotice?
    var busy = false
    /// The custody manifest could not be read: reports must not present an empty custody record.
    var custodyReadFailed = false
    /// Stored evidence references that no longer resolve in this case (brief §4 repair queue).
    var unresolvedRefs: [UnresolvedCaseReference] = []
    /// N1 — cross-case deconfliction: this case's entities also seen in other cases or in no case (counts
    /// and case names only), read once per opening (it scans every case's scope) and on "Check again".
    var deconfliction: CaseDeconflictionReport?
    var deconflictionContext: CaseDeconflictionContext?
    var deconflictionError: String?
    /// A linked case person's overlap (person id → counts).
    var personOverlaps: [UUID: CaseOverlapEntity] = [:]
    /// An unlinked case person's exact matches among the case's entities (person id → choices).
    var linkChoices: [UUID: [CaseEntityCandidate]] = [:]
    /// The cases the Cases screen can open (an archived case is named, not opened).
    var openableCases: Set<UUID> = []
    var openCase: ((UUID) -> Void)?

    /// P1-A — where the person was in this case (tab, selection, filter, last source): a UI preference
    /// per case id, restored when the case or the app is reopened. Evidence and decisions stay in the ledger.
    let workspace: CaseWorkspaceHolder
    /// P0-C — the contradiction review list in the case screen.
    let review: CaseContradictionReviewModel
    /// P1-B — the case's evidence requests with their items, receipts and history.
    var requests: [EvidenceRequestFile] = []
    /// Job-result rows not yet accepted or rejected (the review queue outside contradictions).
    var resultRowsUndecided = 0
    /// How many documents the case's stored AI permission covers (nil: none stored).
    var aiPermittedDocuments: Int?
    /// Package B (P0-A display) — what this Mac could read of the case's documents (nil until loaded).
    var coverage: CaseCoverageReadout?
    /// CS4 — the case's procedure line in English (the report prints it; the same words as the gate and the certificate).
    var procedureLine: String?
    /// A section of the open tab to scroll to (the overview's counts point at the contradiction list).
    var scrollTarget: String?
    static let contradictionsAnchor = "case.contradictions.section"
    static let requestsAnchor = "case.requests.section"
    /// Gap review E05 — the record a next action opened (highlighted, its first control focused), what was opened with where
    /// to go Back to, the requests shown as a list in a stated order, and "resolved elsewhere".
    var nextFocus: CaseNextTarget?
    var nextOpened: CaseNextOpened?
    var requestFilter: CaseRequestFilter?
    var nextNotice: String?
    /// Gap review E06 — what the last repair of a file not read said, and what it changed.
    var repairNotice: String?
    var repairResult: ImportRepairOutcome?

    /// Living case map (M2) — the map workspace over the same workspace preference and the same review model.
    let map: CaseMapWorkspaceModel
    /// Ease fixes B — the case's documents that are privileged now (version, file, record or review code).
    var privileged: Set<UUID> = []
    /// Ease fixes B — the document "Mark privileged…" is being asked about.
    var markingPrivileged: CasePrivilegeRequest?

    /// Gap review E03 — whether each overview count was read: loading, updating, current, incomplete, unavailable or the
    /// previous value with its time. A count that could not be checked is never shown as zero.
    var reads = CaseGlanceReads(requests: .loading, results: .loading, references: .loading, money: .loading)
    /// Gap review E02 — the state of the names and dates the documents state (People, chronology, the report).
    var namedState: CaseReadState = .loading
    /// Gap review E02 — what `named` was read from; a different key reads it again, a restricting one hides it at once.
    private(set) var namedKey: CaseDerivedKey?
    /// Gap review E02 — each load and each derived read is numbered; an earlier one finishing last is dropped.
    private var loadGeneration = CaseReadGeneration()
    private var namedGeneration = CaseReadGeneration()
    private var glanceGeneration = CaseReadGeneration()

    init(caseID: UUID, workspaceID: UUID, defaults: UserDefaults = AppDefaults.store) {
        self.caseID = caseID; self.workspaceID = workspaceID
        let holder = CaseWorkspaceHolder(caseID: caseID, defaults: defaults)
        self.workspace = holder
        self.review = CaseContradictionReviewModel(caseID: caseID, workspace: holder)
        self.map = CaseMapWorkspaceModel(caseID: caseID, workspace: holder)
    }

    /// Whether this case shows the case map: the "Case maps" switch is on (the default) and the person has not
    /// chosen the sections for this case.
    func showsMap(previewOn: Bool) -> Bool { previewOn && workspace.state.map?.showsSections != true }

    var actor: String { InvestigatorProfile.name }

    /// LB3 — the current source version of a document in this case (nil: not in the loaded custody).
    func versionForObject(_ objectID: UUID) -> UUID? {
        objectByVersion.first { $0.value == objectID }?.key
    }

    /// LB3 — a document's name from what the case has loaded (the contradiction list or the custody labels).
    func sourceName(_ objectID: UUID) -> String? {
        review.names[objectID] ?? versionForObject(objectID).flatMap { labels[$0] }
    }

    /// The case file tab, remembered per case.
    var tab: CaseFileTab {
        get { workspace.state.tab.flatMap(CaseFileTab.init(rawValue:)) ?? .overview }
        set { workspace.state.tab = newValue.rawValue }
    }

    /// The overview's facts from what is loaded (nil until the case is read).
    var glance: CaseGlance? {
        guard let s = snapshot else { return nil }
        return CaseGlance.compute(s, contradictions: review.items, requests: requests, resultRowsUndecided: resultRowsUndecided,
                                  aiPermittedDocuments: aiPermittedDocuments, unresolvedReferences: unresolvedRefs.count,
                                  custodyReadFailed: custodyReadFailed, reads: reads)
    }

    /// Gap review E02/E03 — the reads the report states (in its own language) when it is drawn.
    var reportReads: CaseReportReads { CaseReportReads(glance: reads, named: namedState) }

    /// Gap review E02 — read the names and dates again when what they were read from changed (a document added, replaced,
    /// excluded or re-read, or a privilege decision). A change that RESTRICTS what is permitted hides the earlier result at
    /// once; an addition keeps it, marked "Updating…". A read for an older key, or finishing after a later one, is dropped.
    func refreshNamed(key: CaseDerivedKey, now: @escaping () -> Date = Date.init,
                      read: () async -> StudioCaseFacts?) async {
        if namedKey == key, namedState.isCurrent { return }   // read for exactly these versions and decisions
        let restricting = namedKey.map { key.restricts($0) } ?? false
        if restricting { named = nil; namedState = .loading } else { namedState = namedState.refreshing() }
        namedKey = key
        let gen = namedGeneration.next()
        let facts = await read()
        guard namedGeneration.isLatest(gen), namedKey == key else { return }
        if let facts {
            named = facts; namedState = .current(at: now())
        } else {
            namedState = named == nil
                ? .unavailable(reason: CaseContextText.text("case.read.named.failed", "the documents' names and dates could not be read"))
                : namedState.failed(CaseContextText.text("case.read.named.failed", "the documents' names and dates could not be read"))
        }
    }

    /// Gap review E02 — an access decision is changing: the names and dates read under the old one are not shown meanwhile.
    func hideDerivedFacts() {
        named = nil
        namedState = .loading
        namedKey = nil
        _ = namedGeneration.next()   // a read already on its way is out of date
    }

    /// Gap review E03 — "Retry" beside a count that could not be checked: the case is read again.
    func retryReads(_ app: AppState) {
        Task { await load(app) }
    }

    /// Re-read what the overview counts: requests, undecided result rows, the AI permission.
    /// Gap review E03: each read that fails says so (the earlier count stays, marked with its time; none: "couldn't check").
    func refreshGlance(_ app: AppState) async {
        let gen = glanceGeneration.next()
        // GUI walk 2026-11-18: after "Find contradictions" the glance still said "not compared yet" — it reads the case's
        // action log from the snapshot, which was not read again. The snapshot is re-read with the custody already held.
        if let svc = app.caseFiles, let held = snapshot {
            do {
                let fresh = try await svc.snapshot(caseID: caseID, custody: held.custody)
                if glanceGeneration.isLatest(gen) { snapshot = fresh }
            } catch {
                KalsmritikoshLog.app.error("Case snapshot re-read failed: \(String(describing: error), privacy: .public)")
            }
        }
        reads.requests = reads.requests.refreshing()
        reads.results = reads.results.refreshing()
        let unavailable = CaseContextText.text("case.read.notOpen", "the library isn't open yet")
        if let analysis = app.investigationAnalysis {
            do {
                let fresh = try await analysis.requestFiles(caseID: caseID)
                if glanceGeneration.isLatest(gen) { requests = fresh; reads.requests = .current(at: Date()) }
            } catch {
                KalsmritikoshLog.app.error("Case requests read failed: \(String(describing: error), privacy: .public)")
                if glanceGeneration.isLatest(gen) { reads.requests = reads.requests.failed(error.localizedDescription) }
            }
        } else {
            reads.requests = reads.requests.failed(unavailable)
        }
        if let db = app.database {
            do {
                let fresh = CaseGlance.undecidedRows(Array(try await JobResultRepository(database: db).latestByJob(caseID: caseID).values))
                if glanceGeneration.isLatest(gen) { resultRowsUndecided = fresh; reads.results = .current(at: Date()) }
            } catch {
                KalsmritikoshLog.app.error("Case results read failed: \(String(describing: error), privacy: .public)")
                if glanceGeneration.isLatest(gen) { reads.results = reads.results.failed(error.localizedDescription) }
            }
        } else {
            reads.results = reads.results.failed(unavailable)
        }
        aiPermittedDocuments = CaseReadPermissionStore.live.permission(caseID: caseID)?.documentCount
        coverage = await app.caseCoverage(caseID: caseID)
        if let procedures = app.caseProcedures {
            do { procedureLine = try await procedures.state(caseID: caseID).englishStatement } catch {
                KalsmritikoshLog.app.error("Case procedure not read: \(error.localizedDescription, privacy: .public)")
            }
        }
        if !review.loaded, let desk = app.investigationContradictionGap { await review.load(desk: desk, objects: app.objects) }
    }

    func load(_ app: AppState) async {
        guard let svc = app.caseFiles else { error = String(localized: "The library isn't open yet.", bundle: L10n.bundle); return }
        let gen = loadGeneration.next()
        await loadAutoFill(app)
        do {
            // A custody read that fails is not an empty custody record (implementation brief §6): the
            // case still opens, but the custody report refuses and every report says it is incomplete.
            var custody: [CustodyManifestEntry] = []
            var custodyFailed = false
            if let custodyService = app.investigationCustody {
                do { custody = try await custodyService.manifest(caseID: caseID) } catch {
                    custodyFailed = true
                    KalsmritikoshLog.app.error("Case custody read failed: \(String(describing: error), privacy: .public)")
                }
            } else {
                custodyFailed = true
            }
            let freshSnapshot = try await svc.snapshot(caseID: caseID, custody: custody)
            // Gap review E02: a later load was asked for (another change came in) — this one's results are out of date.
            guard loadGeneration.isLatest(gen) else { return }
            custodyReadFailed = custodyFailed
            snapshot = freshSnapshot
            labels = try await svc.file.sourceLabels(custody.map(\.sourceVersionID))
            if let objects = app.objects {
                let byObject = (try? await objects.sourceVersionsByObject(inSourceVersionIDs: Set(custody.map(\.sourceVersionID)))) ?? [:]
                var map: [UUID: UUID] = [:]
                for (object, versions) in byObject { for v in versions where map[v] == nil { map[v] = object } }
                objectByVersion = map
            }
            privileged = await app.privilegedVersions(Set(custody.map(\.sourceVersionID)))
            guard loadGeneration.isLatest(gen) else { return }
            reads.references = reads.references.refreshing()
            do {
                unresolvedRefs = try await svc.file.unresolvedReferences(caseID: caseID)
                // Checked against a custody record that could not be read: the check is incomplete, not an all-clear.
                reads.references = custodyFailed
                    ? .incomplete(at: Date(), reason: CaseContextText.text("case.read.custodyPartial", "the custody record could not be read"))
                    : .current(at: Date())
            } catch {
                KalsmritikoshLog.app.error("Case reference check failed: \(String(describing: error), privacy: .public)")
                reads.references = reads.references.failed(error.localizedDescription)
            }
            // Gap review E02: the names and dates are read again whenever the permitted versions, their readings or the
            // privilege decisions changed — not once per window.
            if let title = snapshot?.caseHeader.title {
                let key = CaseDerivedKey(versions: Set(custody.map(\.sourceVersionID)), objects: Set(objectByVersion.values), privileged: privileged)
                let choice = StudioCaseChoice(id: caseID, workspaceID: workspaceID, title: title)
                await refreshNamed(key: key) { await app.studioCaseFacts(choice, includePrivileged: false) }
            }
            reads.money = reads.money.refreshing()
            do {
                money = try await svc.file.moneyLedger(caseID: caseID)
                reads.money = .current(at: Date())
            } catch {
                KalsmritikoshLog.app.error("Case money unreadable for the report: \(String(describing: error), privacy: .public)")
                reads.money = reads.money.failed(error.localizedDescription)
            }
            guard loadGeneration.isLatest(gen) else { return }
            await loadDeconfliction(app, refresh: false)
            await refreshGlance(app)
            await computeUndatedOrder(app)
            if let db = app.database, !objectByVersion.isEmpty {
                do { hostArtifacts = try await HostArtifactRepository(database: db).hostArtifacts(objectIDs: Set(objectByVersion.values)) }
                catch { KalsmritikoshLog.app.error("Case machine artifacts unreadable: \(String(describing: error), privacy: .public)") }
            }
        } catch {
            report(error)
        }
        // Map history (owner 2026-12-10) — the case is read again after every change made here: a version when the burst of
        // changes goes quiet (none when nothing changed), and the audit chain sealed soon.
        CaseVersionScheduler.shared.noteChange(app, caseID: caseID, actor: actor)
    }

    /// Unified path TIME-11 (owner 2026-11-22) — not tested yet. Orders the chronology's undated entries by
    /// evidence and keeps the result beside the list; nothing is written and no date is produced.
    func computeUndatedOrder(_ app: AppState) async {
        let entries = (snapshot?.journal ?? []).filter { $0.kind == .chronology }
        let undated = entries.filter { $0.eventDate == nil }
        guard undated.count >= 1 else { undatedOrder = nil; return }
        var blockIDs: Set<UUID> = []
        var versionIDs: Set<UUID> = []
        func citeKey(_ e: CaseJournalEntry) -> UUID? {
            if let c = e.citations.first(where: { $0.blockID != nil }), let b = c.blockID { return b }
            if let v = e.citations.first(where: { $0.sourceVersionID != nil })?.sourceVersionID { return v }
            return e.evidenceRef.flatMap(UUID.init(uuidString:))
        }
        for e in undated {
            if let b = e.citations.first(where: { $0.blockID != nil })?.blockID { blockIDs.insert(b) }
            else if let k = citeKey(e) { versionIDs.insert(k) }
        }
        var keys: [UUID: UndatedOrder.DocumentKey] = [:]
        if let db = app.database, !(blockIDs.isEmpty && versionIDs.isEmpty) {
            do { keys = try await UndatedOrderRepository(database: db).documentKeys(blockIDs: blockIDs, versionIDs: versionIDs) }
            catch { KalsmritikoshLog.app.error("Undated order: source positions unreadable: \(String(describing: error), privacy: .public)") }
        }
        let items = undated.map { e in
            UndatedOrder.Item(id: e.id.uuidString, text: e.text, documentKey: citeKey(e).flatMap { keys[$0] })
        }
        let anchors = entries.compactMap { e in e.eventDate.map { UndatedOrder.Anchor(id: e.id.uuidString, text: e.text, date: $0) } }
        undatedOrder = UndatedOrder.order(undated: items, dated: anchors)
    }

    /// N1 — the deconfliction report (once, or again on request) and the people's links and counts.
    func loadDeconfliction(_ app: AppState, refresh: Bool) async {
        guard let db = app.database, let people = snapshot?.people else { return }
        let tool = CaseDeconfliction(database: db)
        do {
            if refresh || deconflictionContext == nil {
                let ctx = try await tool.prepare(caseID: caseID)
                deconflictionContext = ctx
                deconfliction = try await tool.report(ctx)
            }
            guard let ctx = deconflictionContext else { return }
            let overlaps = try await tool.overlaps(ctx, entityIDs: Set(people.compactMap(\.entityID)))
            var byPerson: [UUID: CaseOverlapEntity] = [:]
            var choices: [UUID: [CaseEntityCandidate]] = [:]
            for p in people {
                if let e = p.entityID {
                    if let o = overlaps[e] { byPerson[p.id] = o }
                } else {
                    let m = try await tool.matches(ctx, name: p.name, contact: p.contact)
                    let c = CaseDeconfliction.choices(byName: m.byName, byContact: m.byContact)
                    if !c.isEmpty { choices[p.id] = c }
                }
            }
            personOverlaps = byPerson
            linkChoices = choices
            deconflictionError = nil
        } catch {
            KalsmritikoshLog.app.error("Case deconfliction failed: \(String(describing: error), privacy: .public)")
            deconflictionError = String(localized: "Other cases could not be checked: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    /// N1 — the entity a newly added person is linked to: their ONE exact match in this case's documents
    /// (name, or the contact when the name matches nothing); nil when none or several match.
    func entityToLink(_ app: AppState, name: String, contact: String?) async -> UUID? {
        guard let db = app.database else { return nil }
        let tool = CaseDeconfliction(database: db)
        do {
            let ctx: CaseDeconflictionContext
            if let c = deconflictionContext { ctx = c } else { ctx = try await tool.prepare(caseID: caseID); deconflictionContext = ctx }
            return try await tool.autoLinkEntity(ctx, name: name, contact: contact)
        } catch {
            KalsmritikoshLog.app.error("Case person link lookup failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// Run a change, then reload; errors are shown and logged.
    func run(_ app: AppState, _ body: @escaping (CaseFileService) async throws -> Void) {
        guard let svc = app.caseFiles else { return }
        guard PurchaseCenter.shared.allowPaidAction("edit the case file") else { return }   // §11 — a paid action; reading and exporting never ask
        busy = true
        Task {
            defer { busy = false }
            do {
                try await body(svc)
                error = nil
            } catch {
                report(error)
            }
            await load(app)
        }
    }

    func report(_ e: Error) {
        KalsmritikoshLog.app.error("Case file: \(e.localizedDescription, privacy: .public)")
        error = e.localizedDescription
    }

    /// App Store completion §4 — the ONE way a case document leaves this screen as a file: the
    /// destination is chosen first; then `CaseOutputService` freezes the case as it is now
    /// (re-verified links, every cited source still cleared, protected identities scrubbed, banners),
    /// writes atomically, reads back and records the digest of the bytes on disk. A cancelled panel
    /// writes and records nothing; a refusal is recorded with its reason.
    /// The claim table (export language): the same door as `exportDocument`, prepared by `prepareClaimTable`.
    func exportDocument(_ app: AppState, kind: CaseOutputKind, name: String, ext: String, persona: WorkPersona?) {
        guard let outputs = app.caseOutputs else { error = String(localized: "The library isn't open yet; nothing was exported.", bundle: L10n.bundle); return }
        let panel = NSSavePanel.makeForSaving()
        panel.nameFieldStringValue = "\(name.replacingOccurrences(of: "/", with: "-")).\(ext)"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }   // cancelled: nothing written, nothing recorded
        let caseID = caseID, actor = actor
        busy = true
        Task {
            defer { busy = false }
            do {
                let pkg = try await outputs.prepareClaimTable(caseID: caseID, persona: persona, actor: actor)
                let receipt = await outputs.write(pkg, to: url)
                outputNotice = receipt.summary
                error = receipt.status == .written && receipt.recorded ? nil : receipt.summary
            } catch {
                outputNotice = nil
                report(error)
            }
            await load(app)
        }
    }

    func exportDocument(_ app: AppState, kind: CaseOutputKind, name: String, ext: String,
                        render: @escaping @Sendable (CaseFileSnapshot) -> String) {
        guard let outputs = app.caseOutputs else { error = String(localized: "The library isn't open yet; nothing was exported.", bundle: L10n.bundle); return }
        let panel = NSSavePanel.makeForSaving()
        panel.nameFieldStringValue = "\(name.replacingOccurrences(of: "/", with: "-")).\(ext)"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }   // cancelled: nothing written, nothing recorded
        let caseID = caseID, actor = actor
        busy = true
        Task {
            defer { busy = false }
            do {
                let pkg = try await outputs.prepare(caseID: caseID, kind: kind, route: .file, actor: actor, render: render)
                let receipt = await outputs.write(pkg, to: url)
                // Package B (P0-A display) — the receipt of a case report says what the app could read.
                outputNotice = receipt.summary + (kind == .caseFileReport ? (coverage.map { " Coverage at export: \($0.summaryLine)." } ?? "") : "")
                error = receipt.status == .written && receipt.recorded ? nil : receipt.summary
            } catch {
                outputNotice = nil
                report(error)
            }
            await load(app)
        }
    }

    /// Ease fixes B — the case file report as PDF or Word, through the same door: the destination first; then the case is
    /// frozen, revalidated and protected (`prepareReportDocument`), drawn, checked again for protected names at write
    /// (`writeRechecked`), written atomically, read back as that format and recorded. A cancelled panel records nothing.
    /// L3 (owner 2026-12-06) — the report is prepared and shown first ("Preview before saving"); the person saves it
    /// from the preview. Preparing records nothing; the write re-checks everything again at release.
    /// CS5 §7 — every report issuance first asks for its recipient, language, template and paper (`CaseIssueSheet`), with
    /// the defaults resolved from the deliverable and the case; the frozen values go into the renderer.
    func exportReportDocument(_ app: AppState, format: CaseReportDocumentFormat, name: String,
                              deliverable: CaseDeliverable = .caseFileReport,
                              render: @escaping @Sendable (CaseFileSnapshot) -> String) {
        issueRequest = CaseIssueRequest(format: format, name: name, deliverable: deliverable, render: render)
    }

    /// The report waiting for its issue details (nil: none).
    var issueRequest: CaseIssueRequest?

    /// Prepare the report with the person's issue choices (then preview it; nothing is recorded until Save…).
    func issueReport(_ app: AppState, _ request: CaseIssueRequest, choice: CaseIssuanceChoice) {
        guard let outputs = app.caseOutputs else { error = String(localized: "The library isn't open yet; nothing was exported.", bundle: L10n.bundle); return }
        let caseID = caseID, actor = actor
        busy = true
        Task {
            defer { busy = false }
            do {
                let issuance = try await outputs.resolveIssuance(caseID: caseID, deliverable: request.deliverable, choice: choice,
                                                                 interface: InterfaceLanguage.running, exportPreference: InterfaceLanguage.exportLanguage())
                let pkg = try await outputs.prepareReportDocument(caseID: caseID, format: request.format, actor: actor, issuance: issuance, render: request.render)
                issueRequest = nil
                reportPreview = CaseReportPreview(package: pkg, format: request.format, name: request.name)
            } catch {
                report(error)
            }
        }
    }

    /// The report being previewed (nil: none).
    var reportPreview: CaseReportPreview?

    /// Save the previewed report: choose where, then the same re-checked write as before.
    func saveReportPreview(_ app: AppState) {
        guard let preview = reportPreview else { return }
        guard let outputs = app.caseOutputs else { error = String(localized: "The library isn't open yet; nothing was exported.", bundle: L10n.bundle); return }
        let panel = NSSavePanel.makeForSaving()
        panel.nameFieldStringValue = "\(preview.name.replacingOccurrences(of: "/", with: "-")).\(preview.format.fileExtension)"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }   // still previewing; nothing recorded
        reportPreview = nil
        let pkg = preview.package
        busy = true
        Task {
            defer { busy = false }
            let receipt = await outputs.writeRechecked(pkg, to: url)
            outputNotice = receipt.summary + (coverage.map { " Coverage at export: \($0.summaryLine)." } ?? "")
            error = receipt.status == .written && receipt.recorded ? nil : receipt.summary
            await load(app)
        }
    }

    /// Ease fixes B — "Add documents…": pick files; they are read, join the case's workspace and are included in the case
    /// in one step, through the intake contracts (batch receipt, intake record, the person's decision; not-read files are
    /// admitted as not read). The notice is the receipt.
    func addDocuments(_ app: AppState) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true   // R6: a folder adds every file inside it
        panel.allowsMultipleSelection = true
        panel.message = String(localized: "Choose the documents or folders to add to this case.", bundle: L10n.bundle)
        panel.prompt = "Add to case"
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }   // cancelled: nothing read, nothing recorded
        addDocuments(app, urls: panel.urls)
    }

    /// R6 — the same add for files and folders dropped on the case.
    func addDocuments(_ app: AppState, urls: [URL]) {
        guard !urls.isEmpty else { return }
        let caseID = caseID, actor = actor
        busy = true
        Task {
            defer { busy = false }
            switch await app.addDocumentsToCase(caseID: caseID, urls: urls, actor: actor) {
            case .success(let receipt):
                // CS6 — the counts stay in view; the files and reasons are behind "Which files, and why…".
                outputNotice = receipt.shortSummary
                error = nil
                // Owner 2026-12-06: the case's "Auto-fill after every new document" switch.
                if AppState.autoFillsOnNewDocuments(caseID: caseID) {
                    switch await app.autoFillCase(caseID: caseID, actor: actor, trigger: "newDocuments") {
                    case .success(let filled): outputNotice = receipt.shortSummary + ". " + filled.summary
                    case .failure(let why): error = why.reason
                    }
                }
                if let n = outputNotice { addNotice = CaseAddNotice(text: n, receipt: receipt) }
            case .failure(let why):
                error = why.reason
            }
            await load(app)
        }
    }

    // MARK: Auto-fill (owner 2026-12-06)

    /// The case's auto-fill runs and the items still marked "not reviewed" (read on load).
    var autoFillRuns: [CaseAutoFillRun] = []
    var autoFillItems: [CaseAutoFillItem] = []

    func loadAutoFill(_ app: AppState) async {
        guard let db = app.database else { return }
        let repo = CaseAutoFillRepository(database: db)
        do {
            autoFillRuns = try await repo.runs(caseID: caseID)
            autoFillItems = try await repo.items(caseID: caseID)
        } catch {
            KalsmritikoshLog.ui.error("Auto-fill runs unreadable: \(String(describing: error), privacy: .public)")
        }
    }

    /// "Auto-fill this case": everything found in the case's documents goes where it belongs, each item marked.
    func autoFill(_ app: AppState) {
        let caseID = caseID, actor = actor
        busy = true
        Task {
            defer { busy = false }
            switch await app.autoFillCase(caseID: caseID, actor: actor) {
            case .success(let receipt): outputNotice = receipt.summary; error = nil
            case .failure(let why): error = why.reason
            }
            await load(app)
        }
    }

    func undoAutoFill(_ app: AppState, run: CaseAutoFillRun) {
        let caseID = caseID, actor = actor
        busy = true
        Task {
            defer { busy = false }
            switch await app.undoAutoFill(caseID: caseID, runID: run.id, actor: actor) {
            case .success(let n): outputNotice = String(localized: "Auto-fill undone: \(n) records withdrawn (each kept in the case history with the reason); accepted items stay."); error = nil
            case .failure(let why): error = why.reason
            }
            await load(app)
        }
    }

    /// Accept auto-filled items: they lose the "not reviewed" mark (set once; the person who accepted is recorded).
    func acceptAutoFill(_ app: AppState, items: [CaseAutoFillItem]) {
        guard let db = app.database, !items.isEmpty else { return }
        let caseID = caseID, actor = actor
        Task {
            do {
                try await CaseAutoFillRepository(database: db).accept(caseID: caseID, itemIDs: items.map(\.id), by: actor)
                outputNotice = String(localized: "Accepted \(items.count) auto-filled items.")
            } catch {
                KalsmritikoshLog.ui.error("Auto-fill accept failed: \(String(describing: error), privacy: .public)")
                self.error = error.localizedDescription
            }
            await load(app)
        }
    }

    /// Ease fixes B — "Mark privileged…" confirmed: the register records the mark with the reason; the case log says so.
    func markPrivileged(_ app: AppState, _ request: CasePrivilegeRequest, name: String, reason: String) {
        markingPrivileged = nil
        // Gap review E02: what was read from the case's documents is hidden at once; it is read again under the new decision.
        hideDerivedFacts()
        let caseID = caseID
        busy = true
        Task {
            defer { busy = false }
            if let why = await app.markDocumentPrivileged(caseID: caseID, sourceVersionID: request.sourceVersionID, documentName: request.name,
                                                          reason: reason, actor: name) {
                error = why
            } else {
                error = nil
                outputNotice = String(localized: "“\(request.name)” is marked privileged. Exports that cite it are refused until the mark is withdrawn.", bundle: L10n.bundle)
            }
            await load(app)
        }
    }

    /// The same door for free text drafted on this screen (a preservation notice).
    func exportText(_ app: AppState, kind: CaseOutputKind, name: String, ext: String, text: String) {
        guard let outputs = app.caseOutputs else { error = String(localized: "The library isn't open yet; nothing was exported.", bundle: L10n.bundle); return }
        let panel = NSSavePanel.makeForSaving()
        panel.nameFieldStringValue = "\(name.replacingOccurrences(of: "/", with: "-")).\(ext)"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let caseID = caseID, actor = actor
        busy = true
        Task {
            defer { busy = false }
            do {
                let pkg = try await outputs.prepareText(caseID: caseID, kind: kind, route: .file, actor: actor, citations: [], text: text)
                let receipt = await outputs.write(pkg, to: url)
                outputNotice = receipt.summary
                error = receipt.status == .written && receipt.recorded ? nil : receipt.summary
            } catch {
                outputNotice = nil
                report(error)
            }
            await load(app)
        }
    }

    /// Evidence the person can point at: exhibits first, then every source in scope.
    var evidenceChoices: [(ref: String, label: String)] {
        guard let s = snapshot else { return [] }
        let exhibits = s.exhibits.filter { $0.withdrawnAt == nil }.map { ($0.sourceRef ?? "exhibit:\($0.number)", "\($0.number) — \($0.description)") }
        let taken = Set(exhibits.map(\.0))
        let sources = s.custody.map { ($0.sourceVersionID.uuidString, labels[$0.sourceVersionID] ?? "Source \($0.sourceVersionID.uuidString.prefix(8))") }
            .filter { !taken.contains($0.0) }
        return exhibits + sources
    }

    func label(for ref: String?) -> String {
        guard let ref else { return "—" }
        if let e = snapshot?.exhibits.first(where: { $0.sourceRef == ref || "exhibit:\($0.number)" == ref }) { return "\(e.number) — \(e.description)" }
        if let id = UUID(uuidString: ref), let l = labels[id] { return l }
        return ref
    }
}

enum CaseFileTab: String, CaseIterable, Identifiable {
    case overview = "Overview", plan = "Plan & allegations", tasks = "Tasks", people = "People & interviews"
    case evidence = "Evidence", chronology = "Chronology & notes", log = "Log & exports"
    var id: String { rawValue }
    /// Owner 2026-12-07 — the tab's name in the case's persona words (the stored value stays the raw one).
    func title(_ lang: PersonaLanguage) -> String {
        switch self {
        case .plan: return lang.planTab
        case .people: return lang.peopleTab
        case .overview: return String(localized: "case.tab.overview", defaultValue: "Overview", table: "Shell", bundle: L10n.bundle, comment: "Tab of a case.")
        case .tasks: return String(localized: "case.tab.tasks", defaultValue: "Tasks", table: "Shell", bundle: L10n.bundle, comment: "Tab of a case.")
        case .evidence: return String(localized: "case.tab.evidence", defaultValue: "Evidence", table: "Shell", bundle: L10n.bundle, comment: "Tab of a case.")
        case .chronology: return String(localized: "case.tab.chronology", defaultValue: "Chronology & notes", table: "Shell", bundle: L10n.bundle, comment: "Tab of a case.")
        case .log: return String(localized: "case.tab.log", defaultValue: "Log & exports", table: "Shell", bundle: L10n.bundle, comment: "Tab of a case.")
        }
    }
    var icon: String {
        switch self {
        case .overview: return "doc.text.magnifyingglass"
        case .plan: return "list.bullet.clipboard"
        case .tasks: return "checklist"
        case .people: return "person.2"
        case .evidence: return "archivebox"
        case .chronology: return "calendar.day.timeline.left"
        case .log: return "square.and.arrow.up"
        }
    }
}

public struct CaseFileView: View {
    @Environment(AppState.self) private var appState
    @State private var model: CaseFileModel
    @State private var returnSource: CitationOpenTarget?
    #if !os(macOS)
    /// iPhone and iPad: "Add documents…" opens the system's file picker (Files, iCloud Drive and other providers).
    @State private var pickingDocuments = false
    #endif
    @State private var returnPassage: OpenedSource?
    /// M5 — the "Search case evidence" panel (this case's documents only).
    @State private var searchingEvidence = false
    /// L2 (owner 2026-12-06): the case's question asked over the case, without leaving it.
    @State private var askingHere = false
    /// Gap review E01 — the question typed in the Ask sheet, carried to "Open in Search" with this case.
    @State private var askDraft = ""
    /// Living case map — the reversible "Case maps" switch (on by default since 2026-11-15; a person's OFF is kept).
    @AppStorage(CaseMapPreview.key, store: AppDefaults.store) private var mapPreview = CaseMapPreview.defaultOn
    /// Case toolbar 2026-12-20 — the map's 2D / 3D Orbit drawing, chosen in the window toolbar (the same preference the 3D
    /// map region reads).
    @AppStorage(SpatialMapFeature.modeKey) private var spatialMode = SpatialMapFeature.Mode.flat.rawValue
    /// The Case menu's sheets (Change professional context…, its history, Procedure…).
    @State private var changingContext = false
    @State private var showingContextHistory = false
    @State private var showingProcedure = false
    let onBack: () -> Void

    /// `openCase` opens another case from this one (N1 deconfliction); `openableCases` are those it can open.
    public init(caseID: UUID, workspaceID: UUID, openableCases: Set<UUID> = [], openCase: ((UUID) -> Void)? = nil,
                onBack: @escaping () -> Void) {
        let model = CaseFileModel(caseID: caseID, workspaceID: workspaceID)
        model.openableCases = openableCases
        model.openCase = openCase
        _model = State(initialValue: model)
        self.onBack = onBack
    }

    /// CS6 — the case window over a model already read (the off-screen pictures of the whole workspace: header, map,
    /// details and footer together, at the recorded window size).
    init(model: CaseFileModel, onBack: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.onBack = onBack
    }

    /// The words of this case's persona (the list's name, the stage, the case's own buttons).
    private var caseWords: ShellWords { ShellWords.for(WorkProfile.persona(forCase: model.caseID, AppDefaults.store)) }

    /// The case map here: the person's choice on the Mac and iPad; never on iPhone, whose screen is too small for the map
    /// and its toolbar — the case opens in its sections there (on iPhone the map's header, tabs and toolbar were cut at
    /// both edges, 2026-12-28).
    private var showsMapHere: Bool { !PlatformDevice.isPhone && model.showsMap(previewOn: mapPreview) }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            #if os(macOS)
            wideHeader
            #else
            if PlatformDevice.isPhone { phoneHeader } else { wideHeader }
            #endif
            // CS2 (owner 2026-12-10) — the case's own professional context, from the ledger, compactly.
            // CS4 (owner 2026-12-10) — the case's procedure: the pilot pack it follows, or the general workflow and why.
            // CS6 (Deep Engineering §8.1) — one line: the context names the procedure. Case toolbar 2026-12-20: Change…,
            // History and Procedure… are items of the Case menu; the line keeps the context, the procedure's icon and any
            // "Decision needed".
            PlatformButtonRow(alignment: .firstTextBaseline, spacing: 12) {   // iPhone: one under the other
                CaseContextStrip(caseID: model.caseID, showsActions: false)
                CaseProcedureLine(caseID: model.caseID, compact: true, showsOpenButton: false)
                    .layoutPriority(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 10)
            if !showsMapHere {
                Picker("Section", selection: Binding(get: { model.tab }, set: { model.tab = $0 })) {
                    ForEach(CaseFileTab.allCases) { Label($0.title(PersonaLanguage.for(WorkProfile.persona(forCase: model.caseID))), systemImage: $0.icon).tag($0) }
                }
                .modifier(CaseSectionPickerStyle())
                .labelsHidden()
                .padding(.horizontal, 20)
                .accessibilityIdentifier("case.section")
            }
            if let e = model.error {
                Text(e).foregroundStyle(.red).font(.callout).padding(.horizontal, 20).padding(.top, 8)
                    .accessibilityIdentifier("case.output.error")
            } else if let n = model.outputNotice {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(n).foregroundStyle(.secondary).font(.callout).lineLimit(3).help(n)
                        .accessibilityIdentifier("case.output.notice")
                    // CS6 — the unreadable-file count stays visible; the names and reasons are one accessible action away.
                    if let d = model.addNotice, d.text == n, d.receipt.hasDetails { CaseAddNoticeDetailsButton(receipt: d.receipt, model: model) }
                }
                .padding(.horizontal, 20).padding(.top, 8)
            }
            Divider().padding(.top, 10)
            if !showsMapHere { CaseNextActionBar(model: model) }
            if showsMapHere, let s = model.snapshot {
                // GUI walk 2026-11-13 D2 — pinned to the space it is given. Unpinned, the map workspace (no scroll view
                // of its own) reported the height its wrapping text needs at the split view's narrow sizing probe —
                // about 2,800 pt — and the window drew the header, strip and inspector outside itself.
                CaseMapWorkspaceView.pinned(model: model, s: s)
            } else if let s = model.snapshot {
                // UI walk 2026-11-06: typing in a field made the page wider than the window and pushed the
                // sidebar off-screen (the macOS 26 split view takes its detail's ideal width). The page is
                // pinned to the width it is given: the GeometryReader passes no ideal width upwards, and
                // the content is laid out at that width at most.
                GeometryReader { geo in
                    ScrollViewReader { proxy in
                        ScrollView {
                            Group {
                                switch model.tab {
                                case .overview: CaseOverviewTab(model: model, s: s)
                                case .plan: CasePlanTab(model: model, s: s)
                                case .tasks: CaseTasksTab(model: model, s: s)
                                case .people: CasePeopleTab(model: model, s: s)
                                case .evidence: CaseEvidenceTab(model: model, s: s)
                                case .chronology: CaseChronologyTab(model: model, s: s)
                                case .log: CaseLogTab(model: model, s: s)
                                }
                            }
                            .padding(20)
                            .frame(maxWidth: 980, alignment: .leading)
                            .frame(width: max(0, geo.size.width))
                        }
                        .onChange(of: model.scrollTarget) { _, target in
                            guard let target else { return }
                            withAnimation { proxy.scrollTo(target, anchor: .top) }
                            model.scrollTarget = nil
                        }
                        .onAppear {
                            // Gap review E05 — opened from the map: the sections appear with the record to scroll to.
                            guard let target = model.scrollTarget else { return }
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(150))
                                withAnimation { proxy.scrollTo(target, anchor: .top) }
                                model.scrollTarget = nil
                            }
                        }
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .environment(model)
        .toolbar { caseToolbar }
        .sheet(isPresented: $changingContext) {
            CaseContextChangeSheet(caseID: model.caseID) { changingContext = false }.environment(appState)
        }
        .sheet(isPresented: $showingContextHistory) {
            CaseContextHistorySheet(caseID: model.caseID) { showingContextHistory = false }.environment(appState)
        }
        .sheet(isPresented: $showingProcedure) {
            CaseProcedurePanel(caseID: model.caseID) { showingProcedure = false }.environment(appState)
        }
        .task {
            await model.load(appState)
            try? await appState.caseFiles?.file.logAction(caseID: model.caseID, action: "viewed", detail: nil, actor: model.actor)
            // ALCOA ALC-11 — the content-free view log; an original opened while the case is open is logged against it.
            appState.accessCaseID = model.caseID
            await CaseAccessLog.note(appState.database, caseID: model.caseID, kind: .caseOpened, actor: model.actor)
        }
        .onDisappear { if appState.accessCaseID == model.caseID { appState.accessCaseID = nil } }
        .sheet(item: $returnSource) { target in CitationSourceSheet(target: target) { returnSource = nil } }
        .sheet(isPresented: $searchingEvidence) {
            CaseSearchPanel(caseID: model.caseID, actor: model.actor, closed: model.snapshot?.caseHeader.status == .closed,
                            seed: Binding(get: { model.map.searchSeed }, set: { model.map.searchSeed = $0 }),
                            showOnMap: CaseMapPreview.isEnabled(AppDefaults.store) ? { object in
                                // MAP-01 — the search hit carries its selection into the map: the document is revealed there.
                                searchingEvidence = false
                                var m = model.workspace.state.map ?? CaseMapWorkspaceMemory()
                                m.showsSections = false
                                model.workspace.state.map = m
                                // Deep dive batch 5 — before the map's first read the reveal waits for it (not "not on the map").
                                model.map.showDocumentOnMap(object: object)
                            } : nil) { searchingEvidence = false }
        }
        .onChange(of: model.map.searchEvidenceRequested) { _, asked in
            if asked { searchingEvidence = true; model.map.searchEvidenceRequested = false }
        }
        .sheet(item: $returnPassage) { opened in CitedPassageSheet(opened: opened) { returnPassage = nil } }
        .sheet(item: Binding(get: { model.markingPrivileged }, set: { model.markingPrivileged = $0 })) { request in
            MarkPrivilegedSheet(request: request, defaultName: model.actor,
                                onConfirm: { name, reason in model.markPrivileged(appState, request, name: name, reason: reason) },
                                onCancel: { model.markingPrivileged = nil })
        }
        .sheet(isPresented: $askingHere) {
            if let s = model.snapshot {
                VStack(spacing: 0) {
                    HStack {
                        Text("Ask about “\(s.caseHeader.title)”").font(.headline)
                        Spacer()
                        Button("Open in Search") {
                            // Gap review E01: Search opens on THIS case with the question typed here (never the library).
                            appState.pendingSearchHandoff = SearchHandoff(caseID: s.caseHeader.id, query: askDraft, mode: .ask)
                            askingHere = false
                            SurfaceOpener.open(.ask)
                        }
                            .help("Opens Search ▸ Ask a question on this case, on the full screen.")
                        Button("Done") { askingHere = false }.keyboardShortcut(.cancelAction)
                            .accessibilityIdentifier("case.ask.done")
                    }
                    .padding(12)
                    Divider()
                    AskView(caseScope: AskCaseScope(caseID: s.caseHeader.id, workspaceID: s.caseHeader.workspaceID, title: s.caseHeader.title),
                            onDraftChange: { askDraft = $0 })
                }
                .platformFrame(minWidth: 880, idealWidth: 980, minHeight: 640, idealHeight: 760)
                // GUI walk 2026-12-15: the case's permission sheet (and the other permission sheets) over this panel — the
                // window root cannot show a sheet while this one is up, so the question would wait for an answer forever.
                .modifier(ConsentSheets(nested: true))
            }
        }
        // CS5 §7: recipient, language, template and paper are chosen before the report is drawn.
        .sheet(item: Binding(get: { model.issueRequest }, set: { model.issueRequest = $0 })) { request in
            CaseIssueSheet(request: request, caseID: model.caseID, onIssue: { model.issueReport(appState, request, choice: $0) },
                           onCancel: { model.issueRequest = nil })
        }
        // L3: the report is previewed before it is saved.
        .sheet(item: Binding(get: { model.reportPreview }, set: { model.reportPreview = $0 })) { preview in
            CaseReportPreviewSheet(preview: preview, onSave: { model.saveReportPreview(appState) }, onCancel: { model.reportPreview = nil })
        }
        // R6 (owner 2026-12-06): files and folders dropped on the case are added to it, as "Add documents…" adds them.
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            model.addDocuments(appState, urls: files)
            return true
        }
    }

    /// The case's header on the Mac and iPad: one row (unchanged).
    private var wideHeader: some View {
        HStack(spacing: 12) {
            // Persona walk 2026-12-07 — back to the list under the name the sidebar gives it ("Matters", "My files").
            Button(action: onBack) { Label(ShellWords.for(WorkProfile.persona(forCase: model.caseID, AppDefaults.store)).casesTitle, systemImage: "chevron.left") }
                .buttonStyle(.borderless)
                // Deep dive batch 5 — ⌘[ is the window's Back through visited places (it was bound twice); the case
                // list is ⌥⌘[ (⌘↑ would take "go to the start" from the case's text fields).
                .keyboardShortcut("[", modifiers: [.command, .option])
                .help("Back to the list of cases (⌥⌘[)")
                // The Case maps switch is a person's preference: when it changes, the log says so (no case content).
                .onChange(of: mapPreview, initial: true) { _, on in
                    KalsmritikoshLog.app.notice("Case maps: \(on ? "on" : "off", privacy: .public)")
                }
            if let s = model.snapshot {
                // CS6 (Deep Engineering §8.1) — the one case title and status of the case workspace (the map no longer repeats them).
                Text(s.caseHeader.title).font(.title3.bold()).lineLimit(1)
                    .help(s.caseHeader.title)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("case.title")
                StageChip(stage: s.caseHeader.status == .closed ? .closed : s.profile.stage, words: caseWords)
                    .fixedSize()
            }
            Spacer(minLength: 8)
            if model.busy { ProgressView().controlSize(.small) }
            // Case toolbar 2026-12-20 (owner: group the case's actions the way Apple apps do) — the three everyday
            // actions stay visible as one compact group beside the case's name; the rest are in the Case and Tools
            // menus. How the case is shown (Case map / Case sections, 2D / 3D Orbit / List / Table / Timeline), search,
            // saved views and the inspector switch are in the window toolbar (`caseToolbar`).
            ViewThatFits(in: .horizontal) {
                primaryActions(iconOnly: false)
                primaryActions(iconOnly: true)
            }
            // The actions keep their words first; the title (also the window's title) is shortened before them.
            .layoutPriority(1)
            caseMenu
            if showsMapHere { toolsMenu }
        }
        .padding(.horizontal, 20).padding(.top, 12)
    }

    #if !os(macOS)
    /// iPhone: the back button and the Case menu on one row, the case's name and stage below, its everyday actions as icons.
    private var phoneHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Button(action: onBack) { Label(caseWords.casesTitle, systemImage: "chevron.left") }
                    .buttonStyle(.borderless)
                Spacer(minLength: 8)
                if model.busy { ProgressView().controlSize(.small) }
                caseMenu
            }
            if let s = model.snapshot {
                HStack(spacing: 8) {
                    Text(s.caseHeader.title).font(.title3.bold()).lineLimit(2)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("case.title")
                    StageChip(stage: s.caseHeader.status == .closed ? .closed : s.profile.stage, words: caseWords)
                        .fixedSize()
                }
            }
            primaryActions(iconOnly: true)
        }
        .padding(.horizontal, 20).padding(.top, 12)
    }
    #endif

    // MARK: Case toolbar 2026-12-20 — the window toolbar, the primary group and the menus

    /// Add documents…, Auto-fill this case and Ask about this case: the case's everyday actions, always visible. In a narrow
    /// window they keep their icons (VoiceOver and the help still say their words).
    private func primaryActions(iconOnly: Bool) -> some View {
        HStack(spacing: 8) {
            // Ease fixes B — files straight into this case, in one step, through the intake contracts.
            Button {
                #if os(macOS)
                model.addDocuments(appState)
                #else
                pickingDocuments = true
                #endif
            } label: { Label("Add documents…", systemImage: "doc.badge.plus") }
                .disabled(model.busy)
                .caseMapControlHelp("Add documents…")
                .accessibilityIdentifier("case.addDocuments")
                #if !os(macOS)
                // The same add as the Mac's panel and drag-and-drop: files or folders, several at once.
                .fileImporter(isPresented: $pickingDocuments, allowedContentTypes: [.item, .folder],
                              allowsMultipleSelection: true) { result in
                    if case .success(let urls) = result, !urls.isEmpty { model.addDocuments(appState, urls: urls) }
                }
                #endif
            #if !os(macOS)
            CaseScanButton(addScan: { url in model.addDocuments(appState, urls: [url]) },
                           reportProblem: { model.error = $0 })
                .disabled(model.busy)
            #endif
            // Owner 2026-12-06: everything found in the case's documents goes where it belongs in one press.
            // Persona walk follow-up 2026-12-08 — the case's actions in the persona's word ("Auto-fill this matter",
            // "Ask about my file"); Help names the investigator's ones and says them so too.
            Button { model.autoFill(appState) } label: { Label(caseWords.autoFillLabel, systemImage: "wand.and.stars") }
                .disabled(model.busy)
                .caseMapControlHelp("Auto-fill this case")
                .accessibilityIdentifier("case.autoFill")
            // Navigation merge (scope §3): Ask lives in the case's context. L2 (owner 2026-12-06): it opens over the
            // case, scoped to it, so the map stays where it was; "Open in Search" there gives the full screen.
            Button { askingHere = true } label: { Label(caseWords.askCaseLabel, systemImage: "bubble.left.and.text.bubble.right") }
                .help("Asks a question about this case without leaving it: answers come only from this case's documents, each with its source.")
                .accessibilityIdentifier("case.ask.open")
        }
        .labelStyle(CaseToolbarLabelStyle(iconOnly: iconOnly))
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .fixedSize()
    }

    /// The Case menu: the case's own records and settings, each one step away (nothing removed from the case).
    private var caseMenu: some View {
        let resolution = CaseContextBook.shared.resolution(for: model.caseID)
        return Menu {
            // P1-A — the source last opened in this case, one click away after a relaunch too.
            if let last = model.workspace.state.lastSource {
                Button { reopen(last) } label: {
                    Label("Return to the last source" + (model.sourceName(last.objectID).map { " — \($0)" } ?? ""), systemImage: "arrow.uturn.backward.circle")
                }
                .accessibilityIdentifier("case.returnToSource")
                Divider()
            }
            // CS2 — the case's professional context: change (or confirm, for a case opened before contexts were kept) and
            // its history.
            Button { changingContext = true } label: {
                Label(resolution?.isLegacy == true ? "Confirm professional context…" : "Change professional context…", systemImage: "briefcase")
            }
            .disabled(resolution == nil)
            .help(resolution?.isLegacy == true
                  ? "This case was opened before the app kept each case's professional context. Confirm its profession, assignment and country once; nothing else changes."
                  : "Change this case's profession, assignment, country or procedure. You see what it affects first, and the change is recorded with your reason.")
            .accessibilityIdentifier("caseContext.change")
            Button { showingContextHistory = true } label: { Label("Professional context history", systemImage: "clock") }
                .help("Every professional context this case has had, with who recorded it, when and why.")
                .accessibilityIdentifier("caseContext.history")
            // CS4 — the case's procedure: its rules, and the records and dates it keeps.
            Button { showingProcedure = true } label: { Label(CaseContextText.text("procedure.open", "Procedure…"), systemImage: "list.bullet.rectangle") }
                .help(CaseContextText.text("procedure.open.help", "The case's procedure: its rules, and the records and dates it keeps."))
                .accessibilityIdentifier("caseProcedure.open")
            Divider()
            // A10 walk (2026-12-22): in a window narrower than about 1,400 points the toolbar drops its "Case map | Case
            // sections" switch, and after Add documents the case shows its sections with no visible way back to the map.
            // The same choice lives here, reachable at every width.
            if mapPreview, !PlatformDevice.isPhone {   // iPhone: the case is shown in its sections only
                Button { showSections(false) } label: { Label("Show the case map", systemImage: "point.3.connected.trianglepath.dotted") }
                    .disabled(model.showsMap(previewOn: true))
                    .help("Shows this case as its map of questions, evidence and decisions. Nothing in the case changes.")
                    .accessibilityIdentifier("case.menu.showMap")
                Button { showSections(true) } label: { Label("Show the case sections", systemImage: "rectangle.split.3x1") }
                    .disabled(!model.showsMap(previewOn: true))
                    .help("Shows this case as its sections (overview, plan, tasks, people, evidence, chronology, log). Nothing in the case changes.")
                    .accessibilityIdentifier("case.menu.showSections")
            }
            // Living case map — the reversible "Case maps" switch for every case (on by default since 2026-11-15).
            if !PlatformDevice.isPhone {
            Toggle("Case maps", isOn: $mapPreview)
                .help("Shows each case as a map of its questions, evidence and decisions, with a list beside it. On by default; turning it off returns every case to its sections and changes nothing in any case.")
                .accessibilityIdentifier("case.map.preview")
            }
        } label: {
            Label(String(localized: "Case", bundle: L10n.bundle, comment: "Mac case window: the menu holding the case's context, history, procedure and the Case maps switch."),
                  systemImage: "folder")
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .fixedSize()
        .help(String(localized: "The case's professional context and its history, its procedure, the last source opened and the Case maps switch.", bundle: L10n.bundle, comment: "Mac case window: help of the Case menu."))
        .accessibilityIdentifier("case.menu.case")
    }

    /// S12 — the case's services that had no screen, reachable by keyboard (⌃⌘T, kept in the map's header) and VoiceOver.
    /// L2 (2026-12-08): the case persona's everyday tools first, every other tool one step away under "More tools". Case
    /// toolbar 2026-12-20: moved from the map's header to the case header (one Tools menu); the map opens the chosen tool.
    private var toolsMenu: some View {
        let persona = WorkProfile.persona(forCase: model.caseID)
        return Menu {
            ForEach(CaseMapTool.everyday(for: persona)) { t in
                Button { model.map.toolRequested = t } label: { Label(t.title, systemImage: t.symbol) }
            }
            Divider()
            Menu("More tools") {
                ForEach(CaseMapTool.more(for: persona)) { t in
                    Button { model.map.toolRequested = t } label: { Label(t.title, systemImage: t.symbol) }
                }
            }
        } label: { Label(caseWords.toolsMenuLabel, systemImage: "wrench.and.screwdriver") }
            .menuStyle(.button)
            .buttonStyle(.bordered)
            .fixedSize()
            .caseMapControlHelp("Case tools")
            .accessibilityIdentifier("case.map.tools")
    }

    /// The window toolbar's part from the case: how it is shown (centre), then search, saved views and the inspector.
    /// Case map or case sections for this case (the toolbar switch and the Case menu both set it).
    private func showSections(_ sections: Bool) {
        var m = model.workspace.state.map ?? CaseMapWorkspaceMemory()
        m.showsSections = sections
        model.workspace.state.map = m
    }

    @ToolbarContentBuilder private var caseToolbar: some ToolbarContent {
        if model.snapshot != nil {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 10) {
                    if mapPreview, !PlatformDevice.isPhone {
                        Picker(String(localized: "Show the case as", bundle: L10n.bundle, comment: "Mac case window toolbar: label of the Case map / Case sections switch."),
                               selection: Binding(get: { model.showsMap(previewOn: true) }, set: { showMap in
                                   var m = model.workspace.state.map ?? CaseMapWorkspaceMemory()
                                   m.showsSections = !showMap
                                   model.workspace.state.map = m
                               })) {
                            // Words, not symbols: a toolbar draws a Label's icon only, and the segment must say (and be
                            // read as) what it shows.
                            Text("Case map").tag(true)
                            Text("Case sections").tag(false)
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                        .help("The same case as a map of its questions, evidence and decisions, or as its sections. Nothing in the case changes.")
                        .accessibilityIdentifier("case.map.switch")
                    }
                    if showsMapHere {
                        Picker("Show as", selection: displayChoice) {
                            ForEach(CaseDisplayChoice.offered(spatial: SpatialMapFeature.isEnabled())) { c in
                                Text(c.title(spatial: SpatialMapFeature.isEnabled())).tag(c)
                            }
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                        .accessibilityLabel("Show as map, list, table or timeline")
                        .help("The same records, selection and chosen range as a map (2D or 3D Orbit), a list, a table or a timeline.")
                        .accessibilityIdentifier("case.map.showAs")
                    }
                }
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button { searchingEvidence = true } label: { Label(caseWords.searchCaseLabel, systemImage: "doc.text.magnifyingglass") }
                    .help("Searches the text and recorded details of this case's documents only, and says what it could not search.")
                    // CS6 (Deep Engineering §8.2) — not "Find on this map": VoiceOver says which one this is.
                    .accessibilityHint(CaseContextText.text("workspace.search.a11y.hint", "Searches inside this case's documents. Find on this map only finds items drawn on the map."))
                    .accessibilityIdentifier("case.search.open")
                if showsMapHere {
                    savedViewsMenu
                    Button { model.map.toggleInspector() } label: {
                        Label(model.map.inspectorShown && model.map.selection != nil ? "Hide details" : "Show details", systemImage: "sidebar.trailing")
                    }
                    .keyboardShortcut("i", modifiers: [.command, .control])
                    .help("Shows or hides the details of the selected item (⌃⌘I). In a narrow window they open over the map. The selection, zoom and Back are kept.")
                    .disabled(reason: model.map.selection == nil ? "Select an item to see its details." : nil)
                    .accessibilityIdentifier("case.map.showDetails")
                }
            }
        }
    }

    /// Saved views: open one, save the current view under a name, or remove one (no case record is copied or changed).
    private var savedViewsMenu: some View {
        let map = model.map
        return Menu {
            ForEach(map.savedViews, id: \.id) { v in
                Toggle(map.title(.saved(v.id)), isOn: Binding(get: { map.view == .saved(v.id) }, set: { on in if on { map.go(to: .saved(v.id)) } }))
            }
            if !map.savedViews.isEmpty { Divider() }
            Button("Save view…") { map.saveViewRequested = true }
                .accessibilityIdentifier("case.map.saveView")
            if !map.savedViews.isEmpty {
                Menu("Remove a saved view") {
                    ForEach(map.savedViews, id: \.id) { v in
                        Button(map.title(.saved(v.id))) { map.savedViewRemovalRequested = v.id }
                    }
                }
            }
        } label: {
            Label(String(localized: "Saved views", bundle: L10n.bundle, comment: "Mac case window toolbar: the menu of the map's saved views."),
                  systemImage: "bookmark")
        }
        .help(String(localized: "Open a view you saved, save this view under a name, or remove one. A saved view keeps its kinds, filters, hidden items and frames; it copies no case record.", bundle: L10n.bundle, comment: "Mac case window toolbar: help of the Saved views menu."))
        .accessibilityIdentifier("case.map.savedViews")
    }

    /// 2D / 3D Orbit / List / Table / Timeline — the map's presentation and its drawing in one choice.
    private var displayChoice: Binding<CaseDisplayChoice> {
        Binding(get: {
            CaseDisplayChoice.current(model.map.presentation, orbit: SpatialMapFeature.isEnabled() && spatialMode == SpatialMapFeature.Mode.orbit.rawValue)
        }, set: { c in
            if let mode = c.spatialMode { spatialMode = mode.rawValue }
            model.map.showAs(c.presentation)
        })
    }

    private func reopen(_ last: CaseSourcePosition) {
        // LB3 — the passage comes from the ledger (the contradiction or the case entry), never from the preference.
        let quote = last.passage(contradictions: model.review.items, entries: model.snapshot?.journal ?? [],
                                 objectForVersion: model.objectByVersion)
        // SRC-01/SRC-08 — back to the version the passage was opened at, or its passage labelled.
        Task { @MainActor in
            switch await CitedSourceOpening.resolve(appState, objectID: last.objectID, sourceVersionID: last.revision, quote: quote) {
            case .viewer(let target): returnSource = target
            case .passage(let opened): returnPassage = opened
            }
        }
    }
}

// MARK: - Shared bits

struct CaseSection<Content: View>: View {
    /// CS3c: catalogue text (a literal is a key, extracted at build); a value already in words is passed as "\(value)".
    let title: LocalizedStringResource
    var subtitle: LocalizedStringResource?
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
        .padding(.bottom, 12)
    }
}

/// Persona walk follow-up 2026-12-08 — a part of the case that is daily work only for some professions: shown as it is when
/// `open`, otherwise folded under `title` (one click away, nothing removed).
struct FoldedUnless<Content: View>: View {
    let open: Bool
    let title: String
    let id: String
    @ViewBuilder let content: Content
    var body: some View {
        if open {
            content
        } else {
            DisclosureGroup(title) { VStack(alignment: .leading, spacing: 0) { content } }
                .padding(.vertical, 8)
                .accessibilityIdentifier(id)
        }
    }
}

struct EvidencePicker: View {
    @Environment(CaseFileModel.self) private var model
    let title: String
    @Binding var ref: String
    var body: some View {
        Picker(title, selection: $ref) {
            Text("None").tag("")
            ForEach(model.evidenceChoices, id: \.ref) { Text($0.label).tag($0.ref) }
        }
    }
}

private func opt(_ s: String) -> String? {
    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
    return t.isEmpty ? nil : t
}

// MARK: - Overview

struct CaseOverviewTab: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let s: CaseFileSnapshot
    @State private var profile: CaseProfile?
    @State private var triage = CaseTriage()
    @State private var teamText = ""
    @State private var declared = ""
    @State private var waive = ""
    @State private var closeRationale = ""
    @State private var unresolved = ""
    @State private var stageReason = ""
    @State private var eraseReason = ""
    @State private var eraseBasis = ""
    @State private var eraseDocuments = false
    @State private var confirmErase = false
    @State private var eraseStatus: String?
    /// SEC-07 — the last erasure's outcome (its backups made before it can be deleted on an explicit choice).
    @State private var eraseOutcome: AppState.ErasureOutcome?
    /// LS4 — the case's stored AI permission (nil = none); re-read after "Stop AI for this case".
    @State private var aiPermission: CaseReadPermission?

    var body: some View {
        let closed = s.caseHeader.status == .closed
        let steps = CaseNextSteps.compute(s, unresolvedReferences: model.unresolvedRefs.count, custodyReadFailed: model.custodyReadFailed,
                                          evidenceRequests: model.requests, contradictionsAwaiting: model.review.awaitingCount,
                                          contradictionsReopened: model.review.reopenedCount, uncheckedReads: model.reads.unchecked)
        VStack(alignment: .leading, spacing: 0) {
            if let g = model.glance { CaseGlanceSection(model: model, glance: g) }
            // Living case map M6 — this case's own changes since the person's seen position.
            CaseChangesOverviewSection(model: model)
            if !steps.isEmpty {
                CaseSection(title: "Next steps", subtitle: "From what this case holds now. They suggest; you decide. Choose one to go to the tab where it is done.") {
                    ForEach(steps.prefix(6)) { step in
                        Button { CaseGlanceSection.follow(step, model: model) } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Image(systemName: "arrow.right.circle").foregroundStyle(.tint).accessibilityHidden(true)
                                Text(Self.worded(step, caseID: model.caseID)).multilineTextAlignment(.leading)
                                Spacer()
                                Text(Self.tabName(step.place, caseID: model.caseID)).font(.caption).foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens the \(Self.tabName(step.place, caseID: model.caseID)) tab.")
                    }
                    if steps.count > 6 { Text("and \(steps.count - 6) more").font(.caption).foregroundStyle(.secondary) }
                }
            }
            CaseAIPictureSection(caseID: model.caseID)
            // Evidence reading W7 — scanned / OCR / AI-read pages wait here for a person's check before the case uses them.
            CaseScanReadingsSection(caseID: model.caseID, closed: closed)
                .id(CaseScanReadingsSection.anchor)
            CaseContradictionsSection(caseID: model.caseID, closed: closed)
                .id(CaseFileModel.contradictionsAnchor)
            CaseDraftsSection(model: model, s: s, closed: closed)
            let words = ShellWords.for(WorkProfile.persona(forCase: model.caseID, AppDefaults.store))
            CaseSection(title: "Stage", subtitle: "\(words.noun.moveAlong())") {
                HStack {
                    StageChip(stage: closed ? .closed : s.profile.stage, words: words)
                    TextField("Reason (optional)", text: $stageReason).frame(maxWidth: 260)
                    ForEach(s.profile.stage.next) { next in
                        Button("Move to \(words.stageLabel(next))") {
                            let r = opt(stageReason)
                            model.run(appState) { try await $0.file.moveStage(caseID: model.caseID, to: next, reason: r, actor: model.actor) }
                            stageReason = ""
                        }
                    }
                }
            }
            // Persona walk follow-up 2026-12-08 — triage and intake are the daily work of those who take in reports. For a
            // story, a project, a family question or one's own file they are worded as such and folded (one click away).
            FoldedUnless(open: words.takesInReports, title: "Whether to take it on (optional)", id: "case.overview.triage") {
            CaseSection(title: words.takesInReports ? "Triage" : "Whether to take it on",
                        subtitle: words.takesInReports ? "Rate it and decide whether to investigate. Declining or referring needs a reason."
                                                       : "Decide whether to take this \(words.caseWord) on, or set it aside with a reason. Optional.") {
                Picker(words.severityTitle, selection: $triage.severity) {
                    Text("Not rated").tag(CaseSeverity?.none)
                    ForEach(CaseSeverity.allCases) { Text($0.label).tag(Optional($0)) }
                }.frame(maxWidth: 300)
                TextField("Risk factors", text: Binding(get: { triage.riskNote ?? "" }, set: { triage.riskNote = opt($0) }), axis: .vertical)
                Picker("Decision", selection: $triage.decision) {
                    Text("Not decided").tag(CaseTriageDecision?.none)
                    ForEach(CaseTriageDecision.allCases) { Text($0.label).tag(Optional($0)) }
                }.frame(maxWidth: 300)
                TextField("Reason", text: Binding(get: { triage.reason ?? "" }, set: { triage.reason = opt($0) }))
                HStack {
                    if let by = s.profile.triage.decidedBy {
                        Text("Decided by \(by) on \(CaseFileDocuments.d(s.profile.triage.decidedAt))").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(words.takesInReports ? "Record triage" : "Record decision") {
                        let t = triage
                        model.run(appState) { try await $0.file.recordTriage(caseID: model.caseID, t, actor: model.actor) }
                    }
                }
            }
            }
            if let binding = Binding($profile) {
                CaseSection(title: "Who is working on it") {
                    TextField("Owner", text: Binding(get: { binding.wrappedValue.owner ?? "" }, set: { binding.wrappedValue.owner = opt($0) }))
                    TextField("Team (comma-separated)", text: $teamText)
                    TextField("Reviewer", text: Binding(get: { binding.wrappedValue.reviewer ?? "" }, set: { binding.wrappedValue.reviewer = opt($0) }))
                }
                FoldedUnless(open: words.takesInReports, title: "Where it started (optional)", id: "case.overview.intake") {
                CaseSection(title: words.takesInReports ? "Intake" : "Where it started",
                            subtitle: binding.wrappedValue.intake.anonymous ? "Anonymous intake: no identity is stored." : nil) {
                    DatePicker("Received", selection: Binding(get: { binding.wrappedValue.intake.receivedAt ?? s.caseHeader.createdAt },
                                                              set: { binding.wrappedValue.intake.receivedAt = $0 }), displayedComponents: .date)
                    Picker("Channel", selection: Binding(get: { binding.wrappedValue.intake.channel ?? .other }, set: { binding.wrappedValue.intake.channel = $0 })) {
                        ForEach(CaseIntakeChannel.allCases) { Text($0.label).tag($0) }
                    }.frame(maxWidth: 300)
                    Toggle("Anonymous", isOn: binding.intake.anonymous)
                    if !binding.wrappedValue.intake.anonymous {
                        field("Reported by", binding.intake.complainant)
                        field("Their contact", binding.intake.complainantContact)
                    }
                    field("What was reported", binding.intake.allegationSummary, multi: true)
                    field("When it happened", binding.intake.incidentDate)
                    field("Where", binding.intake.incidentLocation)
                    field("People named", binding.intake.peopleNamed)
                }
                }
                CaseSection(title: "Retention", subtitle: "When the review date passes the case shows in Cases for review. Nothing is deleted automatically.") {
                    field("Policy", binding.retentionPolicy)
                    Toggle("Review date", isOn: Binding(get: { binding.wrappedValue.retainUntil != nil },
                                                         set: { binding.wrappedValue.retainUntil = $0 ? (Calendar.current.date(byAdding: .year, value: 6, to: Date()) ?? Date()) : nil }))
                    if binding.wrappedValue.retainUntil != nil {
                        DatePicker("Review on", selection: Binding(get: { binding.wrappedValue.retainUntil ?? Date() }, set: { binding.wrappedValue.retainUntil = $0 }), displayedComponents: .date)
                    }
                }
                HStack {
                    Spacer()
                    Button("Save") {
                        var p = binding.wrappedValue
                        p.team = teamText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                        let row = p
                        model.run(appState) { try await $0.file.saveProfile(row, actor: model.actor) }
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut("s", modifiers: .command)
                }
                .padding(.bottom, 12)
            }
            CaseSection(title: "Conflict-of-interest check",
                        subtitle: "Compares the investigator and anyone they declare a relationship with against the people in this case. A match is recorded; a person may waive it with a reason.") {
                TextField("Declared relationships (names, comma-separated)", text: $declared)
                TextField("Waiver reason (only if there is a match and it is acceptable)", text: $waive)
                HStack {
                    ForEach(s.conflicts.suffix(3)) { c in
                        Text("\(c.investigator): \(c.result.rawValue)\(c.matched.map { " (\($0))" } ?? "")").font(.caption)
                            .foregroundStyle(c.result == .conflict ? .red : .secondary)
                    }
                    Spacer()
                    Button("Run check for \(model.actor)") {
                        let names = declared.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                        let w = opt(waive)
                        model.run(appState) { _ = try await $0.file.runConflictCheck(caseID: model.caseID, investigator: model.actor, declaredRelationships: names, waiveNote: w, actor: model.actor) }
                    }
                }
            }
            CaseSection(title: closed ? "Reopen the case" : "Close the case",
                        subtitle: closed ? "Reopening is a new recorded decision; the closure stays in the record."
                                         : "A recorded decision with your reasons and anything left unresolved. It is sealed with the case scope.") {
                TextField(closed ? "Why reopen" : "Closing rationale", text: $closeRationale, axis: .vertical).lineLimit(2...5)
                if !closed {
                    TextField("Left unresolved (one per line)", text: $unresolved, axis: .vertical).lineLimit(1...4)
                    let pending = s.allegations.filter { $0.disposition == .pending }.count
                    if pending > 0 { Text("\(pending) allegations have no disposition yet.").font(.caption).foregroundStyle(.orange) }
                }
                HStack {
                    Spacer()
                    Button(closed ? "Reopen" : "Close case") { closeOrReopen(closed) }
                        .disabled(reason: closeRationale.trimmingCharacters(in: .whitespaces).isEmpty
                                    ? (closed ? "A reason to reopen is required." : "A closing rationale is required.") : nil,
                                  remedy: closed ? "Type it in “Why reopen”." : "Type it in “Closing rationale”.")
                    if closed, s.profile.archivedAt == nil {
                        Button("Archive") { model.run(appState) { try await $0.file.archive(caseID: model.caseID, actor: model.actor) } }
                            .help("An archived case stays readable, searchable and exportable, and takes no change until it is taken out of the archive and reopened.")
                    } else if s.profile.archivedAt != nil {
                        Button("Unarchive") { model.run(appState) { try await $0.file.unarchive(caseID: model.caseID, actor: model.actor) } }
                            .help("Takes the case out of the archive. It stays closed until you reopen it.")
                    }
                }
            }
            // LS4 — a case permission is withdrawn per case, here.
            CaseSection(title: "AI for this case",
                        subtitle: "Whether the AI may read this case's documents. You are asked once per case (and again when its documents or the AI destination change); stopping it here sends nothing more from this case until you allow it again.") {
                HStack {
                    if let p = aiPermission {
                        Text(verbatim: String(localized: "Allowed \(p.grantedAt.formatted(date: .abbreviated, time: .shortened)) for \(String(localized: "\(p.documentCount) documents"))")
                             + (p.destination.flatMap { OnlineProviderKind(rawValue: $0)?.displayName }.map { " · \($0)" } ?? ""))
                            .font(.caption)
                    } else {
                        Text("Not allowed — the AI has not been allowed to read this case's documents.").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Stop AI for this case") {
                        CaseReadPermissionStore.live.withdraw(caseID: model.caseID)
                        aiPermission = nil
                        // Second review (2026-12-02): the case's background AI work stops now, too.
                        let caseID = model.caseID
                        Task { await appState.investigationAnswers?.stopAI(caseID: caseID) }
                    }
                    .disabled(reason: aiPermission == nil ? "The AI is not allowed to read this case." : nil, remedy: "Nothing to stop.")
                    .accessibilityIdentifier("case.stopAI")
                }
            }
            .onAppear { aiPermission = CaseReadPermissionStore.live.permission(caseID: model.caseID) }
            CaseSection(title: "Erase this case",
                        subtitle: "Removes everything recorded for this case — its work, notes, results and history, the AI permission and the case text kept in “What was sent” (that record keeps only when, where, the size and a fingerprint) — and keeps only a record that it was erased (who, when, why; never the content). A legal hold refuses it. Documents another case or workspace uses are always kept.") {
                TextField("Why erase (required)", text: $eraseReason)
                TextField("Legal basis (optional)", text: $eraseBasis)
                Toggle("Also erase the documents only this case uses", isOn: $eraseDocuments)
                if let eraseOutcome { ErasureBackupsChoice(outcome: eraseOutcome) }
                HStack {
                    if let eraseStatus { Text(eraseStatus).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
                    Spacer()
                    InfoPopoverButton(topic: "task-keys-backup-erase")   // §6.8 — erasure and holds
                    Button("Erase case…", role: .destructive) { confirmErase = true }
                        .disabled(reason: eraseBlocked, remedy: eraseRemedy)
                }
            }
            .confirmationDialog("Erase this case permanently?", isPresented: $confirmErase) {
                Button("Erase", role: .destructive) {
                    let reason = eraseReason, basis = opt(eraseBasis), docs = eraseDocuments
                    Task {
                        do {
                            let out = try await appState.eraseCase(model.caseID, eraseExclusiveSources: docs, reason: reason,
                                                                   legalBasis: basis, actor: model.actor)
                            eraseStatus = out.summary
                            eraseOutcome = out
                            // M8 — nothing of an erased case stays on screen, and late loads are dropped.
                            if out.report.refused == nil { model.map.closeOut() }
                        } catch { eraseStatus = error.localizedDescription }
                    }
                }
            } message: {
                Text(eraseDocuments ? "The case and the documents only it uses are removed. This cannot be undone."
                                    : "The case is removed; its documents stay in your library. This cannot be undone.")
            }
        }
        .onAppear { sync() }
        .onChange(of: s.profile) { sync() }
    }

    /// Deep dive batch 5 — once erased, "Erase case…" stays off (the backups choice is also in Settings ▸ Backups).
    private var erasedHere: Bool {
        guard let eraseOutcome else { return false }
        return eraseOutcome.report.refused == nil
    }

    private var eraseBlocked: String? {
        if erasedHere { return "This case was erased." }
        if eraseReason.trimmingCharacters(in: .whitespaces).isEmpty { return "A reason for the erasure is required." }
        return nil
    }

    private var eraseRemedy: String {
        erasedHere ? "Backups made before the erasure can be deleted here or in Settings ▸ Backups." : "Type the reason first; a legal basis is optional."
    }

    private func field(_ title: String, _ b: Binding<String?>, multi: Bool = false) -> some View {
        TextField(title, text: Binding(get: { b.wrappedValue ?? "" }, set: { b.wrappedValue = opt($0) }), axis: multi ? .vertical : .horizontal)
    }

    private func sync() {
        profile = s.profile
        triage = s.profile.triage
        teamText = s.profile.team.joined(separator: ", ")
    }

    static func tab(_ place: CaseNextStep.Place) -> CaseFileTab {
        switch place {
        case .overview: return .overview
        case .plan: return .plan
        case .tasks: return .tasks
        case .people: return .people
        case .evidence: return .evidence
        case .log: return .log
        }
    }

    /// The tab a step is done in, under the name the case's tab bar shows ("Plan & issues" for a lawyer's matter).
    static func tabName(_ place: CaseNextStep.Place, caseID: UUID) -> String {
        let lang = PersonaLanguage.for(WorkProfile.persona(forCase: caseID, AppDefaults.store))
        switch place {
        case .overview: return CaseFileTab.overview.title(lang)
        case .plan: return CaseFileTab.plan.title(lang)
        case .tasks: return CaseFileTab.tasks.title(lang)
        case .people: return CaseFileTab.people.title(lang)
        case .evidence: return CaseFileTab.evidence.title(lang)
        case .log: return CaseFileTab.log.title(lang)
        }
    }

    /// Persona walk 2026-12-07 — a next step in the words of the case's persona. The steps are computed the same for
    /// everyone (CaseNextSteps); the few written for a complaint under investigation are said in the persona's words, and
    /// for work that takes in no reports the intake step asks whether to take the work on rather than to "rate the
    /// complaint".
    static func worded(_ step: CaseNextStep, caseID: UUID) -> String {
        let persona = WorkProfile.persona(forCase: caseID, AppDefaults.store)
        guard let persona, persona != .investigator, persona != .compliance else { return step.text }
        let lang = PersonaLanguage.for(persona), word = persona.caseWord
        switch step.id {
        case "triage":
            return ShellWords.for(persona).takesInReports
                ? "Rate what came in and decide whether to take this \(word) on, decline or refer it."
                : "Decide whether to take this \(word) on, or set it aside with a reason."
        case "sources": return "No documents are in this \(word) yet. Add the sources it covers."
        case "allegations": return "Frame the \(word)'s \(lang.issues) as questions the evidence can answer."
        case "findings": return "Every \(lang.issue) has a decision. Move the \(word) to findings and write up the reasoning."
        default: return step.text
        }
    }

    private func closeOrReopen(_ closed: Bool) {
        guard let closure = appState.investigationClosure else { return }
        let rationale = closeRationale, items = unresolved.split(separator: "\n").map(String.init)
        let caseID = model.caseID, actor = model.actor
        model.run(appState) { svc in
            guard let header = try await svc.caseHeader(caseID) else { throw CaseFileError.caseNotFound(caseID) }
            if closed {
                _ = try await closure.reopenCase(caseID: caseID, expectedRevision: header.revision, rationale: rationale, actor: actor, at: Date())
            } else {
                _ = try await closure.closeCase(caseID: caseID, expectedRevision: header.revision, rationale: rationale, unresolvedItems: items,
                                                workProductRunID: nil, receiptSeal: nil, actor: actor, at: Date())
            }
            try await svc.file.markClosed(caseID: caseID, reopened: closed, actor: actor)
        }
        closeRationale = ""; unresolved = ""
    }
}

// MARK: - P1-A: the case at a glance

/// The investigation question, what limits the reading, what waits for review, the open evidence
/// requests and the next case-specific step — all visible text, nothing behind a hover.
struct CaseGlanceSection: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let glance: CaseGlance

    var body: some View {
        // Persona walk 2026-12-07 — in the words of the case's persona ("This matter at a glance", "what the story is to answer").
        let persona = WorkProfile.persona(forCase: model.caseID, AppDefaults.store)
        let word = persona?.caseWord ?? "case"
        let work = persona == nil || persona == .investigator || persona == .compliance ? "the investigation" : "the \(word)"
        let reports = ShellWords.for(persona).takesInReports
        CaseSection(title: "\((persona?.caseNoun ?? .case).atAGlance())", subtitle: "What \(work) is to answer, what limits what the app could read, and what is waiting for you.") {
            // Gap review §3 — the four lines a case starts or resumes with.
            CaseDailyLinesView(model: model)
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                Text("Question").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(glance.question ?? (reports ? "No question recorded yet — write what was reported in Intake below, or give the \(word) a purpose."
                                                 : "No question recorded yet — give the \(word) a purpose, or write what it must answer in \(PersonaLanguage.for(persona).planTab)."))
                    .foregroundStyle(glance.question == nil ? .secondary : .primary)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            HStack(alignment: .top, spacing: 18) {
                metric("\(glance.contradictionsAwaiting)", Self.contradictionsLabel(glance),
                       go: .contradictions, hint: String(localized: "Goes to the contradiction list below.", bundle: L10n.bundle))
                metric(glance.reads.results.countText(glance.resultRowsUndecided), Self.resultsLabel(persona),
                       go: .jobs, hint: Self.resultsHint(persona), read: glance.reads.results)
                metric(glance.reads.requests.countText(glance.openRequests), Self.requestsLabel(glance),
                       go: .tab(.evidence), hint: Self.evidenceHint, read: glance.reads.requests)
                Spacer(minLength: 0)
            }
            if let c = model.coverage { CaseCoverageBlock(coverage: c, model: model) }
            if !glance.limitations.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Reading limits").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(glance.limitations, id: \.self) { line in
                        Label(line, systemImage: "exclamationmark.circle").font(.caption).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("case.glance.limits")
            }
            if let next = glance.nextStep {
                Button { CaseNextNavigator.openChecked(next, model: model, app: appState, fromMap: false) } label: {
                    Label("Next: \(CaseOverviewTab.worded(next, caseID: model.caseID))", systemImage: "arrow.right.circle.fill").multilineTextAlignment(.leading)
                }
                .buttonStyle(.borderless)
                .accessibilityHint("Opens the \(CaseOverviewTab.tabName(next.place, caseID: model.caseID)) tab.")
                .accessibilityIdentifier("case.glance.next")
            }
        }
        .accessibilityIdentifier("case.glance")
    }

    /// Where a count leads (UI walk 2026-11-06: every count is a control, as Help says).
    enum Place: Equatable { case contradictions, jobs, tab(CaseFileTab) }

    // CS3c: the at-a-glance labels — complete phrases from the catalogue; the extra counts are labelled ("reopened: 2"),
    // listed with " · ", so no plural or sentence is assembled in code.
    static func contradictionsLabel(_ g: CaseGlance) -> String {
        var parts = [String(localized: "Contradictions waiting for a decision", bundle: L10n.bundle)]
        if g.contradictionsReopened > 0 { parts.append(String(localized: "reopened: \(g.contradictionsReopened)", bundle: L10n.bundle)) }
        if g.contradictionsDeferred > 0 { parts.append(String(localized: "deferred: \(g.contradictionsDeferred)", bundle: L10n.bundle)) }
        return parts.joined(separator: " · ")
    }

    static func resultsLabel(_ persona: WorkPersona?) -> String {
        let jobs = ShellWords.for(persona).jobsTitle
        return String(localized: "Results from \(jobs) not yet reviewed", bundle: L10n.bundle)
    }

    static func resultsHint(_ persona: WorkPersona?) -> String {
        let jobs = ShellWords.for(persona).jobsTitle
        return String(localized: "Opens \(jobs), where job results are reviewed.", bundle: L10n.bundle)
    }

    static var evidenceHint: String {
        let tab = String(localized: "case.tab.evidence", defaultValue: "Evidence", table: "Shell", bundle: L10n.bundle, comment: "Tab of a case.")
        return String(localized: "Opens the \(tab) tab.", bundle: L10n.bundle)
    }

    static func requestsLabel(_ g: CaseGlance) -> String {
        var parts = [String(localized: "Open evidence requests", bundle: L10n.bundle)]
        if g.missingItems > 0 { parts.append(String(localized: "items missing: \(g.missingItems)", bundle: L10n.bundle)) }
        if g.overdueRequests > 0 { parts.append(String(localized: "overdue: \(g.overdueRequests)", bundle: L10n.bundle)) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private func metric(_ value: String, _ label: String, go place: Place, hint: String,
                                     read: CaseReadState = .current(at: .distantPast)) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Button { Self.go(place, model: model) } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(value).font(.title3.monospacedDigit().bold())
                    Text(label).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: 220, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(hint)
            // Gap review E03: a count that is not current says so, with Retry beside it.
            if let q = read.qualifier() {
                Text(q).font(.caption2).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 220, alignment: .leading)
                if case .loading = read {} else if case .updating = read {} else {
                    Button(CaseContextText.text("case.read.retry", "Retry")) { model.retryReads(appState) }
                        .buttonStyle(.borderless).font(.caption)
                        .accessibilityIdentifier("case.glance.retry")
                }
            }
        }
    }

    /// Follow a next step. Gap review E05: the precise record it names — the request and its missing item, the overdue
    /// requests as an ordered list, the contradiction list, the task, interview, allegation or hold — else its tab.
    static func follow(_ step: CaseNextStep, model: CaseFileModel) {
        CaseNextNavigator.open(step, model: model)
    }

    /// Follow a count: the contradiction list on the overview, Professional Jobs, or a case tab.
    static func go(_ place: Place, model: CaseFileModel) {
        switch place {
        case .contradictions:
            model.tab = .overview
            model.scrollTarget = CaseFileModel.contradictionsAnchor
        case .jobs:
            SurfaceOpener.open(.work)
        case .tab(let tab):
            model.tab = tab
        }
    }
}

/// Gap review E02/E03 — a read that is not current, said where its list is shown ("Updating…", "Couldn't refresh…"), with
/// Retry when it failed. Nothing is drawn when the read is current.
struct CaseReadLine: View {
    @Environment(AppState.self) private var appState
    let state: CaseReadState
    let model: CaseFileModel

    var body: some View {
        if let q = state.qualifier() {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label(q, systemImage: "clock.arrow.circlepath").font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                if case .previous = state { retry } else if case .unavailable = state { retry }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("case.read.line")
        }
    }

    private var retry: some View {
        Button(CaseContextText.text("case.read.retry", "Retry")) { model.retryReads(appState) }
            .buttonStyle(.borderless).font(.caption)
    }
}

/// Package B (P0-A display) — read, partly read and not read, with each reason, as visible text.
struct CaseCoverageBlock: View {
    let coverage: CaseCoverageReadout
    /// Gap review E06 — with the case's model, each document not read carries its remedies (nil: lines only).
    var model: CaseFileModel? = nil
    @State private var showAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("What the app could read").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(coverage.summaryLine).font(.caption).fixedSize(horizontal: false, vertical: true)
            let lines = (model == nil ? coverage.entryLines : []) + coverage.notes
            if let model {
                // Gap review E06 — the remedy beside each document, matched to its reason.
                let items = coverage.entries.compactMap { ImportRepair.item($0, excluded: []) }
                ImportRepairList(model: model, items: showAll ? items : Array(items.prefix(5)))
                if items.count > 5 {
                    Button(showAll ? "Show fewer" : "Show all \(items.count)") { showAll.toggle() }.buttonStyle(.borderless).font(.caption)
                }
                if let scope = ImportRepair.negativeScope(notRead: coverage.notRead.count) {
                    Text(scope).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("case.glance.negativeScope")
                }
            }
            ForEach(Array((showAll ? lines : Array(lines.prefix(5))).enumerated()), id: \.offset) { _, line in
                Label(line, systemImage: "doc.badge.ellipsis").font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            if lines.count > 5 {
                Button(showAll ? "Show fewer" : "Show all \(lines.count)") { showAll.toggle() }.buttonStyle(.borderless).font(.caption)
            }
            if !coverage.entries.isEmpty {
                Text("A document not read here was not searched, quoted or sent to an AI. Sources ▸ Needs attention can read some of them again.")
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            // IN-12 — the intake inventory this coverage rests on (what was taken in, decided, and not taken in).
            if let intake = coverage.intake {
                ForEach(Array(intake.lines.enumerated()), id: \.offset) { _, line in
                    Label(line, systemImage: "tray.and.arrow.down").font(.caption).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("case.glance.intake")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("case.glance.coverage")
    }
}

// MARK: - Plan & allegations

struct CasePlanTab: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    /// Owner 2026-12-07 — the case's persona words (claims, issues, red flags…).
    private var lang: PersonaLanguage { PersonaLanguage.for(WorkProfile.persona(forCase: model.caseID)) }
    let s: CaseFileSnapshot
    @State private var plan = CasePlan()
    @State private var newAllegation = ""
    @State private var decisions: [UUID: (AllegationDisposition, String)] = [:]
    @State private var gridRef: [UUID: String] = [:]
    @State private var gridStance: [UUID: GridStance] = [:]
    @State private var gridNote: [UUID: String] = [:]
    /// I4 — the exact passage quoted for a new link, the respondent's response, and an exception.
    @State private var gridQuote: [UUID: String] = [:]
    @State private var responseText: [UUID: String] = [:]
    @State private var exceptionText: [UUID: String] = [:]
    @State private var openedPassage: OpenedSource?

    /// Persona walk 2026-12-07 — the plan's heading in the persona's words ("Matter plan", "Story plan", "My plan").
    static func planTitle(_ persona: WorkPersona?) -> String {
        switch persona {
        case .investigator?, .compliance?, .siu?, nil: return "Investigation plan"
        case .lawyer?: return "Matter plan"
        case .journalist?: return "Story plan"
        case .researcher?, .contentCreator?: return "Project plan"
        case .forensicAccountant?: return "Engagement plan"
        case .genealogist?: return "Research plan"
        case .individual?: return "My plan"
        }
    }

    var body: some View {
        let persona = WorkProfile.persona(forCase: model.caseID, AppDefaults.store)
        VStack(alignment: .leading, spacing: 0) {
            // Persona walk 2026-12-07 — for work that takes in no reports (a story, a project, a family question, a
            // person's own file) the questions are the work: they come first, the plan after them.
            if ShellWords.for(persona).takesInReports {
                planSection(persona)
                issuesSection
            } else {
                issuesSection
                planSection(persona)
            }
        }
        .onAppear { plan = s.profile.plan }
        .sheet(item: $openedPassage) { opened in CitedPassageSheet(opened: opened) { openedPassage = nil } }
    }

    @ViewBuilder private func planSection(_ persona: WorkPersona?) -> some View {
            CaseSection(title: "\(Self.planTitle(persona))", subtitle: "How the \(persona?.caseWord ?? "case") will be run. Scope is on the \(persona?.caseWord ?? "case") itself.") {
                planField("Method", \.method)
                planField("Evidence to collect", \.evidenceToCollect)
                planField(ShellWords.for(persona).takesInReports ? "Interviews" : "People to speak to", \.interviewsToHold)
                planField("Notes", \.notes)
                HStack {
                    Menu("Apply a template") {
                        ForEach(CaseTemplate.all) { t in
                            Button(t.title) {
                                // Case workflow (owner 2026-12-10): recorded as a template this case used (Case tools ▸ Way of working).
                                let workflow = appState.caseWorkflow
                                let caseID = model.caseID, workspaceID = model.workspaceID, actor = model.actor
                                model.run(appState) { svc in
                                    if let workflow { _ = try await workflow.apply(.builtIn(t.id), caseID: caseID, workspaceID: workspaceID, mapIsOpen: true, actor: actor) }
                                    else { try await svc.applyTemplate(t, caseID: caseID, workspaceID: workspaceID, actor: actor) }
                                }
                            }
                        }
                    }.fixedSize()
                    Spacer()
                    Button("Save plan") {
                        var p = s.profile; p.plan = plan
                        let row = p
                        model.run(appState) { try await $0.file.saveProfile(row, actor: model.actor) }
                    }.buttonStyle(.borderedProminent)
                }
            }
    }

    @ViewBuilder private var issuesSection: some View {
            CaseSection(title: "\(lang.issuesTitle)", subtitle: "For each \(lang.issue), link the evidence that supports or contradicts it, then record your finding and why.") {
                HStack {
                    TextField(lang == .investigation ? "Add an allegation" : "Add \(lang.anIssue)", text: $newAllegation)
                    Button("Add") {
                        let t = newAllegation
                        model.run(appState) { _ = try await $0.file.addAllegation(caseID: model.caseID, text: t, actor: model.actor) }
                        newAllegation = ""
                    }.disabled(reason: newAllegation.trimmingCharacters(in: .whitespaces).isEmpty ? "No \(lang.issue) typed." : nil,
                               remedy: "Type the \(lang.issue) first.")
                }
                ForEach(s.allegations) { a in allegationRow(a).caseNextRecord(model, a.id) }
            }
    }

    private func planField(_ title: String, _ kp: WritableKeyPath<CasePlan, String?>) -> some View {
        TextField(title, text: Binding(get: { plan[keyPath: kp] ?? "" }, set: { plan[keyPath: kp] = opt($0) }), axis: .vertical).lineLimit(1...6)
    }

    @ViewBuilder private func allegationRow(_ a: CaseAllegation) -> some View {
        let ev = s.grid.filter { $0.allegationID == a.id }
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(a.label).font(.headline.monospacedDigit())
                Text(a.text)
                Spacer()
                Text(lang.outcome(a.disposition)).font(.caption.bold())
                    .foregroundStyle(a.disposition == .substantiated ? .red : (a.disposition == .pending ? .secondary : .primary))
            }
            ForEach(GridStance.allCases) { st in
                let items = ev.filter { $0.stance == st }
                if !items.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(st.label) (\(items.count))").font(.caption.bold()).foregroundStyle(st == .supports ? .green : (st == .contradicts ? .red : .secondary))
                        ForEach(items) { e in
                            VStack(alignment: .leading, spacing: 1) {
                                HStack {
                                    Text("• \(e.label ?? model.label(for: e.evidenceRef))").font(.callout)
                                    // §2 — what this link is, by its verification: a verified passage, a live
                                    // exhibit, the investigator's note, or unverified with the reason.
                                    Text(e.support.label).font(.caption2).padding(.horizontal, 5).padding(.vertical, 1)
                                        .background((e.isDocumentary ? Color.green : Color.orange).opacity(0.18), in: Capsule())
                                        .help(e.isDocumentary ? "Verified: the quoted words are in this source as it is in the case now."
                                              : "Not documentary support. A finding cannot rest on this; fix the link, verify again or reject it.")
                                        .accessibilityIdentifier("allegation.link.support")
                                    if let n = e.note { Text("— \(n)").font(.caption).foregroundStyle(.secondary) }
                                    Spacer()
                                    if e.isDocumentary, e.opensPassage, let o = e.objectID {
                                        Button("Open passage") { openedPassage = OpenedSource(citation: VerifiedAnswer.Citation(objectID: o, snippet: e.quote ?? "")) }
                                            .buttonStyle(.borderless).font(.caption)
                                            .help("Open the exact passage this link points at.")
                                    }
                                    Button("Remove") {
                                        model.run(appState) { try await $0.file.retractAllegationEvidence(caseID: model.caseID, id: e.id, actor: model.actor) }
                                    }.buttonStyle(.borderless).font(.caption)
                                }
                                if let q = e.quote {
                                    Text("“\(q)”").font(.caption).foregroundStyle(.secondary).lineLimit(3).padding(.leading, 12)
                                }
                                if let origin = e.origin {
                                    Text("From a reviewed result: \(origin)").font(.caption2).foregroundStyle(.tertiary).padding(.leading, 12)
                                }
                            }
                        }
                    }
                }
            }
            // I4 — link a passage: the source, the stance, the quoted words and why.
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    EvidencePicker(title: "Evidence", ref: Binding(get: { gridRef[a.id] ?? "" }, set: { gridRef[a.id] = $0 })).frame(maxWidth: 320)
                    Picker("", selection: Binding(get: { gridStance[a.id] ?? .supports }, set: { gridStance[a.id] = $0 })) {
                        ForEach(GridStance.allCases) { Text($0.label).tag($0) }
                    }.labelsHidden().frame(width: 120)
                    TextField("Why", text: Binding(get: { gridNote[a.id] ?? "" }, set: { gridNote[a.id] = $0 }))
                    Button("Link") {
                        let ref = gridRef[a.id] ?? "", st = gridStance[a.id] ?? .supports, note = opt(gridNote[a.id] ?? "")
                        let quote = opt(gridQuote[a.id] ?? "")
                        let label = model.label(for: ref)
                        let passage = UUID(uuidString: ref).map { StudioEvidenceRef(sourceVersionID: $0, objectID: model.objectByVersion[$0], quote: quote) }
                        // §2 — linked THROUGH verification: the quote is checked against the source text now.
                        model.run(appState) { _ = try await $0.linkEvidence(caseID: model.caseID, allegationID: a.id, evidenceRef: ref, label: label, stance: st, note: note, passage: passage, actor: model.actor) }
                        gridRef[a.id] = ""; gridNote[a.id] = ""; gridQuote[a.id] = ""
                    }.disabled((gridRef[a.id] ?? "").isEmpty)
                }
                TextField("Quote the exact passage (optional — makes the link reopenable to the words)", text: Binding(get: { gridQuote[a.id] ?? "" }, set: { gridQuote[a.id] = $0 }), axis: .vertical)
                    .lineLimit(1...3).font(.caption)
            }
            // I4 — the response put to the respondent; an adverse finding needs it or an exception.
            HStack {
                TextField(a.response == nil ? "Response put to the respondent (their account or explanation)" : "Response: \(a.response ?? "")",
                          text: Binding(get: { responseText[a.id] ?? "" }, set: { responseText[a.id] = $0 }), axis: .vertical).lineLimit(1...3)
                Button("Record response") {
                    let r = responseText[a.id] ?? ""
                    model.run(appState) { try await $0.file.recordResponse(allegationID: a.id, caseID: model.caseID, response: r, actor: model.actor) }
                    responseText[a.id] = ""
                }.disabled((responseText[a.id] ?? "").trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let r = a.response { Text("Response: “\(r)”").font(.caption).foregroundStyle(.secondary) }
            HStack {
                Picker("Finding", selection: Binding(get: { decisions[a.id]?.0 ?? a.disposition }, set: { decisions[a.id] = ($0, decisions[a.id]?.1 ?? a.rationale ?? "") })) {
                    ForEach(AllegationDisposition.allCases) { Text(lang.outcome($0)).tag($0) }
                }.frame(maxWidth: 260)
                TextField("Rationale", text: Binding(get: { decisions[a.id]?.1 ?? a.rationale ?? "" }, set: { decisions[a.id] = (decisions[a.id]?.0 ?? a.disposition, $0) }))
                InfoPopoverButton(topic: "safety-decisions")   // §6.8 — adverse findings
                Button("Record finding") {
                    let d = decisions[a.id] ?? (a.disposition, a.rationale ?? "")
                    let ex = opt(exceptionText[a.id] ?? "")
                    // §2 — the service re-verifies every link before an adverse finding is written.
                    model.run(appState) { try await $0.decide(allegationID: a.id, caseID: model.caseID, disposition: d.0, rationale: d.1, exception: ex, actor: model.actor) }
                }
            }
            if (decisions[a.id]?.0 ?? a.disposition) == .substantiated, a.response == nil {
                TextField("Exception — why this adverse finding is recorded without the respondent's response", text: Binding(get: { exceptionText[a.id] ?? a.exceptionNote ?? "" }, set: { exceptionText[a.id] = $0 }), axis: .vertical)
                    .lineLimit(1...3).font(.caption)
                Text("An adverse finding needs a documentary passage that supports it and the response put to the respondent, or this exception. A typed note is your own entry, not evidence.")
                    .font(.caption2).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if let by = a.decidedBy { Text("Recorded by \(by) on \(CaseFileDocuments.d(a.decidedAt))" + (a.exceptionNote.map { " · exception: \($0)" } ?? "")).font(.caption).foregroundStyle(.secondary) }
            Divider()
        }
    }
}

// MARK: - Tasks

struct CaseTasksTab: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let s: CaseFileSnapshot
    @State private var title = ""
    @State private var assignee = ""
    @State private var hasDue = true
    @State private var due = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
    @State private var priority: ProfessionalTaskPriority = .normal

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CaseSection(title: "Add a task", subtitle: "Due dates become reminders on this Mac on the morning they are due.") {
                HStack {
                    TextField("Task", text: $title)
                    TextField("Assignee", text: $assignee).frame(width: 160)
                    Picker("", selection: $priority) { ForEach(ProfessionalTaskPriority.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) } }
                        .labelsHidden().frame(width: 100)
                }
                HStack {
                    Toggle("Due", isOn: $hasDue)
                    if hasDue { DatePicker("", selection: $due, displayedComponents: .date).labelsHidden() }
                    Spacer()
                    Button("Add task") {
                        let t = title, a = opt(assignee) ?? model.actor, d = hasDue ? due : nil, p = priority
                        let title = s.caseHeader.title
                        model.run(appState) { svc in
                            try await svc.addTask(caseID: model.caseID, workspaceID: model.workspaceID, title: t, priority: p, assignee: a, due: d, actor: model.actor)
                            CaseReminders.scheduleSoon(svc: svc, caseID: model.caseID, caseTitle: title)
                        }
                        self.title = ""
                    }.buttonStyle(.borderedProminent).disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            CaseSection(title: "Tasks", subtitle: "\(s.tasks.filter { $0.task.status == .completed }.count) of \(s.tasks.count) done") {
                if s.tasks.isEmpty { Text("No tasks yet — add one below.").foregroundStyle(.secondary) }
                ForEach(s.tasks) { item in row(item).caseNextRecord(model, item.id) }
            }
            // ACTION-06 / ACTION-07: dates with their basis, and one change to several tasks.
            CaseTaskDatesBulkSection(model: model, tasks: s.tasks)
        }
    }

    private func row(_ item: CaseTaskItem) -> some View {
        let done = item.task.status == .completed
        let overdue = item.isOverdue(at: Date())
        return HStack {
            Button {
                let id = item.task.id
                model.run(appState) { svc in
                    if done { try await svc.reopenTask(caseID: model.caseID, taskID: id, actor: model.actor) }
                    else { try await svc.completeTask(caseID: model.caseID, taskID: id, actor: model.actor) }
                }
            } label: { Image(systemName: done ? "checkmark.circle.fill" : "circle") }
                .buttonStyle(.borderless)
                .accessibilityLabel(done ? "Mark \(item.task.title) not done" : "Mark \(item.task.title) done")
            VStack(alignment: .leading, spacing: 2) {
                Text(item.task.title).strikethrough(done)
                HStack(spacing: 8) {
                    if let d = item.deadline { Text("Due \(CaseFileDocuments.d(d.value.date))").foregroundStyle(overdue ? .red : .secondary) }
                    if overdue { Text("Overdue").bold().foregroundStyle(.red) }
                    if let o = item.task.owner { Text(o).foregroundStyle(.secondary) }
                    if item.task.priority == .high || item.task.priority == .critical { Text(item.task.priority.rawValue.capitalized).foregroundStyle(.orange) }
                }.font(.caption)
            }
            Spacer()
            if !done {
                Menu("Due") {
                    ForEach([1, 3, 7, 14, 30], id: \.self) { days in
                        Button("In \(days) days") {
                            let id = item.task.id, when = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
                            let title = s.caseHeader.title
                            model.run(appState) { svc in
                                try await svc.setDue(caseID: model.caseID, taskID: id, due: when, actor: model.actor)
                                CaseReminders.scheduleSoon(svc: svc, caseID: model.caseID, caseTitle: title)
                            }
                        }
                    }
                }.fixedSize()
                Menu("Status") {
                    ForEach([ProfessionalTaskStatus.open, .inProgress, .blocked, .cancelled], id: \.self) { st in
                        Button(st.rawValue.capitalized) {
                            let id = item.task.id
                            model.run(appState) { try await $0.setTaskStatus(caseID: model.caseID, taskID: id, to: st, actor: model.actor) }
                        }.disabled(st == item.task.status)
                    }
                }.fixedSize()
            }
        }
    }
}

// MARK: - People & interviews

struct CasePeopleTab: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let s: CaseFileSnapshot
    @State private var name = ""
    @State private var role: CasePersonRole = .witness
    @State private var contact = ""
    @State private var contactPerson: UUID?
    @State private var contactMode = "Phone"
    @State private var contactNote = ""
    @State private var editing: CaseInterview?

    /// CS3b — a complete heading per role, singular or plural (never a role's English label + "s").
    static func roleHeading(_ role: CasePersonRole, count: Int) -> String {
        let many = count > 1
        switch role {
        case .subject: return many ? String(localized: "Subjects (no wrongdoing implied)") : String(localized: "Subject (no wrongdoing implied)")
        case .witness: return many ? String(localized: "Witnesses") : String(localized: "Witness")
        case .complainant: return many ? String(localized: "Complainants") : String(localized: "Complainant")
        case .custodian: return many ? String(localized: "Custodians") : String(localized: "Custodian")
        case .other: return many ? String(localized: "Other people") : String(localized: "Other person")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Gap review E09 — the uncertain names, dates and amounts an entry relies on, first.
            CaseUncertainReadingsSection(model: model, s: s)
            CaseSection(title: "People in the case") {
                HStack {
                    TextField("Name", text: $name)
                    Picker("", selection: $role) { ForEach(CasePersonRole.allCases) { Text($0.label).tag($0) } }.labelsHidden().frame(width: 130)
                    TextField("Contact", text: $contact).frame(width: 180)
                    Button("Add") {
                        let n = name, r = role, c = opt(contact)
                        model.run(appState) { svc in
                            let entity = await model.entityToLink(appState, name: n, contact: c)   // N1 — one exact match only
                            _ = try await svc.file.addPerson(caseID: model.caseID, name: n, role: r, entityID: entity, contact: c, notes: nil, actor: model.actor)
                        }
                        name = ""; contact = ""
                    }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ForEach(CasePersonRole.allCases) { r in
                    let ppl = s.people.filter { $0.role == r }
                    if !ppl.isEmpty {
                        Text(Self.roleHeading(r, count: ppl.count)).font(.caption.bold()).foregroundStyle(.secondary)
                        ForEach(ppl) { p in
                            HStack {
                                Text(p.name)
                                if let c = p.contact { Text(c).font(.caption).foregroundStyle(.secondary) }
                                let n = s.contacts.filter { $0.personID == p.id }.count
                                if n > 0 { Text("\(n) contacts").font(.caption).foregroundStyle(.secondary) }
                                Spacer()
                                personLink(p)
                                Button("Plan interview") {
                                    let pid = p.id
                                    model.run(appState) { _ = try await $0.file.addInterview(caseID: model.caseID, personID: pid, questions: nil, actor: model.actor) }
                                }.buttonStyle(.borderless)
                                Button("Remove") {
                                    let pid = p.id
                                    model.run(appState) { try await $0.file.retractPerson(caseID: model.caseID, id: pid, actor: model.actor) }
                                }.buttonStyle(.borderless).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            CaseDeconflictionSection(model: model)
            CaseReadLine(state: model.namedState, model: model)
            if let named = model.named?.named, !named.isEmpty {
                CaseSection(title: "Named in the case documents", subtitle: "People and organisations the documents name. Add the ones who matter, in the role you decide.") {
                    let have = Set(s.people.map { $0.name.lowercased() })
                    ForEach(named, id: \.value) { n in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(n.value)
                                if let q = n.refs.first?.quote { Text("\u{201C}\(q.prefix(160))\u{201D}").font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if have.contains(n.value.lowercased()) {
                                Text("In the case").font(.caption).foregroundStyle(.secondary)
                            } else {
                                Menu("Add as…") {
                                    ForEach(CasePersonRole.allCases) { r in
                                        Button(r.label) {
                                            let name = n.value
                                            model.run(appState) { svc in
                                                let entity = await model.entityToLink(appState, name: name, contact: nil)   // N1 — one exact match only
                                                _ = try await svc.file.addPerson(caseID: model.caseID, name: name, role: r, entityID: entity, contact: nil, notes: nil, actor: model.actor)
                                            }
                                        }
                                    }
                                }.fixedSize()
                            }
                        }
                    }
                }
            }
            // Make it easy A4 (owner 2026-12-06): the people the AI found, added in the role the person decides.
            CaseAIPeopleSuggestions(model: model, have: Set(s.people.map { $0.name.lowercased() })
                                    .union((model.named?.named ?? []).map { $0.value.lowercased() }))
            CaseSection(title: "Contact log", subtitle: "Every attempt to reach a person, with when and how.") {
                HStack {
                    Picker("Person", selection: $contactPerson) {
                        Text("Choose").tag(UUID?.none)
                        ForEach(s.people) { Text($0.name).tag(Optional($0.id)) }
                    }.frame(maxWidth: 240)
                    TextField("How", text: $contactMode).frame(width: 110)
                    TextField("Note", text: $contactNote)
                    Button("Log") {
                        guard let pid = contactPerson else { return }
                        let m = contactMode, n = opt(contactNote)
                        model.run(appState) { try await $0.file.addContact(caseID: model.caseID, personID: pid, at: Date(), mode: m, note: n, actor: model.actor) }
                        contactNote = ""
                    }.disabled(contactPerson == nil)
                }
                ForEach(s.contacts.suffix(10).reversed()) { c in
                    Text("\(CaseFileDocuments.t(c.at)) · \(s.person(c.personID)?.name ?? "—") · \(c.mode)\(c.note.map { " — \($0)" } ?? "")").font(.caption)
                }
            }
            CaseSection(title: "Interviews", subtitle: "Plan → schedule → hold → summarise → statement confirmed by the interviewee.") {
                if s.interviews.isEmpty { Text("No interviews yet — plan one from a person above.").foregroundStyle(.secondary) }
                ForEach(s.interviews) { iv in
                    HStack {
                        Text(s.person(iv.personID)?.name ?? "Interview")
                        Text(iv.status.label).font(.caption.bold())
                        if let d = iv.scheduledAt { Text(CaseFileDocuments.t(d)).font(.caption).foregroundStyle(.secondary) }
                        if iv.status == .attested && !iv.statementIntact { Text("Statement changed after attestation").font(.caption).foregroundStyle(.red) }
                        Spacer()
                        Button("Open") { editing = iv }
                    }
                    .caseNextRecord(model, iv.id)
                }
            }
        }
        .sheet(item: $editing) { iv in
            InterviewEditor(model: model, s: s, interview: iv) { editing = nil }.environment(appState)
        }
    }

    /// N1 — a linked person's counts elsewhere, or the exact matches an unlinked person can be linked to.
    @ViewBuilder private func personLink(_ p: CasePerson) -> some View {
        if p.entityID != nil {
            if let o = model.personOverlaps[p.id] {
                Text(o.isOnlyInThisCase ? "Only in this case" : "Also: \(o.summary)")
                    .font(.caption).foregroundStyle(o.isOnlyInThisCase ? Color.secondary : Color.orange)
                    .lineLimit(2).frame(maxWidth: 360, alignment: .trailing)
                    .accessibilityIdentifier("case.person.overlap")
            }
            Menu("Linked") {
                Button("Unlink from the entity") {
                    var q = p; q.entityID = nil
                    let row = q
                    model.run(appState) { try await $0.file.updatePerson(row, actor: model.actor) }
                }
            }.fixedSize().accessibilityIdentifier("case.person.linked")
        } else if let choices = model.linkChoices[p.id], !choices.isEmpty {
            Menu("Link to…") {
                ForEach(choices) { c in
                    Button("\(c.value) (\(c.kindLabel))") {
                        var q = p; q.entityID = c.id
                        let row = q
                        model.run(appState) { try await $0.file.updatePerson(row, actor: model.actor) }
                    }
                }
            }.fixedSize().accessibilityIdentifier("case.person.linkTo")
        }
    }
}

/// N1 — "Also in other cases": this case's people, organisations, phone numbers and email addresses that
/// other cases' documents, or documents in no case, also mention. Counts and case names only.
struct CaseDeconflictionSection: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel

    var body: some View {
        CaseSection(title: "Also in other cases",
                    subtitle: "People, organisations, phone numbers and email addresses in this case's documents that also appear in another case on this Mac, or in documents that are in no case. Counts and case names only — nothing from another case's documents is shown.") {
            if let e = model.deconflictionError {
                Text(e).font(.caption).foregroundStyle(.red)
            } else if let r = model.deconfliction {
                if r.entities.isEmpty {
                    Text(r.entitiesChecked == 0
                         ? "This case's documents name no people, organisations, phone numbers or email addresses yet."
                         : "None of the \(r.entitiesChecked) names, numbers and addresses in this case's documents appear in another case or in documents outside every case.")
                        .font(.callout).foregroundStyle(.secondary)
                        .accessibilityIdentifier("case.deconfliction.none")
                }
                ForEach(r.entities) { e in row(e) }
                if r.capped {
                    Text("Showing the first \(r.entities.count) of \(r.totalOverlapping), most other cases first.")
                        .font(.caption).foregroundStyle(.secondary)
                        .accessibilityIdentifier("case.deconfliction.capped")
                }
            } else {
                ProgressView().controlSize(.small)
            }
            Button("Check again") { Task { await model.loadDeconfliction(appState, refresh: true) } }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("case.deconfliction.refresh")
        }
        .accessibilityIdentifier("case.deconfliction")
    }

    private func row(_ e: CaseOverlapEntity) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(e.value).bold()
                Text(e.kindLabel).font(.caption).foregroundStyle(.secondary)
                Text("· \(e.documentsInThisCase) documents in this case").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(e.otherCases) { c in
                if model.openableCases.contains(c.caseID), let open = model.openCase {
                    Button(c.phrase) { open(c.caseID) }
                        .buttonStyle(.platformLink).font(.caption)
                        .help("Open \(c.title)")
                        .accessibilityIdentifier("case.deconfliction.openCase")
                } else {
                    Text(c.phrase).font(.caption)
                }
            }
            if e.documentsInNoCase > 0 {
                Text("\(e.documentsInNoCase) documents in no case").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("case.deconfliction.entity")
    }
}

struct InterviewEditor: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let s: CaseFileSnapshot
    @State var interview: CaseInterview
    let done: () -> Void
    @State private var attestedBy = ""
    @State private var correction = ""
    @State private var correctionReason = ""
    /// ALCOA ALC-10 — why this edit is made, when it corrects what was recorded (kept with the before/after copy).
    @State private var changeReason = ""
    @State private var correctionConfirmedBy = ""
    @State private var factor: CredibilityFactor = .consistency
    @State private var assessment: CredibilityAssessment = .neutral
    @State private var credNote = ""
    @State private var credRef = ""

    var body: some View {
        let attested = interview.status == .attested
        VStack(alignment: .leading, spacing: 0) {
            Text("Interview — \(s.person(interview.personID)?.name ?? "")").font(.title3.bold()).padding(20)
            Form {
                Section("Arrangements") {
                    Picker("Status", selection: $interview.status) {
                        ForEach(InterviewStatus.allCases.filter { $0 != .attested || attested }) { Text($0.label).tag($0) }
                    }.disabled(attested)
                    DatePicker("When", selection: Binding(get: { interview.scheduledAt ?? Date() }, set: { interview.scheduledAt = $0 }))
                        .disabled(attested)
                    TextField("How (in person, video, phone)", text: str(\.mode)).disabled(attested)
                    TextField("Where", text: str(\.location)).disabled(attested)
                    TextField("Questions", text: str(\.questions), axis: .vertical).lineLimit(3...10)
                }
                Section("Recording and transcript") {
                    EvidencePicker(title: "Recording", ref: str(\.recordingRef)).disabled(attested)
                    EvidencePicker(title: "Transcript", ref: str(\.transcriptRef)).disabled(attested)
                    Text("Add the recording to the case's sources; its transcript is made on this Mac and can be chosen here.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Summary") {
                    TextField("What was said, in your words", text: str(\.summary), axis: .vertical).lineLimit(3...12)
                }
                Section(attested ? "Statement (confirmed — can't be changed)" : "Statement") {
                    TextField("The interviewee's statement", text: str(\.statementText), axis: .vertical).lineLimit(4...20).disabled(attested)
                    if attested {
                        Text("Confirmed by \(interview.attestedBy ?? "") on \(CaseFileDocuments.t(interview.attestedAt))").font(.caption)
                        Text(interview.statementIntact ? "Text matches the confirmed fingerprint." : "The text no longer matches the confirmed fingerprint.")
                            .font(.caption).foregroundStyle(interview.statementIntact ? .green : .red)
                    } else {
                        HStack {
                            TextField("Confirmed by (interviewee's name)", text: $attestedBy)
                            Button("Record confirmation") {
                                let iv = interview, by = attestedBy
                                model.run(appState) { svc in
                                    try await svc.file.updateInterview(iv, actor: model.actor)
                                    try await svc.file.attest(interviewID: iv.id, caseID: model.caseID, attestedBy: by, actor: model.actor)
                                }
                                done()
                            }.disabled(attestedBy.trimmingCharacters(in: .whitespaces).isEmpty || (interview.statementText ?? "").isEmpty)
                        }
                    }
                    Button("Export statement for signature…") {
                        let iv = interview, actor = model.actor
                        model.exportDocument(appState, kind: .statement, name: "Statement - \(s.person(interview.personID)?.name ?? "interview")", ext: "md") { fresh in
                            CaseFileDocuments.statement(fresh, interview: fresh.interviews.first { $0.id == iv.id } ?? iv, by: actor)
                        }
                    }
                }
                if attested {
                    Section("Corrections") {
                        let mine = s.addenda.filter { $0.interviewID == interview.id }
                        if mine.isEmpty {
                            Text("A confirmed statement is never edited. If the interviewee corrects it, record the correction here; it is kept with the statement, in order.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(mine) { a in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(a.text).font(.callout)
                                Text("Reason: \(a.reason) · recorded \(CaseFileDocuments.t(a.recordedAt)) by \(a.recordedBy)").font(.caption).foregroundStyle(.secondary)
                                if let at = a.confirmedAt {
                                    Text("Confirmed by \(a.confirmedBy ?? "") on \(CaseFileDocuments.t(at))").font(.caption)
                                } else {
                                    HStack {
                                        TextField("Confirmed by (interviewee's name)", text: $correctionConfirmedBy)
                                        Button("Record confirmation") {
                                            let id = a.id, by = correctionConfirmedBy
                                            model.run(appState) { try await $0.file.confirmAddendum(caseID: model.caseID, id: id, confirmedBy: by, actor: model.actor) }
                                            correctionConfirmedBy = ""
                                        }.disabled(correctionConfirmedBy.trimmingCharacters(in: .whitespaces).isEmpty)
                                    }
                                }
                            }
                        }
                        TextField("The correction, in the interviewee's words", text: $correction, axis: .vertical).lineLimit(2...8)
                        TextField("Why it is being corrected", text: $correctionReason)
                        Button("Add correction") {
                            let id = interview.id, text = correction, why = correctionReason
                            model.run(appState) { try await $0.file.addStatementAddendum(caseID: model.caseID, interviewID: id, text: text, reason: why, actor: model.actor) }
                            correction = ""; correctionReason = ""
                        }.disabled(correction.trimmingCharacters(in: .whitespaces).isEmpty || correctionReason.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section("Credibility", content: {
                    ForEach(s.credibility.filter { $0.interviewID == interview.id }) { c in
                        Text("\(c.factor.label): \(c.assessment.label)\(c.note.map { " — \($0)" } ?? "")").font(.callout)
                    }
                    Picker("Factor", selection: $factor) { ForEach(CredibilityFactor.allCases) { Text($0.label).tag($0) } }
                    Text(factor.prompt).font(.caption).foregroundStyle(.secondary)
                    Picker("Assessment", selection: $assessment) { ForEach(CredibilityAssessment.allCases) { Text($0.label).tag($0) } }
                    TextField("Note", text: $credNote)
                    EvidencePicker(title: "Evidence", ref: $credRef)
                    Button("Add credibility note") {
                        let f = factor, a = assessment, n = opt(credNote), r = opt(credRef), id = interview.id
                        model.run(appState) { try await $0.file.addCredibility(caseID: model.caseID, interviewID: id, factor: f, assessment: a, note: n, evidenceRef: r, actor: model.actor) }
                        credNote = ""
                    }
                })
            }
            .formStyle(.grouped)
            HStack {
                TextField("Reason, if this corrects what was recorded (kept in the history)", text: $changeReason)
                    .textFieldStyle(.roundedBorder).frame(maxWidth: 360)
                Spacer()
                Button("Close") { done() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    let iv = interview, why = changeReason
                    model.run(appState) { try await $0.file.updateInterview(iv, actor: model.actor, reason: why) }
                    done()
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }.padding(20)
        }
        .platformFrame(width: 640, height: 760)
    }

    private func str(_ kp: WritableKeyPath<CaseInterview, String?>) -> Binding<String> {
        Binding(get: { interview[keyPath: kp] ?? "" }, set: { interview[keyPath: kp] = opt($0) })
    }
}

// MARK: - Evidence

struct CaseEvidenceTab: View {
    /// Unified path SRC-11 (owner 2026-11-22) — not tested yet: plain names for the machine artifact kinds.
    static func hostArtifactKind(_ t: SourceType) -> String {
        switch t {
        case .registryHive: return "Windows registry"
        case .eventLog: return "Windows event log"
        case .masterFileTable: return "NTFS file table ($MFT)"
        case .shellLink: return "Windows shortcut"
        case .jumpList: return "Windows jump list"
        case .prefetch: return "Windows Prefetch (program runs)"
        case .amcache: return "Amcache (files present)"
        case .loginRecord: return "Linux login records"
        case .shellHistory: return "Shell command history"
        case .knowledgeC: return "Apple activity (knowledgeC)"
        case .extractionManifest: return "Device extraction inventory"
        default: return t.rawValue
        }
    }

    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let s: CaseFileSnapshot
    @State private var exDesc = ""
    @State private var exWhere = ""
    @State private var custodian = ""
    @State private var noticeText = ""
    @State private var redDoc = ""
    @State private var redWhere = ""
    @State private var redWhy = ""
    @State private var batchSize = 50

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Unified path SRC-11 (owner 2026-11-22) — not tested yet.
            if !model.hostArtifacts.isEmpty {
                CaseSection(title: "Machine artifacts",
                            subtitle: "Records of a computer rather than documents a person wrote — registry, event logs, file tables, shortcuts, Prefetch and similar. They show what the machine recorded; most show that a file was present, not that someone used it.") {
                    ForEach(model.hostArtifacts) { a in
                        HStack(alignment: .top) {
                            Text(Self.hostArtifactKind(a.sourceType)).font(.caption).frame(width: 150, alignment: .leading)
                                .foregroundStyle(.secondary)
                            Text(a.fileName).lineLimit(1).truncationMode(.middle)
                            Spacer()
                        }
                        .accessibilityIdentifier("case.hostArtifact")
                    }
                }
            }
            if !model.unresolvedRefs.isEmpty {
                CaseSection(title: "References to repair",
                            subtitle: "\(model.unresolvedRefs.count) pieces of evidence in this case point at something that isn't a source, exhibit or note of this case. They are kept as written; relink or retract each one.") {
                    ForEach(model.unresolvedRefs) { u in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(u.record): “\(model.label(for: u.ref))”").lineLimit(2)
                            Text(u.problem.prefix(1).uppercased() + u.problem.dropFirst() + ".").font(.caption).foregroundStyle(.orange)
                        }
                    }
                }
            }
            CaseSection(title: "Sources in the case", subtitle: "\(s.custody.count) documents in scope, each with its content fingerprint.") {
                ForEach(s.custody.prefix(200), id: \.sourceVersionID) { e in
                    let ref = e.sourceVersionID.uuidString
                    let ex = s.exhibits.first { $0.sourceRef == ref && $0.withdrawnAt == nil }
                    HStack {
                        Text(model.labels[e.sourceVersionID] ?? ref).lineLimit(1)
                        Spacer()
                        // Ease fixes B — privilege on the document itself, with a reason; exports re-check it.
                        if model.privileged.contains(e.sourceVersionID) {
                            Text("Privileged").font(.caption.bold()).foregroundStyle(.orange)
                        } else {
                            Button("Mark privileged…") {
                                model.markingPrivileged = CasePrivilegeRequest(sourceVersionID: e.sourceVersionID, name: model.labels[e.sourceVersionID] ?? "Document")
                            }
                            .buttonStyle(.borderless)
                            .caseMapControlHelp("Mark privileged…")
                        }
                        if let ex { Text(ex.number).font(.caption.bold()) } else {
                            Button("Register as exhibit") {
                                let label = model.labels[e.sourceVersionID] ?? "Document", hash = e.contentHash
                                model.run(appState) { _ = try await $0.file.addExhibit(caseID: model.caseID, number: nil, description: label, sourceRef: ref, sha256: hash, collectedBy: model.actor, collectedAt: Date(), collectedWhere: nil, actor: model.actor) }
                            }.buttonStyle(.borderless)
                        }
                    }
                }
                if s.custody.count > 200 { Text("…and \(s.custody.count - 200) more").font(.caption).foregroundStyle(.secondary) }
            }
            CaseEvidenceRequestsSection(model: model, s: s)
            // Gap review E08 — the languages of the case's sources and what the tools can do with them.
            CaseEvidenceLanguageSection(model: model)
            CaseSection(title: "Exhibit register") {
                HStack {
                    TextField("Physical or other exhibit (description)", text: $exDesc)
                    TextField("Collected where", text: $exWhere).frame(width: 180)
                    Button("Register") {
                        let d = exDesc, w = opt(exWhere)
                        model.run(appState) { _ = try await $0.file.addExhibit(caseID: model.caseID, number: nil, description: d, sourceRef: nil, sha256: nil, collectedBy: model.actor, collectedAt: Date(), collectedWhere: w, actor: model.actor) }
                        exDesc = ""; exWhere = ""
                    }.disabled(exDesc.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ForEach(s.exhibits) { e in
                    HStack {
                        Text(e.number).font(.callout.monospaced().bold())
                        Text(e.description).strikethrough(e.withdrawnAt != nil)
                        if let w = e.collectedWhere { Text(w).font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        if e.withdrawnAt == nil {
                            Button("Withdraw") {
                                let id = e.id
                                model.run(appState) { try await $0.file.withdrawExhibit(caseID: model.caseID, id: id, actor: model.actor) }
                            }.buttonStyle(.borderless).foregroundStyle(.secondary)
                        }
                    }
                }
                HStack {
                    Spacer()
                    Button("Export exhibit list…") { model.exportDocument(appState, kind: .exhibitList, name: "Exhibits - \(s.caseHeader.title)", ext: "csv") { CaseFileDocuments.exhibitListCSV($0) } }
                    Button("Export custody report…") {
                        let actor = model.actor
                        model.exportDocument(appState, kind: .custodyReport, name: "Custody - \(s.caseHeader.title)", ext: "md") { CaseFileDocuments.custodyReport($0, by: actor) }
                    }
                        .disabled(model.custodyReadFailed)
                        .help(model.custodyReadFailed ? "The custody record could not be read." : "")
                }
            }
            // Persona walk 2026-12-07 — preservation notices, the redaction log and review batches are the daily work of
            // those who take in reports (investigators, SIU, compliance, lawyers, forensic accountants). For a story, a
            // project, a family question or a person's own file they wait one click away, folded, until one is used.
            if ShellWords.for(WorkProfile.persona(forCase: model.caseID, AppDefaults.store)).takesInReports
                || !s.holds.isEmpty || !s.redactions.isEmpty || !s.batches.isEmpty {
                legalWork
            } else {
                DisclosureGroup("Preservation notices, redaction log and review batches") {
                    VStack(alignment: .leading, spacing: 0) { legalWork }
                }
                .padding(.vertical, 8)
                .accessibilityIdentifier("case.evidence.legalWork")
            }
        }
    }

    @ViewBuilder private var legalWork: some View {
            CaseSection(title: "Preservation (hold) notices", subtitle: "Issue a notice per custodian, record when they acknowledge, release it when the matter ends.") {
                HStack {
                    TextField("Custodian", text: $custodian)
                    Button("Draft notice") {
                        noticeText = CaseFileDocuments.holdNoticeTemplate(caseTitle: s.caseHeader.title, custodian: custodian, organisation: InvestigatorProfile.organisation, issuer: model.actor)
                    }.disabled(custodian.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if !noticeText.isEmpty {
                    TextEditor(text: $noticeText).font(.callout).frame(minHeight: 180)
                    HStack {
                        Spacer()
                        Button("Save notice to send…") { model.exportText(appState, kind: .holdNotice, name: "Preservation notice - \(custodian)", ext: "txt", text: noticeText) }
                        Button("Record as issued") {
                            let c = custodian, t = noticeText, rem = Calendar.current.date(byAdding: .day, value: 7, to: Date())
                            let pid = s.people.first { $0.name.caseInsensitiveCompare(c) == .orderedSame }?.id
                            model.run(appState) { try await $0.file.issueHold(caseID: model.caseID, custodian: c, personID: pid, noticeText: t, reminderDue: rem, actor: model.actor) }
                            noticeText = ""; custodian = ""
                        }.buttonStyle(.borderedProminent)
                    }
                }
                ForEach(s.holds) { h in
                    HStack {
                        Text(h.custodian)
                        Text("issued \(CaseFileDocuments.d(h.issuedAt))").font(.caption).foregroundStyle(.secondary)
                        if let a = h.acknowledgedAt { Text("acknowledged \(CaseFileDocuments.d(a))").font(.caption).foregroundStyle(.green) }
                        else if h.releasedAt == nil { Text("not acknowledged").font(.caption).foregroundStyle(.orange) }
                        if let r = h.releasedAt { Text(String(localized: "hold.releasedOn", defaultValue: "released \(CaseFileDocuments.d(r))", bundle: L10n.bundle, comment: "When a legal hold was lifted (released = the hold ended; not a software release). The argument is a date.")).font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        if h.acknowledgedAt == nil && h.releasedAt == nil {
                            Button("Acknowledged") {
                                let id = h.id
                                model.run(appState) { try await $0.file.acknowledgeHold(caseID: model.caseID, id: id, acknowledgedAt: Date(), actor: model.actor) }
                            }.buttonStyle(.borderless)
                        }
                        if h.releasedAt == nil {
                            Button(LegalHoldsSection.releaseHoldLabel) {
                                let id = h.id
                                model.run(appState) { try await $0.file.releaseHold(caseID: model.caseID, id: id, reason: "Matter concluded", actor: model.actor) }
                            }.buttonStyle(.borderless)
                        }
                    }
                    .caseNextRecord(model, h.id)
                }
            }
            CaseSection(title: "Redaction log", subtitle: "What was redacted, where and why — produced with any redacted set.") {
                HStack {
                    EvidencePicker(title: "Document", ref: $redDoc).frame(maxWidth: 260)
                    TextField("Where (page, paragraph)", text: $redWhere).frame(width: 160)
                    TextField("Reason (e.g. personal data, privilege)", text: $redWhy)
                    Button("Log") {
                        let d = redDoc, w = redWhere, y = redWhy
                        model.run(appState) { try await $0.file.logRedaction(caseID: model.caseID, sourceRef: d, location: w, reason: y, actor: model.actor) }
                        redWhere = ""; redWhy = ""
                    }.disabled(redDoc.isEmpty || redWhere.isEmpty || redWhy.isEmpty)
                }
                ForEach(s.redactions) { r in Text("\(model.label(for: r.sourceRef)) · \(r.location) · \(r.reason) · \(r.redactedBy)").font(.caption) }
                if !s.redactions.isEmpty {
                    HStack { Spacer(); Button("Export redaction log…") { model.exportDocument(appState, kind: .redactionLog, name: "Redactions - \(s.caseHeader.title)", ext: "csv") { CaseFileDocuments.redactionLogCSV($0) } } }
                }
            }
            CaseSection(title: "Review batches", subtitle: "Split the case's documents into batches; a second person checks each finished batch.") {
                HStack {
                    Stepper("Batch size \(batchSize)", value: $batchSize, in: 10...500, step: 10)
                    Spacer()
                    Button("Create batches from the sources in scope") {
                        let refs = s.custody.map { $0.sourceVersionID.uuidString }, size = batchSize
                        model.run(appState) { _ = try await $0.file.createBatches(caseID: model.caseID, sourceRefs: refs, size: size, reviewer: model.actor, actor: model.actor) }
                    }.disabled(s.custody.isEmpty)
                }
                ForEach(s.batches) { b in
                    HStack {
                        Text(b.name)
                        Text("\(b.sourceRefs.count) docs · \(b.status.label)").font(.caption).foregroundStyle(.secondary)
                        if let r = b.reviewer { Text("reviewer \(r)").font(.caption).foregroundStyle(.secondary) }
                        if let q = b.qcReviewer { Text("QC \(q)").font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        if b.status == .open {
                            Button("First pass done") {
                                let id = b.id
                                model.run(appState) { try await $0.file.advanceBatch(caseID: model.caseID, id: id, to: .firstPassDone, qcNote: nil, actor: model.actor) }
                            }.buttonStyle(.borderless)
                        } else if b.status == .firstPassDone {
                            Button("QC done") {
                                let id = b.id
                                model.run(appState) { try await $0.file.advanceBatch(caseID: model.caseID, id: id, to: .qcDone, qcNote: nil, actor: model.actor) }
                            }.buttonStyle(.borderless)
                        }
                    }
                }
            }
    }
}

// MARK: - Chronology & journal

struct CaseChronologyTab: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let s: CaseFileSnapshot
    @State private var kind: CaseJournalKind = .chronology
    @State private var when = Date()
    @State private var text = ""
    @State private var ref = ""
    /// IN-11 — who handed the material over and who it says wrote it (each optional, recorded separately from who typed it).
    @State private var suppliedBy = ""
    @State private var writtenBy = ""
    @State private var fromMessage = false
    /// G1 — the cited passage a chronology entry opens at.
    @State private var openedPassage: OpenedSource?
    /// The source document an entry opens, highlighted at its quote (as an Ask citation opens).
    @State private var openSource: CitationOpenTarget?
    /// N3 — the entry a person is marking verified, or withdrawing the verification of.
    @State private var attesting: FactAttestationRequest?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CaseSection(title: "Add an entry", subtitle: "Chronology entries are events you establish. The dates the app found in the case documents are listed below — add any of them with one click; it cites its document. Notes are your dated working journal.") {
                Picker("", selection: $kind) {
                    Text("Chronology event").tag(CaseJournalKind.chronology)
                    Text("Journal note").tag(CaseJournalKind.note)
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 320)
                if kind == .chronology { DatePicker("When it happened", selection: $when) }
                TextField(kind == .chronology ? "What happened" : "Note", text: $text, axis: .vertical).lineLimit(2...8)
                EvidencePicker(title: "Source", ref: $ref)
                DisclosureGroup("Where it came from (optional)") {
                    TextField("Supplied by (who gave you this)", text: $suppliedBy)
                    TextField("Written by, as stated", text: $writtenBy)
                    Toggle("Entered from a message (a call, a text, a letter someone sent)", isOn: $fromMessage)
                    Text("Recorded separately from you, who typed it, and from when it was received. A typed account stays your entry; it is not a signed or verified statement.")
                        .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .font(.callout)
                .accessibilityIdentifier("casefile.journal.attribution")
                HStack {
                    Spacer()
                    Button("Add") {
                        let k = kind, t = text, d = kind == .chronology ? when : nil, r = opt(ref)
                        let attribution = CaseIntakeAttribution(enteredBy: model.actor, receivedAt: Date(),
                                                                suppliedBy: opt(suppliedBy), claimedAuthor: opt(writtenBy))
                        let channel: IntakeChannel = fromMessage ? .message : .manualEntry
                        model.run(appState) { _ = try await $0.file.addJournal(caseID: model.caseID, kind: k, text: t, eventDate: d, evidenceRef: r,
                                                                               datePrecision: d == nil ? nil : .minute,
                                                                               attribution: attribution, channel: channel, actor: model.actor) }
                        text = ""; ref = ""; suppliedBy = ""; writtenBy = ""; fromMessage = false
                    }.buttonStyle(.borderedProminent).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            list("Chronology (your entries)", s.journal.filter { $0.kind == .chronology })
            foundInDocuments
            CaseAIEventSuggestions(model: model, added: Set(s.journal.filter { $0.kind == .chronology }.compactMap(\.quote)))
            // Unified path TIME-11 (owner 2026-11-22) — not tested yet.
            undatedOrderSection(s.journal.filter { $0.kind == .chronology && $0.eventDate == nil })
                .sheet(item: $attesting) { request in
                    FactAttestationSheet(request: request, sourceLabel: model.label(for: request.entry.evidenceRef)) { name, text in
                        let entryID = request.entry.id, caseID = model.caseID
                        switch request.action {
                        case .mark:
                            model.run(appState) { _ = try await $0.file.markVerified(entryID: entryID, caseID: caseID, by: name, note: text) }
                        case .withdraw:
                            model.run(appState) { _ = try await $0.file.withdraw(entryID: entryID, caseID: caseID, by: name, reason: text ?? "") }
                        }
                        attesting = nil
                    } onCancel: { attesting = nil }
                }
            list("Journal", s.journal.filter { $0.kind == .note }.reversed())
        }
        .sheet(item: $openedPassage) { opened in CitedPassageSheet(opened: opened) { openedPassage = nil } }
        // The cited document itself, at the quoted words — SourceViewer applies the same screen
        // authorisation (sensitivity / scope) EvidenceViewer does before anything renders.
        .sheet(item: $openSource) { target in
            CitationSourceSheet(target: target) { openSource = nil }
        }
    }

    /// Open the entry's source document highlighted at the quote. When the document's file cannot be
    /// found, the quote alone is shown (the earlier evidence sheet), so the button never does nothing.
    private func open(objectID: UUID, quote: String?, entryID: UUID) {
        // LB3 — only identifiers are remembered; the passage is read again from the ledger on return.
        model.workspace.state.lastSource = CaseSourcePosition(objectID: objectID, origin: .caseEntry(id: entryID),
                                                              revision: model.versionForObject(objectID))
        // SRC-01/SRC-08 — the version the entry cites (else the version the document was read from), or the
        // passage from the ledger labelled with why that version cannot open.
        let cited = model.snapshot?.journal.first { $0.id == entryID }?.citations.first {
            $0.objectID == objectID || ($0.sourceVersionID.map { model.objectByVersion[$0] == objectID } ?? false)
        }?.sourceVersionID
        Task { @MainActor in
            switch await CitedSourceOpening.resolve(appState, objectID: objectID, sourceVersionID: cited, quote: quote) {
            case .viewer(let target): openSource = target
            case .passage(let opened): openedPassage = opened
            }
        }
    }

    /// The date column of an entry: a chronology entry with no date says so (the report prints "—"),
    /// never the day it was added; a journal note is dated by when it was written.
    nonisolated static func dateColumn(_ e: CaseJournalEntry) -> String {
        // TIME-02 — a day-only (or unknown-precision) date is shown without a time; the source's wording follows.
        if let label = e.dateLabel { return label }
        return e.kind == .chronology ? "No date" : CaseFileDocuments.d(e.createdAt)
    }

    /// TIME-05: what the order of the chronology does not establish (overlapping or same-day times, undated entries) and the
    /// time zone assumed — the same notes the report prints.
    nonisolated static func orderNotes(_ entries: [CaseJournalEntry]) -> [String] {
        guard entries.contains(where: { $0.kind == .chronology }) else { return [] }
        return CaseChronologyOrder.arrange(entries.compactMap { e in e.timeValue.map { CaseChronologyItem(id: e.id.uuidString, title: String(e.text.prefix(60)), time: $0) } }).notes
    }

    /// Make-it-easy A1 (owner 2026-12-06): the dates the app found in the case documents, beside the investigator's own
    /// chronology — each added with one click, citing its document (the quote is verified as for any passage).
    @ViewBuilder private var foundInDocuments: some View {
        let added = Set(s.journal.filter { $0.kind == .chronology }.compactMap(\.quote))
        let events = Self.documentDates(model.named?.events ?? [], alreadyAdded: added)
        CaseReadLine(state: model.namedState, model: model)
        if !events.isEmpty {
            CaseSection(title: "Dates found in the case documents (\(events.count))",
                        subtitle: "Read by the app from the documents, not yet in your chronology. Check each against its document before relying on it.") {
                ForEach(Array(events.prefix(60).enumerated()), id: \.offset) { _, e in
                    HStack(alignment: .firstTextBaseline) {
                        Text(Self.eventDate(e)).font(.callout.monospacedDigit()).frame(width: 130, alignment: .leading)
                        Text(e.title).font(.callout).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if let ref = e.refs.first, let quote = ref.quote, !quote.isEmpty {
                            Button("Add to chronology") { addFound(e, ref: ref, quote: quote) }
                                .buttonStyle(.borderless).controlSize(.small)
                                .help("Adds this date and event to the case chronology, citing its document.")
                        }
                    }
                }
                if events.count > 60 {
                    Text("\(events.count - 60) more — search the case for a date to add it from its passage.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("case.chronology.foundInDocuments")
        }
    }

    /// The document dates not yet added (matched by their quoted words), in date order.
    static func documentDates(_ events: [StudioCaseEvent], alreadyAdded: Set<String>) -> [StudioCaseEvent] {
        events.filter { e in !(e.refs.first?.quote.map { alreadyAdded.contains($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? false) }
            .sorted { $0.date < $1.date }
    }

    static func eventDate(_ e: StudioCaseEvent) -> String {
        let day = ExportDateStyle.day(e.date, zone: e.zone())   // D9: in the document's own zone when it states one
        return e.isUncertain ? "about " + day : day
    }

    private func addFound(_ e: StudioCaseEvent, ref: StudioEvidenceRef, quote: String) {
        let caseID = model.caseID, actor = model.actor
        model.run(appState) { svc in
            _ = try await PassageChronology.add(caseID: caseID, objectID: ref.objectID, sourceVersionID: ref.sourceVersionID, quote: quote,
                                                text: e.title, eventDate: e.date, datePrecision: e.precision, timeZoneID: e.timeZoneID,
                                                caseFiles: svc, actor: actor)
        }
    }

    private func list(_ title: String, _ entries: [CaseJournalEntry]) -> some View {
        CaseSection(title: "\(title)") {
            if entries.isEmpty { Text("Nothing yet.").foregroundStyle(.secondary) }
            ForEach(Self.orderNotes(entries), id: \.self) { note in
                Label(note, systemImage: "arrow.up.arrow.down.circle").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("case.chronology.orderNote")
            }
            ForEach(entries) { e in
                HStack(alignment: .top) {
                    Text(Self.dateColumn(e)).font(.caption.monospacedDigit()).frame(width: 100, alignment: .leading)
                        .foregroundStyle(e.eventDate == nil && e.kind == .chronology ? Color.secondary : Color.primary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.text)
                        HStack(spacing: 6) {
                            Text(e.author)
                            if let r = e.evidenceRef { Text("· \(model.label(for: r))") }
                            // The app's check (the quoted words are in the source) — not a person's verification.
                            if e.evidenceRef != nil || !e.citations.isEmpty {
                                Text("· \(Self.machineCheckLabel(e.support))").foregroundStyle(e.support.isDocumentary ? .green : .orange)
                                    .help("The app's check of the citation. A person's verification is shown separately as “Verified by …”.")
                                    .accessibilityIdentifier("chronology.entry.machineCheck")
                            }
                            if e.citations.count > 1 { Text("· +\(e.citations.count - 1) citations") }
                            if let rs = e.reviewState.flatMap(CarriedReviewState.init(rawValue:)) { Text("· \(rs.label)") }
                            if s.isSuperseded(e.origin) { Text("· superseded — re-review").foregroundStyle(.orange) }
                        }.font(.caption).foregroundStyle(.secondary)
                        if let q = e.quote { Text("“\(q)”").font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                        if e.kind == .chronology { personMark(e) }
                    }
                    Spacer()
                    if e.kind == .chronology { attestButtons(e) }
                    if let target = PassageChronology.openTarget(for: e, objectForVersion: model.objectByVersion) {
                        Button("Open source") {
                            open(objectID: target.objectID, quote: target.quote, entryID: e.id)
                        }
                        .buttonStyle(.borderless).font(.caption)
                        .help("Open the source this entry cites, at the quoted passage.")
                        .accessibilityIdentifier("chronology.entry.openSource")
                    }
                    Button("Retract") {
                        let id = e.id
                        model.run(appState) { try await $0.file.retractJournal(caseID: model.caseID, id: id, actor: model.actor) }
                    }.buttonStyle(.borderless).font(.caption).foregroundStyle(.secondary)
                }
                .caseNextRecord(model, e.id)
            }
        }
    }

    /// Unified path TIME-11 (owner 2026-11-22) — not tested yet. Undated entries in the order the evidence
    /// supports, each with its reason, labelled "order only (no date)". No date is shown or written.
    @ViewBuilder private func undatedOrderSection(_ undated: [CaseJournalEntry]) -> some View {
        if let order = model.undatedOrder, !undated.isEmpty {
            let byID = Dictionary(uniqueKeysWithValues: undated.map { ($0.id.uuidString, $0) })
            CaseSection(title: "Undated entries — order only (no date)") {
                Text("These entries have no date. Where the evidence shows which came first — the entry's own words (“after the meeting”), its place in the same document or email thread, or an earlier version of the same source — they are put in that order. No date is guessed.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                ForEach(order.placed) { p in
                    if let e = byID[p.id] {
                        HStack(alignment: .top) {
                            Text("\(p.rank). order only").font(.caption.monospacedDigit()).frame(width: 100, alignment: .leading)
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.text)
                                ForEach(p.reasons, id: \.self) { r in
                                    Text("· " + r).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityIdentifier("case.chronology.orderOnly")
                    }
                }
                if !order.notPlaced.isEmpty {
                    Text("\(order.notPlaced.count) undated entries have nothing that shows where they belong, so they are not placed.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// The app's citation check, worded so it cannot be read as a person's verification.
    /// CS3c: one verification record — date, verified or withdrawn, by whom, the note as written, the entry's fingerprint.
    static func attestationLine(_ a: CaseFactAttestation) -> String {
        let when = CaseFileDocuments.t(a.attestedAt)
        let entry = String(a.entryDigest.prefix(12))
        let who = a.attestedBy
        var line: String
        if a.state == .verified {
            line = String(localized: "\(when) · Verified by \(who)", bundle: L10n.bundle)
        } else {
            line = String(localized: "\(when) · Withdrawn by \(who)", bundle: L10n.bundle)
        }
        if let note = a.note { line = String(localized: "\(line) — \(note)", bundle: L10n.bundle, comment: "A record line, then the note as written") }
        return String(localized: "\(line) · entry \(entry)", bundle: L10n.bundle, comment: "A verification record, then the entry's fingerprint")
    }

    static func machineCheckLabel(_ support: CaseEvidenceSupport) -> String {
        if case .documentary = support { return "quote found in source" }
        return support.label
    }

    /// N3 — the person's mark (or nothing), and the history of marks and withdrawals.
    @ViewBuilder private func personMark(_ e: CaseJournalEntry) -> some View {
        let mark = s.factMark(for: e)
        if let label = mark.screenLabel {
            Label(label, systemImage: mark.isCurrentVerification ? "person.fill.checkmark" : "exclamationmark.triangle")
                .font(.caption.bold())
                .foregroundStyle(mark.isCurrentVerification ? Color.blue : Color.orange)
                .help(mark.isCurrentVerification ? "A person's own verification of this entry, as it reads now."
                                                 : "A person verified this entry, but it has changed since (or the result it came from was superseded). Check it again.")
                .accessibilityIdentifier("chronology.entry.personMark")
        }
        let history = s.attestationHistory(for: e.id)
        if !history.isEmpty {
            DisclosureGroup("Verification history (\(history.count))") {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(history) { a in
                        Text(Self.attestationLine(a))
                            .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
            }
            .font(.caption)
            .accessibilityIdentifier("chronology.entry.verificationHistory")
        }
    }

    @ViewBuilder private func attestButtons(_ e: CaseJournalEntry) -> some View {
        let mark = s.factMark(for: e)
        if !mark.isCurrentVerification {
            Button("Mark verified…") { attesting = FactAttestationRequest(entry: e, action: .mark) }
                .buttonStyle(.borderless).font(.caption)
                .help("Record that you, a person, checked this entry against its source. Only a person can set this mark.")
                .accessibilityIdentifier("chronology.entry.markVerified")
        }
        switch mark {
        case .verified, .earlierVersion:
            Button("Withdraw…") { attesting = FactAttestationRequest(entry: e, action: .withdraw) }
                .buttonStyle(.borderless).font(.caption)
                .help("Withdraw the verification, with the reason. The earlier mark stays in the history.")
                .accessibilityIdentifier("chronology.entry.withdrawVerification")
        case .none, .withdrawn:
            EmptyView()
        }
    }
}

/// N3 — which entry, and whether the person is marking it verified or withdrawing the mark.
struct FactAttestationRequest: Identifiable {
    enum Action { case mark, withdraw }
    let entry: CaseJournalEntry
    let action: Action
    var id: String { "\(entry.id.uuidString)-\(action == .mark ? "mark" : "withdraw")" }
}

/// N3 — the person states who they are (prefilled only from the name they set themselves; never the Mac
/// account name) and sees exactly what they are attesting: the entry's text, date, source and quote.
struct FactAttestationSheet: View {
    let request: FactAttestationRequest
    let sourceLabel: String
    let onConfirm: (_ name: String, _ text: String?) -> Void
    let onCancel: () -> Void
    @State private var name = InvestigatorProfile.storedName ?? ""
    @State private var text = ""

    private var isMark: Bool { request.action == .mark }
    private var ready: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (isMark || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isMark ? "Mark this entry verified" : "Withdraw the verification").font(.headline)
            Text(isMark ? "You are recording that you, a person, checked this entry against its source. The app's own check (whether the quoted words are in the source) is separate."
                        : "The verification is withdrawn from now on; the earlier mark stays in the entry's history with your reason.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 4) {
                Text(CaseFileDocuments.d(request.entry.eventDate ?? request.entry.createdAt)).font(.caption.monospacedDigit())
                Text(request.entry.text)
                Text("Source: \(sourceLabel)").font(.caption).foregroundStyle(.secondary)
                if let q = request.entry.quote { Text("“\(q)”").font(.caption).foregroundStyle(.secondary) }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityIdentifier("chronology.attest.entry")
            TextField("Your name (required)", text: $name)
                .accessibilityIdentifier("chronology.attest.name")
            TextField(isMark ? "Note (optional)" : "Reason (required)", text: $text, axis: .vertical).lineLimit(2...5)
                .accessibilityIdentifier(isMark ? "chronology.attest.note" : "chronology.attest.reason")
            HStack {
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button(isMark ? "Mark verified" : "Withdraw verification") {
                    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    onConfirm(name.trimmingCharacters(in: .whitespacesAndNewlines), t.isEmpty ? nil : t)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!ready)
                .accessibilityIdentifier(isMark ? "chronology.attest.confirm" : "chronology.attest.confirmWithdraw")
            }
        }
        .padding(20)
        .platformFrame(width: 520)
    }
}

// MARK: - Log & exports

struct CaseLogTab: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let s: CaseFileSnapshot
    @State private var personName = ""
    /// Unified path ARCH-12 (owner 2026-11-22) — not tested yet: this Mac's recording device, for CaseAuditOrdering.
    @State private var recordingDevice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CaseSection(title: "Export", subtitle: "Each export is frozen, re-checked against the case's sources and access, scrubbed of protected identities, written, read back and recorded in the case log.") {
                // Persona walk 2026-12-07 — what this profession hands over, first, under its own names.
                CaseOutputsRow(model: model, idPrefix: "case.log.output")
                HStack {
                    InfoPopoverButton(topic: "task-review-approve-export")   // §6.8 — approvals and exports
                    Button("Case file report…") {
                        let named = model.named, actor = model.actor, coverage = model.coverage, requests = model.requests, money = model.money, persona = WorkProfile.persona(forCase: model.caseID), procedure = model.procedureLine, reportReads = model.reportReads
                        model.exportDocument(appState, kind: .caseFileReport, name: "Case file - \(s.caseHeader.title)", ext: "md") {
                            CaseFileDocuments.caseFileReport($0, named: named, coverage: coverage, requests: requests, money: money, by: actor, persona: persona, procedure: procedure, reads: reportReads)
                        }
                    }
                    .accessibilityIdentifier("caseFile.export.caseFileReport")
                    // Ease fixes B — the same report as PDF or Word.
                    Menu("Report as PDF or Word…") {
                        Button("Case file report as PDF…") { exportReport(.pdf) }
                            .caseMapControlHelp("Case file report as PDF…")
                        Button("Case file report as Word…") { exportReport(.docx) }
                            .caseMapControlHelp("Case file report as Word…")
                    }
                    .fixedSize()
                    .caseMapControlHelp("Report as PDF or Word…")
                    .accessibilityIdentifier("caseFile.export.reportDocument")
                    Button("Case log…") { model.exportDocument(appState, kind: .caseLog, name: "Case log - \(s.caseHeader.title)", ext: "csv") { CaseFileDocuments.actionLogCSV($0) } }
                        .accessibilityIdentifier("caseFile.export.caseLog")
                    Button("Exhibit list…") { model.exportDocument(appState, kind: .exhibitList, name: "Exhibits - \(s.caseHeader.title)", ext: "csv") { CaseFileDocuments.exhibitListCSV($0) } }
                        .accessibilityIdentifier("caseFile.export.exhibitList")
                    Button("Custody report…") {
                        let actor = model.actor
                        model.exportDocument(appState, kind: .custodyReport, name: "Custody - \(s.caseHeader.title)", ext: "md") { CaseFileDocuments.custodyReport($0, by: actor) }
                    }
                    .accessibilityIdentifier("caseFile.export.custodyReport")
                }
            }
            CaseSection(title: "Personal data about someone", subtitle: "For a data-subject request: everything this case file records about one named person. Documents that mention them are found with Search and the person's dossier.") {
                HStack {
                    Picker("Person", selection: $personName) {
                        Text("Choose").tag("")
                        ForEach(Array(Set(s.people.map(\.name))).sorted(), id: \.self) { Text($0).tag($0) }
                    }.frame(maxWidth: 300)
                    Button("Export…") {
                        let person = personName, actor = model.actor
                        model.exportDocument(appState, kind: .personDataExport, name: "Personal data - \(personName)", ext: "md") { CaseFileDocuments.personDataExport($0, name: person, by: actor) }
                    }
                        .disabled(personName.isEmpty)
                }
            }
            CaseSection(title: "Case log", subtitle: "Every change, view and export, in order. It can't be edited.") {
                // Unified path ARCH-12 (owner 2026-11-22) — not tested yet: the device's own order, with clock times
                // that ran backwards and actions outside the device order marked (CaseAuditOrdering).
                Text(CaseAuditOrdering.statement).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                ForEach(Array(CaseAuditOrdering.arrange(s.actions, device: recordingDevice).reversed().prefix(300).enumerated()), id: \.offset) { _, o in
                    let a = o.action
                    HStack(alignment: .top) {
                        Text("#\(a.sequence)").font(.caption.monospacedDigit()).frame(width: 44, alignment: .leading)
                        Text(CaseFileDocuments.t(a.at) + (o.clockOutOfOrder ? " ⚠︎" : "")).font(.caption).frame(width: 140, alignment: .leading)
                            .help(o.clockOutOfOrder ? "This Mac's clock was earlier than for an action recorded before it; the order shown is the device's." : "")
                        Text(a.actor).font(.caption).frame(width: 120, alignment: .leading)
                        // TIME-10: older detail is shown under today's protections (a name protected since is replaced).
                        Text(Self.plainAction(a.action, lang: lang) + (CaseHistoryAccess.visibleDetail(a.detail, protectedNames: ProtectedIdentityCache.names ?? []).map { " — \($0)" } ?? "")
                             + (o.outsideDeviceOrder ? " (order not established)" : "")).font(.caption)
                    }
                }
            }
            .task {
                do { recordingDevice = try await appState.caseFiles?.file.recordingDeviceID() } catch {
                    KalsmritikoshLog.ui.error("Case log: recording device not read: \(error.localizedDescription, privacy: .public)")
                }
            }
            CaseAccessLogSection(caseID: model.caseID, actor: model.actor)
        }
    }

    private var lang: PersonaLanguage { PersonaLanguage.for(WorkProfile.persona(forCase: model.caseID, AppDefaults.store)) }

    /// Persona walk 2026-12-07 — a recorded action as words ("moneyRecorded" → "Money recorded", "allegationAdded" →
    /// "Issue added" in a matter). Display only: the log and its export keep the recorded code.
    static func plainAction(_ code: String, lang: PersonaLanguage) -> String {
        guard !code.isEmpty, !code.contains(" ") else { return code }
        var words: [String] = [], current = ""
        for ch in code {
            if ch.isUppercase, !current.isEmpty { words.append(current); current = "" }
            current.append(Character(ch.lowercased()))
        }
        if !current.isEmpty { words.append(current) }
        var text = words.joined(separator: " ")
        if lang != .investigation { text = text.replacingOccurrences(of: "allegation", with: lang.issue) }
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// Ease fixes B — the case file report drawn as PDF or Word.
    private func exportReport(_ format: CaseReportDocumentFormat) {
        let named = model.named, actor = model.actor, coverage = model.coverage, requests = model.requests, money = model.money, persona = WorkProfile.persona(forCase: model.caseID), procedure = model.procedureLine, reportReads = model.reportReads
        model.exportReportDocument(appState, format: format, name: "Case file - \(s.caseHeader.title)") {
            CaseFileDocuments.caseFileReport($0, named: named, coverage: coverage, requests: requests, money: money, by: actor, persona: persona, procedure: procedure, reads: reportReads)
        }
    }
}

// MARK: - Mark privileged (Ease fixes B)

/// A document "Mark privileged…" was pressed on.
struct CasePrivilegeRequest: Identifiable, Equatable {
    var id: UUID { sourceVersionID }
    let sourceVersionID: UUID
    let name: String
}

/// Asks for the reason (and who marks it) before a document is marked privileged. Nothing is recorded without a reason.
struct MarkPrivilegedSheet: View {
    let request: CasePrivilegeRequest
    let defaultName: String
    let onConfirm: (String, String) -> Void
    let onCancel: () -> Void
    @State private var name = ""
    @State private var reason = ""

    private var ready: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mark “\(request.name)” privileged").font(.title3.bold())
            Text("The mark goes into the app's protection register with your reason. From then on an export, package or report that cites this document is refused when it is released. The mark is kept with its history; withdrawing it later needs its own reason.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("Your name (required)", text: $name)
                .accessibilityIdentifier("privilege.name")
            TextField("Why it is privileged (required), e.g. legal advice from counsel", text: $reason, axis: .vertical).lineLimit(2...4)
                .accessibilityIdentifier("privilege.reason")
            HStack {
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button("Mark privileged") { onConfirm(name.trimmingCharacters(in: .whitespacesAndNewlines), reason.trimmingCharacters(in: .whitespacesAndNewlines)) }
                    .buttonStyle(.borderedProminent)
                    .disabled(!ready)
                    .accessibilityIdentifier("privilege.confirm")
            }
        }
        .padding(20)
        .platformFrame(width: 520)
        .onAppear { name = defaultName }
    }
}

// MARK: - Make it easy A4/A5 (owner 2026-12-06): what the AI found, one click into the case

/// The people the AI found in the case's documents and not yet in the case (or in the list named by the app's rules),
/// each with the roles the AI recorded and "Add as…".
struct CaseAIPeopleSuggestions: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let have: Set<String>
    @State private var parties: [CaseAIUnderstanding.Party] = []

    var body: some View {
        let open = parties.filter { !have.contains($0.name.lowercased()) }
        Group {
            if !open.isEmpty {
                CaseSection(title: "People the AI found (\(open.count))",
                            subtitle: "Found by AI · quote checked. Add the ones who matter, in the role you decide; nothing is added by itself.") {
                    ForEach(open.prefix(40)) { p in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name)
                                if !p.roles.isEmpty { Text(p.roles.joined(separator: "; ")).font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            Menu("Add as…") {
                                ForEach(CasePersonRole.allCases) { r in
                                    Button(r.label) { add(p, role: r) }
                                }
                            }.fixedSize()
                        }
                    }
                }
                .accessibilityIdentifier("case.people.aiFound")
            }
        }
        .task(id: model.caseID) { parties = CaseAIUnderstanding.people(await appState.caseAIRecords(caseID: model.caseID)) }
    }

    private func add(_ p: CaseAIUnderstanding.Party, role: CasePersonRole) {
        let name = p.name, notes = p.roles.isEmpty ? "Found by AI (quote checked)." : "Found by AI (quote checked): " + p.roles.joined(separator: "; ")   // l10n-exempt: stored person note (a record)
        model.run(appState) { svc in
            let entity = await model.entityToLink(appState, name: name, contact: nil)   // N1 — one exact match only
            _ = try await svc.file.addPerson(caseID: model.caseID, name: name, role: role, entityID: entity, contact: nil, notes: notes, actor: model.actor)
        }
    }
}

/// The dated events the AI found in the case's documents, each with "Add to chronology" (its quote verified as for any passage).
struct CaseAIEventSuggestions: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let added: Set<String>
    @State private var events: [CaseAIRecord] = []

    var body: some View {
        let open = events.filter { e in e.document != nil && !(e.quote.map { added.contains($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? true) }
        Group {
            if !open.isEmpty {
                CaseSection(title: "Events the AI found (\(open.count))",
                            subtitle: "Found by AI · quote checked, not yet in your chronology. Add any with one click; it cites its document.") {
                    ForEach(open.prefix(60)) { e in
                        HStack(alignment: .firstTextBaseline) {
                            Text(e.dateText ?? "Undated").font(.callout.monospacedDigit()).frame(width: 130, alignment: .leading)
                            Text(e.text).font(.callout).fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            Button("Add to chronology") { add(e) }.buttonStyle(.borderless).controlSize(.small)
                                .help("Adds this event to the case chronology, citing its document.")
                        }
                    }
                }
                .accessibilityIdentifier("case.chronology.aiFound")
            }
        }
        .task(id: model.caseID) { events = CaseAIUnderstanding.timeline(await appState.caseAIRecords(caseID: model.caseID)) }
    }

    private func add(_ e: CaseAIRecord) {
        guard let quote = e.quote, let object = e.document else { return }
        let caseID = model.caseID, actor = model.actor
        let day = e.dateText.flatMap(PassageChronology.suggestedDate(in:))
        model.run(appState) { svc in
            _ = try await PassageChronology.add(caseID: caseID, objectID: object, quote: quote, text: e.text, eventDate: day,
                                                dateText: e.dateText, caseFiles: svc, actor: actor)
        }
    }
}

/// L3 (owner 2026-12-06) — a prepared case report waiting to be looked at before it is saved.
struct CaseReportPreview: Identifiable {
    let package: CaseOutputPackage
    let format: CaseReportDocumentFormat
    let name: String
    var id: UUID { package.id }
}

/// The report as it will be saved: the PDF's own pages, or the Word document's text. Nothing is written or recorded until
/// "Save…"; the save re-checks the case at that moment.
struct CaseReportPreviewSheet: View {
    let preview: CaseReportPreview
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Preview: \(preview.name).\(preview.format.fileExtension)").font(.headline)
            Text("This is the report exactly as it will be saved. Nothing is saved or recorded until you choose Save…; the case is checked again at that moment.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Group {
                if preview.format == .pdf {
                    CaseReportPDFPreview(data: preview.package.data)
                } else {
                    ScrollView {
                        Text(CaseReportDocumentRenderer.docxText(preview.package.data) ?? preview.package.text)
                            .font(.callout).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    }
                    .background(.background)
                }
            }
            .platformFrame(minWidth: 620, minHeight: 560)
            .accessibilityLabel("Report preview")
            HStack {
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("caseFile.reportPreview.cancel")
                Button("Save…", action: onSave).keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("caseFile.reportPreview.save")
            }
        }
        .padding(16)
    }
}

/// The PDF's pages, scrolled, as PDFKit draws them.
struct CaseReportPDFPreview: NSViewRepresentable {
    let data: Data
    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.document = PDFDocument(data: data)
        return view
    }
    func updateNSView(_ view: PDFView, context: Context) {}   // one sheet shows one prepared report
}

/// Owner 2026-12-06 — the case's auto-fill: the button, the "after every new document" switch, what is still marked
/// "not reviewed" (accept all, or by kind), and each run with "Undo this auto-fill".
struct CaseAutoFillPanel: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    @State private var onNewDocuments = false

    private var words: ShellWords { ShellWords.for(WorkProfile.persona(forCase: model.caseID, AppDefaults.store)) }

    /// CS3b — one complete, count-driven phrase per kind (never a kind's English label + "s").
    static func autoFillGroupTitle(_ kind: CaseAutoFillKind, count n: Int) -> String {
        switch kind {
        case .chronology: return String(localized: "\(n) chronology entries")
        case .person: return String(localized: "\(n) people")
        case .money: return String(localized: "\(n) money records")
        case .exhibit: return String(localized: "\(n) exhibits")
        case .task: return String(localized: "\(n) tasks")
        case .issueLink: return String(localized: "\(n) evidence links to an issue")
        case .statement: return String(localized: "\(n) bank statements")
        }
    }

    var body: some View {
        let pending = model.autoFillItems.filter { !$0.isAccepted }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { model.autoFill(appState) } label: { Label(words.autoFillLabel, systemImage: "wand.and.stars") }
                    .disabled(model.busy)
                    .caseMapControlHelp("Auto-fill this case")
                Toggle("Auto-fill after every new document", isOn: $onNewDocuments)
                    .toggleStyle(.switch).controlSize(.small)
                    .caseMapControlHelp("Auto-fill after every new document")
                    .onChange(of: onNewDocuments) { _, on in AppState.setAutoFillOnNewDocuments(on, caseID: model.caseID) }
            }
            Text("Puts the events, dates, people and amounts found in this case's documents into the chronology, People and Money in one step. Each item is marked “\(CaseAutoFillMark.pending)” until you accept it; findings and decisions stay yours. With AI, the AI reads the case first (asked once per case; it uses AI credits).")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if pending.isEmpty {
                CaseToolStateView(state: .empty(what: model.autoFillRuns.isEmpty ? "Nothing has been auto-filled yet." : "Every auto-filled item is accepted.",
                                                next: "Press “\(words.autoFillLabel)” after adding documents."))
            } else {
                HStack {
                    Text("Not reviewed yet: \(pending.count)").font(.headline)
                    Spacer()
                    Button("Accept all") { model.acceptAutoFill(appState, items: pending) }
                        .caseMapControlHelp("Accept all")
                }
                ForEach(CaseAutoFillKind.allCases, id: \.self) { kind in
                    let items = pending.filter { $0.kind == kind }
                    if !items.isEmpty {
                        DisclosureGroup(Self.autoFillGroupTitle(kind, count: items.count)) {
                            ForEach(items.prefix(100)) { item in
                                HStack {
                                    Text(item.label).font(.callout).lineLimit(2)
                                    Spacer()
                                    Button("Accept") { model.acceptAutoFill(appState, items: [item]) }.buttonStyle(.borderless).controlSize(.small)
                                }
                            }
                        }
                    }
                }
            }
            // Owner 2026-12-06: the persona's usual outputs, one click each (the same exports as the case's menus).
            CaseOutputsRow(model: model, idPrefix: "case.output")
            if let run = model.autoFillRuns.first(where: { !$0.isUndone }) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Last auto-fill \(ExportDateStyle.stamp(run.startedAt)) by \(run.actor): \(run.summary ?? "running")")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Undo this auto-fill") { model.undoAutoFill(appState, run: run) }
                        .caseMapControlHelp("Undo this auto-fill")
                }
            }
        }
        .accessibilityIdentifier("case.autoFill.panel")
        .task(id: model.caseID) { onNewDocuments = AppState.autoFillsOnNewDocuments(caseID: model.caseID) }
    }
}

/// Owner 2026-12-06 — the persona's usual outputs, one click each (the same exports as the case's menus). Persona walk
/// 2026-12-07: shown in the case tools' "Found in the documents" and at the top of Log & exports, where a professional
/// looks for what they hand over.
struct CaseOutputsRow: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let idPrefix: String
    @State private var showingProduction = false
    /// CS5b — the profession's own working record for this case (or, for an investigator, the case's procedure panel).
    @State private var showingSlice: PersonaSlice?
    @State private var showingProcedure = false

    var body: some View {
        if let persona = WorkProfile.persona(forCase: model.caseID), let s = model.snapshot {
            // L8 (2026-12-08): in one row when they fit, else one under the other (a larger text size, a narrow
            // window); VoiceOver reads the buttons as the group "Your outputs".
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { outputs(persona, s) }
                VStack(alignment: .leading, spacing: 4) { outputs(persona, s) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Your outputs")
            .sheet(isPresented: $showingProduction) {
                VStack(spacing: 0) {
                    HStack { Text("Production set").font(.headline); Spacer(); Button("Done") { showingProduction = false }.keyboardShortcut(.cancelAction) }
                        .padding(12)
                    Divider()
                    LegalProductionView()
                }
                .platformFrame(minWidth: 820, minHeight: 620)
            }
            .sheet(item: $showingSlice) { slice in
                PersonaSliceSheet(caseID: model.caseID, slice: slice) { showingSlice = nil }.environment(appState)
            }
            .sheet(isPresented: $showingProcedure) {
                CaseProcedurePanel(caseID: model.caseID) { showingProcedure = false }.environment(appState)
            }
        }
    }

    @ViewBuilder private func outputs(_ persona: WorkPersona, _ s: CaseFileSnapshot) -> some View {
        Text("Your outputs:").font(.caption.weight(.semibold))
        // CS5b — the profession's working record comes first: it is where the output is prepared, decided and issued.
        if let slice = PersonaSlice.forPersona(persona) {
            Button(slice.openLabel) { showingSlice = slice }
                .controlSize(.small)
                .help(slice.purpose)
                .accessibilityIdentifier("\(idPrefix).slice.\(slice.rawValue)")
        } else if persona == .investigator {
            Button(CaseContextText.text("slice.ui.inv.plan", "Investigation plan…")) { showingProcedure = true }
                .controlSize(.small)
                .help(CaseContextText.text("slice.ui.inv.plan.help", "Lines of enquiry with their actions, requests, returns and reviews, and the decision log."))
                .accessibilityIdentifier("\(idPrefix).slice.investigator")
        }
        ForEach(persona.outputs, id: \.self) { o in
            Button(o.label(for: persona)) { export(o, persona: persona, s) }
                .controlSize(.small)
                .accessibilityIdentifier("\(idPrefix).\(o.rawValue)")
        }
    }

    private func export(_ o: WorkOutput, persona: WorkPersona, _ s: CaseFileSnapshot) {
        let named = model.named, actor = model.actor, coverage = model.coverage, requests = model.requests, money = model.money, procedure = model.procedureLine, reportReads = model.reportReads
        switch o {
        case .caseReport:
            model.exportReportDocument(appState, format: .pdf, name: "\(persona.reportName(L10n.englishBundle)) - \(s.caseHeader.title)") {
                CaseFileDocuments.caseFileReport($0, named: named, coverage: coverage, requests: requests, money: money, by: actor, persona: persona, procedure: procedure, reads: reportReads)
            }
        case .exhibitList:
            model.exportDocument(appState, kind: .exhibitList, name: "Exhibits - \(s.caseHeader.title)", ext: "csv") { CaseFileDocuments.exhibitListCSV($0) }
        case .custodyReport:
            model.exportDocument(appState, kind: .custodyReport, name: "Custody - \(s.caseHeader.title)", ext: "md") { CaseFileDocuments.custodyReport($0, by: actor) }
        case .caseLog:
            model.exportDocument(appState, kind: .caseLog, name: "Case log - \(s.caseHeader.title)", ext: "csv") { CaseFileDocuments.actionLogCSV($0) }
        case .privilegeLog:
            StudioCaseLaunch.open(.privilegeStudio, from: model.caseID)
        case .siuReferral: StudioCaseLaunch.open(.siuStudio, from: model.caseID)
        case .hrReport: StudioCaseLaunch.open(.hrStudio, from: model.caseID)
        case .forensicEngagement: StudioCaseLaunch.open(.faStudio, from: model.caseID)
        case .proofArgument: StudioCaseLaunch.open(.gnStudio, from: model.caseID)
        case .factCheckMemo: StudioCaseLaunch.open(.jnStudio, from: model.caseID)
        case .researchReview: StudioCaseLaunch.open(.rsStudio, from: model.caseID)
        case .disputeFile: StudioCaseLaunch.open(.dsStudio, from: model.caseID)
        case .production: showingProduction = true
        case .claimTable:
            // Export language (CS5 follow-up): the claim table is issued in the export language through the output service.
            model.exportDocument(appState, kind: .findingsReport, name: "Claims - \(s.caseHeader.title)", ext: "csv", persona: persona)
        }
    }
}


// MARK: - Case toolbar 2026-12-20

/// The map's presentation and its drawing, as the window toolbar offers them: 2D and 3D Orbit when the 3D map is on (one
/// "Map" otherwise), then List, Table and Timeline. List, Table and Timeline need no Metal.
enum CaseDisplayChoice: String, CaseIterable, Identifiable, Hashable {
    case flat, orbit, list, table, timeline
    var id: String { rawValue }

    static func offered(spatial: Bool) -> [CaseDisplayChoice] { spatial ? allCases : allCases.filter { $0 != .orbit } }

    static func current(_ p: CaseMapWorkspaceModel.Presentation, orbit: Bool) -> CaseDisplayChoice {
        switch p {
        case .map: return orbit ? .orbit : .flat
        case .list: return .list
        case .table: return .table
        case .timeline: return .timeline
        }
    }

    var presentation: CaseMapWorkspaceModel.Presentation {
        switch self {
        case .flat, .orbit: return .map
        case .list: return .list
        case .table: return .table
        case .timeline: return .timeline
        }
    }

    /// The drawing this choice sets (nil: the drawing is kept for the next time the map is shown).
    var spatialMode: SpatialMapFeature.Mode? {
        switch self {
        case .flat: return .flat
        case .orbit: return .orbit
        default: return nil
        }
    }

    func title(spatial: Bool) -> String {
        switch self {
        case .flat: return spatial ? String(localized: "2D", bundle: L10n.bundle, comment: "3D map: the flat map drawing") : presentation.title
        case .orbit: return String(localized: "3D Orbit", bundle: L10n.bundle, comment: "3D map: the perspective map drawing you can orbit")
        default: return presentation.title
        }
    }
}

/// The case header's actions: title and icon, or the icon alone in a narrow window (VoiceOver still reads the title).
struct CaseToolbarLabelStyle: LabelStyle {
    let iconOnly: Bool
    func makeBody(configuration: Configuration) -> some View {
        if iconOnly {
            Label(configuration).labelStyle(.iconOnly)
        } else {
            Label(configuration).labelStyle(.titleAndIcon)
        }
    }
}

/// The case's section picker: segmented on the Mac (as before) and iPad; on iPhone a menu (seven sections were wider
/// than the screen, 2026-12-28).
struct CaseSectionPickerStyle: ViewModifier {
    func body(content: Content) -> some View {
        #if os(macOS)
        content.pickerStyle(.segmented)
        #else
        if PlatformDevice.isPhone { content.pickerStyle(.menu) } else { content.pickerStyle(.segmented) }
        #endif
    }
}
