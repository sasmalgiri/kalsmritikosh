//
//  CompanionExportSheet.swift
//  Kalsmritikosh
//
//  iOS gap analysis 2026-12-13, C03 (Mac side) — the explicit choice of what travels to a phone, with a preview: a
//  personal full archive (your own devices), or one case's package for a named recipient (the case, the recipient, the
//  permission, the documents that go and those left out with the reason). Originals are off by default (C02) and, when
//  included, are encrypted inside the package with their names.
//

import SwiftUI
import os

struct CompanionExportSheet: View {
    @Environment(AppState.self) private var appState
    let onExport: (CompanionExportScope, Bool) -> Void
    let onCancel: () -> Void

    enum Choice: String, CaseIterable, Identifiable { case casePackage, personal; var id: String { rawValue } }
    @State private var choice: Choice = .casePackage
    @State private var cases: [InvestigationCase] = []
    @State private var caseID: UUID?
    @State private var recipient = ""
    @State private var purpose = ""
    /// C03 §4 — the selected case's disclosure history (prepared / exported / failed / sent / received).
    @State private var history: [(record: CompanionDisclosureRecord, status: CompanionDisclosureStatus)] = []
    @State private var permitted = false
    @State private var includeOriginals = false
    @State private var preview: CompanionPackagePreview?
    @State private var problem: String?
    @State private var loading = false
    /// C03 (2026-12-13) — the versioned review the permission is given for; rebuilt (and the permission cleared) whenever
    /// the case, the recipient or the originals choice changes. A late answer for an earlier selection is discarded.
    @State private var review: CompanionDisclosureReview?
    @State private var selection = 0

    private var ready: Bool {
        switch choice {
        case .personal: return true
        case .casePackage:
            return caseID != nil && permitted && review != nil && !recipient.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && (preview?.included.isEmpty == false)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(CaseContextText.text("companion.export.title", "Export for iPhone or iPad")).font(.title3.bold()).padding([.top, .horizontal], 20)
            Form {
                Picker(CaseContextText.text("companion.export.what", "What to send"), selection: $choice) {
                    Text(CaseContextText.text("companion.export.case", "One case, for someone")).tag(Choice.casePackage)
                    Text(CaseContextText.text("companion.export.personal", "My whole library, for my own devices")).tag(Choice.personal)
                }
                .pickerStyle(.platformRadioGroup)
                if choice == .personal {
                    Text(CaseContextText.text("companion.export.personalNote", "Everything in this library travels: every case, document and passage. Choose this only for your own iPhone or iPad — never to give to someone else."))
                        .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                } else {
                    Picker(CaseContextText.text("companion.export.caseLabel", "Case"), selection: $caseID) {
                        Text(CaseContextText.text("companion.export.choose", "Choose a case")).tag(UUID?.none)
                        ForEach(cases) { Text($0.title).tag(UUID?.some($0.id)) }
                    }
                    TextField(CaseContextText.text("companion.export.recipient", "Recipient"), text: $recipient)
                    TextField(CaseContextText.text("companion.export.purpose", "Purpose (why it is given)"), text: $purpose)
                    Toggle(CaseContextText.text("companion.export.permission", "I may give this case's documents to this recipient"), isOn: $permitted)
                    casePreview
                    disclosureHistory
                }
                Toggle(CaseContextText.text("companion.export.originals", "Include original files"), isOn: $includeOriginals)
                Text(CaseContextText.text("companion.export.originalsNote", "Off by default. When included, the original files and their names are encrypted inside the package with the passphrase you set next, like the passages."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let problem { Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button(CaseContextText.text("companion.export.cancel", "Cancel")) { onCancel() }.keyboardShortcut(.cancelAction)
                Button(CaseContextText.text("companion.export.go", "Export…")) {
                    let scope: CompanionExportScope = choice == .personal ? .personalArchive
                        : .casePackage(caseID: caseID ?? UUID(), recipient: recipient.trimmingCharacters(in: .whitespacesAndNewlines), approved: review)
                    onExport(scope, includeOriginals)
                }
                .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).disabled(!ready)
                .accessibilityIdentifier("companion.export.go")
            }
            .padding(20)
        }
        .platformFrame(width: 620, height: 640)
        .task { await loadCases() }
        .onChange(of: caseID) { _, _ in Task { await loadPreview() } }
        .onChange(of: recipient) { _, _ in Task { await loadPreview() } }
        .onChange(of: purpose) { _, _ in Task { await loadPreview() } }
        .onChange(of: includeOriginals) { _, _ in Task { await loadPreview() } }
    }

    @ViewBuilder private var casePreview: some View {
        if loading {
            ProgressView()
        } else if let p = preview {
            Section(CaseContextText.text("companion.export.goes", "What goes")) {
                Text(CaseContextText.text("companion.export.only", "Only this case's documents, their passages and their search index. No other case, person, summary, history or report is in the package."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                ForEach(p.included.prefix(50), id: \.self) { Label($0.title, systemImage: "doc.text").font(.callout) }
                if p.included.count > 50 { Text(verbatim: "+\(p.included.count - 50)").font(.caption).foregroundStyle(.secondary) }
                if p.included.isEmpty { Text(CaseContextText.text("companion.export.none", "No document of this case may be sent.")).foregroundStyle(.orange) }
            }
            if !p.excluded.isEmpty {
                Section(CaseContextText.text("companion.export.left", "Left out")) {
                    ForEach(p.excluded, id: \.self) { e in
                        LabeledContent(e.title, value: Self.reason(e.reason)).font(.callout)
                    }
                }
            }
        }
    }

    /// C03 §4 — what left this case before: each issue, its state told apart (prepared, exported, sent, received), and
    /// the person's own record of sending or receipt. The recipient is shown only to someone who may export.
    @ViewBuilder private var disclosureHistory: some View {
        if !history.isEmpty {
            Section(CaseContextText.text("companion.disclosure.history", "Disclosure history")) {
                ForEach(history, id: \.record.issueID) { entry in
                    historyRow(entry.record, entry.status)
                }
            }
        }
    }

    private func historyRow(_ r: CompanionDisclosureRecord, _ status: CompanionDisclosureStatus) -> some View {
        let who = r.recipient ?? CaseContextText.text("companion.disclosure.recipientWithheld", "Recipient withheld")
        let when = r.steps.first?.at.formatted(date: .abbreviated, time: .shortened) ?? ""
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "\(who) · \(when)").font(.callout)
            Text(status.text).font(.caption).foregroundStyle(status == .exportedRecordPending ? .orange : .secondary)
            HStack {
                if r.state == .exported {
                    Button(CaseContextText.text("companion.disclosure.markSent", "Record as sent")) { Task { await mark(.sent, r) } }
                }
                if r.state == .sent {
                    Button(CaseContextText.text("companion.disclosure.markReceived", "Record as received")) { Task { await mark(.received, r) } }
                }
            }
            .buttonStyle(.platformLink).font(.caption)
        }
    }

    private func mark(_ state: CompanionDisclosureState, _ r: CompanionDisclosureRecord) async {
        do {
            try await appState.recordCompanionDisclosure(state, issueID: r.issueID, caseID: r.caseID, note: "")
            history = try await appState.companionDisclosureHistory(caseID: r.caseID)
        } catch {
            KalsmritikoshLog.app.error("Companion export: disclosure not recorded: \(error.localizedDescription, privacy: .public)")
            problem = error.localizedDescription
        }
    }

    static func reason(_ r: CompanionPackagePreview.Reason) -> String {
        switch r {
        case .privileged: return CaseContextText.text("companion.export.reason.privileged", "Marked privileged")
        case .codedPrivileged: return CaseContextText.text("companion.export.reason.coded", "Coded privileged in this case")
        case .restricted: return CaseContextText.text("companion.export.reason.restricted", "Restricted or not labelled")
        }
    }

    private func loadCases() async {
        guard let ws = appState.workspaces, let repo = appState.investigationCases else { return }
        do {
            var all: [InvestigationCase] = []
            for w in try await ws.all(includeArchived: false) { all += try await repo.listCases(workspaceID: w.id) }
            cases = all.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        } catch {
            KalsmritikoshLog.app.error("Companion export: cases not listed: \(error.localizedDescription, privacy: .public)")
            problem = error.localizedDescription
        }
    }

    private func loadPreview() async {
        selection += 1
        let mine = selection
        preview = nil; review = nil; problem = nil; permitted = false; history = []
        guard let caseID else { return }
        let who = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        let why = purpose.trimmingCharacters(in: .whitespacesAndNewlines)
        loading = true; defer { if mine == selection { loading = false } }
        do {
            let p = try await appState.companionCasePreview(caseID: caseID)
            let r = try await appState.companionDisclosureReview(caseID: caseID, recipient: who, purpose: why, includeOriginals: includeOriginals)
            let h = try await appState.companionDisclosureHistory(caseID: caseID)
            guard mine == selection else { return }      // an answer for an earlier selection
            preview = p; review = r; history = h
        } catch {
            guard mine == selection else { return }
            KalsmritikoshLog.app.error("Companion export: preview failed: \(error.localizedDescription, privacy: .public)")
            problem = error.localizedDescription
        }
    }
}
