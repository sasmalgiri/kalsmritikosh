//
//  CaseMapPeopleTools.swift
//  Kalsmritikosh
//
//  Reachability recheck 2026-11-17 (QA-16) — screens for the S6 people services that had none:
//  • People in the case (PEOPLE-01/02/03/04): one row per person with every role they hold in the case (identity kept
//    apart from role; a role never implies wrongdoing), the sourced profile where every line says where it comes from,
//    whereabouts recorded as past observations with their precision and source (never "where they are"), and the
//    statement's questions and answers, corrected after confirmation only as a recorded correction with its reason.
//  • Team and work (PEOPLE-06/08/09): the case team, ending a membership with the open work handed to a named person,
//    each investigator's work history (every entry opens its record on the map), declared capabilities and absences,
//    conflict checks, and who could take a piece of work — alphabetical, each with its declared reasons, never ranked.
//  Every change goes through the existing repository, which checks roles, the closed case and the inputs.
//

import SwiftUI
import os

// MARK: - People in the case

struct CasePeopleInCaseTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    @State private var state: CaseToolState = .loading
    @State private var people: [CasePersonIdentityView] = []
    @State private var selected: UUID?
    @State private var profile: CasePersonProfile?
    @State private var history: [CaseStatementHistoryEntry] = []
    @State private var interviews: [CaseInterview] = []
    @State private var items: [CaseInterviewItem] = []
    @State private var documents: [CaseMoneyDocument] = []
    @State private var notice: String?
    // Add a person or a role
    @State private var name = ""
    @State private var roleKind: CasePersonRoleKind = .witness
    @State private var roleContext = ""
    @State private var reason = ""
    // Profile line
    @State private var attrKind: CasePersonAttributeKind = .organisation
    @State private var attrValue = ""
    @State private var attrOrigin: CasePersonAttributeOrigin = .source
    @State private var attrSource: UUID?
    @State private var attrQuote = ""
    @State private var suppliedBy = ""
    // Whereabouts
    @State private var place = ""
    @State private var placeDay = ""
    @State private var timePrecision: CaseLocationTimePrecision = .day
    @State private var placePrecision: CaseLocationPlacePrecision = .city
    @State private var basis: CaseLocationBasis = .source
    @State private var placeSource: UUID?
    @State private var uncertainty = ""
    // Statement
    @State private var question = ""
    @State private var response = ""
    @State private var correcting: CaseInterviewItem?
    @State private var correction = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("Person's name as the documents write it", text: $name).textFieldStyle(.roundedBorder)
                Picker("Role", selection: $roleKind) { ForEach(CasePersonRoleKind.allCases) { Text($0.label).tag($0) } }.frame(maxWidth: 260)
            }
            HStack {
                TextField("In what context (e.g. account ending 4471), optional", text: $roleContext).textFieldStyle(.roundedBorder)
                Button("Add person or role") { Task { await addPersonOrRole() } }.caseMapControlHelp("Add person or role")
                    .disabled(reason: name.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Type the person's name.", bundle: L10n.bundle) : nil)
            }
            CaseToolStateView(state: state)
            if let notice { Text(notice).font(.callout).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("case.people.notice") }
            if people.isEmpty, state == .ready {
                CaseToolStateView(state: .empty(what: String(localized: "No person is recorded in this case.", bundle: L10n.bundle), next: String(localized: "Add one above with the role they have in this case.", bundle: L10n.bundle)))
            }
            ForEach(people) { v in
                Button { Task { await choose(v.person.id) } } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(v.person.name).font(.callout.weight(selected == v.person.id ? .semibold : .regular))
                        Text(v.roles.joined(separator: "; ")).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        if !v.sameEntityRows.isEmpty {
                            Text(String(localized: "\(v.sameEntityRows.count) other rows are linked to the same person in the documents; they stay separate until you decide.", bundle: L10n.bundle))
                                .font(.caption2).foregroundStyle(.orange)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("case.people.row")
            }
            if let p = profile { profileSection(p) }
            Divider()
            // A6 (owner audit 2026-12-08): who approved a payment or a key decision, with its source.
            CaseApprovalsBlock(caseID: caseID, actor: actor)
        }
        .sheet(item: $correcting) { item in correctionSheet(item) }
        .task { await load() }
    }

    @ViewBuilder private func profileSection(_ p: CasePersonProfile) -> some View {
        Divider()
        Text("Profile of \(p.person.name)").font(.headline)
        Text("Each line says where it comes from; a supplied or unsourced line is never shown as checked.")
            .font(.caption).foregroundStyle(.secondary)
        ForEach(Array(p.lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.caption).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        if !p.isRestricted {
            TextField("Reason (needed to end a role or withdraw a line)", text: $reason).textFieldStyle(.roundedBorder)
            ForEach(p.roles.filter(\.isActive)) { r in
                HStack {
                    Text(r.line).font(.caption)
                    Spacer()
                    Button("End role…") { Task { await endRole(r.id) } }.controlSize(.small).caseMapControlHelp("End role…")
                        .disabled(reason: reason.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "A reason is needed.", bundle: L10n.bundle) : nil, remedy: String(localized: "Type the reason above.", bundle: L10n.bundle))
                }
            }
            ForEach(p.attributes.filter(\.isActive)) { a in
                HStack {
                    Text(a.line).font(.caption).lineLimit(2)
                    Spacer()
                    Button("Withdraw line…") { Task { await withdraw(a.id) } }.controlSize(.small).caseMapControlHelp("Withdraw line…")
                        .disabled(reason: reason.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "A reason is needed.", bundle: L10n.bundle) : nil, remedy: String(localized: "Type the reason above.", bundle: L10n.bundle))
                }
            }
            attributeForm
            whereaboutsForm
            statementSection
        }
    }

    /// Owner 2026-12-18: an identifier line names the case's country's personal ID ("Identifier (Aadhaar / PAN)").
    private func attributeKindLabel(_ k: CasePersonAttributeKind) -> String {
        k == .identifier ? CaseTermText.label(.personalID, generic: CaseTermText.identifierWord, caseID: caseID) : k.label
    }

    @ViewBuilder private var attributeForm: some View {
        Text("Add a profile line").font(.subheadline.weight(.semibold))
        HStack {
            Picker("Kind", selection: $attrKind) { ForEach(CasePersonAttributeKind.allCases, id: \.self) { Text(attributeKindLabel($0)).tag($0) } }.frame(maxWidth: 240)
            TextField("Value", text: $attrValue).textFieldStyle(.roundedBorder)
        }
        HStack {
            Picker("Comes from", selection: $attrOrigin) {
                Text("A document in the case").tag(CasePersonAttributeOrigin.source)
                Text("Supplied by someone").tag(CasePersonAttributeOrigin.supplied)
                Text("My own note").tag(CasePersonAttributeOrigin.investigatorNote)
            }
            .frame(maxWidth: 260)
            if attrOrigin == .source {
                Picker("Document", selection: $attrSource) {
                    Text("Choose a document").tag(UUID?.none)
                    ForEach(documents) { d in Text(d.name).tag(Optional(d.id)) }
                }
            } else if attrOrigin == .supplied {
                TextField("Supplied by", text: $suppliedBy).textFieldStyle(.roundedBorder)
            }
        }
        if attrOrigin == .source { TextField("Words as the document writes them, optional", text: $attrQuote).textFieldStyle(.roundedBorder) }
        Button("Add profile line") { Task { await addAttribute() } }.caseMapControlHelp("Add profile line")
            .disabled(reason: attributeBlocked)
    }

    private var attributeBlocked: String? {
        if attrValue.trimmingCharacters(in: .whitespaces).isEmpty { return String(localized: "Type the value.", bundle: L10n.bundle) }
        if attrOrigin == .source, attrSource == nil { return String(localized: "Choose the document it comes from.", bundle: L10n.bundle) }
        if attrOrigin == .supplied, suppliedBy.trimmingCharacters(in: .whitespaces).isEmpty { return String(localized: "Name who supplied it.", bundle: L10n.bundle) }
        return nil
    }

    @ViewBuilder private var whereaboutsForm: some View {
        Text("Record a place the person was observed").font(.subheadline.weight(.semibold))
        Text("A past observation with its time, precision and source; the app never shows it as where the person is now.")
            .font(.caption).foregroundStyle(.secondary)
        HStack {
            TextField("Place", text: $place).textFieldStyle(.roundedBorder)
            TextField("Day observed (yyyy-MM-dd)", text: $placeDay).textFieldStyle(.roundedBorder).frame(maxWidth: 200)
        }
        HStack {
            Picker("Time precision", selection: $timePrecision) { ForEach(CaseLocationTimePrecision.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
            Picker("Place precision", selection: $placePrecision) { ForEach(CaseLocationPlacePrecision.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
            Picker("From", selection: $basis) { ForEach(CaseLocationBasis.allCases, id: \.self) { Text($0.label).tag($0) } }
        }
        HStack {
            if basis == .source {
                Picker("Document", selection: $placeSource) {
                    Text("Choose a document").tag(UUID?.none)
                    ForEach(documents) { d in Text(d.name).tag(Optional(d.id)) }
                }
            }
            TextField("Uncertainty, optional (e.g. camera clock not checked)", text: $uncertainty).textFieldStyle(.roundedBorder)
        }
        Button("Record observation") { Task { await recordPlace() } }.caseMapControlHelp("Record observation")
            .disabled(reason: placeBlocked)
    }

    private var placeBlocked: String? {
        if place.trimmingCharacters(in: .whitespaces).isEmpty { return String(localized: "Type the place.", bundle: L10n.bundle) }
        if basis == .source && placeSource == nil { return String(localized: "Choose the document it comes from.", bundle: L10n.bundle) }
        return nil
    }

    @ViewBuilder private var statementSection: some View {
        let mine = interviews.filter { $0.personID == selected }
        Text("Statement").font(.subheadline.weight(.semibold))
        if mine.isEmpty {
            Text("No interview of this person is recorded; start one in Case sections ▸ Interviews.").font(.caption).foregroundStyle(.secondary)
        }
        ForEach(mine) { iv in
            let confirmed = iv.attestedAt != nil
            let attestedBy = iv.attestedBy ?? String(localized: "the person", bundle: L10n.bundle, comment: "Who confirmed an interview, when no name is recorded")
            Text(confirmed ? "Interview confirmed by \(attestedBy) — answers change only by a recorded correction."
                           : "Interview not yet confirmed — questions and answers can still be edited.")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(items.filter { $0.interviewID == iv.id && $0.isCurrent }) { it in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Q\(it.ordinal): \(it.question)").font(.caption)
                        Text("A: \(it.response ?? "—")").font(.caption).foregroundStyle(.secondary)
                        if let why = it.correctionReason { Text("Corrected: \(why)").font(.caption2).foregroundStyle(.orange) }
                    }
                    Spacer()
                    if confirmed {
                        Button("Correct this answer…") { correction = it.response ?? ""; correcting = it }.controlSize(.small).caseMapControlHelp("Correct this answer…")
                    }
                }
            }
            if !confirmed {
                HStack {
                    TextField("Question", text: $question).textFieldStyle(.roundedBorder)
                    TextField("Answer, optional", text: $response).textFieldStyle(.roundedBorder)
                    Button("Add question and answer") { Task { await addItem(iv.id) } }.caseMapControlHelp("Add question and answer")
                        .disabled(reason: question.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Type the question.", bundle: L10n.bundle) : nil)
                }
            }
        }
        if !history.isEmpty {
            DisclosureGroup("Statement history (\(history.count))") {
                ForEach(history) { h in
                    Text("\(h.at.formatted(date: .abbreviated, time: .shortened)) — \(h.text)").font(.caption).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func correctionSheet(_ item: CaseInterviewItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Correct a confirmed answer").font(.headline)
            Text("Q\(item.ordinal): \(item.question)").font(.callout)
            Text("As confirmed: \(item.response ?? "—")").font(.caption).foregroundStyle(.secondary)
            TextField("The corrected answer", text: $correction).textFieldStyle(.roundedBorder)
            TextField("Why it is corrected (recorded with the correction)", text: $reason).textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Cancel") { correcting = nil }.keyboardShortcut(.cancelAction)
                Button("Record the correction") { Task { await correct(item) } }.keyboardShortcut(.defaultAction).caseMapControlHelp("Record the correction")
                    .disabled(reason: reason.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "A reason is needed.", bundle: L10n.bundle) : nil)
            }
        }
        .padding(16).platformFrame(width: 520)
    }

    // MARK: actions

    private func load() async {
        guard let file = appState.caseFiles?.file else { state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then reopen Case tools.", bundle: L10n.bundle)); return }
        do {
            people = try await file.identityViews(caseID: caseID)
            documents = try await file.moneyCaseDocuments(caseID: caseID)
            interviews = try await file.interviews(caseID: caseID)
            items = try await file.interviewItems(caseID: caseID)
            if let s = selected, people.contains(where: { $0.person.id == s }) {
                profile = try await file.personProfile(caseID: caseID, personID: s)
                history = try await file.statementHistory(caseID: caseID, personID: s)
            } else { selected = nil; profile = nil; history = [] }
            state = .ready
        } catch { KalsmritikoshLog.ui.error("People tool: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "reading the case's people", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
    private func choose(_ id: UUID) async { selected = id; await load() }

    private func run(_ doing: String, _ done: String, _ body: (CaseFileRepository) async throws -> Void) async {
        guard let file = appState.caseFiles?.file else { return }
        do { try await body(file); notice = done; await load() }
        catch { KalsmritikoshLog.ui.error("People tool, \(doing, privacy: .public): \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: doing) }
    }

    private func addPersonOrRole() async {
        let ctx = roleContext.trimmingCharacters(in: .whitespaces)
        await run(String(localized: "adding people", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "Recorded.", bundle: L10n.bundle)) { file in
            switch try await file.addPersonOrRole(caseID: caseID, name: name, role: roleKind, context: ctx.isEmpty ? nil : ctx, entityID: nil, actor: actor) {
            case .added(let id): selected = id
            case .roleAdded(let person, _): selected = person; notice = String(localized: "This person was already in the case; the role was added to them.", bundle: L10n.bundle)
            }
            name = ""; roleContext = ""
        }
    }
    private func endRole(_ id: UUID) async {
        await run(String(localized: "ending roles", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "The role is ended; it stays in the profile's history.", bundle: L10n.bundle)) { try await $0.endPersonRole(caseID: caseID, id: id, reason: reason, actor: actor); reason = "" }
    }
    private func withdraw(_ id: UUID) async {
        await run(String(localized: "withdrawing profile lines", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "Withdrawn; the line is kept in the history.", bundle: L10n.bundle)) { try await $0.withdrawPersonAttribute(caseID: caseID, id: id, reason: reason, actor: actor); reason = "" }
    }
    private func addAttribute() async {
        guard let person = selected else { return }
        let q = attrQuote.trimmingCharacters(in: .whitespaces), by = suppliedBy.trimmingCharacters(in: .whitespaces)
        await run(String(localized: "adding profile lines", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "Added with where it comes from.", bundle: L10n.bundle)) { file in
            _ = try await file.addPersonAttribute(caseID: caseID, personID: person, kind: attrKind, value: attrValue, origin: attrOrigin,
                                                  sourceVersionID: attrOrigin == .source ? attrSource : nil, quote: q.isEmpty ? nil : q,
                                                  suppliedBy: attrOrigin == .supplied ? by : nil, actor: actor)
            attrValue = ""; attrQuote = ""
        }
    }
    private func recordPlace() async {
        guard let person = selected else { return }
        let d = placeDay.trimmingCharacters(in: .whitespaces)
        if !d.isEmpty, CaseMoneyLedger.date(d) == nil { notice = String(localized: "The day must be written yyyy-MM-dd.", bundle: L10n.bundle); return }
        let u = uncertainty.trimmingCharacters(in: .whitespaces)
        await run(String(localized: "recording whereabouts", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "Recorded as a past observation.", bundle: L10n.bundle)) { file in
            _ = try await file.recordLocationObservation(caseID: caseID, personID: person, place: place, observedFrom: d.isEmpty ? nil : CaseMoneyLedger.date(d),
                                                         timePrecision: d.isEmpty ? .unknown : timePrecision, placePrecision: placePrecision, basis: basis,
                                                         sourceVersionID: basis == .source ? placeSource : nil, uncertainty: u.isEmpty ? nil : u, actor: actor)
            place = ""; placeDay = ""; uncertainty = ""
        }
    }
    private func addItem(_ interview: UUID) async {
        let r = response.trimmingCharacters(in: .whitespaces)
        await run(String(localized: "recording statements", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "Added to the interview.", bundle: L10n.bundle)) { file in
            _ = try await file.addInterviewItem(caseID: caseID, interviewID: interview, question: question, response: r.isEmpty ? nil : r, actor: actor)
            question = ""; response = ""
        }
    }
    private func correct(_ item: CaseInterviewItem) async {
        await run(String(localized: "correcting statements", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "The correction is recorded beside the confirmed answer, which is kept.", bundle: L10n.bundle)) { file in
            _ = try await file.correctInterviewItem(caseID: caseID, id: item.id, question: nil, response: correction, reason: reason, actor: actor)
            correcting = nil; reason = ""; correction = ""
        }
    }
}

// MARK: - Team and work

struct CaseTeamWorkTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    /// Opens a record on the map (the panel closes first); nil when the tools are shown without a map.
    var open: ((CaseMapNodeID) -> Void)?
    @State private var state: CaseToolState = .loading
    @State private var team: [CaseTeamMembership] = []
    @State private var capabilities: [CaseInvestigatorCapability] = []
    @State private var checks: [CaseConflictCheck] = []
    @State private var notice: String?
    @State private var member = ""
    @State private var memberRole: CaseTeamMembership.Role = .investigator
    @State private var reason = ""
    @State private var transferTo = ""
    @State private var historyOf: CaseInvestigatorHistory?
    @State private var capName = ""
    @State private var capability = ""
    @State private var capBasis = ""
    @State private var awayFrom = ""
    @State private var awayTo = ""
    @State private var relationships = ""
    @State private var routingCapability = ""
    @State private var candidates: [CaseRoutingCandidate]?

    /// One team membership as text, built in steps (a single nested concatenation timed out CI's type checker).
    static func membershipLine(_ m: CaseTeamMembership) -> String {
        let member = m.member
        let role = m.role.rawValue
        let from = m.startedAt.formatted(date: .abbreviated, time: .omitted)
        guard let ended = m.endedAt else {
            return String(localized: "\(member) — \(role), from \(from)", bundle: L10n.bundle, comment: "Case team membership; arguments: name, role, start day")
        }
        let until = ended.formatted(date: .abbreviated, time: .omitted)
        let reason: String = m.endReason ?? ""
        if let to = m.transferredTo {
            return String(localized: "\(member) — \(role), from \(from) to \(until) (\(reason)); work passed to \(to)", bundle: L10n.bundle, comment: "Case team membership; arguments: name, role, start day, end day, why it ended, who took over the work")
        }
        return String(localized: "\(member) — \(role), from \(from) to \(until) (\(reason))", bundle: L10n.bundle, comment: "Case team membership; arguments: name, role, start day, end day, why it ended")
    }

    /// One conflict check as text: who, the result, what it matched, the note, who checked it and when.
    static func conflictCheckLine(_ c: CaseConflictCheck) -> String {
        let who = c.investigator
        let result = c.result.rawValue
        let checker = c.checkedBy
        let day = c.checkedAt.formatted(date: .abbreviated, time: .omitted)
        var head = String(localized: "\(who): \(result)", bundle: L10n.bundle, comment: "Conflict check; arguments: investigator, result")
        if let matched = c.matched {
            head = String(localized: "\(head) — matches \(matched)", bundle: L10n.bundle, comment: "Conflict check; arguments: the investigator and result, what it matched")
        }
        if let note = c.note { head = "\(head) — \(note)" }
        return String(localized: "\(head) (checked by \(checker), \(day))", bundle: L10n.bundle, comment: "Conflict check; arguments: the check, who checked it, the day")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CaseToolStateView(state: state)
            if let notice { Text(notice).font(.callout).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("case.team.notice") }
            Text("Case team").font(.headline)
            if team.isEmpty, state == .ready {
                CaseToolStateView(state: .empty(what: String(localized: "No team is recorded: the case counts as worked alone, and anyone using this Mac may act.", bundle: L10n.bundle),
                                                next: String(localized: "Add a person to the team below when someone else works on this case.", bundle: L10n.bundle)))
            }
            ForEach(team) { m in
                HStack(alignment: .firstTextBaseline) {
                    Text(Self.membershipLine(m))
                        .font(.caption).foregroundStyle(m.isActive ? .primary : .secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Work history") { Task { await showHistory(m.member) } }.controlSize(.small).caseMapControlHelp("Work history")
                    if m.isActive {
                        Button("End membership…") { Task { await end(m.id) } }.controlSize(.small).caseMapControlHelp("End membership…")
                            .disabled(reason: reason.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "A reason is needed.", bundle: L10n.bundle) : nil, remedy: String(localized: "Type the reason below.", bundle: L10n.bundle))
                    }
                }
            }
            HStack {
                TextField("Name", text: $member).textFieldStyle(.roundedBorder)
                Picker("Team role", selection: $memberRole) { ForEach(CaseTeamMembership.Role.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.frame(maxWidth: 220)
                Button("Add to the team") { Task { await addMember() } }.caseMapControlHelp("Add to the team")
                    .disabled(reason: member.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Type the name.", bundle: L10n.bundle) : nil)
            }
            HStack {
                TextField("Reason (to end a membership)", text: $reason).textFieldStyle(.roundedBorder)
                TextField("Who takes over their open work", text: $transferTo).textFieldStyle(.roundedBorder)
            }
            if let h = historyOf { historySection(h) }
            Divider()
            Text("Declared capabilities and absences").font(.headline)
            Text("Only what a person declares, with its basis; the app infers no expertise and keeps no personal score.").font(.caption).foregroundStyle(.secondary)
            ForEach(capabilities.filter(\.isActive)) { c in
                HStack {
                    Text("\(c.investigator): \(c.capability) — basis: \(c.basis)").font(.caption)
                    Spacer()
                    Button("Withdraw capability") { Task { await withdrawCapability(c.id) } }.controlSize(.small).caseMapControlHelp("Withdraw capability")
                }
            }
            HStack {
                TextField("Investigator", text: $capName).textFieldStyle(.roundedBorder)
                TextField("Capability", text: $capability).textFieldStyle(.roundedBorder)
                TextField("Basis (e.g. certificate supplied)", text: $capBasis).textFieldStyle(.roundedBorder)
                Button("Declare capability") { Task { await declare() } }.caseMapControlHelp("Declare capability")
                    .disabled(reason: [capName, capability, capBasis].contains { $0.trimmingCharacters(in: .whitespaces).isEmpty } ? String(localized: "Name, capability and basis are needed.", bundle: L10n.bundle) : nil)
            }
            HStack {
                TextField("Away from (yyyy-MM-dd)", text: $awayFrom).textFieldStyle(.roundedBorder)
                TextField("to (yyyy-MM-dd)", text: $awayTo).textFieldStyle(.roundedBorder)
                Button("Record absence") { Task { await away() } }.caseMapControlHelp("Record absence")
                    .disabled(reason: capName.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Type the investigator's name above.", bundle: L10n.bundle) : nil)
            }
            Text("Conflict checks").font(.subheadline.weight(.semibold))
            ForEach(checks) { c in
                Text(Self.conflictCheckLine(c)).font(.caption)
            }
            HStack {
                TextField("Their declared relationships, comma-separated", text: $relationships).textFieldStyle(.roundedBorder)
                Button("Run conflict check") { Task { await conflictCheck() } }.caseMapControlHelp("Run conflict check")
                    .disabled(reason: capName.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Type the investigator's name above.", bundle: L10n.bundle) : nil)
            }
            Text("Who could take a piece of work").font(.subheadline.weight(.semibold))
            HStack {
                TextField("Capability needed, optional", text: $routingCapability).textFieldStyle(.roundedBorder)
                Button("List who could take it") { Task { await route() } }.caseMapControlHelp("List who could take it")
            }
            if let candidates {
                if candidates.isEmpty { Text("Nobody is recorded who could take it.").font(.caption).foregroundStyle(.secondary) }
                ForEach(candidates) { c in
                    let reasons = c.reasons.joined(separator: "; ")
                    Text(c.eligible ? "\(c.name): could take it — \(reasons)" : "\(c.name): not eligible — \(reasons)").font(.caption).fixedSize(horizontal: false, vertical: true)
                }
                Text("Alphabetical, not ranked.").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .task { await load() }
    }

    @ViewBuilder private func historySection(_ h: CaseInvestigatorHistory) -> some View {
        Text("Work history of \(h.name)").font(.subheadline.weight(.semibold))
        let periods = h.periods.isEmpty ? String(localized: "No team period recorded.", bundle: L10n.bundle) : h.periods.joined(separator: "; ")
        Text("\(periods) Open assignments: \(h.openAssignments).")
            .font(.caption).foregroundStyle(.secondary)
        if h.entries.isEmpty { Text("No work is recorded under this name.").font(.caption).foregroundStyle(.secondary) }
        ForEach(h.entries) { e in
            HStack(alignment: .firstTextBaseline) {
                Text("\(e.at.formatted(date: .abbreviated, time: .shortened)) — \(e.kind.label): \(e.text)").font(.caption).fixedSize(horizontal: false, vertical: true)
                Spacer()
                if let t = e.target, let open { Button("Show on map") { open(t) }.buttonStyle(.platformLink).font(.caption) }
                else if let why = e.unavailable { Text(why).font(.caption2).foregroundStyle(.secondary) }
            }
        }
    }

    private func load() async {
        guard let file = appState.caseFiles?.file else { state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then reopen Case tools.", bundle: L10n.bundle)); return }
        do {
            team = try await file.teamMemberships(caseID: caseID)
            capabilities = try await file.capabilities()
            checks = try await file.conflictChecks(caseID: caseID)
            state = .ready
        } catch { KalsmritikoshLog.ui.error("Team tool: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "reading the case team", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
    private func run(_ doing: String, _ done: String, _ body: (CaseFileRepository) async throws -> Void) async {
        guard let file = appState.caseFiles?.file else { return }
        do { try await body(file); notice = done; await load() }
        catch { KalsmritikoshLog.ui.error("Team tool, \(doing, privacy: .public): \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: doing) }
    }
    private func showHistory(_ name: String) async {
        guard let file = appState.caseFiles?.file else { return }
        do { historyOf = try await file.workHistory(caseID: caseID, person: name) }
        catch { KalsmritikoshLog.ui.error("Work history not read: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "reading work histories", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
    private func addMember() async {
        await run(String(localized: "changing the team", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "Added to the team.", bundle: L10n.bundle)) { _ = try await $0.addTeamMember(caseID: caseID, member: member, role: memberRole, actor: actor); member = "" }
    }
    private func end(_ id: UUID) async {
        let to = transferTo.trimmingCharacters(in: .whitespaces)
        await run(String(localized: "changing the team", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "The membership is ended; what they recorded keeps their name.", bundle: L10n.bundle)) { file in
            try await file.endTeamMembership(caseID: caseID, membershipID: id, reason: reason, transferTo: to.isEmpty ? nil : to, actor: actor)
            reason = ""; transferTo = ""
        }
    }
    private func declare() async {
        await run(String(localized: "declaring capabilities", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "Declared.", bundle: L10n.bundle)) { _ = try await $0.declareCapability(investigator: capName, capability: capability, basis: capBasis, actor: actor); capability = ""; capBasis = "" }
    }
    private func withdrawCapability(_ id: UUID) async {
        await run(String(localized: "withdrawing capabilities", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "Withdrawn.", bundle: L10n.bundle)) { try await $0.withdrawCapability(id: id, actor: actor) }
    }
    private func away() async {
        guard let from = CaseMoneyLedger.date(awayFrom.trimmingCharacters(in: .whitespaces)), let to = CaseMoneyLedger.date(awayTo.trimmingCharacters(in: .whitespaces)) else {
            notice = String(localized: "Write both days yyyy-MM-dd.", bundle: L10n.bundle); return
        }
        await run(String(localized: "recording absences", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "Recorded.", bundle: L10n.bundle)) { _ = try await $0.declareUnavailable(investigator: capName, from: from, to: to.addingTimeInterval(86_399), note: nil, actor: actor) }
    }
    private func conflictCheck() async {
        let declared = relationships.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        await run(String(localized: "checking conflicts", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …"), String(localized: "Checked; a match is recorded as a conflict for a person to decide.", bundle: L10n.bundle)) {
            _ = try await $0.runConflictCheck(caseID: caseID, investigator: capName, declaredRelationships: declared, waiveNote: nil, actor: actor)
        }
    }
    private func route() async {
        guard let file = appState.caseFiles?.file else { return }
        let c = routingCapability.trimmingCharacters(in: .whitespaces)
        do { candidates = try await file.routingCandidates(caseID: caseID, capability: c.isEmpty ? nil : c) }
        catch { KalsmritikoshLog.ui.error("Routing not read: \(error.localizedDescription, privacy: .public)"); state = .from(error, doing: String(localized: "listing who could take work", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) }
    }
}
