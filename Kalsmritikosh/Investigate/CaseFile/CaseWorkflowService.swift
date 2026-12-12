//
//  CaseWorkflowService.swift
//  Kalsmritikosh
//
//  Case workflow (owner 2026-12-10: "we need each case inner workflow to be saved as well so user can later manipulate them").
//  "The way this case is worked": one view of a case's working process gathered from what is already stored — the plan, the
//  questions with their state, the tasks in the person's order with their status, due date, who does them and their own
//  history, the automation policy, the saved views, and the templates the case used — and the edits a person makes to it.
//  Every edit goes through the existing services with their access checks and lands in the case log; nothing is deleted (a
//  task or a question is withdrawn and stays in the record). A task's own history is what the task engine already records:
//  every status change (professional_task_reviews, before and after) and every due date set, moved or proposed (deadlines and
//  deadline candidates, each kept) — read back here, and listed in What changed.
//  Saving the way of working as a template keeps its structure only and strips case content (WorkflowContentGuard); using a
//  template adds what the case does not have yet and never overwrites or doubles anything, and the case records which
//  template and version it used (v232 case_workflow_template_uses).
//

import Foundation
import os

extension CaseFileRepository {
    /// Change a question's wording while it is undecided (a decided one keeps the words it was decided on). The words before
    /// and after are kept with the change (CaseRecordCapture.allegation) and the change is in the case log.
    public func reviseAllegation(caseID: UUID, allegationID: UUID, text: String, actor: String, at date: Date = Date()) async throws {
        let clean = try Self.clean(text, "The question")
        let who = try Self.clean(actor, "Actor")
        try await write("cf_algrev", caseID: caseID, actor: who, action: "allegationRevised", detail: clean, at: date, capture: .allegation(allegationID)) { db in
            guard let row = try db.query("SELECT disposition FROM case_allegations WHERE id = ? AND case_id = ?;", [.uuid(allegationID), .uuid(caseID)]).first else {
                throw CaseWorkflowError.notInCase("question")
            }
            guard row.string(0) == AllegationDisposition.pending.rawValue else {
                throw CaseWorkflowError.notAllowed("A decided question keeps the words it was decided on. Reopen it first, or add a new question.")
            }
            try db.exec("UPDATE case_allegations SET text = ? WHERE id = ? AND case_id = ?;", [.text(clean), .uuid(allegationID), .uuid(caseID)])
        }
    }
}

public actor CaseWorkflowService {
    let database: Database
    public nonisolated let caseFiles: CaseFileService
    public nonisolated let library: CaseWorkflowLibrary
    let automation: CaseAutomationService
    let maps: CaseMapRepository
    private var file: CaseFileRepository { caseFiles.file }

    public init(database: Database, caseFiles: CaseFileService, automation: CaseAutomationService? = nil) {
        self.database = database
        self.caseFiles = caseFiles
        self.library = CaseWorkflowLibrary(database: database)
        self.automation = automation ?? CaseAutomationService(database: database, caseFiles: caseFiles)
        self.maps = CaseMapRepository(database: database)
    }

    static func day(_ d: Date?) -> String? { d.map { $0.formatted(date: .abbreviated, time: .omitted) } }

    // MARK: - Reading the way of working

    /// The case's way of working as it is stored now.
    public func workflow(caseID: UUID) async throws -> CaseWorkflow {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        guard let opened = try await database.query("SELECT created_at FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first?.date(0) else {
            throw CaseFileError.caseNotFound(caseID)
        }
        let profile = try await file.profile(caseID: caseID)
        let questions = try await file.allegations(caseID: caseID)
        var tasks: [CaseWorkflowTask] = []
        for item in try await caseFiles.caseTasks(caseID: caseID) {
            let proposed = item.deadline == nil
                ? try await caseFiles.deadlinesRepo.candidates(taskID: item.task.id, statuses: [.pending]).sorted { $0.createdAt > $1.createdAt }.first : nil
            tasks.append(CaseWorkflowTask(task: item.task, due: item.deadline, proposedDue: proposed, history: try await historyEntries(taskID: item.task.id)))
        }
        let order = try await taskOrder(caseID: caseID)
        // Until the person gives an order: by due date (confirmed, else proposed), then when added, then name — the same order
        // every time (tasks a template added in one go share their time).
        tasks.sort { ($0.dueDate ?? .distantFuture, $0.task.createdAt, $0.task.title) < ($1.dueDate ?? .distantFuture, $1.task.createdAt, $1.task.title) }
        if let order {
            let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
            let original = Dictionary(tasks.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
            tasks.sort { (rank[$0.id] ?? Int.max, original[$0.id] ?? 0) < (rank[$1.id] ?? Int.max, original[$1.id] ?? 0) }
        }
        var policy: CaseAutomationPolicyVersion?
        do { policy = try await automation.policy(caseID: caseID) } catch {
            KalsmritikoshLog.app.error("Way of working: the automation policy could not be read: \(error.localizedDescription, privacy: .public)")
        }
        return CaseWorkflow(caseID: caseID, openedAt: opened, profile: profile, questions: questions, tasks: tasks, automation: policy,
                            views: try await maps.views(caseID: caseID), uses: try await uses(caseID: caseID), orderSet: order != nil)
    }

    /// The templates a case used, oldest first.
    public func uses(caseID: UUID) async throws -> [CaseWorkflowTemplateUse] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        guard try await CaseWorkflowLibrary.available(database) else { return [] }
        return try await database.query("""
            SELECT id, case_id, template_id, template_version, version_id, template_name, mode, start_date, report_json, applied_by, applied_at
            FROM case_workflow_template_uses WHERE case_id = ? ORDER BY applied_at, rowid;
            """, [.uuid(caseID)]).compactMap { r in
            guard let id = r.uuid(0), let c = r.uuid(1), let t = r.string(2), let v = r.int(3), let name = r.string(5), let mode = r.string(6),
                  let by = r.string(9), let at = r.date(10) else { return nil }
            let report = (r.string(8)?.data(using: .utf8)).flatMap { try? JSONDecoder().decode(WorkflowApplyReport.self, from: $0) } ?? WorkflowApplyReport()
            return CaseWorkflowTemplateUse(id: id, caseID: c, templateID: t, templateVersion: Int(v), versionID: r.string(4).flatMap(UUID.init(uuidString:)),
                                           templateName: name, mode: mode, startDate: r.date(7), report: report, appliedBy: by, appliedAt: at)
        }
    }

    /// One task's own history: created, every status change (before → after), every due date set, moved or proposed, and
    /// every change of who does it or of its title — oldest first.
    public func taskHistory(caseID: UUID, taskID: UUID) async throws -> [CaseTaskHistoryEntry] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        guard try await file.linkedTaskIDs(caseID: caseID).contains(taskID) else { throw CaseWorkflowError.notInCase("task") }
        return try await historyEntries(taskID: taskID)
    }

    private func historyEntries(taskID: UUID) async throws -> [CaseTaskHistoryEntry] {
        var out: [CaseTaskHistoryEntry] = []
        func label(_ s: ProfessionalTaskStatus?) -> String? { s.map { CaseActionWords.title($0.rawValue) } }
        for r in try await caseFiles.tasksRepo.reviews(taskID: taskID) {
            let reason = r.reason
            if r.priorStatus == nil {
                out.append(CaseTaskHistoryEntry(id: "review:\(r.id)", kind: .created, before: nil, after: label(r.newStatus), by: r.reviewer, at: r.reviewedAt, reason: reason))
            } else if r.priorStatus != r.newStatus {
                out.append(CaseTaskHistoryEntry(id: "review:\(r.id)", kind: .status, before: label(r.priorStatus), after: label(r.newStatus), by: r.reviewer, at: r.reviewedAt, reason: reason))
            } else if let reason, reason.hasPrefix("changed ") {
                // "changed owner: A → B", "changed title: “x” → “y”" (written by setTaskAssignee / renameTask).
                let detail = reason.components(separatedBy: ": ").dropFirst().joined(separator: ": ")
                let sides = detail.components(separatedBy: " → ")
                if reason.hasPrefix("changed owner") {
                    out.append(CaseTaskHistoryEntry(id: "review:\(r.id)", kind: .assignee, before: sides.count == 2 ? sides[0] : nil, after: sides.count == 2 ? sides[1] : nil,
                                                    by: r.reviewer, at: r.reviewedAt, reason: nil))
                } else if reason.hasPrefix("changed title") {
                    out.append(CaseTaskHistoryEntry(id: "review:\(r.id)", kind: .renamed, before: nil, after: nil, by: r.reviewer, at: r.reviewedAt, reason: detail.isEmpty ? nil : detail))
                } else {
                    out.append(CaseTaskHistoryEntry(id: "review:\(r.id)", kind: .other, before: nil, after: nil, by: r.reviewer, at: r.reviewedAt, reason: reason))
                }
            }
        }
        var previous: Date?
        for d in try await caseFiles.deadlinesRepo.deadlines(taskID: taskID).sorted(by: { $0.createdAt < $1.createdAt }) {
            out.append(CaseTaskHistoryEntry(id: "deadline:\(d.id)", kind: .due, before: Self.day(previous), after: Self.day(d.value.date),
                                            by: d.confirmation.confirmedBy, at: d.createdAt, reason: d.confirmation.reason))
            previous = d.value.date
        }
        for c in try await caseFiles.deadlinesRepo.candidates(taskID: taskID) {
            out.append(CaseTaskHistoryEntry(id: "proposal:\(c.id)", kind: .dueProposed, before: nil, after: Self.day(c.value.date), by: c.proposedBy, at: c.createdAt, reason: nil))
        }
        return out.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
    }

    /// The order the person gave the case's tasks (nil: never set).
    public func taskOrder(caseID: UUID) async throws -> [UUID]? {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        guard try await CaseWorkflowLibrary.available(database),
              let json = try await database.query("SELECT order_json FROM case_task_order WHERE case_id = ? ORDER BY set_at DESC, rowid DESC LIMIT 1;",
                                                  [.uuid(caseID)]).first?.string(0) else { return nil }
        return (try? JSONDecoder().decode([String].self, from: Data(json.utf8)))?.compactMap(UUID.init(uuidString:))
    }

    // MARK: - Editing the way of working (each through the existing services, each in the case log)

    /// Put the case's tasks in this order (every earlier order is kept).
    public func reorderTasks(caseID: UUID, order: [UUID], actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let linked = Set(try await file.linkedTaskIDs(caseID: caseID))
        guard Set(order).isSubset(of: linked), Set(order).count == order.count else { throw CaseWorkflowError.unknownTasks }
        try await recordOrder(caseID: caseID, order: order, actor: actor, at: date)
        try await file.logAction(caseID: caseID, action: "tasksReordered", detail: "\(order.count) tasks put in a new order", actor: actor, at: date)
    }

    private func recordOrder(caseID: UUID, order: [UUID], actor: String, at date: Date) async throws {
        let json = String(decoding: try JSONEncoder().encode(order.map(\.uuidString)), as: UTF8.self)
        try await database.exec("INSERT INTO case_task_order (id, case_id, order_json, set_by, set_at) VALUES (?,?,?,?,?);",
                                [.uuid(UUID()), .uuid(caseID), .text(json), .text(actor), .date(date)])
    }

    /// Move one task up (-1) or down (+1) in the order.
    public func moveTask(caseID: UUID, taskID: UUID, by offset: Int, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        var ids = try await workflow(caseID: caseID).tasks.map(\.id)
        guard let i = ids.firstIndex(of: taskID) else { throw CaseWorkflowError.notInCase("task") }
        let j = max(0, min(ids.count - 1, i + offset))
        guard i != j else { return }
        ids.swapAt(i, j)
        try await reorderTasks(caseID: caseID, order: ids, actor: actor, at: date)
    }

    /// Change who does a task (nil: nobody yet). The change keeps who it was before; it is in the task's history and the case log.
    public func setTaskAssignee(caseID: UUID, taskID: UUID, assignee: String?, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        guard try await file.linkedTaskIDs(caseID: caseID).contains(taskID), let t = try await caseFiles.tasksRepo.task(id: taskID) else {
            throw CaseWorkflowError.notInCase("task")
        }
        let who = assignee?.trimmingCharacters(in: .whitespacesAndNewlines)
        let new = (who ?? "").isEmpty ? nil : who
        guard new != t.owner else { return }
        let change = "\(t.owner ?? "nobody") → \(new ?? "nobody")"
        _ = try await caseFiles.tasksRepo.edit(taskID: taskID, owner: .some(new), reviewer: actor, reason: change, at: date)
        try await file.logAction(caseID: caseID, action: "taskAssigned", detail: "\(t.title): \(change)", actor: actor, at: date)
    }

    /// Rename a task (the old title is kept in its history).
    public func renameTask(caseID: UUID, taskID: UUID, title: String, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        guard let t = try await caseFiles.tasksRepo.task(id: taskID) else { throw CaseWorkflowError.notInCase("task") }
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw CaseWorkflowError.blank("The task's name") }
        guard clean != t.title else { return }
        try await caseFiles.editAction(caseID: caseID, taskID: taskID, title: clean, reason: "“\(t.title)” → “\(clean)”", actor: actor, at: date)
    }

    /// Withdraw a task: it stays in the case, marked withdrawn with the reason (it can be reopened).
    public func withdrawTask(caseID: UUID, taskID: UUID, reason: String, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !why.isEmpty else { throw CaseWorkflowError.blank("The reason") }
        guard try await file.linkedTaskIDs(caseID: caseID).contains(taskID) else { throw CaseWorkflowError.notInCase("task") }
        _ = try await caseFiles.tasksRepo.transition(taskID: taskID, to: .cancelled, reviewer: actor, reason: why, at: date)
        try await file.logAction(caseID: caseID, action: "taskWithdrawn", detail: why, actor: actor, at: date)
    }

    /// Save the plan's wording (the earlier wording is kept with the change).
    public func savePlan(caseID: UUID, plan: CasePlan, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        var p = try await file.profile(caseID: caseID)
        guard p.plan != plan else { return }
        p.plan = plan
        try await file.saveProfile(p, actor: actor, at: date)
    }

    /// Withdraw a question (recorded as its decision, with the reason; it stays in the case).
    public func withdrawQuestion(caseID: UUID, allegationID: UUID, reason: String, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .review)
        try await caseFiles.decide(allegationID: allegationID, caseID: caseID, disposition: .withdrawn, rationale: reason, actor: actor, at: date)
    }

    /// Confirm a proposed due date as the task's due date.
    public func confirmProposedDue(caseID: UUID, taskID: UUID, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        guard let c = try await caseFiles.deadlinesRepo.candidates(taskID: taskID, statuses: [.pending]).sorted(by: { $0.createdAt > $1.createdAt }).first else { return }
        try await caseFiles.setDue(caseID: caseID, taskID: taskID, due: c.value.date, actor: actor, at: date)
    }

    // MARK: - Save as a template

    /// What a case holds that must never reach a template: its people (and who reported it, who is named, who works on it),
    /// its title, its documents' names, its reference numbers and place — and the people named elsewhere in this library.
    func contentTerms(caseID: UUID) async throws -> WorkflowContentGuard.Terms {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let profile = try await file.profile(caseID: caseID)
        var names = try await file.people(caseID: caseID).map(\.name)
        names += [profile.intake.complainant, profile.owner, profile.reviewer].compactMap { $0 } + profile.team
        if let named = profile.intake.peopleNamed {
            names += named.components(separatedBy: CharacterSet(charactersIn: ",;\n")).flatMap { $0.components(separatedBy: " and ") }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        }
        for t in try await file.linkedTaskIDs(caseID: caseID) { if let o = try await caseFiles.tasksRepo.task(id: t)?.owner { names.append(o) } }
        let documents = try await database.query("""
            SELECT DISTINCT sv.filename FROM investigation_case_sources s JOIN source_versions sv ON sv.id IN (s.source_ref, upper(s.source_ref), lower(s.source_ref))
            WHERE s.case_id = ? AND sv.filename IS NOT NULL;
            """, [.uuid(caseID)]).compactMap { $0.string(0) }
        let title = try await database.query("SELECT title FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first?.string(0)
        var other = profile.intake.references.map(\.value)
        if let place = profile.intake.incidentLocation { other.append(place) }
        if let contact = profile.intake.complainantContact { other.append(contact) }
        // The names the app read in this case's documents (people, firms, places), so a question naming a firm leaves it out too.
        let read = try await database.query("""
            SELECT DISTINCT e.value FROM entities e JOIN entity_mentions m ON m.entity_id = e.id
            WHERE m.source_object_id IN (SELECT ko.id FROM knowledge_objects ko JOIN source_versions sv ON sv.logical_source_id = ko.file_id
                                         JOIN investigation_case_sources s ON s.source_ref IN (sv.id, upper(sv.id), lower(sv.id)) WHERE s.case_id = ? AND s.in_scope = 1)
              AND length(e.value) >= 3;   -- every name read in the case (no cap: one left out could reach a template)
            """, [.uuid(caseID)]).compactMap { $0.string(0) }
        return WorkflowContentGuard.Terms(names: names, otherNames: try await library.knownNames(), documents: documents, caseTitle: title, other: other,
                                          documentWords: read)
    }

    /// The case's way of working as a template body, stripped of case content, with what was left out.
    public func templateBody(caseID: UUID, storyLayout: String?) async throws -> (body: WorkflowTemplateBody, leftOut: [WorkflowLeftOut]) {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let w = try await workflow(caseID: caseID)
        let terms = try await contentTerms(caseID: caseID)
        var left: [WorkflowLeftOut] = []
        func strip(_ s: String?, properNouns: Bool = false) -> String? {
            guard let s, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let r = WorkflowContentGuard.strip(s, terms: terms, properNouns: properNouns)
            left += r.leftOut
            return r.text.isEmpty ? nil : r.text
        }
        var body = WorkflowTemplateBody()
        var plan = WorkflowTemplatePlan(w.plan)
        for f in WorkflowTemplatePlan.fields { plan[keyPath: f.path] = strip(plan[keyPath: f.path]) }
        body.plan = plan
        let open = w.questions.filter { $0.disposition != .withdrawn }
        body.questions = open.compactMap { strip($0.text, properNouns: true) }
        let decided = open.filter { $0.disposition != .pending }.count
        if decided > 0 { left.append(WorkflowLeftOut(kind: "findings recorded on questions", count: decided)) }
        let start = Calendar.current.startOfDay(for: w.openedAt)
        var withdrawn = 0, assigned = 0
        for t in w.tasks {
            if t.isWithdrawn { withdrawn += 1; continue }
            guard let title = strip(t.task.title, properNouns: true) else { continue }
            let days = t.dueDate.map { max(0, Calendar.current.dateComponents([.day], from: start, to: Calendar.current.startOfDay(for: $0)).day ?? 0) }
            var role: WorkflowRole?
            if let o = t.task.owner {
                assigned += 1
                role = o == w.profile.owner ? .owner : o == w.profile.reviewer ? .reviewer : .investigator
            }
            body.tasks.append(WorkflowTemplateTask(title: title, type: t.task.type, priority: t.task.priority, dueAfterDays: days, role: role))
        }
        if withdrawn > 0 { left.append(WorkflowLeftOut(kind: "withdrawn tasks", count: withdrawn)) }
        if assigned > 0 { left.append(WorkflowLeftOut(kind: "names of who does each task (kept as roles)", count: assigned)) }
        if let p = w.automation, p.version > 0 { body.automation = WorkflowTemplateAutomation(p.policy) }
        body.storyLayout = storyLayout
        var searchWords = 0, hiddenCards = 0
        for v in w.views {
            guard let name = strip(v.name) else { continue }
            if !v.filter.search.trimmingCharacters(in: .whitespaces).isEmpty { searchWords += 1 }
            hiddenCards += v.filter.hidden.count + (v.filter.folded?.count ?? 0) + (v.filter.frames?.count ?? 0)
            body.views.append(WorkflowTemplateView(name: name, base: v.base.rawValue, kinds: v.filter.kinds.map { $0.map(\.rawValue).sorted() },
                                                   awaitingOnly: v.filter.awaitingOnly, collapsed: v.filter.collapsed))
        }
        if searchWords > 0 { left.append(WorkflowLeftOut(kind: "saved views' search words", count: searchWords)) }
        if hiddenCards > 0 { left.append(WorkflowLeftOut(kind: "cards hidden, folded or opened in saved views", count: hiddenCards)) }
        body.retentionPolicy = strip(w.profile.retentionPolicy)
        return (body, WorkflowLeftOut.merged(left))
    }

    /// Save the case's way of working as a template (a new template, or the next version of `templateID`). Only structure is
    /// kept: what was left out is returned and kept with the version (by kind and count). Documents, evidence, quotes and
    /// people's names are never copied.
    @discardableResult
    public func saveAsTemplate(caseID: UUID, name: String, description: String?, profession: String?, subject: String?, storyLayout: String?,
                               templateID: UUID? = nil, actor: String, at date: Date = Date()) async throws -> (version: WorkflowTemplateVersion, leftOut: [WorkflowLeftOut]) {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let made = try await templateBody(caseID: caseID, storyLayout: storyLayout)
        let terms = try await contentTerms(caseID: caseID)
        let cleanName = WorkflowContentGuard.strip(name, terms: terms), cleanAbout = description.map { WorkflowContentGuard.strip($0, terms: terms) }
        let left = WorkflowLeftOut.merged(made.leftOut + cleanName.leftOut + (cleanAbout?.leftOut ?? []))
        let v = try await library.save(templateID: templateID, name: cleanName.text, description: cleanAbout?.text, profession: profession, subject: subject,
                                       body: made.body, origin: .fromCase, leftOut: left, actor: actor, at: date)
        try await file.logAction(caseID: caseID, action: "workflowSavedAsTemplate", detail: "\(v.name) (version \(v.version))", actor: actor, at: date)
        return (v, left)
    }

    // MARK: - Use a template

    /// Use a template on a case: add what the case does not have yet — the plan's empty parts, questions it does not have,
    /// tasks it does not have (due dates proposed from `start`, the day the case starts unless given), the automation policy
    /// when the case never set one, saved views it does not have, the map layout when none was chosen — and never overwrite or
    /// double anything. Says what was added and what was left as it was, and records the template and version used.
    @discardableResult
    public func apply(_ choice: WorkflowTemplateChoice, caseID: UUID, workspaceID: UUID, start: Date? = nil, newCase: Bool = false,
                      currentStoryLayout: String? = nil, mapIsOpen: Bool = false, actor: String, at date: Date = Date()) async throws -> WorkflowApplyReport {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        switch choice {
        case .builtIn(let id):
            guard let t = CaseTemplate.template(id: id) else { throw CaseWorkflowError.templateNotFound }
            return try await applyBuiltIn(t, caseID: caseID, workspaceID: workspaceID, newCase: newCase, actor: actor, at: date)
        case .user(let versionID):
            guard let v = try await library.version(id: versionID) else { throw CaseWorkflowError.templateNotFound }
            if try await library.isWithdrawn(templateID: v.templateID) { throw CaseWorkflowError.withdrawn }
            return try await applyBody(v.body, key: "user:\(v.templateID.uuidString)", ruleID: "workflow-template:\(v.templateID.uuidString):v\(v.version)",
                                       name: v.name, version: v.version, versionID: v.id, caseID: caseID, workspaceID: workspaceID, start: start,
                                       newCase: newCase, currentStoryLayout: currentStoryLayout, mapIsOpen: mapIsOpen, actor: actor, at: date)
        }
    }

    private static func norm(_ s: String) -> String {
        s.lowercased().split(whereSeparator: { $0.isWhitespace || $0.isPunctuation }).joined(separator: " ")
    }

    /// A built-in template through the existing path (CaseFileService.applyTemplate), with what it added and skipped.
    private func applyBuiltIn(_ t: CaseTemplate, caseID: UUID, workspaceID: UUID, newCase: Bool, actor: String, at date: Date) async throws -> WorkflowApplyReport {
        let before = try await workflow(caseID: caseID)
        let had = Set(before.tasks.map { Self.norm($0.task.title) })
        try await caseFiles.applyTemplate(t, caseID: caseID, workspaceID: workspaceID, actor: actor, at: date)
        let after = try await workflow(caseID: caseID)
        var r = WorkflowApplyReport()
        if before.plan.isEmpty && !after.plan.isEmpty { r.added.append("the plan") } else if !before.plan.isEmpty { r.skipped.append("the plan (already written)") }
        let newTasks = after.tasks.filter { !had.contains(Self.norm($0.task.title)) && !$0.isWithdrawn }
        if !newTasks.isEmpty {
            r.added.append("\(newTasks.count) task\(newTasks.count == 1 ? "" : "s")")
            // The template's order, after the tasks the case already had (in its order).
            let rank = Dictionary(t.tasks.enumerated().map { (Self.norm($1.title), $0) }, uniquingKeysWith: { a, _ in a })
            let added = newTasks.sorted { (rank[Self.norm($0.task.title)] ?? Int.max) < (rank[Self.norm($1.task.title)] ?? Int.max) }.map(\.id)
            try await recordOrder(caseID: caseID, order: before.tasks.map(\.id) + added, actor: actor, at: date)
        }
        let present = t.tasks.filter { had.contains(Self.norm($0.title)) }.count
        if present > 0 { r.skipped.append("\(present) task\(present == 1 ? "" : "s") the case already has") }
        let addedQuestions = after.questions.count - before.questions.count
        if addedQuestions > 0 { r.added.append("\(addedQuestions) starter question\(addedQuestions == 1 ? "" : "s")") }
        else if !t.allegationPrompts.isEmpty { r.skipped.append("starter questions (the case already has questions)") }
        try await recordUse(caseID: caseID, templateID: "builtin:\(t.id)", version: 1, versionID: nil, name: t.title, newCase: newCase, start: before.openedAt,
                            report: r, actor: actor, at: date)
        return r
    }

    private func applyBody(_ body: WorkflowTemplateBody, key: String, ruleID: String, name: String, version: Int, versionID: UUID, caseID: UUID, workspaceID: UUID,
                           start: Date?, newCase: Bool, currentStoryLayout: String?, mapIsOpen: Bool, actor: String, at date: Date) async throws -> WorkflowApplyReport {
        let w = try await workflow(caseID: caseID)
        let from = start ?? w.openedAt
        var r = WorkflowApplyReport()
        // The plan: only its empty parts.
        var p = try await file.profile(caseID: caseID)
        var filled: [String] = [], kept: [String] = []
        for f in WorkflowTemplatePlan.fields {
            guard let text = body.plan[keyPath: f.path], !text.isEmpty else { continue }
            let path: WritableKeyPath<CasePlan, String?>
            switch f.label {
            case "Method": path = \.method
            case "Evidence to collect": path = \.evidenceToCollect
            case "Interviews": path = \.interviewsToHold
            default: path = \.notes
            }
            if (p.plan[keyPath: path] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { p.plan[keyPath: path] = text; filled.append(f.label.lowercased()) }
            else { kept.append(f.label.lowercased()) }
        }
        var profileChanged = !filled.isEmpty
        if p.retentionPolicy == nil, let ret = body.retentionPolicy { p.retentionPolicy = ret; profileChanged = true; r.added.append("the retention wording") }
        if profileChanged { try await file.saveProfile(p, actor: actor, at: date) }
        if !filled.isEmpty { r.added.append("the plan's " + filled.joined(separator: ", ")) }
        if !kept.isEmpty { r.skipped.append("the plan's " + kept.joined(separator: ", ") + " (already written)") }
        // Questions it does not have (withdrawn ones count: a withdrawn question is not asked again).
        let questions = Set(w.questions.map { Self.norm($0.text) })
        var addedQ = 0, skippedQ = 0
        for q in body.questions {
            if questions.contains(Self.norm(q)) { skippedQ += 1; continue }
            _ = try await file.addAllegation(caseID: caseID, text: q, actor: actor, at: date)
            addedQ += 1
        }
        if addedQ > 0 { r.added.append("\(addedQ) question\(addedQ == 1 ? "" : "s")") }
        if skippedQ > 0 { r.skipped.append("\(skippedQ) question\(skippedQ == 1 ? "" : "s") the case already has") }
        // Tasks it does not have, in the template's order, each with its proposed due date.
        let titles = Set(w.tasks.map { Self.norm($0.task.title) })
        var newIDs: [UUID] = [], skippedT = 0
        let cal = Calendar.current
        for t in body.tasks {
            if titles.contains(Self.norm(t.title)) { skippedT += 1; continue }
            if try await file.templateItemApplied(caseID: caseID, templateID: key, itemKey: t.title) { skippedT += 1; continue }
            let assignee: String?
            switch t.role {
            case .owner?: assignee = p.owner ?? actor
            case .reviewer?: assignee = p.reviewer
            case .contributor?: assignee = nil
            case .investigator?, nil: assignee = actor
            }
            let detail = t.role.map { "Who does it: \($0.label)" + (assignee == nil ? " (not chosen yet)" : "") }
            let id = try await caseFiles.addTask(caseID: caseID, workspaceID: workspaceID, title: t.title, detail: detail, type: t.type, priority: t.priority,
                                                 assignee: assignee, due: nil, actor: actor, at: date)
            guard try await file.claimTemplateItem(caseID: caseID, templateID: key, itemKey: t.title, taskID: id, actor: actor, at: date) else {
                try await caseFiles.setTaskStatus(caseID: caseID, taskID: id, to: .cancelled, actor: actor, at: date)
                skippedT += 1
                continue
            }
            if let days = t.dueAfterDays, let due = cal.date(byAdding: .day, value: days, to: cal.startOfDay(for: from)) {
                try await caseFiles.proposeTarget(caseID: caseID, taskID: id, due: due, ruleID: ruleID, actor: actor, at: date)
            }
            newIDs.append(id)
        }
        if !newIDs.isEmpty {
            r.added.append("\(newIDs.count) task\(newIDs.count == 1 ? "" : "s") (due dates proposed from \(Self.day(from) ?? "the start"); confirm each one)")
            // The template's order, after the tasks the case already had (in its order).
            try await recordOrder(caseID: caseID, order: w.tasks.map(\.id) + newIDs, actor: actor, at: date)
        }
        if skippedT > 0 { r.skipped.append("\(skippedT) task\(skippedT == 1 ? "" : "s") the case already has") }
        // Automation: only when the case never set its own.
        if let a = body.automation {
            if let current = w.automation, current.version > 0 {
                r.skipped.append("the automation settings (the case has its own, setting \(current.version))")
            } else {
                do {
                    _ = try await automation.setPolicy(caseID: caseID, a.applied(to: w.automation?.policy ?? .standard), actor: actor, at: date)
                    r.added.append(a.summary.prefix(1).lowercased() + a.summary.dropFirst())
                } catch {
                    KalsmritikoshLog.app.error("Way of working: automation not set from a template: \(error.localizedDescription, privacy: .public)")
                    r.skipped.append("the automation settings (\(error.localizedDescription))")
                }
            }
        }
        // The map layout: only when none was chosen (a preference on this Mac; the screen sets it).
        if let layout = body.storyLayout {
            let title = CaseMapStoryLayout.Kind(rawValue: layout)?.title ?? layout
            if mapIsOpen {
                r.skipped.append("the map layout “\(title)” (choose it beside the map's strip)")
            } else if currentStoryLayout == nil {
                r.storyLayoutToSet = layout
                r.added.append("the map layout “\(title)”")
            } else { r.skipped.append("the map layout (one is chosen already)") }
        }
        // Saved views it does not have.
        let viewNames = Set(w.views.map { Self.norm($0.name) })
        var addedV = 0, skippedV = 0
        for v in body.views {
            if viewNames.contains(Self.norm(v.name)) { skippedV += 1; continue }
            _ = try await maps.saveView(caseID: caseID, name: v.name, base: v.baseKind, filter: v.filter, actor: actor, at: date)
            addedV += 1
        }
        if addedV > 0 { r.added.append("\(addedV) saved view\(addedV == 1 ? "" : "s")") }
        if skippedV > 0 { r.skipped.append("\(skippedV) saved view\(skippedV == 1 ? "" : "s") the case already has") }
        try await recordUse(caseID: caseID, templateID: key, version: version, versionID: versionID, name: name, newCase: newCase, start: from, report: r, actor: actor, at: date)
        return r
    }

    private func recordUse(caseID: UUID, templateID: String, version: Int, versionID: UUID?, name: String, newCase: Bool, start: Date?, report: WorkflowApplyReport,
                           actor: String, at date: Date) async throws {
        let json = String(decoding: try JSONEncoder().encode(report), as: UTF8.self)
        try await database.exec("""
            INSERT INTO case_workflow_template_uses (id, case_id, template_id, template_version, version_id, template_name, mode, start_date, report_json, applied_by, applied_at)
            VALUES (?,?,?,?,?,?,?,?,?,?,?);
            """, [.uuid(UUID()), .uuid(caseID), .text(templateID), .integer(Int64(version)), .optionalText(versionID?.uuidString), .text(name),
                  .text(newCase ? "newCase" : "applied"), .optionalDate(start), .text(json), .text(actor), .date(date)])
        try await file.logAction(caseID: caseID, action: "workflowTemplateApplied",
                                 detail: "\(name)" + (templateID.hasPrefix("builtin:") ? "" : " (version \(version))") + ": " + report.sentence, actor: actor, at: date)
    }
}
