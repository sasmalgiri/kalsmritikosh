//
//  PersonaWorkStore.swift
//  Kalsmritikosh
//
//  CS5 (owner instructions 2026-12-10, Deep Engineering §5) — the nine persona slices end with saved work another person can
//  inspect. Each slice's work product is a versioned, case-bound record in the one studio record store (`studio_records`,
//  keyed by the record's id, so retrying an interrupted save returns to the same draft), read and written only through the
//  case's access policy, and issued only through the frozen output path (CaseOutputService.prepareIssuedDocument). Each
//  deliberate issue has its own identity (form standards §A1): only a retry of the same request with the same immutable
//  configuration returns the output already recorded, so a retry never makes a second report while a new issue to another
//  recipient or paper always does. Changing the interface language never changes what a record covers.
//

import Foundation
import os

/// A persona slice's work product.
public nonisolated protocol PersonaCaseWork: Codable, Sendable, Identifiable where ID == UUID {
    /// The studio_records key ("cs5.lawyer.privilegeReview" …).
    static var studio: String { get }
    static var personaID: String { get }
    /// The persona job this work product completes (CS5 §6).
    static var jobID: String { get }
    var id: UUID { get }
    var caseID: UUID { get }
    var title: String { get set }
    /// Decisions recorded on the work (each with a stable id: a retried save never adds a second one).
    var decisions: [PersonaDecision] { get set }
    /// Form standards §A6 — the fields that rest on a source: linked to a case document (version + locator) or supplied by
    /// hand (locator only). An issue cites every linked one (re-checked at prepare and at write) and records all of them.
    var sourceReferences: [CaseOutputSourceReference] { get }
    /// Form standards §B6 — identities that may never appear anywhere in an outgoing package of this work (body, title,
    /// file name, attachments, metadata). Empty by default.
    var protectedTerms: [String] { get }
    /// Form standards §C — the work's material fields with their provenance (recorded in every issue's manifest).
    var fieldRecords: [CaseFieldRecord] { get }
    /// Form standards §C — acknowledgments recorded on the work (a filing confirmed, a publication made).
    var externalEvents: [CaseDocumentEvent] { get }
    /// Follow-up 1 — whether the output `templateID` of this work follows a prescribed external form (true), the generic
    /// structure (false), or the work has no such choice (nil).
    func followsPrescribedForm(_ templateID: String) -> Bool?
    /// Follow-up 2 — the material fields of one output of this work (default: the work's own `fieldRecords`).
    func fieldRecords(for templateID: String) -> [CaseFieldRecord]
}

/// A decision on a work product: who decided, who recorded it, on what authority, and whether it sends the work back.
public nonisolated struct PersonaDecision: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable { case approved, returnedForRevision, refused, decided }
    public let id: UUID
    public let kind: Kind
    /// The person whose decision it is.
    public let decidedBy: String
    /// The person who entered it (may differ: a decision made elsewhere and recorded here).
    public let recordedBy: String
    /// What shows the decision-maker's authority (a minute, a delegation letter …), kept apart from both names.
    public let authorityEvidence: String?
    public let reason: String
    public let at: Date
    public init(id: UUID = UUID(), kind: Kind, decidedBy: String, recordedBy: String, authorityEvidence: String? = nil, reason: String, at: Date = Date()) {
        self.id = id; self.kind = kind; self.decidedBy = decidedBy; self.recordedBy = recordedBy
        self.authorityEvidence = authorityEvidence; self.reason = reason; self.at = at
    }
}

nonisolated public extension PersonaCaseWork {
    /// None by default: a work whose references are typed text only (see A_RESULT for the slices that declare theirs).
    var sourceReferences: [CaseOutputSourceReference] { [] }
    var protectedTerms: [String] { [] }
    var fieldRecords: [CaseFieldRecord] { [] }
    var externalEvents: [CaseDocumentEvent] { [] }
    func followsPrescribedForm(_ templateID: String) -> Bool? { nil }
    func fieldRecords(for templateID: String) -> [CaseFieldRecord] { fieldRecords }

    /// Form standards §C — the roles of an issue from the work's own decisions: the reviewer of the latest approval, and
    /// the person who recorded it when the decision was made by someone else. The signer comes from the issue's choice.
    func issueRoles(author: String, base: CaseIssueRoles?) -> CaseIssueRoles {
        var r = base ?? CaseIssueRoles()
        r.author = author
        if let d = decisions.last(where: { $0.kind == .approved }) {
            r.reviewer = d.decidedBy
            if d.recordedBy != d.decidedBy { r.decisionRecordedBy = d.recordedBy }
        }
        return r
    }

    /// Add a decision once (a retry with the same id changes nothing).
    mutating func record(_ d: PersonaDecision) {
        guard !decisions.contains(where: { $0.id == d.id }) else { return }
        decisions.append(d)
    }
    /// The latest decision says the work must be revised.
    var isReturnedForRevision: Bool { decisions.last?.kind == .returnedForRevision }
    var isApproved: Bool { decisions.last?.kind == .approved }
}

public nonisolated enum PersonaWorkError: LocalizedError, Equatable, Sendable {
    case notFound
    case otherCase
    case invalid(String)
    case reasonRequired
    public var errorDescription: String? {
        switch self {
        case .notFound: return CaseContextText.text("slice.error.notFound", "This saved work no longer exists in the case.")
        case .otherCase: return CaseContextText.text("slice.error.otherCase", "This work belongs to another case; it was not saved here.")
        case .invalid(let why): return why
        case .reasonRequired: return CaseContextText.text("slice.error.reason", "Give the reason first.")
        }
    }
}

public actor PersonaWorkStore {
    private let database: Database
    private let repo: StudioRecordRepository
    private let outputs: CaseOutputService?

    public init(database: Database, outputs: CaseOutputService? = nil) {
        self.database = database
        self.repo = StudioRecordRepository(database: database)
        self.outputs = outputs
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; e.dateEncodingStrategy = .iso8601; return e
    }()
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    /// Save the work (one row per work id, bound to its case). Returns the saved revision.
    @discardableResult
    public func save<M: PersonaCaseWork>(_ m: M, actor: String, reason: String? = nil, at date: Date = Date()) async throws -> Int {
        try await CaseAccessPolicy.requireChange(database, caseID: m.caseID, actor: actor, .work)
        let payload = try Self.encoder.encode(m)
        do {
            return try await repo.save(studio: M.studio, id: m.id, title: m.title, payload: payload, persona: M.personaID, jobID: M.jobID,
                                       caseID: m.caseID, actor: actor, at: date, reason: reason)
        } catch StudioRecordError.boundToAnotherCase(_) {
            throw PersonaWorkError.otherCase
        }
    }

    /// Record a decision on the saved work (review rights), saving it in the same write.
    @discardableResult
    public func decide<M: PersonaCaseWork>(_ m: M, _ decision: PersonaDecision, actor: String) async throws -> M {
        try await CaseAccessPolicy.requireChange(database, caseID: m.caseID, actor: actor, .review)
        guard !decision.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PersonaWorkError.reasonRequired }
        var copy = m
        copy.record(decision)
        let payload = try Self.encoder.encode(copy)
        _ = try await repo.save(studio: M.studio, id: copy.id, title: copy.title, payload: payload, persona: M.personaID, jobID: M.jobID,
                                caseID: copy.caseID, actor: actor, reason: "\(decision.kind.rawValue): \(decision.reason)")
        return copy
    }

    /// The saved work (nil: none).
    public func load<M: PersonaCaseWork>(_ type: M.Type, id: UUID, caseID: UUID) async throws -> M? {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        guard let row = try await repo.records(studio: M.studio, caseID: caseID).first(where: { $0.id == id }) else { return nil }
        return try Self.decoder.decode(M.self, from: row.payload)
    }

    /// Every saved work of this kind in the case.
    public func list<M: PersonaCaseWork>(_ type: M.Type, caseID: UUID) async throws -> [M] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await repo.records(studio: M.studio, caseID: caseID).compactMap { row in
            do { return try Self.decoder.decode(M.self, from: row.payload) } catch {
                KalsmritikoshLog.app.error("Persona work not decoded: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
    }

    /// The saved revision number of a work (0: never saved).
    public func revision<M: PersonaCaseWork>(of m: M) async throws -> Int {
        try await CaseAccessPolicy.requireRead(database, caseID: m.caseID)
        return try await repo.records(studio: M.studio, caseID: m.caseID).first { $0.id == m.id }?.revision ?? 0
    }

    /// CS5b — the most recently saved work of each slice in the case, as its job's completion line reads it (job id →
    /// snapshot): the work's id, revision, what holds it open and its latest decision.
    public func snapshots(caseID: UUID) async throws -> [String: PersonaWorkSnapshot] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        var out: [String: PersonaWorkSnapshot] = [:]
        func take<M: PersonaCaseWork & PersonaWorkStanding>(_ t: M.Type) async throws {
            guard let row = try await repo.records(studio: M.studio, caseID: caseID).max(by: { $0.updatedAt < $1.updatedAt }) else { return }
            do {
                let m = try Self.decoder.decode(M.self, from: row.payload)
                out[M.jobID] = PersonaWorkSnapshot(workID: m.id, caseID: m.caseID, jobID: M.jobID, title: m.title, revision: row.revision,
                                                   openItems: m.openItems, openItemsAreExceptions: m.openItemsAreExceptions,
                                                   latestDecision: m.decisions.last)
            } catch {
                KalsmritikoshLog.app.error("Persona work not decoded for its job: \(error.localizedDescription, privacy: .public)")
            }
        }
        try await take(PrivilegeReview.self)
        try await take(WorkplaceProcessRecord.self)
        try await take(ForensicScheduleRecord.self)
        try await take(SIUReferralRecord.self)
        try await take(FactCheckStory.self)
        try await take(ArchivalResearch.self)
        try await take(GenealogyProofFile.self)
        try await take(PersonalDisputeRecord.self)
        return out
    }

    /// Issue the saved work as a document through the frozen output path. Form standards §A1 — every deliberate issue has
    /// its own identity (`requestID`, made when the person asks for the issue): a retry of the SAME request with the SAME
    /// immutable configuration (content, template, audience and recipient, language, paper, context revision, format,
    /// sources, redactions — CaseOutputService.issueConfiguration) returns the output already recorded, after eligibility is
    /// rechecked; a new request, or any change in that configuration, is a new issue with its own file, manifest and record.
    /// Another file of an issue already made is `saveVerifiedCopy`.
    public func issue<M: PersonaCaseWork>(_ m: M, format: CaseIssuedFormat, issuance: CaseIssuanceContext, to url: URL, actor: String,
                                          requestID: UUID, citations: [StudioEvidenceRef] = [],
                                          render: @escaping @Sendable () throws -> String) async throws -> PersonaIssued {
        try await CaseAccessPolicy.requireChange(database, caseID: m.caseID, actor: actor, .export)
        guard let outputs else { throw PersonaWorkError.invalid("No output service.") }
        var issuance = CaseIssuanceDefaults.stamped(issuance, followsPrescribed: m.followsPrescribedForm(issuance.templateID))
        issuance.roles = m.issueRoles(author: actor, base: issuance.roles)
        let digest = StudioRecordRepository.sha256(try Self.encoder.encode(m))
        let references = m.sourceReferences
        let citations = CaseOutputService.citations(citations, adding: references)
        let config = try await outputs.issueConfiguration(issuance: issuance, format: format, contentDigest: digest, citations: citations)
        var selection = "\(M.studio) \(m.id.uuidString) sha256 \(digest) \(issuance.templateID)@\(issuance.templateVersion) \(issuance.language) \(format.rawValue)"
        selection += " request \(requestID.uuidString) config \(config)"
        if let existing = try await outputs.writtenOutput(caseID: m.caseID, selection: selection) {
            try await outputs.recheckIssueEligibility(caseID: m.caseID, kind: .studioReport, actor: actor, citations: citations)
            return PersonaIssued(outputID: existing.id, fileSHA256: existing.fileSHA256, reused: true)
        }
        let pkg = try await outputs.prepareIssuedDocument(caseID: m.caseID, kind: .studioReport, format: format, issuance: issuance, actor: actor,
                                                          citations: citations, selection: selection, references: references,
                                                          fields: m.fieldRecords(for: issuance.templateID), render: render)
        let receipt = await outputs.writeRechecked(pkg, to: url)
        guard receipt.status == .written else { throw PersonaWorkError.invalid(receipt.summary) }
        return PersonaIssued(outputID: receipt.id, fileSHA256: receipt.fileSHA256, reused: false)
    }

    /// Form standards §B9 — check each selected enclosure of a letter against the case now: present and releasable is
    /// verified, anything else is missing (it stays flagged and out of the letter's index).
    public func verifyEnclosures(_ r: PersonalDisputeRecord, actor: String) async throws -> PersonalDisputeRecord {
        try await CaseAccessPolicy.requireRead(database, caseID: r.caseID)
        guard let outputs else { throw PersonaWorkError.invalid("No output service.") }
        let wanted = Set(r.letter?.enclosures.compactMap { e in r.documents.first { $0.id == e.documentID }?.sourceVersionID } ?? [])
        let present = try await outputs.releasableVersions(caseID: r.caseID, wanted)
        var copy = r
        copy.reconcileEnclosures(present: present, checkedBy: actor)
        return copy
    }

    /// Form standards §C — the audience preview of the ACTUAL outgoing package: prepared exactly as the issue would prepare
    /// it (eligibility, protection, content checks), drawn, and read back — file name, properties, headers and footers,
    /// hidden text, attachments, protected identities. Nothing is written or recorded.
    public func preview<M: PersonaCaseWork>(_ m: M, format: CaseIssuedFormat, issuance: CaseIssuanceContext, fileName: String, actor: String,
                                            render: @escaping @Sendable () throws -> String) async throws -> CaseOutgoingPreview {
        try await CaseAccessPolicy.requireChange(database, caseID: m.caseID, actor: actor, .export)
        guard let outputs else { throw PersonaWorkError.invalid("No output service.") }
        var issuance = CaseIssuanceDefaults.stamped(issuance, followsPrescribed: m.followsPrescribedForm(issuance.templateID))
        issuance.roles = m.issueRoles(author: actor, base: issuance.roles)
        let references = m.sourceReferences
        let citations = CaseOutputService.citations([], adding: references)
        let pkg = try await outputs.prepareIssuedDocument(caseID: m.caseID, kind: .studioReport, format: format, issuance: issuance, actor: actor,
                                                          citations: citations, selection: "preview \(M.studio) \(m.id.uuidString)", references: references,
                                                          fields: m.fieldRecords(for: issuance.templateID), render: render)
        return CaseOutgoingInspector.inspect(pkg.data, format: format, fileName: fileName, text: pkg.text, protectedTerms: m.protectedTerms,
                                             issuance: issuance)
    }

    /// Form standards §C — the release was rejected at the preview: recorded as a refusal with the reason; the saved draft
    /// stays exactly as it was (its revision is returned so the screen can reopen it).
    public func rejectRelease<M: PersonaCaseWork>(_ m: M, reason: String, actor: String) async throws -> Int {
        guard !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PersonaWorkError.reasonRequired }
        try await CaseAccessPolicy.requireChange(database, caseID: m.caseID, actor: actor, .export)
        guard let outputs else { throw PersonaWorkError.invalid("No output service.") }
        try await outputs.recordReleaseRejected(caseID: m.caseID, kind: .studioReport, actor: actor, reason: reason)
        return try await revision(of: m)
    }

    /// Form standards §C — the work's events, each kept apart: drafts saved, reviews, decisions recorded for someone else,
    /// files generated (to whom, amending what) and external acknowledgments.
    public func documentEvents<M: PersonaCaseWork>(_ m: M) async throws -> [CaseDocumentEvent] {
        try await CaseAccessPolicy.requireRead(database, caseID: m.caseID)
        var out: [CaseDocumentEvent] = []
        // Follow-up 6 — every saved revision is a draft event with the person who saved it (from the record's append-only
        // revision history); a revision written by a decision is the review below, not a second draft.
        if let row = try await repo.records(studio: M.studio, caseID: m.caseID).first(where: { $0.id == m.id }) {
            let decided = Set(m.decisions.map { "\($0.kind.rawValue): \($0.reason)" })
            let revisions = try await repo.revisions(recordID: m.id)
            for r in revisions where !decided.contains(r.reason) {
                let detail = "revision \(r.revision)" + (r.reason.isEmpty ? "" : " — \(r.reason)")
                out.append(CaseDocumentEvent(kind: .drafted, by: r.savedBy, detail: detail, at: r.savedAt))
            }
            // An edit saved since the last revision was cut (edits close together share a revision) is its editor's draft too.
            if let last = revisions.last, row.updatedAt > last.savedAt, row.payloadSHA256 != last.payloadSHA256 {
                out.append(CaseDocumentEvent(kind: .drafted, by: row.updatedBy, detail: "revision \(row.revision) — edited", at: row.updatedAt))
            }
        }
        for d in m.decisions {
            out.append(CaseDocumentEvent(kind: .reviewed, by: d.decidedBy, detail: d.kind.rawValue + ": " + d.reason, at: d.at))
            if d.recordedBy != d.decidedBy {
                out.append(CaseDocumentEvent(kind: .externalDecisionRecorded, by: d.recordedBy, detail: d.decidedBy, at: d.at))
            }
        }
        let rows = try await database.query("""
            SELECT released_by, released_at, manifest_json FROM case_document_outputs WHERE case_id = ? AND status = 'written' ORDER BY released_at;
            """, [.uuid(m.caseID)])
        for r in rows {
            guard let man = r.string(2).flatMap(CaseOutputManifest.decode), man.selection.contains(m.id.uuidString), man.copyOf == nil,
                  let i = man.issuance else { continue }
            var detail = "\(i.templateID) → \(i.recipient.kind.rawValue)" + (i.recipient.name.map { " (\($0))" } ?? "")
            if let a = i.amends { detail += " · amends \(a.uuidString)" }
            out.append(CaseDocumentEvent(kind: .generated, by: r.string(0) ?? "", detail: detail, at: r.date(1)))
        }
        return out + m.externalEvents
    }

    /// Form standards §A1 — "Save a verified copy again": another file of an issue already made, from the issued file's own
    /// bytes (checked against the receipt, eligibility rechecked now), recorded as a copy of that issue — not a new issue.
    public func saveVerifiedCopy(outputID: UUID, original: Data, to url: URL, actor: String) async throws -> PersonaIssued {
        guard let outputs else { throw PersonaWorkError.invalid("No output service.") }
        let receipt = try await outputs.saveVerifiedCopy(outputID: outputID, original: original, to: url, actor: actor)
        guard receipt.status == .written else { throw PersonaWorkError.invalid(receipt.summary) }
        return PersonaIssued(outputID: receipt.id, fileSHA256: receipt.fileSHA256, reused: false)
    }
}

public nonisolated struct PersonaIssued: Sendable, Equatable {
    public let outputID: UUID
    public let fileSHA256: String?
    /// True when the same saved content had already been issued in this language and template.
    public let reused: Bool
}
