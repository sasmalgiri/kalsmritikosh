//
//  CaseDailyLinesView.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 §3 — the four lines (CaseDailyView) where a case is started or resumed: the overview and the map's
//  brief. Each line's "Open" goes to the record it names (an entry in the chronology, a request, the next step's record);
//  nothing here sends a request or decides a finding.
//

import SwiftUI

struct CaseDailyLinesView: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    /// Opened from the map's brief: the record is opened in the case sections (the map keeps its place for Back).
    var fromMap = false
    var onOpen: () -> Void = {}

    var body: some View {
        if let s = model.snapshot {
            let lines = CaseDailyView.lines(glance: model.glance, snapshot: s, requests: model.requests, coverage: model.coverage)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 4) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    GridRow {
                        Text(line.prompt).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(line.text).font(.callout).fixedSize(horizontal: false, vertical: true)
                            if let action = line.action {
                                Button(CaseContextText.text("daily.open", "Open")) { open(action) }
                                    .buttonStyle(.borderless).font(.caption)
                                    .accessibilityLabel(String(format: CaseContextText.text("daily.open.a11y", "Open: %@"), line.prompt))
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .accessibilityIdentifier("case.daily")
        }
    }

    private func open(_ action: CaseDailyView.Action) {
        switch action {
        case .openStep(let step):
            CaseNextNavigator.openChecked(step, model: model, app: appState, fromMap: fromMap)
        case .openRequest(let id):
            let file = model.requests.first { $0.id == id }
            let step = CaseNextStep(id: "daily-request-\(id)", text: file?.request.description ?? "", place: .evidence,
                                    target: .request(id: id, item: file?.progress.outstanding.first?.id))
            if fromMap { CaseNextNavigator.followFromMap(step, model: model) } else { CaseNextNavigator.open(step, model: model) }
        case .openEntry(let id):
            if fromMap {
                var m = model.workspace.state.map ?? CaseMapWorkspaceMemory()
                m.showsSections = true
                model.workspace.state.map = m
            }
            model.tab = .chronology
            model.scrollTarget = CaseNextTarget.anchor(id)
        }
        onOpen()
    }
}
