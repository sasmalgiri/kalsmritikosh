//
//  CaseNextActionViews.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 E05 — "Next action" opens the precise record. The step carries the record (CaseNextTarget); opening
//  it selects that row, highlights the missing item and focuses the first control to use; several overdue requests open as a
//  list in a stated order; a step dealt with in another window says so after the case is read again; Back returns to where the
//  person was (the map's place kept); the next unresolved item is offered. One compact action is visible at every size.
//

import SwiftUI

/// What a next action opened, and where Back returns to.
struct CaseNextOpened: Equatable {
    let step: CaseNextStep
    let returnTab: CaseFileTab
    /// The map's "sections instead of the map" choice before the step was opened (nil: the map was shown).
    let returnShowsSections: Bool?
}

/// The requests shown as a list, in this order, with the reason for the order.
struct CaseRequestFilter: Equatable {
    let ids: [UUID]
    let reason: String?
}

extension CaseNextNavigator {
    /// Open the step's record in the case sections (the tab, the row, the item, the first control).
    @MainActor static func open(_ step: CaseNextStep, model: CaseFileModel) {
        let earlier = model.nextOpened
        let back = earlier?.returnTab ?? model.tab
        let shows = earlier.map(\.returnShowsSections) ?? model.workspace.state.map?.showsSections
        model.nextOpened = CaseNextOpened(step: step, returnTab: back, returnShowsSections: shows)
        model.nextNotice = nil
        model.requestFilter = nil
        model.nextFocus = step.target
        switch step.target {
        case .request(let id, _)?:
            model.tab = .evidence
            model.workspace.state.selectedRequestID = id
            model.scrollTarget = CaseNextTarget.anchor(id)
        case .requests(let ids)?:
            model.tab = .evidence
            model.requestFilter = CaseRequestFilter(ids: ids, reason: step.orderReason)
            model.workspace.state.selectedRequestID = ids.first
            model.scrollTarget = CaseFileModel.requestsAnchor
        case .contradictions?:
            CaseGlanceSection.go(.contradictions, model: model)
        case .tasks(let ids)?:
            model.tab = .tasks
            model.scrollTarget = ids.first.map(CaseNextTarget.anchor)
        case .interview(let id)?, .allegation(let id)?, .hold(let id)?:
            model.tab = CaseOverviewTab.tab(step.place)
            model.scrollTarget = CaseNextTarget.anchor(id)
        case nil:
            if step.place == .overview, step.id.hasPrefix("contradictions-") { CaseGlanceSection.go(.contradictions, model: model) }
            else { model.tab = CaseOverviewTab.tab(step.place) }
        }
    }

    /// From the map: the step is done in the case sections; the map keeps its place for Back.
    @MainActor static func followFromMap(_ step: CaseNextStep, model: CaseFileModel) {
        open(step, model: model)
        var m = model.workspace.state.map ?? CaseMapWorkspaceMemory()
        m.showsSections = true
        model.workspace.state.map = m
    }

    /// Open the step, then read the case again: a step dealt with elsewhere meanwhile is said to be so, and the next
    /// unresolved one is offered instead.
    @MainActor static func openChecked(_ step: CaseNextStep, model: CaseFileModel, app: AppState, fromMap: Bool) {
        if fromMap { followFromMap(step, model: model) } else { open(step, model: model) }
        Task { @MainActor in
            await model.refreshGlance(app)
            guard model.nextOpened?.step.id == step.id else { return }
            if case .resolved = check(step, fresh: model.currentSteps()) {
                model.nextNotice = resolvedNotice(step)
                model.nextFocus = nil
                model.requestFilter = nil
            }
        }
    }
}

extension CaseFileModel {
    /// The steps the case calls for now, from what is loaded (the same computation as the overview's list).
    func currentSteps(now: Date = Date()) -> [CaseNextStep] {
        guard let s = snapshot else { return [] }
        return CaseNextSteps.compute(s, unresolvedReferences: unresolvedRefs.count, custodyReadFailed: custodyReadFailed,
                                     evidenceRequests: requests, contradictionsAwaiting: review.awaitingCount,
                                     contradictionsReopened: review.reopenedCount, uncheckedReads: reads.unchecked, now: now)
    }

    /// The next unresolved step — never the one just opened.
    func nextUnresolved(now: Date = Date()) -> CaseNextStep? {
        let opened = nextOpened?.step.id
        return currentSteps(now: now).first { $0.id != opened }
    }

    /// The requests the Evidence tab lists: the ordered list a next action opened, else all.
    var visibleRequests: [EvidenceRequestFile] {
        guard let filter = requestFilter else { return requests }
        let byID = Dictionary(uniqueKeysWithValues: requests.map { ($0.id, $0) })
        return filter.ids.compactMap { byID[$0] }
    }

    /// Back: to the tab — and the map, in its place — the person was at before the next action.
    func returnFromNext() {
        guard let opened = nextOpened else { return }
        tab = opened.returnTab
        if var m = workspace.state.map {
            m.showsSections = opened.returnShowsSections
            workspace.state.map = m
        }
        nextOpened = nil
        nextFocus = nil
        requestFilter = nil
        nextNotice = nil
    }

    /// Whether a row is the record the next action opened.
    func isNextRecord(_ id: UUID) -> Bool { nextFocus?.recordIDs.contains(id) == true }
}

/// The short next action: the action, with its reason underneath (or in the help and VoiceOver when there is no room).
struct CaseCompactNextAction: View {
    let model: CaseFileModel
    var compact = false
    let follow: (CaseNextStep) -> Void

    var body: some View {
        if let step = model.glance?.nextStep {
            let action = Self.action(step, caseID: model.caseID)
            let reason = step.headline == nil ? nil : CaseOverviewTab.worded(step, caseID: model.caseID)
            Button { follow(step) } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Label(action, systemImage: "arrow.right.circle.fill").lineLimit(1).truncationMode(.tail)
                    if let reason, !compact {
                        Text(reason).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
            }
            .help(reason.map { action + " — " + $0 } ?? action)
            .keyboardShortcut("n", modifiers: [.command, .control])
            .accessibilityLabel(String(format: CaseContextText.text("next.a11y.label", "Next action: %@"), action))
            .accessibilityHint(reason ?? CaseContextText.text("next.a11y.hint", "Opens the record this step is about."))
            .accessibilityIdentifier("case.map.nextAction")
        }
    }

    /// The action as shown: the step's short headline, else its full wording.
    static func action(_ step: CaseNextStep, caseID: UUID) -> String {
        step.headline ?? CaseOverviewTab.worded(step, caseID: caseID)
    }
}

/// Above the case sections after a next action: what was opened (and why in this order), Back, and the next unresolved item;
/// or that the step was dealt with elsewhere.
struct CaseNextActionBar: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel

    var body: some View {
        if model.nextOpened != nil || model.nextNotice != nil {
            VStack(alignment: .leading, spacing: 4) {
                if let notice = model.nextNotice {
                    Label(notice, systemImage: "checkmark.circle").font(.callout).fixedSize(horizontal: false, vertical: true)
                }
                if let opened = model.nextOpened, model.nextNotice == nil {
                    Text(String(format: CaseContextText.text("next.opened", "Opened: %@"), CaseCompactNextAction.action(opened.step, caseID: model.caseID)))
                        .font(.callout.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    if opened.step.headline != nil {
                        Text(CaseOverviewTab.worded(opened.step, caseID: model.caseID)).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let why = opened.step.orderReason {
                        Text(String(format: CaseContextText.text("next.orderLine", "Order: %@"), why)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 10) {
                    Button { model.returnFromNext() } label: {
                        Label(CaseContextText.text("next.back", "Back to where you were"), systemImage: "arrow.uturn.backward")
                    }
                    .keyboardShortcut("b", modifiers: [.command, .control])
                    .accessibilityIdentifier("case.next.back")
                    if let next = model.nextUnresolved() {
                        Button { CaseNextNavigator.openChecked(next, model: model, app: appState, fromMap: false) } label: {
                            Label(String(format: CaseContextText.text("next.then", "Next unresolved: %@"), CaseCompactNextAction.action(next, caseID: model.caseID)),
                                  systemImage: "arrow.right.circle").lineLimit(1)
                        }
                        .accessibilityIdentifier("case.next.following")
                    }
                    Spacer(minLength: 0)
                }
                .buttonStyle(.borderless).font(.caption)
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.accentColor.opacity(0.08))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(CaseContextText.text("next.bar.a11y", "Next action"))
            .accessibilityIdentifier("case.next.bar")
        }
    }
}

/// The record a next action opened: a scroll anchor, and highlighted while it is the one opened.
struct CaseNextRecordMark: ViewModifier {
    let model: CaseFileModel
    let id: UUID
    func body(content: Content) -> some View {
        content
            .id(CaseNextTarget.anchor(id))
            .background(model.isNextRecord(id) ? Color.accentColor.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .accessibilityAddTraits(model.isNextRecord(id) ? .isSelected : [])
    }
}

extension View {
    func caseNextRecord(_ model: CaseFileModel, _ id: UUID) -> some View { modifier(CaseNextRecordMark(model: model, id: id)) }
}
