//
//  CaseContextService.swift
//  Kalsmritikosh
//
//  CS2 (owner instructions 2026-12-10, Deep Engineering §2) — the one service for a case's professional context
//  (CaseProfessionalContext.swift). It writes:
//    • the FIRST revision, inside the case's creation savepoint (InvestigationCaseRepository.createCase calls
//      `writeRevision` in the same transaction as the case header and its opening event — a failed creation leaves neither);
//    • a CHANGE: previewed first (`preview`), then recorded as an explicit numbered decision with a reason; optimistic on
//      the revision the person looked at — two changes from the same revision: one commits, the other gets `conflict` with
//      the context now in force (re-readable);
//    • the ONE confirmation of a legacy case (recorded before v234), asked the first time a local procedure is needed.
//  It reads by case id, from the ledger, for every window, deep link, job, map and Work Center run. It never broadens what
//  anyone may open and never touches evidence: a context change is one row in its own table and one line in the case log.
//

import Foundation
import os

/// What a procedure needs before it runs (`CaseContextService.procedureContext`).
public nonisolated enum CaseProcedureContextState: Sendable, Equatable {
    /// The case's context (a recorded revision, or a legacy case running the general workflow — which needs no country).
    case ready(revision: Int, resolution: CaseContextResolution)
    /// A legacy case and a local procedure is needed: ask the person to confirm the context once (suggestion pre-filled).
    case needsConfirmation(suggestion: CaseContextSuggestion?)
}

/// What a context change would affect (shown before the change is recorded).
public nonisolated struct CaseContextPreview: Sendable, Equatable {
    public struct Line: Sendable, Equatable, Hashable {
        public let area: String
        public let text: String
    }
    public let from: String
    public let to: String
    public let lines: [Line]
    /// Nothing that the change could affect differs (only the words of the context itself).
    public var changesNothingElse: Bool { lines.allSatisfy { $0.area == Self.unchangedArea } }
    public static let unchangedArea = "Unchanged"
}

public actor CaseContextService {
    public let database: Database
    /// The book the screens read (shared by default; tests may pass their own).
    nonisolated let book: CaseContextBook
    /// Where the legacy suggestion's "earlier choice for this case" is read (the old per-case profession dictionary in the
    /// preferences — compatibility only, never the authority for a case that has a recorded context).
    nonisolated let earlierChoice: @Sendable (UUID) -> String?

    public init(database: Database, book: CaseContextBook = .shared,
                earlierChoice: @escaping @Sendable (UUID) -> String? = CaseContextService.rememberedProfession) {
        self.database = database
        self.book = book
        self.earlierChoice = earlierChoice
    }

    /// The per-case profession the Professional Jobs screen remembered (an application id), as a profession id.
    public nonisolated static func rememberedProfession(_ caseID: UUID) -> String? {
        guard let map = AppDefaults.store.dictionary(forKey: "kalsmritikosh.matterPersona") as? [String: String],
              let raw = map[caseID.uuidString] else { return nil }
        return WorkPersona(applicationID: ApplicationDefinitionID(rawValue: raw))?.rawValue
    }

    // MARK: - Writing (inside a savepoint)

    static let columns = """
        id, case_id, revision, origin, persona_id, assignment_id, country, jurisdictions_json, pack_id, pack_version, terminology_id,
        provenance, reason, actor, recorded_at
        """

    /// Record the next revision of `caseID`'s context INSIDE the caller's savepoint. `expectedRevision` is the revision the
    /// person looked at (0 for none): any other newest revision is a conflict. Logs the change in the case log in the same
    /// transaction. Returns the recorded revision.
    @discardableResult
    static func writeRevision(_ db: isolated Database, caseID: UUID, expectedRevision: Int, proposal: CaseContextProposal,
                              origin: CaseContextOrigin, reason: String, actor: String, at date: Date) throws -> CaseProfessionalContext {
        let cleanActor = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanActor.isEmpty else { throw CaseContextError.blankActor }
        let cleanReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanReason.isEmpty else { throw CaseContextError.blankReason }
        let current = try newest(db, caseID: caseID)
        guard (current?.revision ?? 0) == expectedRevision else {
            throw CaseContextError.conflict(expected: expectedRevision, current: current)
        }
        let id = UUID()
        let revision = expectedRevision + 1
        let country = CaseCountry.normalized(proposal.country)
        try db.exec("""
            INSERT INTO case_context_revisions (id, case_id, revision, origin, persona_id, assignment_id, country, jurisdictions_json,
                pack_id, pack_version, terminology_id, provenance, reason, reason_sha256, actor, recorded_at)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
            """, [.uuid(id), .uuid(caseID), .integer(Int64(revision)), .text(origin.rawValue), .optionalText(proposal.personaID),
                  .optionalText(proposal.assignmentID), .text(country), .text(CaseJurisdictionRef.encodeList(proposal.jurisdictions)),
                  .optionalText(proposal.packID), .optionalText(proposal.packVersion), .optionalText(proposal.terminologyID),
                  .optionalText(proposal.provenance), .text(cleanReason), .text(CaseFileHash.sha256(cleanReason)), .text(cleanActor), .date(date)])
        let action: String
        switch origin {
        case .created: action = "contextSet"
        case .legacyConfirmed: action = "contextConfirmed"
        case .changed, .team, .imported: action = "contextChanged"
        }
        let detail = "Professional context \(revision): " + proposal.summary + (expectedRevision > 0 || origin != .created ? " — \(cleanReason)" : "")
        try CaseIntakeLedger.logAction(db, caseID: caseID, actor: cleanActor, action: action, detail: detail, at: date)
        guard let recorded = try newest(db, caseID: caseID), recorded.id == id else { throw CaseContextError.caseNotFound }
        return recorded
    }

    static func newest(_ db: isolated Database, caseID: UUID) throws -> CaseProfessionalContext? {
        try db.query("SELECT \(columns) FROM case_context_revisions WHERE upper(case_id) = upper(?) ORDER BY revision DESC LIMIT 1;",
                     [.uuid(caseID)]).first.flatMap(decode)
    }

    nonisolated static func decode(_ r: SQLRow) -> CaseProfessionalContext? {
        guard let id = r.uuid(0), let c = r.uuid(1), let rev = r.int(2), let origin = r.string(3), let country = r.string(6),
              let actor = r.string(13), let at = r.date(14) else { return nil }
        return CaseProfessionalContext(id: id, caseID: c, revision: Int(rev), origin: origin, personaID: r.string(4), assignmentID: r.string(5),
                                       country: country, jurisdictions: CaseJurisdictionRef.decodeList(r.string(7)), packID: r.string(8),
                                       packVersion: r.string(9), terminologyID: r.string(10), provenance: r.string(11),
                                       reason: r.string(12).flatMap { $0.isEmpty ? nil : $0 }, actor: actor, recordedAt: at)
    }

    // MARK: - Reading

    /// The case's context, by case id, from the ledger (and the book the screens read is brought up to date).
    public func resolve(caseID: UUID) async throws -> CaseContextResolution {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        guard try await database.query("SELECT 1 FROM investigation_cases WHERE id = ? LIMIT 1;", [.uuid(caseID)]).first != nil else {
            throw CaseContextError.caseNotFound
        }
        let r = try await resolution(caseID)
        book.record(r, for: caseID)
        return r
    }

    /// Every recorded revision of the case, oldest first.
    public func history(caseID: UUID) async throws -> [CaseProfessionalContext] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await database.query("SELECT \(Self.columns) FROM case_context_revisions WHERE upper(case_id) = upper(?) ORDER BY revision ASC;",
                                        [.uuid(caseID)]).compactMap(Self.decode)
    }

    /// Bring the book up to date for many cases at once (the case list): one query for the recorded ones; a legacy case
    /// gets its suggestion. Cases this person may not open are left out.
    public func refreshBook(_ ids: [UUID]) async {
        guard !ids.isEmpty else { return }
        do {
            var newest: [UUID: CaseProfessionalContext] = [:]
            for r in try await database.query("""
                SELECT \(Self.columns) FROM case_context_revisions c
                WHERE c.revision = (SELECT MAX(revision) FROM case_context_revisions m WHERE m.case_id = c.case_id);
                """, []) {
                if let ctx = Self.decode(r) { newest[ctx.caseID] = ctx }
            }
            for id in ids {
                guard await CaseAccessPolicy.mayRead(database, caseID: id) else { continue }
                if let ctx = newest[id] { book.record(.recorded(ctx), for: id) } else { book.record(try await legacyResolution(id), for: id) }
            }
        } catch {
            KalsmritikoshLog.storage.error("Case context: the case list's contexts could not be read: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func resolution(_ caseID: UUID) async throws -> CaseContextResolution {
        let ctx = try await database.withSavepoint("ctx_read_\(caseID.uuidString.prefix(8))") { db in try Self.newest(db, caseID: caseID) }
        if let ctx { return .recorded(ctx) }
        return try await legacyResolution(caseID)
    }

    /// A legacy case: a suggestion only from case-specific records — the profession remembered for THIS case, and the
    /// professions of the professional jobs recorded in it. One clear answer suggests it (with where it came from);
    /// disagreeing records suggest nothing (neutral). The person's global profession and the device are never used.
    private func legacyResolution(_ caseID: UUID) async throws -> CaseContextResolution {
        let remembered = earlierChoice(caseID)
        let jobIDs = try await database.query("SELECT DISTINCT job_id FROM job_results WHERE upper(case_id) = upper(?);", [.uuid(caseID)])
            .compactMap { $0.string(0) }
        let jobPersonas = Set(jobIDs.compactMap { id in
            PersonaJobCatalogComposer.allJobs.first { $0.id == id }.flatMap { WorkPersona(applicationID: ApplicationDefinitionID(rawValue: $0.persona))?.rawValue }
        })
        switch (remembered, jobPersonas.count) {
        case (let r?, 0): return .legacy(suggestion: CaseContextSuggestion(personaID: r, provenance: CaseContextSuggestion.fromEarlierChoice), contradictory: false)
        case (let r?, 1) where jobPersonas.first == r:
            return .legacy(suggestion: CaseContextSuggestion(personaID: r, provenance: CaseContextSuggestion.fromEarlierChoice), contradictory: false)
        case (nil, 1):
            return .legacy(suggestion: jobPersonas.first.map { CaseContextSuggestion(personaID: $0, provenance: CaseContextSuggestion.fromJobsRun) }, contradictory: false)
        case (nil, 0): return .legacy(suggestion: nil, contradictory: false)
        default: return .legacy(suggestion: nil, contradictory: true)
        }
    }

    /// What a procedure needs before it runs. In CS2 every job is the general workflow (`needsLocalProcedure` false), so a
    /// legacy case is never interrupted; a local procedure (CS4) asks a legacy case to confirm its context once.
    public func procedureContext(caseID: UUID, needsLocalProcedure: Bool) async throws -> CaseProcedureContextState {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let r = try await resolve(caseID: caseID)
        if case .legacy(let s, _) = r, needsLocalProcedure { return .needsConfirmation(suggestion: s) }
        return .ready(revision: r.revision, resolution: r)
    }

    // MARK: - Changing

    /// What a change from the context in force to `proposal` would affect: which jobs, steps and outputs differ (by
    /// profession and assignment; CS4 adds procedure-specific forms, requirements and dates), what stays as it is.
    public func preview(caseID: UUID, to proposal: CaseContextProposal) async throws -> CaseContextPreview {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let current = try await resolve(caseID: caseID)
        let runs = Int(try await database.query("SELECT COUNT(*) FROM work_center_documents WHERE doc_type = 'WF' AND upper(case_id) = upper(?);",
                                                [.uuid(caseID)]).first?.int(0) ?? 0)
        let outputs = Int(try await database.query("SELECT COUNT(*) FROM case_document_outputs WHERE upper(case_id) = upper(?);",
                                                   [.uuid(caseID)]).first?.int(0) ?? 0)
        return Self.preview(from: current, to: proposal, boundRuns: runs, issuedOutputs: outputs)
    }

    /// The pure preview (tests and the sheet use the same lines).
    public nonisolated static func preview(from current: CaseContextResolution, to p: CaseContextProposal, boundRuns: Int, issuedOutputs: Int,
                                           now: Date = Date()) -> CaseContextPreview {
        let old = current.context?.proposal
        var lines: [CaseContextPreview.Line] = []
        func line(_ area: String, _ text: String) { lines.append(.init(area: area, text: text)) }
        let oldPersona = old?.persona ?? current.persona
        if oldPersona != p.persona {
            let before = oldPersona.map { PersonaJobCatalogComposer.jobs(forPersona: $0.applicationID) } ?? []
            let after = p.persona.map { PersonaJobCatalogComposer.jobs(forPersona: $0.applicationID) } ?? []
            let gone = before.filter { b in !after.contains { $0.id == b.id } }
            let added = after.filter { a in !before.contains { $0.id == a.id } }
            func names(_ jobs: [PersonaJob]) -> String {
                let shown = jobs.prefix(4).map(\.title).joined(separator: ", ")
                return jobs.count > 4 ? shown + " and \(jobs.count - 4) more" : shown
            }
            if !added.isEmpty { line("Jobs", "\(added.count) professional jobs become available: \(names(added)).") }
            if !gone.isEmpty { line("Jobs", "\(gone.count) professional jobs are no longer offered for this case: \(names(gone)). Work already done in them stays in the case.") }
            let oldOut = Set(oldPersona?.outputs ?? []), newOut = Set(p.persona?.outputs ?? [])
            let outAdded = newOut.subtracting(oldOut), outGone = oldOut.subtracting(newOut)
            if !outAdded.isEmpty, let np = p.persona { line("Outputs", "New outputs offered: " + outAdded.map { $0.label(for: np) }.sorted().joined(separator: ", ") + ".") }
            if !outGone.isEmpty, let op = oldPersona { line("Outputs", "No longer offered: " + outGone.map { $0.label(for: op) }.sorted().joined(separator: ", ") + ".") }
            let ow = oldPersona?.caseWord ?? "case", nw = p.persona?.caseWord ?? "case"
            if ow != nw || oldPersona?.reportName != p.persona?.reportName {
                // CS3: complete noun labels of the two concepts, not English words spliced into a sentence.
                let now = (p.persona?.caseNoun ?? .case).column(), was = (oldPersona?.caseNoun ?? .case).column()
                line("Words", String(localized: "context.preview.words", defaultValue: "The case is now called “\(now)” (was “\(was)”); the report is headed “\(p.persona?.reportName ?? WorkPersona.investigator.reportName)”.", table: "Shell", bundle: L10n.bundle, comment: "Preview of a professional context change. Arguments: the new word for a case, the old word, the report's name."))
            }
        }
        // CS4 — the procedure before and after: the pack-specific differences (fields that appear or disappear, requirements,
        // date rules, outputs), or the general workflow with its reason. Nothing is borrowed from another country.
        let oldProposal = old ?? CaseContextProposal(personaID: oldPersona?.rawValue, assignmentID: nil, country: CaseCountry.unspecified)
        let before = ProcedureLoader.resolve(oldProposal, overlapDecision: nil, at: now)
        let after = ProcedureLoader.resolve(p, overlapDecision: nil, at: now)
        for l in procedureLines(from: (oldProposal, before), to: (p, after)) { line(l.area, l.text) }
        if boundRuns > 0 {
            line(CaseContextPreview.unchangedArea, "\(boundRuns) Work Center run(s) of this case keep the context and steps they were started under.")
        }
        if issuedOutputs > 0 {
            line(CaseContextPreview.unchangedArea, "\(issuedOutputs) document(s) already issued stay exactly as issued.")
        }
        line(CaseContextPreview.unchangedArea, "The evidence, the documents in the case, its scope and who may open it do not change.")
        return CaseContextPreview(from: current.summary, to: p.summary, lines: lines)
    }

    /// CS4 — what a change does to the case's procedure, line by line, in the interface language.
    public nonisolated static func procedureLines(from a: (CaseContextProposal, ProcedureResolution), to b: (CaseContextProposal, ProcedureResolution))
        -> [CaseContextPreview.Line] {
        var out: [CaseContextPreview.Line] = []
        func add(_ area: String, _ text: String) { out.append(.init(area: area, text: text)) }
        let (op, or) = a, (np, nr) = b
        let oldLine = CaseProcedureStatement.line(op, or), newLine = CaseProcedureStatement.line(np, nr)
        guard oldLine != newLine || or != nr else { return [] }
        add("Procedure", CaseContextText.text("context.preview.procedure.before", "Before: %@").replacingOccurrences(of: "%@", with: oldLine))
        add("Procedure", CaseContextText.text("context.preview.procedure.after", "After: %@").replacingOccurrences(of: "%@", with: newLine))
        func list(_ items: [String]) -> String { items.joined(separator: ", ") }
        let os = or.spec, ns = nr.spec
        let oldFields = os?.fields ?? [], newFields = ns?.fields ?? []
        let appear = newFields.filter { f in !oldFields.contains { $0.id == f.id } }.map(\.label.text)
        let disappear = oldFields.filter { f in !newFields.contains { $0.id == f.id } }.map(\.label.text)
        if !appear.isEmpty { add("Fields", CaseContextText.text("context.preview.fields.appear", "Fields that appear: %@.").replacingOccurrences(of: "%@", with: list(appear))) }
        if !disappear.isEmpty {
            add("Fields", CaseContextText.text("context.preview.fields.disappear", "Fields that disappear (what was recorded in them stays in the case): %@.")
                .replacingOccurrences(of: "%@", with: list(disappear)))
        }
        let oldRules = or.pack?.rules(for: op.assignmentID) ?? [], newRules = nr.pack?.rules(for: np.assignmentID) ?? []
        let rAdd = newRules.filter { r in !oldRules.contains { $0.id == r.id && $0.version == r.version } }.map { "\($0.text.text) (\($0.ruleClass.label))" }
        let rGone = oldRules.filter { r in !newRules.contains { $0.id == r.id } }.map { "\($0.text.text) (\($0.ruleClass.label))" }
        if !rAdd.isEmpty { add("Requirements", CaseContextText.text("context.preview.rules.add", "Requirements that start to apply: %@").replacingOccurrences(of: "%@", with: rAdd.joined(separator: " · "))) }
        if !rGone.isEmpty { add("Requirements", CaseContextText.text("context.preview.rules.gone", "Requirements that stop applying: %@").replacingOccurrences(of: "%@", with: rGone.joined(separator: " · "))) }
        let dOld = os?.dateRules ?? [], dNew = ns?.dateRules ?? []
        let dAdd = dNew.filter { d in !dOld.contains { $0.id == d.id } }.map(\.label.text), dGone = dOld.filter { d in !dNew.contains { $0.id == d.id } }.map(\.label.text)
        if !dAdd.isEmpty { add("Dates", CaseContextText.text("context.preview.dates.add", "Date rules that start to apply: %@.").replacingOccurrences(of: "%@", with: list(dAdd))) }
        if !dGone.isEmpty {
            add("Dates", CaseContextText.text("context.preview.dates.gone", "Date rules that stop applying (dates already recorded stay as recorded): %@.")
                .replacingOccurrences(of: "%@", with: list(dGone)))
        }
        let oOld = os?.outputs ?? [], oNew = ns?.outputs ?? []
        let oAdd = oNew.filter { o in !oOld.contains { $0.id == o.id } }.map(\.label.text), oGone = oOld.filter { o in !oNew.contains { $0.id == o.id } }.map(\.label.text)
        if !oAdd.isEmpty { add("Outputs", CaseContextText.text("context.preview.outputs.add", "Procedure outputs offered: %@.").replacingOccurrences(of: "%@", with: list(oAdd))) }
        if !oGone.isEmpty { add("Outputs", CaseContextText.text("context.preview.outputs.gone", "Procedure outputs no longer offered: %@.").replacingOccurrences(of: "%@", with: list(oGone))) }
        if nr.isGeneral, or.isGeneral {
            if op.assignmentID != np.assignmentID {
                add("Steps", CaseContextText.text("context.preview.general", "Steps, forms, requirements and dates stay those of the general workflow."))
            }
            if op.country != np.country || op.jurisdictions != np.jurisdictions {
                add("Country", CaseContextText.text("context.preview.country", "No country-specific procedure is applied; no other country's rules or deadlines are borrowed."))
            }
        }
        return out
    }

    /// Record a change of a live case's context: an explicit numbered decision with a reason, made from the revision the
    /// person looked at (`expectedRevision`; 0 for a legacy case). Someone else's change in between → `conflict`.
    @discardableResult
    public func change(caseID: UUID, expectedRevision: Int, to proposal: CaseContextProposal, reason: String,
                       actor: String, at date: Date = Date()) async throws -> CaseProfessionalContext {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .administer)
        // CS4 — the pack is recorded exactly as proposed: the fields pin it visibly and the preview shows what it changes; a
        // pack is never adopted here behind the person's back.
        let recorded = try await database.withSavepoint("ctx_change_\(caseID.uuidString.prefix(8))") { db -> CaseProfessionalContext in
            if let current = try Self.newest(db, caseID: caseID), current.revision == expectedRevision, current.proposal.sameContext(as: proposal) {
                throw CaseContextError.unchanged
            }
            return try Self.writeRevision(db, caseID: caseID, expectedRevision: expectedRevision, proposal: proposal,
                                          origin: expectedRevision == 0 ? .legacyConfirmed : .changed, reason: reason, actor: actor, at: date)
        }
        book.record(.recorded(recorded), for: caseID)
        return recorded
    }

    /// The one confirmation of a legacy case (recorded before contexts were kept). A second confirmation is a conflict.
    @discardableResult
    public func confirmLegacy(caseID: UUID, proposal: CaseContextProposal, actor: String, at date: Date = Date()) async throws -> CaseProfessionalContext {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .administer)
        let recorded = try await database.withSavepoint("ctx_confirm_\(caseID.uuidString.prefix(8))") { db in
            try Self.writeRevision(db, caseID: caseID, expectedRevision: 0, proposal: proposal, origin: .legacyConfirmed,
                                   reason: "Confirmed for a case recorded before professional contexts were kept", actor: actor, at: date)
        }
        book.record(.recorded(recorded), for: caseID)
        return recorded
    }

    /// Take the context the team folder records (a team case worked on several Macs): the person's decision, recorded as a
    /// revision with origin "team" from the revision they looked at.
    @discardableResult
    public func adoptTeamContext(caseID: UUID, expectedRevision: Int, team: CaseTeamContextRecord, actor: String,
                                 at date: Date = Date()) async throws -> CaseProfessionalContext {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .administer)
        let p = team.proposal
        let recorded = try await database.withSavepoint("ctx_team_\(caseID.uuidString.prefix(8))") { db in
            try Self.writeRevision(db, caseID: caseID, expectedRevision: expectedRevision, proposal: p, origin: .team,
                                   reason: "Taken from the team folder (recorded there by \(team.recordedBy))", actor: actor, at: date)
        }
        book.record(.recorded(recorded), for: caseID)
        return recorded
    }

    // MARK: - Work Center runs

    /// The binding of a case-originated Work Center run: the case and the context revision in force (0 for a legacy case,
    /// which runs the general workflow). The caller passes both to WorkCenterRepository.createRun.
    public func runBinding(caseID: UUID, actor: String) async throws -> (caseID: UUID, contextRevision: Int) {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        switch try await procedureContext(caseID: caseID, needsLocalProcedure: false) {
        case .ready(let revision, _): return (caseID, revision)
        case .needsConfirmation: throw CaseContextError.conflict(expected: 0, current: nil)
        }
    }
}

// MARK: - Team folders

/// The professional context a team folder records (a signed "context" entry), by stable ids only.
public nonisolated struct CaseTeamContextRecord: Codable, Sendable, Equatable, Hashable {
    public let personaID: String?
    public let assignmentID: String?
    public let country: String
    public let jurisdictions: [CaseJurisdictionRef]
    public let packID: String?
    public let packVersion: String?
    public let terminologyID: String?
    public let sourceRevision: Int
    public let recordedBy: String

    public init(_ c: CaseProfessionalContext) {
        personaID = c.personaID; assignmentID = c.assignmentID; country = c.country; jurisdictions = c.jurisdictions
        packID = c.packID; packVersion = c.packVersion; terminologyID = c.terminologyID; sourceRevision = c.revision; recordedBy = c.actor
    }

    public var proposal: CaseContextProposal {
        CaseContextProposal(personaID: personaID, assignmentID: assignmentID, country: country, jurisdictions: jurisdictions,
                            packID: packID, packVersion: packVersion, terminologyID: terminologyID, provenance: "from the team folder")
    }
}
