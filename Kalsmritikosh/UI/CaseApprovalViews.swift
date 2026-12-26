//
//  CaseApprovalViews.swift
//  Kalsmritikosh
//
//  Owner audit 2026-12-08 (A6) — "Who approved it": recorded on a payment (Case tools ▸ Money, on each record) or on a key
//  decision (Case tools ▸ Money and People in the case), with the approver as the source names them, the date as written and
//  the exact words from a case document (checked there). Listed with "Withdraw…" (kept, with the reason). The map shows it on
//  the payment; the case report prints it.
//  MONEY-13 — each money entry with a source has "Open source", opening the cited document at the quoted words.
//

import SwiftUI
import os

/// What the approval sheet records: a payment (its record) or a decision.
struct CaseApprovalDraft: Identifiable {
    let id = UUID()
    let kind: CaseApprovalSubject
    let record: CaseMoneyRecord?
}

/// MONEY-13 — a money entry's source to open.
struct CaseMoneySourceTarget: Identifiable {
    let id = UUID()
    let objectID: UUID
    let sourceVersionID: UUID
    let quote: String?
    let blockID: UUID?
}

/// One money entry: its line, where it comes from, and "Open source" when it has a document.
struct CaseMoneyEntryLine: View {
    let record: CaseMoneyRecord
    let open: (CaseMoneyRecord) -> Void
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(CaseMoneyTool.recordLine(record)).font(.caption).fixedSize(horizontal: false, vertical: true)
                Text(record.provenance).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            if record.sourceVersionID != nil {
                Button("Open source") { open(record) }
                    .buttonStyle(.platformLink).font(.caption)
                    .caseMapControlHelp("Open source")
                    .accessibilityIdentifier("case.money.openSource")
            }
        }
    }
}

/// The approvals of the case: each one, its source, and "Withdraw…"; a decision's approval can be recorded here.
struct CaseApprovalsBlock: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    /// When the money tool shows the block it passes its ledger (and reloads); otherwise the block reads its own.
    var ledger: CaseMoneyLedger? = nil
    var changed: (() -> Void)? = nil
    @State private var own: CaseMoneyLedger?
    @State private var documents: [CaseMoneyDocument] = []
    @State private var draft: CaseApprovalDraft?
    @State private var withdrawing: CaseApproval?
    @State private var notice: String?

    private var current: CaseMoneyLedger? { ledger ?? own }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let active = current?.approvals.filter(\.isActive) ?? []
            Text("Who approved (\(active.count))").font(.headline)
            Text("Who approved a payment or a key decision, as the documents name them, with the words that say so.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(active) { a in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(a.subjectKind.label): \(a.subject)").font(.caption.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        Text(a.approvedBy).font(.caption).fixedSize(horizontal: false, vertical: true)
                        Text(a.sourceLine(place: a.blockID.flatMap { current?.approvalPlaces[$0] }))
                            .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button("Withdraw…") { withdrawing = a }.controlSize(.small).caseMapControlHelp("Withdraw…")
                }
                .accessibilityIdentifier("case.approval.row")
            }
            Button("Record who approved a decision…") { draft = CaseApprovalDraft(kind: .decision, record: nil) }
                .caseMapControlHelp("Record who approved a decision…")
            if let notice { Text(notice).font(.caption).fixedSize(horizontal: false, vertical: true) }
        }
        .sheet(item: $draft) { d in
            CaseApprovalSheet(caseID: caseID, actor: actor, draft: d, documents: documents) { message in
                draft = nil
                if let message { notice = message; reload() }
            }
        }
        .sheet(item: $withdrawing) { a in
            CaseMapTextSheet(title: "Withdraw this approval", hint: "Why (e.g. recorded against the wrong payment)",
                             note: "The approval is kept, marked withdrawn, with your reason. It leaves the money tool, the map and the report.") { text in
                Task { await withdraw(a, reason: text) }
            } close: { withdrawing = nil }
        }
        .task { await load() }
    }

    private func reload() { if let changed { changed() } else { Task { await load() } } }

    private func load() async {
        guard let file = appState.caseFiles?.file else { return }
        do {
            documents = try await file.moneyCaseDocuments(caseID: caseID)
            if ledger == nil { own = try await file.moneyLedger(caseID: caseID) }
        } catch {
            KalsmritikoshLog.ui.error("Approvals not read: \(error.localizedDescription, privacy: .public)")
            notice = String(localized: "The approvals could not be read: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    private func withdraw(_ a: CaseApproval, reason: String) async {
        guard let file = appState.caseFiles?.file else { return }
        do {
            try await file.withdrawApproval(caseID: caseID, id: a.id, reason: reason, actor: actor)
            withdrawing = nil
            notice = String(localized: "Withdrawn (kept, with your reason).", bundle: L10n.bundle)
            reload()
        } catch {
            KalsmritikoshLog.ui.error("Approval not withdrawn: \(error.localizedDescription, privacy: .public)")
            notice = String(localized: "Not withdrawn: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }
}

/// Record who approved a payment or a decision.
struct CaseApprovalSheet: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    let draft: CaseApprovalDraft
    let documents: [CaseMoneyDocument]
    let done: (String?) -> Void
    @State private var subject = ""
    @State private var approver = ""
    @State private var role = ""
    @State private var when = ""
    @State private var source: UUID?
    @State private var quote = ""
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(draft.kind == .payment ? "Who approved this payment" : "Who approved a decision").font(.headline)
            if let r = draft.record {
                Text(CaseMoneyTool.recordLine(r)).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            TextField(draft.kind == .payment ? "What was approved (e.g. the second payment to the supplier)" : "The decision (e.g. moving the delivery date)",
                      text: $subject).textFieldStyle(.roundedBorder)
            TextField("Who approved it, as the document names them", text: $approver).textFieldStyle(.roundedBorder)
            HStack {
                TextField("Their role there, optional (e.g. director)", text: $role).textFieldStyle(.roundedBorder)
                TextField("Date as written, optional", text: $when).textFieldStyle(.roundedBorder)
            }
            Picker("Where it is said", selection: $source) {
                Text("No document — my own entry").tag(UUID?.none)
                ForEach(documents) { d in Text(d.name).tag(Optional(d.id)) }
            }
            .caseMapControlHelp("Where it is said")
            TextField("The words that say so, exactly as the document writes them", text: $quote, axis: .vertical)
                .lineLimit(1...3).textFieldStyle(.roundedBorder)
            Text("The words are looked for in the chosen document before anything is recorded; the page is cited when the reading recorded one.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let problem { Text(problem).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                Button("Cancel") { done(nil) }.keyboardShortcut(.cancelAction)
                Button("Record approval") { Task { await save() } }
                    .keyboardShortcut(.defaultAction)
                    .caseMapControlHelp("Record approval")
                    .disabled(reason: blocked)
            }
        }
        .padding(16)
        .platformFrame(width: 520)
        .onAppear {
            if let r = draft.record, subject.isEmpty {
                subject = [r.kind.label, r.payeeName.map { "to \($0)" }, r.reference].compactMap { $0 }.joined(separator: " ")
                source = r.sourceVersionID
            }
        }
    }

    private var blocked: String? {
        if subject.trimmingCharacters(in: .whitespaces).isEmpty { return "Say what was approved." }
        if approver.trimmingCharacters(in: .whitespaces).isEmpty { return "Type who approved it." }
        if !quote.trimmingCharacters(in: .whitespaces).isEmpty && source == nil { return "Choose the document the words come from." }
        return nil
    }

    private func save() async {
        guard let file = appState.caseFiles?.file else { return }
        var input = CaseApprovalInput(subjectKind: draft.kind, moneyRecordID: draft.record?.id, subject: subject, approver: approver)
        input.approverRole = role; input.approvedText = when; input.quote = quote
        if let s = source {
            input.sourceVersionID = s
            input.sourceName = documents.first { $0.id == s }?.name
        }
        do {
            _ = try await file.recordApproval(caseID: caseID, input, actor: actor)
            done("Recorded: \(approver.trimmingCharacters(in: .whitespaces)) approved it.")
        } catch {
            KalsmritikoshLog.ui.error("Approval not recorded: \(error.localizedDescription, privacy: .public)")
            problem = "Not recorded: \(error.localizedDescription)"
        }
    }
}

/// MONEY-13 — the cited document of a money entry, opened at its words.
struct CaseMoneySourceSheet: View {
    let target: CaseMoneySourceTarget
    let close: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            PinnedSourceView(objectID: target.objectID, sourceVersionID: target.sourceVersionID, quote: target.quote, blockID: target.blockID)
            HStack { Spacer(); Button("Close", action: close).keyboardShortcut(.cancelAction) }.padding(10)
        }
        .platformFrame(minWidth: 640, minHeight: 480)
    }
}
