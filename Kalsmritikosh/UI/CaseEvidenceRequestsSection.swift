//
//  CaseEvidenceRequestsSection.swift
//  Kalsmritikosh
//
//  P1-B (owner's implementation plan 2026-11-04) — the case file's evidence requests: what was asked
//  for, from whom, for which allegation or question, the items expected and by when; what arrived
//  against each item (a duplicate copy is shown and not counted), what is still missing, the history of
//  asking and answering, a draft request letter to copy (the app sends nothing), and the person's
//  recorded decision — fulfilled, partly provided, refused or cannot be obtained. An arrival never
//  changes the status, and a finding that may need revisiting is named, never changed.
//

import SwiftUI
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import os

/// The new-request form as values (testable): what it would create, or why it cannot yet.
struct EvidenceRequestForm: Equatable {
    var description = ""
    var custodian = ""
    var allegationID: UUID?
    var question = ""
    var monthly = true
    var from = Calendar.current.date(byAdding: .month, value: -2, to: Date()) ?? Date()
    var to = Date()
    var itemLines = ""
    var hasDue = false
    var due = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()

    var problem: String? {
        if description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return String(localized: "Say what is requested.", bundle: L10n.bundle) }
        if monthly, from > to { return String(localized: "The first month is after the last.", bundle: L10n.bundle) }
        return nil
    }

    /// The expected items: one per month in the period, or one per typed line.
    func items(calendar: Calendar = .current) -> [EvidenceRequestItemSpec] {
        if monthly { return EvidenceRequestItemSpec.monthly(description, from: from, to: to, calendar: calendar) }
        return itemLines.split(separator: "\n").map { EvidenceRequestItemSpec(label: String($0)) }
            .filter { !$0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    func details(calendar: Calendar = .current) -> EvidenceRequestDetails? {
        guard problem == nil else { return nil }
        let items = items(calendar: calendar)
        func clean(_ s: String) -> String? { let t = s.trimmingCharacters(in: .whitespacesAndNewlines); return t.isEmpty ? nil : t }
        return EvidenceRequestDetails(description: description, allegationID: allegationID, question: clean(question),
                                      custodian: clean(custodian),
                                      periodStart: monthly ? items.first?.periodStart : nil, periodEnd: monthly ? items.last?.periodEnd : nil,
                                      dueAt: hasDue ? due : nil, items: items)
    }
}

struct CaseEvidenceRequestsSection: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let s: CaseFileSnapshot
    @State private var form = EvidenceRequestForm()
    @State private var showForm = false
    @State private var draft: DraftText?

    struct DraftText: Identifiable { let id = UUID(); let text: String }

    var body: some View {
        let closed = s.caseHeader.status == .closed
        CaseSection(title: "Evidence requests",
                    subtitle: "What you have asked for, from whom, and what has arrived. Whether a request is fulfilled is your recorded decision — an arrival never changes it, and nothing is sent from here.") {
            DisclosureGroup("New request", isExpanded: Binding(get: { showForm || model.requests.isEmpty }, set: { showForm = $0 })) {
                newRequestForm.disabled(closed)
            }
            .accessibilityIdentifier("case.requests.new")
            // Gap review E05 — several overdue requests opened from a next action: only those, in the stated order.
            if let filter = model.requestFilter {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(format: CaseContextText.text("next.filter.showing", "Showing the %@ overdue requests."), String(filter.ids.count)))
                            .font(.caption.weight(.semibold))
                        if let why = filter.reason {
                            Text(String(format: CaseContextText.text("next.orderLine", "Order: %@"), why)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button(CaseContextText.text("next.filter.all", "Show all requests")) { model.requestFilter = nil }
                        .buttonStyle(.borderless).font(.caption)
                        .accessibilityIdentifier("case.requests.showAll")
                }
                .accessibilityElement(children: .combine)
            }
            ForEach(model.visibleRequests) { file in
                EvidenceRequestRow(model: model, s: s, file: file, closed: closed) { text in draft = DraftText(text: text) }
                    .caseNextRecord(model, file.id)
            }
        }
        .id(CaseFileModel.requestsAnchor)
        .sheet(item: $draft) { d in
            VStack(alignment: .leading, spacing: 10) {
                Text("Draft request").font(.headline)
                Text("Edit and send it yourself; the app does not send it. Copying it records nothing — use “Record handed over” on the request once you have sent it.").font(.caption).foregroundStyle(.secondary)
                ScrollView { Text(d.text).font(.body.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                HStack {
                    Spacer()
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(d.text, forType: .string)
                    }
                    Button("Close") { draft = nil }.keyboardShortcut(.cancelAction)
                }
            }
            .padding(16)
            .platformFrame(width: 560, height: 460)
        }
    }

    @ViewBuilder private var newRequestForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("What is requested (e.g. Bank statements, account 1234)", text: $form.description)
            TextField("Custodian — who holds it", text: $form.custodian)
            // Persona walk 2026-12-07 — "For issue" for a lawyer, "For claim" for a journalist.
            Picker("For \(PersonaLanguage.for(WorkProfile.persona(forCase: model.caseID, AppDefaults.store)).issue)", selection: $form.allegationID) {
                Text("None").tag(UUID?.none)
                ForEach(s.allegations) { Text("\($0.label) — \($0.text)").lineLimit(1).tag(Optional($0.id)) }
            }
            .frame(maxWidth: 460)
            TextField("Or the question it answers", text: $form.question)
            Toggle("One item per month", isOn: $form.monthly)
            if form.monthly {
                HStack {
                    DatePicker("From", selection: $form.from, displayedComponents: .date)
                    DatePicker("To", selection: $form.to, displayedComponents: .date)
                }
                let items = form.items()
                Text(Self.expectedLine(items))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                TextField("Expected items, one per line", text: $form.itemLines, axis: .vertical).lineLimit(2...6)
            }
            HStack {
                Toggle("Due date", isOn: $form.hasDue)
                if form.hasDue { DatePicker("", selection: $form.due, displayedComponents: .date).labelsHidden() }
                Spacer()
                Button("Create request") { create() }
                    .disabled(reason: form.problem, remedy: nil)
                    .accessibilityIdentifier("case.requests.create")
            }
            if let p = form.problem { Text(p).font(.caption).foregroundStyle(.secondary) }
        }
        .padding(.top, 6)
    }

    private static func expectedLine(_ items: [EvidenceRequestItemSpec]) -> String {
        if items.isEmpty { return String(localized: "No months in that period.", bundle: L10n.bundle) }
        let count = items.count
        let list = items.map(\.label).joined(separator: "; ")
        return String(localized: "\(count) items expected: \(list)", bundle: L10n.bundle, comment: "New evidence request; arguments: number of expected items, their labels")
    }

    private func create() {
        guard let details = form.details(), let analysis = appState.investigationAnalysis else { return }
        let caseID = model.caseID, actor = model.actor
        EvidenceRequestRow.perform(model, appState) {
            let r = try await analysis.createEvidenceRequest(caseID: caseID, details: details, actor: actor, at: Date())
            await MainActor.run { model.workspace.state.selectedRequestID = r.id }
        }
        form = EvidenceRequestForm()
        showForm = false
    }
}

/// One request: status, what is missing, what arrived, suggestions, history and the decision.
struct EvidenceRequestRow: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let s: CaseFileSnapshot
    let file: EvidenceRequestFile
    let closed: Bool
    let showDraft: (String) -> Void
    @State private var linkVersion: UUID?
    @State private var linkItem: UUID?
    @State private var eventText = ""
    @State private var decision: EvidenceRequestStatus = .fulfilled
    @State private var decisionNote = ""
    @State private var withdrawReason = ""
    /// ADAPT-10: documents waiting in the case's intake (not yet in the case).
    @State private var waiting: [PendingCaseSource] = []
    /// Gap review E05 — the first control to use when a next action opened this request.
    @FocusState private var linkFocused: Bool

    /// The item a next action opened this request for (nil: none, or another request).
    private var focusedItem: UUID? {
        if case .request(let id, let item)? = model.nextFocus, id == file.id { return item }
        return nil
    }

    /// Opened by a next action: the missing item is chosen and the document picker focused.
    private func takeFocus() {
        guard case .request(let id, let item)? = model.nextFocus, id == file.id else { return }
        if let item { linkItem = item }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            linkFocused = true
        }
    }

    var body: some View {
        let r = file.request
        let progress = file.progress
        DisclosureGroup(isExpanded: Binding(get: { model.workspace.state.selectedRequestID == r.id },
                                             set: { model.workspace.state.selectedRequestID = $0 ? r.id : nil })) {
            details(r, progress).padding(.top, 6).task { await loadWaiting() }
                .onAppear { takeFocus() }
                .onChange(of: model.nextFocus) { _, _ in takeFocus() }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(r.description).font(.callout.weight(.semibold))
                    Text(r.status.label).font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                    if r.isOverdue(at: Date()) { Text("Overdue").font(.caption2.weight(.semibold)).foregroundStyle(.red) }
                }
                Text(progress.summary).font(.caption).foregroundStyle(progress.outstanding.isEmpty ? Color.secondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(8)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityIdentifier("case.requests.row")
    }

    private var candidates: [EvidenceRequestCandidate] {
        s.custody.map { e in
            EvidenceRequestCandidate(sourceVersionID: e.sourceVersionID, knowledgeObjectID: model.objectByVersion[e.sourceVersionID],
                                     name: name(e.sourceVersionID))
        }
    }

    private func name(_ version: UUID) -> String {
        if let label = model.labels[version] { return label }
        let short = String(version.uuidString.prefix(8))
        return String(localized: "Source \(short)", bundle: L10n.bundle, comment: "A document with no name yet; the argument is a short identifier")
    }

    /// The linked document's name, marked when it is a duplicate copy.
    private func receiptName(_ rc: EvidenceRequestReceipt, notCounted: Bool) -> String {
        let n = name(rc.sourceVersionID)
        guard rc.duplicateOf != nil else { return n }
        if notCounted {
            return String(localized: "\(n) (duplicate copy, not counted)", bundle: L10n.bundle, comment: "Evidence request item; the argument is the document's name")
        }
        return String(localized: "\(n) (duplicate copy)", bundle: L10n.bundle, comment: "Evidence request; the argument is the document's name")
    }

    private func receivedLine(_ got: [EvidenceRequestReceipt]) -> String {
        if got.isEmpty { return String(localized: "missing", bundle: L10n.bundle, comment: "Evidence request item with no document received") }
        return got.map { receiptName($0, notCounted: true) }.joined(separator: ", ")
    }

    @ViewBuilder private func details(_ r: EvidenceRequest, _ progress: EvidenceRequestProgress) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Group {
                if let c = r.custodian { Text("From: \(c)") }
                if let aid = r.allegationID, let a = s.allegations.first(where: { $0.id == aid }) { Text("For \(a.label): \(a.text)").lineLimit(2) }
                if let q = r.question { Text("Answers: \(q)") }
                if let due = r.dueAt { Text("Due \(due.formatted(date: .abbreviated, time: .omitted))").foregroundStyle(r.isOverdue(at: Date()) ? .red : .primary) }
            }
            .font(.caption)
            if !file.items.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(file.items) { item in
                        let got = file.receipts.filter { $0.isActive && $0.itemID == item.id }
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: got.contains(where: \.counts) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(got.contains(where: \.counts) ? .green : .secondary).accessibilityHidden(true)
                            Text(item.label).font(.caption.weight(focusedItem == item.id ? .semibold : .regular))
                            Text(receivedLine(got))
                                .font(.caption).foregroundStyle(.secondary)
                            // Gap review §3 — a requested item that arrived recently is marked; whether the request is
                            // fulfilled stays the person's decision.
                            if got.contains(where: { Date().timeIntervalSince($0.linkedAt) < CaseDailyView.recentArrival }) {
                                Text(CaseContextText.text("daily.new", "New")).font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 4).background(Color.orange.opacity(0.2), in: Capsule())
                            }
                        }
                        .padding(.horizontal, focusedItem == item.id ? 4 : 0)
                        .background(focusedItem == item.id ? Color.orange.opacity(0.18) : Color.clear, in: RoundedRectangle(cornerRadius: 4))
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(focusedItem == item.id ? .isSelected : [])
                    }
                }
            }
            let unassigned = file.receipts.filter { $0.isActive && $0.itemID == nil }
            if !unassigned.isEmpty {
                let alsoLinked = unassigned.map { receiptName($0, notCounted: false) }.joined(separator: ", ")
                Text(String(localized: "Also linked: \(alsoLinked)", bundle: L10n.bundle, comment: "Evidence request; the argument is a list of document names"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(EvidenceRequestRevisit.notices(file, allegations: s.allegations, hypotheses: []), id: \.self) { line in
                Label(line, systemImage: "arrow.triangle.2.circlepath").font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // ADAPT-10: a return that arrived but is not yet in the case is staged here against the request.
            let staged = EvidenceRequestMatcher.staged(for: file, pending: waiting)
            if !staged.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Arrived, waiting in intake — may answer this request (not in the case yet; you decide)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(staged) { sug in
                        HStack {
                            Text("\(sug.candidate.name) — \(sug.why)").font(.caption).lineLimit(2)
                            Spacer()
                            Button("Include and link") { includeAndLink(sug.candidate.sourceVersionID, item: sug.itemID) }
                                .controlSize(.small).disabled(closed).caseMapControlHelp("Include and link")
                        }
                    }
                }
                .accessibilityIdentifier("case.requests.staged")
            }
            let suggestions = EvidenceRequestMatcher.suggestions(for: file, candidates: candidates)
            if !suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("May answer this request (you decide)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(suggestions) { sug in
                        HStack {
                            Text("\(sug.candidate.name) — \(sug.why)").font(.caption).lineLimit(2)
                            Spacer()
                            Button("Link") { link(sug.candidate.sourceVersionID, object: sug.candidate.knowledgeObjectID, item: sug.itemID, origin: .suggestion) }
                                .controlSize(.small).disabled(closed)
                                .accessibilityLabel("Link \(sug.candidate.name)")
                        }
                    }
                }
            }
            HStack {
                Picker("Received document", selection: $linkVersion) {
                    Text("Choose…").tag(UUID?.none)
                    ForEach(candidates.filter { c in !file.receipts.contains { $0.isActive && $0.sourceVersionID == c.sourceVersionID } }, id: \.sourceVersionID) {
                        Text($0.name).lineLimit(1).tag(Optional($0.sourceVersionID))
                    }
                }
                .frame(maxWidth: 320)
                .focused($linkFocused)
                if !file.items.isEmpty {
                    Picker("For item", selection: $linkItem) {
                        Text("No particular item").tag(UUID?.none)
                        ForEach(file.items) { Text($0.label).lineLimit(1).tag(Optional($0.id)) }
                    }
                    .frame(maxWidth: 260)
                }
                Button("Link received document") {
                    if let v = linkVersion { link(v, object: model.objectByVersion[v], item: linkItem, origin: .manual) }
                }
                .disabled(reason: linkReason)
                .accessibilityIdentifier("case.requests.link")
            }
            Text("A linked document is checked against the case's scope. Linking never marks the request fulfilled.")
                .font(.caption2).foregroundStyle(.secondary)
            HStack {
                TextField("What happened (e.g. emailed the bank on 3 Nov)", text: $eventText)
                Button("Record sent") { record(.requested) }
                Button("Record reply") { record(.responded) }
                Button("Add note") { record(.note) }
            }
            .disabled(closed)
            HStack {
                Picker("Decision", selection: $decision) {
                    ForEach([EvidenceRequestStatus.confirmed, .partial, .refused, .unobtainable, .fulfilled, .cancelled], id: \.self) { Text($0.label).tag($0) }
                }
                .frame(maxWidth: 260)
                TextField("Why (needed for refused, cannot be obtained, or fulfilled with items missing)", text: $decisionNote)
                Button("Record decision") { decide() }
                    .disabled(reason: closed ? Self.closedReason : nil)
                    .accessibilityIdentifier("case.requests.decide")
            }
            HStack {
                Button("Draft request text…") {
                    let about = r.allegationID.flatMap { id in s.allegations.first { $0.id == id } }.map { "\($0.label) — \($0.text)" } ?? r.question
                    showDraft(EvidenceRequestDraft.text(file, caseTitle: s.caseHeader.title, about: about, requester: model.actor))
                }
                Spacer()
            }
            // Case plan 2026-11-16 (ADAPT-10): whether it was actually sent — prepared, handed over, confirmed.
            EvidenceRequestDeliveryBlock(caseID: model.caseID, file: file, actor: model.actor, closed: closed) {
                let about = r.allegationID.flatMap { id in s.allegations.first { $0.id == id } }.map { "\($0.label) — \($0.text)" } ?? r.question
                return EvidenceRequestDraft.text(file, caseTitle: s.caseHeader.title, about: about, requester: model.actor)
            }
            let active = file.receipts.filter(\.isActive)
            if !active.isEmpty {
                DisclosureGroup("Withdraw a wrong link") {
                    TextField("Why it was linked by mistake (required)", text: $withdrawReason)
                    ForEach(active) { rc in
                        HStack {
                            Text(name(rc.sourceVersionID)).font(.caption)
                            Spacer()
                            Button("Withdraw link") { withdraw(rc.id) }
                                .controlSize(.small)
                                .disabled(reason: withdrawDisabledReason)
                        }
                    }
                }
                .font(.caption)
            }
            DisclosureGroup("History (\(file.events.count + (file.events.contains { $0.kind == .created } ? 0 : 1)))") {
                VStack(alignment: .leading, spacing: 2) {
                    if !file.events.contains(where: { $0.kind == .created }) {
                        Text("\(r.createdAt.formatted(date: .abbreviated, time: .shortened)) — Created by \(r.actor)").font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(file.events) { e in
                        Text("\(e.occurredAt.formatted(date: .abbreviated, time: .shortened)) — \(e.kind.label)"
                             + (e.statusAfter.map { ": \($0.label)" } ?? "") + (e.detail.map { " — \($0)" } ?? "") + " (\(e.actor))")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.caption)
        }
    }

    private static var closedReason: String { String(localized: "The case is closed.", bundle: L10n.bundle) }

    private var linkReason: String? {
        if linkVersion == nil { return String(localized: "Choose the document that arrived.", bundle: L10n.bundle) }
        return closed ? Self.closedReason : nil
    }

    private var withdrawDisabledReason: String? {
        if withdrawReason.trimmingCharacters(in: .whitespaces).isEmpty { return String(localized: "Say why first.", bundle: L10n.bundle) }
        return closed ? Self.closedReason : nil
    }

    // MARK: - Actions (each a paid case edit, recorded, then the case reloads)

    static func perform(_ model: CaseFileModel, _ app: AppState, _ body: @escaping @Sendable () async throws -> Void) {
        guard PurchaseCenter.shared.allowPaidAction("edit the case file") else { return }
        model.busy = true
        Task { @MainActor in
            defer { model.busy = false }
            do { try await body(); model.error = nil } catch { model.report(error) }
            await model.load(app)
        }
    }

    private func loadWaiting() async {
        guard let intake = appState.investigationWorkspaceIntake else { return }
        do { waiting = try await intake.preview(caseID: model.caseID).pending } catch {
            KalsmritikoshLog.ui.error("Intake waiting list not read: \(error.localizedDescription, privacy: .public)")
            waiting = []
        }
    }

    /// Include the waiting document in the case (through the intake contract, recorded as the person's decision), then
    /// link it to the request as received.
    private func includeAndLink(_ version: UUID, item: UUID?) {
        guard let analysis = appState.investigationAnalysis, let intake = appState.investigationWorkspaceIntake else { return }
        let id = file.id, actor = model.actor, caseID = model.caseID
        Self.perform(model, appState) {
            _ = try await intake.include(caseID: caseID, approved: [version], actor: actor, at: Date())
            _ = try await analysis.linkReceivedSource(requestID: id, itemID: item, sourceVersionID: version, knowledgeObjectID: nil,
                                                      origin: .suggestion, actor: actor, at: Date())
        }
        waiting.removeAll { $0.sourceVersionID == version }
    }

    private func link(_ version: UUID, object: UUID?, item: UUID?, origin: EvidenceReceiptOrigin) {
        guard let analysis = appState.investigationAnalysis else { return }
        let id = file.id, actor = model.actor
        Self.perform(model, appState) {
            _ = try await analysis.linkReceivedSource(requestID: id, itemID: item, sourceVersionID: version, knowledgeObjectID: object,
                                                      origin: origin, actor: actor, at: Date())
        }
        linkVersion = nil; linkItem = nil
    }

    private func record(_ kind: EvidenceRequestEventKind) {
        guard let analysis = appState.investigationAnalysis else { return }
        let id = file.id, actor = model.actor, text = eventText
        Self.perform(model, appState) { try await analysis.recordRequestEvent(requestID: id, kind: kind, detail: text, actor: actor, at: Date()) }
        eventText = ""
    }

    private func decide() {
        guard let analysis = appState.investigationAnalysis else { return }
        let id = file.id, rev = file.request.revision, actor = model.actor, status = decision, note = decisionNote
        Self.perform(model, appState) {
            _ = try await analysis.decideRequest(requestID: id, expectedRevision: rev, status: status, note: note, actor: actor, at: Date())
        }
        decisionNote = ""
    }

    private func withdraw(_ receipt: UUID) {
        guard let analysis = appState.investigationAnalysis else { return }
        let actor = model.actor, why = withdrawReason
        Self.perform(model, appState) { try await analysis.withdrawReceivedSource(receiptID: receipt, reason: why, actor: actor, at: Date()) }
        withdrawReason = ""
    }
}
