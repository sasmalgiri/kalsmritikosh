//
//  CaseWorkflowTool.swift
//  Kalsmritikosh
//
//  Case workflow (owner 2026-12-10: "we need each case inner workflow to be saved as well so user can later manipulate them").
//  Case tools ▸ Way of working: the case's plan, questions, tasks (in the person's order, with status, due date, who does each
//  and each task's own history), automation, saved views and the templates it used — all editable in place through the case
//  services (their access checks apply; every change is in the case log; nothing is deleted). "Save as a template…" keeps the
//  structure and says what was left out; "Use a template…" adds what the case lacks and says what it added and skipped.
//

import SwiftUI
import os

struct CaseWorkflowTool: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let workspaceID: UUID
    let actor: String
    var openAutomation: (() -> Void)? = nil

    @State private var state: CaseToolState = .loading
    @State private var workflow: CaseWorkflow?
    @State private var plan = CasePlan()
    @State private var newQuestion = ""
    @State private var newTask = ""
    @State private var newTaskDays = 7
    @State private var newTaskHasDue = true
    @State private var notice: String?
    @State private var editing: CaseWorkflowTask?
    @State private var rewording: CaseAllegation?
    @State private var showSave = false
    @State private var showUse = false
    @State private var showTemplates = false
    @State private var historyOpen: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button("Save as a template…") { showSave = true }.caseMapControlHelp("Save as a template…")
                    .accessibilityIdentifier("workflow.saveAsTemplate")
                Button("Use a template…") { showUse = true }.caseMapControlHelp("Use a template…")
                    .accessibilityIdentifier("workflow.useTemplate")
                Button("Manage templates…") { showTemplates = true }.caseMapControlHelp("Manage templates…")
                Spacer()
                Button("Refresh") { Task { await load() } }.controlSize(.small)
            }
            CaseToolStateView(state: state)
            if let notice { Text(notice).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("workflow.notice") }
            if let w = workflow { content(w) }
        }
        .task { await load() }
        .sheet(item: $editing) { t in
            CaseWorkflowTaskSheet(item: t, caseID: caseID, actor: actor) { message in
                editing = nil
                if let message { notice = message }
                Task { await load() }
            }
            .environment(appState)
        }
        .sheet(item: $rewording) { a in
            CaseWorkflowQuestionSheet(question: a, caseID: caseID, actor: actor) { message in
                rewording = nil
                if let message { notice = message }
                Task { await load() }
            }
            .environment(appState)
        }
        .sheet(isPresented: $showSave) {
            CaseWorkflowSaveSheet(caseID: caseID, actor: actor) { message in
                showSave = false
                if let message { notice = message }
                Task { await load() }
            }
            .environment(appState)
        }
        .sheet(isPresented: $showUse) {
            CaseWorkflowUseSheet(caseID: caseID, workspaceID: workspaceID, actor: actor, openedAt: workflow?.openedAt ?? Date()) { message in
                showUse = false
                if let message { notice = message }
                Task { await load() }
            }
            .environment(appState)
        }
        .sheet(isPresented: $showTemplates) {
            WorkflowTemplatesView { showTemplates = false }.environment(appState)
        }
    }

    @ViewBuilder private func content(_ w: CaseWorkflow) -> some View {
        // Where it came from.
        VStack(alignment: .leading, spacing: 4) {
            Text("Templates this case used").font(.headline)
            if w.uses.isEmpty {
                Text(Self.noUsesLine(w))
                    .font(.callout).foregroundStyle(.secondary)
            }
            ForEach(w.uses) { u in
                VStack(alignment: .leading, spacing: 1) {
                    Text(u.line).font(.callout)
                    Text(u.report.sentence).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        Divider()
        // The plan.
        VStack(alignment: .leading, spacing: 6) {
            Text("Plan").font(.headline)
            planField(String(localized: "Method", bundle: L10n.bundle, comment: "Case plan field"), \.method)
            planField(String(localized: "Evidence to collect", bundle: L10n.bundle), \.evidenceToCollect)
            planField(String(localized: "Interviews or people to speak to", bundle: L10n.bundle), \.interviewsToHold)
            planField(String(localized: "Notes", bundle: L10n.bundle), \.notes)
            HStack {
                Spacer()
                Button("Save plan") { Task { await run(String(localized: "saving the plan", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) { svc in try await svc.savePlan(caseID: caseID, plan: plan, actor: actor) } } }
                    .disabled(reason: plan == w.plan ? String(localized: "The plan has not changed.", bundle: L10n.bundle) : nil)
            }
        }
        Divider()
        questions(w)
        Divider()
        tasks(w)
        Divider()
        // Automation and the map.
        VStack(alignment: .leading, spacing: 6) {
            Text("Automation and the map").font(.headline)
            if let a = w.automation {
                Text(Self.automationLine(a))
                    .font(.callout)
            } else {
                Text("The automation setting could not be read.").font(.callout).foregroundStyle(.secondary)
            }
            if let openAutomation { Button("Change automation") { openAutomation() }.controlSize(.small) }
            let layout = CaseWorkspaceStore.load(caseID: caseID, defaults: AppDefaults.store).map?.storyLayout
            Text(Self.layoutLine(layout))
                .font(.callout).foregroundStyle(.secondary)
            if w.views.isEmpty {
                Text("No saved views.").font(.callout).foregroundStyle(.secondary)
            } else {
                let viewNames = w.views.map(\.name).joined(separator: ", ")
                Text(String(localized: "Saved views: \(viewNames)", bundle: L10n.bundle, comment: "Way of working; the argument is a list of saved view names")).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func questions(_ w: CaseWorkflow) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Questions").font(.headline)
            if w.questions.isEmpty { Text("No questions yet. Add one below.").font(.callout).foregroundStyle(.secondary) }
            ForEach(w.questions) { a in
                HStack(alignment: .firstTextBaseline) {
                    Text(a.label).font(.callout.monospacedDigit().bold())
                    Text(a.text).font(.callout).strikethrough(a.disposition == .withdrawn).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Text(a.disposition.label).font(.caption).foregroundStyle(.secondary)
                    if a.disposition == .pending {
                        Button("Change…") { rewording = a }.controlSize(.small)
                            .accessibilityLabel("Change or withdraw \(a.label)")
                    }
                }
                .accessibilityElement(children: .contain)
            }
            HStack {
                TextField("Add a question", text: $newQuestion)
                Button("Add") {
                    let text = newQuestion
                    newQuestion = ""
                    Task { await run(String(localized: "adding a question", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) { svc in _ = try await svc.caseFiles.file.addAllegation(caseID: caseID, text: text, actor: actor) } }
                }
                .disabled(reason: newQuestion.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "No question typed.", bundle: L10n.bundle) : nil, remedy: String(localized: "Type the question first.", bundle: L10n.bundle))
            }
        }
    }

    @ViewBuilder private func tasks(_ w: CaseWorkflow) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tasks, in the order they are worked").font(.headline)
            Text(w.orderSet ? "In the order you gave them." : "By due date until you move one.").font(.caption).foregroundStyle(.secondary)
            if w.tasks.isEmpty {
                CaseToolStateView(state: .empty(what: String(localized: "No tasks yet.", bundle: L10n.bundle), next: String(localized: "Add one below, or use a template.", bundle: L10n.bundle)))
            }
            ForEach(Array(w.tasks.enumerated()), id: \.element.id) { index, t in
                taskRow(t, index: index, count: w.tasks.count)
            }
            HStack {
                TextField("Add a task", text: $newTask)
                Toggle("Due in", isOn: $newTaskHasDue).toggleStyle(.platformCheckbox)
                Stepper("\(newTaskDays) days", value: $newTaskDays, in: 0...365).fixedSize()
                    .disabled(!newTaskHasDue)
                Button("Add task") {
                    let title = newTask, days = newTaskHasDue ? newTaskDays : nil
                    newTask = ""
                    Task {
                        await run(String(localized: "adding a task", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) { svc in
                            let due = days.flatMap { Calendar.current.date(byAdding: .day, value: $0, to: Date()) }
                            _ = try await svc.caseFiles.addTask(caseID: caseID, workspaceID: workspaceID, title: title, assignee: actor, due: due, actor: actor)
                        }
                    }
                }
                .disabled(reason: newTask.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "No task typed.", bundle: L10n.bundle) : nil, remedy: String(localized: "Type the task first.", bundle: L10n.bundle))
            }
        }
    }

    private func taskRow(_ t: CaseWorkflowTask, index: Int, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Button { Task { await move(t.id, -1) } } label: { Image(systemName: "chevron.up") }
                    .buttonStyle(.borderless).disabled(index == 0)
                    .accessibilityLabel("Move \(t.task.title) up").caseMapControlHelp("Move up")
                Button { Task { await move(t.id, 1) } } label: { Image(systemName: "chevron.down") }
                    .buttonStyle(.borderless).disabled(index == count - 1)
                    .accessibilityLabel("Move \(t.task.title) down").caseMapControlHelp("Move down")
                Text("\(index + 1).").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                Text(t.task.title).font(.callout).strikethrough(t.isWithdrawn || t.task.status == .completed).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Change…") { editing = t }.controlSize(.small).accessibilityLabel("Change \(t.task.title)")
            }
            HStack(spacing: 10) {
                Text(CaseActionWords.title(t.task.status.rawValue)).foregroundStyle(t.isWithdrawn ? .secondary : .primary)
                if let d = t.due { Text("Due \(d.value.date.formatted(date: .abbreviated, time: .omitted))") }
                else if let p = t.proposedDue {
                    Text("Proposed due \(p.value.date.formatted(date: .abbreviated, time: .omitted))").foregroundStyle(.orange)
                    Button("Confirm due date") {
                        Task { await run(String(localized: "confirming the due date", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) { svc in try await svc.confirmProposedDue(caseID: caseID, taskID: t.id, actor: actor) } }
                    }
                    .buttonStyle(.platformLink).caseMapControlHelp("Confirm due date")
                } else { Text("No due date").foregroundStyle(.secondary) }
                if let owner = t.task.owner { Text("Who: \(owner)").foregroundStyle(.secondary) } else { Text("Who: not chosen").foregroundStyle(.secondary) }
            }
            .font(.caption)
            .padding(.leading, 46)
            DisclosureGroup("History (\(t.history.count))", isExpanded: Binding(get: { historyOpen.contains(t.id) },
                                                                               set: { if $0 { historyOpen.insert(t.id) } else { historyOpen.remove(t.id) } })) {
                ForEach(t.history) { h in
                    Text("\(h.at.formatted(date: .abbreviated, time: .shortened)) · \(h.by): \(h.line)")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.caption)
            .padding(.leading, 46)
            .caseMapControlHelp("Task history")
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Move up") { Task { await move(t.id, -1) } }
        .accessibilityAction(named: "Move down") { Task { await move(t.id, 1) } }
        .accessibilityAction(named: "Change") { editing = t }
    }

    private static func noUsesLine(_ w: CaseWorkflow) -> String {
        guard let builtIn = w.builtIn else {
            return String(localized: "None yet. “Use a template…” adds one; nothing in the case is overwritten.", bundle: L10n.bundle)
        }
        let title = builtIn.title
        return String(localized: "Set up with “\(title)” (built in), before templates were recorded.", bundle: L10n.bundle, comment: "Way of working; the argument is a built-in template's title")
    }

    private static func automationLine(_ a: CaseAutomationPolicyVersion) -> String {
        let summary = WorkflowTemplateAutomation(a.policy).summary
        if a.version == 0 {
            return String(localized: "\(summary) (the standard setting; never changed for this case)", bundle: L10n.bundle, comment: "Way of working; the argument is the automation setting in words")
        }
        let version = a.version
        return String(localized: "\(summary) (setting \(version))", bundle: L10n.bundle, comment: "Way of working; arguments: the automation setting in words, its version number")
    }

    private static func layoutLine(_ layout: String?) -> String {
        if let title = layout.flatMap(CaseMapStoryLayout.Kind.init(rawValue:))?.title {
            return String(localized: "Map layout: \(title). Choose it beside the map's strip.", bundle: L10n.bundle, comment: "Way of working; the argument is the map layout's name")
        }
        return String(localized: "Map layout: your profession's own. Choose it beside the map's strip.", bundle: L10n.bundle)
    }

    private func planField(_ title: String, _ kp: WritableKeyPath<CasePlan, String?>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(title, text: Binding(get: { plan[keyPath: kp] ?? "" }, set: { plan[keyPath: kp] = $0.isEmpty ? nil : $0 }), axis: .vertical).lineLimit(1...5)
                .labelsHidden()
        }
    }

    private func move(_ id: UUID, _ by: Int) async {
        await run(String(localized: "moving the task", bundle: L10n.bundle, comment: "An action, completing: Ask the case's owner to give you a role that allows …")) { svc in try await svc.moveTask(caseID: caseID, taskID: id, by: by, actor: actor) }
    }

    private func run(_ doing: String, _ body: @escaping @Sendable (CaseWorkflowService) async throws -> Void) async {
        guard let svc = appState.caseWorkflow else { state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then choose Refresh.", bundle: L10n.bundle)); return }
        do { try await body(svc); await load() } catch {
            KalsmritikoshLog.ui.error("Way of working: \(doing, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            state = .from(error, doing: doing)
        }
    }

    private func load() async {
        guard let svc = appState.caseWorkflow else { state = .failed(reason: String(localized: "the library isn't open yet.", bundle: L10n.bundle), next: String(localized: "Wait for the case to finish opening, then choose Refresh.", bundle: L10n.bundle)); return }
        do {
            let w = try await svc.workflow(caseID: caseID)
            workflow = w
            plan = w.plan
            state = .ready
        } catch {
            KalsmritikoshLog.ui.error("Way of working not read: \(error.localizedDescription, privacy: .public)")
            state = .from(error, doing: String(localized: "reading the way this case is worked", bundle: L10n.bundle))
        }
    }
}

// MARK: - Change a task

struct CaseWorkflowTaskSheet: View {
    @Environment(AppState.self) private var appState
    let item: CaseWorkflowTask
    let caseID: UUID
    let actor: String
    let done: (String?) -> Void
    @State private var title = ""
    @State private var who = ""
    @State private var hasDue = false
    @State private var due = Date()
    @State private var status: ProfessionalTaskStatus = .open
    @State private var withdrawReason = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Change the task").font(.title3.bold())
            Form {
                TextField("Name", text: $title)
                TextField("Who does it (empty: not chosen)", text: $who)
                Toggle("Due date", isOn: $hasDue)
                if hasDue { DatePicker("Due", selection: $due, displayedComponents: .date) }
                if !item.isWithdrawn {
                    Picker("Status", selection: $status) {
                        ForEach([ProfessionalTaskStatus.open, .inProgress, .waiting, .blocked, .completed], id: \.self) { Text(CaseActionWords.title($0.rawValue)).tag($0) }
                    }
                }
            }
            .formStyle(.grouped)
            if item.isWithdrawn {
                Text("This task is withdrawn. Reopen it to work on it again; its history is kept.").font(.callout).foregroundStyle(.secondary)
            } else {
                HStack {
                    TextField("Why it is withdrawn", text: $withdrawReason)
                    Button("Withdraw task…") { Task { await withdraw() } }.caseMapControlHelp("Withdraw task…")
                        .disabled(reason: withdrawReason.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "No reason typed.", bundle: L10n.bundle) : nil, remedy: String(localized: "Type why it is withdrawn.", bundle: L10n.bundle))
                }
            }
            if let error { Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                if item.isWithdrawn || item.task.status == .completed {
                    Button("Reopen") { Task { await reopen() } }
                }
                Spacer()
                Button("Cancel") { done(nil) }.keyboardShortcut(.cancelAction)
                Button("Save") { Task { await save() } }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .platformFrame(width: 520)
        .onAppear {
            title = item.task.title; who = item.task.owner ?? ""
            hasDue = item.due != nil; due = item.due?.value.date ?? item.proposedDue?.value.date ?? Date()
            status = item.task.status
        }
    }

    private func save() async {
        guard let svc = appState.caseWorkflow else { error = String(localized: "The library isn't open yet.", bundle: L10n.bundle); return }
        do {
            var changed: [String] = []
            if title.trimmingCharacters(in: .whitespacesAndNewlines) != item.task.title {
                try await svc.renameTask(caseID: caseID, taskID: item.id, title: title, actor: actor); changed.append(String(localized: "name", bundle: L10n.bundle, comment: "A part of a task that changed, in a list: Changed: name, due date"))
            }
            if who.trimmingCharacters(in: .whitespacesAndNewlines) != (item.task.owner ?? "") {
                try await svc.setTaskAssignee(caseID: caseID, taskID: item.id, assignee: who, actor: actor); changed.append(String(localized: "who does it", bundle: L10n.bundle, comment: "A part of a task that changed, in a list: Changed: name, due date"))
            }
            if hasDue, item.due.map({ !Calendar.current.isDate($0.value.date, inSameDayAs: due) }) ?? true {
                try await svc.caseFiles.setDue(caseID: caseID, taskID: item.id, due: due, actor: actor); changed.append(String(localized: "due date", bundle: L10n.bundle, comment: "A part of a task that changed, in a list: Changed: name, due date"))
            }
            if !item.isWithdrawn, status != item.task.status {
                if status == .completed { try await svc.caseFiles.completeTask(caseID: caseID, taskID: item.id, actor: actor) }
                else if item.task.status == .completed { try await svc.caseFiles.reopenTask(caseID: caseID, taskID: item.id, actor: actor) }
                else { try await svc.caseFiles.setTaskStatus(caseID: caseID, taskID: item.id, to: status, actor: actor) }
                changed.append(String(localized: "status", bundle: L10n.bundle, comment: "A part of a task that changed, in a list: Changed: name, due date"))
            }
            if changed.isEmpty {
                done(String(localized: "Nothing changed.", bundle: L10n.bundle))
            } else {
                let list = changed.joined(separator: ", ")
                done(String(localized: "Changed: \(list). The earlier values are in the task's history.", bundle: L10n.bundle, comment: "After changing a task; the argument is the list of parts changed"))
            }
        } catch {
            KalsmritikoshLog.ui.error("Task change failed: \(error.localizedDescription, privacy: .public)")
            self.error = error.localizedDescription
        }
    }

    private func withdraw() async {
        guard let svc = appState.caseWorkflow else { return }
        do { try await svc.withdrawTask(caseID: caseID, taskID: item.id, reason: withdrawReason, actor: actor); done(String(localized: "The task is withdrawn and kept in the case with your reason.", bundle: L10n.bundle)) }
        catch { KalsmritikoshLog.ui.error("Task withdraw failed: \(error.localizedDescription, privacy: .public)"); self.error = error.localizedDescription }
    }

    private func reopen() async {
        guard let svc = appState.caseWorkflow else { return }
        do { try await svc.caseFiles.reopenTask(caseID: caseID, taskID: item.id, actor: actor); done(String(localized: "The task is open again.", bundle: L10n.bundle)) }
        catch { KalsmritikoshLog.ui.error("Task reopen failed: \(error.localizedDescription, privacy: .public)"); self.error = error.localizedDescription }
    }
}

// MARK: - Change a question

struct CaseWorkflowQuestionSheet: View {
    @Environment(AppState.self) private var appState
    let question: CaseAllegation
    let caseID: UUID
    let actor: String
    let done: (String?) -> Void
    @State private var text = ""
    @State private var reason = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Change \(question.label)").font(.title3.bold())
            TextField("Wording", text: $text, axis: .vertical).lineLimit(2...6)
            Text("The earlier wording is kept with the change.").font(.caption).foregroundStyle(.secondary)
            HStack {
                TextField("Why it is withdrawn", text: $reason)
                Button("Withdraw question…") { Task { await withdraw() } }
                    .disabled(reason: reason.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "No reason typed.", bundle: L10n.bundle) : nil, remedy: String(localized: "Type why it is withdrawn.", bundle: L10n.bundle))
            }
            if let error { Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                Button("Cancel") { done(nil) }.keyboardShortcut(.cancelAction)
                Button("Save wording") { Task { await save() } }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .platformFrame(width: 520)
        .onAppear { text = question.text }
    }

    private func save() async {
        guard let svc = appState.caseWorkflow else { error = String(localized: "The library isn't open yet.", bundle: L10n.bundle); return }
        do {
            guard text.trimmingCharacters(in: .whitespacesAndNewlines) != question.text else { done(nil); return }
            try await svc.caseFiles.file.reviseAllegation(caseID: caseID, allegationID: question.id, text: text, actor: actor)
            let label = question.label
            done(String(localized: "\(label) reworded; the earlier wording is kept in the case record.", bundle: L10n.bundle, comment: "The argument is the question's label, e.g. Q2"))
        } catch { KalsmritikoshLog.ui.error("Question change failed: \(error.localizedDescription, privacy: .public)"); self.error = error.localizedDescription }
    }

    private func withdraw() async {
        guard let svc = appState.caseWorkflow else { return }
        do { try await svc.withdrawQuestion(caseID: caseID, allegationID: question.id, reason: reason, actor: actor); let label = question.label; done(String(localized: "\(label) is withdrawn and kept in the case.", bundle: L10n.bundle, comment: "The argument is the question's label, e.g. Q2")) }
        catch { KalsmritikoshLog.ui.error("Question withdraw failed: \(error.localizedDescription, privacy: .public)"); self.error = error.localizedDescription }
    }
}

// MARK: - Save as a template

struct CaseWorkflowSaveSheet: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let actor: String
    let done: (String?) -> Void
    @State private var name = ""
    @State private var about = ""
    @State private var profession: String = WorkProfile.persona(AppDefaults.store)?.rawValue ?? ""
    @State private var subject: String = WorkProfile.subject(AppDefaults.store) ?? ""
    @State private var templates: [WorkflowTemplateSummary] = []
    @State private var newVersionOf: UUID?
    @State private var preview: (body: WorkflowTemplateBody, leftOut: [WorkflowLeftOut])?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Save this case's way of working as a template").font(.title3.bold())
            Text("A template keeps the structure — the plan's wording, the questions, the tasks with who does them (as a role) and how many days after the start they are due, the automation settings, the map layout and the saved views. Documents, evidence, quotes and people's names are never copied.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Form {
                TextField("Name", text: $name, prompt: Text("e.g. Supplier fraud — my way"))
                TextField("What it is for (optional)", text: $about)
                Picker("Profession", selection: $profession) {
                    Text("Any").tag("")
                    ForEach(WorkProfile.offered(contentCreator: false)) { Text($0.title).tag($0.rawValue) }
                }
                Picker("What it is about", selection: $subject) {
                    Text("Anything").tag("")
                    ForEach(CaseTemplate.all) { Text($0.displayTitle).tag($0.id) }
                }
                Picker("Save as", selection: $newVersionOf) {
                    Text("A new template").tag(UUID?.none)
                    ForEach(templates.filter { !$0.withdrawn }) { t in Text("The next version of “\(t.latest?.name ?? "")”").tag(Optional(t.templateID)) }
                }
            }
            .formStyle(.grouped)
            if let preview {
                VStack(alignment: .leading, spacing: 4) {
                    let holds = preview.body.summary
                    Text(String(localized: "It will hold: \(holds).", bundle: L10n.bundle, comment: "Save as template; the argument is what the template will contain")).font(.callout)
                    Text(WorkflowLeftOut.sentence(preview.leftOut) ?? String(localized: "Nothing had to be left out.", bundle: L10n.bundle)).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("workflow.leftOut")
                }
            }
            if let error { Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                Button("Cancel") { done(nil) }.keyboardShortcut(.cancelAction)
                Button("Save template") { Task { await save() } }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                    .disabled(reason: name.trimmingCharacters(in: .whitespaces).isEmpty && newVersionOf == nil ? String(localized: "The template has no name.", bundle: L10n.bundle) : nil, remedy: String(localized: "Type a name.", bundle: L10n.bundle))
            }
        }
        .padding(20)
        .platformFrame(width: 580)
        .task {
            guard let svc = appState.caseWorkflow else { return }
            do {
                templates = try await svc.library.templates()
                let layout = CaseWorkspaceStore.load(caseID: caseID, defaults: AppDefaults.store).map?.storyLayout
                preview = try await svc.templateBody(caseID: caseID, storyLayout: layout)
            } catch {
                KalsmritikoshLog.ui.error("Save as template preview failed: \(error.localizedDescription, privacy: .public)")
                self.error = error.localizedDescription
            }
        }
    }

    private func save() async {
        guard let svc = appState.caseWorkflow else { error = String(localized: "The library isn't open yet.", bundle: L10n.bundle); return }
        let layout = CaseWorkspaceStore.load(caseID: caseID, defaults: AppDefaults.store).map?.storyLayout
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = typed.isEmpty ? (templates.first { $0.templateID == newVersionOf }?.latest?.name ?? "") : typed
        do {
            let out = try await svc.saveAsTemplate(caseID: caseID, name: finalName, description: about.isEmpty ? nil : about,
                                                   profession: profession.isEmpty ? nil : profession, subject: subject.isEmpty ? nil : subject,
                                                   storyLayout: layout, templateID: newVersionOf, actor: actor)
            let savedName = out.version.name, savedVersion = out.version.version
            let saved = String(localized: "Saved “\(savedName)” (version \(savedVersion)).", bundle: L10n.bundle, comment: "After saving a template; arguments: its name, its version number")
            let leftOut = WorkflowLeftOut.sentence(out.leftOut) ?? String(localized: "Nothing had to be left out.", bundle: L10n.bundle)
            done("\(saved) \(leftOut)")
        } catch {
            KalsmritikoshLog.ui.error("Save as template failed: \(error.localizedDescription, privacy: .public)")
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Use a template

/// The templates a case can use: built in and the person's own (their latest version), together and marked.
struct WorkflowTemplatePicker: View {
    let templates: [WorkflowTemplateSummary]
    @Binding var choice: String
    var label = String(localized: "Template", bundle: L10n.bundle)
    var body: some View {
        Picker(label, selection: $choice) {
            Text("Choose a template").tag("")
            Section("Built in") {
                ForEach(CaseTemplate.all) { Text("\($0.displayTitle) (built in)").tag(WorkflowTemplateChoice.builtIn($0.id).id) }
            }
            if !templates.isEmpty {
                Section("Your templates") {
                    ForEach(templates.filter { !$0.withdrawn }) { t in
                        if let v = t.latest { Text("\(v.name) (yours, version \(v.version))").tag(WorkflowTemplateChoice.user(versionID: v.id).id) }
                    }
                }
            }
        }
    }
}

struct CaseWorkflowUseSheet: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let workspaceID: UUID
    let actor: String
    let openedAt: Date
    let done: (String?) -> Void
    @State private var templates: [WorkflowTemplateSummary] = []
    @State private var choice = ""
    @State private var fromOpening = false
    @State private var error: String?
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Use a template on this case").font(.title3.bold())
            Text("Adds what the template has and this case does not: the plan's empty parts, questions, tasks, automation settings and saved views. Nothing in the case is overwritten or added twice; you are told what was added and what was left as it was.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Form {
                WorkflowTemplatePicker(templates: templates, choice: $choice)
                Picker("Count due dates from", selection: $fromOpening) {
                    Text("Today").tag(false)
                    Text("The day the case was opened (\(openedAt.formatted(date: .abbreviated, time: .omitted)))").tag(true)
                }
                .pickerStyle(.platformRadioGroup)
            }
            .formStyle(.grouped)
            Text("Due dates are proposed; confirm each one in the task list.").font(.caption).foregroundStyle(.secondary)
            if let error { Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                Button("Cancel") { done(nil) }.keyboardShortcut(.cancelAction)
                Button("Apply to this case") { Task { await apply() } }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                    .disabled(reason: applyBlocked, remedy: String(localized: "Choose a template.", bundle: L10n.bundle))
            }
        }
        .padding(20)
        .platformFrame(width: 580)
        .task {
            do { templates = try await appState.caseWorkflow?.library.templates(includeWithdrawn: false) ?? [] } catch {
                KalsmritikoshLog.ui.error("Templates not read: \(error.localizedDescription, privacy: .public)")
                self.error = error.localizedDescription
            }
        }
    }

    private var applyBlocked: String? {
        if choice.isEmpty { return String(localized: "No template chosen.", bundle: L10n.bundle) }
        return working ? String(localized: "It is being applied.", bundle: L10n.bundle) : nil
    }

    private func apply() async {
        guard let svc = appState.caseWorkflow, let c = WorkflowTemplateChoice(id: choice) else { return }
        working = true; defer { working = false }
        do {
            let layout = CaseWorkspaceStore.load(caseID: caseID, defaults: AppDefaults.store).map?.storyLayout
            // The case tools sit over the open map, which keeps its own layout choice: a template's layout is named, not set.
            let r = try await svc.apply(c, caseID: caseID, workspaceID: workspaceID, start: fromOpening ? openedAt : Date(), currentStoryLayout: layout,
                                        mapIsOpen: true, actor: actor)
            done(r.sentence)
        } catch {
            KalsmritikoshLog.ui.error("Template not applied: \(error.localizedDescription, privacy: .public)")
            self.error = error.localizedDescription
        }
    }
}
