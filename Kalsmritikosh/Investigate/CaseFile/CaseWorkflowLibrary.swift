//
//  CaseWorkflowLibrary.swift
//  Kalsmritikosh
//
//  Case workflow (owner 2026-12-10) — the person's own templates: ways of working saved from a case, edited, copied or
//  imported, kept in the encrypted library (v232 workflow_templates / workflow_template_states). Every save is a new version
//  and the earlier ones stay (a version is never edited); a template is withdrawn and brought back, never deleted. Every save
//  is checked to carry no case content — a hand edit that names a person known in this library, an email address, a document
//  name, a quoted passage or a record identifier is refused with what was found (by kind, never the words). Templates are not
//  case data: they hold nothing of any case, so a case erasure leaves them; a full erase empties them. Versions, withdrawals
//  and a case's use of a template are sealed in the audit chain ('workflowTemplate', CaseAuditSources.workflowEvents).
//

import Foundation
import os

public nonisolated enum CaseWorkflowError: Error, Equatable, LocalizedError {
    case blank(String)
    case caseContent([String])
    case templateNotFound
    case withdrawn
    case notInCase(String)
    case unknownTasks
    case notAllowed(String)
    public var errorDescription: String? {
        switch self {
        case .notAllowed(let why): return why
        case .blank(let what): return "\(what) is empty."
        case .caseContent(let kinds): return "A template holds only the way of working; this one would carry case content (\(kinds.joined(separator: ", "))). Take it out and save again."
        case .templateNotFound: return "That template was not found."
        case .withdrawn: return "That template is withdrawn. Bring it back first (Manage templates ▸ Bring back)."
        case .notInCase(let what): return "That \(what) is not in this case."
        case .unknownTasks: return "The new order names a task that is not in this case."
        }
    }
}

public actor CaseWorkflowLibrary {
    let database: Database

    public init(database: Database) { self.database = database }

    static let columns = "id, template_id, version, name, description, profession, subject, body_json, body_sha256, origin, parent_id, left_out_json, created_by, created_at"

    static func decode(_ r: SQLRow) -> WorkflowTemplateVersion? {
        guard let id = r.uuid(0), let t = r.uuid(1), let v = r.int(2), let name = r.string(3), let json = r.string(7),
              let body = try? WorkflowTemplateBody.decode(json), let by = r.string(12), let at = r.date(13) else { return nil }
        let left = (r.string(11)?.data(using: .utf8)).flatMap { try? JSONDecoder().decode([WorkflowLeftOut].self, from: $0) } ?? []
        return WorkflowTemplateVersion(id: id, templateID: t, version: Int(v), name: name, description: r.string(4), profession: r.string(5), subject: r.string(6),
                                       body: body, bodySHA256: r.string(8) ?? "", origin: r.string(9).flatMap(WorkflowTemplateOrigin.init(rawValue:)) ?? .new,
                                       parentID: r.string(10).flatMap(UUID.init(uuidString:)), leftOut: left, createdBy: by, createdAt: at)
    }

    static func available(_ database: Database) async throws -> Bool {
        !(try await database.query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'workflow_templates';", []).isEmpty)
    }

    // MARK: Reading

    /// Every template with its versions (oldest first) and whether it is withdrawn; newest change first.
    public func templates(includeWithdrawn: Bool = true) async throws -> [WorkflowTemplateSummary] {
        guard try await Self.available(database) else { return [] }
        let versions = try await database.query("SELECT \(Self.columns) FROM workflow_templates ORDER BY created_at, version;", []).compactMap(Self.decode)
        var states: [UUID: [(action: String, reason: String?, by: String, at: Date)]] = [:]
        for r in try await database.query("SELECT template_id, action, reason, recorded_by, recorded_at FROM workflow_template_states ORDER BY recorded_at DESC, rowid DESC;", []) {
            guard let t = r.uuid(0), let a = r.string(1), let by = r.string(3), let at = r.date(4) else { continue }
            states[t, default: []].append((a, r.string(2), by, at))
        }
        var out: [WorkflowTemplateSummary] = []
        for (t, vs) in Dictionary(grouping: versions, by: \.templateID) {
            let s = states[t] ?? []
            let withdrawn = s.first?.action == "withdrawn"
            if withdrawn && !includeWithdrawn { continue }
            out.append(WorkflowTemplateSummary(templateID: t, versions: vs.sorted { $0.version < $1.version }, withdrawn: withdrawn, states: s))
        }
        return out.sorted { ($0.latest?.createdAt ?? .distantPast) > ($1.latest?.createdAt ?? .distantPast) }
    }

    public func version(id: UUID) async throws -> WorkflowTemplateVersion? {
        guard try await Self.available(database) else { return nil }
        return try await database.query("SELECT \(Self.columns) FROM workflow_templates WHERE id = ?;", [.uuid(id)]).first.flatMap(Self.decode)
    }

    public func isWithdrawn(templateID: UUID) async throws -> Bool {
        try await database.query("SELECT action FROM workflow_template_states WHERE template_id = ? ORDER BY recorded_at DESC, rowid DESC LIMIT 1;",
                                 [.uuid(templateID)]).first?.string(0) == "withdrawn"
    }

    /// People's names known in this library — every case's people and the people named in documents — that an imported or
    /// hand-edited template may not carry. Every name is read (no cap): a name left unread could slip into a template.
    public func knownNames() async throws -> [String] {
        var names = Set<String>()
        for r in try await database.query("SELECT DISTINCT name FROM case_people;", []) { if let n = r.string(0) { names.insert(n) } }
        for r in try await database.query("SELECT DISTINCT value FROM entities WHERE kind = 'person';", []) { if let n = r.string(0) { names.insert(n) } }
        return names.sorted()
    }

    /// What changed from version `a` to version `b` (of the same template or two different ones).
    public func compare(_ a: UUID, _ b: UUID) async throws -> [String] {
        guard let va = try await version(id: a), let vb = try await version(id: b) else { throw CaseWorkflowError.templateNotFound }
        var lines: [String] = []
        if va.name != vb.name { lines.append("Name: \(va.name) → \(vb.name)") }
        if (va.description ?? "") != (vb.description ?? "") { lines.append("Description changed") }
        if va.profession != vb.profession || va.subject != vb.subject { lines.append("Profession or subject changed") }
        return lines + WorkflowTemplateDiff.lines(from: va.body, to: vb.body)
    }

    // MARK: Saving

    /// Save a version. With `templateID` it is the next version of that template (refused while the template is withdrawn);
    /// without, a new template. Refused when any of its words is case content; nothing is written then. A save that changes
    /// nothing returns the latest version and writes nothing.
    @discardableResult
    public func save(templateID: UUID? = nil, name: String, description: String?, profession: String?, subject: String?, body: WorkflowTemplateBody,
                     origin: WorkflowTemplateOrigin, parentID: UUID? = nil, leftOut: [WorkflowLeftOut] = [], actor: String,
                     at date: Date = Date()) async throws -> WorkflowTemplateVersion {
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseWorkflowError.blank("Who saved it") }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw CaseWorkflowError.blank("The template's name") }
        let about = description?.trimmingCharacters(in: .whitespacesAndNewlines)
        var clean = body
        clean.questions = body.questions.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        clean.tasks = body.tasks.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { var t = $0; t.title = t.title.trimmingCharacters(in: .whitespacesAndNewlines); t.dueAfterDays = t.dueAfterDays.map { max(0, $0) }; return t }
        clean.views = body.views.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        // Nothing of a case in any word of it.
        let names = try await knownNames()
        var texts = clean.texts.map(\.text) + [title]
        if let about { texts.append(about) }
        let found = Array(Set(texts.flatMap { WorkflowContentGuard.contentFound($0, names: names) })).sorted()
        if !found.isEmpty { throw CaseWorkflowError.caseContent(found) }
        let json = try clean.canonicalJSON()
        let digest = CaseFileHash.sha256(json)
        let leftJSON = leftOut.isEmpty ? nil : String(decoding: try JSONEncoder().encode(WorkflowLeftOut.merged(leftOut)), as: UTF8.self)
        let id = UUID()
        let template = templateID ?? UUID()
        if let templateID {
            guard try await !database.query("SELECT 1 FROM workflow_templates WHERE template_id = ?;", [.uuid(templateID)]).isEmpty else { throw CaseWorkflowError.templateNotFound }
            if try await isWithdrawn(templateID: templateID) { throw CaseWorkflowError.withdrawn }
            if let latest = try await database.query("SELECT \(Self.columns) FROM workflow_templates WHERE template_id = ? ORDER BY version DESC LIMIT 1;",
                                                     [.uuid(templateID)]).first.flatMap(Self.decode),
               latest.bodySHA256 == digest, latest.name == title, (latest.description ?? "") == (about ?? ""), latest.profession == profession, latest.subject == subject {
                return latest
            }
        }
        try await insertVersion(id: id, templateID: template, name: title, description: about?.isEmpty == true ? nil : about, profession: profession, subject: subject,
                                json: json, digest: digest, origin: origin, parentID: parentID, leftJSON: leftJSON, actor: who, at: date)
        guard let saved = try await version(id: id) else { throw CaseWorkflowError.templateNotFound }
        return saved
    }

    private func insertVersion(id: UUID, templateID: UUID, name: String, description: String?, profession: String?, subject: String?, json: String, digest: String,
                               origin: WorkflowTemplateOrigin, parentID: UUID?, leftJSON: String?, actor: String, at date: Date) async throws {
        try await database.withSavepoint("wft_\(id.uuidString.prefix(8))") { db in
            let next = Int(try db.query("SELECT coalesce(MAX(version), 0) + 1 FROM workflow_templates WHERE template_id = ?;", [.uuid(templateID)]).first?.int(0) ?? 1)
            var parent = parentID
            if parent == nil, next > 1 {
                parent = try db.query("SELECT id FROM workflow_templates WHERE template_id = ? AND version = ?;", [.uuid(templateID), .integer(Int64(next - 1))]).first?.uuid(0)
            }
            try db.exec("""
                INSERT INTO workflow_templates (id, template_id, version, name, description, profession, subject, body_json, body_sha256, format_version, origin,
                    parent_id, left_out_json, created_by, created_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(templateID), .integer(Int64(next)), .text(name), .optionalText(description), .optionalText(profession), .optionalText(subject),
                      .text(json), .text(digest), .integer(Int64(WorkflowTemplateBody.formatVersion)), .text(origin.rawValue), .optionalText(parent?.uuidString),
                      .optionalText(leftJSON), .text(actor), .date(date)])
        }
    }

    /// A copy of a version as a new template (version 1), naming the version it was copied from.
    @discardableResult
    public func duplicate(versionID: UUID, name: String? = nil, actor: String, at date: Date = Date()) async throws -> WorkflowTemplateVersion {
        guard let v = try await version(id: versionID) else { throw CaseWorkflowError.templateNotFound }
        return try await save(name: name ?? "\(v.name) (copy)", description: v.description, profession: v.profession, subject: v.subject, body: v.body,
                              origin: .duplicated, parentID: v.id, actor: actor, at: date)
    }

    /// Withdraw a template: it is no longer offered for new cases; every version stays and can still be read, compared,
    /// exported or brought back.
    public func withdraw(templateID: UUID, reason: String, actor: String, at date: Date = Date()) async throws {
        try await recordState(templateID: templateID, action: "withdrawn", reason: reason, actor: actor, at: date)
    }

    /// Bring a withdrawn template back.
    public func restore(templateID: UUID, reason: String?, actor: String, at date: Date = Date()) async throws {
        try await recordState(templateID: templateID, action: "restored", reason: reason, actor: actor, at: date)
    }

    private func recordState(templateID: UUID, action: String, reason: String?, actor: String, at date: Date) async throws {
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseWorkflowError.blank("Who did it") }
        let why = reason?.trimmingCharacters(in: .whitespacesAndNewlines)
        if action == "withdrawn", (why ?? "").isEmpty { throw CaseWorkflowError.blank("The reason") }
        guard try await !database.query("SELECT 1 FROM workflow_templates WHERE template_id = ?;", [.uuid(templateID)]).isEmpty else { throw CaseWorkflowError.templateNotFound }
        let withdrawn = try await isWithdrawn(templateID: templateID)
        guard withdrawn != (action == "withdrawn") else { return }   // already so: nothing to record
        try await database.exec("INSERT INTO workflow_template_states (id, template_id, action, reason, recorded_by, recorded_at) VALUES (?,?,?,?,?,?);",
                                [.uuid(UUID()), .uuid(templateID), .text(action), .optionalText((why ?? "").isEmpty ? nil : why), .text(who), .date(date)])
    }

    // MARK: Export and import

    /// The export file of a version: the template, its version number and a SHA-256 checksum of its content.
    public func exportFile(versionID: UUID, at date: Date = Date()) async throws -> Data {
        guard let v = try await version(id: versionID) else { throw CaseWorkflowError.templateNotFound }
        return try WorkflowTemplateFile(v, exportedAt: date).encoded()
    }

    /// Import a file as a new template (version 1, "imported from a file"). Refused — nothing written — when it is not a
    /// template file, its checksum does not match, it has a field a template does not have, or any word of it is case content.
    @discardableResult
    public func importFile(_ data: Data, actor: String, at date: Date = Date()) async throws -> WorkflowTemplateVersion {
        let file = try WorkflowTemplateFile.read(data, knownNames: try await knownNames())
        return try await save(name: file.name, description: file.description, profession: file.profession, subject: file.subject, body: file.body,
                              origin: .imported, actor: actor, at: date)
    }
}
