//
//  EvidenceLanguageViews.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 E08 — on the case's Evidence tab: the four separate language lines (menus, evidence, reports,
//  procedure) and, beside each source, its short language status with "Confirm language" and, for a scan, "Retry reading"
//  (the reader again on the same original, now also in the confirmed language where Vision reads it).
//

import SwiftUI

struct CaseEvidenceLanguageSection: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    @State private var statuses: [SourceLanguageStatus] = []
    @State private var showAll = false

    /// Languages offered for a confirmation (the detected ones come first in each menu).
    static let offered = ["en", "hi", "bn", "mr", "ta", "te", "ur", "de", "es", "fr", "it", "pt", "ru", "ar", "ja", "ko", "zh-Hans", "zh-Hant"]

    var body: some View {
        CaseSection(title: "\(CaseContextText.text("lang.section.title", "Languages"))",
                    subtitle: "\(CaseContextText.text("lang.section.subtitle", "What the search and reading tools can do with each source's language. The menus' language changes none of it."))") {
            let procedure = model.procedureLine ?? CaseContextText.text("context.pack.general", "General workflow")
            let lines = EvidenceLanguage.caseLines(interface: InterfaceLanguage.running, output: InterfaceLanguage.exportLanguage() ?? InterfaceLanguage.running,
                                                   procedure: procedure, sources: statuses)
            ForEach(lines, id: \.self) { Text($0).font(.caption).fixedSize(horizontal: false, vertical: true) }
            let ordered = statuses.filter(\.searchLimited) + statuses.filter { !$0.searchLimited }
            ForEach(showAll ? ordered : Array(ordered.prefix(6))) { s in row(s) }
            if ordered.count > 6 {
                Button(showAll ? "Show fewer" : "Show all \(ordered.count)") { showAll.toggle() }.buttonStyle(.borderless).font(.caption)
            }
        }
        .accessibilityIdentifier("case.evidence.languages")
        .task(id: model.coverage) { await load() }
    }

    private func load() async {
        statuses = await appState.caseLanguageStatuses(caseID: model.caseID, coverage: model.coverage)
    }

    @ViewBuilder private func row(_ s: SourceLanguageStatus) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(s.name).font(.callout.weight(.semibold))
            ForEach(s.lines, id: \.self) { line in
                Text(line).font(.caption).foregroundStyle(s.searchLimited ? .orange : .secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Menu(CaseContextText.text("lang.confirm", "Confirm language")) {
                    ForEach(s.languages + Self.offered.filter { !s.languages.contains($0) }, id: \.self) { code in
                        Button(EvidenceLanguage.languageName(code)) { confirm(code, s) }
                    }
                    if s.confirmed {
                        Divider()
                        Button(CaseContextText.text("lang.confirm.clear", "Not sure — use what was detected")) { confirm(nil, s) }
                    }
                }
                .fixedSize()
                .accessibilityHint(CaseContextText.text("lang.confirm.hint", "Records this source's language on this Mac. The source's text is not changed."))
                if s.kind == .scan {
                    Button(ImportRemedy.retryReading.label) {
                        let item = ImportRepairItem(name: s.name, reason: s.lines.first ?? "", sourceVersionID: s.sourceVersionID,
                                                    problem: .transient, remedies: [.retryReading])
                        model.repair(.retryReading, item, app: appState)
                    }
                    .help(ImportRemedy.retryReading.help)
                    .disabled(model.busy)
                }
            }
            .buttonStyle(.borderless).font(.caption)
        }
        .padding(6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("case.evidence.language.row")
    }

    private func confirm(_ code: String?, _ s: SourceLanguageStatus) {
        EvidenceLanguageStore.confirm(code, for: s.sourceVersionID)
        Task { await load() }
    }
}
