//
//  CaseIssueSheet.swift
//  Kalsmritikosh
//
//  CS5 (owner instructions 2026-12-10, Deep Engineering §7) — the output dialog: before a report is drawn the person sees and
//  can change its recipient, language, template and paper. The defaults come from the deliverable and the case (its
//  country, then its procedure pack) — never from the Mac's region — and a paper other than the default needs a reason.
//  The choices are frozen into the issued file and recorded with it.
//

import SwiftUI
import os

/// A report waiting for its issue details.
struct CaseIssueRequest: Identifiable {
    let id = UUID()
    let format: CaseReportDocumentFormat
    let name: String
    let deliverable: CaseDeliverable
    let render: @Sendable (CaseFileSnapshot) -> String

    /// The template as the dialog names it (GUI walk 2026-12-12: the Template row showed the identifier, "caseFileReport ·
    /// v1"): the app's own deliverables by their names; a slice's or a procedure pack's document by the label it was
    /// asked for with (`name`). The identifier and version are still what is frozen and recorded.
    var templateLabel: String {
        switch deliverable.templateID {
        case CaseDeliverable.caseFileReport.templateID:
            return String(localized: "issue.template.caseFileReport", defaultValue: "Case file report", table: "Shell", bundle: L10n.bundle, comment: "Output dialog: the template's name.")
        case CaseDeliverable.caseMap.templateID:
            return String(localized: "issue.template.caseMap", defaultValue: "Case map", table: "Shell", bundle: L10n.bundle, comment: "Output dialog: the template's name.")
        case CaseDeliverable.claimTable.templateID:
            return String(localized: "issue.template.claimTable", defaultValue: "Claim table", table: "Shell", bundle: L10n.bundle, comment: "Output dialog: the template's name (a journalist's table of claims and their sources).")
        default:
            return name
        }
    }
}

struct CaseIssueSheet: View {
    @Environment(AppState.self) private var appState
    let request: CaseIssueRequest
    let caseID: UUID
    let onIssue: (CaseIssuanceChoice) -> Void
    let onCancel: () -> Void

    @State private var recipient: CaseOutputRecipientKind = .internalFile
    @State private var recipientName = ""
    @State private var language: AppLanguage = InterfaceLanguage.exportLanguage() ?? InterfaceLanguage.running
    @State private var paper: CaseReportPaper = .a4
    @State private var defaultPaper: CaseReportPaper = .a4
    @State private var paperSource: CaseIssuanceSource = .deliverable
    @State private var reason = ""

    private var deviates: Bool { paper != defaultPaper }
    private var ready: Bool { !deviates || !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func paperName(_ p: CaseReportPaper) -> String { p == .a4 ? "A4" : "Letter" }
    private var sourceLine: String {
        switch paperSource {
        case .caseCountry: return CaseContextText.text("issue.dialog.paperFromCountry", "Default from the case's country")
        case .procedurePack: return CaseContextText.text("issue.dialog.paperFromPack", "Default from the case's procedure")
        default: return CaseContextText.text("issue.dialog.paperFromTemplate", "Default for this template")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(CaseContextText.text("issue.dialog.title", "Issue this report")).font(.headline)
            Text(CaseContextText.text("issue.dialog.explain", "These choices are frozen into the file and recorded with it. Changing the app's language or this Mac's region later does not change an issued file."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Form {
                Picker(CaseContextText.text("issue.block.recipient", "Recipient"), selection: $recipient) {
                    ForEach(CaseOutputRecipientKind.allCases) { Text($0.label).tag($0) }
                }
                .accessibilityIdentifier("issue.recipient")
                TextField(CaseContextText.text("issue.dialog.recipientName", "Recipient's name (optional)"), text: $recipientName)
                    .accessibilityIdentifier("issue.recipientName")
                Picker(CaseContextText.text("issue.block.language", "Language"), selection: $language) {
                    ForEach(AppLanguage.offered) { Text($0.nativeName).tag($0) }
                }
                .accessibilityIdentifier("issue.language")
                LabeledContent(CaseContextText.text("issue.block.template", "Template"), value: "\(request.templateLabel) · v\(request.deliverable.version)")
                Picker(CaseContextText.text("issue.block.paper", "Paper"), selection: $paper) {
                    ForEach(CaseReportPaper.allCases, id: \.self) { p in
                        Text(p == defaultPaper ? "\(paperName(p)) — \(sourceLine)" : paperName(p)).tag(p)
                    }
                }
                .accessibilityIdentifier("issue.paper")
                if deviates {
                    TextField(CaseContextText.text("issue.dialog.reason", "Why this paper instead of the default?"), text: $reason)
                        .accessibilityIdentifier("issue.reason")
                }
            }
            HStack {
                Spacer()
                Button(CaseContextText.text("issue.dialog.cancel", "Cancel"), action: onCancel).keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("issue.cancel")
                Button(CaseContextText.text("issue.dialog.preview", "Preview…")) {
                    onIssue(CaseIssuanceChoice(recipient: CaseOutputRecipient(kind: recipient, name: recipientName), language: language,
                                               paper: paper, deviationReason: deviates ? reason : nil))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!ready)
                .help(ready ? CaseContextText.text("issue.dialog.previewHelp", "Draw the report with these choices and show it before saving.")
                            : CaseContextText.text("issue.dialog.reasonHelp", "Say why the paper differs from the default first."))
                .accessibilityIdentifier("issue.preview")
            }
        }
        .padding(16)
        .platformFrame(minWidth: 520)
        .task {
            guard let outputs = appState.caseOutputs else { return }
            do {
                let inputs = try await outputs.issuanceInputs(caseID: caseID)
                let (p, src) = CaseIssuanceDefaults.paper(deliverable: request.deliverable, context: inputs.context, pack: inputs.pack)
                defaultPaper = p; paper = p; paperSource = src
            } catch {
                KalsmritikoshLog.ui.error("Issue defaults failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
