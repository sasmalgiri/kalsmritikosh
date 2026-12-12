//
//  CaseWorkflowTests.swift
//  KalsmritikoshTests
//
//  Case workflow (owner 2026-12-10: "we need each case inner workflow to be saved as well so user can later manipulate them").
//  Saving a case's way of working as a template keeps structure and strips case content; template versions are append-only
//  and comparable; using a template on a new case creates the plan, questions and tasks (due dates proposed from the start)
//  and records the version; on an existing case it adds only what is missing; a task's status and due-date history is
//  recorded and listed in What changed; withdrawing keeps history; export → import round-trips with its checksum, and a
//  tampered or content-carrying file is refused; the new entry points refuse a viewer; v232's migration; erasure.
//  Synthetic throwaway ledgers only.
//

import Foundation
import Testing
@testable import Kalsmritikosh

private func count(_ db: Database, _ sql: String, _ binds: [SQLValue] = []) async throws -> Int {
    Int(try await db.query(sql, binds).first?.int(0) ?? -1)
}

@Suite("Case workflow — the way a case is worked, saved, versioned and used again", .serialized)
@MainActor
struct CaseWorkflowTests {

    struct Rig {
        let f: CaseFileTests.Fixture
        let workflow: CaseWorkflowService
        var library: CaseWorkflowLibrary { workflow.library }
    }

    static func make(title: String = "Complaint about the night shift") async throws -> Rig {
        let f = try await CaseFileTests.fixture(title: title)
        return Rig(f: f, workflow: CaseWorkflowService(database: f.db, caseFiles: f.svc))
    }

    /// A case with people, a reporter, a document named in the plan, an amount, a date and an email — all case content.
    static func contentCase(_ r: Rig) async throws {
        let f = r.f
        _ = try await f.file.addPerson(caseID: f.caseID, name: "Asha Rao", role: .subject, entityID: nil, contact: "asha@example.com", notes: nil, actor: "Ada")
        _ = try await f.file.addPerson(caseID: f.caseID, name: "Vikram Mehta", role: .witness, entityID: nil, contact: nil, notes: nil, actor: "Ada")
        var p = try await f.file.profile(caseID: f.caseID)
        p.owner = "Ada"; p.reviewer = "Rita"
        p.intake = CaseIntake(channel: .email, complainant: "Jane Roe", allegationSummary: "Night shift", peopleNamed: "Asha Rao, Vikram Mehta")
        p.plan = CasePlan(method: "Interview Asha first, then Mehta; check invoice-77.pdf and write to asha@example.com.",
                          evidenceToCollect: "Rota, payroll and the “second payment approved by Vikram” email.", interviewsToHold: "Complainant → witnesses → respondent.")
        p.retentionPolicy = "Keep 6 years after closure."
        try await f.file.saveProfile(p, actor: "Ada")
        _ = try await f.file.addAllegation(caseID: f.caseID, text: "Did Asha Rao approve the payment of £5,000 on 3 May 2026?", actor: "Ada")
        _ = try await f.file.addAllegation(caseID: f.caseID, text: "Was the rota changed after the complaint?", actor: "Ada")
        let due = Calendar.current.date(byAdding: .day, value: 5, to: Date()) ?? Date()
        _ = try await f.svc.addTask(caseID: f.caseID, workspaceID: f.workspaceID, title: "Interview Asha Rao", assignee: "Ada", due: due, actor: "Ada")
        _ = try await f.svc.addTask(caseID: f.caseID, workspaceID: f.workspaceID, title: "Second-person review of the report", assignee: "Rita", due: nil, actor: "Ada")
        let gone = try await f.svc.addTask(caseID: f.caseID, workspaceID: f.workspaceID, title: "Call the old supplier", assignee: nil, due: nil, actor: "Ada")
        try await r.workflow.withdrawTask(caseID: f.caseID, taskID: gone, reason: "Not needed", actor: "Ada")
    }

    // MARK: Save as a template

    @Test("Save as a template keeps the structure and strips case content: names, documents, emails, quotes, amounts and dates become placeholders, and what was left out is said")
    func saveStripsContent() async throws {
        let r = try await Self.make()
        try await Self.contentCase(r)
        let out = try await r.workflow.saveAsTemplate(caseID: r.f.caseID, name: "Asha Rao payroll checks", description: "For cases like Jane Roe's", profession: "investigator",
                                                      subject: "workplace", storyLayout: "chronology", actor: "Ada")
        let v = out.version
        let stored = try #require(try await r.f.db.query("SELECT body_json, name, coalesce(description, '') FROM workflow_templates WHERE id = ?;", [.uuid(v.id)]).first)
        let everything = [stored.string(0) ?? "", stored.string(1) ?? "", stored.string(2) ?? ""].joined(separator: " ")
        for word in ["Asha", "Rao", "Vikram", "Mehta", "Jane Roe", "asha@example.com", "invoice-77.pdf", "£5,000", "3 May 2026", "second payment approved", "Ada", "Rita"] {
            #expect(!everything.contains(word), "“\(word)” reached the template")
        }
        // Structure kept.
        #expect(v.body.questions.count == 2 && v.body.questions[0].contains("[person]") && v.body.questions[0].contains("[amount]") && v.body.questions[0].contains("[date]"))
        #expect(v.body.plan.method?.contains("[person]") == true && v.body.plan.method?.contains("[document]") == true && v.body.plan.method?.contains("[email]") == true)
        #expect(v.body.plan.evidenceToCollect?.contains("[quote]") == true)
        #expect(v.body.plan.interviewsToHold == "Complainant → witnesses → respondent.")
        #expect(v.body.tasks.map(\.title) == ["Interview [person]", "Second-person review of the report"], "\(v.body.tasks.map(\.title))")
        #expect(v.body.tasks[0].dueAfterDays == 5 && v.body.tasks[0].role == .owner && v.body.tasks[1].role == .reviewer && v.body.tasks[1].dueAfterDays == nil)
        #expect(v.body.storyLayout == "chronology" && v.body.retentionPolicy == "Keep 6 years after closure.")
        // What was left out, by kind (never the words).
        let kinds = Set(out.leftOut.map(\.kind))
        for k in ["people's names", "email addresses", "document names", "quoted passages", "amounts", "dates", "withdrawn tasks", "names of who does each task (kept as roles)"] {
            #expect(kinds.contains(k), "left out: \(kinds)")
        }
        #expect(v.leftOut == out.leftOut && v.origin == .fromCase && v.version == 1)
        #expect(WorkflowLeftOut.sentence(out.leftOut)?.hasPrefix("Left out of the template:") == true)
        // The case log has it; the case's records are unchanged.
        #expect(try await r.f.file.actions(caseID: r.f.caseID).contains { $0.action == "workflowSavedAsTemplate" })
        #expect(try await r.f.file.profile(caseID: r.f.caseID).plan.method?.contains("Asha") == true)
    }

    @Test("A hand edit that names a person known in the library, or carries an email or a document name, is refused and nothing is written")
    func handEditRefusesContent() async throws {
        let r = try await Self.make()
        try await Self.contentCase(r)
        let before = try await count(r.f.db, "SELECT COUNT(*) FROM workflow_templates;")
        for bad in ["Interview Vikram Mehta", "Mail jane@example.org", "Read invoice-77.pdf"] {
            await #expect(throws: CaseWorkflowError.self) {
                _ = try await r.library.save(name: "Bad", description: nil, profession: nil, subject: nil,
                                             body: WorkflowTemplateBody(tasks: [WorkflowTemplateTask(title: bad)]), origin: .new, actor: "Ada")
            }
        }
        #expect(try await count(r.f.db, "SELECT COUNT(*) FROM workflow_templates;") == before)
    }

    // MARK: Versions

    @Test("Template versions are append-only and comparable; a withdrawn template keeps every version, cannot be edited until brought back, and is never deleted")
    func versionsAppendOnly() async throws {
        let r = try await Self.make()
        let body1 = WorkflowTemplateBody(plan: WorkflowTemplatePlan(method: "Sources first."), questions: ["What happened on [date]?"],
                                         tasks: [WorkflowTemplateTask(title: "Collect the rota", dueAfterDays: 3, role: .investigator)])
        let v1 = try await r.library.save(name: "Rota check", description: nil, profession: nil, subject: nil, body: body1, origin: .new, actor: "Ada")
        var body2 = body1
        body2.tasks.append(WorkflowTemplateTask(title: "Interview the supervisor", dueAfterDays: 10, role: .owner))
        body2.tasks[0].dueAfterDays = 4
        body2.plan.notes = "Keep it short."
        let v2 = try await r.library.save(templateID: v1.templateID, name: "Rota check", description: nil, profession: nil, subject: nil, body: body2, origin: .edited, actor: "Ada")
        #expect(v2.version == 2 && v2.templateID == v1.templateID && v2.parentID == v1.id)
        // Saving the same again makes no new version.
        let same = try await r.library.save(templateID: v1.templateID, name: "Rota check", description: nil, profession: nil, subject: nil, body: body2, origin: .edited, actor: "Ada")
        #expect(same.id == v2.id)
        let lines = try await r.library.compare(v1.id, v2.id)
        #expect(lines.contains("Task added: Interview the supervisor (day 10)") && lines.contains { $0.hasPrefix("Task changed: Collect the rota — due day 3 → day 4") }
                && lines.contains("Plan — notes added"), "\(lines)")
        #expect(try await r.library.compare(v2.id, v2.id).isEmpty)
        // Append-only.
        await #expect(throws: (any Error).self) { try await r.f.db.exec("UPDATE workflow_templates SET name = 'x' WHERE id = ?;", [.uuid(v1.id)]) }
        await #expect(throws: (any Error).self) { try await r.f.db.exec("DELETE FROM workflow_templates WHERE id = ?;", [.uuid(v1.id)]) }
        // Withdraw keeps every version; an edit is refused until it is brought back.
        try await r.library.withdraw(templateID: v1.templateID, reason: "Replaced by the payroll template", actor: "Ada")
        let t = try #require(try await r.library.templates().first { $0.templateID == v1.templateID })
        #expect(t.withdrawn && t.versions.count == 2 && t.states.first?.reason == "Replaced by the payroll template")
        #expect(try await r.library.templates(includeWithdrawn: false).isEmpty)
        await #expect(throws: CaseWorkflowError.withdrawn) {
            _ = try await r.library.save(templateID: v1.templateID, name: "Rota check", description: nil, profession: nil, subject: nil, body: body1, origin: .edited, actor: "Ada")
        }
        await #expect(throws: CaseWorkflowError.withdrawn) { _ = try await r.workflow.apply(.user(versionID: v2.id), caseID: r.f.caseID, workspaceID: r.f.workspaceID, actor: "Ada") }
        await #expect(throws: (any Error).self) { try await r.f.db.exec("DELETE FROM workflow_template_states;", []) }
        try await r.library.restore(templateID: v1.templateID, reason: nil, actor: "Ada")
        #expect(try await r.library.templates().first { $0.templateID == v1.templateID }?.withdrawn == false)
        #expect(try await count(r.f.db, "SELECT COUNT(*) FROM workflow_template_states;") == 2)
        // A duplicate is a new template naming its source.
        let copy = try await r.library.duplicate(versionID: v2.id, actor: "Ada")
        #expect(copy.templateID != v1.templateID && copy.version == 1 && copy.parentID == v2.id && copy.origin == .duplicated && copy.body == v2.body)
    }

    // MARK: Using a template

    static func richTemplate(_ r: Rig) async throws -> WorkflowTemplateVersion {
        let body = WorkflowTemplateBody(
            plan: WorkflowTemplatePlan(method: "Sources first, then interviews.", evidenceToCollect: "Rota and payroll.", notes: "Report within 30 days."),
            questions: ["Was the rota changed after the complaint?", "Who approved [what] on [date]?"],
            tasks: [WorkflowTemplateTask(title: "Collect the rota", type: .evidenceRequest, priority: .high, dueAfterDays: 3, role: .investigator),
                    WorkflowTemplateTask(title: "Second-person review", type: .approval, dueAfterDays: 10, role: .reviewer),
                    WorkflowTemplateTask(title: "Write the report", type: .decision, dueAfterDays: nil, role: .owner)],
            automation: WorkflowTemplateAutomation(mode: .manual, allowedTriggers: [], allowedRecipes: [], routeAutomatically: false, requireIndependentReview: true),
            storyLayout: "chronology",
            views: [WorkflowTemplateView(name: "Waiting for me", base: "questions", kinds: ["question", "action"], awaitingOnly: true)],
            retentionPolicy: "Keep 6 years.")
        return try await r.library.save(name: "Rota check", description: "Night-shift complaints", profession: "compliance", subject: "workplace", body: body, origin: .new, actor: "Ada")
    }

    @Test("Using a template on a new case creates the plan, questions, tasks (due dates proposed from the start, roles to people), automation and views, and records the version used")
    func applyToNewCase() async throws {
        let r = try await Self.make()
        let v = try await Self.richTemplate(r)
        var p = try await r.f.file.profile(caseID: r.f.caseID)
        p.owner = "Ada"; p.reviewer = "Rita"
        try await r.f.file.saveProfile(p, actor: "Ada")
        let start = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 10)))
        let report = try await r.workflow.apply(.user(versionID: v.id), caseID: r.f.caseID, workspaceID: r.f.workspaceID, start: start, newCase: true,
                                                currentStoryLayout: nil, actor: "Ada")
        let w = try await r.workflow.workflow(caseID: r.f.caseID)
        #expect(w.plan.method == "Sources first, then interviews." && w.plan.evidenceToCollect == "Rota and payroll." && w.plan.notes == "Report within 30 days.")
        #expect(w.profile.retentionPolicy == "Keep 6 years.")
        #expect(w.questions.map(\.text) == ["Was the rota changed after the complaint?", "Who approved [what] on [date]?"])
        #expect(w.tasks.map(\.task.title) == ["Collect the rota", "Second-person review", "Write the report"], "in the template's order")
        #expect(w.orderSet)
        let cal = Calendar.current
        let rota = try #require(w.tasks.first { $0.task.title == "Collect the rota" })
        #expect(rota.due == nil && rota.proposedDue.map { cal.isDate($0.value.date, inSameDayAs: cal.date(byAdding: .day, value: 3, to: start)!) } == true, "proposed, from the start date")
        #expect(rota.task.owner == "Ada" && rota.task.priority == .high && rota.task.type == .evidenceRequest)
        let review = try #require(w.tasks.first { $0.task.title == "Second-person review" })
        #expect(review.task.owner == "Rita" && review.proposedDue.map { cal.isDate($0.value.date, inSameDayAs: cal.date(byAdding: .day, value: 10, to: start)!) } == true)
        #expect(w.tasks.first { $0.task.title == "Write the report" }?.proposedDue == nil)
        #expect(w.automation?.policy.mode == .manual && w.automation?.policy.requireIndependentReview == true && w.automation?.version == 1)
        #expect(w.views.map(\.name) == ["Waiting for me"] && w.views.first?.filter.awaitingOnly == true && w.views.first?.base == .questions)
        #expect(report.storyLayoutToSet == "chronology" && report.skipped.isEmpty, "\(report.sentence)")
        // The version used is recorded.
        let use = try #require(w.uses.last)
        #expect(use.templateID == "user:\(v.templateID.uuidString)" && use.templateVersion == v.version && use.versionID == v.id && use.mode == "newCase")
        #expect(use.startDate.map { abs($0.timeIntervalSince(start)) < 1 } == true && use.report == report)
        #expect(try await r.f.file.actions(caseID: r.f.caseID).contains { $0.action == "workflowTemplateApplied" && ($0.detail ?? "").contains("version 1") })
        // Confirming a proposed due date makes it the task's due date, kept in its history.
        try await r.workflow.confirmProposedDue(caseID: r.f.caseID, taskID: rota.id, actor: "Ada")
        let confirmed = try #require(try await r.workflow.workflow(caseID: r.f.caseID).tasks.first { $0.id == rota.id })
        #expect(confirmed.due.map { cal.isDate($0.value.date, inSameDayAs: cal.date(byAdding: .day, value: 3, to: start)!) } == true)
        #expect(confirmed.history.contains { $0.kind == .dueProposed } && confirmed.history.contains { $0.kind == .due && $0.before == nil })
    }

    @Test("Using a template on an existing case adds only what is missing — nothing overwritten or doubled — and says what was added and skipped; a second use adds nothing")
    func applyToExistingAddsOnlyMissing() async throws {
        let r = try await Self.make()
        let v = try await Self.richTemplate(r)
        var p = try await r.f.file.profile(caseID: r.f.caseID)
        p.plan = CasePlan(method: "My own method.")
        try await r.f.file.saveProfile(p, actor: "Ada")
        _ = try await r.f.file.addAllegation(caseID: r.f.caseID, text: "Was the rota changed after the complaint?", actor: "Ada")
        let mine = try await r.f.svc.addTask(caseID: r.f.caseID, workspaceID: r.f.workspaceID, title: "Collect the rota", assignee: "Ada", due: nil, actor: "Ada")
        _ = try await r.workflow.automation.setMode(caseID: r.f.caseID, .execute, actor: "Ada")
        _ = try await CaseMapRepository(database: r.f.db).saveView(caseID: r.f.caseID, name: "Waiting for me", base: .overview, filter: CaseMapFilter(), actor: "Ada")
        let report = try await r.workflow.apply(.user(versionID: v.id), caseID: r.f.caseID, workspaceID: r.f.workspaceID, currentStoryLayout: "moneyFlow", actor: "Ada")
        let w = try await r.workflow.workflow(caseID: r.f.caseID)
        #expect(w.plan.method == "My own method." && w.plan.evidenceToCollect == "Rota and payroll.", "the written part kept, the empty parts filled")
        #expect(w.questions.filter { $0.text == "Was the rota changed after the complaint?" }.count == 1 && w.questions.count == 2)
        #expect(w.tasks.filter { $0.task.title == "Collect the rota" }.count == 1 && w.tasks.count == 3)
        #expect(w.tasks.first?.id == mine, "the case's own task stays first")
        #expect(w.automation?.policy.mode == .execute, "the case's own automation setting is kept")
        #expect(w.views.filter { $0.name == "Waiting for me" }.count == 1)
        #expect(report.storyLayoutToSet == nil)
        let s = report.sentence
        for part in ["the plan's evidence to collect, notes", "1 question", "2 tasks", "the plan's method (already written)", "1 question the case already has",
                     "1 task the case already has", "the automation settings (the case has its own", "the map layout (one is chosen already)", "1 saved view the case already has"] {
            #expect(s.contains(part), "“\(part)” not in: \(s)")
        }
        // Again: nothing added, nothing doubled.
        let again = try await r.workflow.apply(.user(versionID: v.id), caseID: r.f.caseID, workspaceID: r.f.workspaceID, currentStoryLayout: "moneyFlow", actor: "Ada")
        #expect(again.added.isEmpty && again.sentence.hasPrefix("Nothing was added"), "\(again.sentence)")
        #expect(try await r.workflow.workflow(caseID: r.f.caseID).tasks.count == 3)
        #expect(try await r.workflow.uses(caseID: r.f.caseID).count == 2)
        // A built-in template through the same door: recorded as built in.
        let b = try await r.workflow.apply(.builtIn("workplace"), caseID: r.f.caseID, workspaceID: r.f.workspaceID, actor: "Ada")
        #expect(b.added.contains { $0.contains("task") } && b.skipped.contains { $0.contains("the plan") })
        #expect(try await r.workflow.uses(caseID: r.f.caseID).last?.isBuiltIn == true)
    }

    // MARK: The way of working's own history

    @Test("A task's status and due-date changes are recorded before → after, listed in its history and in What changed; reorder, rename, who does it and withdraw are all kept")
    func taskHistoryAndFeed() async throws {
        let r = try await Self.make()
        let c = r.f.caseID
        let feeds = CaseChangeFeedService(database: r.f.db)
        let p0 = try #require(await caseMapLoad(r.f).projection)
        try await feeds.markSeen(await feeds.load(caseID: c, projection: p0), actor: "Ada")
        try await Task.sleep(nanoseconds: 5_000_000)
        let cal = Calendar.current
        let d1 = try #require(cal.date(from: DateComponents(year: 2027, month: 1, day: 10))), d2 = try #require(cal.date(from: DateComponents(year: 2027, month: 1, day: 20)))
        let a = try await r.f.svc.addTask(caseID: c, workspaceID: r.f.workspaceID, title: "Collect the rota", assignee: "Ada", due: d1, actor: "Ada")
        let b = try await r.f.svc.addTask(caseID: c, workspaceID: r.f.workspaceID, title: "Interview the supervisor", assignee: nil, due: nil, actor: "Ada")
        try await r.f.svc.setTaskStatus(caseID: c, taskID: a, to: .inProgress, actor: "Ada")
        try await r.f.svc.setDue(caseID: c, taskID: a, due: d2, actor: "Ada")
        try await r.workflow.setTaskAssignee(caseID: c, taskID: a, assignee: "Ben", actor: "Ada")
        try await r.workflow.renameTask(caseID: c, taskID: a, title: "Collect the rota and payroll", actor: "Ada")
        try await r.workflow.reorderTasks(caseID: c, order: [b, a], actor: "Ada")
        try await r.workflow.moveTask(caseID: c, taskID: a, by: -1, actor: "Ada")
        try await r.workflow.withdrawTask(caseID: c, taskID: b, reason: "The supervisor left", actor: "Ada")
        let history = try await r.workflow.taskHistory(caseID: c, taskID: a)
        let day1 = CaseWorkflowService.day(d1), day2 = CaseWorkflowService.day(d2)
        #expect(history.contains { $0.kind == .created })
        #expect(history.contains { $0.kind == .status && $0.before == "Open" && $0.after == "In progress" }, "\(history.map(\.line))")
        #expect(history.contains { $0.kind == .due && $0.before == nil && $0.after == day1 })
        #expect(history.contains { $0.kind == .due && $0.before == day1 && $0.after == day2 })
        #expect(history.contains { $0.kind == .assignee && $0.before == "Ada" && $0.after == "Ben" })
        #expect(history.contains { $0.kind == .renamed && ($0.reason ?? "").contains("“Collect the rota” → “Collect the rota and payroll”") })
        let w = try await r.workflow.workflow(caseID: c)
        #expect(w.tasks.map(\.id) == [a, b], "the order moved twice; the newest wins")
        #expect(try await count(r.f.db, "SELECT COUNT(*) FROM case_task_order WHERE case_id = ?;", [.uuid(c)]) == 2, "every order is kept")
        let withdrawn = try #require(w.tasks.first { $0.id == b })
        #expect(withdrawn.isWithdrawn && withdrawn.history.contains { $0.kind == .status && $0.after == "Cancelled" && $0.reason == "The supervisor left" })
        await #expect(throws: (any Error).self) { try await r.f.db.exec("UPDATE case_task_order SET order_json = '[]';", []) }
        // What changed lists them, recorded when they happened.
        let load = await feeds.load(caseID: c, projection: try #require(await caseMapLoad(r.f).projection), now: Date().addingTimeInterval(1))
        let statusChanges = load.newChanges.filter { $0.kind == .taskStatusChanged && $0.basis.isRecorded }
        #expect(statusChanges.contains { $0.summary.contains("open → in progress") }, "\(load.newChanges.map(\.summary))")
        #expect(statusChanges.contains { $0.summary.contains("cancelled") && $0.summary.contains("The supervisor left") })
        let dues = load.newChanges.filter { $0.kind == .taskDueChanged && $0.basis.isRecorded }
        #expect(dues.contains { $0.summary.contains("due none → \(day1 ?? "")") } && dues.contains { $0.summary.contains("due \(day1 ?? "") → \(day2 ?? "")") }, "\(dues.map(\.summary))")
        #expect(load.newChanges.contains { $0.kind == .workflowChanged && $0.summary.contains("new order") })
        #expect(load.newChanges.contains { $0.kind == .assignmentChanged && $0.summary.contains("Ada → Ben") })
        #expect(!load.newChanges.contains { $0.basis == .derived("the case's tasks compared with your seen position") && $0.record?.recordID.lowercased() == a.uuidString.lowercased() },
                "a task with a recorded history is not compared again")
    }

    @Test("A question is reworded with its earlier words kept, refused once decided, and withdrawn (never deleted) with the reason")
    func questionsReworded() async throws {
        let r = try await Self.make()
        let c = r.f.caseID
        let q = try await r.f.file.addAllegation(caseID: c, text: "Was the rota changed?", actor: "Ada")
        try await r.f.file.reviseAllegation(caseID: c, allegationID: q, text: "Was the rota changed after the complaint?", actor: "Ada")
        let rev = try #require(try await CaseRecordRevisions.revisions(r.f.db, caseID: c, kind: "allegation", recordID: q).last)
        #expect(rev.change == "allegationRevised" && rev.value("text").before == "Was the rota changed?" && rev.value("text").after == "Was the rota changed after the complaint?")
        try await r.workflow.withdrawQuestion(caseID: c, allegationID: q, reason: "Answered by the rota itself", actor: "Ada")
        let after = try #require(try await r.f.file.allegations(caseID: c).first { $0.id == q })
        #expect(after.disposition == .withdrawn && after.rationale == "Answered by the rota itself")
        await #expect(throws: CaseWorkflowError.self) { try await r.f.file.reviseAllegation(caseID: c, allegationID: q, text: "New words", actor: "Ada") }
    }

    // MARK: Export and import

    @Test("Export → import round-trips with its checksum; a tampered file, a file with an extra field and a file carrying case content are each refused")
    func exportImport() async throws {
        let r = try await Self.make()
        try await Self.contentCase(r)
        let v = try await Self.richTemplate(r)
        let data = try await r.library.exportFile(versionID: v.id)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"format\" : \"ime-workflow-template\"") && text.contains("\"sha256\"") && text.contains("\"templateVersion\" : 1"))
        let imported = try await r.library.importFile(data, actor: "Ada")
        #expect(imported.templateID != v.templateID && imported.origin == .imported && imported.body == v.body && imported.name == v.name && imported.version == 1)
        // Tampered: a task's day changed after export.
        let tampered = Data(text.replacingOccurrences(of: "\"dueAfterDays\" : 10", with: "\"dueAfterDays\" : 11").utf8)
        #expect(tampered != data)
        await #expect(throws: WorkflowTemplateFile.ImportError.checksum) { _ = try await r.library.importFile(tampered, actor: "Ada") }
        // An extra field (a template carries nothing else).
        var obj = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        obj["evidence"] = ["quote": "The invoice was approved by Vikram"]
        let extra = try JSONSerialization.data(withJSONObject: obj)
        await #expect(throws: WorkflowTemplateFile.ImportError.self) { _ = try await r.library.importFile(extra, actor: "Ada") }
        // Case content with a correct checksum (made by hand): a known person's name and an email.
        var content = v.body
        content.tasks.append(WorkflowTemplateTask(title: "Interview Vikram Mehta and mail vikram@example.com"))
        let forged = WorkflowTemplateVersion(id: UUID(), templateID: UUID(), version: 1, name: "Forged", description: nil, profession: nil, subject: nil, body: content,
                                             bodySHA256: "", origin: .new, parentID: nil, leftOut: [], createdBy: "x", createdAt: Date())
        let forgedData = try WorkflowTemplateFile(forged).encoded()
        do { _ = try await r.library.importFile(forgedData, actor: "Ada"); Issue.record("case content imported") } catch let e as WorkflowTemplateFile.ImportError {
            guard case .caseContent(let kinds) = e else { Issue.record("\(e)"); return }
            #expect(kinds.contains("a person's name") && kinds.contains("an email address"), "\(kinds)")
        }
        #expect(try await count(r.f.db, "SELECT COUNT(*) FROM workflow_templates;") == 2, "only the good import was added")
    }

    // MARK: Access

    @Test("Every new change is checked: a viewer of a team case cannot reorder, rename, reassign, withdraw, save as a template or use one")
    func guarded() async throws {
        let r = try await Self.make()
        let c = r.f.caseID
        let task = try await r.f.svc.addTask(caseID: c, workspaceID: r.f.workspaceID, title: "Collect the rota", assignee: "Ada", due: nil, actor: "Ada")
        let v = try await Self.richTemplate(r)
        _ = try await r.f.file.grantAccess(caseID: c, to: "Vera", role: .viewer, reason: "Reads only", actor: "Ada")
        let attempts: [(String, () async throws -> Void)] = [
            ("reorder", { try await r.workflow.reorderTasks(caseID: c, order: [task], actor: "Vera") }),
            ("rename", { try await r.workflow.renameTask(caseID: c, taskID: task, title: "x", actor: "Vera") }),
            ("assign", { try await r.workflow.setTaskAssignee(caseID: c, taskID: task, assignee: "Vera", actor: "Vera") }),
            ("withdraw", { try await r.workflow.withdrawTask(caseID: c, taskID: task, reason: "x", actor: "Vera") }),
            ("plan", { try await r.workflow.savePlan(caseID: c, plan: CasePlan(method: "x"), actor: "Vera") }),
            ("save as template", { _ = try await r.workflow.saveAsTemplate(caseID: c, name: "x", description: nil, profession: nil, subject: nil, storyLayout: nil, actor: "Vera") }),
            ("use a template", { _ = try await r.workflow.apply(.user(versionID: v.id), caseID: c, workspaceID: r.f.workspaceID, actor: "Vera") }),
            ("reword", { try await r.f.file.reviseAllegation(caseID: c, allegationID: UUID(), text: "x", actor: "Vera") }),
        ]
        for (what, attempt) in attempts {
            do { try await attempt(); Issue.record("a viewer could \(what)") } catch {
                #expect(error is CaseAccessError, "\(what): \(error)")
            }
        }
        // Reading is allowed.
        _ = try await CaseAccessContext.$principal.withValue(.local("Vera")) { try await r.workflow.workflow(caseID: c) }
    }

    // MARK: Schema and audit

    @Test("v231 → v232: every sealed row kept, workflowTemplate admitted, the chain's guards and tombstone triggers made again (the template uses' included), the new stores registered")
    func migrationV232() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 231)
        try await db.exec("INSERT INTO audit_chain (seq, source, event_id, occurred_at, payload_hash, prev_hash, entry_hash, sealed_at, key_id) VALUES (1,'mapLayout',?,1,'p','g','e',1,'k');",
                          [.uuid(UUID())])
        await #expect(throws: (any Error).self, "v231 does not admit the new source") {
            try await db.exec("INSERT INTO audit_chain (seq, source, event_id, occurred_at, payload_hash, prev_hash, entry_hash, sealed_at) VALUES (2,'workflowTemplate',?,1,'p','e','f',1);", [.uuid(UUID())])
        }
        try await SchemaMigrations.migrate(db)
        #expect(try await db.currentUserVersion() == SchemaMigrations.latestVersion)
        let kept = try #require(try await db.query("SELECT entry_hash, key_id FROM audit_chain WHERE seq = 1;").first)
        #expect(kept.string(0) == "e" && kept.string(1) == "k")
        try await db.exec("INSERT INTO audit_chain (seq, source, event_id, occurred_at, payload_hash, prev_hash, entry_hash, sealed_at) VALUES (2,'workflowTemplate',?,1,'p','e','f',1);", [.uuid(UUID())])
        await #expect(throws: (any Error).self) { try await db.exec("UPDATE audit_chain SET entry_hash = 'x';", []) }
        await #expect(throws: (any Error).self) { try await db.exec("DELETE FROM audit_chain;", []) }
        let triggers = Set(try await db.query("SELECT name FROM sqlite_master WHERE type = 'trigger' AND name LIKE 'audit_seal_tombstone_%';").compactMap { $0.string(0) })
        for t in ["case_workflow_template_uses", "case_map_layout_events", "case_checkpoints", "case_autofill_runs", "case_access_events", "case_map_links", "case_actions"] {
            #expect(triggers.contains("audit_seal_tombstone_\(t)"), "\(t)")
        }
        for t in ["workflow_templates", "workflow_template_states", "case_workflow_template_uses", "case_task_order"] {
            #expect(try await count(db, "SELECT COUNT(*) FROM append_only_logs WHERE table_name = ?;", [.text(t)]) == 1, "\(t) registered as append-only")
        }
        #expect(CaseDataInventory.entry("case_workflow_template_uses")?.lifecycle == .caseID && CaseDataInventory.entry("case_task_order")?.lifecycle == .caseID)
        #expect(try await db.withSavepoint("inv") { d in try CaseDataInventory.unregistered(d) }.isEmpty)
        #expect(SchemaMigrations.createdTables(inMigration: 232).contains("workflow_templates"))
        #expect(try await MigrationFaultHarness.integrityOK(db))
    }

    @Test("Template versions, withdrawals and a case's template use are sealed; an edit of any breaks verify(); the case's record check counts its use")
    func sealed() async throws {
        let r = try await Self.make()
        let v = try await Self.richTemplate(r)
        try await r.library.withdraw(templateID: v.templateID, reason: "Testing", actor: "Ada")
        try await r.library.restore(templateID: v.templateID, reason: nil, actor: "Ada")
        _ = try await r.workflow.apply(.user(versionID: v.id), caseID: r.f.caseID, workspaceID: r.f.workspaceID, actor: "Ada")
        let chain = AuditChainService(database: r.f.db, secret: Data("workflow-test".utf8), eventProvider: { try await CaseAuditSources.events(r.f.db) })
        #expect(try await chain.seal() > 0)
        #expect(try await chain.verify().isIntact)
        #expect(try await count(r.f.db, "SELECT COUNT(*) FROM audit_chain WHERE source = 'workflowTemplate';") == 4, "a version, two states, one use")
        let check = try await chain.checkCase { AuditChainService.names(case: r.f.caseID, $0) }
        #expect(check.isIntact && check.waiting == 0)
        try await r.f.db.exec("DROP TRIGGER IF EXISTS workflow_templates_fixed;")
        try await r.f.db.exec("UPDATE workflow_templates SET body_sha256 = 'forged' WHERE id = ?;", [.uuid(v.id)])
        #expect(try await !chain.verify().isIntact)
    }

    // MARK: Erasure

    @Test("Erasure: a case erasure removes the case's template uses and task order (tombstoned, the chain still verifies) and leaves the templates; a person erasure leaves no name in a template; a full erase empties them")
    func erasure() async throws {
        let f = try await CaseErasureTests.boot()
        defer { try? FileManager.default.removeItem(at: f.temp) }
        let workflow = try #require(f.state.caseWorkflow)
        let chain = try #require(f.state.auditChain)
        let file = try #require(f.state.caseFiles).file
        let p = try await SEC07ErasureReachTests.person(f)
        // Case B names the person; its way of working is saved as a template — the name stripped.
        _ = try await file.addAllegation(caseID: f.caseB, text: "Did \(p.name) sign the decision?", actor: "Tester")
        let ws = try #require(try await f.db.query("SELECT workspace_id FROM investigation_cases WHERE id = ?;", [.uuid(f.caseB)]).first?.uuid(0))
        let t = try await f.state.caseFiles!.addTask(caseID: f.caseB, workspaceID: ws, title: "Interview \(p.name)", assignee: "Tester", due: nil, actor: "Tester")
        try await workflow.reorderTasks(caseID: f.caseB, order: [t], actor: "Tester")
        let saved = try await workflow.saveAsTemplate(caseID: f.caseB, name: "From case B", description: nil, profession: nil, subject: nil, storyLayout: nil, actor: "Tester")
        let json = try #require(try await f.db.query("SELECT body_json FROM workflow_templates WHERE id = ?;", [.uuid(saved.version.id)]).first?.string(0))
        #expect(!json.contains(p.name), "the person's name never reaches a template")
        // Case A uses it; then case A is erased.
        let wsA = try #require(try await f.db.query("SELECT workspace_id FROM investigation_cases WHERE id = ?;", [.uuid(f.caseA)]).first?.uuid(0))
        _ = try await workflow.apply(.user(versionID: saved.version.id), caseID: f.caseA, workspaceID: wsA, actor: "Tester")
        try await workflow.reorderTasks(caseID: f.caseA, order: try await file.linkedTaskIDs(caseID: f.caseA), actor: "Tester")
        #expect(try await chain.seal() > 0)
        let out = try await f.state.eraseCase(f.caseA, eraseExclusiveSources: false, reason: "Client request", legalBasis: nil, actor: "Tester")
        #expect(out.report.refused == nil, "\(out.report.refused ?? "")")
        for table in ["case_workflow_template_uses", "case_task_order"] {
            #expect(try await count(f.db, "SELECT COUNT(*) FROM \(table) WHERE case_id = ?;", [.uuid(f.caseA)]) == 0, "\(table)")
        }
        #expect(try await count(f.db, "SELECT COUNT(*) FROM audit_chain_tombstones WHERE tbl = 'case_workflow_template_uses';") == 1)
        #expect(try await chain.verify().isIntact)
        #expect(try await count(f.db, "SELECT COUNT(*) FROM workflow_templates;") == 1, "the template holds nothing of the case and stays")
        // A person erasure: no template names them (there was nothing to clear), and the chain still verifies.
        let personOut = try await f.state.erasePerson(p.id, reason: "Subject request", legalBasis: nil, actor: "Tester")
        #expect(personOut.report.refused == nil, "\(personOut.report.refused ?? "")")
        let all = try await f.db.query("SELECT body_json || name FROM workflow_templates;", []).compactMap { $0.string(0) }.joined()
        #expect(!all.contains(p.name))
        #expect(try await chain.seal() >= 0)
        #expect(try await chain.verify().isIntact)
        // A full erase empties the templates too.
        _ = await f.state.deleteAllData()
        for table in ["workflow_templates", "workflow_template_states", "case_workflow_template_uses", "case_task_order"] {
            #expect(try await count(f.db, "SELECT COUNT(*) FROM \(table);") == 0, "\(table)")
        }
        await f.state.shutdown()
    }

    // MARK: Pure parts

    @Test("The content guard keeps ordinary words: a capitalised name part is matched with its capital only, so “grant applications” stays for Mr Grant")
    func guardKeepsOrdinaryWords() {
        let terms = WorkflowContentGuard.Terms(names: ["Hugh Grant", "Will"])
        let out = WorkflowContentGuard.strip("Read the grant applications; Will will call. Grant signed it.", terms: terms)
        #expect(out.text == "Read the grant applications; [person] will call. [person] signed it.", "\(out.text)")
        #expect(out.leftOut == [WorkflowLeftOut(kind: "people's names", count: 2)])
        #expect(WorkflowContentGuard.contentFound("Day 3: collect the rota", names: ["Hugh Grant"]).isEmpty)
    }
}
