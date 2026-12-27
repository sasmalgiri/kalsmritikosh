//
//  WorkflowTemplatesView.swift
//  Kalsmritikosh
//
//  Case workflow (owner 2026-12-10) — "Manage templates": the person's own ways of working beside the app's built-in ones.
//  Each template lists its versions (every save is a new version; the earlier ones stay and can be opened); Edit makes the
//  next version, Duplicate a new template, Withdraw stops offering it (nothing is deleted; Bring back undoes it), Compare
//  says what changed between two versions, Export writes a file with the version and a checksum (with its receipt), and
//  Import checks a file and refuses one that was changed or carries case content. Reached from Case tools ▸ Way of working,
//  the New case sheet and ⌘K ("Manage templates").
//

import SwiftUI
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import UniformTypeIdentifiers
import os

struct WorkflowTemplatesView: View {
    @Environment(AppState.self) private var appState
    /// The template chosen when the screen opens ("user:<template id>" or "builtin:<id>"; nil: none).
    var initialSelection: String? = nil
    /// A version compared with the shown one when the screen opens (pictures of the screen; nil: none).
    var initialCompare: (older: UUID, newer: UUID)? = nil
    let close: () -> Void
    @State private var templates: [WorkflowTemplateSummary] = []
    @State private var selected: String?
    @State private var versionShown: UUID?
    @State private var compareWith: UUID?
    @State private var compareLines: [String]?
    @State private var notice: String?
    @State private var error: String?
    @State private var editing: WorkflowTemplateEditorInput?
    @State private var withdrawReason = ""

    private var actor: String { InvestigatorProfile.name }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Templates — ways of working", systemImage: "list.bullet.rectangle").font(.headline)
                Spacer()
                Button("Import…") { importFile() }.caseMapControlHelp("Import a template…")
                Button("Help") { SurfaceOpener.openHelp("task-workflow-templates") }.buttonStyle(.platformLink)
                Button("Close") { close() }.keyboardShortcut(.cancelAction)
            }
            .padding(12)
            Divider()
            PlatformPanes {
                List(selection: $selected) {
                    Section("Your templates") {
                        if templates.isEmpty {
                            Text("None yet. Save one from a case (Case tools ▸ Way of working), copy a built-in one, or import a file.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(templates) { t in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(t.latest?.name ?? String(localized: "Template", bundle: L10n.bundle)).strikethrough(t.withdrawn)
                                Text(verbatim: Self.versionsLine(t)).font(.caption).foregroundStyle(.secondary)
                            }
                            .tag("user:\(t.templateID.uuidString)")
                            .accessibilityElement(children: .combine)
                        }
                    }
                    Section("Built in") {
                        ForEach(CaseTemplate.all) { t in
                            Text(t.title).tag("builtin:\(t.id)").accessibilityLabel("\(t.title), built in")
                        }
                    }
                }
                .platformPaneWidth(260)
                .accessibilityIdentifier("templates.list")
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if let notice { Text(notice).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                        if let error { Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
                        detail
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .platformFrame(width: 900, height: 620)
        .task {
            await load()
            if selected == nil, let initialSelection { selected = initialSelection }
            if let c = initialCompare, let library {
                do {
                    compareLines = try await library.compare(c.older, c.newer)
                    versionShown = c.newer
                } catch { KalsmritikoshLog.ui.error("Template compare failed: \(error.localizedDescription, privacy: .public)") }
            }
        }
        // Choosing another template clears what was shown for the one before (the first choice, on opening, keeps it).
        .onChange(of: selected) { old, _ in if old != nil { versionShown = nil; compareWith = nil; compareLines = nil; withdrawReason = "" } }
        .sheet(item: $editing) { input in
            WorkflowTemplateEditor(input: input) { message in
                editing = nil
                if let message { notice = message }
                Task { await load() }
            }
            .environment(appState)
        }
    }

    @ViewBuilder private var detail: some View {
        if let s = selected, s.hasPrefix("builtin:"), let t = CaseTemplate.template(id: String(s.dropFirst(8))) {
            Text(t.displayTitle).font(.title3.weight(.semibold))
            Text("Built in. It cannot be changed; copy it to make a template of your own.").font(.callout).foregroundStyle(.secondary)
            Button("Copy to my templates") { Task { await copyBuiltIn(t) } }.caseMapControlHelp("Copy to my templates")
            bodyView(WorkflowTemplateBody(builtIn: t))
        } else if let s = selected, s.hasPrefix("user:"), let id = UUID(uuidString: String(s.dropFirst(5))), let t = templates.first(where: { $0.templateID == id }),
                  let latest = t.latest {
            let shown = t.versions.first { $0.id == versionShown } ?? latest
            Text(latest.name).font(.title3.weight(.semibold))
            if let d = latest.description { Text(d).font(.callout) }
            if t.withdrawn, let w = t.states.first {
                Text(Self.withdrawnLine(by: w.by, at: w.at, reason: w.reason))
                    .font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Edit…") { editing = WorkflowTemplateEditorInput(base: latest) }
                    .disabled(reason: t.withdrawn ? String(localized: "The template is withdrawn.", bundle: L10n.bundle) : nil, remedy: String(localized: "Bring it back first.", bundle: L10n.bundle))
                    .caseMapControlHelp("Edit…")
                Button("Duplicate") { Task { await duplicate(shown) } }.caseMapControlHelp("Duplicate")
                Button("Export…") { export(shown) }.caseMapControlHelp("Export a template…")
                if t.withdrawn {
                    Button("Bring back") { Task { await restore(t) } }.caseMapControlHelp("Bring back")
                }
            }
            if !t.withdrawn {
                HStack {
                    TextField("Why it is withdrawn", text: $withdrawReason)
                    Button("Withdraw…") { Task { await withdraw(t) } }
                        .disabled(reason: withdrawReason.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "No reason typed.", bundle: L10n.bundle) : nil, remedy: String(localized: "Type why it is withdrawn.", bundle: L10n.bundle))
                }
            }
            Text("Versions").font(.headline)
            ForEach(t.versions.reversed()) { v in
                HStack {
                    Text("Version \(v.version)").font(.callout.monospacedDigit().bold())
                    Text("\(v.origin.label) · \(v.createdBy) · \(v.createdAt.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Show") { versionShown = v.id; compareLines = nil }.controlSize(.small).disabled(v.id == shown.id)
                        .accessibilityLabel("Show version \(v.version)")
                    Button("Compare with the shown one") { Task { await compare(shown, v) } }.controlSize(.small).disabled(v.id == shown.id)
                        .accessibilityLabel("Compare version \(v.version) with version \(shown.version)").caseMapControlHelp("Compare with the shown one")
                }
                .accessibilityElement(children: .contain)
            }
            if let lines = compareLines {
                VStack(alignment: .leading, spacing: 3) {
                    Text("What changed").font(.headline)
                    if lines.isEmpty { Text("Nothing changed between these two versions.").font(.callout).foregroundStyle(.secondary) }
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, l in Text("• " + l).font(.callout).fixedSize(horizontal: false, vertical: true) }
                }
                .padding(8)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityIdentifier("templates.compare")
            }
            Text("Version \(shown.version)").font(.headline)
            if let left = WorkflowLeftOut.sentence(shown.leftOut) { Text(left).font(.caption).foregroundStyle(.secondary) }
            bodyView(shown.body)
        } else {
            CaseToolStateView(state: .empty(what: (PlatformDevice.isPhone ? String(localized: "Choose a template above.", bundle: L10n.bundle) : String(localized: "Choose a template on the left.", bundle: L10n.bundle)), next: String(localized: "Your templates are first; the built-in ones follow.", bundle: L10n.bundle)))
        }
    }

    @ViewBuilder private func bodyView(_ b: WorkflowTemplateBody) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: "Holds \(b.summary).", bundle: L10n.bundle, comment: "Template detail: what the template holds; the argument is a list of its parts")).font(.callout)
            ForEach(WorkflowTemplatePlan.fields.indices, id: \.self) { i in
                let f = WorkflowTemplatePlan.fields[i]
                if let text = b.plan[keyPath: f.path] {
                    Text("\(f.label): \(text)").font(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
            if !b.questions.isEmpty {
                Text("Questions").font(.callout.bold())
                ForEach(Array(b.questions.enumerated()), id: \.offset) { _, q in Text("• " + q).font(.callout).fixedSize(horizontal: false, vertical: true) }
            }
            if !b.tasks.isEmpty {
                Text("Tasks").font(.callout.bold())
                ForEach(Array(b.tasks.enumerated()), id: \.offset) { i, t in
                    Text(Self.taskLine(i + 1, t))
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let a = b.automation { Text(a.summary).font(.callout) }
            if let l = b.storyLayout {
                let layoutTitle = CaseMapStoryLayout.Kind(rawValue: l)?.title ?? l
                Text(String(localized: "Map layout: \(layoutTitle)", bundle: L10n.bundle, comment: "Template detail: the case map layout the template uses")).font(.callout)
            }
            if !b.views.isEmpty {
                let viewNames = b.views.map(\.name).joined(separator: ", ")
                Text(String(localized: "Saved views: \(viewNames)", bundle: L10n.bundle, comment: "Template detail: names of the saved views, comma-separated")).font(.callout)
            }
        }
    }

    /// "N versions[ · withdrawn]" for the template list.
    static func versionsLine(_ t: WorkflowTemplateSummary) -> String {
        let n = t.versions.count
        if t.withdrawn {
            return String(localized: "\(n) versions · withdrawn", bundle: L10n.bundle, comment: "Template list: number of versions; the template is withdrawn")
        }
        return String(localized: "\(n) versions", bundle: L10n.bundle, comment: "Template list: number of versions")
    }

    static func withdrawnLine(by: String, at: Date, reason: String?) -> String {
        let when = at.formatted(date: .abbreviated, time: .omitted)
        if let reason {
            return String(localized: "Withdrawn by \(by) on \(when): \(reason). It is not offered for new cases; every version is kept.", bundle: L10n.bundle,
                          comment: "Template detail: who withdrew it, the date, then the reason they gave")
        }
        return String(localized: "Withdrawn by \(by) on \(when). It is not offered for new cases; every version is kept.", bundle: L10n.bundle,
                      comment: "Template detail: who withdrew it, then the date")
    }

    /// One task line of a template: number, title, and the optional day and role (each variant a complete phrase).
    static func taskLine(_ n: Int, _ t: WorkflowTemplateTask) -> String {
        let role = t.role?.label
        if let day = t.dueAfterDays, let role {
            return String(localized: "\(n). \(t.title) — day \(day) — \(role)", bundle: L10n.bundle, comment: "Template task: number, title, due day after the case opens, role")
        }
        if let day = t.dueAfterDays {
            return String(localized: "\(n). \(t.title) — day \(day)", bundle: L10n.bundle, comment: "Template task: number, title, due day after the case opens")
        }
        if let role {
            return String(localized: "\(n). \(t.title) — \(role)", bundle: L10n.bundle, comment: "Template task: number, title, role")
        }
        return "\(n). \(t.title)"
    }

    // MARK: Actions

    private var library: CaseWorkflowLibrary? { appState.caseWorkflow?.library }

    private func load() async {
        guard let library else { error = String(localized: "The library isn't open yet.", bundle: L10n.bundle); return }
        do { templates = try await library.templates() } catch {
            KalsmritikoshLog.ui.error("Templates not read: \(error.localizedDescription, privacy: .public)")
            self.error = String(localized: "Your templates could not be read: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }

    private func act(_ doing: String, _ body: () async throws -> String) async {
        do { notice = try await body(); error = nil; await load() } catch {
            KalsmritikoshLog.ui.error("Templates: \(doing, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            self.error = error.localizedDescription
        }
    }

    private func copyBuiltIn(_ t: CaseTemplate) async {
        guard let library else { return }
        await act("copying a built-in template") {
            let v = try await library.save(name: "\(t.title) (my copy)", description: nil, profession: nil, subject: t.id, body: WorkflowTemplateBody(builtIn: t),
                                           origin: .duplicated, actor: actor)
            selected = "user:\(v.templateID.uuidString)"
            return String(localized: "Copied to your templates as “\(v.name)”.", bundle: L10n.bundle)
        }
    }

    private func duplicate(_ v: WorkflowTemplateVersion) async {
        guard let library else { return }
        await act("duplicating a template") {
            let copy = try await library.duplicate(versionID: v.id, actor: actor)
            selected = "user:\(copy.templateID.uuidString)"
            return String(localized: "Duplicated as “\(copy.name)”; the original is unchanged.", bundle: L10n.bundle)
        }
    }

    private func withdraw(_ t: WorkflowTemplateSummary) async {
        guard let library else { return }
        let why = withdrawReason
        await act("withdrawing a template") {
            try await library.withdraw(templateID: t.templateID, reason: why, actor: actor)
            withdrawReason = ""
            return String(localized: "Withdrawn: it is no longer offered for new cases. Every version is kept; “Bring back” undoes it.", bundle: L10n.bundle)
        }
    }

    private func restore(_ t: WorkflowTemplateSummary) async {
        guard let library else { return }
        await act("bringing a template back") {
            try await library.restore(templateID: t.templateID, reason: nil, actor: actor)
            return String(localized: "Brought back: it is offered for new cases again.", bundle: L10n.bundle)
        }
    }

    private func compare(_ a: WorkflowTemplateVersion, _ b: WorkflowTemplateVersion) async {
        guard let library else { return }
        let (older, newer) = a.version <= b.version ? (a, b) : (b, a)
        do { compareLines = try await library.compare(older.id, newer.id); notice = String(localized: "From version \(older.version) to version \(newer.version):", bundle: L10n.bundle) } catch {
            KalsmritikoshLog.ui.error("Template compare failed: \(error.localizedDescription, privacy: .public)")
            self.error = error.localizedDescription
        }
    }

    private func export(_ v: WorkflowTemplateVersion) {
        guard let library else { return }
        let panel = NSSavePanel.makeForSaving()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(v.name) v\(v.version).json".replacingOccurrences(of: "/", with: "-")
        panel.message = String(localized: "The file holds the template, its version and a checksum — no case content.", bundle: L10n.bundle)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            await act("exporting a template") {
                let data = try await library.exportFile(versionID: v.id)
                try data.write(to: url, options: .atomic)
                let receipt: [String: String] = ["kind": "workflow template", "name": v.name, "version": "\(v.version)", "file": url.lastPathComponent,
                                                 "sha256": CaseFileHash.sha256(String(decoding: data, as: UTF8.self)), "exportedBy": actor,
                                                 "exportedAt": ISO8601DateFormatter().string(from: Date())]
                let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys, .prettyPrinted]
                let place = ExportCenterView.writeReceipt(try enc.encode(receipt), besideExport: url)
                return String(localized: "Exported version \(v.version) to \(url.lastPathComponent). \(place)", bundle: L10n.bundle, comment: "Template export notice: version number, file name, then a sentence saying where the receipt was written")
            }
        }
    }

    private func importFile() {
        guard let library else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose a template file. It is checked: a file that was changed or carries case content is refused.", bundle: L10n.bundle)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            await act("importing a template") {
                let data = try Data(contentsOf: url)
                let v = try await library.importFile(data, actor: actor)
                selected = "user:\(v.templateID.uuidString)"
                return String(localized: "Imported “\(v.name)” as a new template (version 1). Its checksum matched and it carries no case content.", bundle: L10n.bundle)
            }
        }
    }
}

// MARK: - The editor (each save is a new version)

struct WorkflowTemplateEditorInput: Identifiable {
    let base: WorkflowTemplateVersion
    var id: UUID { base.id }
}

struct WorkflowTemplateEditor: View {
    @Environment(AppState.self) private var appState
    let input: WorkflowTemplateEditorInput
    let done: (String?) -> Void
    @State private var name = ""
    @State private var about = ""
    @State private var body_ = WorkflowTemplateBody()
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Edit “\(input.base.name)” — saving makes version \(input.base.version + 1)").font(.title3.bold())
            Text("Write the way of working, never a case's content: no people's names, documents, quotes or email addresses (a save that has them is refused). Use roles and placeholders such as [person].")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Name", text: $name)
                    TextField("What it is for", text: $about)
                    Text("Plan").font(.headline)
                    ForEach(WorkflowTemplatePlan.fields.indices, id: \.self) { i in
                        let f = WorkflowTemplatePlan.fields[i]
                        TextField(f.label, text: Binding(get: { body_.plan[keyPath: f.path] ?? "" },
                                                         set: { body_.plan[keyPath: f.path] = $0.isEmpty ? nil : $0 }), axis: .vertical).lineLimit(1...4)
                    }
                    Text("Questions").font(.headline)
                    ForEach(body_.questions.indices, id: \.self) { i in
                        HStack {
                            TextField("Question", text: Binding(get: { body_.questions.indices.contains(i) ? body_.questions[i] : "" },
                                                                set: { if body_.questions.indices.contains(i) { body_.questions[i] = $0 } }))
                            Button { body_.questions.remove(at: i) } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless).accessibilityLabel("Remove question \(i + 1)")
                        }
                    }
                    Button("Add a question") { body_.questions.append("") }.controlSize(.small)
                    Text("Tasks, in order").font(.headline)
                    ForEach(body_.tasks.indices, id: \.self) { i in taskRow(i) }
                    Button("Add a task") { body_.tasks.append(WorkflowTemplateTask(title: "")) }.controlSize(.small)
                }
                .padding(.trailing, 8)
            }
            if let error { Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                Button("Cancel") { done(nil) }.keyboardShortcut(.cancelAction)
                Button("Save as version \(input.base.version + 1)") { Task { await save() } }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .platformFrame(width: 700, height: 620)
        .onAppear { name = input.base.name; about = input.base.description ?? ""; body_ = input.base.body }
    }

    private func taskRow(_ i: Int) -> some View {
        HStack {
            TextField("Task", text: Binding(get: { body_.tasks.indices.contains(i) ? body_.tasks[i].title : "" },
                                            set: { if body_.tasks.indices.contains(i) { body_.tasks[i].title = $0 } }))
            Stepper("Day \(body_.tasks.indices.contains(i) ? (body_.tasks[i].dueAfterDays ?? 0) : 0)",
                    value: Binding(get: { body_.tasks.indices.contains(i) ? (body_.tasks[i].dueAfterDays ?? 0) : 0 },
                                   set: { if body_.tasks.indices.contains(i) { body_.tasks[i].dueAfterDays = $0 } }), in: 0...365)
                .fixedSize()
            Picker("Who", selection: Binding(get: { body_.tasks.indices.contains(i) ? body_.tasks[i].role : nil },
                                             set: { if body_.tasks.indices.contains(i) { body_.tasks[i].role = $0 } })) {
                Text("Not set").tag(WorkflowRole?.none)
                ForEach(WorkflowRole.allCases) { Text($0.label).tag(Optional($0)) }
            }
            .labelsHidden().frame(width: 130).accessibilityLabel("Who does task \(i + 1)")
            Button { if i > 0 { body_.tasks.swapAt(i, i - 1) } } label: { Image(systemName: "chevron.up") }
                .buttonStyle(.borderless).disabled(i == 0).accessibilityLabel("Move task \(i + 1) up")
            Button { if i + 1 < body_.tasks.count { body_.tasks.swapAt(i, i + 1) } } label: { Image(systemName: "chevron.down") }
                .buttonStyle(.borderless).disabled(i + 1 >= body_.tasks.count).accessibilityLabel("Move task \(i + 1) down")
            Button { body_.tasks.remove(at: i) } label: { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless).accessibilityLabel("Remove task \(i + 1)")
        }
    }

    private func save() async {
        guard let library = appState.caseWorkflow?.library else { error = String(localized: "The library isn't open yet.", bundle: L10n.bundle); return }
        do {
            let v = try await library.save(templateID: input.base.templateID, name: name, description: about.isEmpty ? nil : about, profession: input.base.profession,
                                           subject: input.base.subject, body: body_, origin: .edited, actor: InvestigatorProfile.name)
            if v.version == input.base.version {
                done(String(localized: "Nothing changed, so no new version was made.", bundle: L10n.bundle))
            } else {
                done(String(localized: "Saved as version \(v.version); version \(input.base.version) is kept.", bundle: L10n.bundle, comment: "Template editor: the new version number, then the earlier one"))
            }
        } catch {
            KalsmritikoshLog.ui.error("Template edit not saved: \(error.localizedDescription, privacy: .public)")
            self.error = error.localizedDescription
        }
    }
}
