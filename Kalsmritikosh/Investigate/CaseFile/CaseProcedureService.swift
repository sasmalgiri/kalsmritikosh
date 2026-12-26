//
//  CaseProcedureService.swift
//  Kalsmritikosh
//
//  CS4 (owner instructions 2026-12-10, Deep Engineering §4 "Worked change"; Language and Country §3–§4) — what a case's
//  procedure pack adds, kept in the ledger (v235) and in the records the case already has:
//
//    • the GATE: before an action that would use a pack, the case's procedure is resolved from its context; a missing,
//      outdated or out-of-scope pack (or an undecided cross-border overlap) gives the general workflow and its reason is
//      disclosed BEFORE the action — the action goes ahead only as general document work, and only once acknowledged;
//    • Pilot A (India, court-linked matter): matter references (an optional CNR checked for its shape only, court case
//      number, diary number, party names as given), hearings and orders, and the three kinds of date kept apart — a SUPPLIED
//      date (as written, with where it is said), a CALCULATED reminder (with its rule and basis; corrected only with a
//      recorded reason) and a CONFIRMED deadline (only a person confirms, naming the authority);
//    • Pilot B (England and Wales): the enquiry → actions structure over the ONE task engine and the action contracts
//      (an enquiry is a parent action; its actions are child actions raised, allocated, returned with a result and
//      reviewed); a partial return links to its existing evidence request and shows what is still missing; returning an
//      action never closes its enquiry — only the responsible person's disposition does (or a decision made elsewhere,
//      recorded with its source); a reopening and a decision log.
//
//  Every write goes through CaseFileRepository's one savepoint: the access check, a case-log line and a before/after copy
//  (sealed as 'caseAction' and 'recordRevision'). Stored values are ids; labels come from the pack in the interface language,
//  so choosing Hindi changes the words only. Nothing here calls a model or the network.
//

import Foundation
import os

// MARK: - Records

public nonisolated enum CaseProcedureDateKind: String, Sendable, CaseIterable, Codable {
    case supplied, calculated, confirmed
    public var label: String {
        switch self {
        case .supplied: return CaseContextText.text("procedure.date.supplied", "Supplied date")
        case .calculated: return CaseContextText.text("procedure.date.calculated", "Calculated reminder")
        case .confirmed: return CaseContextText.text("procedure.date.confirmed", "Confirmed deadline")
        }
    }
}

public nonisolated enum CaseProcedureRecordKind: String, Sendable, CaseIterable {
    case matterReference, hearing, order, enquiry, enquiryDisposition, enquiryReopened, decision, overlapDecision, withdrawal
}

/// One row of `case_procedure_records`.
public nonisolated struct CaseProcedureRecord: Identifiable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let caseID: UUID
    public let packID: String?
    public let packVersion: String?
    public let contextRevision: Int
    /// The stored kind (a kind this build does not know is kept as stored).
    public let kind: String
    public let subjectID: UUID?
    public let supersedesID: UUID?
    public let fields: [String: String]
    public let reason: String?
    public let decidedBy: String?
    public let decisionSource: String?
    public let actor: String
    public let recordedAt: Date
    public let erased: Bool
    public var recordKind: CaseProcedureRecordKind? { CaseProcedureRecordKind(rawValue: kind) }
    public func field(_ id: String) -> String? { fields[id] }
}

/// One row of `case_procedure_dates`.
public nonisolated struct CaseProcedureDate: Identifiable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let caseID: UUID
    public let packID: String?
    public let packVersion: String?
    public let kind: CaseProcedureDateKind
    public let subjectID: UUID?
    public let purpose: String
    public let date: Date
    public let dateText: String?
    public let sourceRef: String?
    public let ruleID: String?
    public let ruleVersion: String?
    public let basis: String?
    public let correctsID: UUID?
    public let reason: String?
    public let confirmedBy: String?
    public let authority: String?
    public let timeZone: String
    public let actor: String
    public let recordedAt: Date

    /// The basis in the interface language: a calculated reminder's rule re-worded from its stored values; a correction's
    /// basis and every other stored text as recorded.
    public var basisText: String? {
        guard let basis else { return nil }
        if kind == .calculated, correctsID == nil, let parsed = Self.parseReminderBasis(basis),
           let rule = ProcedurePacksBundled.indiaCourtLinkedMatter.spec("lawyer.litigation")?.dateRules.first(where: { $0.id == "reminder" }) {
            return rule.basis.text.replacingOccurrences(of: "%1$@", with: "\(parsed.days)").replacingOccurrences(of: "%2$@", with: parsed.from)
        }
        return basis
    }

    static func reminderBasis(days: Int, from: String) -> String { "days=\(days)|from=\(from)" }
    static func parseReminderBasis(_ s: String) -> (days: Int, from: String)? {
        let parts = s.components(separatedBy: "|")
        guard parts.count == 2, parts[0].hasPrefix("days="), parts[1].hasPrefix("from="), let d = Int(parts[0].dropFirst(5)) else { return nil }
        return (d, String(parts[1].dropFirst(5)))
    }
}

/// The dates about one record (an order, a hearing), the three kinds apart.
public nonisolated struct CaseProcedureDateSet: Sendable, Equatable {
    public let subjectID: UUID?
    public let supplied: [CaseProcedureDate]
    /// Every calculated reminder and correction, oldest first.
    public let calculatedHistory: [CaseProcedureDate]
    public let confirmed: [CaseProcedureDate]
    /// The reminder in force: the newest of a correction chain (corrections never erase the earlier rows).
    public var currentReminder: CaseProcedureDate? {
        let corrected = Set(calculatedHistory.compactMap(\.correctsID))
        return calculatedHistory.last { !corrected.contains($0.id) }
    }
}

/// The case's procedure as the gate and every screen see it.
public nonisolated struct CaseProcedureState: Sendable, Equatable {
    public let caseID: UUID
    public let context: CaseContextResolution
    public let resolution: ProcedureResolution
    public let overlapDecision: ProcedureOverlapChoice?
    /// The statement in the interface language (context line, live gate).
    public let statement: String
    /// The same in English (report, certificate, SOP handbook — documents stay English until CS5).
    public let englishStatement: String
    public var contextRevision: Int { context.revision }
}

/// One action of an enquiry, as the register lists it.
public nonisolated struct CaseEnquiryAction: Identifiable, Sendable, Equatable {
    public enum Stage: String, Sendable { case raised, allocated, returned, reviewed, returnedForRevision, cancelled
        public var label: String {
            switch self {
            case .raised: return CaseContextText.text("procedure.ew.stage.raised", "Raised")
            case .allocated: return CaseContextText.text("procedure.ew.stage.allocated", "Allocated")
            case .returned: return CaseContextText.text("procedure.ew.stage.returned", "Returned — waiting for review")
            case .reviewed: return CaseContextText.text("procedure.ew.stage.reviewed", "Reviewed")
            case .returnedForRevision: return CaseContextText.text("procedure.ew.stage.revision", "Sent back for revision")
            case .cancelled: return CaseContextText.text("procedure.ew.stage.cancelled", "Cancelled")
            }
        }
    }
    public let id: UUID
    public let title: String
    public let assignee: String?
    public let stage: Stage
    public let isOpen: Bool
    public let latestOutcome: CaseResultOutcomeKind?
    public let latestRevision: Int?
    public let requestIDs: [UUID]
    /// Expected items of the linked requests with no counted receipt.
    public let missingItems: [String]
    // Form standards §B1 (2026-12-12) — the action-return annex: the action's stable printed reference (from its id, so
    // it never changes when other actions are added or withdrawn), when and by whom it was raised, every allocation, the
    // instructions and expected result, the reviewer, every return (revision) and every review of it, and its status.
    public var reference: String = ""
    public var raisedAt: Date? = nil
    public var raisedBy: String? = nil
    public var instructions: String? = nil
    public var expectedResult: String? = nil
    public var reviewer: String? = nil
    public var allocations: [CaseActionAllocation] = []
    public var returns: [CaseActionResult] = []
    public var reviews: [CaseActionResultReview] = []
    public var status: ProfessionalTaskStatus? = nil
}

/// Form standards §B1 — one allocation of an action (to whom, why, when), from the action's routing history.
public nonisolated struct CaseActionAllocation: Sendable, Equatable {
    public let person: String
    public let reason: String
    public let at: Date
}

/// One enquiry (a line of enquiry / investigative lead) of the register.
public nonisolated struct CaseEnquiry: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let recordID: UUID
    public let question: String
    public let whyItMatters: String
    public let competingAccount: String?
    public let responsible: String?
    public let isOpen: Bool
    public let disposition: CaseProcedureRecord?
    public let actions: [CaseEnquiryAction]
    public var openActionCount: Int { actions.filter(\.isOpen).count }
    /// Form standards §B1 — the enquiry's stable printed reference and when it was opened.
    public var reference: String = ""
    public var openedAt: Date? = nil

    /// A stable printed reference from a record's id ("ENQ-1A2B3C4D", "ACT-5E6F7A8B"): the same id always prints the
    /// same reference, whatever else the register holds.
    public static func reference(_ prefix: String, _ id: UUID) -> String { prefix + "-" + id.uuidString.prefix(8).uppercased() }
}

public nonisolated enum CaseEnquiryOutcome: String, Sendable, CaseIterable {
    case supports, challenges, unresolved
    public var label: String {
        switch self {
        case .supports: return CaseContextText.text("procedure.ew.outcome.supports", "Supports the proposition")
        case .challenges: return CaseContextText.text("procedure.ew.outcome.challenges", "Challenges the proposition")
        case .unresolved: return CaseContextText.text("procedure.ew.outcome.unresolved", "Leaves it unresolved")
        }
    }
}

public nonisolated enum CaseProcedureError: Error, Equatable, LocalizedError {
    /// The case runs the general workflow for this action: the disclosure must be seen first (then acknowledged).
    case disclosureRequired(String)
    /// The general workflow does not offer this at all (a calculated reminder needs a pack's rule).
    case unavailableInGeneral(String)
    /// The case's pack is another one (an England-and-Wales case has no CNR).
    case otherProcedure(String)
    case contextNotConfirmed
    case notInPack(String)
    case notFound(String)
    case blank(String)
    case notResponsible(String)
    case automatedConfirmation
    case alreadyDisposed
    case notDisposed
    case stillOpen([String])
    case contextChanged
    /// CS5 follow-up — the contradiction an enquiry is opened from is not one of this case's (unknown, or its documents are
    /// not in the case's scope).
    case contradictionNotInCase

    public var errorDescription: String? {
        switch self {
        case .disclosureRequired(let s): return s + " " + CaseContextText.text("procedure.error.ack", "Read this first; the action can then be recorded as general work.")
        case .unavailableInGeneral(let s): return s + " " + CaseContextText.text("procedure.error.general", "This needs a country procedure, so it is not offered.")
        case .otherProcedure(let s): return CaseContextText.text("procedure.error.other", "This case follows another procedure: %@").replacingOccurrences(of: "%@", with: s)
        case .contextNotConfirmed: return CaseContextText.text("procedure.error.confirm", "Confirm this case's professional context first (Confirm… under its name).")
        case .notInPack(let f): return CaseContextText.text("procedure.error.field", "The case's procedure has no field “%@”.").replacingOccurrences(of: "%@", with: f)
        case .notFound(let w): return CaseContextText.text("procedure.error.notFound", "Not found in this case: %@.").replacingOccurrences(of: "%@", with: w)
        case .blank(let w): return CaseContextText.text("procedure.error.blank", "%@ is required.").replacingOccurrences(of: "%@", with: w)
        case .notResponsible(let who): return CaseContextText.text("procedure.error.responsible", "Only %@, who is responsible for this enquiry, records its disposition. To record their decision made elsewhere, give its source.").replacingOccurrences(of: "%@", with: who)
        case .automatedConfirmation: return CaseContextText.text("procedure.error.person", "Only a person confirms a deadline; the app never does.")
        case .alreadyDisposed: return CaseContextText.text("procedure.error.disposed", "This enquiry already has a disposition. Reopen it first.")
        case .notDisposed: return CaseContextText.text("procedure.error.open", "This enquiry is open.")
        case .stillOpen(let t): return CaseContextText.text("procedure.error.stillOpen", "Still open and required: %@. Finish them or record an exception for each.").replacingOccurrences(of: "%@", with: t.joined(separator: "; "))
        case .contextChanged: return CaseContextText.text("procedure.error.changed", "The case's professional context changed meanwhile. Look again, then record it.")
        case .contradictionNotInCase: return CaseContextText.text("procedure.error.contradiction", "That contradiction is not one of this case's: it is not recorded, or its documents are not in the case. Choose one from the list.")
        }
    }
}

// MARK: - Service

public actor CaseProcedureService {
    public let caseFiles: CaseFileService
    public let contexts: CaseContextService
    nonisolated let library: ProcedurePackLibrary
    nonisolated let now: @Sendable () -> Date
    var file: CaseFileRepository { caseFiles.file }
    var database: Database { caseFiles.file.database }

    public init(caseFiles: CaseFileService, contexts: CaseContextService, library: ProcedurePackLibrary = .bundled,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.caseFiles = caseFiles; self.contexts = contexts; self.library = library; self.now = now
    }

    static let recordColumns = """
        id, case_id, pack_id, pack_version, context_revision, record_kind, subject_id, supersedes_id, fields_json, reason, decided_by,
        decision_source, actor, recorded_at, erased_at
        """
    static let dateColumns = """
        id, case_id, pack_id, pack_version, date_kind, subject_id, purpose, date_value, date_text, source_ref, rule_id, rule_version, basis,
        corrects_id, reason, confirmed_by, authority, time_zone, actor, recorded_at
        """

    nonisolated static func decodeRecord(_ r: SQLRow) -> CaseProcedureRecord? {
        guard let id = r.uuid(0), let c = r.uuid(1), let kind = r.string(5), let actor = r.string(12), let at = r.date(13) else { return nil }
        let fields = (r.string(8).flatMap { try? JSONDecoder().decode([String: String].self, from: Data($0.utf8)) }) ?? [:]
        return CaseProcedureRecord(id: id, caseID: c, packID: r.string(2), packVersion: r.string(3), contextRevision: Int(r.int(4) ?? 0), kind: kind,
                                   subjectID: r.uuid(6), supersedesID: r.uuid(7), fields: fields, reason: r.string(9), decidedBy: r.string(10),
                                   decisionSource: r.string(11), actor: actor, recordedAt: at, erased: !r.isNull(14))
    }

    nonisolated static func decodeDate(_ r: SQLRow) -> CaseProcedureDate? {
        guard let id = r.uuid(0), let c = r.uuid(1), let k = r.string(4).flatMap(CaseProcedureDateKind.init(rawValue:)), let purpose = r.string(6),
              let d = r.date(7), let tz = r.string(17), let actor = r.string(18), let at = r.date(19) else { return nil }
        return CaseProcedureDate(id: id, caseID: c, packID: r.string(2), packVersion: r.string(3), kind: k, subjectID: r.uuid(5), purpose: purpose, date: d,
                                 dateText: r.string(8), sourceRef: r.string(9), ruleID: r.string(10), ruleVersion: r.string(11), basis: r.string(12),
                                 correctsID: r.uuid(13), reason: r.string(14), confirmedBy: r.string(15), authority: r.string(16), timeZone: tz,
                                 actor: actor, recordedAt: at)
    }

    nonisolated static func json(_ fields: [String: String]) -> String {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        return (try? enc.encode(fields)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }

    nonisolated static func clean(_ s: String?, _ what: String) throws -> String {
        let t = (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw CaseProcedureError.blank(what) }
        return t
    }

    // MARK: Reading

    /// The case's procedure: its context from the ledger, the overlap decision recorded for that context revision, and the
    /// pack (or the general workflow with its reason), with the one statement.
    public func state(caseID: UUID) async throws -> CaseProcedureState {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let ctx = try await contexts.resolve(caseID: caseID)
        let decision = try await overlapDecision(caseID: caseID, revision: ctx.revision)
        return Self.state(caseID: caseID, context: ctx, decision: decision, at: now(), library: library)
    }

    /// The pure state (tests and the screens use the same).
    public nonisolated static func state(caseID: UUID, context: CaseContextResolution, decision: ProcedureOverlapChoice?, at now: Date,
                                         library: ProcedurePackLibrary = .bundled) -> CaseProcedureState {
        let proposal = context.context?.proposal ?? CaseContextProposal(personaID: context.persona?.rawValue, assignmentID: nil, country: CaseCountry.unspecified)
        let r = ProcedureLoader.resolve(proposal, overlapDecision: decision, at: now, library: library)
        return CaseProcedureState(caseID: caseID, context: context, resolution: r, overlapDecision: decision,
                                  statement: CaseProcedureStatement.line(proposal, r), englishStatement: CaseProcedureStatement.englishLine(proposal, r))
    }

    func overlapDecision(caseID: UUID, revision: Int) async throws -> ProcedureOverlapChoice? {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await database.query("""
            SELECT fields_json FROM case_procedure_records WHERE upper(case_id) = upper(?) AND record_kind = 'overlapDecision' AND context_revision = ?
            ORDER BY recorded_at DESC, rowid DESC LIMIT 1;
            """, [.uuid(caseID), .integer(Int64(revision))]).first
            .flatMap { $0.string(0) }.flatMap { try? JSONDecoder().decode([String: String].self, from: Data($0.utf8)) }
            .flatMap { $0["choice"] }.flatMap(ProcedureOverlapChoice.init(rawValue:))
    }

    /// Every procedure record of the case, oldest first (withdrawn ones included; `active` leaves them out).
    public func records(caseID: UUID) async throws -> [CaseProcedureRecord] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await database.query("SELECT \(Self.recordColumns) FROM case_procedure_records WHERE upper(case_id) = upper(?) ORDER BY recorded_at, rowid;",
                                        [.uuid(caseID)]).compactMap(Self.decodeRecord)
    }

    /// The records still in force (not withdrawn).
    public func activeRecords(caseID: UUID, kind: CaseProcedureRecordKind? = nil) async throws -> [CaseProcedureRecord] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let all = try await records(caseID: caseID)
        let withdrawn = Set(all.filter { $0.kind == CaseProcedureRecordKind.withdrawal.rawValue }.compactMap(\.supersedesID))
        return all.filter { !withdrawn.contains($0.id) && $0.kind != CaseProcedureRecordKind.withdrawal.rawValue && (kind == nil || $0.kind == kind?.rawValue) }
    }

    public func dates(caseID: UUID) async throws -> [CaseProcedureDate] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await database.query("SELECT \(Self.dateColumns) FROM case_procedure_dates WHERE upper(case_id) = upper(?) ORDER BY recorded_at, rowid;",
                                        [.uuid(caseID)]).compactMap(Self.decodeDate)
    }

    /// The dates about one record, the three kinds apart.
    public func dateSet(caseID: UUID, subjectID: UUID) async throws -> CaseProcedureDateSet {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let all = try await dates(caseID: caseID).filter { $0.subjectID == subjectID }
        return CaseProcedureDateSet(subjectID: subjectID, supplied: all.filter { $0.kind == .supplied },
                                    calculatedHistory: all.filter { $0.kind == .calculated }, confirmed: all.filter { $0.kind == .confirmed })
    }

    // MARK: The gate

    /// Before an action that would use `packID`: the pack and its assignment, or the disclosure of the general workflow
    /// (thrown unless the person has seen it and goes ahead with general work). A legacy case confirms its context first.
    func gate(caseID: UUID, packID: String, acknowledgedGeneral: Bool) async throws -> (state: CaseProcedureState, pack: ProcedurePack?) {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        if case .needsConfirmation = try await contexts.procedureContext(caseID: caseID, needsLocalProcedure: true) {
            throw CaseProcedureError.contextNotConfirmed
        }
        let s = try await state(caseID: caseID)
        if let p = s.resolution.pack {
            guard p.packID == packID else { throw CaseProcedureError.otherProcedure(s.statement) }
            return (s, p)
        }
        guard acknowledgedGeneral else { throw CaseProcedureError.disclosureRequired(s.statement) }
        return (s, nil)
    }

    /// What the person sees before an action that would use `packID` (nil: the pack applies, nothing to disclose).
    public func disclosure(caseID: UUID, packID: String) async throws -> String? {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let s = try await state(caseID: caseID)
        if let p = s.resolution.pack, p.packID == packID { return nil }
        return s.statement
    }

    // MARK: Writing

    /// One procedure record (and optional dates) through the case file's one savepoint, stamped with the pack and the context
    /// revision in force (refused if the context changed since the gate).
    @discardableResult
    func writeRecord(caseID: UUID, state s: CaseProcedureState, pack: ProcedurePack?, kind: CaseProcedureRecordKind, subjectID: UUID? = nil,
                     supersedes: UUID? = nil, fields: [String: String], reason: String? = nil, decidedBy: String? = nil, decisionSource: String? = nil,
                     dates: [CaseProcedureDateDraft] = [], action: String, detail: String, actor: String, at date: Date,
                     extra: (@Sendable (isolated Database) throws -> Void)? = nil) async throws -> UUID {
        let id = UUID()
        let revision = s.contextRevision
        let dateIDs = dates.map { _ in UUID() }
        try await file.write("cf_proc", caseID: caseID, actor: actor, action: action, detail: detail, at: date,
                             capture: CaseRecordCapture(kind: "procedureRecord", table: "case_procedure_records", recordID: id),
                             alsoCapture: dateIDs.map { CaseRecordCapture(kind: "procedureDate", table: "case_procedure_dates", recordID: $0) }, reason: reason) { db in
            let newest = Int(try db.query("SELECT COALESCE(MAX(revision), 0) FROM case_context_revisions WHERE upper(case_id) = upper(?);", [.uuid(caseID)]).first?.int(0) ?? 0)
            guard newest == revision else { throw CaseProcedureError.contextChanged }
            try db.exec("""
                INSERT INTO case_procedure_records (id, case_id, pack_id, pack_version, context_revision, record_kind, subject_id, supersedes_id, fields_json,
                    fields_sha256, reason, reason_sha256, decided_by, decision_source, actor, recorded_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(caseID), .optionalText(pack?.packID), .optionalText(pack?.version), .integer(Int64(revision)), .text(kind.rawValue),
                      subjectID.map { .uuid($0) } ?? .null, supersedes.map { .uuid($0) } ?? .null, .text(Self.json(fields)),
                      .text(CaseFileHash.sha256(Self.json(fields))), .optionalText(reason), .optionalText(reason.map(CaseFileHash.sha256)),
                      .optionalText(decidedBy), .optionalText(decisionSource), .text(actor), .date(date)])
            for (i, d) in dates.enumerated() {
                try Self.insertDate(db, id: dateIDs[i], caseID: caseID, pack: pack, d.subject ?? id, d, actor: actor, at: date)
            }
            try extra?(db)
        }
        return id
    }

    static func insertDate(_ db: isolated Database, id: UUID, caseID: UUID, pack: ProcedurePack?, _ subject: UUID, _ d: CaseProcedureDateDraft,
                           actor: String, at date: Date) throws {
        try db.exec("""
            INSERT INTO case_procedure_dates (id, case_id, pack_id, pack_version, date_kind, subject_id, purpose, date_value, date_text, source_ref, rule_id,
                rule_version, basis, corrects_id, reason, confirmed_by, authority, words_sha256, time_zone, actor, recorded_at)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
            """, [.uuid(id), .uuid(caseID), .optionalText(pack?.packID), .optionalText(pack?.version), .text(d.kind.rawValue), .uuid(subject), .text(d.purpose),
                  .date(d.date), .optionalText(d.dateText), .optionalText(d.sourceRef), .optionalText(d.ruleID), .optionalText(d.ruleVersion),
                  .optionalText(d.basis), d.corrects.map { .uuid($0) } ?? .null, .optionalText(d.reason), .optionalText(d.confirmedBy),
                  .optionalText(d.authority), .text(d.wordsDigest), .text(d.timeZone), .text(actor), .date(date)])
    }

    /// Withdraw a record (a wrong reference, a hearing entered on the wrong matter), with the reason. It stays in the ledger.
    public func withdraw(caseID: UUID, recordID: UUID, reason: String, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let why = try Self.clean(reason, CaseContextText.text("procedure.field.reason", "The reason"))
        let s = try await state(caseID: caseID)
        guard try await records(caseID: caseID).contains(where: { $0.id == recordID }) else { throw CaseProcedureError.notFound(recordID.uuidString) }
        try await writeRecord(caseID: caseID, state: s, pack: s.resolution.pack, kind: .withdrawal, supersedes: recordID, fields: [:], reason: why,
                              action: "procedureRecordWithdrawn", detail: why, actor: actor, at: date)
    }

    /// The decision on a cross-border case's overlaps, for the context revision in force (administer).
    @discardableResult
    public func decideOverlap(caseID: UUID, choice: ProcedureOverlapChoice, reason: String, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .administer)
        let why = try Self.clean(reason, CaseContextText.text("procedure.field.reason", "The reason"))
        let s = try await state(caseID: caseID)
        guard !s.resolution.undecidedOverlaps.isEmpty || s.overlapDecision != nil else { throw CaseProcedureError.notFound(CaseContextText.text("procedure.overlap.none", "an overlap to decide")) }
        return try await writeRecord(caseID: caseID, state: s, pack: nil, kind: .overlapDecision, fields: ["choice": choice.rawValue], reason: why, decidedBy: actor,
                                     action: "overlapDecided", detail: "\(choice.rawValue): \(why)", actor: actor, at: date)
    }

    /// An entry of the decision log (a decision and its reason; a decision made elsewhere names its source).
    @discardableResult
    public func recordDecision(caseID: UUID, decision: String, reason: String, decidedBy: String? = nil, decisionSource: String? = nil, actor: String,
                               at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let text = try Self.clean(decision, CaseContextText.text("procedure.field.decision", "The decision"))
        let why = try Self.clean(reason, CaseContextText.text("procedure.field.reason", "The reason"))
        let by = CaseFileRepository.blankToNil(decidedBy) ?? actor
        if by != actor, CaseFileRepository.blankToNil(decisionSource) == nil {
            throw CaseProcedureError.blank(CaseContextText.text("procedure.field.source", "The source of a decision made by someone else"))
        }
        let s = try await state(caseID: caseID)
        return try await writeRecord(caseID: caseID, state: s, pack: s.resolution.pack, kind: .decision, fields: ["decision": text], reason: why, decidedBy: by,
                                     decisionSource: CaseFileRepository.blankToNil(decisionSource), action: "decisionLogged", detail: text, actor: actor, at: date)
    }

    /// The decision log: decisions, dispositions, reopenings and overlap decisions, in order.
    public func decisionLog(caseID: UUID) async throws -> [CaseProcedureRecord] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await activeRecords(caseID: caseID).filter {
            [CaseProcedureRecordKind.decision, .enquiryDisposition, .enquiryReopened, .overlapDecision].map(\.rawValue).contains($0.kind)
        }
    }
}

/// A date to record with a procedure record.
public nonisolated struct CaseProcedureDateDraft: Sendable, Equatable {
    public var kind: CaseProcedureDateKind
    public var subject: UUID?
    public var purpose: String
    public var date: Date
    public var dateText: String?
    public var sourceRef: String?
    public var ruleID: String?
    public var ruleVersion: String?
    public var basis: String?
    public var corrects: UUID?
    public var reason: String?
    public var confirmedBy: String?
    public var authority: String?
    public var timeZone: String

    /// The digest of the date's words (as written, source, basis, reason, authority) — what the seal uses, kept by an erasure.
    public var wordsDigest: String {
        CaseFileHash.sha256([dateText, sourceRef, basis, reason, authority].map { $0 ?? "" }.joined(separator: "\u{1F}"))
    }
}

// MARK: - Pilot A: India, court-linked matter

extension CaseProcedureService {
    nonisolated var indiaID: String { ProcedurePacksBundled.indiaCourtLinkedID }

    /// Add a matter reference (CNR, court case number, diary number, party name as given). The value is kept exactly as
    /// typed; a CNR of an unexpected shape is kept with the format hint (returned), never refused or looked up.
    @discardableResult
    public func addMatterReference(caseID: UUID, field: String, value: String, acknowledgedGeneral: Bool = false, actor: String,
                                   at date: Date = Date()) async throws -> (id: UUID, formatHint: String?) {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let v = try Self.clean(value, CaseContextText.text("procedure.field.value", "The value"))
        let g = try await gate(caseID: caseID, packID: indiaID, acknowledgedGeneral: acknowledgedGeneral)
        let specField = (g.pack?.spec("lawyer.litigation") ?? ProcedurePacksBundled.indiaCourtLinkedMatter.spec("lawyer.litigation"))?.field(field)
        guard let f = specField, f.id != "forum" else { throw CaseProcedureError.notInPack(field) }
        let hint = f.validation.flatMap { $0.check(v) ? nil : $0.message.text }
        let id = try await writeRecord(caseID: caseID, state: g.state, pack: g.pack, kind: .matterReference,
                                       fields: ["field": field, "value": v, "formatHint": hint == nil ? "ok" : "unexpectedShape"],
                                       action: "procedureRecorded", detail: "\(field): \(v)", actor: actor, at: date)
        return (id, hint)
    }

    /// Record a hearing with its SUPPLIED date (as written, with where it is said).
    @discardableResult
    public func addHearing(caseID: UUID, date hearing: Date, dateText: String?, source: String, purpose: String, forum: String? = nil, outcome: String? = nil,
                           acknowledgedGeneral: Bool = false, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let src = try Self.clean(source, CaseContextText.text("procedure.field.source2", "Where the date is said"))
        let g = try await gate(caseID: caseID, packID: indiaID, acknowledgedGeneral: acknowledgedGeneral)
        var fields = ["purpose": purpose.trimmingCharacters(in: .whitespacesAndNewlines)]
        if let forum = CaseFileRepository.blankToNil(forum) { fields["forum"] = forum }
        if let outcome = CaseFileRepository.blankToNil(outcome) { fields["outcome"] = outcome }
        let tz = g.pack?.spec("lawyer.litigation")?.conventions.timeZone ?? TimeZone.current.identifier
        return try await writeRecord(caseID: caseID, state: g.state, pack: g.pack, kind: .hearing, fields: fields,
                                     dates: [CaseProcedureDateDraft(kind: .supplied, purpose: "hearingDate", date: hearing, dateText: CaseFileRepository.blankToNil(dateText),
                                                                    sourceRef: src, timeZone: tz)],
                                     action: "procedureRecorded", detail: "hearing", actor: actor, at: date)
    }

    /// Record an order with its SUPPLIED date.
    @discardableResult
    public func addOrder(caseID: UUID, hearingID: UUID? = nil, orderDate: Date, dateText: String?, source: String, summary: String, directions: String? = nil,
                         acknowledgedGeneral: Bool = false, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let src = try Self.clean(source, CaseContextText.text("procedure.field.source2", "Where the date is said"))
        let text = try Self.clean(summary, CaseContextText.text("procedure.field.summary", "What the order says"))
        let g = try await gate(caseID: caseID, packID: indiaID, acknowledgedGeneral: acknowledgedGeneral)
        if let h = hearingID, try await !activeRecords(caseID: caseID, kind: .hearing).contains(where: { $0.id == h }) { throw CaseProcedureError.notFound("hearing") }
        var fields = ["summary": text]
        if let d = CaseFileRepository.blankToNil(directions) { fields["directions"] = d }
        let tz = g.pack?.spec("lawyer.litigation")?.conventions.timeZone ?? TimeZone.current.identifier
        return try await writeRecord(caseID: caseID, state: g.state, pack: g.pack, kind: .order, subjectID: hearingID, fields: fields,
                                     dates: [CaseProcedureDateDraft(kind: .supplied, purpose: "orderDate", date: orderDate, dateText: CaseFileRepository.blankToNil(dateText),
                                                                    sourceRef: src, timeZone: tz)],
                                     action: "procedureRecorded", detail: "order", actor: actor, at: date)
    }

    /// A CALCULATED reminder `days` after the order's supplied date — never a deadline; its basis is stored. Needs the pack:
    /// under the general workflow it is not offered (the disclosure says why).
    @discardableResult
    public func calculateReminder(caseID: UUID, orderID: UUID, days: Int, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let s = try await state(caseID: caseID)
        guard let pack = s.resolution.pack, pack.packID == indiaID, let rule = pack.rules.first(where: { $0.id == "in.cl.reminder" }) else {
            throw CaseProcedureError.unavailableInGeneral(s.statement)
        }
        guard days > 0, days <= 3650 else { throw CaseProcedureError.blank(CaseContextText.text("procedure.field.days", "A number of days")) }
        guard let supplied = try await dateSet(caseID: caseID, subjectID: orderID).supplied.first(where: { $0.purpose == "orderDate" }) else {
            throw CaseProcedureError.notFound("order")
        }
        let tz = TimeZone(identifier: supplied.timeZone) ?? .current
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        guard let due = cal.date(byAdding: .day, value: days, to: supplied.date) else { throw CaseProcedureError.notFound("date") }
        let draft = CaseProcedureDateDraft(kind: .calculated, purpose: "reminder", date: due, ruleID: rule.id, ruleVersion: "\(pack.version)/\(rule.version)",
                                           basis: CaseProcedureDate.reminderBasis(days: days, from: supplied.dateText ?? CaseProcedureStatement.day(supplied.date)),
                                           timeZone: supplied.timeZone)
        let id = UUID()
        try await file.write("cf_procd", caseID: caseID, actor: actor, action: "procedureDateRecorded", detail: "calculated reminder: \(days) days",
                             at: date, capture: CaseRecordCapture(kind: "procedureDate", table: "case_procedure_dates", recordID: id)) { db in
            try Self.insertDate(db, id: id, caseID: caseID, pack: pack, orderID, draft, actor: actor, at: date)
        }
        return id
    }

    /// Correct a calculated reminder: a new row naming it, with the corrected date, the basis and the reason. The earlier
    /// reminder stays recorded.
    @discardableResult
    public func correctReminder(caseID: UUID, reminderID: UUID, to newDate: Date, basis: String, reason: String, actor: String,
                                at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let why = try Self.clean(reason, CaseContextText.text("procedure.field.reason", "The reason"))
        let b = try Self.clean(basis, CaseContextText.text("procedure.field.basis", "The basis of the corrected date"))
        guard let old = try await dates(caseID: caseID).first(where: { $0.id == reminderID && $0.kind == .calculated }) else {
            throw CaseProcedureError.notFound("reminder")
        }
        let draft = CaseProcedureDateDraft(kind: .calculated, purpose: old.purpose, date: newDate, ruleID: old.ruleID, ruleVersion: old.ruleVersion, basis: b,
                                           corrects: reminderID, reason: why, timeZone: old.timeZone)
        let id = UUID()
        let pack = old.packID.flatMap { p in old.packVersion.flatMap { library.pack(p, version: $0) } }
        try await file.write("cf_procc", caseID: caseID, actor: actor, action: "procedureDateCorrected", detail: why, at: date,
                             capture: CaseRecordCapture(kind: "procedureDate", table: "case_procedure_dates", recordID: id), reason: why) { db in
            try Self.insertDate(db, id: id, caseID: caseID, pack: pack, old.subjectID ?? reminderID, draft, actor: actor, at: date)
        }
        return id
    }

    /// A CONFIRMED deadline: only a person, naming the authority (the order or the law). Never the app.
    @discardableResult
    public func confirmDeadline(caseID: UUID, subjectID: UUID, date due: Date, authority: String, acknowledgedGeneral: Bool = false, actor: String,
                                at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .review)
        let who = try Self.clean(actor, CaseContextText.text("procedure.field.person", "The person confirming"))
        guard who != CaseMapRepository.appActor, !who.lowercased().hasPrefix("the app") else { throw CaseProcedureError.automatedConfirmation }
        let auth = try Self.clean(authority, CaseContextText.text("procedure.field.authority", "The authority (the order or the law)"))
        let g = try await gate(caseID: caseID, packID: indiaID, acknowledgedGeneral: acknowledgedGeneral)
        guard try await activeRecords(caseID: caseID).contains(where: { $0.id == subjectID }) else { throw CaseProcedureError.notFound("record") }
        let tz = g.pack?.spec("lawyer.litigation")?.conventions.timeZone ?? TimeZone.current.identifier
        let draft = CaseProcedureDateDraft(kind: .confirmed, purpose: "deadline", date: due, ruleID: g.pack == nil ? nil : "in.cl.confirmed",
                                           ruleVersion: g.pack.map { "\($0.version)/1" }, confirmedBy: who, authority: auth, timeZone: tz)
        let id = UUID()
        let pack = g.pack, revision = g.state.contextRevision
        try await file.write("cf_procf", caseID: caseID, actor: who, action: "deadlineConfirmed", detail: auth, at: date,
                             capture: CaseRecordCapture(kind: "procedureDate", table: "case_procedure_dates", recordID: id)) { db in
            let newest = Int(try db.query("SELECT COALESCE(MAX(revision), 0) FROM case_context_revisions WHERE upper(case_id) = upper(?);", [.uuid(caseID)]).first?.int(0) ?? 0)
            guard newest == revision else { throw CaseProcedureError.contextChanged }
            try Self.insertDate(db, id: id, caseID: caseID, pack: pack, subjectID, draft, actor: who, at: date)
        }
        return id
    }

    /// The matter's chronology: hearings and orders by their supplied dates.
    public func chronology(caseID: UUID) async throws -> [(record: CaseProcedureRecord, supplied: CaseProcedureDate?)] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let recs = try await activeRecords(caseID: caseID).filter { $0.kind == "hearing" || $0.kind == "order" }
        let ds = try await dates(caseID: caseID).filter { $0.kind == .supplied }
        return recs.map { r in (r, ds.first { $0.subjectID == r.id }) }
            .sorted { ($0.supplied?.date ?? $0.record.recordedAt, $0.record.recordedAt) < ($1.supplied?.date ?? $1.record.recordedAt, $1.record.recordedAt) }
    }
}

// MARK: - Pilot B: England and Wales, enquiries and actions

extension CaseProcedureService {
    nonisolated var ewID: String { ProcedurePacksBundled.englandWalesID }

    /// Open a line of enquiry: a parent action of the case (the one task engine, its contract naming the responsible person)
    /// and its enquiry record (question, why it matters, a competing account). Returns the enquiry's id — the action's id,
    /// the same id the map shows.
    @discardableResult
    public func openEnquiry(caseID: UUID, question: String, whyItMatters: String, competingAccount: String? = nil, responsible: String,
                            reviewer: String? = nil, fromContradiction: UUID? = nil, acknowledgedGeneral: Bool = false, actor: String,
                            at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let q = try Self.clean(question, CaseContextText.text("procedure.ew.field.question", "Question"))
        let why = try Self.clean(whyItMatters, CaseContextText.text("procedure.ew.field.why", "Why it matters"))
        let owner = try Self.clean(responsible, CaseContextText.text("procedure.ew.field.responsible", "Responsible person"))
        // CS5 follow-up — the contradiction named must be recorded and inside this case's scope (both its sides), checked
        // before anything is written.
        if let c = fromContradiction { try await requireContradictionInCase(c, caseID: caseID) }
        let g = try await gate(caseID: caseID, packID: ewID, acknowledgedGeneral: acknowledgedGeneral)
        let task = try await caseFiles.createAction(caseID: caseID, CaseFileService.ChildAction(
            title: q, purpose: why, deliverable: CaseContextText.text("procedure.ew.deliverable", "A disposition with its rationale, the material reviewed and what remains uncertain"),
            responsible: owner, reviewer: CaseFileRepository.blankToNil(reviewer)), actor: actor, at: date)
        var fields = ["question": q, "whyItMatters": why, "responsible": owner]
        if let c = CaseFileRepository.blankToNil(competingAccount) { fields["competingAccount"] = c }
        // CS5 slice 1 — an enquiry opened from a contradiction names it (the map and the register show the same link).
        if let c = fromContradiction { fields["fromContradiction"] = c.uuidString }
        do {
            try await writeRecord(caseID: caseID, state: g.state, pack: g.pack, kind: .enquiry, subjectID: task, fields: fields,
                                  action: "enquiryOpened", detail: q, actor: actor, at: date)
        } catch {
            KalsmritikoshLog.app.error("Enquiry record not written; cancelling its action: \(error.localizedDescription, privacy: .public)")
            do { try await caseFiles.setTaskStatus(caseID: caseID, taskID: task, to: .cancelled, actor: actor, at: date) } catch {
                KalsmritikoshLog.app.error("The enquiry's action could not be cancelled: \(error.localizedDescription, privacy: .public)")
            }
            throw error
        }
        return task
    }

    /// The contradiction is a recorded one and each document it rests on is, at its current version, a source of this case
    /// (the same rule as the case's contradiction list: every side in scope).
    func requireContradictionInCase(_ id: UUID, caseID: UUID) async throws {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let rows = try await database.query("SELECT evidence_a, evidence_b FROM contradictions WHERE id = ?;", [.uuid(id)])
        guard let row = rows.first else { throw CaseProcedureError.contradictionNotInCase }
        let sides = [row.uuid(0), row.uuid(1)].compactMap { $0 }
        guard !sides.isEmpty else { throw CaseProcedureError.contradictionNotInCase }
        for object in sides {
            let inCase = try await database.query("""
            SELECT 1 FROM knowledge_objects ko
            JOIN source_versions sv ON sv.logical_source_id = ko.file_id AND sv.is_current = 1
            JOIN investigation_case_sources s ON s.case_id = ? AND s.in_scope = 1 AND s.source_kind = 'sourceVersion' AND s.source_ref = sv.id COLLATE NOCASE
            WHERE ko.id = ? LIMIT 1;
            """, [.uuid(caseID), .uuid(object)])
            if inCase.isEmpty { throw CaseProcedureError.contradictionNotInCase }
        }
    }

    func enquiryRecord(caseID: UUID, enquiryID: UUID) async throws -> CaseProcedureRecord {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        guard let r = try await activeRecords(caseID: caseID, kind: .enquiry).first(where: { $0.subjectID == enquiryID }) else {
            throw CaseProcedureError.notFound(CaseContextText.text("procedure.ew.notFound", "enquiry"))
        }
        return r
    }

    /// Raise an action on an enquiry (a child action of its parent action). Several actions may serve one enquiry.
    @discardableResult
    public func raiseAction(caseID: UUID, enquiryID: UUID, title: String, purpose: String, expectedResult: String, allocateTo: String? = nil,
                            actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        _ = try await enquiryRecord(caseID: caseID, enquiryID: enquiryID)
        let id = try await caseFiles.createAction(caseID: caseID, CaseFileService.ChildAction(title: title, purpose: purpose, deliverable: expectedResult,
                                                                                            parentTaskID: enquiryID), actor: actor, at: date)
        if let to = CaseFileRepository.blankToNil(allocateTo) {
            try await allocateAction(caseID: caseID, actionID: id, to: to, actor: actor, at: date)
        }
        return id
    }

    /// Allocate an action to the person who will do it (recorded with who allocated it).
    public func allocateAction(caseID: UUID, actionID: UUID, to person: String, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        _ = try await caseFiles.assignActionDeliberately(caseID: caseID, taskID: actionID, to: person,
                                                         reason: CaseContextText.text("procedure.ew.allocated", "Allocated on the enquiry"), actor: actor, at: date)
    }

    /// Link an existing evidence request to the action that pursues it.
    public func linkRequest(caseID: UUID, actionID: UUID, requestID: UUID, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        try await file.addWorkLink(caseID: caseID, work: .request, workID: requestID, target: .task, targetID: actionID, role: .serves,
                                   purpose: nil, actor: actor, at: date)
    }

    /// Return an action with its result. The requests linked to the action are named as examined, so a partial return stays
    /// linked to its request (and the register shows the items still missing). The enquiry is untouched: it stays open.
    @discardableResult
    public func returnAction(caseID: UUID, actionID: UUID, outcome: CaseResultOutcomeKind, summary: String, examined: [CaseExaminedInput] = [],
                             actor: String, at date: Date = Date()) async throws -> CaseActionResult {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let ledger = try await file.reportLedger(caseID: caseID)
        let requests = ledger.workLinks.filter { $0.isActive && $0.workKind == .request && $0.targetKind == .task && $0.targetID == actionID }.map(\.workID)
        var inputs = examined
        for r in requests where !inputs.contains(where: { $0.kind == "request" && $0.id.lowercased() == r.uuidString.lowercased() }) {
            inputs.append(CaseExaminedInput(kind: "request", id: r.uuidString))
        }
        return try await file.recordActionResult(caseID: caseID, taskID: actionID, kind: inputs.isEmpty ? .noResult : .record, outcome: outcome,
                                                 summary: summary, inputs: inputs, actor: actor, at: date)
    }

    /// Review a returned action: accept it (the action is finished) or send it back with the reason. The enquiry stays open.
    public func reviewReturn(caseID: UUID, actionID: UUID, revision: Int, accept: Bool, rationale: String, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .review)
        _ = try await file.reviewActionResult(caseID: caseID, taskID: actionID, revision: revision, accept: accept, rationale: rationale, actor: actor, at: date)
        if accept { try await file.completeAction(caseID: caseID, taskID: actionID, actor: actor, at: date) }
    }

    /// The enquiry's disposition — only by its responsible person, or someone recording that person's decision made elsewhere
    /// with its source. Every required action is finished or has a recorded exception. The enquiry's action is closed in the
    /// same write.
    @discardableResult
    public func recordDisposition(caseID: UUID, enquiryID: UUID, outcome: CaseEnquiryOutcome, rationale: String, materialReviewed: String,
                                  remainingUncertainty: String? = nil, decisionSource: String? = nil, exceptions: [UUID: String] = [:],
                                  remedialOwner: String? = nil, followUp: String? = nil, actor: String,
                                  at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .review)
        let why = try Self.clean(rationale, CaseContextText.text("procedure.ew.field.rationale", "The rationale"))
        let reviewed = try Self.clean(materialReviewed, CaseContextText.text("procedure.ew.field.reviewed", "The material reviewed"))
        let rec = try await enquiryRecord(caseID: caseID, enquiryID: enquiryID)
        if try await enquiryIsDisposed(caseID: caseID, enquiryID: enquiryID) { throw CaseProcedureError.alreadyDisposed }
        let ledger = try await file.reportLedger(caseID: caseID)
        let responsible = ledger.contract(enquiryID)?.responsible ?? rec.field("responsible") ?? actor
        let source = CaseFileRepository.blankToNil(decisionSource)
        if CaseConflictMatcher.normalise(responsible) != CaseConflictMatcher.normalise(actor), source == nil {
            throw CaseProcedureError.notResponsible(responsible)
        }
        for (_, w) in exceptions where CaseFileRepository.blankToNil(w) == nil { throw CaseProcedureError.blank(CaseContextText.text("procedure.field.reason", "The reason")) }
        let s = try await state(caseID: caseID)
        var fields = ["outcome": outcome.rawValue, "materialReviewed": reviewed]
        if let u = CaseFileRepository.blankToNil(remainingUncertainty) { fields["remainingUncertainty"] = u }
        // Form standards §B1 — an internal investigation's finding names who owns the remedy and the follow-up.
        if let o = CaseFileRepository.blankToNil(remedialOwner) { fields["remedialOwner"] = o }
        if let f = CaseFileRepository.blankToNil(followUp) { fields["followUp"] = f }
        let pack = s.resolution.pack?.packID == ewID ? s.resolution.pack : nil
        return try await writeRecord(caseID: caseID, state: s, pack: pack, kind: .enquiryDisposition, subjectID: enquiryID, fields: fields, reason: why,
                                     decidedBy: responsible, decisionSource: source, action: "enquiryDisposed", detail: "\(outcome.rawValue): \(why)",
                                     actor: actor, at: date) { db in
            for (child, w) in exceptions {
                guard try !db.query("SELECT 1 FROM case_action_contracts WHERE task_id = ? AND case_id = ? AND upper(parent_task_id) = ?;",
                                    [.uuid(child), .uuid(caseID), .text(enquiryID.uuidString)]).isEmpty else { throw CaseProcedureError.notFound("action") }
                try db.exec("INSERT OR IGNORE INTO case_action_closure_exceptions (id, case_id, parent_task_id, child_task_id, reason, recorded_by, recorded_at) VALUES (?,?,?,?,?,?,?);",
                            [.uuid(UUID()), .uuid(caseID), .uuid(enquiryID), .uuid(child), .text(w.trimmingCharacters(in: .whitespacesAndNewlines)), .text(actor), .date(date)])
            }
            let holding = try db.query("""
                SELECT t.title FROM case_action_contracts c JOIN professional_tasks t ON upper(t.id) = upper(c.task_id)
                WHERE c.case_id = ? AND upper(c.parent_task_id) = ? AND c.required_for_parent = 1
                  AND t.status NOT IN ('completed','cancelled','superseded','archived')
                  AND NOT EXISTS (SELECT 1 FROM case_action_closure_exceptions e WHERE e.case_id = c.case_id AND upper(e.parent_task_id) = ? AND upper(e.child_task_id) = upper(c.task_id));
                """, [.uuid(caseID), .text(enquiryID.uuidString), .text(enquiryID.uuidString)]).compactMap { $0.string(0) }
            if !holding.isEmpty { throw CaseProcedureError.stillOpen(holding) }
            let status = try db.query("SELECT status FROM professional_tasks WHERE upper(id) = ?;", [.text(enquiryID.uuidString)]).first?.string(0)
                .flatMap(ProfessionalTaskStatus.init(rawValue:))
            if let status, ProfessionalTaskStatus.activeWork.contains(status) {
                try ProfessionalTaskRepository.applyStatusInWrite(db, taskID: enquiryID, to: .completed, reviewer: actor, reason: "Enquiry disposition recorded", at: date)
            }
        }
    }

    /// Reopen an enquiry (a new statement, new material): the earlier disposition stays recorded; the enquiry's action is open again.
    @discardableResult
    public func reopenEnquiry(caseID: UUID, enquiryID: UUID, reason: String, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let why = try Self.clean(reason, CaseContextText.text("procedure.field.reason", "The reason"))
        _ = try await enquiryRecord(caseID: caseID, enquiryID: enquiryID)
        guard try await enquiryIsDisposed(caseID: caseID, enquiryID: enquiryID) else { throw CaseProcedureError.notDisposed }
        let s = try await state(caseID: caseID)
        let pack = s.resolution.pack?.packID == ewID ? s.resolution.pack : nil
        return try await writeRecord(caseID: caseID, state: s, pack: pack, kind: .enquiryReopened, subjectID: enquiryID, fields: [:], reason: why, decidedBy: actor,
                                     action: "enquiryReopened", detail: why, actor: actor, at: date) { db in
            let status = try db.query("SELECT status FROM professional_tasks WHERE upper(id) = ?;", [.text(enquiryID.uuidString)]).first?.string(0)
            if status == ProfessionalTaskStatus.completed.rawValue {
                try ProfessionalTaskRepository.applyStatusInWrite(db, taskID: enquiryID, to: .open, reviewer: actor, reason: why, at: date)
            }
        }
    }

    func enquiryIsDisposed(caseID: UUID, enquiryID: UUID) async throws -> Bool {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let last = try await activeRecords(caseID: caseID).last {
            $0.subjectID == enquiryID && ($0.kind == CaseProcedureRecordKind.enquiryDisposition.rawValue || $0.kind == CaseProcedureRecordKind.enquiryReopened.rawValue)
        }
        return last?.kind == CaseProcedureRecordKind.enquiryDisposition.rawValue
    }

    /// Form standards §B1 — from a printed reference back to its record: an enquiry ("ENQ-…") or an action ("ACT-…", with
    /// its enquiry). Nil when the case holds no record with that reference.
    public func resolveReference(caseID: UUID, reference: String) async throws -> (enquiryID: UUID, actionID: UUID?)? {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let wanted = reference.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        for e in try await register(caseID: caseID) {
            if e.reference == wanted { return (e.id, nil) }
            if let a = e.actions.first(where: { $0.reference == wanted }) { return (e.id, a.id) }
        }
        return nil
    }

    /// The enquiry register: each enquiry with its actions, their stage, the requests they pursue and what is still missing.
    public func register(caseID: UUID) async throws -> [CaseEnquiry] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let all = try await activeRecords(caseID: caseID)
        let enquiries = all.filter { $0.kind == CaseProcedureRecordKind.enquiry.rawValue }
        guard !enquiries.isEmpty else { return [] }
        let ledger = try await file.reportLedger(caseID: caseID)
        let tasks = Dictionary(try await caseFiles.caseTasks(caseID: caseID).map { ($0.task.id, $0.task) }, uniquingKeysWith: { a, _ in a })
        let results = try await file.actionResults(caseID: caseID)
        let reviews = try await file.actionResultReviews(caseID: caseID)
        let routing = try await file.routingHistory(caseID: caseID)
        let analysis = InvestigationAnalysisRepository(database: database)
        var out: [CaseEnquiry] = []
        for e in enquiries {
            guard let eid = e.subjectID else { continue }
            let lastState = all.last { $0.subjectID == eid && ($0.kind == "enquiryDisposition" || $0.kind == "enquiryReopened") }
            let disposed = lastState?.kind == "enquiryDisposition"
            var actions: [CaseEnquiryAction] = []
            for c in ledger.contracts.filter({ $0.parentTaskID == eid }).sorted(by: { ($0.createdAt, $0.taskID.uuidString) < ($1.createdAt, $1.taskID.uuidString) }) {
                guard let t = tasks[c.taskID] else { continue }
                let latest = results.filter { $0.taskID == c.taskID }.max { $0.revision < $1.revision }
                let stage: CaseEnquiryAction.Stage
                if t.status == .cancelled || t.status == .superseded { stage = .cancelled }
                else {
                    switch c.review {
                    case .accepted: stage = .reviewed
                    case .returned: stage = .returnedForRevision
                    case .submitted: stage = .returned
                    case .notSubmitted: stage = (t.owner ?? c.responsible) == nil ? .raised : .allocated
                    }
                }
                let reqs = ledger.workLinks.filter { $0.isActive && $0.workKind == .request && $0.targetKind == .task && $0.targetID == c.taskID }.map(\.workID)
                var missing: [String] = []
                for r in reqs {
                    let items = try await analysis.items(requestID: r)
                    let counted = Set(try await analysis.receipts(requestID: r).filter(\.counts).compactMap(\.itemID))
                    missing += items.filter { !counted.contains($0.id) }.map(\.label)
                }
                var a = CaseEnquiryAction(id: c.taskID, title: t.title, assignee: t.owner ?? c.responsible, stage: stage,
                                          isOpen: !ProfessionalTaskStatus.finished.contains(t.status), latestOutcome: latest?.outcome,
                                          latestRevision: latest?.revision, requestIDs: reqs, missingItems: missing)
                a.reference = CaseEnquiry.reference("ACT", c.taskID)
                a.raisedAt = c.createdAt; a.raisedBy = c.createdBy
                a.instructions = c.purpose; a.expectedResult = c.deliverable; a.reviewer = c.reviewer
                a.allocations = routing.filter { $0.taskID == c.taskID && $0.outcome == "assigned" }.compactMap { r in
                    r.assignee.map { CaseActionAllocation(person: $0, reason: r.reason, at: r.at) }
                }
                a.returns = results.filter { $0.taskID == c.taskID }.sorted { $0.revision < $1.revision }
                a.reviews = reviews.filter { $0.taskID == c.taskID }
                a.status = t.status
                actions.append(a)
            }
            var enquiry = CaseEnquiry(id: eid, recordID: e.id, question: e.field("question") ?? tasks[eid]?.title ?? "", whyItMatters: e.field("whyItMatters") ?? "",
                                      competingAccount: e.field("competingAccount"), responsible: ledger.contract(eid)?.responsible ?? e.field("responsible"),
                                      isOpen: !disposed, disposition: disposed ? lastState : nil, actions: actions)
            enquiry.reference = CaseEnquiry.reference("ENQ", eid)
            enquiry.openedAt = e.recordedAt
            out.append(enquiry)
        }
        return out
    }
}
