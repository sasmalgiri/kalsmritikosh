//
//  CaseDraftsSection.swift
//  Kalsmritikosh
//
//  P5 — the case file's drafts (Overview): a proposed chronology, the cast of characters, gaps and next
//  leads, and an interview plan, drafted from this case's own documents. "Draft from the documents" runs
//  the rules on this Mac; "Draft with AI" (Online, document reading on) also has the person's AI reader
//  read the passages cleared for the case, every proposal checked against the documents first. Each item
//  shows its quote with "Open source"; nothing enters the case until the investigator accepts it, and
//  then only through the case file's own write paths (chronology with the passage as citation, people,
//  tasks, the interview's questions), behind the same paid-action gate as any edit of the case file.
//

import SwiftUI
import os

struct CaseDraftsSection: View {
    @Environment(AppState.self) private var appState
    let model: CaseFileModel
    let s: CaseFileSnapshot
    let closed: Bool
    @State private var drafts: CaseDrafts?
    @State private var running = false
    @State private var summary: String?
    @State private var status: [String: String] = [:]
    /// Items whose acceptance succeeded (their status line is shown in green).
    @State private var added: Set<String> = []
    @State private var interviewee: String = ""
    @State private var interview: CaseInterviewDraft?
    @State private var interviewSummary: String?
    @State private var aiAvailable = false
    @State private var names: [UUID: String] = [:]
    @State private var openSource: CitationOpenTarget?
    @State private var openedPassage: OpenedSource?

    var body: some View {
        CaseSection(title: "Drafts",
                    subtitle: "A proposed chronology, cast, open points and interview questions from this case's documents. Each item quotes its document; nothing is added to the case until you accept it, and nothing here decides guilt or cause.") {
            HStack {
                Button { Task { await draft(useAI: false) } } label: {
                    Label("Draft from the documents", systemImage: "doc.text.below.ecg")
                }
                .disabled(running || appState.investigationContradictionGap == nil)
                .help("The rules read this case's documents on this Mac — never documents outside the case.")
                .accessibilityIdentifier("case.drafts.rules")
                if aiAvailable {
                    Button { Task { await draft(useAI: true) } } label: {
                        Label("Draft with AI", systemImage: "sparkles")
                    }
                    .disabled(running)
                    .help("Your AI reader also reads the passages cleared for this case; every proposal is checked against the documents before it is shown.")
                    .accessibilityIdentifier("case.drafts.ai")
                }
                if running { ProgressView().controlSize(.small) }
                Spacer()
            }
            if !aiAvailable {
                Text("AI drafting is available in Online mode with document reading on.")
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("case.drafts.aiNote")
            }
            if let summary { Text(summary).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            if let d = drafts {
                chronology(d)
                castList(d)
                leads(d)
                interviewPlan(d)
            }
        }
        .task(id: model.caseID) { aiAvailable = await appState.investigationContradictionGap?.draftReaderAvailable() ?? false }
        .sheet(item: $openSource) { target in CitationSourceSheet(target: target) { openSource = nil } }
        .sheet(item: $openedPassage) { opened in
            VStack(spacing: 0) {
                EvidenceViewer(citation: opened.citation)
                HStack { Spacer(); Button("Close") { openedPassage = nil }.keyboardShortcut(.cancelAction) }.padding(10)
            }
        }
    }

    // MARK: - Chronology

    @ViewBuilder private func chronology(_ d: CaseDrafts) -> some View {
        header(String(localized: "Proposed chronology", bundle: L10n.bundle), count: d.timeline.count)
        if d.timeline.isEmpty { empty(String(localized: "No dated step was found for a defendant in these documents.", bundle: L10n.bundle)) }
        ForEach(d.timeline) { item in
            card(id: item.id, provenance: item.provenance) {
                Text("\(item.dateText) — \(item.what)").font(.callout.weight(.medium)).textSelection(.enabled)
                if item.dateFromDocumentDate {
                    Text("Day read from the document's printed date — check it.").font(.caption2).foregroundStyle(.orange)
                }
                quote(item.quote, object: item.objectID)
            } actions: {
                Button("Add to chronology") { addToChronology(item) }
                    .accessibilityIdentifier("case.drafts.timeline.accept")
            }
        }
    }

    // MARK: - Cast

    @ViewBuilder private func castList(_ d: CaseDrafts) -> some View {
        header(String(localized: "Cast of characters", bundle: L10n.bundle), count: d.cast.count)
        if d.cast.isEmpty { empty(String(localized: "No person or organisation is named in full in these documents.", bundle: L10n.bundle)) }
        ForEach(CaseDraftCastMember.Group.allCases, id: \.self) { group in
            let members = d.cast.filter { $0.group == group }
            if !members.isEmpty {
                Text(group.title).font(.caption.bold()).foregroundStyle(.secondary).padding(.top, 4)
                ForEach(members) { m in
                    card(id: "cast:" + m.id, provenance: m.roleProvenance ?? .rules) {
                        HStack(spacing: 6) {
                            Text(m.name).font(.callout.weight(.medium))
                            Text(m.roleLabel).font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background((m.isOfficial ? Color.gray : Color.accentColor).opacity(0.15), in: .capsule)
                        }
                        Text(appearance(m)).font(.caption).foregroundStyle(.secondary)
                        if let q = m.roleQuote ?? m.firstQuote, let o = m.roleObjectID ?? m.firstObjectID { quote(q, object: o) }
                    } actions: {
                        if s.people.contains(where: { $0.name.caseInsensitiveCompare(m.name) == .orderedSame }) {
                            Text("In the case").font(.caption).foregroundStyle(.secondary)
                        } else {
                            Button("Add to people") { addPerson(m) }
                                .accessibilityIdentifier("case.drafts.cast.accept")
                        }
                    }
                }
            }
        }
    }

    private func appearance(_ m: CaseDraftCastMember) -> String {
        let count = m.documentCount
        guard let f = m.firstAppearance else {
            return String(localized: "Documents naming them: \(count)", bundle: L10n.bundle)
        }
        let first = CaseFileDocuments.d(f)
        if let l = m.lastAppearance, l != f {
            let last = CaseFileDocuments.d(l)
            return String(localized: "Documents naming them: \(count) · first \(first), last \(last)", bundle: L10n.bundle, comment: "Cast of characters; arguments: number of documents, first and last date the person appears")
        }
        return String(localized: "Documents naming them: \(count) · first \(first)", bundle: L10n.bundle, comment: "Cast of characters; arguments: number of documents, first date the person appears")
    }

    // MARK: - Leads

    @ViewBuilder private func leads(_ d: CaseDrafts) -> some View {
        header(String(localized: "Gaps and next leads", bundle: L10n.bundle), count: d.leads.count)
        if d.leads.isEmpty { empty(String(localized: "No open point was found by the checks run. That does not mean the record is complete.", bundle: L10n.bundle)) }
        ForEach(d.leads) { lead in
            card(id: lead.id, provenance: lead.provenance) {
                Text(lead.notEstablished).font(.callout.weight(.medium)).textSelection(.enabled)
                Text("Records that would settle it: \(lead.records)").font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                quote(lead.quote, object: lead.objectID)
                if let other = lead.otherQuote, let o = lead.otherObjectID { quote(other, object: o) }
            } actions: {
                Button("Add as task") { addTask(lead) }
                    .accessibilityIdentifier("case.drafts.lead.accept")
            }
        }
    }

    // MARK: - Interview plan

    @ViewBuilder private func interviewPlan(_ d: CaseDrafts) -> some View {
        header(String(localized: "Interview plan", bundle: L10n.bundle), count: interview?.questions.count)
        let people = d.cast.filter { $0.kind == .person && !$0.isOfficial }.map(\.name)
        HStack {
            Picker("Person", selection: $interviewee) {
                Text("Choose").tag("")
                ForEach(people, id: \.self) { Text($0).tag($0) }
            }
            .frame(maxWidth: 320)
            .accessibilityIdentifier("case.drafts.interview.person")
            Button("Draft questions") { Task { await draftInterview(useAI: false) } }
                .disabled(interviewee.isEmpty || running)
                .accessibilityIdentifier("case.drafts.interview.rules")
            if aiAvailable {
                Button("Draft questions with AI") { Task { await draftInterview(useAI: true) } }
                    .disabled(interviewee.isEmpty || running)
                    .accessibilityIdentifier("case.drafts.interview.ai")
            }
        }
        if let interviewSummary { Text(interviewSummary).font(.caption).foregroundStyle(.secondary) }
        if let iv = interview {
            if iv.questions.isEmpty { empty(String(localized: "No question could be tied to a passage naming \(iv.person).", bundle: L10n.bundle, comment: "Interview plan; the argument is the person's name")) }
            ForEach(iv.questions) { q in
                card(id: q.id, provenance: q.provenance) {
                    Text(q.question).font(.callout.weight(.medium)).textSelection(.enabled)
                    quote(q.quote, object: q.objectID)
                    if let other = q.otherQuote, let o = q.otherObjectID { quote(other, object: o) }
                } actions: {
                    Button("Add to interview") { addQuestion(q) }
                        .accessibilityIdentifier("case.drafts.interview.accept")
                }
            }
        }
    }

    // MARK: - Shared rows

    private func header(_ title: String, count: Int?) -> some View {
        Text(count.map { "\(title) (\($0))" } ?? title).font(.headline).padding(.top, 10)
    }

    private func empty(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func card<Body: View, Actions: View>(id: String, provenance: CaseDraftProvenance,
                                                 @ViewBuilder content: () -> Body, @ViewBuilder actions: () -> Actions) -> some View {
        if status[id] != "Rejected" {
            VStack(alignment: .leading, spacing: 4) {
                content()
                HStack(spacing: 10) {
                    Text(provenance.label).font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    if let st = status[id] {
                        Text(st).font(.caption).foregroundStyle(added.contains(id) ? Color.green : Color.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("case.drafts.status")
                    } else {
                        actions().disabled(closed || model.busy)
                        Button("Reject") { reject(id) }
                            .disabled(closed)
                            .accessibilityIdentifier("case.drafts.reject")
                    }
                }
            }
            .padding(10)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityIdentifier("case.drafts.item")
        }
    }

    private func quote(_ text: String, object: UUID) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\u{201C}\(text)\u{201D}").font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            Button { open(object, quote: text) } label: {
                Label(openSourceTitle(names[object]), systemImage: "doc.text.magnifyingglass").font(.caption)
            }
            .buttonStyle(.platformLink)
            .accessibilityIdentifier("case.drafts.open")
        }
    }

    private func openSourceTitle(_ name: String?) -> String {
        guard let name else { return String(localized: "Open source", bundle: L10n.bundle) }
        return String(localized: "Open source — \(name)", bundle: L10n.bundle, comment: "Link that opens a quoted passage; the argument is the document's name")
    }

    // MARK: - Drafting

    private func draft(useAI: Bool) async {
        guard let desk = appState.investigationContradictionGap else { return }
        running = true
        defer { running = false }
        do {
            let d = try await desk.buildDrafts(caseID: model.caseID, useAI: useAI)
            drafts = d
            status = [:]
            added = []
            summary = Self.draftSummary(d, useAI: useAI)
            // The case log keeps the English record, whatever the interface language.
            let record = Self.englishDraftSummary(d, useAI: useAI)
            let ids = Set(d.timeline.map(\.objectID) + d.leads.flatMap { [$0.objectID] + [$0.otherObjectID].compactMap { $0 } }
                          + d.cast.compactMap { $0.roleObjectID ?? $0.firstObjectID })
            if !ids.isEmpty, let repo = appState.objects { names = try await repo.sourceFilenames(for: ids) }
            try? await appState.caseFiles?.file.logAction(caseID: model.caseID, action: "drafts made", detail: record, actor: model.actor)
        } catch {
            KalsmritikoshLog.ui.error("Case drafts failed: \(String(describing: error), privacy: .public)")
            summary = String(localized: "The drafts could not be made: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    private func draftInterview(useAI: Bool) async {
        guard let desk = appState.investigationContradictionGap, !interviewee.isEmpty else { return }
        running = true
        defer { running = false }
        do {
            let iv = try await desk.draftInterview(caseID: model.caseID, person: interviewee, useAI: useAI)
            interview = iv
            interviewSummary = Self.interviewSummary(iv, useAI: useAI)
            let ids = Set(iv.questions.flatMap { [$0.objectID] + [$0.otherObjectID].compactMap { $0 } }).subtracting(names.keys)
            if !ids.isEmpty, let repo = appState.objects { names.merge(try await repo.sourceFilenames(for: ids)) { a, _ in a } }
        } catch {
            KalsmritikoshLog.ui.error("Interview plan failed: \(String(describing: error), privacy: .public)")
            interviewSummary = String(localized: "The questions could not be drafted: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    /// The line under the draft buttons: each part a complete sentence of its own.
    nonisolated private static func englishDraftSummary(_ d: CaseDrafts, useAI: Bool) -> String {
        L10n.withLanguage(.en) { Self.draftSummary(d, useAI: useAI) }
    }

    nonisolated private static func draftSummary(_ d: CaseDrafts, useAI: Bool) -> String {
        var parts: [String] = []
        let documents = d.documents
        parts.append(String(localized: "Read \(documents) documents.", bundle: L10n.bundle, comment: "Case drafts summary; the argument is the number of documents read"))
        let chronology = d.timeline.count, cast = d.cast.count, open = d.leads.count
        parts.append(String(localized: "Chronology items: \(chronology); in the cast: \(cast); open points: \(open).", bundle: L10n.bundle, comment: "Case drafts summary; arguments are counts"))
        if useAI {
            let requests = d.calls + d.roleBatches
            if requests > 0 {
                let verified = d.verified, agreed = d.agreedWithRules, dropped = d.dropped.count, roles = d.roleReadings
                parts.append(String(localized: "AI reading — proposals that checked out and are shown: \(verified); matched the rules: \(agreed); did not check out and are not shown: \(dropped); roles confirmed: \(roles).", bundle: L10n.bundle, comment: "Case drafts summary; arguments are counts"))
                let passages = d.passagesSent
                parts.append(String(localized: "Passages sent: \(passages); requests: \(requests).", bundle: L10n.bundle, comment: "Case drafts summary; arguments are counts"))
            } else if let reason = d.notSentReason {
                parts.append(String(localized: "The AI reading did not run: \(reason).", bundle: L10n.bundle, comment: "Case drafts summary; the argument is the reason"))
            } else {
                parts.append(String(localized: "The AI reading did not run.", bundle: L10n.bundle))
            }
            let kept = d.deniedForCloud
            if kept > 0 {
                parts.append(String(localized: "\(kept) documents stayed on this Mac.", bundle: L10n.bundle, comment: "Case drafts summary; the argument is a number of documents"))
            }
            if !d.failures.isEmpty {
                let failed = d.failures.count
                let reasons = Array(NSOrderedSet(array: d.failures).compactMap { $0 as? String }.prefix(3)).joined(separator: "; ")
                parts.append(String(localized: "\(failed) requests failed — \(reasons).", bundle: L10n.bundle, comment: "Case drafts summary; arguments: number of failed requests, up to three reasons"))
            }
        }
        return parts.joined(separator: " ")
    }

    /// The line under the interview-plan buttons: each part a complete sentence of its own.
    private static func interviewSummary(_ iv: CaseInterviewDraft, useAI: Bool) -> String {
        var parts: [String] = []
        let questions = iv.questions.count, person = iv.person
        parts.append(String(localized: "\(questions) questions for \(person), each resting on a quoted passage.", bundle: L10n.bundle, comment: "Interview plan summary; arguments: number of questions, the person's name"))
        if useAI {
            if iv.calls > 0 {
                let verified = iv.verified, dropped = iv.dropped.count, passages = iv.passagesSent
                parts.append(String(localized: "AI reading — checked out: \(verified); did not (leading, accusatory or not in the passage) and are not shown: \(dropped); passages sent: \(passages).", bundle: L10n.bundle, comment: "Interview plan summary; arguments are counts"))
            } else if let reason = iv.notSentReason {
                parts.append(String(localized: "The AI reading did not run: \(reason).", bundle: L10n.bundle, comment: "Case drafts summary; the argument is the reason"))
            } else {
                parts.append(String(localized: "The AI reading did not run.", bundle: L10n.bundle))
            }
        }
        return parts.joined(separator: " ")
    }

    // MARK: - Accept / reject (the case file's own write paths)

    /// Run an accepted item's write behind the case file's paid-action gate; the result is shown on the item.
    private func accept(_ id: String, done: String, _ body: @escaping (CaseFileService) async throws -> Void) {
        guard let svc = appState.caseFiles else { status[id] = String(localized: "The library isn't open yet; nothing was added.", bundle: L10n.bundle); return }
        guard PurchaseCenter.shared.allowPaidAction("edit the case file") else {
            status[id] = PaidUse.refusal("edit the case file")?.reason ?? String(localized: "A subscription is needed to edit the case file.", bundle: L10n.bundle)
            return
        }
        Task {
            do {
                try await body(svc)
                added.insert(id)
                status[id] = done
            } catch {
                KalsmritikoshLog.ui.error("Accept draft: \(error.localizedDescription, privacy: .public)")
                status[id] = error.localizedDescription
            }
            await model.load(appState)
        }
    }

    private func reject(_ id: String) {
        status[id] = "Rejected"
        let caseID = model.caseID, actor = model.actor
        Task { try? await appState.caseFiles?.file.logAction(caseID: caseID, action: "draft rejected", detail: id, actor: actor) }
    }

    private func addToChronology(_ item: CaseDraftTimelineItem) {
        let caseID = model.caseID, actor = model.actor
        accept(item.id, done: String(localized: "Added to the chronology, citing this passage", bundle: L10n.bundle)) { svc in
            _ = try await PassageChronology.add(caseID: caseID, objectID: item.objectID, sourceVersionID: item.sourceVersionID, quote: item.quote,
                                                text: item.what, eventDate: item.localDate, caseFiles: svc, actor: actor)
        }
    }

    private func addPerson(_ m: CaseDraftCastMember) {
        let caseID = model.caseID, actor = model.actor
        let role: CasePersonRole = m.role == .defendant ? .subject : (m.role == .witness ? .witness : .other)
        var notes = "Role in the documents: \(m.roleLabel)"
        if let q = m.roleQuote { notes += " — \u{201C}\(q)\u{201D}" }
        if let o = m.roleObjectID, let n = names[o] { notes += " (\(n))" }
        let note = notes
        accept("cast:" + m.id, done: String(localized: "Added to the case's people", bundle: L10n.bundle)) { svc in
            let entity = await model.entityToLink(appState, name: m.name, contact: nil)   // N1 — one exact match only
            _ = try await svc.file.addPerson(caseID: caseID, name: m.name, role: role, entityID: entity, contact: nil, notes: note, actor: actor)
        }
    }

    private func addTask(_ lead: CaseDraftLead) {
        let caseID = model.caseID, ws = model.workspaceID, actor = model.actor
        var detail = "Records that would settle it: \(lead.records)\nBasis: \u{201C}\(lead.quote)\u{201D}"
        if let n = names[lead.objectID] { detail += " (\(n))" }
        if let other = lead.otherQuote { detail += "\nOther account: \u{201C}\(other)\u{201D}" }
        let text = detail
        accept(lead.id, done: String(localized: "Added as a case task", bundle: L10n.bundle)) { svc in
            _ = try await svc.addTask(caseID: caseID, workspaceID: ws, title: lead.taskTitle, detail: text, type: .evidenceRequest,
                                      assignee: actor, due: nil, actor: actor)
        }
    }

    /// The question goes into the person's open interview record (planned or scheduled), else a new one;
    /// a person not yet in the case is added first.
    private func addQuestion(_ q: CaseDraftQuestion) {
        let caseID = model.caseID, actor = model.actor
        let line = CaseDraftBuilder.interviewLine(q, source: names[q.objectID])
        let role: CasePersonRole = drafts?.cast.first { $0.name == q.person }?.role == .defendant ? .subject : .witness
        accept(q.id, done: String(localized: "Added to the interview's questions", bundle: L10n.bundle)) { svc in
            let people = try await svc.file.people(caseID: caseID)
            let personID: UUID
            if let p = people.first(where: { $0.name.caseInsensitiveCompare(q.person) == .orderedSame }) {
                personID = p.id
            } else {
                let entity = await model.entityToLink(appState, name: q.person, contact: nil)
                personID = try await svc.file.addPerson(caseID: caseID, name: q.person, role: role, entityID: entity, contact: nil, notes: nil, actor: actor)
            }
            if var iv = try await svc.file.interviews(caseID: caseID).first(where: { $0.personID == personID && [.planned, .scheduled].contains($0.status) }) {
                let existing = iv.questions ?? ""
                guard !existing.contains(q.question) else { return }
                iv.questions = existing.isEmpty ? line : existing + "\n" + line
                try await svc.file.updateInterview(iv, actor: actor)
            } else {
                _ = try await svc.file.addInterview(caseID: caseID, personID: personID, questions: line, actor: actor)
            }
        }
    }

    private func open(_ objectID: UUID, quote: String) {
        // SRC-01/SRC-08 — the cited version, or the passage labelled with why it cannot open.
        Task { @MainActor in
            switch await CitedSourceOpening.resolve(appState, objectID: objectID, quote: quote) {
            case .viewer(let target): openSource = target
            case .passage(let opened): openedPassage = opened
            }
        }
    }
}
