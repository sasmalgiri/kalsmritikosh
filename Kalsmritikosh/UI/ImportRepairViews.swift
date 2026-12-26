//
//  ImportRepairViews.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 E06 — the remedies beside each file not read, where the file is shown (the "Which files, and why…"
//  list after Add documents, and the overview's "What the app could read"). After a repair the case is read again, the counts
//  before and after are shown, and the questions answered while the document could not be read are offered to ask again.
//

import SwiftUI
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import os

extension CaseFileModel {
    /// The case's documents now (a retry runs only on one of these — never on an excluded document).
    var versionsInCase: Set<UUID> { Set(snapshot?.custody.map(\.sourceVersionID) ?? []) }

    /// Run a remedy the person chose for a file.
    func repair(_ remedy: ImportRemedy, _ item: ImportRepairItem, app: AppState) {
        switch remedy {
        case .retryReading: retryReading(item, app: app)
        case .clearerCopy: chooseClearerCopy(item, app: app)
        case .requestMissingPage: requestMissingPage(item, app: app)
        case .recordLimitation: recordLimitation(item, app: app)
        case .readAnyway: readAnyway(item, app: app)
        }
    }

    /// Format coverage D7 — "Read anyway": the picture's content is marked to be read whatever the policy says
    /// (ImageOCRForceRead, by the exact version's content hash), then it is read again like "Retry reading".
    private func readAnyway(_ item: ImportRepairItem, app: AppState) {
        guard let version = item.sourceVersionID, let db = app.database else { return }
        Task {
            do {
                if let hash = try await db.query("SELECT content_hash FROM source_versions WHERE id = ? LIMIT 1;", [.uuid(version)]).first?.string(0) {
                    ImageOCRForceRead.request(contentHash: hash.lowercased())
                }
            } catch {
                KalsmritikoshLog.ui.error("Read anyway: version unreadable: \(error.localizedDescription, privacy: .public)")
            }
            retryReading(item, app: app)
        }
    }

    private func retryReading(_ item: ImportRepairItem, app: AppState) {
        guard let version = item.sourceVersionID, ImportRepair.mayRetry(version, inCase: versionsInCase) else {
            repairNotice = CaseContextText.text("repair.retry.refused", "Not read again: this document is not in the case now (it was excluded or replaced).")
            return
        }
        guard let ingest = app.ingest else { return }
        let before = coverage
        busy = true
        Task {
            defer { busy = false }
            // D2 / D8 — read again in the language confirmed for this source (E08), then the case's reading languages.
            var languages = EvidenceLanguageStore.confirmed(version).map { [$0] } ?? []
            if let db = app.database { languages += await CaseDocumentAdder.readingLanguages(database: db, caseID: caseID) }
            do {
                try await ReadingLanguages.reading(in: languages) {
                    _ = try await ingest.ensureUpgrade(sourceVersionID: version, goal: .evidenceReady, execution: .foreground)
                    _ = try await ingest.reprocess(sourceVersionID: version, force: true)
                }
            } catch {
                KalsmritikoshLog.ui.error("Repair: reading again failed: \(error.localizedDescription, privacy: .public)")
                repairNotice = String(format: CaseContextText.text("repair.retry.failed", "Could not read it again: %@. The original and everything read before are kept."),
                                      error.localizedDescription)
                return
            }
            let started = Date()
            await load(app)
            await noteOutcome(item, before: before, at: started, app: app)
        }
    }

    /// The counts before and after, and the questions to ask again (when the document is now read).
    private func noteOutcome(_ item: ImportRepairItem, before: CaseCoverageReadout?, at date: Date, app: AppState) async {
        guard let before, let after = coverage else { return }
        let turns = await caseTurns(app)
        let result = ImportRepair.outcome(name: item.name, before: before, after: after, turns: turns, repairedAt: date)
        repairResult = result
        repairNotice = result.repaired
            ? String(format: CaseContextText.text("repair.done", "%@ is read now."), item.name)
            : String(format: CaseContextText.text("repair.notChanged", "%@ was read again, but it is still not readable. Try a clearer copy, or record the limitation."), item.name)
    }

    /// The case's Ask conversations (for the answers given while a document could not be read).
    private func caseTurns(_ app: AppState) async -> [ConversationTurn] {
        guard let db = app.database else { return [] }
        let repo = ConversationsRepository(database: db)
        do {
            var out: [ConversationTurn] = []
            for c in try await repo.recent(limit: 20, caseID: caseID) { out += try await repo.turns(for: c.id) }
            return out
        } catch {
            KalsmritikoshLog.ui.error("Repair: the case's answers could not be read: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    private func chooseClearerCopy(_ item: ImportRepairItem, app: AppState) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = String(format: CaseContextText.text("repair.copy.panel", "Choose a clearer copy of %@. The original stays in the case as received."), item.name)
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        addDocuments(app, urls: panel.urls)
        repairNotice = String(format: CaseContextText.text("repair.copy.added", "A clearer copy of %@ is being added. The original stays in the case as received."), item.name)
    }

    private func requestMissingPage(_ item: ImportRepairItem, app: AppState) {
        guard let analysis = app.investigationAnalysis else { return }
        let details = EvidenceRequestDetails(
            description: String(format: CaseContextText.text("repair.request.what", "Complete, readable copy of %@"), item.name),
            question: item.reason,
            items: [EvidenceRequestItemSpec(label: String(format: CaseContextText.text("repair.request.item", "The missing or unreadable pages of %@"), item.name))])
        let caseID = caseID, actor = actor
        EvidenceRequestRow.perform(self, app) {
            let r = try await analysis.createEvidenceRequest(caseID: caseID, details: details, actor: actor, at: Date())
            await MainActor.run {
                // Opened where it is drafted and sent — by the person (the app sends nothing).
                self.workspace.state.selectedRequestID = r.id
                self.tab = .evidence
                self.scrollTarget = CaseNextTarget.anchor(r.id)
            }
        }
        repairNotice = CaseContextText.text("repair.request.made", "An evidence request was created for the missing pages. Use “Draft request text…” to send it yourself — the app sends nothing.")
    }

    private func recordLimitation(_ item: ImportRepairItem, app: AppState) {
        let caseID = caseID, actor = actor, detail = item.name + ": " + item.reason
        run(app) { try await $0.file.logAction(caseID: caseID, action: "reading limitation recorded", detail: detail, actor: actor) }
        repairNotice = String(format: CaseContextText.text("repair.limit.done", "Recorded in the case log: %@ could not be read (%@)."), item.name, item.reason)
    }
}

/// The files with their reasons and the remedies each allows; after a repair, what changed and what to ask again.
struct ImportRepairList: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let items: [ImportRepairItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name + " — " + item.reason).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    if let note = item.note {
                        Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    } else {
                        HStack(spacing: 10) {
                            ForEach(item.remedies, id: \.self) { remedy in
                                Button(remedy.label) { model.repair(remedy, item, app: appState) }
                                    .help(remedy.help)
                                    .accessibilityHint(remedy.help)
                                    .disabled(model.busy)
                            }
                        }
                        .buttonStyle(.borderless).font(.caption)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("case.repair.item")
            }
            if let notice = model.repairNotice {
                Text(notice).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if let result = model.repairResult { outcome(result) }
        }
    }

    @ViewBuilder private func outcome(_ r: ImportRepairOutcome) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(r.countsLine).font(.caption.weight(.semibold))
            if !r.affectedQuestions.isEmpty {
                Text(CaseContextText.text("repair.affected", "Answered while this document could not be read — ask again to check them:"))
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(r.affectedQuestions, id: \.self) { q in
                    HStack(alignment: .firstTextBaseline) {
                        Text(q).font(.caption).lineLimit(2)
                        Spacer()
                        Button(CaseContextText.text("repair.askAgain", "Ask again")) {
                            // Gap review E01's hand-off: asked in this case only.
                            appState.pendingSearchHandoff = SearchHandoff(caseID: model.caseID, query: q, mode: .ask)
                            SurfaceOpener.open(.ask)
                        }
                        .buttonStyle(.borderless).font(.caption)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("case.repair.outcome")
    }
}
