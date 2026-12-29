//
//  ProfessionalJobViews.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §8 — the professions' pilot journeys on the iPhone and iPad, in the §8 order,
//  inside a case: each job opens its own screen with its records (register, worksheet, log), a form of the job's stable
//  fields with field-level problems before saving, the draft kept while the person is interrupted, passages linked from
//  the case's search, revisions kept, a reviewer's decision, a lookup kept as an answer or a no-result record, an output
//  issued and read back, and closing with the profession's closure record. On iPad the record and its passages are side
//  by side; on iPhone one above the other. The procedure line says pilot or general workflow honestly.
//

#if os(iOS) && !KALS_APP_TESTS   // the Viewer's screens; not built into the app's test bundle
import SwiftUI

/// The profession's pilot jobs, in the §8 order (the investigator's own screens stay where they are).
struct ProfessionalJobsSection: View {
    let workspace: CaseWorkspace
    let standalone: StandaloneCase

    private var jobs: [CaseJobDefinition] {
        CaseJobCatalog.pilot(forPersona: standalone.setup.personaID).filter { !$0.fields.isEmpty }
    }

    /// The profession's further jobs (Appendix A expansion), in professional order.
    private var further: [CaseJobDefinition] {
        CaseJobCatalog.jobs(forPersona: standalone.setup.personaID).filter { $0.pilotOrder == 0 }
    }

    var body: some View {
        if !jobs.isEmpty {
            Section {
                ForEach(jobs) { d in row(d) }
            } header: {
                Text(ViewerText.text("jobs.header", "Professional work"))
            } footer: {
                Text(ProfessionalJobWords.coverage(coverage))
            }
        }
        if !further.isEmpty {
            Section {
                ForEach(further) { d in row(d) }
            } header: {
                Text(ViewerText.text("jobs.expansion.header", "Further professional work"))
            } footer: {
                if jobs.isEmpty { Text(ProfessionalJobWords.coverage(coverage)) }
            }
        }
    }

    private func row(_ d: CaseJobDefinition) -> some View {
        NavigationLink { ProfessionalJobView(workspace: workspace, standalone: standalone, definition: d) } label: {
            Label(ProfessionalJobWords.title(d.id), systemImage: icon(d.kind))
        }
        .accessibilityIdentifier("job." + d.id)
    }

    private var coverage: CaseProcedureCoverage {
        CaseProcedureScopeRule.coverage(country: standalone.setup.country, assignmentID: standalone.setup.assignmentID,
                                        jurisdictions: standalone.setup.jurisdictions)
    }

    private func icon(_ k: CaseJobKind) -> String {
        switch k {
        case .intake: return "folder.badge.plus"
        case .register: return "list.bullet.rectangle"
        case .lookup: return "magnifyingglass"
        case .report: return "doc.richtext"
        case .closure: return "lock.doc"
        }
    }
}

enum JobStatusWords {
    static func status(_ s: CaseJobRecordStatus) -> String {
        switch s {
        case .draft: return ViewerText.text("jobstatus.draft", "Waiting for review")
        case .needsReview: return ViewerText.text("jobstatus.needsReview", "Source changed — look at it again")
        case .accepted: return ViewerText.text("jobstatus.accepted", "Accepted by a reviewer")
        case .returned: return ViewerText.text("jobstatus.returned", "Returned by a reviewer")
        }
    }
}

/// One job: its records, a new record, the work product's state, and the job's own step (search, issue, close).
struct ProfessionalJobView: View {
    let workspace: CaseWorkspace
    let standalone: StandaloneCase
    let definition: CaseJobDefinition
    @State private var records: [CaseJobRecord] = []
    @State private var product: CaseWorkProductRecord?
    @State private var editing = false
    @State private var problem: String?

    var body: some View {
        List {
            if let problem { Section { Text(problem).foregroundStyle(.red) } }
            Section(ViewerText.text("jobs.product", "Work product")) {
                Text(verbatim: definition.workProductID).font(.caption.monospaced())
                Text(product.map { CaseStatusWords.product($0.state) + " · " + $0.actor } ?? ViewerText.text("product.none", "Not started")).font(.callout)
                Menu(ViewerText.text("product.set", "Set the state")) {
                    ForEach(CaseWorkProductState.allCases, id: \.self) { s in Button(CaseStatusWords.product(s)) { Task { await setState(s) } } }
                }
            }
            if definition.kind == .lookup {
                JobLookupSection(workspace: workspace, caseID: standalone.id, definition: definition) { await load() }
            }
            Section(ViewerText.format("jobs.records", "Records (%1$@)", String(records.count))) {
                ForEach(records) { r in
                    NavigationLink { JobRecordView(workspace: workspace, standalone: standalone, recordID: r.id) } label: { JobRecordRow(record: r) }
                }
                if definition.kind != .lookup {
                    Button(ViewerText.text("jobs.new", "New record…")) { editing = true }.accessibilityIdentifier("jobs.new")
                }
            }
            if definition.kind == .report {
                Section {
                    NavigationLink(ViewerText.text("jobs.issue", "Review and issue…")) {
                        JobIssueView(workspace: workspace, standalone: standalone, definition: definition)
                    }
                }
            }
            if definition.kind == .closure {
                Section {
                    NavigationLink(ViewerText.text("jobs.close", "Close with this record…")) {
                        JobCloseView(workspace: workspace, standalone: standalone, definition: definition)
                    }
                    NavigationLink(ViewerText.text("work.closure", "Close or reopen")) { CaseClosureView(workspace: workspace, caseID: standalone.id) }
                }
            }
        }
        .navigationTitle(ProfessionalJobWords.title(definition.id))
        .sheet(isPresented: $editing, onDismiss: { Task { await load() } }) {
            JobRecordEditor(workspace: workspace, standalone: standalone, definition: definition, revising: nil)
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        let s = workspace.store, a = workspace.actor
        records = await s.jobRecords(definition.id, in: standalone.id, as: a).value ?? []
        product = await s.workProducts(in: standalone.id, as: a).value?.first { $0.jobID == definition.workProductID }
    }

    private func setState(_ st: CaseWorkProductState) async {
        let r = await workspace.store.setWorkProduct(definition.workProductID, st, note: "", in: standalone.id, as: workspace.actor)
        problem = r.unavailable.map { CaseWords.reason($0.reason) }
        await load()
    }
}

struct JobRecordRow: View {
    let record: CaseJobRecord
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(record.title.isEmpty ? record.id.uuidString.prefix(8).lowercased() : record.title).lineLimit(2)
            Text(verbatim: "r\(record.revision) · \(record.author) · \(JobStatusWords.status(record.status))").font(.caption).foregroundStyle(.secondary)
            if record.restricted { Label(ViewerText.text("jobs.restricted", "Restricted"), systemImage: "lock").font(.caption2) }
        }
    }
}

/// A search kept as the job's record: limits before a negative answer; the answer or the no-result record saved.
struct JobLookupSection: View {
    let workspace: CaseWorkspace
    let caseID: UUID
    let definition: CaseJobDefinition
    let onSaved: () async -> Void
    @State private var question = ""
    @State private var words = ""
    @State private var unanswered = ""
    @State private var result: CaseSearchResult?
    @State private var message: String?

    var body: some View {
        Section(ViewerText.text("jobs.lookup", "Search and keep the answer")) {
            TextField(ProfessionalJobWords.field("question"), text: $question, axis: .vertical)
            TextField(ProfessionalJobWords.field("words"), text: $words).onSubmit { Task { await run() } }
            Button(ViewerText.text("picker.find", "Find")) { Task { await run() } }.disabled(words.isEmpty)
            if let r = result {
                if r.hits.isEmpty {
                    ForEach(r.coverage.limits) { e in Text(verbatim: "\(e.title) — \(CasePlaceWords.coverage(e.status))").font(.caption) }
                }
                Text(ProfessionalJobWords.choice(answerID(r))).font(.callout.bold())
                ForEach(r.hits.prefix(10)) { h in
                    NavigationLink { CasePassageView(workspace: workspace, hit: h) } label: { Text(h.text).font(.caption).lineLimit(2) }
                }
                TextField(ProfessionalJobWords.field("unanswered"), text: $unanswered, axis: .vertical)
                Button(ViewerText.text("jobs.lookup.keep", "Keep as this job's record")) { Task { await keep(r) } }.disabled(question.isEmpty)
            }
            if let message { Text(message).font(.caption) }
        }
    }

    private func answerID(_ r: CaseSearchResult) -> String {
        switch r.answer {
        case .found: return "found"
        case .noneWithinLimits: return "noneWithinLimits"
        case .confirmedNone: return "confirmedNone"
        }
    }

    private func run() async {
        switch await workspace.store.findPassages(words, in: caseID, as: workspace.actor) {
        case .available(let r): result = r; message = nil
        case .unavailable(let u): result = nil; message = CaseWords.reason(u.reason)
        }
    }

    private func keep(_ r: CaseSearchResult) async {
        let saved = await workspace.store.recordJobSearch(definition.id, question: question, result: r, unanswered: unanswered, in: caseID, as: workspace.actor)
        if let u = saved.unavailable { message = ProfessionalJobWords.refusal(u.intended) ?? CaseWords.reason(u.reason) }
        else { message = ViewerText.text("search.recorded", "Recorded in the case log with what it covered."); result = nil; await onSaved() }
    }
}

/// One record: its fields, passages, revisions, review flags and a reviewer's decision. iPad: passages beside the record.
struct JobRecordView: View {
    let workspace: CaseWorkspace
    let standalone: StandaloneCase
    let recordID: UUID
    @Environment(\.horizontalSizeClass) private var size
    @State private var record: CaseJobRecord?
    @State private var revisions = 1
    @State private var shown: Int?
    @State private var flags: [CaseReviewFlag] = []
    @State private var notes: [String] = []
    @State private var note = ""
    @State private var editing = false
    @State private var problem: String?

    var body: some View {
        Group {
            if size == .regular {
                HStack(alignment: .top, spacing: 0) {
                    List { details }.frame(maxWidth: .infinity)
                    Divider()
                    List { passages }.frame(maxWidth: .infinity)
                }
            } else {
                List { details; passages }
            }
        }
        .navigationTitle(record.map { ProfessionalJobWords.title($0.jobID) } ?? "")
        .sheet(isPresented: $editing, onDismiss: { Task { await load() } }) {
            if let r = record, let d = r.definition {
                JobRecordEditor(workspace: workspace, standalone: standalone, definition: d, revising: r)
            }
        }
        .task { await load() }
    }

    @ViewBuilder private var details: some View {
        if let problem { Section { Text(problem).foregroundStyle(.red) } }
        if let r = record, let d = r.definition {
            Section {
                ForEach(d.fields.filter { r.fields[$0.id] != nil }, id: \.id) { f in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ViewerTerms.field(f.id, country: standalone.setup.country)).font(.caption).foregroundStyle(.secondary)
                        Text(value(f, r.fields[f.id] ?? "")).textSelection(.enabled)
                    }
                }
            } header: {
                Text(JobStatusWords.status(r.status))
            } footer: {
                Text(verbatim: "r\(r.revision) · \(r.author) (\(r.role)) · \(CaseConventions.date(r.at, time: .shortened, locale: workspace.conventions(standalone.id))) \(r.timeZone)")
            }
            if revisions > 1 {
                Section(ViewerText.text("jobs.revisions", "Earlier revisions")) {
                    Picker(ViewerText.text("jobs.revision", "Revision"), selection: $shown) {
                        Text(ViewerText.text("jobs.revision.newest", "Newest")).tag(Int?.none)
                        ForEach(1..<revisions, id: \.self) { Text(verbatim: "r\($0)").tag(Int?.some($0)) }
                    }
                    .onChange(of: shown) { _, _ in Task { await load() } }
                }
            }
            if !notes.isEmpty {
                Section(ViewerText.text("jobs.notes", "Worked out on this device")) { ForEach(notes, id: \.self) { Text($0).font(.callout) } }
            }
            ForEach(flags) { f in FlagCompare(workspace: workspace, flag: f) { await load() } }
            if shown == nil {
                Section(ViewerText.text("finding.decision", "Review")) {
                    ForEach(Array(r.decisions.enumerated()), id: \.offset) { _, x in
                        Text(verbatim: "r\(x.revision) · \(x.decision) · \(x.actor)\(x.solo ? " (solo)" : "") — \(x.note)").font(.caption)
                    }
                    TextField(ViewerText.text("product.note", "Note"), text: $note)
                    Button(ViewerText.text("jobs.accept", "Accept this revision")) { Task { await decide(true) } }
                    Button(ViewerText.text("jobs.return", "Return with the note")) { Task { await decide(false) } }.disabled(note.isEmpty)
                    Button(ViewerText.text("jobs.revise", "Revise…")) { editing = true }
                }
            }
        }
    }

    @ViewBuilder private var passages: some View {
        Section(ViewerText.text("picker.header", "Passages")) {
            ForEach(record?.citations ?? []) { c in Text(CaseStanceWords.citation(c)).font(.caption) }
            if record?.citations.isEmpty ?? true { Text(ViewerText.text("jobs.noPassages", "No passage linked.")).font(.caption) }
        }
    }

    private func value(_ f: CaseJobField, _ raw: String) -> String {
        switch f.type {
        case .choice, .yesNo: return ViewerTerms.choice(raw, country: standalone.setup.country)
        case .money: return CaseJobRules.money(raw).map { $0.currency + " " + FAMoney.format($0.value, currency: $0.currency, locale: workspace.conventions(standalone.id)) } ?? raw
        default: return raw
        }
    }

    private func load() async {
        let s = workspace.store, a = workspace.actor
        switch await s.jobRecord(recordID, revision: shown, as: a) {
        case .available(let r): record = r; problem = nil
        case .unavailable(let u): problem = CaseWords.reason(u.reason)
        }
        revisions = await s.jobRecordRevisionCount(recordID, as: a).value ?? 1
        flags = (await s.reviewFlags(in: standalone.id, as: a).value ?? []).filter { $0.ownerID == recordID }
        notes = await s.jobRecordNotes(recordID, as: a).value ?? []
    }

    private func decide(_ accept: Bool) async {
        let r = await workspace.store.decideJobRecord(recordID, accept: accept, note: note, as: workspace.actor)
        problem = r.unavailable.map { CaseWords.reason($0.reason) }
        if r.value != nil { note = "" }
        await load()
    }
}

/// The job's form: one control per stable field, the problems before saving, passages from the case's search; the
/// entry is kept as a draft while the person is interrupted (and offered again when they come back).
struct JobRecordEditor: View {
    let workspace: CaseWorkspace
    let standalone: StandaloneCase
    let definition: CaseJobDefinition
    let revising: CaseJobRecord?
    @Environment(\.dismiss) private var dismiss
    @State private var values: [String: String] = [:]
    @State private var restricted = false
    @State private var chosen: [CaseCitationInput] = []
    @State private var labels: [UUID: String] = [:]
    @State private var members: [CaseMember] = []
    @State private var evidence: [EvidenceRecord] = []
    @State private var others: [CaseJobRecord] = []
    @State private var problems: [CaseJobProblem] = []
    @State private var message: String?
    @State private var loaded = false

    /// Kept restricted whatever is chosen (SyncCore CaseExpansionRules.alwaysRestricted).
    private var forced: Bool { CaseExpansionRules.alwaysRestricted(definition.id, values) }

    var body: some View {
        NavigationStack {
            Form {
                ForEach(definition.fields, id: \.id) { f in
                    Section {
                        JobFieldControl(field: f, definition: definition, country: standalone.setup.country, values: $values,
                                        members: members, evidence: evidence, records: others)
                        ForEach(problems.filter { $0.field == f.id }, id: \.self) { p in
                            Text(ProfessionalJobWords.rule(p.rule)).font(.caption).foregroundStyle(.orange)
                        }
                    } header: {
                        Text(ViewerTerms.field(f.id, country: standalone.setup.country) + (f.required ? " *" : ""))
                    }
                }
                if definition.citations != .none {
                    CasePassagePicker(workspace: workspace, caseID: standalone.id, chosen: $chosen, labels: $labels,
                                      stances: [.supports, .contradicts, .context, .accountA, .accountB])
                }
                Section {
                    Toggle(ViewerText.text("jobs.restrict", "Restricted (never in an output; only people who work on or review the case see it)"),
                           isOn: Binding(get: { restricted || forced }, set: { restricted = $0 }))
                        .disabled(forced)
                } footer: {
                    if forced {
                        Text(ViewerText.text("jobs.restrict.forced", "Health papers and sensitive family papers are always kept restricted."))
                    }
                }
                if let message { Section { Text(message).foregroundStyle(.orange) } }
            }
            .navigationTitle(ProfessionalJobWords.title(definition.id))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(ViewerText.text("common.close", "Close")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(ViewerText.text("jobs.save", "Save")) { Task { await save() } } }
            }
            .task { await load() }
            .onChange(of: values) { _, v in
                guard loaded else { return }
                Task { _ = await workspace.store.saveJobDraft(definition.id, record: revising?.id, fields: v, in: standalone.id, as: workspace.actor) }
            }
        }
    }

    private func load() async {
        let s = workspace.store, a = workspace.actor, c = standalone.id
        members = await s.members(of: c, as: a).value ?? []
        evidence = await s.evidenceList(in: c, as: a).value ?? []
        others = (await s.jobRecords(in: c, as: a).value ?? []).filter { $0.id != revising?.id }
        if let r = revising { values = r.fields; restricted = r.restricted }
        if let draft = await s.jobDraft(definition.id, record: revising?.id, in: c, as: a).value ?? nil {
            values = draft
            message = ViewerText.text("jobs.draftRestored", "Your unsaved entry was kept and is shown again.")
        }
        loaded = true
    }

    private func save() async {
        let s = workspace.store, a = workspace.actor
        problems = await s.jobProblems(definition.id, values, in: standalone.id, as: a).value ?? []
        guard problems.isEmpty else { message = ViewerText.text("jobs.fix", "Some fields need attention."); return }
        let r = await s.saveJobRecord(definition.id, fields: values, citing: chosen, restricted: restricted, revising: revising?.id,
                                      in: standalone.id, as: a)
        if let u = r.unavailable { message = ProfessionalJobWords.refusal(u.intended) ?? CaseWords.reason(u.reason) } else { dismiss() }
    }
}

/// An output made from the job's accepted records: recipient, output language, preview (problems and withheld words
/// first), issue, then the issued copy with its receipt and check.
struct JobIssueView: View {
    let workspace: CaseWorkspace
    let standalone: StandaloneCase
    let definition: CaseJobDefinition
    @State private var recipient = ""
    @State private var language = "en"
    @State private var records: [CaseJobRecord] = []
    @State private var chosen: Set<UUID> = []
    @State private var preview: CaseIssuePreview?
    @State private var issued: CaseReportIssue?
    @State private var message: String?

    private var draft: CaseReportDraft {
        CaseReportDraft(recipient: recipient, language: language, template: definition.id, findingIDs: [],
                        jobRecordIDs: records.map(\.id).filter { chosen.contains($0) })
    }

    var body: some View {
        Form {
            Section(ViewerText.text("reports.audience", "Audience")) {
                Picker(ViewerText.text("reports.recipient", "Recipient"), selection: $recipient) {
                    Text(verbatim: "—").tag("")
                    ForEach(standalone.setup.recipients, id: \.self) { Text($0).tag($0) }
                }
                Picker(ViewerText.text("reports.language", "Report language"), selection: $language) {
                    ForEach(ReportLanguages.all, id: \.self) { Text(ReportLanguages.name($0)).tag($0) }
                }
            }
            Section(ViewerText.format("jobs.records", "Records (%1$@)", String(records.count))) {
                ForEach(records) { r in
                    Toggle(isOn: Binding(get: { chosen.contains(r.id) }, set: { on in if on { chosen.insert(r.id) } else { chosen.remove(r.id) } })) {
                        JobRecordRow(record: r)
                    }
                }
            }
            Section { Button(ViewerText.text("reports.preview", "Review")) { Task { await review() } }.disabled(recipient.isEmpty || chosen.isEmpty) }
            if let p = preview { PreviewSections(preview: p) }
            if let p = preview, p.problems.isEmpty {
                Section { Button(ViewerText.text("reports.issue", "Issue this version")) { Task { await issue() } } }
            }
            if let i = issued {
                Section { NavigationLink(ViewerText.format("jobs.issued", "Issued version %1$@", String(i.version))) { IssuedReportView(workspace: workspace, issue: i) } }
            }
            if let message { Section { Text(message) } }
        }
        .navigationTitle(ProfessionalJobWords.title(definition.id))
        .task {
            records = await workspace.store.jobRecords(in: standalone.id, as: workspace.actor).value ?? []
            chosen = Set(records.filter { $0.jobID == definition.id && $0.status == .accepted }.map(\.id))
        }
        .onChange(of: draft) { _, _ in preview = nil }
    }

    private func review() async {
        switch await workspace.store.previewReport(draft, in: standalone.id, as: workspace.actor) {
        case .available(let p): preview = p; message = nil
        case .unavailable(let u): message = CaseWords.reason(u.reason)
        }
    }

    private func issue() async {
        switch await workspace.store.issueReport(draft, in: standalone.id, as: workspace.actor) {
        case .available(let i): issued = i; message = nil
        case .unavailable(let u): message = u.reason == .interrupted ? ViewerText.text("reports.issued.failed", "The report could not be made and read back. It was recorded as failed; no receipt was made.") : CaseWords.reason(u.reason)
        }
    }
}

/// Close with the profession's closure record: the record's fields, then the reason, who is told and when to reopen.
struct JobCloseView: View {
    let workspace: CaseWorkspace
    let standalone: StandaloneCase
    let definition: CaseJobDefinition
    @State private var values: [String: String] = [:]
    @State private var reason = ""
    @State private var recipient = ""
    @State private var conditions = ""
    @State private var result: CaseStageRecord?
    @State private var message: String?
    @State private var members: [CaseMember] = []
    @State private var evidence: [EvidenceRecord] = []
    @State private var records: [CaseJobRecord] = []

    var body: some View {
        Form {
            ForEach(definition.fields, id: \.id) { f in
                Section(ViewerTerms.field(f.id, country: standalone.setup.country) + (f.required ? " *" : "")) {
                    JobFieldControl(field: f, definition: definition, country: standalone.setup.country, values: $values,
                                    members: members, evidence: evidence, records: records)
                }
            }
            Section(ViewerText.text("closure.close", "Close")) {
                TextField(ViewerText.text("closure.reason", "Reason"), text: $reason, axis: .vertical)
                TextField(ViewerText.text("closure.recipient", "Who is told"), text: $recipient)
                TextField(ViewerText.text("closure.conditions", "Reopen when"), text: $conditions)
                Button(ViewerText.text("closure.close", "Close")) { Task { await close() } }.disabled(reason.isEmpty)
            }
            if let r = result {
                Section(ViewerText.text("closure.history", "History")) { ForEach(r.unresolved, id: \.self) { Text(verbatim: "• " + $0).font(.caption) } }
            }
            if let message { Section { Text(message).foregroundStyle(.orange) } }
        }
        .navigationTitle(ProfessionalJobWords.title(definition.id))
        .task {
            let s = workspace.store, a = workspace.actor
            members = await s.members(of: standalone.id, as: a).value ?? []
            evidence = await s.evidenceList(in: standalone.id, as: a).value ?? []
            records = await s.jobRecords(in: standalone.id, as: a).value ?? []
        }
    }

    private func close() async {
        let r = await workspace.store.closeWithJobRecord(definition.id, fields: values, reason: reason, recipient: recipient, reopenConditions: conditions,
                                                         in: standalone.id, as: workspace.actor)
        switch r {
        case .available(let s): result = s; message = nil
        case .unavailable(let u): message = ProfessionalJobWords.refusal(u.intended) ?? CaseWords.reason(u.reason)
        }
    }
}
/// One control per stable field type (text, long text, day, amount with currency, choice, member, evidence, records).
struct JobFieldControl: View {
    let field: CaseJobField
    let definition: CaseJobDefinition
    let country: String
    @Binding var values: [String: String]
    let members: [CaseMember]
    let evidence: [EvidenceRecord]
    let records: [CaseJobRecord]

    private var text: Binding<String> { Binding(get: { values[field.id] ?? "" }, set: { values[field.id] = $0 }) }

    var body: some View {
        switch field.type {
        case .text: TextField(ViewerTerms.field(field.id, country: country), text: text)
        case .longText: TextField(ViewerTerms.field(field.id, country: country), text: text, axis: .vertical)
        case .day: TextField(ViewerText.text("jobs.dayFormat", "YYYY-MM-DD"), text: text).keyboardType(.numbersAndPunctuation)
        case .money: TextField(ViewerText.text("jobs.moneyFormat", "Amount and currency, e.g. 600000.00 EUR"), text: text)
        case .choice, .yesNo:
            Picker(ViewerTerms.field(field.id, country: country), selection: text) {
                Text(verbatim: "—").tag("")
                ForEach(choices, id: \.self) { Text(ViewerTerms.choice($0, country: country)).tag($0) }
            }
        case .member:
            Picker(ProfessionalJobWords.field(field.id), selection: text) {
                Text(verbatim: "—").tag("")
                ForEach(Array(Set(members.map(\.name))).sorted(), id: \.self) { Text($0).tag($0) }
            }
        case .evidence:
            ForEach(evidence) { e in Toggle(e.title, isOn: listBinding(e.id.uuidString)) }
        case .records:
            ForEach(records.filter { field.recordsOf.isEmpty || field.recordsOf.contains($0.jobID) }) { r in
                Toggle(r.title, isOn: listBinding(r.id.uuidString))
            }
        }
    }

    private var choices: [String] {
        field.type == .yesNo ? ["yes", "no"] : CaseJobRules.choices(definition, field, country: country)
    }

    private func listBinding(_ id: String) -> Binding<Bool> {
        Binding(get: { CaseJobRules.ids(values[field.id]).contains(id) }, set: { on in
            var list = CaseJobRules.ids(values[field.id]).filter { $0 != id }
            if on { list.append(id) }
            values[field.id] = list.joined(separator: ",")
        })
    }
}
#endif
