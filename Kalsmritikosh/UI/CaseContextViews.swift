//
//  CaseContextViews.swift
//  Kalsmritikosh
//
//  CS2 (owner instructions 2026-12-10, Language and Country §2; Professional Workspace "Persist professional context") — the
//  screens for a case's professional context:
//    • CaseContextFields — profession, assignment type, country (the full list, plus "International or several countries"),
//      and a court, state, regulator or institution only when the assignment needs it (a simple optional field until CS4
//      makes it pack-driven), with secondary obligations for an international file. Used by New case, Change… and Confirm….
//    • CaseContextStrip — the active context, compactly, on each case ("Lawyer · Litigation · India, Delhi · General
//      workflow"), with "Change…" (or "Confirm…" for a case recorded before contexts were kept) and its history.
//    • CaseContextChangeSheet — the preview of what a change affects, a reason, and the recorded, numbered decision; a
//      change someone else recorded first is shown, re-read, and nothing is overwritten.
//    • WorkingCountrySection — the person's default working country (suggested from this Mac's region setting, confirmed,
//      editable, offline). It pre-fills new cases only.
//

import SwiftUI
import os

// MARK: - Fields

struct CaseContextFields: View {
    @Binding var proposal: CaseContextProposal
    /// Whether the profession can be chosen here (Professional Jobs opens a case for its selected profession).
    var professionFixed = false
    /// Gap review E07 — when given, a profession chosen in the picker is handed here (the New case sheet asks before entered
    /// values the new profession does not use are dropped); otherwise it is applied at once.
    var onProfessionChange: ((String?) -> Void)? = nil
    @State private var primaryText = ""
    @State private var secondaryText = ""

    private var personas: [WorkPersona] { WorkProfile.offered(contentCreator: ProductModuleFlags.isEnabled(.contentCreatorPersona) || proposal.persona == .contentCreator) }
    private var assignments: [CaseAssignmentType] { CaseAssignmentCatalog.types(forPersona: proposal.personaID) }
    private var asksFor: String? { CaseAssignmentCatalog.type(proposal.assignmentID)?.asksFor }
    private var showsJurisdiction: Bool { asksFor != nil || !proposal.jurisdictions.filter { !$0.secondary }.isEmpty }
    private var international: Bool { proposal.country == CaseCountry.international || !proposal.jurisdictions.filter(\.secondary).isEmpty }

    var body: some View {
        Group {
            Picker("Profession", selection: Binding(get: { proposal.personaID ?? "" }, set: { id in
                if let onProfessionChange { onProfessionChange(id.isEmpty ? nil : id); return }
                proposal.personaID = id.isEmpty ? nil : id
                proposal.assignmentID = CaseAssignmentCatalog.defaultID(forPersona: proposal.personaID)
            })) {
                Text("Not stated").tag("")
                ForEach(personas) { Text($0.title).tag($0.rawValue) }
                // A profession this version does not know is kept as stored.
                if let id = proposal.personaID, WorkPersona(rawValue: id) == nil { Text("\(id) (kept as recorded)").tag(id) }
            }
            .disabled(professionFixed)
            .accessibilityIdentifier("caseContext.profession")
            Picker("Assignment", selection: Binding(get: { proposal.assignmentID ?? "" }, set: { proposal.assignmentID = $0.isEmpty ? nil : $0 })) {
                Text("Not stated").tag("")
                ForEach(assignments) { Text($0.label).tag($0.id) }
                if let id = proposal.assignmentID, CaseAssignmentCatalog.type(id) == nil { Text("\(id) (kept as recorded)").tag(id) }
            }
            .accessibilityIdentifier("caseContext.assignment")
            Picker("Country", selection: Binding(get: { proposal.country }, set: { proposal.country = CaseCountry.normalized($0) })) {
                Text(CaseCountry.label(CaseCountry.unspecified)).tag(CaseCountry.unspecified)
                Text(CaseCountry.label(CaseCountry.international)).tag(CaseCountry.international)
                Divider()
                ForEach(CaseCountry.allCodes(), id: \.self) { Text(CaseCountry.label($0)).tag($0) }
                if !CaseCountry.isISOCode(proposal.country), proposal.country != CaseCountry.unspecified, proposal.country != CaseCountry.international {
                    Text("\(proposal.country) (kept as recorded)").tag(proposal.country)
                }
            }
            .accessibilityIdentifier("caseContext.country")
            if showsJurisdiction {
                TextField("\(CaseJurisdictionRef.kindLabel(asksFor ?? "subdivision")) (optional)", text: $primaryText,
                          prompt: Text("e.g. a state code such as IN-DL, or the court's name"))
                    .onChange(of: primaryText) { _, t in setPrimary(t) }
                    .accessibilityIdentifier("caseContext.jurisdiction")
            }
            if international {
                TextField("Other countries or bodies with obligations (optional, separated by commas)", text: $secondaryText)
                    .onChange(of: secondaryText) { _, t in setSecondary(t) }
                    .accessibilityIdentifier("caseContext.secondary")
            }
            // CS4 — the procedure that applies (pack, edition, scope) or the general workflow and why; the pack's edition is
            // pinned on the proposal; a subdivision is asked only when the pack needs one.
            CaseProcedureFieldsNote(proposal: $proposal)
        }
        .onAppear {
            primaryText = proposal.jurisdictions.first { !$0.secondary }?.display ?? ""
            secondaryText = proposal.jurisdictions.filter(\.secondary).map(\.display).joined(separator: ", ")
        }
    }

    /// The typed primary jurisdiction replaces only the first typed one; entries a procedure pack supplied (ids this
    /// screen did not write) are kept as they are.
    private func setPrimary(_ text: String) {
        var list = proposal.jurisdictions
        if let i = list.firstIndex(where: { !$0.secondary && Self.typedByPerson($0) }) { list.remove(at: i) }
        if let ref = CaseJurisdictionRef.typed(text, kind: asksFor ?? "subdivision") { list.insert(ref, at: 0) }
        proposal.jurisdictions = list
    }

    private func setSecondary(_ text: String) {
        var list = proposal.jurisdictions.filter { !($0.secondary && Self.typedByPerson($0)) }
        for part in text.split(separator: ",") {
            if let ref = CaseJurisdictionRef.typed(String(part), kind: "other", secondary: true) { list.append(ref) }
        }
        proposal.jurisdictions = list
    }

    static func typedByPerson(_ j: CaseJurisdictionRef) -> Bool { j.id.hasPrefix("text:") || j.id.hasPrefix("iso3166-2:") }
}

// MARK: - The strip on each case

struct CaseContextStrip: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    /// Case toolbar 2026-12-20 — on the Mac case window, Change…/Confirm… and History are items of the case header's Case
    /// menu (CaseFileView); the line then shows the context only.
    var showsActions = true
    @State private var changing = false
    @State private var showHistory = false
    @State private var history: [CaseProfessionalContext] = []
    @State private var error: String?

    private var resolution: CaseContextResolution? { CaseContextBook.shared.resolution(for: caseID) }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "briefcase").foregroundStyle(.secondary).accessibilityHidden(true)
            if let r = resolution {
                Text(r.summary).font(.caption).lineLimit(PlatformDevice.isPhone ? 3 : 1).truncationMode(.middle)   // iPhone: wrapped, not cut mid-word
                    .help(r.summary)
                if let c = r.context {
                    Text("change \(c.revision)").font(.caption2).foregroundStyle(.secondary)
                    // Owner 2026-12-18: the case's local terms are a machine draft (CaseTerminology.status) — said, not hidden.
                    if CaseTermText.covers(country: c.country) {
                        Text(CaseTermText.statusShort).font(.caption2).foregroundStyle(.secondary)
                            .help(CaseTermText.statusHelp(country: c.country))
                            .accessibilityIdentifier("caseContext.termsStatus")
                    }
                }
                if showsActions {
                Button(r.isLegacy ? "Confirm…" : "Change…") { changing = true }
                    .buttonStyle(.platformLink).font(.caption)
                    .help(r.isLegacy
                          ? "This case was opened before the app kept each case's professional context. Confirm its profession, assignment and country once; nothing else changes."
                          : "Change this case's profession, assignment, country or procedure. You see what it affects first, and the change is recorded with your reason.")
                    .accessibilityIdentifier("caseContext.change")
                Button("History") { Task { await loadHistory() } }
                    .buttonStyle(.platformLink).font(.caption)
                    .help("Every professional context this case has had, with who recorded it, when and why.")
                    .popover(isPresented: $showHistory) { historyList }
                }
            } else {
                Text("Reading the case's professional context…").font(.caption).foregroundStyle(.secondary)
            }
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Professional context: \(resolution?.summary ?? "not read yet")")
        .task(id: caseID) { await refresh() }
        .sheet(isPresented: $changing) {
            CaseContextChangeSheet(caseID: caseID) { changing = false }.environment(appState)
        }
    }

    /// CS3c: who, when, why and (as recorded) where a suggestion came from — complete phrases from the catalogue; the
    /// actor, the reason and the recorded provenance are records and stay as they were written.
    static func historyLine(_ c: CaseProfessionalContext) -> String {
        let when = c.recordedAt.formatted(date: .abbreviated, time: .shortened)
        let line: String
        if let reason = c.reason {
            line = String(localized: "\(c.actor), \(when) — \(reason)", bundle: L10n.bundle, comment: "Context history: who, when, the reason they gave")
        } else {
            line = String(localized: "\(c.actor), \(when) — reason removed by an erasure", bundle: L10n.bundle, comment: "Context history: who, when; the reason was erased")
        }
        guard let provenance = c.provenance else { return line }
        return String(localized: "\(line) (\(provenance))", bundle: L10n.bundle, comment: "Context history line, then where a suggestion came from (as recorded)")
    }

    private var historyList: some View { Self.historyList(history) }

    static func historyList(_ history: [CaseProfessionalContext]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Professional context history").font(.headline)
            if history.isEmpty { Text("No context has been recorded for this case yet.").font(.callout).foregroundStyle(.secondary) }
            ForEach(history.reversed()) { c in
                VStack(alignment: .leading, spacing: 2) {
                    Text("Change \(c.revision): \(c.summary)").font(.callout)
                    Text(historyLine(c))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(14).platformFrame(width: 460, alignment: .leading)
    }

    private func refresh() async {
        guard let contexts = appState.caseContexts else { return }
        do { _ = try await contexts.resolve(caseID: caseID); error = nil } catch {
            KalsmritikoshLog.app.error("Case context: not read: \(error.localizedDescription, privacy: .public)")
            self.error = String(localized: "The professional context could not be read.", bundle: L10n.bundle)
        }
    }

    private func loadHistory() async {
        guard let contexts = appState.caseContexts else { return }
        do { history = try await contexts.history(caseID: caseID); showHistory = true } catch {
            KalsmritikoshLog.app.error("Case context: history not read: \(error.localizedDescription, privacy: .public)")
            self.error = String(localized: "The history could not be read.", bundle: L10n.bundle)
        }
    }
}

/// Case toolbar 2026-12-20 — the professional context history opened from the case header's Case menu (a sheet: a menu
/// item has no place to anchor the strip's popover). The same list and lines as the strip's History.
struct CaseContextHistorySheet: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let done: () -> Void
    @State private var history: [CaseProfessionalContext] = []
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView { CaseContextStrip.historyList(history) }
            if let error { Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal, 14) }
            HStack {
                Spacer()
                Button("Done", action: done).keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
        .frame(minHeight: 220, idealHeight: 360)
        .task(id: caseID) {
            guard let contexts = appState.caseContexts else { return }
            do { history = try await contexts.history(caseID: caseID); error = nil } catch {
                KalsmritikoshLog.app.error("Case context: history not read: \(error.localizedDescription, privacy: .public)")
                self.error = String(localized: "The history could not be read.", bundle: L10n.bundle)
            }
        }
    }
}

// MARK: - A prescribed form in a case whose region does not match (B6_B9_C follow-ups item 1)

/// Shown under a prescribed-form choice (the CPR Part 35 expert report, the California eFD-1 worksheet) while the case's
/// recorded region is not that form's jurisdiction. The button opens the case's context; nothing is set automatically.
struct PrescribedFormRegionNote: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let templateID: String
    let followsPrescribed: Bool?
    @State private var changing = false

    private var context: CaseProfessionalContext? { CaseContextBook.shared.resolution(for: caseID)?.context }
    private var loaded: Bool { CaseContextBook.shared.resolution(for: caseID) != nil }

    var body: some View {
        Group {
            if loaded, let prompt = PrescribedFormRegion.prompt(templateID: templateID, followsPrescribed: followsPrescribed, context: context) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(prompt, systemImage: "mappin.and.ellipse").font(.callout).fixedSize(horizontal: false, vertical: true)
                    if let hint = PrescribedFormRegion.hint(templateID) {
                        Text(hint).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Button(PrescribedFormRegion.actionLabel) { changing = true }
                        .controlSize(.small)
                        .accessibilityIdentifier("formRegion.setRegion")
                }
                .padding(8)
                .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("formRegion.prompt")
            }
        }
        .task(id: caseID) { await refresh() }
        .sheet(isPresented: $changing) {
            CaseContextChangeSheet(caseID: caseID) { changing = false; Task { await refresh() } }.environment(appState)
        }
    }

    private func refresh() async {
        guard let contexts = appState.caseContexts else { return }
        do { _ = try await contexts.resolve(caseID: caseID) } catch {
            KalsmritikoshLog.app.error("Form region: the case's context was not read: \(error.localizedDescription, privacy: .public)")
        }
    }
}

// MARK: - Change (with preview) and the one legacy confirmation

struct CaseContextChangeSheet: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let done: () -> Void

    @State private var current: CaseContextResolution?
    @State private var proposal = CaseContextProposal(personaID: nil, assignmentID: nil, country: CaseCountry.unspecified)
    @State private var reason = ""
    @State private var preview: CaseContextPreview?
    @State private var message: String?
    @State private var working = false

    private var isLegacy: Bool { current?.isLegacy ?? false }
    private var unchanged: Bool { current?.context.map { $0.proposal.sameContext(as: proposal) } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(isLegacy ? "Confirm this case's professional context" : "Change this case's professional context").font(.title3.bold())
                .padding([.top, .horizontal], 20)
            Text(isLegacy
                 ? "This case was opened before the app kept each case's context. Confirm it once — profession, assignment and country. Your current preferences are not applied to it."
                 : "The case keeps every earlier context. See what the change affects, then record it with your reason.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20).padding(.top, 4)
            Form {
                if let current { Section("Now") { Text(current.summary).font(.callout) } }
                if case .legacy(let s?, _)? = current, let p = s.persona {
                    Section { Text("Suggested: \(p.title), \(s.provenance).").font(.callout).foregroundStyle(.secondary) }
                } else if case .legacy(nil, true)? = current {
                    Section { Text("The earlier records of this case disagree about its profession, so nothing is suggested.").font(.callout).foregroundStyle(.secondary) }
                }
                Section(isLegacy ? "Its context" : "New context") { CaseContextFields(proposal: $proposal) }
                if !isLegacy {
                    Section("What this changes") {
                        if let preview {
                            ForEach(preview.lines, id: \.self) { line in
                                Label(line.text, systemImage: line.area == CaseContextPreview.unchangedArea ? "checkmark.circle" : "arrow.triangle.branch")
                                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                            }
                        } else { Text("Choose the new context to see what it affects.").font(.callout).foregroundStyle(.secondary) }
                    }
                    Section("Why") {
                        TextField("Reason (required)", text: $reason, axis: .vertical).lineLimit(2...4)
                            .accessibilityIdentifier("caseContext.reason")
                    }
                }
                if let message { Text(message).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel") { done() }.keyboardShortcut(.cancelAction)
                Button(isLegacy ? "Confirm context" : "Record the change") { Task { await record() } }
                    .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                    .disabled(reason: working ? "Recording…" : unchanged ? "That is the context the case already has."
                              : (!isLegacy && reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ? "Say why the context changes." : nil)
                    .accessibilityIdentifier("caseContext.record")
            }
            .padding(20)
        }
        .platformFrame(width: 600, height: 640)
        .task { await load() }
        .onChange(of: proposal) { _, _ in Task { await refreshPreview() } }
    }

    private func load() async {
        guard let contexts = appState.caseContexts else { return }
        do {
            let r = try await contexts.resolve(caseID: caseID)
            current = r
            switch r {
            case .recorded(let c): proposal = c.proposal
            case .legacy(let s, _):
                // The suggestion (with its provenance) or nothing; never the device's country or the person's current profession.
                proposal = CaseContextProposal(personaID: s?.personaID, assignmentID: CaseAssignmentCatalog.defaultID(forPersona: s?.personaID),
                                               country: CaseCountry.unspecified, provenance: s?.provenance)
            }
            await refreshPreview()
        } catch {
            KalsmritikoshLog.app.error("Case context: not read for a change: \(error.localizedDescription, privacy: .public)")
            message = error.localizedDescription
        }
    }

    private func refreshPreview() async {
        guard let contexts = appState.caseContexts, !isLegacy else { return }
        do { preview = try await contexts.preview(caseID: caseID, to: proposal) } catch {
            KalsmritikoshLog.app.error("Case context: preview failed: \(error.localizedDescription, privacy: .public)")
            preview = nil
        }
    }

    private func record() async {
        guard let contexts = appState.caseContexts, let current else { return }
        working = true; defer { working = false }
        do {
            if isLegacy {
                try await contexts.confirmLegacy(caseID: caseID, proposal: proposal, actor: InvestigatorProfile.name)
            } else {
                try await contexts.change(caseID: caseID, expectedRevision: current.revision, to: proposal, reason: reason, actor: InvestigatorProfile.name)
            }
            done()
        } catch let e as CaseContextError {
            if case .conflict = e {
                // Someone else's change came first: show it, re-read, keep the person's choices on screen to decide again.
                let mine = proposal
                await load()
                proposal = mine
            }
            message = e.localizedDescription
        } catch {
            KalsmritikoshLog.app.error("Case context: change not recorded: \(error.localizedDescription, privacy: .public)")
            message = error.localizedDescription
        }
    }
}

// MARK: - The person's default working country

struct WorkingCountrySection: View {
    @AppStorage(WorkingCountry.key, store: AppDefaults.store) private var confirmed = ""
    @State private var choice = WorkingCountry.confirmed() ?? WorkingCountry.suggestion() ?? CaseCountry.unspecified

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Where you mostly work").font(.headline)
            Text("New cases start with this country; each case keeps its own. It changes terminology, forms and workflows where a verified procedure exists. It is never taken from your location or language.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Picker("Default working country", selection: $choice) {
                    Text(CaseCountry.label(CaseCountry.unspecified)).tag(CaseCountry.unspecified)
                    Text(CaseCountry.label(CaseCountry.international)).tag(CaseCountry.international)
                    Divider()
                    ForEach(CaseCountry.allCodes(), id: \.self) { Text(CaseCountry.label($0)).tag($0) }
                }
                .labelsHidden()
                .accessibilityLabel("Default working country")
                .accessibilityIdentifier("workProfile.country")
                Button(confirmed.isEmpty ? "Confirm" : "Save") { WorkingCountry.confirm(choice); confirmed = CaseCountry.normalized(choice) }
                    .disabled(reason: !confirmed.isEmpty && CaseCountry.normalized(choice) == confirmed ? "This is your default working country." : nil)
                    .accessibilityIdentifier("workProfile.country.confirm")
            }
            if confirmed.isEmpty, let s = WorkingCountry.suggestion() {
                Text("Suggested from this Mac's region setting (\(CaseCountry.label(s))). Confirm it or choose another.")
                    .font(.caption).foregroundStyle(.secondary)
            } else if !confirmed.isEmpty {
                Text("Confirmed: \(CaseCountry.label(confirmed)). Changing it applies to new cases only.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
