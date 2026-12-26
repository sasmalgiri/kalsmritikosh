//
//  CaseMapLinkEditor.swift
//  Kalsmritikosh
//
//  Map story P4 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.4): the link editor. One editor for every way a person draws a
//  line by hand — dragging the ○ on a card to another card, "Link to another item…" (the keyboard path: choose the other
//  item from a searchable list), and correcting an AI suggestion. It offers only the kinds of line that join the two kinds
//  of item (CaseMapLinkRules), with each kind's line sample and verb; the person's own words on the line (at most 80
//  characters); how certain; when it holds; "Where is this said?" — a passage of the case found by the case search (its
//  documents and its own records), or "None — my own judgement" (then the line is dotted and never documentary support); and
//  the reason, which is required. Everything is written through CaseMapRepository; nothing is sent anywhere.
//

import SwiftUI
import os

/// One passage the person may choose for "Where is this said?".
struct CaseMapPassageChoice: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    let source: CaseMapSourceRef
}

/// Finds passages of the case for a link's source: the case search over its documents (each match's words) and over its own
/// records (a record's cited passage). Reads the library only.
@MainActor
enum CaseMapPassageFinder {
    static let documentLimit = 12
    static let perDocument = 3

    static func find(_ app: AppState, caseID: UUID, words: String, projection: CaseMapProjection) async -> (choices: [CaseMapPassageChoice], note: String?) {
        let text = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return ([], "Type words from the passage, then choose Find.") }
        guard let db = app.database else { return ([], "The library isn't open yet; nothing was searched.") }
        let service = CaseSearchService(sources: CaseSearchSources.live(database: db, map: CaseMapServiceFactory.map(app)))
        switch await service.run(caseID: caseID, text: text) {
        case .rejected(let why, _):
            return ([], why.joined(separator: " "))
        case .failed(let why):
            KalsmritikoshLog.ui.error("Link source search failed: \(why, privacy: .public)")
            return ([], "The case could not be searched: \(why)")
        case .ran(let run):
            var out: [CaseMapPassageChoice] = []
            for hit in run.hits.prefix(documentLimit) {
                for w in hit.witnesses.prefix(perDocument) {
                    let loc = hit.locator(w)
                    guard loc.sourceVersionID != nil else { continue }
                    let quote = cleaned(w.snippet)
                    let name = hit.name + (w.page.map { ", p. \($0)" } ?? "")
                    out.append(CaseMapPassageChoice(id: "doc:\(hit.objectID.uuidString):\(w.range.lowerBound)", title: name, detail: "“\(quote)”",
                                                    source: CaseMapSourceRef(sourceVersionID: loc.sourceVersionID, objectID: hit.objectID, blockID: nil,
                                                                             documentName: name, quote: quote)))
                }
            }
            // The case's own records with a cited passage (a chronology entry, a statement, a report point…).
            for hit in run.records?.hits.prefix(documentLimit) ?? [] {
                guard let n = projection.node(hit.record),
                      let s = n.sources.first(where: { $0.sourceVersionID != nil && $0.positionAvailable }) else { continue }
                out.append(CaseMapPassageChoice(id: "rec:\(hit.record.key)", title: "\(hit.classLabel): \(hit.title)",
                                                detail: s.quote.map { "“\($0)”" } ?? (s.documentName ?? "A document of the case"), source: s))
            }
            let note = out.isEmpty ? "No passage of this case has those words. Try other words, or choose “None — my own judgement”." : nil
            return (out, note)
        }
    }

    /// The words of a match as a quote: the ellipses the search adds around it removed.
    static func cleaned(_ snippet: String) -> String {
        var s = snippet.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasPrefix("…") { s.removeFirst() }
        while s.hasSuffix("…") { s.removeLast() }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// What the editor was opened for.
struct CaseMapLinkEditorRequest: Identifiable, Equatable {
    enum Mode: Equatable {
        /// A new line (dragged, or "Link to another item…").
        case new
        /// "Correct" an AI suggestion: saved as the person's link, the suggestion recorded as edited.
        case correct(proposalID: UUID)
    }
    let id = UUID()
    var draft: CaseMapLinkDraft
    var mode: Mode = .new
    /// Where the drag ended (the popover's anchor on the map), in the map's points; nil from the keyboard path.
    var anchor: CGPoint? = nil
}

struct CaseMapLinkEditor: View {
    @Environment(AppState.self) private var appState
    let projection: CaseMapProjection
    let caseID: UUID
    let request: CaseMapLinkEditorRequest
    let save: (CaseMapLinkDraft) -> Void
    let cancel: () -> Void

    @State private var draft: CaseMapLinkDraft
    @State private var validity = CaseMapValidityForm()
    @State private var find = ""
    @State private var words = ""
    @State private var choices: [CaseMapPassageChoice] = []
    @State private var searchNote: String?
    @State private var searching = false
    @State private var ownJudgement = true

    init(projection: CaseMapProjection, caseID: UUID, request: CaseMapLinkEditorRequest,
         save: @escaping (CaseMapLinkDraft) -> Void, cancel: @escaping () -> Void) {
        self.projection = projection; self.caseID = caseID; self.request = request; self.save = save; self.cancel = cancel
        _draft = State(initialValue: request.draft)
        _ownJudgement = State(initialValue: request.draft.source == nil)
    }

    private var chooseTarget: Bool { request.draft.to == nil }

    private var candidates: [CaseMapNode] {
        let w = find.lowercased().split(separator: " ").map(String.init)
        return projection.nodes.filter { n in
            n.id != draft.from && CaseMapRecordKind.linkable.contains(n.id.kind) && !CaseMapLinkRules.allowed(from: draft.from, to: n.id).isEmpty
                && (w.isEmpty || w.allSatisfy { n.title.lowercased().contains($0) })
        }
    }

    private var title: String {
        if case .correct = request.mode { return "Correct the suggested link" }
        return "Link to another item"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.headline)
                Text("From: \(projection.node(draft.from)?.title ?? "?")").font(.caption).lineLimit(2)
                if chooseTarget {
                    TextField("Find the other item", text: $find)
                    List(candidates, selection: Binding(get: { draft.to }, set: { pick($0) })) { n in
                        Label(n.title, systemImage: n.kind.symbol).lineLimit(1).tag(Optional(n.id))
                    }
                    .frame(height: 150)
                    .accessibilityLabel("The other item")
                } else {
                    Text("To: \(draft.to.flatMap { projection.node($0)?.title } ?? "?")").font(.caption).lineLimit(2)
                }
                kindSection
                TextField("Words on the line (optional, up to \(CaseMapRepository.labelLimit) characters)", text: $draft.label)
                    .caseMapControlHelp("Words on the line")
                if draft.label.count > CaseMapRepository.labelLimit {
                    Text("\(draft.label.count) of \(CaseMapRepository.labelLimit) characters — shorten it.").font(.caption2).foregroundStyle(.red)
                }
                Picker("How certain", selection: $draft.certainty) { ForEach(CaseMapCertainty.allCases) { Text($0.label).tag($0) } }
                CaseMapValidityFields(form: $validity)
                sourceSection
                TextField("Why are they linked? (your reason is kept with the link)", text: $draft.rationale, axis: .vertical).lineLimit(2...4)
                Text("A link records your reasoning. It decides nothing; a link with no passage is your own judgement, never documentary support.")
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button("Cancel") { cancel() }.keyboardShortcut(.cancelAction)
                    Button("Record link") {
                        var d = draft
                        d.validity = validity.value
                        if ownJudgement { d.source = nil }
                        save(d)
                        cancel()
                    }
                    .keyboardShortcut(.defaultAction)
                    .caseMapControlHelp("Record link")
                    .disabled(reason: currentProblem)
                }
            }
            .padding(16)
        }
        .platformFrame(width: 520)
        .frame(minHeight: 420, maxHeight: 640)
        .accessibilityIdentifier("case.map.linkEditor")
        .onAppear {
            if let v = request.draft.validity {
                validity.hasFrom = v.from != nil; validity.from = v.from ?? Date()
                validity.hasTo = v.to != nil; validity.to = v.to ?? Date()
                validity.text = v.text ?? ""
            }
        }
    }

    private var currentProblem: String? {
        var d = draft
        d.validity = validity.value
        if let p = d.problem { return p }
        if !ownJudgement && d.source == nil { return "Choose the passage, or “None — my own judgement”." }
        return validity.problem
    }

    private func pick(_ to: CaseMapNodeID?) {
        draft.to = to
        if let to, !(draft.type.map { CaseMapLinkRules.allowed(from: draft.from, to: to).contains($0) } ?? false) {
            draft.type = CaseMapLinkRules.suggested(from: draft.from, to: to)
        }
    }

    @ViewBuilder private var kindSection: some View {
        let kinds = draft.allowedTypes
        if kinds.isEmpty {
            Text("These two items cannot be linked by hand. A link joins records of the case: a document, a statement, a chronology entry, a person, a question, a task, a request, a report or a money record.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Kind of line").font(.caption.weight(.semibold))
            VStack(alignment: .leading, spacing: 2) {
                ForEach(kinds) { t in
                    Button { draft.type = t } label: {
                        HStack(spacing: 8) {
                            Image(systemName: draft.type == t ? "largecircle.fill.circle" : "circle").accessibilityHidden(true)
                            CaseMapLegendLine(style: CaseMapStyle.link(type: t), dash: CaseMapVisual.dash(t), money: CaseMapStyle.isMoney(t))
                                .frame(width: 44, height: 12).accessibilityHidden(true)
                            Text(CaseMapStyle.link(type: t).verb).font(.caption.weight(.medium))
                            Text("— " + t.label).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t.label)
                    .accessibilityAddTraits(draft.type == t ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder private var sourceSection: some View {
        Text("Where is this said?").font(.caption.weight(.semibold))
        Picker("Where is this said?", selection: $ownJudgement) {
            Text("A passage of this case").tag(false)
            Text("None — my own judgement").tag(true)
        }
        .pickerStyle(.platformRadioGroup).labelsHidden()
        .caseMapControlHelp("Where is this said?")
        if ownJudgement {
            Text("Saved as your own judgement: drawn as a dotted line, “\(CaseMapStyle.ownJudgementText)”.")
                .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else {
            if let s = draft.source {
                Label(CaseMapHoverCard.sourceLine(s, places: [:]), systemImage: "quote.opening")
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                TextField("Words from the passage", text: $words).onSubmit { runFind() }
                Button("Find") { runFind() }.disabled(reason: searching ? "Searching…" : nil)
                    .help("Searches this case's documents and records for these words and lists the passages; choose the one that says it.")
                if searching { ProgressView().controlSize(.small) }
            }
            if let n = searchNote { Text(n).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            if !choices.isEmpty {
                List(choices) { c in
                    Button { draft.source = c.source } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.title).font(.caption.weight(.medium)).lineLimit(1)
                            Text(c.detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(draft.source == c.source ? .isSelected : [])
                }
                .frame(height: 130)
            }
        }
    }

    private func runFind() {
        let w = words
        searching = true
        Task {
            let r = await CaseMapPassageFinder.find(appState, caseID: caseID, words: w, projection: projection)
            choices = r.choices; searchNote = r.note; searching = false
        }
    }
}

extension CaseMapWorkspaceModel {
    /// Whether a line may be drawn by hand from this item now (a linkable kind, the live map, an open case).
    func canStartLink(from id: CaseMapNodeID) -> Bool {
        guard CaseMapRecordKind.linkable.contains(id.kind), !isHistorical, let p = projection, !p.isClosed else { return false }
        return p.node(id) != nil
    }

    /// CS6 (Deep Engineering §8.3) — the explicit link command ("Link to another item…", L on the map, ⌃⌘L in the details):
    /// the same editor as dragging the ○ with the other item still to choose. Both paths end in `saveFromEditor(_:mode: .new…)`.
    @discardableResult
    func startLinkFromCommand(_ id: CaseMapNodeID, anchor: CGPoint? = nil) -> Bool {
        guard canStartLink(from: id) else { return false }
        hideCard()
        linkEditor = CaseMapLinkEditorRequest(draft: CaseMapLinkDraft(from: id), anchor: anchor)
        return true
    }

    /// The drag path: the ○ of one card dropped on another — the editor opens with both ends chosen.
    @discardableResult
    func startLinkFromDrag(from: CaseMapNodeID, to: CaseMapNodeID, anchor: CGPoint) -> Bool {
        guard from != to, canStartLink(from: from) else { return false }
        hideCard()
        linkEditor = CaseMapLinkEditorRequest(draft: CaseMapLinkDraft(from: from, to: to), anchor: anchor)
        return true
    }

    /// Owner 2026-12-17: a record carried onto another in the 3D map — the same editor as the 2D drag, as a sheet.
    @discardableResult
    func startLinkFrom3D(from: CaseMapNodeID, to: CaseMapNodeID) -> Bool {
        guard from != to, canStartLink(from: from) else { return false }
        hideCard()
        linkEditor = CaseMapLinkEditorRequest(draft: CaseMapLinkDraft(from: from, to: to), anchor: nil)
        return true
    }

    /// What the link editor saves: a new line by hand (or, map story P5, a corrected AI suggestion).
    func saveFromEditor(_ d: CaseMapLinkDraft, mode: CaseMapLinkEditorRequest.Mode, repository: CaseMapRepository?, actor: String) async {
        linkEditor = nil
        switch mode {
        case .new: await recordLink(d, repository: repository, actor: actor)
        case .correct(let proposalID): await saveCorrection(d, proposalID: proposalID, actor: actor)
        }
    }

    /// CS6 (Deep Engineering §8.5) — "Not a name" on a name found in the documents: recorded append-only with who and why;
    /// the card is no longer drawn; the ledger's entity and its mentions are unchanged. Returns why not, or nil.
    @discardableResult
    func markNotAName(_ id: CaseMapNodeID, repository: CaseMapRepository?, actor: String) async -> String? {
        guard let repository else { return "The library isn't open yet; nothing was recorded." }
        guard CaseMapStoryRules.isFoundName(id), let n = projection?.node(id), !isHistorical else { return "Not a name found in the documents." }
        do {
            _ = try await repository.markNotAName(caseID: caseID, entity: id, name: n.title, reason: CaseMapFoundNameReview.mapReason, actor: actor)
            if selection == .node(id) { select(nil, recordBack: false) }
            error = nil
            notice = CaseContextText.text("workspace.found.notAName.done", "“%@” is marked as not a name and is no longer drawn. The documents and what was read from them are unchanged; “Words marked not a name” shows it again.")
                .replacingOccurrences(of: "%@", with: n.title)
            return nil
        } catch {
            KalsmritikoshLog.ui.error("Case map: not-a-name not recorded: \(error.localizedDescription, privacy: .public)")
            self.error = String(localized: "Not recorded: \(error.localizedDescription)", bundle: L10n.bundle)
            return error.localizedDescription
        }
    }

    /// Show a name marked "Not a name" again (the marking stays in the record, with this restoring after it).
    func restoreName(_ d: CaseMapLinkDismissal, repository: CaseMapRepository?, actor: String) async {
        guard let repository else { return }
        do {
            _ = try await repository.restoreName(caseID: caseID, d, reason: "Shown again from the map", actor: actor)
            notice = CaseContextText.text("workspace.found.notAName.restored", "The name is drawn again as a candidate. Its marking stays in the case record.")
        } catch {
            KalsmritikoshLog.ui.error("Case map name not shown again: \(error.localizedDescription, privacy: .public)")
            self.error = String(localized: "Not shown again: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    /// Show a dismissed automatic line again (the dismissal stays in the record, with this restoring after it).
    func restoreLine(_ d: CaseMapLinkDismissal, repository: CaseMapRepository?, actor: String) async {
        guard let repository else { return }
        do {
            _ = try await repository.restoreLine(caseID: caseID, d, reason: "Shown again from the map", actor: actor)
            notice = String(localized: "The automatic line is shown again. Its dismissal stays in the case record.", bundle: L10n.bundle)
        } catch {
            KalsmritikoshLog.ui.error("Case map line not shown again: \(error.localizedDescription, privacy: .public)")
            self.error = String(localized: "Not shown again: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    /// Map story P4 — record a line drawn by hand (with its passage and words), and make it undoable. Returns why not, or nil.
    @discardableResult
    func recordLink(_ d: CaseMapLinkDraft, repository: CaseMapRepository?, actor: String) async -> String? {
        guard let repository else { return "The library isn't open yet; nothing was recorded." }
        guard let to = d.to, let type = d.type, d.problem == nil else { return d.problem ?? "Choose the other item." }
        guard PurchaseCenter.shared.allowPaidAction("edit the case file") else { return "Not recorded." }
        do {
            let id = try await repository.addLink(caseID: caseID, type: type, from: d.from, to: to, rationale: d.rationale, certainty: d.certainty,
                                                  validity: d.validity, source: d.source, label: d.cleanLabel, actor: actor)
            noteLinkCreated(id)
            error = nil
            notice = d.source == nil ? "Link recorded as your own judgement (no source cited). Undo withdraws it."
                                     : "Link recorded with the passage it rests on. Undo withdraws it."
            return nil
        } catch {
            KalsmritikoshLog.ui.error("Case map link not recorded: \(error.localizedDescription, privacy: .public)")
            self.error = String(localized: "Not recorded: \(error.localizedDescription)", bundle: L10n.bundle)
            return error.localizedDescription
        }
    }
}
