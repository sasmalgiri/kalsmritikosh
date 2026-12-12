//
//  CaseApprovals.swift
//  Kalsmritikosh
//
//  Owner audit 2026-12-08 (A6, "who approved it") — the case records who approved a payment (a money record of the case)
//  or a key decision, as the source names them, with the date as written and where it is said: a document of the case and
//  the exact words, checked in that document when recorded (the passage they were found in gives the page, when the
//  reading recorded one). An investigator's own entry with no source is kept and labelled so. Withdraw-only (v228).
//  The money tool, the map (on the payment) and the case report state it from here.
//
//  No AI, no network.
//

import Foundation
import os

public nonisolated enum CaseApprovalSubject: String, Sendable, CaseIterable, Codable {
    case payment, decision
    public var label: String { self == .payment ? "Payment" : "Decision" }
}

/// One recorded approval.
public nonisolated struct CaseApproval: Identifiable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let subjectKind: CaseApprovalSubject
    /// The money record approved (a payment); nil for a decision.
    public let moneyRecordID: UUID?
    /// What was approved, in words ("Second payment to Dalmia Traders", "Change of the delivery date").
    public let subject: String
    public let approver: String
    /// The approver's role as the source describes it ("director"), optional.
    public let approverRole: String?
    /// The date as the source writes it, optional.
    public let approvedText: String?
    public let sourceVersionID: UUID?
    public let sourceName: String?
    public let blockID: UUID?
    public let quote: String?
    public let recordedBy: String
    public let recordedAt: Date
    public let withdrawnAt: Date?
    public let withdrawnBy: String?
    public let withdrawReason: String?
    public var isActive: Bool { withdrawnAt == nil }

    /// "Approved by Arjun Mehta (director), 12 March 2026"
    public var approvedBy: String {
        var s = "Approved by \(approver)"
        if let r = approverRole { s += " (\(r))" }
        if let d = approvedText { s += ", \(d)" }
        return s
    }

    /// Where it is said, in words; `place` is the passage's page or other place ("p. 4"), when recorded.
    public func sourceLine(place: String? = nil) -> String {
        guard sourceVersionID != nil || sourceName != nil else { return CaseApprovals.noSource }
        var s = sourceName ?? CaseCitationText.unnamedDocument
        if let place, place != CaseCitationText.pageNotRecorded { s += ", \(place)" }
        if let quote { s += " — “\(quote)”" }
        return s
    }
}

/// What a new approval says.
public nonisolated struct CaseApprovalInput: Sendable {
    public var subjectKind: CaseApprovalSubject
    public var moneyRecordID: UUID?
    public var subject: String
    public var approver: String
    public var approverRole: String?
    public var approvedText: String?
    public var sourceVersionID: UUID?
    public var sourceName: String?
    public var quote: String?
    public init(subjectKind: CaseApprovalSubject, moneyRecordID: UUID? = nil, subject: String, approver: String) {
        self.subjectKind = subjectKind; self.moneyRecordID = moneyRecordID; self.subject = subject; self.approver = approver
    }
}

public nonisolated enum CaseApprovalError: Error, Equatable, LocalizedError {
    case paymentNeedsRecord
    case quoteNeedsDocument
    case quoteNotFound
    case notFound
    case alreadyWithdrawn
    public var errorDescription: String? {
        switch self {
        case .paymentNeedsRecord: return "Choose the payment that was approved."
        case .quoteNeedsDocument: return "Choose the document the words come from."
        case .quoteNotFound: return "Those words were not found in the chosen document. Copy them exactly as the document writes them."
        case .notFound: return "That approval was not found in this case."
        case .alreadyWithdrawn: return "That approval was already withdrawn."
        }
    }
}

public nonisolated enum CaseApprovals {
    /// Said when an approval names no source.
    public static let noSource = "No source recorded (investigator's entry)"

    /// Lower-cased, whitespace runs collapsed to one space (how the words are matched in the document).
    static func normalized(_ s: String) -> String {
        s.lowercased().split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }

    /// The report section ("" when nothing is approved): each approval, what it approves, who, when and where it is said.
    public static func reportSection(_ l: CaseMoneyLedger, places: [UUID: String] = [:]) -> String {
        let active = l.approvals.filter(\.isActive)
        guard !active.isEmpty else { return "" }
        let columns = [CaseReportText.text("report.approvals.what", "What was approved"), CaseReportText.text("report.approvals.by", "Approved by"),
                       CaseReportText.text("report.approvals.where", "Where it is said")]
        var out = "\n## " + CaseReportText.text("report.approvals.heading", "Who approved") + "\n\n| " + columns.joined(separator: " | ") + " |\n|---|---|---|\n"
        for a in active {
            let kind = a.subjectKind == .payment ? CaseReportText.text("report.approvals.payment", "Payment") : CaseReportText.text("report.approvals.decision", "Decision")
            var what = "\(kind): \(a.subject)"
            if let r = a.moneyRecordID.flatMap(l.record) { what += " (\(CaseApprovals.moneyLine(r)))" }
            let who = a.approvedBy.replacingOccurrences(of: "Approved by ", with: "")
            out += "| \(cell(what)) | \(cell(who)) | \(cell(a.sourceLine(place: a.blockID.flatMap { places[$0] }))) |\n"
        }
        out += "\n_" + CaseReportText.text("report.approvals.note", "As the documents state it, recorded by the investigator; an approval is not a finding that the payment or decision was proper.") + "_\n"
        return out
    }

    /// The lines the map shows on a payment that has approvals.
    public static func mapLines(_ approvals: [CaseApproval], record: UUID) -> [String] {
        approvals.filter { $0.isActive && $0.moneyRecordID == record }.map { "\($0.approvedBy) — \($0.sourceLine())" }
    }

    static func moneyLine(_ r: CaseMoneyRecord) -> String {
        var s = r.display
        if let d = r.date ?? r.dateText { s += ", \(d)" }
        if let ref = r.reference { s += ", \(ref)" }
        return s
    }

    static func cell(_ s: String) -> String { s.replacingOccurrences(of: "|", with: "/").replacingOccurrences(of: "\n", with: " ") }
}

// MARK: - Repository

extension CaseFileRepository {

    /// Record who approved a payment or a decision. A quote must come with a document of the case and is found in it
    /// (whitespace and case aside); the passage holding it is kept, so its page can be cited.
    @discardableResult
    public func recordApproval(caseID: UUID, _ input: CaseApprovalInput, actor: String, at date: Date = Date()) async throws -> UUID {
        let who = try Self.clean(actor, "Actor")
        let subject = try Self.clean(input.subject, "What was approved")
        let approver = try Self.clean(input.approver, "Who approved it")
        if input.subjectKind == .payment && input.moneyRecordID == nil { throw CaseApprovalError.paymentNeedsRecord }
        let quote = Self.blankToNil(input.quote)
        if quote != nil && input.sourceVersionID == nil { throw CaseApprovalError.quoteNeedsDocument }
        let id = UUID()
        try await write("cf_appr", caseID: caseID, actor: who, action: "approvalRecorded", detail: "\(input.subjectKind.rawValue): \(approver)", at: date) { db in
            if let m = input.moneyRecordID {
                try Self.moneyRowInCase(db, table: "case_money_records", m, caseID: caseID, what: "payment")
            }
            var block: UUID?
            if let v = input.sourceVersionID {
                guard try Self.versionInCase(db, v, caseID: caseID) else { throw CaseWorkError.sourceNotInCase }
                if let quote {
                    let needle = CaseApprovals.normalized(quote)
                    let rows = try db.query("SELECT id, raw_text FROM evidence_blocks WHERE source_version_id = ? ORDER BY ordinal;", [.uuid(v)])
                    block = rows.first { CaseApprovals.normalized($0.string(1) ?? "").contains(needle) }?.uuid(0)
                    if block == nil {
                        // The words may run across passages: the document's text as a whole.
                        let whole = CaseApprovals.normalized(rows.compactMap { $0.string(1) }.joined(separator: " "))
                        guard whole.contains(needle) else { throw CaseApprovalError.quoteNotFound }
                    }
                }
            }
            try db.exec("""
                INSERT INTO case_approvals (id, case_id, subject_kind, money_record_id, subject, approver, approver_role, approved_text,
                    source_version_id, source_name, block_id, quote, recorded_by, recorded_at)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(caseID), .text(input.subjectKind.rawValue), input.moneyRecordID.map { .uuid($0) } ?? .null, .text(subject),
                      .text(approver), .optionalText(Self.blankToNil(input.approverRole)), .optionalText(Self.blankToNil(input.approvedText)),
                      input.sourceVersionID.map { .uuid($0) } ?? .null, .optionalText(Self.blankToNil(input.sourceName)),
                      block.map { .uuid($0) } ?? .null, .optionalText(quote), .text(who), .date(date)])
        }
        return id
    }

    /// Withdraw an approval (kept, with who and why).
    public func withdrawApproval(caseID: UUID, id: UUID, reason: String, actor: String, at date: Date = Date()) async throws {
        let who = try Self.clean(actor, "Actor"), why = try Self.clean(reason, "The reason")
        try await write("cf_apwd", caseID: caseID, actor: who, action: "approvalWithdrawn", detail: why, at: date) { db in
            guard let r = try db.query("SELECT withdrawn_at FROM case_approvals WHERE id = ? AND case_id = ?;", [.uuid(id), .uuid(caseID)]).first else {
                throw CaseApprovalError.notFound
            }
            guard r.isNull(0) else { throw CaseApprovalError.alreadyWithdrawn }
            try db.exec("UPDATE case_approvals SET withdrawn_at = ?, withdrawn_by = ?, withdraw_reason = ? WHERE id = ?;",
                        [.date(date), .text(who), .text(why), .uuid(id)])
        }
    }

    /// Every approval of the case, oldest first (withdrawn ones included, marked).
    public func approvals(caseID: UUID) async throws -> [CaseApproval] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await database.query("""
            SELECT id, subject_kind, money_record_id, subject, approver, approver_role, approved_text, source_version_id, source_name, block_id, quote,
                   recorded_by, recorded_at, withdrawn_at, withdrawn_by, withdraw_reason
            FROM case_approvals WHERE case_id = ? ORDER BY recorded_at, rowid;
            """, [.uuid(caseID)]).compactMap { r in
            guard let id = r.uuid(0), let k = r.string(1).flatMap(CaseApprovalSubject.init(rawValue:)), let s = r.string(3), let a = r.string(4),
                  let by = r.string(11), let at = r.date(12) else { return nil }
            return CaseApproval(id: id, subjectKind: k, moneyRecordID: r.uuid(2), subject: s, approver: a, approverRole: r.string(5), approvedText: r.string(6),
                                sourceVersionID: r.uuid(7), sourceName: r.string(8), blockID: r.uuid(9), quote: r.string(10), recordedBy: by, recordedAt: at,
                                withdrawnAt: r.date(13), withdrawnBy: r.string(14), withdrawReason: r.string(15))
        }
    }

    /// The pages (or other places) of the passages the approvals quote, in words ("p. 4"), for the report.
    public func approvalPlaces(_ approvals: [CaseApproval]) async throws -> [UUID: String] {
        let blocks = Set(approvals.compactMap(\.blockID))
        guard !blocks.isEmpty else { return [:] }
        let places = try await CaseCitationText.read(database, versions: [], objects: [], blocks: blocks)
        return Dictionary(uniqueKeysWithValues: blocks.map { ($0, CaseCitationText.place(places.locators[$0])) })
    }

    /// MONEY-13 — the document (its record in the library) a money entry's source version belongs to, so "Open source" can
    /// open it at the quoted words. nil when the version is not in this case or no record holds it.
    public func moneySourceObjectID(caseID: UUID, sourceVersionID: UUID) async throws -> UUID? {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await database.withSavepoint("cf_msrc_\(UUID().uuidString.prefix(8))") { db -> UUID? in
            guard try Self.versionInCase(db, sourceVersionID, caseID: caseID) else { return nil }
            return try db.query("""
                SELECT ko.id FROM knowledge_objects ko JOIN source_versions sv ON sv.logical_source_id = ko.file_id WHERE sv.id = ? LIMIT 1;
                """, [.uuid(sourceVersionID)]).first?.uuid(0)
        }
    }
}
