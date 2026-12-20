//
//  NewCaseDraft.swift
//  Kalsmritikosh
//
//  Gap review 2026-12-12 E07 — the case's assignment drives setup. One draft case context runs through the whole New case
//  sheet: the examples, the reference fields, the initial subject (template), the intake and the saved record follow the
//  profession chosen FOR THIS CASE, not the person's usual profile. Changing the profession names the entered values the new
//  one does not use and the person decides whether to keep or drop them; a template the person chose stays. The preview
//  says what will be created, and "None — start empty" is described as exactly that. Pure values; the sheet writes.
//

import Foundation

struct NewCaseDraft: Equatable {
    var context: CaseContextProposal
    /// The template (case template id, a user template's choice id, or "" for none).
    private(set) var templateID: String
    /// The person picked the template themselves (it then stays when the profession changes).
    private(set) var templateChosen = false
    var question = ""
    var title = ""
    /// Reference values by label (also labels a previous profession used, until dropped).
    var references: [String: String] = [:]
    var intake = CaseIntake(receivedAt: Date(), channel: .email)
    /// Labels of another profession whose values the person chose to keep.
    private(set) var keptLabels: Set<String> = []

    /// A new draft: the usual profile's profession, assignment and subject, as before — until the person changes them. The
    /// country is the person's CONFIRMED usual country, else "not stated" (D9, nine-persona run 2026-12-19: every case
    /// created with ⇧⌘N and a title took this Mac's region — India — as its legal country: an English contract case got
    /// the Indian court-linked procedure and a Canadian "$2.1 million" was grouped "21,00,000"). This Mac's region is only
    /// offered in the sheet, never applied unseen.
    static func start(defaults d: UserDefaults = AppDefaults.store) -> NewCaseDraft {
        NewCaseDraft(context: CaseContextProposal.forNewWork(persona: nil, d), templateID: WorkProfile.subject(d) ?? "")
    }

    /// The country this Mac's region suggests, offered (never applied) while the case's country is not stated and the
    /// person has no confirmed usual country.
    static func offeredCountry(for context: CaseContextProposal, defaults d: UserDefaults = AppDefaults.store, locale: Locale = .current) -> String? {
        guard WorkingCountry.confirmed(d) == nil, context.country == CaseCountry.unspecified else { return nil }
        return WorkingCountry.suggestion(locale)
    }

    // MARK: What the profession decides

    var persona: WorkPersona? { context.persona }
    var word: String { persona?.caseWord ?? "case" }
    var referenceLabels: [String] { persona?.referenceLabels ?? [] }
    var takesInReports: Bool { ShellWords.for(persona).takesInReports }
    var sectionTitle: String { (persona?.caseNoun ?? .case).newSheetSection() }
    var issueWord: String { PersonaLanguage.for(persona).issue }

    /// Examples from the case's own world.
    var examples: (question: String, title: String) {
        switch persona {
        case .lawyer?: return (CaseContextText.text("new.example.lawyer.q", "e.g. Did the contractor breach the delivery terms?"), CaseContextText.text("new.example.lawyer.t", "e.g. Harbour v Wells"))
        case .journalist?, .contentCreator?: return (CaseContextText.text("new.example.journalist.q", "e.g. Is the mayor's claim about the budget true?"), CaseContextText.text("new.example.journalist.t", "e.g. Budget claim check"))
        case .siu?: return (CaseContextText.text("new.example.siu.q", "e.g. Was the reported theft staged?"), CaseContextText.text("new.example.siu.t", "e.g. Claim 4471 — vehicle theft"))
        case .forensicAccountant?: return (CaseContextText.text("new.example.accountant.q", "e.g. Where did the missing 2 million go?"), CaseContextText.text("new.example.accountant.t", "e.g. Missing funds — FY2026"))
        case .researcher?: return (CaseContextText.text("new.example.researcher.q", "e.g. Were the figures in the paper manipulated?"), CaseContextText.text("new.example.researcher.t", "e.g. Figure 3 integrity question"))
        case .genealogist?: return (CaseContextText.text("new.example.genealogist.q", "e.g. Is John Mills the son of Ann Reid?"), CaseContextText.text("new.example.genealogist.t", "e.g. Mills–Reid descent"))
        case .individual?: return (CaseContextText.text("new.example.individual.q", "e.g. Is my landlord right to keep my deposit?"), CaseContextText.text("new.example.individual.t", "e.g. Flat deposit dispute"))
        case .investigator?, .compliance?, nil: return (CaseContextText.text("new.example.investigator.q", "e.g. Who approved the second payment to Supplier ABC?"), CaseContextText.text("new.example.investigator.t", "e.g. Complaint against the night-shift supervisor"))
        }
    }

    // MARK: Changing the profession

    /// The entered values the profession `p` would not use ("Client reference: CL-77"), so the person is asked first.
    func conflicts(changingTo p: WorkPersona?) -> [String] {
        let next = Set(p?.referenceLabels ?? [])
        var out: [String] = []
        for label in referenceLabels + keptLabels.sorted() where !next.contains(label) {
            let v = (references[label] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty, !out.contains(label + ": " + v) { out.append(label + ": " + v) }
        }
        if takesInReports, !ShellWords.for(p).takesInReports {
            for (label, value) in intakeValues() { out.append(label + ": " + value) }
        }
        return out
    }

    private func intakeValues() -> [(String, String)] {
        var out: [(String, String)] = []
        func add(_ label: String, _ v: String?) {
            let t = (v ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { out.append((label, t)) }
        }
        add(CaseContextText.text("new.intake.reportedBy", "Reported by"), intake.complainant)
        add(CaseContextText.text("new.intake.summary", "What was reported"), intake.allegationSummary)
        add(CaseContextText.text("new.intake.people", "People named"), intake.peopleNamed)
        return out
    }

    /// Change the case's profession: its assignment, procedure and (unless the person chose one) its template follow; the
    /// values the new profession does not use are kept (filed under their own labels) or dropped, as the person decided.
    mutating func setProfession(_ p: WorkPersona?, keep: Bool) {
        let leaving = referenceLabels + keptLabels.sorted()
        let next = Set(p?.referenceLabels ?? [])
        let dropIntake = takesInReports && !ShellWords.for(p).takesInReports
        context.personaID = p?.rawValue
        context.assignmentID = CaseAssignmentCatalog.defaultID(forPersona: p?.rawValue)
        context = ProcedureLoader.pinned(context)
        if !templateChosen { templateID = p?.defaultSubject ?? "" }
        for label in leaving where !next.contains(label) {
            let filled = !(references[label] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if keep, filled { keptLabels.insert(label) } else { references[label] = nil; keptLabels.remove(label) }
        }
        if dropIntake, !keep {
            intake.complainant = nil; intake.complainantContact = nil; intake.allegationSummary = nil; intake.peopleNamed = nil
        }
    }

    mutating func chooseTemplate(_ id: String) {
        templateID = id
        templateChosen = true
    }

    // MARK: What is saved

    /// The reference fields shown: this profession's, then any kept from another.
    var filedLabels: [String] { referenceLabels + keptLabels.sorted().filter { !referenceLabels.contains($0) } }

    /// The references filed with the case: this profession's, then any kept from another, each only when filled.
    func filedReferences() -> [CaseReference] {
        filedLabels.compactMap { label in
            let v = (references[label] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return v.isEmpty ? nil : CaseReference(label: label, value: v)
        }
    }

    /// What will be created, line by line (before "Create").
    func preview(userTemplates: [WorkflowTemplateVersion] = []) -> [String] {
        var out: [String] = []
        let name = FirstCaseEntry.title(question: question, typed: title)
        if !name.isEmpty { out.append(String(format: CaseContextText.text("new.preview.title", "Title: %@"), name)) }
        out.append(String(format: CaseContextText.text("new.preview.context", "Worked as: %@"), context.summary))
        let refs = filedReferences().map { $0.label + " " + $0.value }
        if !refs.isEmpty { out.append(String(format: CaseContextText.text("new.preview.references", "References: %@"), refs.joined(separator: "; "))) }
        if let t = CaseTemplate.template(id: templateID) {
            out.append(String(format: CaseContextText.text("new.preview.template", "From “%@”: %@ tasks with due dates, a plan you can edit and starter %@ wording. Nothing is decided for you."),
                              t.displayTitle, String(t.tasks.count), issueWord))
        } else if case .user(let versionID)? = WorkflowTemplateChoice(id: templateID), let v = userTemplates.first(where: { $0.id == versionID }) {
            out.append(String(format: CaseContextText.text("new.preview.userTemplate", "From your template “%@” (version %@): %@. Due dates are counted from today and proposed for you to confirm."),
                              v.name, String(v.version), v.body.summary))
        } else {
            out.append(CaseContextText.text("new.preview.empty", "No template: the case starts with no tasks, no plan and no starter wording. You add them when you are ready."))
        }
        return out
    }
}
