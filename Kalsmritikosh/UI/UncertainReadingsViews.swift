//
//  UncertainReadingsViews.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 E09 — on the case's People tab: the short list of uncertain names, dates, amounts and negations a
//  case entry relies on, and of people whose names are alike. Each opens the recording at its time; each review is recorded in
//  the case log (original, correction, reviewer, affected entries). A correction changes only the affected chronology and note
//  entries, when the person records the correction (the corrected entry is added and the earlier one retracted, which keeps it
//  in the case's history). Nothing is decided for the person.
//

import SwiftUI
import os

struct CaseUncertainReadingsSection: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let s: CaseFileSnapshot
    @State private var items: [ReadingToCheck] = []
    @State private var correcting: String?
    @State private var correction = ""
    @State private var openSource: CitationOpenTarget?
    @State private var notice: String?

    private var decisions: [String: ReadingDecision] { UncertainReadings.decisions(s.actions) }
    private var entries: [(UUID, String)] {
        s.journal.map { ($0.id, $0.text) } + s.allegations.map { ($0.id, $0.text) }
    }

    var body: some View {
        let open = UncertainReadings.open(items, decisions: decisions)
        CaseSection(title: "\(CaseContextText.text("uncertain.title", "Names, dates and amounts to check"))",
                    subtitle: "\(CaseContextText.text("uncertain.subtitle", "Read with low confidence from a recording, or names spelled alike, that an entry of this case relies on. A similar spelling or a shared surname never makes two people one."))") {
            if open.isEmpty {
                Text(CaseContextText.text("uncertain.none", "Nothing uncertain that an entry relies on. Transcribe a recording in Case tools to check it here."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(open) { item in row(item) }
            if let notice { Text(notice).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .accessibilityIdentifier("case.people.uncertain")
        .task(id: s.custody.count + s.journal.count + s.people.count) { await load() }
        .sheet(item: $openSource) { target in CitationSourceSheet(target: target) { openSource = nil } }
    }

    private func load() async {
        var found = UncertainReadings.similarNames(s.people.map { ($0.id, $0.name) })
        if let db = appState.database {
            do {
                let segs = try await TranscriptRepository(database: db).segments(forSourceVersions: Set(s.custody.map(\.sourceVersionID)))
                for (file, group) in Dictionary(grouping: segs, by: \.sourceFileID) {
                    let name = group.first.flatMap { URL(string: $0.sourceURL)?.lastPathComponent } ?? file.uuidString.prefix(8).description
                    found += UncertainReadings.fromTranscript(group.sorted { $0.ordinal < $1.ordinal }, sourceName: name, entries: entries)
                }
            } catch {
                KalsmritikoshLog.ui.error("Uncertain readings: transcripts unreadable: \(error.localizedDescription, privacy: .public)")
            }
        }
        items = found
    }

    @ViewBuilder private func row(_ item: ReadingToCheck) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.text).font(.callout.weight(.semibold)).lineLimit(2)
                Spacer()
                if let start = item.start {
                    Button(String(format: CaseContextText.text("uncertain.open", "Open at %@"), Self.clock(start))) { open(item) }
                        .buttonStyle(.borderless).font(.caption)
                }
            }
            Text((item.sourceName.isEmpty ? "" : item.sourceName + " — ") + item.reason).font(.caption).foregroundStyle(.secondary)
            Text(String(format: CaseContextText.text("uncertain.affects", "Entries relying on it: %@"), String(item.affects.count))).font(.caption2).foregroundStyle(.secondary)
            if decisions[item.id]?.kind == .leftUnresolved {
                Text(CaseContextText.text("uncertain.unresolved", "Left unresolved — still to check")).font(.caption2).foregroundStyle(.orange)
            }
            if correcting == item.id {
                HStack {
                    TextField(CaseContextText.text("uncertain.correction", "What it should read"), text: $correction)
                    Button(CaseContextText.text("uncertain.record", "Record correction")) { record(item, .corrected) }
                        .disabled(correction.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            HStack(spacing: 10) {
                if item.kind == .identity {
                    Button(CaseContextText.text("uncertain.same", "Same person")) { record(item, .samePerson) }
                    Button(CaseContextText.text("uncertain.separate", "Separate people")) { record(item, .separatePeople) }
                } else {
                    Button(CaseContextText.text("uncertain.correct", "Correct…")) { correcting = item.id; correction = item.text }
                    Button(CaseContextText.text("uncertain.keep", "Keep as read")) { record(item, .keptAsRead) }
                }
                Button(CaseContextText.text("uncertain.leave", "Leave unresolved")) { record(item, .leftUnresolved) }
            }
            .buttonStyle(.borderless).font(.caption)
            .disabled(model.busy)
        }
        .padding(6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("case.people.uncertain.row")
    }

    static func clock(_ seconds: Double) -> String {
        let t = Int(seconds)
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    /// Open the recording at the item's time (the same viewer citations open in).
    private func open(_ item: ReadingToCheck) {
        guard let file = item.sourceFileID, let url = item.sourceURL.flatMap(URL.init(string:)), let objects = appState.objects else { return }
        Task {
            do {
                guard let object = try await objects.objectIDs(inFileIDs: [file]).first else { return }
                openSource = CitationOpenTarget(url: url, objectID: object, quote: item.kind == .negation ? item.text : nil, focus: nil,
                                                place: UncertainReadings.openPlace(item))
            } catch {
                KalsmritikoshLog.ui.error("Uncertain readings: recording not found: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Record the review in the case log; a correction then offers to update the entries that rely on the original.
    private func record(_ item: ReadingToCheck, _ kind: ReadingDecision.Kind) {
        let fixed = kind == .corrected ? correction.trimmingCharacters(in: .whitespaces) : nil
        let d = ReadingDecision(itemID: item.id, kind: kind, original: item.text, correction: fixed, reviewer: model.actor, at: Date(),
                                affects: item.affects)
        let caseID = model.caseID, actor = model.actor, detail = UncertainReadings.detail(d)
        let journal = s.journal
        let changes = UncertainReadings.apply(d, to: journal.map { ($0.id, $0.text) })
        model.run(appState) { svc in
            try await svc.file.logAction(caseID: caseID, action: UncertainReadings.actionName, detail: detail, actor: actor)
            // Only the chronology and note entries that hold the original reading are updated; the earlier wording stays in
            // the case's history (retracted, not erased).
            for (id, text) in changes {
                guard let e = journal.first(where: { $0.id == id }) else { continue }
                _ = try await svc.file.addJournal(caseID: caseID, kind: e.kind, text: text, eventDate: e.eventDate, evidenceRef: e.evidenceRef,
                                                  quote: e.quote, actor: actor)
                try await svc.file.retractJournal(caseID: caseID, id: id, actor: actor)
            }
        }
        correcting = nil
        notice = changes.isEmpty ? nil
            : String(format: CaseContextText.text("uncertain.updated", "Entries updated with the correction: %@. The earlier wording stays in the case's history."), String(changes.count))
    }
}
