//
//  CaseProcedureViews.swift
//  Kalsmritikosh
//
//  CS4 (owner instructions 2026-12-10, Language and Country §2–§4; Deep Engineering §4) — the screens of a case's procedure:
//    • CaseProcedureLine — under the case's context line: the pack, edition, status, scope and deviations, or "General
//      workflow — no country-specific procedure for <country> / <assignment>" with the reason; "Procedure…" opens the panel.
//    • CaseProcedurePanel — the pack's rules by class (official requirement, office convention, optional convenience); a
//      cross-border overlap's decision; Pilot A's matter references, hearings, orders and the three kinds of date; Pilot B's
//      enquiry register (actions raised, allocated, returned, reviewed), dispositions, reopenings and the decision log.
//      Under the general workflow the limitation is shown first and work is recorded only once acknowledged.
//  Every label is a pack or catalogue string; stored values are ids and the words the person typed.
//

import SwiftUI
import os
#if os(macOS)
import AppKit
#endif

// MARK: - The line on each case

struct CaseProcedureLine: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    /// CS6 (Deep Engineering §8.1) — beside the case's context line, which already names the procedure: the icon, any decision
    /// needed and "Procedure…"; the whole statement is in the help and read by VoiceOver.
    var compact = false
    /// Case toolbar 2026-12-20 — on the Mac case window "Procedure…" is an item of the case header's Case menu; the line
    /// keeps the procedure's icon (its statement in the help and for VoiceOver) and any "Decision needed".
    var showsOpenButton = true
    @State private var state: CaseProcedureState?
    @State private var showPanel = false

    private var revision: Int { CaseContextBook.shared.resolution(for: caseID)?.revision ?? -1 }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: state?.resolution.isGeneral == false ? "building.columns" : "list.bullet.rectangle")
                .foregroundStyle(.secondary).accessibilityHidden(true)
                .help(state?.statement ?? "")
            if !compact {
                Text(state?.statement ?? CaseContextText.text("procedure.reading", "Reading the case's procedure…"))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2).truncationMode(.tail)
                    .help(state?.statement ?? "")
            }
            if let s = state, !s.resolution.undecidedOverlaps.isEmpty {
                Text(CaseContextText.text("procedure.overlap.badge", "Decision needed")).font(.caption.bold()).foregroundStyle(.orange)
            }
            if showsOpenButton {
                Button(CaseContextText.text("procedure.open", "Procedure…")) { showPanel = true }
                    .buttonStyle(.platformLink).font(.caption).fixedSize()
                    .help(compact ? (state?.statement ?? "") : CaseContextText.text("procedure.open.help", "The case's procedure: its rules, and the records and dates it keeps."))
                    .accessibilityIdentifier("caseProcedure.open")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(CaseContextText.text("procedure.gate.a11y", "Procedure: %@").replacingOccurrences(of: "%@", with: state?.statement ?? ""))
        .task(id: "\(caseID.uuidString)#\(revision)") { await load() }
        .sheet(isPresented: $showPanel, onDismiss: { Task { await load() } }) {
            CaseProcedurePanel(caseID: caseID) { showPanel = false }.environment(appState)
        }
    }

    private func load() async {
        guard let procedures = appState.caseProcedures else { return }
        do { state = try await procedures.state(caseID: caseID) } catch {
            KalsmritikoshLog.app.error("Case procedure line not read: \(error.localizedDescription, privacy: .public)")
        }
    }
}

// MARK: - The panel

struct CaseProcedurePanel: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let done: () -> Void

    @State private var state: CaseProcedureState?
    @State private var records: [CaseProcedureRecord] = []
    @State private var dates: [CaseProcedureDate] = []
    @State private var register: [CaseEnquiry] = []
    @State private var message: String?
    @State private var notice: String?
    @State private var acknowledged = false
    // Forms.
    @State private var refField = "cnr"
    @State private var refValue = ""
    @State private var hearingDate = Date()
    @State private var dateText = ""
    @State private var dateSource = ""
    @State private var hearingPurpose = ""
    @State private var orderSummary = ""
    @State private var reminderDays = 30
    @State private var correctDate = Date()
    @State private var correctBasis = ""
    @State private var correctReason = ""
    @State private var confirmDate = Date()
    @State private var confirmAuthority = ""
    @State private var overlapChoice = ProcedureOverlapChoice.followPrimaryPack
    @State private var overlapReason = ""
    @State private var question = ""
    @State private var why = ""
    @State private var competing = ""
    /// CS5 follow-up — never this Mac's account name: the case's recorded owner, else the name the person set in Settings,
    /// else empty for the person to fill in (`defaultResponsible`).
    @State private var responsible = ""
    /// The name "Responsible person" starts with, when given (the off-screen pictures act as the case lead, never as this Mac's account).
    var startingResponsible: String? = nil

    /// The "Responsible person" a new enquiry starts with: the case's recorded owner (investigator), else the name the
    /// person set themselves (InvestigatorProfile.storedName), else nothing — never the system account name.
    static func defaultResponsible(caseOwner: String?, profileName: String?) -> String {
        let owner = caseOwner?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !owner.isEmpty { return owner }
        return profileName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
    @State private var actionTitle: [UUID: String] = [:]
    @State private var allocateTo: [UUID: String] = [:]
    @State private var returnSummary: [UUID: String] = [:]
    @State private var returnOutcome: [UUID: CaseResultOutcomeKind] = [:]
    @State private var reviewNote: [UUID: String] = [:]
    @State private var dispositionOutcome = CaseEnquiryOutcome.unresolved
    @State private var dispositionRationale = ""
    @State private var dispositionReviewed = ""
    @State private var dispositionSource = ""
    // Form standards §B1 — an internal investigation's remedial owner and follow-up; an annex reference to find.
    @State private var dispositionOwner = ""
    @State private var dispositionFollowUp = ""
    @State private var referenceQuery = ""
    @State private var foundReference: UUID?
    @State private var decisionText = ""
    @State private var decisionReason = ""
    // CS5b — a reason asked for, not a fixed one (withdraw a record, reopen an enquiry).
    @State private var asking: ReasonAsk?
    @State private var askedReason = ""
    // CS5b — the pack's documents, issued through the output dialog.
    @State private var issueRequest: CaseIssueRequest?
    @State private var issueFormat: CaseIssuedFormat = .docx
    // CS5b — the investigator's slice: an enquiry from a contradiction, a request with its expected items.
    @State private var contradictions: [CaseContradictionItem] = []
    @State private var fromContradiction: UUID?
    @State private var requests: [EvidenceRequest] = []
    @State private var linkChoice: [UUID: UUID] = [:]
    @State private var newRequest: [UUID: String] = [:]
    @State private var newCustodian: [UUID: String] = [:]
    @State private var newItems: [UUID: String] = [:]

    /// What a reason is being asked for.
    struct ReasonAsk: Identifiable {
        enum Kind { case withdraw, reopen }
        let id: UUID
        let kind: Kind
    }

    private var actor: String { InvestigatorProfile.name }
    private var service: CaseProcedureService? { appState.caseProcedures }
    private var packID: String? { state?.resolution.pack?.packID }
    private var assignment: String? { state?.context.context?.assignmentID }
    private var isCourtMatter: Bool { packID == ProcedurePacksBundled.indiaCourtLinkedID || (packID == nil && assignment == "lawyer.litigation") }
    private var isInvestigation: Bool { packID == ProcedurePacksBundled.englandWalesID || (packID == nil && (assignment?.hasPrefix("investigator.") ?? false)) }
    private var general: Bool { state?.resolution.isGeneral ?? true }
    private var spec: ProcedureAssignmentSpec? {
        state?.resolution.spec ?? (isCourtMatter ? ProcedurePacksBundled.indiaCourtLinkedMatter.spec("lawyer.litigation") : nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(CaseContextText.text("procedure.panel.title", "The case's procedure")).font(.title3.bold()).padding([.top, .horizontal], 20)
            Form {
                if let s = state {
                    Section { Text(s.statement).font(.callout).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("caseProcedure.statement") }
                    if !s.resolution.undecidedOverlaps.isEmpty { overlapSection(s) }
                    if let pack = s.resolution.pack { rulesSection(pack) }
                    if general && (isCourtMatter || isInvestigation) {
                        Section(CaseContextText.text("procedure.general.ack.title", "General work only")) {
                            Toggle(CaseContextText.text("procedure.general.ack", "I have read the limitation above; record what I add as general work, without the procedure's rules or calculated dates."),
                                   isOn: $acknowledged)
                                .accessibilityIdentifier("caseProcedure.acknowledge")
                        }
                    }
                    if isCourtMatter { referencesSection; courtSection }
                    if isInvestigation { enquirySection; decisionSection }
                    if !offered.isEmpty { outputsSection }
                } else {
                    Text(CaseContextText.text("procedure.reading", "Reading the case's procedure…")).foregroundStyle(.secondary)
                }
                if let notice { Text(notice).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                if let message { Text(message).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            }
            .formStyle(.grouped)
            HStack { Spacer(); Button(CaseContextText.text("procedure.done", "Done")) { done() }.keyboardShortcut(.defaultAction) }.padding(20)
        }
        .platformFrame(minWidth: 640, idealWidth: 720, minHeight: 640, idealHeight: 760)
        .task {
            if let startingResponsible { responsible = startingResponsible } else if responsible.isEmpty {
                var owner: String?
                if let files = appState.caseFiles {
                    do { owner = try await files.file.profile(caseID: caseID).owner } catch {
                        KalsmritikoshLog.app.error("Case owner not read for the procedure panel: \(error.localizedDescription, privacy: .public)")
                    }
                }
                responsible = Self.defaultResponsible(caseOwner: owner, profileName: InvestigatorProfile.storedName)
            }
            await load()
        }
        .sheet(item: $asking) { ask in reasonSheet(ask) }
        .sheet(item: $issueRequest) { request in
            CaseIssueSheet(request: request, caseID: caseID, onIssue: { choice in issueRequest = nil; issue(request.deliverable.templateID, choice) },
                           onCancel: { issueRequest = nil })
                .environment(appState)
        }
    }

    // MARK: CS5b — reasons, the pack's documents

    private func reasonSheet(_ ask: ReasonAsk) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ask.kind == .withdraw ? CaseContextText.text("procedure.withdraw.title", "Withdraw this record")
                                       : CaseContextText.text("procedure.ew.reopen.title", "Reopen this enquiry"))
                .font(.headline)
            Text(ask.kind == .withdraw ? CaseContextText.text("procedure.withdraw.explain", "The record stays in the case's history, marked withdrawn with your reason.")
                                       : CaseContextText.text("procedure.ew.reopen.explain", "The earlier disposition and any report already issued keep their versions; the reopening is recorded with your reason."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField(ask.kind == .withdraw ? CaseContextText.text("procedure.withdraw.reasonField", "Why (for example: entered by mistake)")
                                            : CaseContextText.text("procedure.ew.reopen.reasonField", "Why (for example: a new statement)"), text: $askedReason)
                .accessibilityIdentifier("caseProcedure.reason")
            HStack {
                Spacer()
                Button(CaseContextText.text("issue.dialog.cancel", "Cancel")) { asking = nil }.keyboardShortcut(.cancelAction)
                Button(ask.kind == .withdraw ? CaseContextText.text("procedure.withdraw.confirm", "Withdraw")
                                             : CaseContextText.text("procedure.ew.reopen", "Reopen enquiry")) {
                    let why = askedReason, id = ask.id
                    asking = nil
                    if ask.kind == .withdraw {
                        run { try await $0.withdraw(caseID: caseID, recordID: id, reason: why, actor: actor) }
                    } else {
                        run { _ = try await $0.reopenEnquiry(caseID: caseID, enquiryID: id, reason: why, actor: actor) }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(reason: askedReason.trimmingCharacters(in: .whitespaces).isEmpty ? CaseContextText.text("procedure.reason.needed", "Say why.") : nil)
                .accessibilityIdentifier("caseProcedure.reason.confirm")
            }
        }
        .padding(16)
        .platformFrame(width: 440)
    }

    private func ask(_ kind: ReasonAsk.Kind, _ id: UUID) {
        askedReason = ""
        asking = ReasonAsk(id: id, kind: kind)
    }

    /// The documents the case's pinned pack declares (none on the general workflow).
    private var offered: [ProcedureOutputTemplate] { state?.resolution.spec?.outputs ?? [] }

    private var outputsSection: some View {
        Section(CaseContextText.text("procedure.outputs.title", "Documents of this procedure")) {
            ForEach(offered) { t in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.label.text).font(.callout)
                        Text(verbatim: "\(t.id) · v\(t.version)").font(.caption2).foregroundStyle(.secondary)  // l10n-exempt: template identifier and version
                    }
                    Spacer()
                    Menu(CaseContextText.text("slice.ui.issue", "Issue…")) {
                        Button { askIssue(t, .docx) } label: { Text(verbatim: "Word") }  // l10n-exempt: file format name
                        Button { askIssue(t, .pdf) } label: { Text(verbatim: "PDF") }  // l10n-exempt: file format name
                    }
                    .fixedSize()
                    .accessibilityIdentifier("caseProcedure.issue.\(t.id)")
                }
            }
            Text(CaseContextText.text("procedure.outputs.note", "Each is drawn from what the case records now, with the recipient, language and paper you choose, and recorded with its template and the pack's edition."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func askIssue(_ t: ProcedureOutputTemplate, _ format: CaseIssuedFormat) {
        issueFormat = format
        issueRequest = CaseIssueRequest(format: format == .pdf ? .pdf : .docx, name: t.label.text,
                                        deliverable: CaseDeliverable(templateID: t.id, version: t.version), render: { _ in "" })
    }

    private func issue(_ templateID: String, _ choice: CaseIssuanceChoice) {
        #if os(macOS)
        guard let out = appState.procedureOutputs, let t = offered.first(where: { $0.id == templateID }) else { return }
        let format = issueFormat
        let panel = NSSavePanel.makeForSaving()
        panel.nameFieldStringValue = "\(t.label.text.replacingOccurrences(of: "/", with: "-")).\(format.rawValue)"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }   // cancelled: nothing written, nothing recorded
        Task {
            do {
                let receipt = try await out.issue(caseID: caseID, templateID: templateID, format: format, choice: choice, interface: InterfaceLanguage.running,
                                                  exportPreference: InterfaceLanguage.exportLanguage(), actor: actor, to: url)
                notice = receipt.summary
                message = receipt.status == .written ? nil : receipt.summary
            } catch {
                KalsmritikoshLog.app.error("Procedure document not issued: \(error.localizedDescription, privacy: .public)")
                message = error.localizedDescription
            }
        }
        #endif
    }

    // MARK: Sections

    private func rulesSection(_ pack: ProcedurePack) -> some View {
        Section(CaseContextText.text("procedure.rules.title", "Rules of this procedure")) {
            ForEach(ProcedureRuleClass.allCases, id: \.self) { c in
                let rules = pack.rules(for: assignment).filter { $0.ruleClass == c }
                if !rules.isEmpty {
                    Text(c.label).font(.headline)
                    ForEach(rules) { r in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.text.text).font(.callout)
                            Text(CaseContextText.text("procedure.rule.meta", "Authority: %1$@ · Effect: %2$@ · Exceptions: %3$@")
                                .replacingOccurrences(of: "%1$@", with: r.authority.text).replacingOccurrences(of: "%2$@", with: r.effect.text)
                                .replacingOccurrences(of: "%3$@", with: r.exceptionPolicy.text))
                                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            ForEach(pack.sources) { src in
                if let u = src.url.flatMap(URL.init(string:)) { Link(src.title, destination: u).font(.caption) } else { Text(src.title).font(.caption) }
            }
        }
    }

    private func overlapSection(_ s: CaseProcedureState) -> some View {
        Section(CaseContextText.text("procedure.overlap.title", "Obligations in several places — your decision")) {
            ForEach(s.resolution.undecidedOverlaps, id: \.self) { o in
                Text(CaseContextText.text("procedure.overlap.item", "Not covered by the primary procedure: %@").replacingOccurrences(of: "%@", with: o.jurisdiction)).font(.callout)
            }
            Picker(CaseContextText.text("procedure.overlap.choice", "How to proceed"), selection: $overlapChoice) {
                ForEach(ProcedureOverlapChoice.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.platformRadioGroup)
            TextField(CaseContextText.text("procedure.field.reasonRequired", "Reason (required)"), text: $overlapReason)
            Button(CaseContextText.text("procedure.overlap.record", "Record the decision")) {
                run { try await $0.decideOverlap(caseID: caseID, choice: overlapChoice, reason: overlapReason, actor: actor) }
            }
            .disabled(reason: overlapReason.trimmingCharacters(in: .whitespaces).isEmpty ? CaseContextText.text("procedure.reason.needed", "Say why.") : nil)
            .accessibilityIdentifier("caseProcedure.overlap.record")
        }
    }

    private var referencesSection: some View {
        Section(CaseContextText.text("procedure.in.refs.title", "Matter references")) {
            ForEach(records.filter { $0.kind == "matterReference" }) { r in
                HStack {
                    Text(spec?.field(r.field("field") ?? "")?.label.text ?? (r.field("field") ?? "")).foregroundStyle(.secondary)
                    Text(verbatim: r.field("value") ?? "")
                    if r.field("formatHint") == "unexpectedShape" {
                        Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                            .help(spec?.field("cnr")?.validation?.message.text ?? "")
                            .accessibilityLabel(spec?.field("cnr")?.validation?.message.text ?? "")
                    }
                    Spacer()
                    Button(CaseContextText.text("procedure.withdraw", "Withdraw…")) { ask(.withdraw, r.id) }
                    .buttonStyle(.platformLink)
                    .accessibilityIdentifier("caseProcedure.withdraw")
                }
            }
            HStack {
                Picker(CaseContextText.text("procedure.in.refs.kind", "Reference"), selection: $refField) {
                    ForEach((spec?.fields ?? []).filter { $0.id != "forum" }) { Text($0.label.text).tag($0.id) }
                }
                .frame(maxWidth: 260)
                TextField(CaseContextText.text("procedure.in.refs.value", "As the court gives it"), text: $refValue)
                Button(CaseContextText.text("procedure.add", "Add")) {
                    let field = refField, value = refValue
                    run { svc in
                        let r = try await svc.addMatterReference(caseID: caseID, field: field, value: value, acknowledgedGeneral: acknowledged, actor: actor)
                        await MainActor.run { notice = r.formatHint; refValue = "" }
                    }
                }
                .disabled(reason: refValue.trimmingCharacters(in: .whitespaces).isEmpty ? CaseContextText.text("procedure.value.needed", "Type the reference.") : nil)
                .accessibilityIdentifier("caseProcedure.reference.add")
            }
        }
    }

    private var courtSection: some View {
        Section(CaseContextText.text("procedure.in.court.title", "Hearings, orders and dates")) {
            ForEach(records.filter { $0.kind == "hearing" || $0.kind == "order" }) { r in recordRow(r) }
            DatePicker(CaseContextText.text("procedure.in.date", "Date"), selection: $hearingDate, displayedComponents: .date)
            TextField(CaseContextText.text("procedure.in.dateText", "The date as written (optional)"), text: $dateText)
            TextField(CaseContextText.text("procedure.in.source", "Where the date is said (required)"), text: $dateSource)
            HStack {
                TextField(CaseContextText.text("procedure.in.purpose", "Hearing purpose"), text: $hearingPurpose)
                Button(CaseContextText.text("procedure.in.addHearing", "Add hearing")) {
                    let d = hearingDate, t = dateText, src = dateSource, p = hearingPurpose
                    run { _ = try await $0.addHearing(caseID: caseID, date: d, dateText: t, source: src, purpose: p, acknowledgedGeneral: acknowledged, actor: actor) }
                }
                .disabled(reason: dateSource.trimmingCharacters(in: .whitespaces).isEmpty ? CaseContextText.text("procedure.source.needed", "Say where the date is said.") : nil)
                .accessibilityIdentifier("caseProcedure.hearing.add")
            }
            HStack {
                TextField(CaseContextText.text("procedure.in.orderSummary", "What the order says"), text: $orderSummary)
                Button(CaseContextText.text("procedure.in.addOrder", "Add order")) {
                    let d = hearingDate, t = dateText, src = dateSource, sum = orderSummary
                    run { _ = try await $0.addOrder(caseID: caseID, orderDate: d, dateText: t, source: src, summary: sum, acknowledgedGeneral: acknowledged, actor: actor) }
                }
                .disabled(reason: dateSource.trimmingCharacters(in: .whitespaces).isEmpty || orderSummary.trimmingCharacters(in: .whitespaces).isEmpty
                          ? CaseContextText.text("procedure.order.needed", "Give the order's words and where its date is said.") : nil)
                .accessibilityIdentifier("caseProcedure.order.add")
            }
        }
    }

    @ViewBuilder
    private func recordRow(_ r: CaseProcedureRecord) -> some View {
        let own = dates.filter { $0.subjectID == r.id }
        let supplied = own.filter { $0.kind == .supplied }
        let calc = own.filter { $0.kind == .calculated }
        let corrected = Set(calc.compactMap(\.correctsID))
        let current = calc.last { !corrected.contains($0.id) }
        let confirmed = own.filter { $0.kind == .confirmed }
        VStack(alignment: .leading, spacing: 4) {
            Text(r.kind == "hearing" ? CaseContextText.text("procedure.in.hearing", "Hearing — %@").replacingOccurrences(of: "%@", with: r.field("purpose") ?? "")
                                      : CaseContextText.text("procedure.in.order", "Order — %@").replacingOccurrences(of: "%@", with: r.field("summary") ?? ""))
                .font(.callout.bold())
            ForEach(supplied) { d in dateLine(CaseProcedureDateKind.supplied.label, d.date, (d.dateText.map { "“\($0)” · " } ?? "") + (d.sourceRef ?? "")) }
            if let c = current {
                dateLine(CaseProcedureDateKind.calculated.label, c.date, (c.basisText ?? "") + (c.reason.map { " — " + $0 } ?? ""))
                if calc.count > 1 {
                    Text(CaseContextText.text("procedure.in.corrections", "Earlier reminders kept: %@").replacingOccurrences(of: "%@", with: "\(calc.count - 1)")).font(.caption2).foregroundStyle(.secondary)
                }
            }
            ForEach(confirmed) { d in
                dateLine(CaseProcedureDateKind.confirmed.label, d.date, CaseContextText.text("procedure.in.confirmedBy", "by %1$@ under %2$@")
                    .replacingOccurrences(of: "%1$@", with: d.confirmedBy ?? "").replacingOccurrences(of: "%2$@", with: d.authority ?? ""))
            }
            if r.kind == "order" {
                HStack {
                    if !general {
                        Stepper(CaseContextText.text("procedure.in.days", "%@ days").replacingOccurrences(of: "%@", with: "\(reminderDays)"), value: $reminderDays, in: 1...3650).frame(maxWidth: 160)
                        Button(CaseContextText.text("procedure.in.calc", "Calculate reminder")) {
                            let days = reminderDays
                            run { _ = try await $0.calculateReminder(caseID: caseID, orderID: r.id, days: days, actor: actor) }
                        }
                    }
                }
                if let c = current {
                    HStack {
                        DatePicker(CaseContextText.text("procedure.in.correctTo", "Correct to"), selection: $correctDate, displayedComponents: .date).frame(maxWidth: 220)
                        TextField(CaseContextText.text("procedure.in.correctBasis", "Basis"), text: $correctBasis)
                        TextField(CaseContextText.text("procedure.field.reasonRequired", "Reason (required)"), text: $correctReason)
                        Button(CaseContextText.text("procedure.in.correct", "Correct")) {
                            let d = correctDate, b = correctBasis, why = correctReason
                            run { _ = try await $0.correctReminder(caseID: caseID, reminderID: c.id, to: d, basis: b, reason: why, actor: actor) }
                        }
                        .disabled(reason: correctReason.trimmingCharacters(in: .whitespaces).isEmpty ? CaseContextText.text("procedure.reason.needed", "Say why.") : nil)
                    }
                }
                HStack {
                    DatePicker(CaseContextText.text("procedure.in.deadline", "Deadline"), selection: $confirmDate, displayedComponents: .date).frame(maxWidth: 220)
                    TextField(CaseContextText.text("procedure.in.authority", "Authority (the order or the law)"), text: $confirmAuthority)
                    Button(CaseContextText.text("procedure.in.confirm", "Confirm deadline")) {
                        let d = confirmDate, a = confirmAuthority
                        run { _ = try await $0.confirmDeadline(caseID: caseID, subjectID: r.id, date: d, authority: a, acknowledgedGeneral: acknowledged, actor: actor) }
                    }
                    .disabled(reason: confirmAuthority.trimmingCharacters(in: .whitespaces).isEmpty ? CaseContextText.text("procedure.authority.needed", "Name the authority.") : nil)
                    .help(CaseContextText.text("procedure.in.confirm.help", "Only a person confirms a deadline. Your name is recorded with it."))
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func dateLine(_ kind: String, _ date: Date, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(kind).font(.caption.bold()).frame(width: 150, alignment: .leading)
            Text(date, format: .dateTime.day().month().year()).font(.caption)
            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .accessibilityElement(children: .combine)
    }

    private var enquirySection: some View {
        Section(spec?.primaryScreenLabel.text ?? CaseContextText.text("procedure.ew.screen", "Investigation plan — enquiries and actions")) {
            if !register.isEmpty { referenceFinder }
            ForEach(register) { e in enquiryRow(e) }
            if register.isEmpty { Text(CaseContextText.text("procedure.ew.empty", "No enquiry yet. Open a line of enquiry to start.")).foregroundStyle(.secondary) }
            // CS5b — open it from a contradiction of the case: both accounts fill the question and the competing account.
            if !contradictions.isEmpty {
                Picker(CaseContextText.text("procedure.ew.fromContradiction", "From a contradiction"), selection: $fromContradiction) {
                    Text(CaseContextText.text("procedure.ew.fromNothing", "None — a new question")).tag(UUID?.none)
                    ForEach(contradictions, id: \.contradiction.id) { c in
                        Text(c.contradiction.description.isEmpty ? c.contradiction.claimA : c.contradiction.description).lineLimit(1).tag(UUID?.some(c.contradiction.id))
                    }
                }
                .onChange(of: fromContradiction) { _, id in prefill(from: id) }
                .accessibilityIdentifier("caseProcedure.fromContradiction")
            }
            TextField(CaseContextText.text("procedure.ew.field.question", "Question"), text: $question)
            TextField(CaseContextText.text("procedure.ew.field.why", "Why it matters"), text: $why)
            TextField(CaseContextText.text("procedure.ew.field.competing", "Competing account"), text: $competing)
            HStack {
                TextField(CaseContextText.text("procedure.ew.field.responsible", "Responsible person"), text: $responsible)
                Button(CaseContextText.text("procedure.ew.open", "Open a line of enquiry")) {
                    let q = question, w = why, c = competing, who = responsible, from = fromContradiction
                    run { _ = try await $0.openEnquiry(caseID: caseID, question: q, whyItMatters: w, competingAccount: c, responsible: who, fromContradiction: from,
                                                       acknowledgedGeneral: acknowledged, actor: actor)
                        await MainActor.run { question = ""; why = ""; competing = ""; fromContradiction = nil } }
                }
                .disabled(reason: question.trimmingCharacters(in: .whitespaces).isEmpty || why.trimmingCharacters(in: .whitespaces).isEmpty
                          ? CaseContextText.text("procedure.ew.needed", "Write the question and why it matters.") : nil)
                .accessibilityIdentifier("caseProcedure.enquiry.open")
            }
        }
    }

    /// Form standards §B1 — from a reference printed in the register's annex (ENQ-…, ACT-…) back to its row here.
    private var referenceFinder: some View {
        HStack {
            TextField(CaseContextText.text("procedure.ew.ref.field", "Reference from the register (ENQ-… or ACT-…)"), text: $referenceQuery)
                .accessibilityIdentifier("caseProcedure.reference")
            Button(CaseContextText.text("procedure.ew.ref.find", "Find")) { findReference() }
                .disabled(reason: referenceQuery.trimmingCharacters(in: .whitespaces).isEmpty ? CaseContextText.text("procedure.ew.ref.needed", "Type a reference.") : nil)
        }
    }

    private func findReference() {
        let q = referenceQuery
        run { svc in
            let hit = try await svc.resolveReference(caseID: caseID, reference: q)
            await MainActor.run {
                foundReference = hit.map { $0.actionID ?? $0.enquiryID }
                if hit == nil { notice = CaseContextText.text("procedure.ew.ref.none", "No enquiry or action of this case has that reference.") }
            }
        }
    }

    private func isFound(_ id: UUID) -> Bool { foundReference == id }

    private var isInternal: Bool { state?.context.context?.assignmentID == "investigator.internal" }

    @ViewBuilder
    private func enquiryRow(_ e: CaseEnquiry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(e.reference).font(.caption.monospaced()).foregroundStyle(.secondary)
                Text(e.question).font(.callout.bold())
                Spacer()
                Text(e.isOpen ? CaseContextText.text("procedure.ew.open.state", "Open") : CaseContextText.text("procedure.ew.closed.state", "Disposition recorded"))
                    .font(.caption).foregroundStyle(e.isOpen ? .orange : .green)
            }
            if records.contains(where: { $0.kind == "enquiry" && $0.subjectID == e.id && $0.field("fromContradiction") != nil }) {
                Label(CaseContextText.text("procedure.ew.raisedFromContradiction", "Opened from a contradiction in the case"), systemImage: "arrow.triangle.branch")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(CaseContextText.text("procedure.ew.meta", "Why: %1$@ · Responsible: %2$@ · Open actions: %3$@")
                .replacingOccurrences(of: "%1$@", with: e.whyItMatters).replacingOccurrences(of: "%2$@", with: e.responsible ?? "—")
                .replacingOccurrences(of: "%3$@", with: "\(e.openActionCount)"))
                .font(.caption).foregroundStyle(.secondary)
            ForEach(e.actions) { a in actionRow(a) }
            if e.isOpen {
                HStack {
                    TextField(CaseContextText.text("procedure.ew.actionTitle", "New action"), text: Binding(get: { actionTitle[e.id] ?? "" }, set: { actionTitle[e.id] = $0 }))
                    Button(CaseContextText.text("procedure.ew.raise", "Raise action")) {
                        let t = actionTitle[e.id] ?? ""
                        run { _ = try await $0.raiseAction(caseID: caseID, enquiryID: e.id, title: t, purpose: e.question,
                                                           expectedResult: CaseContextText.text("procedure.ew.expected", "A result with the material examined"), actor: actor)
                            await MainActor.run { actionTitle[e.id] = "" } }
                    }
                    .disabled(reason: (actionTitle[e.id] ?? "").trimmingCharacters(in: .whitespaces).isEmpty ? CaseContextText.text("procedure.ew.title.needed", "Name the action.") : nil)
                }
                DisclosureGroup(CaseContextText.text("procedure.ew.dispose", "Record the disposition")) {
                    Picker(CaseContextText.text("procedure.ew.outcome", "Outcome"), selection: $dispositionOutcome) {
                        ForEach(CaseEnquiryOutcome.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    TextField(CaseContextText.text("procedure.ew.field.rationale", "The rationale"), text: $dispositionRationale)
                    TextField(CaseContextText.text("procedure.ew.field.reviewed", "The material reviewed"), text: $dispositionReviewed)
                    TextField(CaseContextText.text("procedure.ew.field.source", "Source of a decision made elsewhere (when you record someone else's decision)"), text: $dispositionSource)
                    if isInternal {
                        TextField(CaseContextText.text("procedure.ew.field.owner", "Remedial owner"), text: $dispositionOwner)
                        TextField(CaseContextText.text("procedure.ew.field.followUp", "Follow-up"), text: $dispositionFollowUp)
                    }
                    Button(CaseContextText.text("procedure.ew.dispose.record", "Record disposition")) {
                        let o = dispositionOutcome, ra = dispositionRationale, rv = dispositionReviewed, src = dispositionSource
                        let owner = dispositionOwner, follow = dispositionFollowUp
                        run { _ = try await $0.recordDisposition(caseID: caseID, enquiryID: e.id, outcome: o, rationale: ra, materialReviewed: rv, decisionSource: src,
                                                                 remedialOwner: owner, followUp: follow, actor: actor) }
                    }
                    .accessibilityIdentifier("caseProcedure.enquiry.dispose")
                }
            } else {
                if let d = e.disposition {
                    Text(CaseContextText.text("procedure.ew.disposition", "%1$@ — decided by %2$@, recorded by %3$@: %4$@")
                        .replacingOccurrences(of: "%1$@", with: CaseEnquiryOutcome(rawValue: d.field("outcome") ?? "")?.label ?? "")
                        .replacingOccurrences(of: "%2$@", with: d.decidedBy ?? d.actor).replacingOccurrences(of: "%3$@", with: d.actor)
                        .replacingOccurrences(of: "%4$@", with: d.reason ?? ""))
                        .font(.caption)
                }
                Button(CaseContextText.text("procedure.ew.reopen", "Reopen enquiry") + "…") { ask(.reopen, e.id) }
                    .accessibilityIdentifier("caseProcedure.reopen")
            }
        }
        .padding(.vertical, 4)
        .background(isFound(e.id) ? Color.accentColor.opacity(0.12) : Color.clear)
    }

    @ViewBuilder
    private func actionRow(_ a: CaseEnquiryAction) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Image(systemName: a.isOpen ? "circle" : "checkmark.circle").accessibilityHidden(true)
                Text(a.reference).font(.caption.monospaced()).foregroundStyle(.secondary)
                Text(a.title).font(.callout)
                Text(a.stage.label).font(.caption).foregroundStyle(.secondary)
                if let who = a.assignee { Text(who).font(.caption).foregroundStyle(.secondary) }
            }
            if !a.missingItems.isEmpty {
                Text(CaseContextText.text("procedure.ew.missing", "Still missing from the request: %@").replacingOccurrences(of: "%@", with: a.missingItems.joined(separator: ", ")))
                    .font(.caption).foregroundStyle(.orange)
            }
            if a.isOpen {
                HStack {
                    TextField(CaseContextText.text("procedure.ew.allocate", "Allocate to"), text: Binding(get: { allocateTo[a.id] ?? "" }, set: { allocateTo[a.id] = $0 })).frame(maxWidth: 180)
                    Button(CaseContextText.text("procedure.ew.allocate.do", "Allocate")) {
                        let to = allocateTo[a.id] ?? ""
                        run { try await $0.allocateAction(caseID: caseID, actionID: a.id, to: to, actor: actor) }
                    }
                    .disabled(reason: (allocateTo[a.id] ?? "").trimmingCharacters(in: .whitespaces).isEmpty ? CaseContextText.text("procedure.ew.who", "Name who does it.") : nil)
                }
                requestControls(a)
                HStack {
                    Picker(CaseContextText.text("procedure.ew.result", "Result"), selection: Binding(get: { returnOutcome[a.id] ?? .successful }, set: { returnOutcome[a.id] = $0 })) {
                        ForEach(CaseResultOutcomeKind.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .frame(maxWidth: 220)
                    TextField(CaseContextText.text("procedure.ew.summary", "What came back"), text: Binding(get: { returnSummary[a.id] ?? "" }, set: { returnSummary[a.id] = $0 }))
                    Button(CaseContextText.text("procedure.ew.return", "Return")) {
                        let o = returnOutcome[a.id] ?? .successful, sum = returnSummary[a.id] ?? ""
                        run { _ = try await $0.returnAction(caseID: caseID, actionID: a.id, outcome: o, summary: sum, actor: actor) }
                    }
                    .disabled(reason: (returnSummary[a.id] ?? "").trimmingCharacters(in: .whitespaces).isEmpty ? CaseContextText.text("procedure.ew.summary.needed", "Say what came back.") : nil)
                }
                if a.stage == .returned, let rev = a.latestRevision {
                    HStack {
                        TextField(CaseContextText.text("procedure.ew.reviewNote", "Review note (required)"), text: Binding(get: { reviewNote[a.id] ?? "" }, set: { reviewNote[a.id] = $0 }))
                        Button(CaseContextText.text("procedure.ew.accept", "Accept")) {
                            let n = reviewNote[a.id] ?? ""
                            run { try await $0.reviewReturn(caseID: caseID, actionID: a.id, revision: rev, accept: true, rationale: n, actor: actor) }
                        }
                        Button(CaseContextText.text("procedure.ew.sendBack", "Send back")) {
                            let n = reviewNote[a.id] ?? ""
                            run { try await $0.reviewReturn(caseID: caseID, actionID: a.id, revision: rev, accept: false, rationale: n, actor: actor) }
                        }
                    }
                    .disabled(reason: (reviewNote[a.id] ?? "").trimmingCharacters(in: .whitespaces).isEmpty ? CaseContextText.text("procedure.reason.needed", "Say why.") : nil)
                }
            }
        }
        .padding(.leading, 16)
        .background(isFound(a.id) ? Color.accentColor.opacity(0.12) : Color.clear)
    }

    /// CS5b — the action's request: link one the case already has, or make one with its expected items (the register then
    /// shows the items still missing after a partial return).
    @ViewBuilder
    private func requestControls(_ a: CaseEnquiryAction) -> some View {
        if !a.requestIDs.isEmpty {
            Text(CaseContextText.text("procedure.ew.requests", "Requests: %@").replacingOccurrences(of: "%@", with:
                requests.filter { a.requestIDs.contains($0.id) }.map(\.description).joined(separator: "; ")))
                .font(.caption).foregroundStyle(.secondary)
        }
        DisclosureGroup(CaseContextText.text("procedure.ew.request", "Request a record")) {
            let open = requests.filter { !a.requestIDs.contains($0.id) }
            if !open.isEmpty {
                HStack {
                    Picker(CaseContextText.text("procedure.ew.request.existing", "A request of the case"), selection: Binding(get: { linkChoice[a.id] }, set: { linkChoice[a.id] = $0 })) {
                        Text(CaseContextText.text("slice.ui.choose", "Choose…")).tag(UUID?.none)
                        ForEach(open) { r in Text(r.description).tag(UUID?.some(r.id)) }
                    }
                    Button(CaseContextText.text("procedure.ew.request.link", "Link")) {
                        guard let rid = linkChoice[a.id] else { return }
                        run { try await $0.linkRequest(caseID: caseID, actionID: a.id, requestID: rid, actor: actor) }
                    }
                    .disabled(reason: linkChoice[a.id] == nil ? CaseContextText.text("procedure.ew.request.choose", "Choose the request.") : nil)
                }
            }
            TextField(CaseContextText.text("procedure.ew.request.what", "What is asked for"), text: Binding(get: { newRequest[a.id] ?? "" }, set: { newRequest[a.id] = $0 }))
            TextField(CaseContextText.text("procedure.ew.request.from", "From whom"), text: Binding(get: { newCustodian[a.id] ?? "" }, set: { newCustodian[a.id] = $0 }))
            HStack {
                TextField(CaseContextText.text("procedure.ew.request.items", "Expected items (separated by ;)"), text: Binding(get: { newItems[a.id] ?? "" }, set: { newItems[a.id] = $0 }))
                Button(CaseContextText.text("procedure.ew.request.make", "Request and link")) { makeRequest(for: a.id) }
                    .disabled(reason: (newRequest[a.id] ?? "").trimmingCharacters(in: .whitespaces).isEmpty
                              ? CaseContextText.text("procedure.ew.request.needed", "Say what is asked for.") : nil)
                    .accessibilityIdentifier("caseProcedure.request.make")
            }
        }
        .font(.caption)
    }

    private func makeRequest(for actionID: UUID) {
        guard let analysis = appState.investigationAnalysis else { return }
        let items = (newItems[actionID] ?? "").split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let details = EvidenceRequestDetails(description: newRequest[actionID] ?? "", custodian: CaseFileRepository.blankToNil(newCustodian[actionID]),
                                             items: items.map { EvidenceRequestItemSpec(label: $0) })
        let caseID = caseID, actor = actor
        run { svc in
            let r = try await analysis.createEvidenceRequest(caseID: caseID, details: details, actor: actor, at: Date())
            try await svc.linkRequest(caseID: caseID, actionID: actionID, requestID: r.id, actor: actor)
            await MainActor.run { newRequest[actionID] = nil; newCustodian[actionID] = nil; newItems[actionID] = nil }
        }
    }

    private func prefill(from id: UUID?) {
        guard let id, let c = contradictions.first(where: { $0.contradiction.id == id })?.contradiction else { return }
        if question.trimmingCharacters(in: .whitespaces).isEmpty {
            question = CaseContextText.text("procedure.ew.contradiction.question", "Which account is right: %@").replacingOccurrences(of: "%@", with: c.description.isEmpty ? c.kind.displayName : c.description)
        }
        if why.trimmingCharacters(in: .whitespaces).isEmpty { why = "“\(c.claimA)”" }
        if competing.trimmingCharacters(in: .whitespaces).isEmpty { competing = "“\(c.claimB)”" }
    }

    private var decisionSection: some View {
        Section(CaseContextText.text("procedure.ew.output.log", "Decision log")) {
            ForEach(records.filter { ["decision", "enquiryDisposition", "enquiryReopened", "overlapDecision"].contains($0.kind) }) { r in
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.field("decision") ?? r.reason ?? "").font(.callout)
                    Text(CaseContextText.text("procedure.log.meta", "%1$@ · decided by %2$@ · recorded by %3$@")
                        .replacingOccurrences(of: "%1$@", with: r.recordedAt.formatted(date: .abbreviated, time: .shortened))
                        .replacingOccurrences(of: "%2$@", with: r.decidedBy ?? r.actor).replacingOccurrences(of: "%3$@", with: r.actor)
                        + (r.decisionSource.map { " · " + $0 } ?? ""))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            TextField(CaseContextText.text("procedure.field.decision", "The decision"), text: $decisionText)
            HStack {
                TextField(CaseContextText.text("procedure.field.reasonRequired", "Reason (required)"), text: $decisionReason)
                Button(CaseContextText.text("procedure.log.add", "Add to the decision log")) {
                    let d = decisionText, r = decisionReason
                    run { _ = try await $0.recordDecision(caseID: caseID, decision: d, reason: r, actor: actor)
                        await MainActor.run { decisionText = ""; decisionReason = "" } }
                }
                .disabled(reason: decisionText.trimmingCharacters(in: .whitespaces).isEmpty || decisionReason.trimmingCharacters(in: .whitespaces).isEmpty
                          ? CaseContextText.text("procedure.log.needed", "Write the decision and its reason.") : nil)
            }
        }
    }

    // MARK: Loading and acting

    private func load() async {
        guard let service else { return }
        do {
            state = try await service.state(caseID: caseID)
            records = try await service.activeRecords(caseID: caseID)
            dates = try await service.dates(caseID: caseID)
            register = try await service.register(caseID: caseID)
            if isInvestigation {
                if let analysis = appState.investigationAnalysis { requests = try await analysis.requests(caseID: caseID) }
                if let gaps = appState.investigationContradictionGap { contradictions = try await gaps.contradictions(caseID: caseID, limit: 200) }
            }
        } catch {
            KalsmritikoshLog.app.error("Case procedure not read: \(error.localizedDescription, privacy: .public)")
            message = error.localizedDescription
        }
    }

    private func run(_ body: @escaping @Sendable (CaseProcedureService) async throws -> Void) {
        guard let service else { return }
        Task {
            do { try await body(service); message = nil } catch {
                KalsmritikoshLog.app.error("Case procedure action not recorded: \(error.localizedDescription, privacy: .public)")
                message = error.localizedDescription
            }
            await load()
        }
    }
}

// MARK: - New case and change: the procedure that will apply

/// Shown in the context fields: the pack that applies (or the general workflow and why), and the subdivision picker when
/// the pack needs one. The proposal is kept pinned to the pack's edition.
struct CaseProcedureFieldsNote: View {
    @Binding var proposal: CaseContextProposal

    private var resolution: ProcedureResolution { ProcedureLoader.resolve(proposal, overlapDecision: .followPrimaryPack) }
    private var needed: (kind: String, offered: [String])? {
        var q = proposal; q.packID = nil; q.packVersion = nil
        if case .general(.jurisdictionNeeded(_, let kind, let offered)) = ProcedureLoader.resolve(q, overlapDecision: .followPrimaryPack) { return (kind, offered) }
        if case .general(.outOfScope(let id, _)) = ProcedureLoader.resolve(q, overlapDecision: .followPrimaryPack),
           let p = ProcedurePackLibrary.bundled.versions(id).first { return (p.scope.requires ?? "subdivision", p.scope.offered) }
        if let p = ProcedurePackLibrary.bundled.candidates(country: proposal.country, assignmentID: proposal.assignmentID).first, !p.scope.subdivisions.isEmpty {
            return (p.scope.requires ?? "subdivision", p.scope.offered)
        }
        return nil
    }
    private var chosenSubdivision: String { proposal.jurisdictions.first { !$0.secondary && $0.id.hasPrefix("iso3166-2:") }?.id.replacingOccurrences(of: "iso3166-2:", with: "") ?? "" }

    var body: some View {
        Group {
            if let n = needed {
                Picker(CaseJurisdictionRef.kindLabel(n.kind), selection: Binding(get: { chosenSubdivision }, set: { setSubdivision($0, kind: n.kind) })) {
                    Text(CaseContextText.text("procedure.subdivision.none", "Choose…")).tag("")
                    ForEach(n.offered, id: \.self) { code in Text(Self.subdivisionName(code)).tag(code) }
                }
                .accessibilityIdentifier("caseContext.subdivision")
            }
            let undecided = !ProcedureLoader.resolve(proposal, overlapDecision: nil).undecidedOverlaps.isEmpty
            Text(CaseProcedureStatement.line(proposal, resolution)
                 + (undecided ? " " + CaseContextText.text("procedure.overlap.later", "You decide how to handle the other places after the case is created.") : ""))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("caseContext.procedure")
        }
        .onChange(of: proposal.country) { _, _ in repin() }
        .onChange(of: proposal.assignmentID) { _, _ in repin() }
        .onChange(of: proposal.jurisdictions) { _, _ in repin() }
        .onAppear { repin() }
    }

    static func subdivisionName(_ code: String) -> String {
        switch code {
        case "GB-ENG": return CaseContextText.text("procedure.sub.GB-ENG", "England")
        case "GB-WLS": return CaseContextText.text("procedure.sub.GB-WLS", "Wales")
        case "GB-SCT": return CaseContextText.text("procedure.sub.GB-SCT", "Scotland")
        case "GB-NIR": return CaseContextText.text("procedure.sub.GB-NIR", "Northern Ireland")
        default: return code
        }
    }

    private func setSubdivision(_ code: String, kind: String) {
        var list = proposal.jurisdictions.filter { !(!$0.secondary && $0.id.hasPrefix("iso3166-2:")) }
        if !code.isEmpty { list.insert(CaseJurisdictionRef(id: "iso3166-2:\(code)", kind: kind, label: code), at: 0) }
        proposal.jurisdictions = list
    }

    private func repin() {
        let pinned = ProcedureLoader.pinned(proposal)
        if pinned.packID != proposal.packID || pinned.packVersion != proposal.packVersion {
            proposal.packID = pinned.packID; proposal.packVersion = pinned.packVersion
        }
    }
}
