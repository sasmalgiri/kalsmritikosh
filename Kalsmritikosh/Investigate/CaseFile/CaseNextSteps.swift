//
//  CaseNextSteps.swift
//  Kalsmritikosh
//
//  Implementation brief §14: next-action guidance from what the case actually holds, not a
//  decorative completion score. Each step names the observable fact behind it and the tab where
//  it is done. Pure — computed from the case snapshot; it decides nothing for the investigator.
//

import Foundation

public nonisolated struct CaseNextStep: Identifiable, Sendable, Equatable {
    public enum Place: String, Sendable { case overview, plan, tasks, people, evidence, log }
    public let id: String
    public let text: String
    public let place: Place
    /// Gap review E05 — the precise record the step is about (nil: the tab is the place).
    public var target: CaseNextTarget?
    /// Gap review E05 — the short action shown as the compact next action ("Review the missing March statement"); `text` is
    /// the reason underneath. Nil: `text` is the action.
    public var headline: String?
    /// Gap review E05 — why a list of records is in the order shown (several overdue requests).
    public var orderReason: String?
    public init(id: String, text: String, place: Place, target: CaseNextTarget? = nil, headline: String? = nil, orderReason: String? = nil) {
        self.id = id; self.text = text; self.place = place; self.target = target; self.headline = headline; self.orderReason = orderReason
    }
}

/// Gap review E05 — the record a next step opens: one request and the item still missing, several requests in a stated order,
/// the contradiction list, a task, an interview, an allegation or a hold notice.
public nonisolated enum CaseNextTarget: Sendable, Equatable {
    case request(id: UUID, item: UUID?)
    case requests([UUID])
    case contradictions
    case tasks([UUID])
    case interview(UUID)
    case allegation(UUID)
    case hold(UUID)

    /// The scroll anchor of a record's row in the case sections.
    public static func anchor(_ id: UUID) -> String { "case.next.record." + id.uuidString }

    /// The records this target names (a row whose id is here is highlighted).
    public var recordIDs: [UUID] {
        switch self {
        case .request(let id, _): return [id]
        case .requests(let ids), .tasks(let ids): return ids
        case .interview(let id), .allegation(let id), .hold(let id): return [id]
        case .contradictions: return []
        }
    }
}

public nonisolated enum CaseNextSteps {

    /// The steps the case's own state calls for, most pressing first.
    /// `evidenceRequests` and the contradiction counts (P1-A/P1-B, 2026-11-04) add the case's open
    /// collection follow-up and review queue; callers that pass neither get the steps they always had.
    public static func compute(_ s: CaseFileSnapshot, unresolvedReferences: Int = 0, custodyReadFailed: Bool = false,
                               evidenceRequests: [EvidenceRequestFile] = [], contradictionsAwaiting: Int = 0,
                               contradictionsReopened: Int = 0, uncheckedReads: [String] = [], now: Date = Date()) -> [CaseNextStep] {
        var out: [CaseNextStep] = []
        let stage = s.caseHeader.status == .closed ? .closed : s.profile.stage
        guard ![.closed, .declined, .referred].contains(stage) else { return [] }
        // Gap review E03: a check that could not be made comes first — the counts it feeds are not an all-clear.
        if !uncheckedReads.isEmpty {
            let names = uncheckedReads.joined(separator: CaseContextText.text("case.read.listSeparator", "; "))
            out.append(.init(id: "reads-unchecked", text: String(format: CaseContextText.text("case.read.nextStep", "Couldn't check: %@. Use Retry on the overview before relying on these counts."), names),
                             place: .overview))
        }

        if custodyReadFailed {
            out.append(.init(id: "custody", text: "The custody record could not be read. Reports are marked incomplete until it can.", place: .evidence))
        }
        if unresolvedReferences > 0 {
            out.append(.init(id: "refs", text: "\(unresolvedReferences) piece(s) of evidence point at something that isn't in this case. Relink or retract them.", place: .evidence))
        }
        if stage == .intake || (stage == .triage && s.profile.triage.decision == nil) {
            out.append(.init(id: "triage", text: "Rate the complaint and decide whether to investigate, decline or refer it.", place: .overview))
        }
        let overdue = s.tasks.filter { $0.isOverdue(at: now) }
        if !overdue.isEmpty {
            let ordered = overdue.sorted { ($0.deadline?.value.date ?? .distantFuture) < ($1.deadline?.value.date ?? .distantFuture) }
            out.append(.init(id: "overdue", text: "\(overdue.count) task(s) are past their due date.", place: .tasks, target: .tasks(ordered.map(\.id)),
                             orderReason: overdue.count > 1 ? CaseContextText.text("next.order.tasks", "Earliest due date first.") : nil))
        }
        out += requestSteps(evidenceRequests, now: now)
        for f in evidenceRequests where f.request.status.isOutstanding && !f.request.isOverdue(at: now) && f.progress.state == .partlyReceived {
            let first = f.progress.outstanding.first
            out.append(.init(id: "request-partial-\(f.id)", text: "“\(f.request.description)”: still missing " + f.progress.outstanding.map(\.label).joined(separator: "; ") + ".",
                             place: .evidence, target: .request(id: f.id, item: first?.id), headline: first.map(missingHeadline)))
        }
        for f in evidenceRequests where f.request.status.isOutstanding && f.progress.state == .allReceived {
            out.append(.init(id: "request-complete-\(f.id)", text: "Everything asked for in “\(f.request.description)” has arrived. Check it and record whether the request is fulfilled.",
                             place: .evidence, target: .request(id: f.id, item: nil),
                             headline: String(format: CaseContextText.text("next.headline.arrived", "Check what arrived for “%@”"), f.request.description)))
        }
        if contradictionsReopened > 0 {
            out.append(.init(id: "contradictions-reopened", text: "\(contradictionsReopened) contradiction(s) reopened because a document changed. Review them again.", place: .overview, target: .contradictions))
        }
        if contradictionsAwaiting > contradictionsReopened {
            out.append(.init(id: "contradictions-awaiting", text: "\(contradictionsAwaiting - contradictionsReopened) contradiction(s) are waiting for your decision.", place: .overview, target: .contradictions))
        }
        if s.custody.isEmpty && !custodyReadFailed {
            out.append(.init(id: "sources", text: "No documents are in this case yet. Add the sources the investigation covers.", place: .evidence))
        }
        let open = s.allegations.filter { $0.disposition == .pending }
        if s.allegations.isEmpty && [.open, .inProgress].contains(stage) {
            out.append(.init(id: "allegations", text: "Frame what is alleged as questions the evidence can answer.", place: .plan))
        }
        for a in open {
            let links = s.grid.filter { $0.allegationID == a.id }
            // The rule is shared with the phone's case board (SyncCore/CaseDomain/CaseNextRules.swift).
            let balance = CaseEvidenceBalance.of(linked: links.count, contrary: links.filter { $0.stance == .contradicts }.count)
            if balance == .nothingLinked {
                out.append(.init(id: "grid-\(a.id)", text: "\(a.label) has no evidence linked for or against it.", place: .plan, target: .allegation(a.id)))
            } else if balance == .onlySupporting {
                // Brief §8: absence of contradiction proves nothing — say that nothing against was looked at.
                out.append(.init(id: "contrary-\(a.id)", text: "\(a.label) has only supporting evidence. Record what was checked against it, even if nothing was found.", place: .plan, target: .allegation(a.id)))
            }
        }
        for iv in s.interviews where iv.status != .attested && !(iv.statementText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let who = s.person(iv.personID)?.name ?? "the interviewee"
            out.append(.init(id: "attest-\(iv.id)", text: "\(who)'s statement is written but not yet confirmed by \(who).", place: .people, target: .interview(iv.id)))
        }
        for h in s.holds where h.isOutstanding {
            out.append(.init(id: "hold-\(h.id)", text: "The hold notice to \(h.custodian) has not been acknowledged.", place: .evidence, target: .hold(h.id)))
        }
        if !s.allegations.isEmpty && open.isEmpty && stage != .findings {
            out.append(.init(id: "findings", text: "Every allegation has a decision. Move the case to findings and write up the reasoning.", place: .overview))
        }
        return out
    }

    /// Gap review E05 — "Review the missing Bank statement — March 2026".
    static func missingHeadline(_ item: EvidenceRequestItem) -> String {
        String(format: CaseContextText.text("next.headline.missing", "Review the missing %@"), item.label)
    }

    /// Gap review E05 — the overdue requests: one step that opens the request and its first missing item; several, one step
    /// that opens them as a list, earliest due date first (on the same date, more items missing first), with that reason.
    static func requestSteps(_ files: [EvidenceRequestFile], now: Date) -> [CaseNextStep] {
        let overdue = files.filter { $0.request.isOverdue(at: now) }.sorted(by: overdueOrder)
        guard let only = overdue.first else { return [] }
        if overdue.count == 1 {
            let missing = only.progress.outstanding.count
            let first = only.progress.outstanding.first
            return [.init(id: "request-overdue-\(only.id)", text: "The request “\(only.request.description)” is past its due date"
                          + (missing > 0 ? " with \(missing) item(s) still missing." : "."), place: .evidence,
                          target: .request(id: only.id, item: first?.id),
                          headline: first.map(missingHeadline) ?? String(format: CaseContextText.text("next.headline.overdue", "Follow up “%@”"), only.request.description))]
        }
        let names = overdue.prefix(3).map { "“\($0.request.description)”" }.joined(separator: ", ")
        let count = String(overdue.count)
        return [.init(id: "requests-overdue", text: "\(overdue.count) requests are past their due date: \(names)" + (overdue.count > 3 ? " …" : "."),
                      place: .evidence, target: .requests(overdue.map(\.id)),
                      headline: String(format: CaseContextText.text("next.headline.overdueMany", "Review the overdue requests (%@)"), count),
                      orderReason: CaseContextText.text("next.order.requests", "Earliest due date first; on the same date, the request with more items missing first."))]
    }

    /// The order is the shared rule (SyncCore/CaseDomain/CaseNextRules.swift), also used by the phone's case board.
    static func overdueOrder(_ a: EvidenceRequestFile, _ b: EvidenceRequestFile) -> Bool {
        CaseRequestOrder.precedes(dueA: a.request.dueAt, missingA: a.progress.outstanding.count,
                                  dueB: b.request.dueAt, missingB: b.progress.outstanding.count)
    }
}

/// Gap review E05 — following a next step against what the case holds now.
public nonisolated enum CaseNextNavigator {
    public enum Outcome: Sendable, Equatable {
        /// Still to do: open it (the fresh step, which may name more or fewer missing items).
        case open(CaseNextStep)
        /// Resolved elsewhere (another window, a later change); the next unresolved step, if any.
        case resolved(next: CaseNextStep?)
    }

    /// Whether the step is still to do in a fresh read of the case's steps.
    public static func check(_ step: CaseNextStep, fresh: [CaseNextStep]) -> Outcome {
        if let same = fresh.first(where: { $0.id == step.id }) { return .open(same) }
        return .resolved(next: fresh.first)
    }

    /// "“…” was resolved elsewhere …" — what is said when the step is gone after the case was read again.
    public static func resolvedNotice(_ step: CaseNextStep) -> String {
        String(format: CaseContextText.text("next.resolved", "“%@” is no longer outstanding — it was dealt with elsewhere (another window or a later change). The case was read again."),
               step.headline ?? step.text)
    }
}
