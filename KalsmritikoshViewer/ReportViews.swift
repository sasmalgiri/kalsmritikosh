//
//  ReportViews.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S6 and the suggested navigation (Cases, Capture, Review, Reports) — the
//  Reports tab for the active case: issued versions with their receipts (and failed attempts, which have none); a new
//  report is reviewed first (recipient from the case's recipients, output language, approved findings, exhibits, words
//  to withhold, the problems and every withheld occurrence shown), then issued; an issued copy is written out for
//  sharing and checked against its receipt there. Nothing is sent by the app.
//

#if os(iOS) && !KALS_APP_TESTS   // the Viewer's screens; not built into the app's test bundle
import SwiftUI

struct ReportsTab: View {
    @Bindable var workspace: CaseWorkspace
    @State private var issues: [CaseReportIssue] = []
    @State private var preparing = false
    /// Pushed from the More tab (UI review 2026-12-18 I2): that stack's bar, not a second one.
    var embedded = false

    var body: some View {
        TabStack(embedded: embedded) {
            List {
                ActiveCaseBanner(workspace: workspace)
                if let c = workspace.activeCase {
                    Section(ViewerText.text("reports.issued", "Issued and attempted")) {
                        if issues.isEmpty { Text(ViewerText.text("reports.none", "No report yet.")).foregroundStyle(.secondary) }
                        ForEach(issues) { i in
                            NavigationLink { IssuedReportView(workspace: workspace, issue: i) } label: { IssueRow(issue: i) }
                        }
                    }
                    Section {
                        Button(ViewerText.text("reports.new", "Prepare a report…")) { preparing = true }.accessibilityIdentifier("reports.new")
                    } footer: {
                        Text(ViewerText.format("reports.footer", "For “%1$@”. Review comes before issue; each issue is a new version and earlier ones stay.", c.setup.title))
                    }
                } else {
                    Text(ViewerText.text("reports.chooseCase", "Choose a case above.")).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(ViewerText.text("tab.reports", "Reports"))
            .sheet(isPresented: $preparing, onDismiss: { Task { await load() } }) {
                if let c = workspace.activeCase { ReportPrepareView(workspace: workspace, standalone: c) }
            }
            .task(id: workspace.activeCaseID) { await load() }
        }
    }

    private func load() async {
        guard let id = workspace.activeCaseID else { issues = []; return }
        issues = await workspace.store.reportIssues(in: id, as: workspace.actor).value?.reversed() ?? []
    }
}

struct IssueRow: View {
    let issue: CaseReportIssue
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "v\(issue.version) · \(issue.recipient) · \(issue.language)").font(.callout)
            if issue.issued {
                Text(verbatim: "\(issue.at.formatted(date: .abbreviated, time: .shortened)) · \(issue.pageCount ?? 0) p. · SHA-256 \(issue.sha256?.prefix(12) ?? "")…").font(.caption)
            } else {
                Text(ViewerText.text("reports.failed", "Failed — not issued, no receipt")).font(.caption).foregroundStyle(.red)
            }
        }
    }
}

nonisolated enum ReportLanguages {
    /// The output languages the app carries (the same eleven as the interface; chosen separately).
    static let carried = ["en", "de", "es", "fr", "hi", "it", "ja", "ko", "pt-BR", "zh-Hans", "zh-Hant"]
    /// Owner 2026-12-22: English only in this release (the others are carried, off).
    static var all: [String] { ViewerText.otherLanguagesOn ? carried : ["en"] }
    static func name(_ code: String) -> String { Locale.current.localizedString(forIdentifier: code) ?? code }
}

struct ReportPrepareView: View {
    let workspace: CaseWorkspace
    let standalone: StandaloneCase
    @Environment(\.dismiss) private var dismiss
    @State private var recipient = ""
    @State private var language = "en"
    @State private var findings: [CaseFindingRecord] = []
    @State private var chosenFindings: Set<UUID> = []
    @State private var evidence: [EvidenceRecord] = []
    @State private var exhibits: Set<UUID> = []
    @State private var withhold = ""
    @State private var preview: CaseIssuePreview?
    @State private var result: String?
    @State private var issuing = false

    private var draft: CaseReportDraft {
        CaseReportDraft(recipient: recipient, language: language, findingIDs: findings.map(\.id).filter { chosenFindings.contains($0) },
                        exhibitIDs: evidence.map(\.id).filter { exhibits.contains($0) },
                        redactions: withhold.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(ViewerText.text("reports.audience", "Audience")) {
                    Picker(ViewerText.text("reports.recipient", "Recipient"), selection: $recipient) {
                        Text(verbatim: "—").tag("")
                        ForEach(standalone.setup.recipients, id: \.self) { Text($0).tag($0) }
                    }
                    Picker(ViewerText.text("reports.language", "Report language"), selection: $language) {
                        ForEach(ReportLanguages.all, id: \.self) { Text(ReportLanguages.name($0)).tag($0) }
                    }
                    Text(ViewerText.text("reports.language.note", "The report language is separate from the app's language and from each source's language. It changes no date, amount or country.")).font(.caption2)
                }
                Section(ViewerText.text("work.findings.title", "Findings")) {
                    ForEach(findings) { f in
                        Toggle(isOn: binding(f.id, in: $chosenFindings)) {
                            VStack(alignment: .leading) { Text(f.question); Text(CaseStatusWords.finding(f.status)).font(.caption) }
                        }
                    }
                    // UI review 2026-12-18 I1: an empty section says so.
                    if findings.isEmpty {
                        Text(ViewerText.text("reports.findings.none", "No findings in this case yet. Record them under the case's Findings.")).foregroundStyle(.secondary)
                    }
                }
                Section(ViewerText.text("reports.exhibits", "Exhibits")) {
                    ForEach(evidence) { e in Toggle(e.title, isOn: binding(e.id, in: $exhibits)) }
                    if evidence.isEmpty {
                        Text(ViewerText.text("case.evidence.none", "No evidence in this case yet.")).foregroundStyle(.secondary)
                    }
                }
                Section {
                    TextField(ViewerText.text("reports.withhold", "Words to withhold from this recipient, one per line"), text: $withhold, axis: .vertical)
                } footer: {
                    Text(ViewerText.text("reports.withhold.note", "Withheld words are removed from the issued copy, not covered over."))
                }
                Section {
                    Button(ViewerText.text("reports.preview", "Review")) { Task { await review() } }.disabled(recipient.isEmpty)
                }
                if let p = preview { PreviewSections(preview: p) }
                if let p = preview, p.problems.isEmpty {
                    Section {
                        Button(ViewerText.text("reports.issue", "Issue this version")) { Task { await issue() } }.disabled(issuing)
                            .accessibilityIdentifier("reports.issue")
                    }
                }
                if let result { Section { Text(result) } }
            }
            .navigationTitle(ViewerText.text("reports.new.title", "Prepare a report"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(ViewerText.text("common.close", "Close")) { dismiss() } } }
            .task { await load() }
            .onChange(of: draft) { _, _ in preview = nil }
        }
    }

    private func binding(_ id: UUID, in set: Binding<Set<UUID>>) -> Binding<Bool> {
        Binding(get: { set.wrappedValue.contains(id) }, set: { on in if on { set.wrappedValue.insert(id) } else { set.wrappedValue.remove(id) } })
    }

    private func load() async {
        let s = workspace.store, a = workspace.actor
        findings = await s.findings(in: standalone.id, as: a).value ?? []
        chosenFindings = Set(findings.filter { $0.status == .approved }.map(\.id))
        evidence = await s.evidenceList(in: standalone.id, as: a).value ?? []
    }

    private func review() async {
        switch await workspace.store.previewReport(draft, in: standalone.id, as: workspace.actor) {
        case .available(let p): preview = p; result = nil
        case .unavailable(let u): result = CaseWords.reason(u.reason)
        }
    }

    private func issue() async {
        issuing = true; defer { issuing = false }
        switch await workspace.store.issueReport(draft, in: standalone.id, as: workspace.actor) {
        case .available(let i): result = ViewerText.format("reports.issued.ok", "Version %1$@ issued and read back (%2$@ pages).", String(i.version), String(i.pageCount ?? 0))
        case .unavailable(let u): result = u.reason == .interrupted ? ViewerText.text("reports.issued.failed", "The report could not be made and read back. It was recorded as failed; no receipt was made.") : CaseWords.reason(u.reason)
        }
    }
}

struct PreviewSections: View {
    let preview: CaseIssuePreview
    var body: some View {
        if !preview.problems.isEmpty {
            Section(ViewerText.text("reports.problems", "Before it can be issued")) {
                ForEach(Array(preview.problems.enumerated()), id: \.offset) { _, p in Text(Self.words(p)).foregroundStyle(.orange) }
            }
        }
        if !preview.withheld.isEmpty {
            Section(ViewerText.text("reports.withheldFound", "Withheld from this recipient (will be removed)")) {
                ForEach(Array(preview.withheld.enumerated()), id: \.offset) { _, w in
                    VStack(alignment: .leading) { Text(w.term).font(.caption.bold()); Text(w.excerpt).font(.caption) }
                }
            }
        }
        Section(ViewerText.text("reports.content", "Content")) {
            ForEach(Array(preview.lines.enumerated()), id: \.offset) { _, l in
                Text(l.text).font(l.style == .title ? .headline : l.style == .heading ? .subheadline.bold() : l.style == .small ? .caption : .callout)
            }
        }
    }

    static func words(_ p: CaseReportProblem) -> String {
        switch p {
        case .noFindings: return ViewerText.text("problem.noFindings", "Choose at least one finding.")
        case .findingNotApproved: return ViewerText.text("problem.notApproved", "A chosen finding is not approved.")
        case .findingNeedsReview: return ViewerText.text("problem.needsReview", "A chosen finding cites a source that changed; review it first.")
        case .recipientNotInCase: return ViewerText.text("problem.recipient", "The recipient is not one of the case's recipients.")
        case .referenceNotCurrent: return ViewerText.text("problem.reference", "A reference points at a page that is no longer in the newest version.")
        case .referenceTextChanged: return ViewerText.text("problem.referenceTextChanged", "A reference quotes page text that was corrected after it was cited; review it first.")
        case .exhibitNotInCase: return ViewerText.text("problem.exhibit", "An exhibit is not in this case.")
        case .recordNotAccepted: return ViewerText.text("problem.recordNotAccepted", "A record is not accepted by a reviewer at its newest revision.")
        case .restrictedRecord: return ViewerText.text("problem.restrictedRecord", "A restricted record never leaves the case.")
        case .restrictedEvidence: return ViewerText.text("problem.restrictedEvidence", "A restricted item, or text read from it, leaves the case only when it is included on purpose for a recipient allowed to see it.")
        case .professional(let rule): return ProfessionalJobWords.rule(rule)
        case .competingDecisions(let n): return ViewerText.format("problem.competing", "%1$@ decision(s) were made differently on another device. Choose which stands under Devices and copies first.", String(n))
        }
    }
}

struct IssuedReportView: View {
    let workspace: CaseWorkspace
    let issue: CaseReportIssue
    @State private var exported: URL?
    @State private var check: CaseReportCheck?
    @State private var problem: String?

    var body: some View {
        List {
            Section {
                LabeledContent(ViewerText.text("reports.version", "Version"), value: String(issue.version))
                LabeledContent(ViewerText.text("reports.recipient", "Recipient"), value: issue.recipient)
                LabeledContent(ViewerText.text("reports.language", "Report language"), value: ReportLanguages.name(issue.language))
                LabeledContent(ViewerText.text("reports.template", "Template"), value: issue.template)
                LabeledContent(ViewerText.text("reports.withheldCount", "Withheld words"), value: String(issue.redactionCount))
                LabeledContent(ViewerText.text("reports.issuedBy", "Issued by"), value: issue.actor)
                if let sha = issue.sha256 { Text(verbatim: "SHA-256 \(sha)").font(.caption2.monospaced()) }
                if let r = issue.receipt { Text(verbatim: (r.isIntact ? "✓ " : "✗ ") + ViewerText.text("reports.receipt", "Receipt") + " \(r.digest.prefix(16))…").font(.caption) }
                if !issue.issued { Text(ViewerText.text("reports.failed", "Failed — not issued, no receipt")).foregroundStyle(.red) }
            }
            if issue.issued {
                Section {
                    Button(ViewerText.text("reports.export", "Make a copy to share and check it")) { Task { await export() } }
                    if let check { Text(Self.words(check)).font(.callout).foregroundStyle(check.passed ? .green : .red) }
                    if let exported, check?.passed == true {
                        ShareLink(item: exported) { Label(ViewerText.text("reports.share", "Share the PDF…"), systemImage: "square.and.arrow.up") }
                    }
                }
            }
            Section(ViewerText.text("report.references", "Source references")) {
                ForEach(issue.references, id: \.label) { r in
                    Text(verbatim: "[\(r.label)] \(r.title) — v\(r.version) · \(CaseStore.place(r, Locale.current.language.languageCode?.identifier ?? "en"))").font(.caption)
                }
            }
            if let problem { Section { Text(problem).foregroundStyle(.red) } }
        }
        .navigationTitle(ViewerText.format("reports.title.version", "Report v%1$@", String(issue.version)))
        .onDisappear { if let exported { try? FileManager.default.removeItem(at: exported) } }
    }

    private func export() async {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("reports-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("report-v\(issue.version).pdf")
        switch await workspace.store.exportIssued(issue.id, to: url, as: workspace.actor) {
        case .available(let c): check = c; exported = url
        case .unavailable(let u): problem = CaseWords.reason(u.reason)
        }
    }

    static func words(_ c: CaseReportCheck) -> String {
        if c.passed { return ViewerText.format("reports.check.ok", "Checked: the copy's bytes match the receipt; %1$@ pages numbered in order; every reference found; no withheld word.", String(c.pageCount)) }
        return ViewerText.text("reports.check.bad", "The copy does not match its receipt. Do not share it; make the copy again.")
    }
}
#endif
