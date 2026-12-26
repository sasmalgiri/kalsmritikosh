//
//  CaseMapUnifiedTools.swift
//  Kalsmritikosh
//
//  Unified-path program S3 (owner 2026-11-22) — two Case tools that connect built-but-unused code:
//  "Study deeper" (AI-28, the on-demand Tier 3 deep study) and "Check against saved lists" (IN-20,
//  CaseEnrichment's local adapter). Not tested yet (owner 2026-11-22: implement now, test later).
//

import SwiftUI
import os

/// Unified path AI-28 (owner 2026-11-22) — not tested yet.
struct CaseStudyDeeperTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    @State private var people: [CasePersonIdentityView] = []
    @State private var state: CaseToolState = .loading
    @State private var running = false
    @State private var notice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CaseToolStateView(state: state)
            if !people.isEmpty {
                Text(String(localized: "\(people.count) people in the case", bundle: L10n.bundle)).font(.headline)
                ForEach(people.prefix(25), id: \.person.id) { v in
                    Text(v.person.name).font(.callout)
                }
                Button(running ? "Studying…" : "Study these people deeper") { Task { await run() } }
                    .disabled(running)
                    .help("Rebuild what the app has distilled about each person from the documents, now.")
                    .accessibilityIdentifier("case.tools.studyDeeper.run")
            }
            if let notice { Text(notice).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .task { await load() }
    }

    private func load() async {
        guard let file = appState.caseFiles?.file else {
            state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then reopen Case tools.", bundle: L10n.bundle)); return
        }
        do {
            people = try await file.identityViews(caseID: caseID)
            state = people.isEmpty ? .empty(what: String(localized: "No people are recorded in this case.", bundle: L10n.bundle), next: String(localized: "Add people in People in the case, then come back.", bundle: L10n.bundle)) : .ready
        } catch {
            KalsmritikoshLog.ui.error("Study deeper: people not read: \(error.localizedDescription, privacy: .public)")
            state = .failed(reason: error.localizedDescription, next: String(localized: "Reopen Case tools.", bundle: L10n.bundle))
        }
    }

    private func run() async {
        running = true
        defer { running = false }
        let n = await appState.studyDeeper(subjects: people.map { (kind: .person, identifier: $0.person.name) },
                                           triggeringObjectID: nil)
        // Unified path IN-16 (owner 2026-11-22) — not tested yet: the case's documents go on the deep-study queue too.
        let queued = await appState.enqueueDeepStudy(caseID: caseID)
        if n == 0 && queued == 0 {
            notice = String(localized: "Nothing was studied: the app has no memory distiller ready, or nothing new was found for these people.", bundle: L10n.bundle)
            return
        }
        var parts = [String(localized: "\(n) people studied or queued for deeper study.", bundle: L10n.bundle, comment: "Study deeper; the argument is a number of people")]
        if queued > 0 {
            parts.append(String(localized: "\(queued) documents of the case queued for deep study in the background.", bundle: L10n.bundle, comment: "Study deeper; the argument is a number of documents"))
        }
        parts.append(String(localized: "Their distilled memory refreshes in Ask and the briefing.", bundle: L10n.bundle))
        notice = parts.joined(separator: " ")
    }
}

/// Unified path IN-20 (owner 2026-11-22) — not tested yet.
struct CaseLocalEnrichmentTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    @State private var people: [CasePersonIdentityView] = []
    @State private var state: CaseToolState = .loading
    @State private var results: [(name: String, result: CaseEnrichmentResult)] = []
    @State private var running = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CaseToolStateView(state: state)
            if !people.isEmpty {
                Button(running ? String(localized: "Checking…", bundle: L10n.bundle) : String(localized: "Check \(people.count) people against the saved lists", bundle: L10n.bundle)) { Task { await run() } }
                    .disabled(running)
                    .help("Match each name against the sanctions lists saved on this Mac. Nothing is sent.")
                    .accessibilityIdentifier("case.tools.enrichment.run")
            }
            ForEach(Array(results.enumerated()), id: \.offset) { _, r in
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.name).font(.callout.weight(.semibold))
                    Text(r.result.summary).font(.caption).foregroundStyle(r.result.status == .matches ? .orange : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(r.result.candidates.prefix(5).enumerated()), id: \.offset) { _, c in
                        Text(c.exact ? "• \(c.label) — \(c.detail)" : "• \(c.label) — \(c.detail) (similar name)").font(.caption2)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard let file = appState.caseFiles?.file else {
            state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then reopen Case tools.", bundle: L10n.bundle)); return
        }
        do {
            people = try await file.identityViews(caseID: caseID)
            state = people.isEmpty ? .empty(what: String(localized: "No people are recorded in this case.", bundle: L10n.bundle), next: String(localized: "Add people in People in the case, then come back.", bundle: L10n.bundle)) : .ready
        } catch {
            KalsmritikoshLog.ui.error("Local enrichment: people not read: \(error.localizedDescription, privacy: .public)")
            state = .failed(reason: error.localizedDescription, next: String(localized: "Reopen Case tools.", bundle: L10n.bundle))
        }
    }

    private func run() async {
        running = true
        defer { running = false }
        var out: [(name: String, result: CaseEnrichmentResult)] = []
        for v in people.prefix(50) {
            out.append((v.person.name, await appState.localSanctionsCheck(v.person.name)))
        }
        results = out
    }
}

/// Unified path AI-37 (owner 2026-11-22, round 2) — not tested yet. The case's kept AI suggestions on a screen.
struct CaseAISuggestionsTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    @State private var state: CaseToolState = .loading
    @State private var kept: (body: String, items: Int, dropped: Int, at: Date)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CaseToolStateView(state: state)
            if let kept {
                Text(Self.keptLine(items: kept.items, dropped: kept.dropped, at: kept.at))
                    .font(.caption).foregroundStyle(.secondary)
                Text(kept.body.replacingOccurrences(of: "## AI suggestions\n", with: ""))
                    .font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
        }
        .task { await load() }
    }

    private static func keptLine(items: Int, dropped: Int, at: Date) -> String {
        let when = at.formatted(date: .abbreviated, time: .shortened)
        if dropped > 0 {
            return String(localized: "Suggestions kept: \(items), left out: \(dropped) (they did not cite or quote the case's documents) · \(when)", bundle: L10n.bundle, comment: "AI suggestions; arguments: suggestions kept, suggestions left out, when they were made")
        }
        return String(localized: "\(items) suggestions kept · \(when)", bundle: L10n.bundle, comment: "AI suggestions; arguments: number kept, when they were made")
    }

    private func load() async {
        guard let db = appState.database else {
            state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then reopen Case tools.", bundle: L10n.bundle)); return
        }
        do {
            kept = try await CaseBriefingRepository(database: db).latestAISuggestions(caseID: caseID)
            state = kept == nil ? .empty(what: String(localized: "No AI suggestions yet.", bundle: L10n.bundle), next: String(localized: "Ask a question in this case with AI set up; the suggestions are made once per set of case documents, after the answer.", bundle: L10n.bundle)) : .ready
        } catch {
            KalsmritikoshLog.ui.error("AI suggestions not read: \(error.localizedDescription, privacy: .public)")
            state = .failed(reason: error.localizedDescription, next: String(localized: "Reopen Case tools.", bundle: L10n.bundle))
        }
    }
}

/// Unified path REASON-17 (owner 2026-11-22, round 2) — not tested yet. The scope ledger with a Stale badge.
struct CaseScopeCheckTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    @State private var state: CaseToolState = .loading
    @State private var rows: [InvestigationAnswerService.ScopeArtifactStatus] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CaseToolStateView(state: state)
            if !rows.isEmpty {
                let stale = rows.filter(\.stale).count
                Text(stale == 0 ? "Everything below was made under the case's current scope." : "Made under an earlier scope: \(stale) of \(rows.count).")
                    .font(.headline)
                ForEach(rows) { r in
                    HStack {
                        Text(Self.label(r.kind)).font(.callout)
                        Text(String(r.artifactID.prefix(8))).font(.caption.monospaced()).foregroundStyle(.secondary)
                        Text(r.recordedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        if r.stale {
                            Text("Stale").font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Color.orange.opacity(0.18), in: Capsule()).foregroundStyle(.orange)
                                .help("Made before the case's documents or scope changed. Check it again before relying on it.")
                        }
                    }
                }
            }
        }
        .task { await load() }
    }

    static func label(_ k: InvestigationScopeArtifactKind) -> String {
        switch k {
        case .ask: return String(localized: "Answer", bundle: L10n.bundle, comment: "Kind of thing made in a case (scope check)")
        case .methodRun: return String(localized: "Method", bundle: L10n.bundle, comment: "Kind of thing made in a case (scope check)")
        case .workbenchDataset: return String(localized: "Data set", bundle: L10n.bundle, comment: "Kind of thing made in a case (scope check)")
        case .workProduct: return String(localized: "Work product", bundle: L10n.bundle, comment: "Kind of thing made in a case (scope check)")
        }
    }

    private func load() async {
        guard let answers = appState.investigationAnswers else {
            state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then reopen Case tools.", bundle: L10n.bundle)); return
        }
        do {
            rows = try await answers.scopeArtifactStatus(caseID: caseID).sorted { $0.recordedAt > $1.recordedAt }
            state = rows.isEmpty ? .empty(what: String(localized: "Nothing has been made in this case yet.", bundle: L10n.bundle), next: String(localized: "Ask a question or run a method; it appears here with its scope.", bundle: L10n.bundle)) : .ready
        } catch {
            KalsmritikoshLog.ui.error("Scope check not read: \(error.localizedDescription, privacy: .public)")
            state = .failed(reason: error.localizedDescription, next: String(localized: "Reopen Case tools.", bundle: L10n.bundle))
        }
    }
}

// MARK: - ALCOA ALC-02 (owner 2026-11-24): Review AI findings

/// Every AI finding of the case with its run and model, and the person's accept / reject / correct (append-only: a new
/// decision is a new row, the latest counts). Reports: "Copy final" (accepted or corrected only) or "Copy draft" (all).
/// Small expressions on purpose (Xcode 26 CI type-check budget).
struct CaseAIReviewTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    @State private var state: CaseToolState = .loading
    @State private var records: [CaseAIRecord] = []
    @State private var latest: [UUID: CaseAIRecordRepository.DecisionRecord] = [:]
    @State private var runs: [UUID: CaseAIRecordRepository.Run] = [:]
    @State private var reason = ""
    @State private var correction = ""
    @State private var notice: String?
    /// ALCOA ALC-18 — the writes the checker refused, with its reason.
    @State private var refused: [CaseAIRecordRepository.RejectedRecord] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CaseToolStateView(state: state)
            if let notice { Text(notice).font(.caption).foregroundStyle(.secondary) }
            if !records.isEmpty { controls }
            ForEach(records) { r in row(r) }
            if !refused.isEmpty { refusedList }
        }
        .task { await load() }
    }

    private var refusedList: some View {
        DisclosureGroup("Writes the checker refused: \(refused.count)") {
            ForEach(refused) { w in
                Text(CaseAIReviewText.refused(w)).font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(.caption)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Reason (needed to reject or correct)", text: $reason).textFieldStyle(.roundedBorder)
            TextField("Corrected wording (for Correct)", text: $correction).textFieldStyle(.roundedBorder)
            HStack {
                Button("Copy final report") { Task { await copy(final: true) } }.caseMapControlHelp("Copy final report")
                Button("Copy draft report") { Task { await copy(final: false) } }.caseMapControlHelp("Copy draft report")
                Text("\(decidedCount) of \(records.count) decided").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var decidedCount: Int { records.filter { latest[$0.id] != nil }.count }

    private func row(_ r: CaseAIRecord) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(r.text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Text(provenance(r)).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text(decisionLine(r)).font(.caption2).foregroundStyle(latest[r.id] == nil ? .orange : .secondary)
            HStack {
                Button("Accept") { Task { await decide(r, .accept) } }.caseMapControlHelp("Accept this AI finding")
                Button("Reject") { Task { await decide(r, .reject) } }.caseMapControlHelp("Reject this AI finding")
                Button("Correct") { Task { await decide(r, .correct) } }.caseMapControlHelp("Correct this AI finding")
            }
            .controlSize(.small)
        }
        .padding(6)
        .background(Color.secondary.opacity(0.06), in: .rect(cornerRadius: 6))
    }

    private func provenance(_ r: CaseAIRecord) -> String {
        CaseAIReviewText.provenance(r, run: r.runID.flatMap { runs[$0] })
    }

    private func decisionLine(_ r: CaseAIRecord) -> String {
        CaseAIReviewText.decision(latest[r.id])
    }

    private func load() async {
        guard let db = appState.database else {
            state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then reopen Case tools.", bundle: L10n.bundle)); return
        }
        let repo = CaseAIRecordRepository(database: db)
        do {
            records = try await repo.records(caseID: caseID)
            if !records.isEmpty { await CaseAccessLog.note(db, caseID: caseID, kind: .aiFindingsReviewed, actor: actor) }   // ALCOA ALC-11
            latest = try await repo.latestDecisions(caseID: caseID)
            refused = try await repo.rejected(caseID: caseID)
            runs = Dictionary(try await repo.runs(caseID: caseID).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            state = records.isEmpty ? .empty(what: String(localized: "No AI findings in this case yet.", bundle: L10n.bundle), next: String(localized: "Ask a question in this case with AI set up; the AI records what it finds, each quote checked, for you to review here.", bundle: L10n.bundle)) : .ready
        } catch {
            KalsmritikoshLog.ui.error("AI findings not read: \(error.localizedDescription, privacy: .public)")
            state = .failed(reason: error.localizedDescription, next: String(localized: "Reopen Case tools.", bundle: L10n.bundle))
        }
    }

    private func decide(_ r: CaseAIRecord, _ d: CaseAIRecordRepository.Decision) async {
        guard let db = appState.database else { return }
        do {
            try await CaseAIRecordRepository(database: db).decide(caseID: caseID, recordID: r.id, d, correctedText: correction,
                                                                  reason: reason, approver: actor)
            notice = String(localized: "Recorded: \(d.rawValue) by \(actor).", bundle: L10n.bundle)
            reason = ""; correction = ""
            await load()
        } catch {
            KalsmritikoshLog.ui.error("AI finding decision not recorded: \(error.localizedDescription, privacy: .public)")
            notice = error.localizedDescription
        }
    }

    private func copy(final: Bool) async {
        guard let db = appState.database else { return }
        do {
            let text = CaseAIRecordRepository.reportText(try await CaseAIRecordRepository(database: db).reportRecords(caseID: caseID, final: final), final: final)
            if AIFindingsCopy.copy(text) { notice = final ? String(localized: "Final report copied.", bundle: L10n.bundle) : String(localized: "Draft report copied.", bundle: L10n.bundle) }
        } catch {
            KalsmritikoshLog.ui.error("AI findings report not made: \(error.localizedDescription, privacy: .public)")
            notice = error.localizedDescription
        }
    }
}

/// The review list's wording (testable without a view).
nonisolated enum CaseAIReviewText {
    /// ALCOA ALC-18 — one refused write: what the AI sent and why the checker refused it (never shown as a finding).
    static func refused(_ w: CaseAIRecordRepository.RejectedRecord) -> String {
        let tool = w.tool
        var head: String
        if let d = w.document {
            head = String(localized: "Refused \(tool) (Document \(d))", bundle: L10n.bundle, comment: "AI write the checker refused; arguments: the tool, the document number")
        } else {
            head = String(localized: "Refused \(tool)", bundle: L10n.bundle, comment: "AI write the checker refused; the argument is the tool")
        }
        if let t = w.text, !t.isEmpty { head += ": \u{201C}\(t)\u{201D}" }
        var parts = [head]
        if let q = w.quote, !q.isEmpty {
            let quote = String(q.prefix(160))
            parts.append(String(localized: "quote \u{201C}\(quote)\u{201D}", bundle: L10n.bundle, comment: "AI write the checker refused; the argument is the quoted passage"))
        }
        let reason = w.reason
        parts.append(String(localized: "reason: \(reason)", bundle: L10n.bundle, comment: "AI write the checker refused; the argument is why"))
        parts.append(ExportDateStyle.stamp(w.recordedAt))
        if let m = w.modelServed {
            parts.append(String(localized: "answered by \(m)", bundle: L10n.bundle, comment: "Which AI answered; the argument is its name"))
        }
        return parts.joined(separator: " · ")
    }

    static func provenance(_ r: CaseAIRecord, run: CaseAIRecordRepository.Run?) -> String {
        var parts = [String(localized: "Found by AI · quote checked", bundle: L10n.bundle)]
        if r.origin == "picture" {
            parts.append(String(localized: "case picture", bundle: L10n.bundle, comment: "Where an AI finding was made"))
        } else {
            parts.append(String(localized: "while answering a question", bundle: L10n.bundle, comment: "Where an AI finding was made"))
        }
        if let m = r.modelRequested { parts.append(String(localized: "asked: \(m)", bundle: L10n.bundle, comment: "Which AI was asked; the argument is its name")) }
        if let m = r.modelServed {
            let fallback = r.modelRequested.map { $0 != m } == true
            if fallback {
                parts.append(String(localized: "answered by \(m) (fallback)", bundle: L10n.bundle, comment: "Which AI answered, another than the one asked; the argument is its name"))
            } else {
                parts.append(String(localized: "answered by \(m)", bundle: L10n.bundle, comment: "Which AI answered; the argument is its name"))
            }
        }
        if let who = r.requestedBy { parts.append(String(localized: "asked by \(who)", bundle: L10n.bundle, comment: "Who asked; the argument is a person's name")) }
        if r.runID == nil {
            parts.append(String(localized: "run not recorded (made before runs were kept)", bundle: L10n.bundle))
        } else if let run {
            let started = run.startedAt.formatted(date: .abbreviated, time: .shortened)
            let runState = run.state
            parts.append(String(localized: "run \(started), \(runState)", bundle: L10n.bundle, comment: "An AI run; arguments: when it started, its state"))
        }
        return parts.joined(separator: " · ")
    }

    static func decision(_ d: CaseAIRecordRepository.DecisionRecord?) -> String {
        guard let d else { return String(localized: "Not reviewed yet — a draft report only.", bundle: L10n.bundle) }
        let when = d.decidedAt.formatted(date: .abbreviated, time: .shortened)
        let approver = d.approver
        let reason = d.reason ?? ""
        switch d.decision {
        case .accept:
            return String(localized: "Accepted by \(approver), \(when).", bundle: L10n.bundle, comment: "AI finding decision; arguments: who, when")
        case .reject:
            return String(localized: "Rejected by \(approver), \(when): \(reason)", bundle: L10n.bundle, comment: "AI finding decision; arguments: who, when, why")
        case .correct:
            let corrected = d.correctedText ?? ""
            return String(localized: "Corrected by \(approver), \(when): “\(corrected)” — \(reason)", bundle: L10n.bundle, comment: "AI finding decision; arguments: who, when, the corrected wording, why")
        }
    }
}

// MARK: - ALCOA ALC-13 (owner 2026-11-24): Data integrity report

/// What the app recorded for this case, principle by principle; exported (archival PDF + JSON + manifest, certified, or one
/// password-protected ZIP) into a folder the person chooses. Small expressions on purpose (Xcode 26 CI type-check budget).
struct CaseIntegrityReportTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    @State private var state: CaseToolState = .ready
    @State private var report: CaseIntegrityReport?
    @State private var password = ""
    @State private var notice: String?
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CaseToolStateView(state: state)
            HStack {
                Button(working ? "Working…" : "Make the data integrity report") { Task { await make() } }
                    .disabled(working).caseMapControlHelp("Make the data integrity report")
                Button("Export the data integrity report…") { Task { await export() } }
                    .disabled(report == nil || working).caseMapControlHelp("Export the data integrity report…")
            }
            SecureField("Password for an encrypted ZIP (optional, 8 characters or more)", text: $password).textFieldStyle(.roundedBorder)
            if let notice { Text(notice).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            if let report { IntegrityReportBody(report: report) }
        }
    }

    private func make() async {
        working = true
        defer { working = false }
        do {
            let r = try await appState.dataIntegrityReport(caseID: caseID, actor: actor)
            report = r
            state = r.documents.isEmpty ? .empty(what: String(localized: "This case has no documents yet, so there is little to report.", bundle: L10n.bundle), next: String(localized: "Add documents to the case, then make the report again.", bundle: L10n.bundle)) : .ready
        } catch {
            KalsmritikoshLog.ui.error("Integrity report not made: \(error.localizedDescription, privacy: .private)")
            state = CaseToolState.from(error, doing: String(localized: "making the data integrity report", bundle: L10n.bundle))
        }
    }

    private func export() async {
        guard let report, let parent = IntegrityExportFolder.choose() else { return }
        working = true
        defer { working = false }
        let scoped = parent.startAccessingSecurityScopedResource()
        defer { if scoped { parent.stopAccessingSecurityScopedResource() } }
        do {
            // CS5 §7 — the paper comes from the case (its country, then its pack), never from the Mac's region.
            let inputs = try await appState.caseOutputs?.issuanceInputs(caseID: caseID)
            let paper = CaseIssuanceDefaults.paper(deliverable: CaseDeliverable(templateID: "integrityReport", version: "1"), context: inputs?.context, pack: inputs?.pack).0
            let out = try await report.export(into: parent, password: password.isEmpty ? nil : password, database: appState.database, paper: paper)
            if let db = appState.database { await CaseAccessLog.note(db, caseID: caseID, kind: .exportCreated, actor: actor) }
            notice = IntegrityExportFolder.line(out)
            password = ""
        } catch {
            KalsmritikoshLog.ui.error("Integrity report not exported: \(error.localizedDescription, privacy: .private)")
            notice = error.localizedDescription
        }
    }
}

/// The report on screen: the summary first, then each principle.
struct IntegrityReportBody: View {
    let report: CaseIntegrityReport
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(CaseIntegrityReport.wording).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Summary").font(.headline)
            ForEach(report.summary, id: \.self) { Text("• " + $0).font(.callout).fixedSize(horizontal: false, vertical: true) }
            ForEach(report.principles, id: \.name) { p in principle(p) }
        }
    }

    private func principle(_ p: CaseIntegrityReport.Principle) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(p.name).font(.subheadline.weight(.semibold))
            ForEach(p.lines, id: \.self) { Text("• " + $0).font(.caption).fixedSize(horizontal: false, vertical: true) }
        }
    }
}
