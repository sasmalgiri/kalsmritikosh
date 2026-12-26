//
//  PersonaSliceViews.swift
//  Kalsmritikosh
//
//  CS5b (owner instructions 2026-12-10/11) — the nine persona slices on screen. CS5 built each slice as a service, a
//  versioned case-bound record (PersonaWorkStore) and an issued document; here each gets its working screen inside the
//  places a professional already looks: the case's "Your outputs" row (case tools and Log & exports), the slice's job
//  card on Professional Jobs, and its studio's header ("Case work"). One sheet per slice holds the slice's own fields and
//  verbs (PersonaSliceEditors.swift), what still holds the work open, the decisions (decided by / recorded by / evidence
//  of authority, kept apart, under the case's roles) and "Issue…" through the output dialog (CaseIssueSheet) and the
//  frozen path. The investigator's slice lives in the case's procedure panel (enquiry from a contradiction, child
//  actions, linked request with its expected items, partial return, review).
//

import SwiftUI
import UniformTypeIdentifiers
import os
#if os(macOS)
import AppKit
#endif

// MARK: - The slices

enum PersonaSlice: String, CaseIterable, Identifiable, Sendable {
    case lawyer, hr, forensic, siu, journalist, researcher, genealogist, individual
    var id: String { rawValue }

    var jobID: String {
        switch self {
        case .lawyer: return PrivilegeReview.jobID
        case .hr: return WorkplaceProcessRecord.jobID
        case .forensic: return ForensicScheduleRecord.jobID
        case .siu: return SIUReferralRecord.jobID
        case .journalist: return FactCheckStory.jobID
        case .researcher: return ArchivalResearch.jobID
        case .genealogist: return GenealogyProofFile.jobID
        case .individual: return PersonalDisputeRecord.jobID
        }
    }

    var persona: WorkPersona {
        switch self {
        case .lawyer: return .lawyer
        case .hr: return .compliance
        case .forensic: return .forensicAccountant
        case .siu: return .siu
        case .journalist: return .journalist
        case .researcher: return .researcher
        case .genealogist: return .genealogist
        case .individual: return .individual
        }
    }

    static func forPersona(_ p: WorkPersona) -> PersonaSlice? { allCases.first { $0.persona == p } }
    static func forJob(_ id: String) -> PersonaSlice? { allCases.first { $0.jobID == id } }

    /// The screen's name (the professional's working record).
    var title: String {
        switch self {
        case .lawyer: return CaseContextText.text("slice.ui.title.lawyer", "Privilege review")
        case .hr: return CaseContextText.text("slice.ui.title.hr", "Workplace process")
        case .forensic: return CaseContextText.text("slice.ui.title.forensic", "Tracing schedule")
        case .siu: return CaseContextText.text("slice.ui.title.siu", "SIU referral file")
        case .journalist: return CaseContextText.text("slice.ui.title.journalist", "Story fact-check")
        case .researcher: return CaseContextText.text("slice.ui.title.researcher", "Archival sources")
        case .genealogist: return CaseContextText.text("slice.ui.title.genealogist", "Research question and proof")
        case .individual: return CaseContextText.text("slice.ui.title.individual", "My file")
        }
    }

    /// What the screen is for, in one line.
    var purpose: String {
        switch self {
        case .lawyer: return CaseContextText.text("slice.ui.purpose.lawyer", "Each document beside its classification, reason and further-review flag; save and go to the next.")
        case .hr: return CaseContextText.text("slice.ui.purpose.hr", "Each allegation with its own outcome; the report recipient, the hearing decision-maker and the appeal reviewer as separate events.")
        case .forensic: return CaseContextText.text("slice.ui.purpose.forensic", "Amounts as written, exact values per currency; resolve each exception row, then the totals are recalculated.")
        case .siu: return CaseContextText.text("slice.ui.purpose.siu", "Where the referral came from, the searches by kind, indicators for review, and the SIU closure kept apart from the claim.")
        case .journalist: return CaseContextText.text("slice.ui.purpose.journalist", "A reply leads to the paragraphs it touches, each claim with its own state; an internal memo and an approved public copy.")
        case .researcher: return CaseContextText.text("slice.ui.purpose.researcher", "Shelf mark, folio, the transcription as read, uncertain readings, the citation and your interpretation kept apart.")
        case .genealogist: return CaseContextText.text("slice.ui.purpose.genealogist", "Every search, those that found nothing included; searches still to do, raised from a candidate, an event or a source.")
        case .individual: return CaseContextText.text("slice.ui.purpose.individual", "What you asked for, what you sent, their reference and promised reply, and what actually happened for you.")
        }
    }

    /// The button that opens it ("Privilege review…").
    var openLabel: String { title + "…" }

    var systemImage: String {
        switch self {
        case .lawyer: return "lock.doc"
        case .hr: return "person.2.badge.gearshape"
        case .forensic: return "tablecells"
        case .siu: return "shield.lefthalf.filled"
        case .journalist: return "newspaper"
        case .researcher: return "books.vertical"
        case .genealogist: return "tree"
        case .individual: return "folder"
        }
    }
}

/// A studio draft saved before CS5, opened as the slice's work through its adapter.
enum PersonaSlicePrior {
    case privilegeLog(PrivilegeLog), workplace(WorkplaceInvestigation), forensic(ForensicEngagement), siu(SIUReferral)
    case factCheck(FactCheckMemo), proof(ProofArgument), dispute(DisputeFile)
    case blank(PersonaSlice)

    var slice: PersonaSlice {
        switch self {
        case .privilegeLog: return .lawyer
        case .workplace: return .hr
        case .forensic: return .forensic
        case .siu: return .siu
        case .factCheck: return .journalist
        case .proof: return .genealogist
        case .dispute: return .individual
        case .blank(let s): return s
        }
    }
}

extension AppState {
    /// CS5b — the persona slices' store over the open library (nil until it is open).
    var personaWorkStore: PersonaWorkStore? { database.map { PersonaWorkStore(database: $0, outputs: caseOutputs) } }
    /// CS5b — the procedure packs' outputs (nil until the library, the procedures and the output door are open).
    var procedureOutputs: ProcedureOutputService? {
        guard let db = database, let p = caseProcedures, let o = caseOutputs else { return nil }
        return ProcedureOutputService(database: db, procedures: p, outputs: o)
    }
}

// MARK: - The sheet

/// The slice's working screen for one case.
struct PersonaSliceSheet: View {
    let caseID: UUID
    let slice: PersonaSlice
    var prior: PersonaSlicePrior? = nil
    /// The person acting (nil: the name in Settings). An off-screen picture speaks as the case's own lead.
    var actorName: String? = nil
    let done: () -> Void

    var body: some View {
        switch slice {
        case .lawyer:
            PersonaSliceHost<PrivilegeReview, LawyerSliceEditor>(caseID: caseID, slice: slice, actorName: actorName, done: done, make: { c, country in
                if case .privilegeLog(let log)? = prior { return PrivilegeReview.fromSavedLog(log, caseID: c) }
                return PrivilegeReview(caseID: c, title: "", scheme: .forNewMatter(country: country), items: [])
            }, outputs: [SliceOutput(id: "law.privilegeReview", label: CaseContextText.text("slice.law.title", "Privilege review log")) { $0.markdown() },
                         SliceOutput(id: "law.bsa63", label: CaseContextText.text("bsa.title", "Electronic record certificate — worksheet")) { try $0.certificateWorksheets() }]) {
                LawyerSliceEditor(review: $0, act: $1)
            }
        case .hr:
            PersonaSliceHost<WorkplaceProcessRecord, WorkplaceSliceEditor>(caseID: caseID, slice: slice, actorName: actorName, done: done, make: { c, _ in
                if case .workplace(let w)? = prior { return WorkplaceProcessRecord(from: w, caseID: c) }
                return WorkplaceProcessRecord(caseID: c, title: "", standard: .balanceOfProbabilities, allegations: [])
            }, outputs: [SliceOutput(id: "hr.outcome", label: CaseContextText.text("slice.hr.title", "Workplace investigation outcome")) { $0.markdown() },
                         SliceOutput(id: "hr.report", label: CaseContextText.text("slice.hr.report", "Investigation report")) { $0.investigationReport() },
                         SliceOutput(id: "hr.summary", label: CaseContextText.text("slice.hr.summary", "Outcome summary")) { try $0.outcomeSummary() },
                         SliceOutput(id: "hr.process", label: CaseContextText.text("slice.hr.processTitle", "Hearing and appeal record (restricted)")) { $0.processRecord() }]) {
                WorkplaceSliceEditor(record: $0, act: $1)
            }
        case .forensic:
            PersonaSliceHost<ForensicScheduleRecord, ForensicSliceEditor>(caseID: caseID, slice: slice, actorName: actorName, done: done, make: { c, _ in
                if case .forensic(let e)? = prior { return ForensicScheduleRecord(from: e, caseID: c) }
                return ForensicScheduleRecord(caseID: c, title: "", lines: [])
            }, outputs: [SliceOutput(id: "fa.schedule", label: CaseContextText.text("slice.fa.title", "Schedule of movements")) { $0.markdown(locale: CaseConventions.locale(caseID: $0.caseID)) },
                         SliceOutput(id: "fa.expertReport", label: CaseContextText.text("slice.fa.expert.title", "Expert report")) { try $0.expertReport(locale: CaseConventions.locale(caseID: $0.caseID)) }]) {
                ForensicSliceEditor(record: $0, act: $1)
            }
        case .siu:
            PersonaSliceHost<SIUReferralRecord, SIUSliceEditor>(caseID: caseID, slice: slice, actorName: actorName, done: done, make: { c, country in
                if case .siu(let r)? = prior { return SIUReferralRecord(from: r, caseID: c, country: country) }
                return SIUReferralRecord(caseID: c, title: "", claimNumber: "",
                                         origin: SIUReferralOrigin(originatingHandler: "", externalReportSource: nil, referredOn: "", scope: "", response: nil),
                                         scheme: .forCountry(country), claimStatusAsReported: nil)
            }, outputs: [SliceOutput(id: "siu.referral", label: CaseContextText.text("slice.siu.title", "SIU referral report")) { $0.markdown() },
                         SliceOutput(id: "siu.return", label: CaseContextText.text("slice.siu.return.title", "Return to the claims handler")) { $0.returnToHandler() },
                         SliceOutput(id: "siu.submission", label: CaseContextText.text("slice.siu.ws.title", "Referral submission worksheet")) { try $0.submissionWorksheet() }]) {
                SIUSliceEditor(record: $0, act: $1)
            }
        case .journalist:
            PersonaSliceHost<FactCheckStory, StorySliceEditor>(caseID: caseID, slice: slice, actorName: actorName, done: done, make: { c, _ in
                if case .factCheck(let m)? = prior { return FactCheckStory(from: m, caseID: c) }
                return FactCheckStory(caseID: c, title: "", paragraphs: [], claims: [], sources: [])
            }, outputs: [SliceOutput(id: "jrn.memo", label: CaseContextText.text("slice.jrn.memo", "Fact-check memo (internal)")) { $0.internalMemo() },
                         SliceOutput(id: "jrn.public", label: CaseContextText.text("slice.ui.jrn.public", "Approved public copy")) { try $0.publicCopy() },
                         SliceOutput(id: "jrn.correction", label: CaseContextText.text("jrn.notice.title", "Corrections and clarifications")) { try $0.correctionNotice() },
                         SliceOutput(id: "jrn.history", label: CaseContextText.text("jrn.history.title", "Publication history (internal)")) { $0.publicationRecord() }]) {
                StorySliceEditor(story: $0, act: $1)
            }
        case .researcher:
            PersonaSliceHost<ArchivalResearch, ArchivalSliceEditor>(caseID: caseID, slice: slice, actorName: actorName, done: done, make: { c, _ in
                ArchivalResearch(caseID: c, title: "")
            }, outputs: [SliceOutput(id: "res.archival", label: CaseContextText.text("slice.res.title", "Archival transcription and interpretation")) { $0.markdown() }]) {
                ArchivalSliceEditor(research: $0, act: $1)
            }
        case .genealogist:
            PersonaSliceHost<GenealogyProofFile, GenealogySliceEditor>(caseID: caseID, slice: slice, actorName: actorName, done: done, make: { c, _ in
                if case .proof(let p)? = prior { return GenealogyProofFile(from: p, caseID: c) }
                return GenealogyProofFile(caseID: c, title: "", question: "")
            }, outputs: [SliceOutput(id: "gen.proof", label: CaseContextText.text("slice.ui.gen.output", "Proof argument or progress report")) { $0.markdown() }]) {
                GenealogySliceEditor(file: $0, act: $1)
            }
        case .individual:
            PersonaSliceHost<PersonalDisputeRecord, DisputeSliceEditor>(caseID: caseID, slice: slice, actorName: actorName, done: done, make: { c, _ in
                if case .dispute(let d)? = prior { return PersonalDisputeRecord(from: d, caseID: c) }
                return PersonalDisputeRecord(caseID: c, title: "", counterparty: "", remedyRequested: "")
            }, outputs: [SliceOutput(id: "ind.packet", label: CaseContextText.text("slice.ui.ind.packet", "Packet to share")) { $0.markdown() },
                         SliceOutput(id: "ind.letter", label: CaseContextText.text("ind.letter.title", "Letter ready to send")) { try $0.readyToSendLetter() },
                         SliceOutput(id: "ind.tracking", label: CaseContextText.text("ind.track.short", "Private tracking record")) { $0.trackingRecord() },
                         SliceOutput(id: "ind.binder", label: CaseContextText.text("ind.binder.short", "Family binder")) { try $0.binderDocument() }]) {
                DisputeSliceEditor(record: $0, act: $1)
            }
        }
    }
}

/// Form standards §C — an outgoing package waiting for Release or Reject.
struct SliceOutgoing: Identifiable {
    let id = UUID()
    let output: String
    let label: String
    let format: CaseIssuedFormat
    let url: URL
    let issuance: CaseIssuanceContext
    let preview: CaseOutgoingPreview
}

/// One document a slice issues (its template id, its name and its text in the export language).
struct SliceOutput<M: Sendable>: Identifiable, Sendable {
    let id: String
    let label: String
    let render: @Sendable (M) throws -> String
    init(id: String, label: String, render: @escaping @Sendable (M) throws -> String) { self.id = id; self.label = label; self.render = render }
}

/// What an editor may ask of its screen: save now (save-and-advance), show a refusal, the person and the case.
struct SliceActions {
    let actor: String
    let caseID: UUID
    let save: () -> Void
    let fail: (Error) -> Void
    let note: (String) -> Void
}

/// The shared frame of a slice's screen: the case's saved works of this kind, the editor, what still holds the work
/// open, the decisions, Save and Issue….
struct PersonaSliceHost<M: PersonaCaseWork & PersonaWorkStanding & Equatable, Editor: View>: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let slice: PersonaSlice
    let actorName: String?
    let done: () -> Void
    let make: (UUID, String?) -> M
    let outputs: [SliceOutput<M>]
    let editor: (Binding<M>, SliceActions) -> Editor

    init(caseID: UUID, slice: PersonaSlice, actorName: String?, done: @escaping () -> Void, make: @escaping (UUID, String?) -> M, outputs: [SliceOutput<M>],
         @ViewBuilder editor: @escaping (Binding<M>, SliceActions) -> Editor) {
        self.caseID = caseID; self.slice = slice; self.actorName = actorName; self.done = done; self.make = make; self.outputs = outputs; self.editor = editor
        _decidedBy = State(initialValue: actorName ?? InvestigatorProfile.name)
    }

    @State private var works: [M] = []
    @State private var work: M?
    @State private var saved: M?
    @State private var revision = 0
    @State private var country: String?
    @State private var loaded = false
    @State private var message: String?
    @State private var refusal: String?
    @State private var busy = false
    // Decision form.
    @State private var decisionKind: PersonaDecision.Kind = .approved
    @State private var decidedBy: String
    @State private var authority = ""
    @State private var decisionReason = ""
    // Issue.
    @State private var issueRequest: CaseIssueRequest?
    @State private var pendingOutput: (output: SliceOutput<M>, format: CaseIssuedFormat)?
    /// Form standards §A1 — the identity of the issue being asked for: new for each deliberate issue; kept only to retry an
    /// attempt of the same output and format that did not finish.
    @State private var requestID = UUID()
    @State private var unfinished: (output: String, format: CaseIssuedFormat, id: UUID)?
    /// The issue a retry found already recorded (offers "Save a verified copy again…").
    @State private var alreadyIssued: UUID?
    /// Form standards §C — the actual outgoing package, shown before it is released.
    @State private var outgoing: SliceOutgoing?
    @State private var rejectReason = ""

    private var actor: String { actorName ?? InvestigatorProfile.name }
    private var store: PersonaWorkStore? { appState.personaWorkStore }
    private var dirty: Bool { work != nil && work != saved }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if let w = work {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        TextField(CaseContextText.text("slice.ui.workTitle", "Title of this work"), text: Binding(get: { w.title }, set: { work?.title = $0 }))
                            .textFieldStyle(.roundedBorder).font(.headline)
                            .accessibilityIdentifier("slice.title")
                        editor(Binding(get: { work ?? w }, set: { work = $0 }), actions)
                        standing(w)
                        decisions(w)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(loaded ? CaseContextText.text("slice.ui.empty", "Nothing of this kind is saved in this case yet.")
                                : CaseContextText.text("slice.ui.reading", "Reading the case…"))
                        .foregroundStyle(.secondary)
                    if loaded {
                        Button(CaseContextText.text("slice.ui.start", "Start one for this case")) { startNew() }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("slice.start")
                    }
                }
                .padding(20)
                Spacer(minLength: 0)
            }
            Divider()
            footer
        }
        .platformFrame(minWidth: 820, idealWidth: 920, minHeight: 640, idealHeight: 780)
        .task { await load() }
        .sheet(item: $issueRequest) { request in
            CaseIssueSheet(request: request, caseID: caseID, onIssue: { choice in issueRequest = nil; issue(choice) },
                           onCancel: { issueRequest = nil; pendingOutput = nil })
        }
        .sheet(item: $outgoing) { o in
            outgoingSheet(o)
                .environment(appState)
        }
    }

    // MARK: Parts

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: slice.systemImage).font(.title2).foregroundStyle(.tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(slice.title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Text(slice.purpose).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if works.count > 1, let w = work {
                Picker(CaseContextText.text("slice.ui.saved", "Saved in this case"), selection: Binding(get: { w.id }, set: { id in select(id) })) {
                    ForEach(works) { Text($0.title.isEmpty ? CaseContextText.text("slice.ui.untitled", "Untitled") : $0.title).tag($0.id) }
                }
                .frame(maxWidth: 240)
            }
            Button { startNew() } label: { Label(CaseContextText.text("slice.ui.new", "New"), systemImage: "plus") }
                .controlSize(.small)
                .help(CaseContextText.text("slice.ui.new.help", "Start another one in this case. What is saved stays."))
                .accessibilityIdentifier("slice.new")
        }
        .padding(16)
    }

    @ViewBuilder
    private func standing(_ w: M) -> some View {
        let open = w.openItems
        GroupBox {
            VStack(alignment: .leading, spacing: 4) {
                if open.isEmpty {
                    Label(CaseContextText.text("slice.ui.nothingOpen", "Nothing holds this work open."), systemImage: "checkmark.circle")
                        .foregroundStyle(.green).font(.callout)
                } else {
                    ForEach(Array(open.enumerated()), id: \.offset) { _, item in
                        Label(item, systemImage: w.openItemsAreExceptions ? "exclamationmark.triangle" : "circle.dashed")
                            .font(.callout).foregroundStyle(w.openItemsAreExceptions ? .orange : .primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(w.openItemsAreExceptions ? CaseContextText.text("slice.ui.exceptions", "Exceptions to reconcile")
                                          : CaseContextText.text("slice.ui.open", "Still open")).font(.headline)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func decisions(_ w: M) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                if w.decisions.isEmpty {
                    Text(CaseContextText.text("slice.common.noDecision", "No decision recorded yet.")).foregroundStyle(.secondary).font(.callout)
                }
                ForEach(w.decisions) { d in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(PersonaSliceText.kind(d.kind) + " — " + d.reason).font(.callout.weight(.medium))
                        Text(PersonaSliceText.decisionLine(d))
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
                Divider()
                HStack {
                    Picker(CaseContextText.text("slice.ui.decision", "Decision"), selection: $decisionKind) {
                        Text(PersonaSliceText.kind(.approved)).tag(PersonaDecision.Kind.approved)
                        Text(PersonaSliceText.kind(.returnedForRevision)).tag(PersonaDecision.Kind.returnedForRevision)
                        Text(PersonaSliceText.kind(.refused)).tag(PersonaDecision.Kind.refused)
                        Text(PersonaSliceText.kind(.decided)).tag(PersonaDecision.Kind.decided)
                    }
                    .frame(maxWidth: 280)
                    Text(CaseContextText.text("slice.ui.decidedBy", "Decided by")).foregroundStyle(.secondary)
                    TextField(CaseContextText.text("slice.ui.decidedBy", "Decided by"), text: $decidedBy).frame(maxWidth: 220)
                }
                if decidedBy.trimmingCharacters(in: .whitespaces).lowercased() != actor.lowercased() {
                    TextField(CaseContextText.text("slice.ui.authority", "Evidence of their authority (a minute, a delegation letter…)"), text: $authority)
                    Text(String(format: CaseContextText.text("slice.ui.recordedByYou", "Recorded by %@ — the person deciding and the person recording are kept apart."), actor))
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    TextField(CaseContextText.text("procedure.field.reasonRequired", "Reason (required)"), text: $decisionReason)
                    Button(CaseContextText.text("slice.ui.recordDecision", "Record decision")) { recordDecision() }
                        .disabled(reason: decisionReason.trimmingCharacters(in: .whitespaces).isEmpty ? CaseContextText.text("procedure.reason.needed", "Say why.") : nil)
                        .accessibilityIdentifier("slice.decide")
                }
                Text(CaseContextText.text("slice.ui.decision.rights", "Recording a decision needs review rights on this case; saving needs work rights; issuing needs export rights."))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(CaseContextText.text("slice.common.decisions", "Decisions")).font(.headline)
        }
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(work == nil ? "" : revision == 0 ? CaseContextText.text("slice.ui.notSaved", "Not saved yet")
                     : String(format: CaseContextText.text("slice.ui.revision", "Saved — revision %lld"), revision) + (dirty ? " · " + CaseContextText.text("slice.ui.unsaved", "unsaved changes") : ""))
                    .font(.caption).foregroundStyle(dirty ? .orange : .secondary)
                if let refusal {
                    Text(refusal).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("slice.refusal")
                } else if let message {
                    Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            if let issued = alreadyIssued {
                Button(CaseContextText.text("slice.ui.verifiedCopy", "Save a verified copy again…")) { saveVerifiedCopy(issued) }
                    .help(CaseContextText.text("slice.ui.verifiedCopy.help", "Choose the file that was issued: it is checked against its receipt and saved again as a copy of that issue — not a new issue."))
            }
            if busy { ProgressView().controlSize(.small) }
            Button(CaseContextText.text("slice.ui.save", "Save")) { save() }
                .disabled(reason: work == nil ? CaseContextText.text("slice.ui.nothingToSave", "Start one first.") : nil)
                .keyboardShortcut("s", modifiers: .command)
                .accessibilityIdentifier("slice.save")
            Menu(CaseContextText.text("slice.ui.issue", "Issue…")) {
                ForEach(outputs) { o in
                    Button(o.label + " — Word") { askIssue(o, .docx) }
                    Button(o.label + " — PDF") { askIssue(o, .pdf) }
                }
            }
            .fixedSize()
            .disabled(work == nil || busy)
            .help(CaseContextText.text("slice.ui.issue.help", "Save, then choose the recipient, language, template and paper; the file is drawn with them and recorded."))
            .accessibilityIdentifier("slice.issue")
            Button(CaseContextText.text("procedure.done", "Done")) { done() }.keyboardShortcut(.cancelAction)
        }
        .padding(16)
    }

    private var actions: SliceActions {
        SliceActions(actor: actor, caseID: caseID, save: { save() }, fail: { show($0) }, note: { message = $0; refusal = nil })
    }

    // MARK: Acting

    private func show(_ error: Error) {
        KalsmritikoshLog.ui.error("Slice action refused: \(error.localizedDescription, privacy: .public)")
        refusal = error.localizedDescription
    }

    private func load() async {
        guard let store else { loaded = true; return }
        do {
            if let outputs = appState.caseOutputs { country = try await outputs.issuanceInputs(caseID: caseID).context?.country }
            works = try await store.list(M.self, caseID: caseID)
            if work == nil, let last = works.last { work = last; saved = last; revision = try await store.revision(of: last) }
        } catch {
            show(error)
        }
        loaded = true
    }

    private func select(_ id: UUID) {
        guard let w = works.first(where: { $0.id == id }) else { return }
        work = w; saved = w; refusal = nil; message = nil
        Task { revision = (try? await store?.revision(of: w)) ?? 0 }
    }

    private func startNew() {
        let w = make(caseID, country)
        work = w; saved = nil; revision = 0; refusal = nil; message = nil
    }

    private func save(then: (@MainActor (M) async -> Void)? = nil) {
        guard let store, let w = work else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                revision = try await store.save(w, actor: actor)
                saved = w
                if let i = works.firstIndex(where: { $0.id == w.id }) { works[i] = w } else { works.append(w) }
                refusal = nil
                message = String(format: CaseContextText.text("slice.ui.savedMessage", "Saved in the case (revision %lld)."), revision)
                await then?(w)
            } catch {
                show(error)
            }
        }
    }

    private func recordDecision() {
        guard let store, let w = work else { return }
        let who = decidedBy.trimmingCharacters(in: .whitespaces)
        let auth = authority.trimmingCharacters(in: .whitespaces)
        let d = PersonaDecision(kind: decisionKind, decidedBy: who.isEmpty ? actor : who, recordedBy: actor,
                                authorityEvidence: auth.isEmpty ? nil : auth, reason: decisionReason)
        busy = true
        Task {
            defer { busy = false }
            do {
                let decided = try await store.decide(w, d, actor: actor)
                work = decided; saved = decided
                revision = try await store.revision(of: decided)
                if let i = works.firstIndex(where: { $0.id == decided.id }) { works[i] = decided } else { works.append(decided) }
                decisionReason = ""; authority = ""; refusal = nil
                message = CaseContextText.text("slice.ui.decided", "Decision recorded with the work.")
            } catch {
                show(error)
            }
        }
    }

    private func askIssue(_ o: SliceOutput<M>, _ format: CaseIssuedFormat) {
        guard let w = work else { return }
        do { _ = try o.render(w) } catch { show(error); return }   // refused before the dialog (e.g. a public copy not yet approved)
        pendingOutput = (o, format)
        if let u = unfinished, u.output == o.id, u.format == format { requestID = u.id } else { requestID = UUID() }
        issueRequest = CaseIssueRequest(format: format == .pdf ? .pdf : .docx, name: o.label + " — " + (w.title.isEmpty ? slice.title : w.title),
                                        deliverable: CaseDeliverable(templateID: o.id, version: CaseTemplateRegistry.currentVersion(o.id) ?? "1"), render: { _ in "" })
    }

    private func issue(_ choice: CaseIssuanceChoice) {
        guard let pending = pendingOutput, let w = work, let store, let outputs = appState.caseOutputs else { return }
        pendingOutput = nil
        #if os(macOS)
        let panel = NSSavePanel.makeForSaving()
        let base = (w.title.isEmpty ? slice.title : w.title).replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = "\(pending.output.label) - \(base).\(pending.format.rawValue)"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }   // cancelled: nothing written, nothing recorded
        // Form standards §B6 — the file name is part of the package: a protected identity in it refuses the issue.
        if !RedactionVerifier().leaks(in: url.lastPathComponent, protectedTerms: w.protectedTerms, artifact: "file name").isEmpty {
            refusal = CaseContextText.text("jrn.leak.filename", "The file name names a protected source; choose another name. Nothing was written.")
            return
        }
        let actor = actor, render = pending.output.render
        busy = true
        Task {
            defer { busy = false }
            do {
                revision = try await store.save(w, actor: actor)   // the issued file is of the saved content (the draft stays recoverable)
                saved = w
                let issuance = try await outputs.resolveIssuance(caseID: caseID, deliverable: CaseDeliverable(templateID: pending.output.id, version: CaseTemplateRegistry.currentVersion(pending.output.id) ?? "1"),
                                                                 choice: choice, interface: InterfaceLanguage.running,
                                                                 exportPreference: InterfaceLanguage.exportLanguage())
                // Form standards §C — preview the actual outgoing package before anything is written.
                let preview = try await store.preview(w, format: pending.format, issuance: issuance, fileName: url.lastPathComponent, actor: actor) { try render(w) }
                rejectReason = ""
                outgoing = SliceOutgoing(output: pending.output.id, label: pending.output.label, format: pending.format, url: url, issuance: issuance, preview: preview)
            } catch {
                show(error)
            }
        }
        #endif
    }

    /// Form standards §C — the preview: who receives it, the file name, properties, headers and footers, hidden text,
    /// attachments and any protected identity found; Release writes it, Reject records why and keeps the draft.
    private func outgoingSheet(_ o: SliceOutgoing) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(CaseContextText.text("issue.preview.title", "What will be sent")).font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(o.preview.lines, id: \.self) { Text($0).font(.caption).textSelection(.enabled) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 160)
            TextField(CaseContextText.text("issue.preview.why", "Why it is not released (to reject)"), text: $rejectReason)
            HStack {
                Button(CaseContextText.text("issue.preview.reject", "Reject")) { reject(o) }
                    .disabled(rejectReason.trimmingCharacters(in: .whitespaces).isEmpty)
                Spacer()
                Button(CaseContextText.text("issue.preview.release", "Release")) { release(o) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!o.preview.protectedFindings.isEmpty)
            }
        }
        .padding(16)
        .platformFrame(width: 560)
    }

    private func reject(_ o: SliceOutgoing) {
        guard let w = work, let store else { return }
        outgoing = nil
        let reason = rejectReason, actor = actor
        Task {
            do {
                let rev = try await store.rejectRelease(w, reason: reason, actor: actor)
                message = String(format: CaseContextText.text("issue.preview.kept", "Not released; the draft is kept (revision %lld)."), rev)
                refusal = nil
            } catch { show(error) }
        }
    }

    private func release(_ o: SliceOutgoing) {
        guard let w = work, let store, let render = outputs.first(where: { $0.id == o.output })?.render else { return }
        outgoing = nil
        let actor = actor, request = requestID, url = o.url
        unfinished = (o.output, o.format, request)
        alreadyIssued = nil
        busy = true
        Task {
            defer { busy = false }
            do {
                // Form standards §A5 — a render that fails now is shown with its reason; nothing is written, the draft stays.
                let issued = try await store.issue(w, format: o.format, issuance: o.issuance, to: url, actor: actor, requestID: request) { try render(w) }
                refusal = nil
                unfinished = nil
                alreadyIssued = issued.reused ? issued.outputID : nil
                message = issued.reused
                    ? CaseContextText.text("slice.ui.reusedRetry", "This request was already issued with exactly these choices; the output already recorded stands (no second report). To save another file of it, use Save a verified copy again….")
                    : String(format: CaseContextText.text("slice.ui.issued", "Issued and recorded: %@"), url.lastPathComponent)
            } catch {
                show(error)
            }
        }
    }

    /// Form standards §A1 — another file of an issue already made: the person picks the issued file (checked against its
    /// receipt), then where to save the copy; the copy is recorded as a copy of that issue.
    private func saveVerifiedCopy(_ outputID: UUID) {
        guard let store else { return }
        #if os(macOS)
        let open = NSOpenPanel()
        open.message = CaseContextText.text("slice.ui.verifiedCopy.pick", "Choose the file that was issued.")
        open.canChooseDirectories = false; open.allowsMultipleSelection = false
        guard open.runModal() == .OK, let original = open.url else { return }
        let panel = NSSavePanel.makeForSaving()
        panel.nameFieldStringValue = original.lastPathComponent
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let actor = actor
        busy = true
        Task {
            defer { busy = false }
            do {
                let scoped = original.startAccessingSecurityScopedResource()
                defer { if scoped { original.stopAccessingSecurityScopedResource() } }
                let bytes = try Data(contentsOf: original)
                _ = try await store.saveVerifiedCopy(outputID: outputID, original: bytes, to: url, actor: actor)
                refusal = nil
                message = String(format: CaseContextText.text("slice.ui.verifiedCopy.saved", "Verified against the receipt and saved as a copy of the issue: %@"), url.lastPathComponent)
            } catch {
                show(error)
            }
        }
        #endif
    }
}

// MARK: - Entry points

/// "Case work" in a studio's header: opens the slice's screen for a chosen open case, starting from this draft when it
/// is new there.
struct PersonaSliceLaunchMenu: View {
    @Environment(AppState.self) private var appState
    let prior: PersonaSlicePrior
    /// CS5 follow-up — the case the studio draft is bound to (StudioStorage.caseOf): the menu then offers only that case's
    /// work, never another case's. Nil (a new draft, the studio's list screen): every open case.
    var boundCaseID: UUID? = nil
    @State private var choices: [StudioCaseChoice] = []

    /// The cases the menu offers: only the bound case when the draft is bound to one that is open; else every open case.
    static func offered(_ all: [StudioCaseChoice], boundCaseID: UUID?) -> [StudioCaseChoice] {
        guard let boundCaseID else { return all }
        return all.filter { $0.id == boundCaseID }
    }
    @State private var chosen: StudioCaseChoice?

    var body: some View {
        Menu {
            if choices.isEmpty && boundCaseID != nil {
                Text(CaseContextText.text("slice.ui.boundNotOpen", "This draft's case is not open — reopen it in Cases"))
            } else if choices.isEmpty {
                Text(CaseContextText.text("slice.ui.noCases", "No open cases — start one in Cases"))
            } else {
                Section(CaseContextText.text("slice.ui.forCase", "Open the case's work for")) {
                    ForEach(choices) { c in Button(c.title) { chosen = c } }
                }
            }
        } label: {
            Label(prior.slice.title, systemImage: prior.slice.systemImage)
        }
        .controlSize(.small)
        .fixedSize()
        .help(CaseContextText.text("slice.ui.launch.help", "The case's own working record: saved with the case, decided under its roles and issued through the output dialog."))
        .task(id: boundCaseID) { choices = Self.offered(await appState.studioCaseChoices(), boundCaseID: boundCaseID) }
        .sheet(item: $chosen) { c in
            PersonaSliceSheet(caseID: c.id, slice: prior.slice, prior: prior) { chosen = nil }.environment(appState)
        }
    }
}
