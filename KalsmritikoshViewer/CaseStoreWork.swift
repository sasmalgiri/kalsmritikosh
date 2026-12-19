//
//  CaseStoreWork.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S4–S5 and Appendix A for the investigator pilot — the case's work on the phone:
//    • people and identity decisions (a possible match is only ever a suggestion; a person decides "same" or "different");
//    • a chronology with exact amounts (FAMoney, shared with the Mac) and the passages behind each entry;
//    • requests with their items, owner, recipient and deadline (inv.contradiction-gap "request the original");
//    • contradictions: two accounts linked to their exact passages, a line of enquiry with an owner and due date, its
//      disposition; revisited when a source changes, both versions kept (inv.contradiction-gap);
//    • findings with supporting and contrary passages, limits, revisions and a reviewer's decision (inv.findings);
//    • roles granted on the phone (owner / investigator / reviewer / viewer; the shared role rule decides);
//    • work-product states per job (Ready to prepare / Draft / Needs reconciliation / Reviewed: the Mac's completion rule);
//    • closing and reopening with a reason, unresolved items, recipient and conditions (inv.closure);
//    • custody handed over between people, the current holder always known (inv.evidence-custody).
//  Everything is appended; earlier revisions and decisions stay readable.
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

// MARK: - Types

nonisolated enum CaseCitationStance: String, Sendable, Codable, Equatable, CaseIterable { case supports, contradicts, context, accountA, accountB }

/// Cite one passage (found by search or opened from a source) with a stance.
nonisolated struct CaseCitationInput: Sendable, Equatable { let passageID: UUID; let stance: CaseCitationStance }

nonisolated struct CaseCitation: Sendable, Equatable, Identifiable {
    let id: UUID
    let evidenceID: UUID
    let version: Int
    let part: Int
    let partSHA: String
    let passageID: UUID?
    let locator: CaseLocatorKind
    let start: Double
    let end: Double
    let quote: String
    let stance: CaseCitationStance
    /// W1 (schema v6): the exact text version the quote came from and its digest — a correction of that text (the scan
    /// unchanged) makes the citation stale. Nil for citations made before v6 (their place is still checked).
    var textVersionID: UUID? = nil
    var textDigest: String? = nil
}

nonisolated enum CaseFindingStatus: String, Sendable, Equatable { case draft, needsReview, approved, returned }

nonisolated struct CaseFindingDecision: Sendable, Equatable { let revision: Int; let decision: String; let solo: Bool; let note: String; let actor: String; let at: Date }

nonisolated struct CaseFindingRecord: Sendable, Equatable, Identifiable {
    let id: UUID
    let revision: Int
    let question: String
    let text: String
    let limits: String
    let author: String
    let status: CaseFindingStatus
    let citations: [CaseCitation]
    let decisions: [CaseFindingDecision]
    var balance: CaseEvidenceBalance {
        CaseEvidenceBalance.of(linked: citations.count, contrary: citations.filter { $0.stance == .contradicts }.count)
    }
}

nonisolated enum CaseEnquiryStatus: String, Sendable, Equatable { case open, done, cancelled }

nonisolated struct CaseEnquiryRecord: Sendable, Equatable, Identifiable {
    let id: UUID
    let conflictID: UUID?
    let action: String
    let owner: String
    let dueAt: Date?
    let status: CaseEnquiryStatus
    let disposition: String?
}

nonisolated enum CaseConflictStatus: String, Sendable, Equatable { case awaitingEnquiry, enquiryOpen, revisit, resolved }

nonisolated struct CaseConflictRecord: Sendable, Equatable, Identifiable {
    let id: UUID
    let point: String
    let status: CaseConflictStatus
    let accounts: [CaseCitation]
    let enquiries: [CaseEnquiryRecord]
    let history: [String]
}

nonisolated struct CaseRequestItem: Sendable, Equatable, Identifiable { let id: UUID; let label: String; let receivedEvidence: UUID? }

nonisolated enum CaseRequestStatus: String, Sendable, Equatable { case outstanding, fulfilled, withdrawn }

nonisolated struct CaseRequestRecord: Sendable, Equatable, Identifiable {
    let id: UUID
    let description: String
    let recipient: String
    let owner: String
    let dueAt: Date?
    let enquiryID: UUID?
    let items: [CaseRequestItem]
    let status: CaseRequestStatus
    let letter: String
    var outstandingItems: [CaseRequestItem] { items.filter { $0.receivedEvidence == nil } }
}

nonisolated struct CasePersonRecord: Sendable, Equatable, Identifiable { let id: UUID; let name: String; let description: String }

nonisolated struct CaseIdentityDecision: Sendable, Equatable { let a: UUID; let b: UUID; let same: Bool; let basis: String; let actor: String }

nonisolated struct CaseChronologyEntry: Sendable, Equatable, Identifiable {
    let id: UUID
    let day: String
    let what: String
    let kind: FAKind
    let amount: Decimal?
    let currency: String
    let reference: String
    let citations: [CaseCitation]
    /// The line's account, its own source-native transaction ID and — for a credit — the original transaction the person
    /// read its source as naming (schema v5; "" when not recorded). The original is a lead until the settlement rule finds
    /// an authorised, versioned, current citation of this line that names it (CaseSettlementCheck.observations).
    var account: String = ""
    var transactionID: String = ""
    var originalTransactionID: String = ""
    /// A citation of this line was left out because its source is restricted for the person reading.
    var citationsWithheld: Bool = false
}

/// What a person types about a money line's identity (schema v5): its account, its own transaction ID and, for a credit,
/// the original transaction its source names.
nonisolated struct CaseChronologyMoneyIdentity: Sendable, Equatable {
    var account = ""
    var transactionID = ""
    var originalTransactionID = ""
    static let empty = CaseChronologyMoneyIdentity()

    var trimmed: CaseChronologyMoneyIdentity {
        func t(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
        return CaseChronologyMoneyIdentity(account: t(account), transactionID: t(transactionID), originalTransactionID: t(originalTransactionID))
    }
}

nonisolated enum CaseWorkProductState: String, Sendable, Codable, Equatable, CaseIterable { case readyToPrepare, draft, needsReconciliation, reviewed }

nonisolated struct CaseWorkProductRecord: Sendable, Equatable { let jobID: String; let state: CaseWorkProductState; let note: String; let actor: String; let at: Date }

nonisolated struct CaseStageRecord: Sendable, Equatable {
    let closed: Bool
    let reason: String
    let unresolved: [String]
    let recipient: String
    let reopenConditions: String
    let actor: String
    let at: Date
}

nonisolated struct CaseMember: Sendable, Equatable, Hashable { let name: String; let role: CaseAccessRole }

nonisolated struct CaseHolderRecord: Sendable, Equatable { let holder: String; let from: String; let purpose: String; let actor: String; let at: Date; let timeZone: String }

// MARK: - Citations

extension CaseStore {

    /// Turn passage ids into citations of exact places (version, part, its SHA-256, page/time/row, the quote), each pinned
    /// to the text version it quotes and that text's digest. Only CURRENT case text can be cited: a passage of a part no
    /// longer in the newest version, of text a correction replaced, or of a partly read reading is refused.
    func insertCitations(_ db: CaseSQL, _ caseID: UUID, owner kind: String, _ ownerID: UUID, revision: Int, _ inputs: [CaseCitationInput], _ date: Date) throws {
        for c in inputs {
            guard let p = try db.query("""
                SELECT p.evidence_id, p.part_sha, p.locator, p.start, p.end, p.text, p.case_id, p.text_version_id, t.version, t.part
                FROM passages p JOIN text_versions t ON t.id = p.text_version_id WHERE p.id = ?;
                """, [.text(c.passageID.uuidString)]).first, p.s(6) == caseID.uuidString,
                  let ev = p.s(0).flatMap(UUID.init(uuidString:)), let tv = p.s(7).flatMap(UUID.init(uuidString:)) else {
                throw CaseUnavailable(reason: .recordMissing, intended: c.passageID.uuidString)    // never a passage of another case
            }
            let newest = try newestParts(db, ev)
            // The part the passage was read from, by its own occurrence (never another part with the same bytes).
            guard let part = try newestPart(db, ev, version: p.i(8) ?? 0, part: p.i(9) ?? 0) else {
                throw CaseUnavailable(reason: .recordMissing, intended: "passage no longer in the newest version")
            }
            let locator = CaseLocatorKind(rawValue: p.s(2) ?? "") ?? .page
            guard try partText(db, caseID, ev, part).admits(tv, locator: locator, start: p.d(3) ?? 0) else {
                throw CaseUnavailable(reason: .recordMissing, intended: "passage is not current text")
            }
            try db.exec("""
                INSERT INTO citations (id, case_id, owner_kind, owner_id, owner_revision, evidence_id, version, part, part_sha, passage_id, locator, start, end,
                    quote, stance, at, text_version_id, text_digest)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.text(UUID().uuidString), .text(caseID.uuidString), .text(kind), .text(ownerID.uuidString), .int(Int64(revision)), .text(ev.uuidString),
                      .int(Int64(newest.version)), .int(Int64(part.part)), .text(part.sha), .text(c.passageID.uuidString), .text(p.s(2) ?? "page"),
                      .real(p.d(3) ?? 0), .real(p.d(4) ?? 0), .text(p.s(5) ?? ""), .text(c.stance.rawValue), .real(date.timeIntervalSince1970),
                      .text(tv.uuidString), .text(try textDigest(db, tv))])
        }
    }

    func citations(_ db: CaseSQL, owner kind: String, _ ownerID: UUID, revision: Int? = nil) throws -> [CaseCitation] {
        var sql = """
            SELECT id, evidence_id, version, part, part_sha, passage_id, locator, start, end, quote, stance, text_version_id, text_digest
            FROM citations WHERE owner_kind = ? AND owner_id = ?
            """
        var binds: [CaseSQL.Value] = [.text(kind), .text(ownerID.uuidString)]
        if let revision { sql += " AND owner_revision = ?"; binds.append(.int(Int64(revision))) }
        return try db.query(sql + " ORDER BY at, rowid;", binds).compactMap { r -> CaseCitation? in
            guard let id = r.s(0).flatMap(UUID.init(uuidString:)), let ev = r.s(1).flatMap(UUID.init(uuidString:)) else { return nil }
            return CaseCitation(id: id, evidenceID: ev, version: r.i(2) ?? 1, part: r.i(3) ?? 1, partSHA: r.s(4) ?? "",
                                passageID: r.s(5).flatMap(UUID.init(uuidString:)), locator: CaseLocatorKind(rawValue: r.s(6) ?? "") ?? .page,
                                start: r.d(7) ?? 0, end: r.d(8) ?? 0, quote: r.s(9) ?? "", stance: CaseCitationStance(rawValue: r.s(10) ?? "") ?? .context,
                                textVersionID: r.s(11).flatMap(UUID.init(uuidString:)), textDigest: r.s(12))
        }
    }

    func openFlagCount(_ db: CaseSQL, owner kind: String, _ ownerID: UUID) throws -> Int {
        try db.query("""
            SELECT COUNT(*) FROM review_flags f WHERE f.owner_kind = ? AND f.owner_id = ?
            AND NOT EXISTS (SELECT 1 FROM review_flag_closures k WHERE k.flag_id = f.id);
            """, [.text(kind), .text(ownerID.uuidString)]).first?.i(0) ?? 0
    }

    /// Close the owner's open flags because the person revised it (the revision answers them).
    func closeFlags(_ db: CaseSQL, owner kind: String, _ ownerID: UUID, note: String, _ actor: CaseActor, _ role: CaseAccessRole, _ date: Date) throws {
        let open = try db.query("""
            SELECT id FROM review_flags f WHERE f.owner_kind = ? AND f.owner_id = ? AND NOT EXISTS (SELECT 1 FROM review_flag_closures k WHERE k.flag_id = f.id);
            """, [.text(kind), .text(ownerID.uuidString)]).compactMap { $0.s(0) }
        for id in open {
            try db.exec("INSERT INTO review_flag_closures (flag_id, outcome, note, actor, role, at) VALUES (?,?,?,?,?,?);",
                        [.text(id), .text("changed"), .text(note), .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970)])
        }
    }
}

// MARK: - People and identity (a human decides)

extension CaseStore {

    func addPerson(_ name: String, description: String, to caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<UUID> {
        outcome(name) {
            let role = try require(.work, actor, caseID)
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "name") }
            let db = try ledger(), id = UUID()
            try transaction(db) {
                try db.exec("INSERT INTO people (id, case_id, name, description, actor, at) VALUES (?,?,?,?,?,?);",
                            [.text(id.uuidString), .text(caseID.uuidString), .text(trimmed), .text(description), .text(actor.name), .real(date.timeIntervalSince1970)])
                try log(db, caseID, "personAdded", actor, role, id.uuidString, date)
            }
            return id
        }
    }

    func people(in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CasePersonRecord]> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            return try ledger().query("SELECT id, name, description FROM people WHERE case_id = ? ORDER BY at, id;", [.text(caseID.uuidString)]).compactMap { (r: [CaseSQL.Value]) -> CasePersonRecord? in
                guard let id = r.s(0).flatMap(UUID.init(uuidString:)) else { return nil }
                return CasePersonRecord(id: id, name: r.s(1) ?? "", description: r.s(2) ?? "")
            }
        }
    }

    /// A person decides whether two people in the case are the same person (or not), with the basis. Needs review rights.
    func decideIdentity(_ a: UUID, _ b: UUID, same: Bool, basis: String, in caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        outcome(caseID.uuidString) {
            let role = try require(.review, actor, caseID)
            guard !basis.trimmingCharacters(in: .whitespaces).isEmpty, a != b else { throw CaseUnavailable(reason: .incomplete, intended: "basis") }
            let db = try ledger()
            let known = try db.query("SELECT COUNT(*) FROM people WHERE case_id = ? AND id IN (?, ?);", [.text(caseID.uuidString), .text(a.uuidString), .text(b.uuidString)])
            guard known.first?.i(0) == 2 else { throw CaseUnavailable(reason: .recordMissing, intended: "person") }
            try transaction(db) {
                try db.exec("INSERT INTO identity_decisions (id, case_id, person_a, person_b, decision, basis, actor, role, at) VALUES (?,?,?,?,?,?,?,?,?);",
                            [.text(UUID().uuidString), .text(caseID.uuidString), .text(a.uuidString), .text(b.uuidString), .text(same ? "same" : "different"),
                             .text(basis), .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970)])
                try log(db, caseID, "identityDecided", actor, role, "\(a.uuidString) \(same ? "=" : "≠") \(b.uuidString)", date)
            }
        }
    }

    func identityDecisions(in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseIdentityDecision]> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            return try ledger().query("SELECT person_a, person_b, decision, basis, actor FROM identity_decisions WHERE case_id = ? ORDER BY at, rowid;",
                                      [.text(caseID.uuidString)]).compactMap { (r: [CaseSQL.Value]) -> CaseIdentityDecision? in
                guard let a = r.s(0).flatMap(UUID.init(uuidString:)), let b = r.s(1).flatMap(UUID.init(uuidString:)) else { return nil }
                return CaseIdentityDecision(a: a, b: b, same: r.s(2) == "same", basis: r.s(3) ?? "", actor: r.s(4) ?? "")
            }
        }
    }
}

// MARK: - Chronology (exact amounts)

extension CaseStore {

    /// A dated entry. An amount must be ONE exact amount in a stated currency (FAMoney, the Mac's rule) or none.
    func addChronology(_ day: String, _ what: String, kind: FAKind = .unclassified, amount: String? = nil, currency: String? = nil, reference: String = "",
                       money: CaseChronologyMoneyIdentity = .empty, citing: [CaseCitationInput] = [], to caseID: UUID, as actor: CaseActor,
                       at date: Date = Date()) -> CaseOutcome<UUID> {
        outcome(what) {
            let role = try require(.work, actor, caseID)
            guard Self.isDay(day), !what.trimmingCharacters(in: .whitespaces).isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "day") }
            let identity = money.trimmed
            // Only a credit returns money from an original; a debit, an invoice or an unclassified line names none.
            if !identity.originalTransactionID.isEmpty && CaseMoneyDirection.of(kind) != .credit {
                throw CaseUnavailable(reason: .incomplete, intended: "original")
            }
            if !identity.originalTransactionID.isEmpty && identity.originalTransactionID == identity.transactionID {
                throw CaseUnavailable(reason: .incomplete, intended: "original")
            }
            var stored: (String, String)?
            if let amount, !amount.isEmpty {
                let cur = currency ?? FAMoney.currency(of: amount)
                guard !cur.isEmpty, let value = FAMoney.value(of: amount, currency: cur) else { throw CaseUnavailable(reason: .incomplete, intended: "amount") }
                stored = (NSDecimalNumber(decimal: value).stringValue, cur)
            }
            let db = try ledger(), id = UUID()
            try transaction(db) {
                try db.exec("""
                    INSERT INTO chronology (id, case_id, day, what, kind, amount, currency, reference, actor, at, account, transaction_id,
                        original_transaction_id) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?);
                    """, [.text(id.uuidString), .text(caseID.uuidString), .text(day), .text(what), .text(kind.rawValue),
                          stored.map { .text($0.0) } ?? .null, stored.map { .text($0.1) } ?? .null, .text(reference), .text(actor.name),
                          .real(date.timeIntervalSince1970), Self.optionalText(identity.account), Self.optionalText(identity.transactionID),
                          Self.optionalText(identity.originalTransactionID)])
                try insertCitations(db, caseID, owner: "chronology", id, revision: 1, citing, date)
                try log(db, caseID, "chronologyAdded", actor, role, id.uuidString, date)
            }
            return id
        }
    }

    nonisolated static func optionalText(_ s: String) -> CaseSQL.Value { s.isEmpty ? .null : .text(s) }

    static func isDay(_ s: String) -> Bool {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"
        guard s.count == 10, let d = f.date(from: s) else { return false }
        return f.string(from: d) == s
    }

    func chronology(in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseChronologyEntry]> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            let db = try ledger()
            let hidden = try hiddenEvidence(db, caseID, from: actor)
            let rows = try db.query("""
                SELECT id, day, what, kind, amount, currency, reference, account, transaction_id, original_transaction_id
                FROM chronology WHERE case_id = ? ORDER BY day, at, rowid;
                """, [.text(caseID.uuidString)])
            return try rows.compactMap { r -> CaseChronologyEntry? in
                guard let id = r.s(0).flatMap(UUID.init(uuidString:)) else { return nil }
                let amount = r.s(4).flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) }
                let entry = CaseChronologyEntry(id: id, day: r.s(1) ?? "", what: r.s(2) ?? "", kind: FAKind(rawValue: r.s(3) ?? "") ?? .unclassified,
                                                amount: amount, currency: r.s(5) ?? "", reference: r.s(6) ?? "",
                                                citations: try citations(db, owner: "chronology", id), account: r.s(7) ?? "",
                                                transactionID: r.s(8) ?? "", originalTransactionID: r.s(9) ?? "")
                return entry.hiding(hidden)
            }
        }
    }
}

// MARK: - Requests

extension CaseStore {

    /// A request for material (the missing page, the original, a statement) with its items, owner, recipient and due date.
    /// The letter is prepared from the items; nothing is sent by the app — the person sends it.
    func createRequest(_ description: String, items: [String], recipient: String, owner: String, dueAt: Date?, enquiryID: UUID? = nil,
                       in caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseRequestRecord> {
        let made: CaseOutcome<UUID> = outcome(description) {
            let role = try require(.work, actor, caseID)
            let labels = items.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            guard !description.trimmingCharacters(in: .whitespaces).isEmpty, !labels.isEmpty, !recipient.trimmingCharacters(in: .whitespaces).isEmpty else {
                throw CaseUnavailable(reason: .incomplete, intended: "request")
            }
            let letter = Self.requestLetter(recipient: recipient, description: description, items: labels, due: dueAt, from: owner.isEmpty ? actor.name : owner)
            let db = try ledger(), id = UUID()
            try transaction(db) {
                try db.exec("INSERT INTO requests (id, case_id, description, recipient, owner, due_at, enquiry_id, letter, actor, at) VALUES (?,?,?,?,?,?,?,?,?,?);",
                            [.text(id.uuidString), .text(caseID.uuidString), .text(description), .text(recipient), .text(owner.isEmpty ? actor.name : owner),
                             dueAt.map { .real($0.timeIntervalSince1970) } ?? .null, enquiryID.map { .text($0.uuidString) } ?? .null, .text(letter),
                             .text(actor.name), .real(date.timeIntervalSince1970)])
                for (i, l) in labels.enumerated() {
                    try db.exec("INSERT INTO request_items (id, request_id, ordinal, label) VALUES (?,?,?,?);",
                                [.text(UUID().uuidString), .text(id.uuidString), .int(Int64(i + 1)), .text(l)])
                }
                try log(db, caseID, "requestPrepared", actor, role, id.uuidString, date)
            }
            return id
        }
        guard case .available(let id) = made else { return .unavailable(made.unavailable ?? CaseUnavailable(reason: .storeUnreadable, intended: nil)) }
        return outcome(id.uuidString) {
            guard let r = try requestRecords(try ledger(), caseID).first(where: { $0.id == id }) else { throw CaseUnavailable(reason: .recordMissing, intended: nil) }
            return r
        }
    }

    static func requestLetter(recipient: String, description: String, items: [String], due: Date?, from: String) -> String {
        let list = items.map { "• " + $0 }.joined(separator: "\n")
        var out = ViewerText.format("request.letter.opening", "Dear %1$@,", recipient) + "\n\n"
        out += ViewerText.format("request.letter.body", "For “%1$@”, please send:", description) + "\n" + list + "\n\n"
        if let due {
            let d = due.formatted(date: .long, time: .omitted)
            out += ViewerText.format("request.letter.due", "We would be grateful to receive this by %1$@.", d) + "\n\n"
        }
        return out + ViewerText.format("request.letter.closing", "Thank you,\n%1$@", from)
    }

    /// An item arrived as evidence already in the case (the item is linked to it; custody records the link).
    func recordRequestItemReceived(_ requestID: UUID, item: UUID, evidence: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        requestEvent(requestID, "itemReceived", item: item, evidence: evidence, note: "", actor, date)
    }

    func closeRequest(_ requestID: UUID, fulfilled: Bool, note: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        requestEvent(requestID, fulfilled ? "fulfilled" : "withdrawn", item: nil, evidence: nil, note: note, actor, date)
    }

    private func requestEvent(_ requestID: UUID, _ action: String, item: UUID?, evidence: UUID?, note: String, _ actor: CaseActor, _ date: Date) -> CaseOutcome<Void> {
        outcome(requestID.uuidString) {
            let db = try ledger()
            guard let caseID = try db.query("SELECT case_id FROM requests WHERE id = ?;", [.text(requestID.uuidString)]).first?.s(0).flatMap(UUID.init(uuidString:)) else {
                throw CaseUnavailable(reason: .recordMissing, intended: requestID.uuidString)
            }
            let role = try require(.work, actor, caseID)
            if let item {
                guard try !db.query("SELECT 1 FROM request_items WHERE id = ? AND request_id = ?;", [.text(item.uuidString), .text(requestID.uuidString)]).isEmpty else {
                    throw CaseUnavailable(reason: .recordMissing, intended: item.uuidString)
                }
            }
            if let evidence { guard try caseOf(evidence: evidence) == caseID else { throw CaseUnavailable(reason: .notPermitted, intended: evidence.uuidString) } }
            try transaction(db) {
                let seq = try nextSeq(db, "request_events", "request_id", requestID.uuidString)
                try db.exec("""
                    INSERT INTO request_events (id, request_id, seq, action, item_id, evidence_id, note, actor, role, at) VALUES (?,?,?,?,?,?,?,?,?,?);
                    """, [.text(UUID().uuidString), .text(requestID.uuidString), .int(Int64(seq)), .text(action), item.map { .text($0.uuidString) } ?? .null,
                          evidence.map { .text($0.uuidString) } ?? .null, .text(note), .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970)])
                if let evidence {
                    try custody(db, evidence, caseID, action: "requestAnswered", actor: actor.name, role: role.rawValue,
                                detail: "received for request \(requestID.uuidString.prefix(8).lowercased())", at: date, tz: Self.zone())
                }
                try log(db, caseID, "request." + action, actor, role, requestID.uuidString, date)
            }
        }
    }

    func requestRecords(_ db: CaseSQL, _ caseID: UUID) throws -> [CaseRequestRecord] {
        let rows = try db.query("SELECT id, description, recipient, owner, due_at, enquiry_id, letter FROM requests WHERE case_id = ? ORDER BY at, rowid;",
                                [.text(caseID.uuidString)])
        return try rows.compactMap { r -> CaseRequestRecord? in
            guard let id = r.s(0).flatMap(UUID.init(uuidString:)) else { return nil }
            let events = try db.query("SELECT action, item_id, evidence_id FROM request_events WHERE request_id = ? ORDER BY seq;", [.text(id.uuidString)])
            var received: [String: UUID] = [:]
            var status = CaseRequestStatus.outstanding
            for e in events {
                switch e.s(0) {
                case "itemReceived": if let i = e.s(1), let ev = e.s(2).flatMap(UUID.init(uuidString:)) { received[i] = ev }
                case "fulfilled": status = .fulfilled
                case "withdrawn": status = .withdrawn
                default: break
                }
            }
            let items = try db.query("SELECT id, label FROM request_items WHERE request_id = ? ORDER BY ordinal;", [.text(id.uuidString)]).compactMap { i -> CaseRequestItem? in
                guard let iid = i.s(0), let u = UUID(uuidString: iid) else { return nil }
                return CaseRequestItem(id: u, label: i.s(1) ?? "", receivedEvidence: received[iid])
            }
            return CaseRequestRecord(id: id, description: r.s(1) ?? "", recipient: r.s(2) ?? "", owner: r.s(3) ?? "", dueAt: r.date(4),
                                     enquiryID: r.s(5).flatMap(UUID.init(uuidString:)), items: items, status: status, letter: r.s(6) ?? "")
        }
    }

    func requests(in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseRequestRecord]> {
        outcome(caseID.uuidString) { _ = try require(.read, actor, caseID); return try requestRecords(try ledger(), caseID) }
    }
}

// MARK: - Contradictions and lines of enquiry (inv.contradiction-gap)

extension CaseStore {

    /// Two incompatible accounts, each an exact passage, and the unresolved point in the person's words.
    func openConflict(_ point: String, accountA: UUID, accountB: UUID, in caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<UUID> {
        outcome(point) {
            let role = try require(.work, actor, caseID)
            guard !point.trimmingCharacters(in: .whitespaces).isEmpty, accountA != accountB else { throw CaseUnavailable(reason: .incomplete, intended: "point") }
            let db = try ledger(), id = UUID()
            try transaction(db) {
                try db.exec("INSERT INTO conflicts (id, case_id, point, actor, at) VALUES (?,?,?,?,?);",
                            [.text(id.uuidString), .text(caseID.uuidString), .text(point), .text(actor.name), .real(date.timeIntervalSince1970)])
                try insertCitations(db, caseID, owner: "conflict", id, revision: 1,
                                    [CaseCitationInput(passageID: accountA, stance: .accountA), CaseCitationInput(passageID: accountB, stance: .accountB)], date)
                try conflictEvent(db, id, "opened", point, actor, role, date)
                try log(db, caseID, "conflictOpened", actor, role, id.uuidString, date)
            }
            return id
        }
    }

    private func conflictEvent(_ db: CaseSQL, _ id: UUID, _ action: String, _ detail: String, _ actor: CaseActor, _ role: CaseAccessRole, _ date: Date) throws {
        let seq = try nextSeq(db, "conflict_events", "conflict_id", id.uuidString)
        try db.exec("INSERT INTO conflict_events (id, conflict_id, seq, action, detail, actor, role, at) VALUES (?,?,?,?,?,?,?,?);",
                    [.text(UUID().uuidString), .text(id.uuidString), .int(Int64(seq)), .text(action), .text(detail), .text(actor.name),
                     .text(role.rawValue), .real(date.timeIntervalSince1970)])
    }

    private func conflictCase(_ db: CaseSQL, _ id: UUID) throws -> UUID {
        guard let c = try db.query("SELECT case_id FROM conflicts WHERE id = ?;", [.text(id.uuidString)]).first?.s(0).flatMap(UUID.init(uuidString:)) else {
            throw CaseUnavailable(reason: .recordMissing, intended: id.uuidString)
        }
        return c
    }

    /// A line of enquiry (interview the witness, request the original …) with an owner and a due date; tied to a
    /// contradiction when given. The owner must be a member of the case.
    func assignEnquiry(_ action: String, owner: String, dueAt: Date?, conflict: UUID?, in caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<UUID> {
        outcome(action) {
            let role = try require(.work, actor, caseID)
            let db = try ledger()
            if let conflict { guard try conflictCase(db, conflict) == caseID else { throw CaseUnavailable(reason: .notPermitted, intended: conflict.uuidString) } }
            guard !action.trimmingCharacters(in: .whitespaces).isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "action") }
            guard try self.role(of: CaseActor(name: owner), in: caseID) != nil else { throw CaseUnavailable(reason: .notPermitted, intended: owner) }
            let id = UUID()
            try transaction(db) {
                try db.exec("INSERT INTO enquiries (id, case_id, conflict_id, action, owner, due_at, actor, at) VALUES (?,?,?,?,?,?,?,?);",
                            [.text(id.uuidString), .text(caseID.uuidString), conflict.map { .text($0.uuidString) } ?? .null, .text(action), .text(owner),
                             dueAt.map { .real($0.timeIntervalSince1970) } ?? .null, .text(actor.name), .real(date.timeIntervalSince1970)])
                if let conflict { try conflictEvent(db, conflict, "enquiryAssigned", "\(id.uuidString): \(action) — \(owner)", actor, role, date) }
                try log(db, caseID, "enquiryAssigned", actor, role, id.uuidString, date)
            }
            return id
        }
    }

    /// The enquiry's disposition (what was found or why it stopped) — required.
    func completeEnquiry(_ id: UUID, done: Bool, disposition: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        outcome(id.uuidString) {
            let db = try ledger()
            guard let caseID = try db.query("SELECT case_id FROM enquiries WHERE id = ?;", [.text(id.uuidString)]).first?.s(0).flatMap(UUID.init(uuidString:)) else {
                throw CaseUnavailable(reason: .recordMissing, intended: id.uuidString)
            }
            let role = try require(.work, actor, caseID)
            guard !disposition.trimmingCharacters(in: .whitespaces).isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "disposition") }
            try transaction(db) {
                let seq = try nextSeq(db, "enquiry_events", "enquiry_id", id.uuidString)
                try db.exec("INSERT INTO enquiry_events (id, enquiry_id, seq, status, disposition, actor, role, at) VALUES (?,?,?,?,?,?,?,?);",
                            [.text(UUID().uuidString), .text(id.uuidString), .int(Int64(seq)), .text(done ? "done" : "cancelled"), .text(disposition),
                             .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970)])
                try log(db, caseID, "enquiryDisposed", actor, role, id.uuidString, date)
            }
        }
    }

    /// Resolve (with the reasoning) or reopen a contradiction. Both accounts always stay.
    func decideConflict(_ id: UUID, resolved: Bool, reasoning: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        outcome(id.uuidString) {
            let db = try ledger()
            let caseID = try conflictCase(db, id)
            let role = try require(.work, actor, caseID)
            guard !reasoning.trimmingCharacters(in: .whitespaces).isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "reasoning") }
            if resolved, try openFlagCount(db, owner: "conflict", id) > 0 { throw CaseUnavailable(reason: .incomplete, intended: "review the changed source first") }
            try transaction(db) {
                try conflictEvent(db, id, resolved ? "resolved" : "reopened", reasoning, actor, role, date)
                try log(db, caseID, resolved ? "conflictResolved" : "conflictReopened", actor, role, id.uuidString, date)
            }
        }
    }

    func enquiryRecords(_ db: CaseSQL, _ caseID: UUID) throws -> [CaseEnquiryRecord] {
        try db.query("SELECT id, conflict_id, action, owner, due_at FROM enquiries WHERE case_id = ? ORDER BY at, rowid;", [.text(caseID.uuidString)]).compactMap { (r: [CaseSQL.Value]) -> CaseEnquiryRecord? in
            guard let id = r.s(0).flatMap(UUID.init(uuidString:)) else { return nil }
            let last = try db.query("SELECT status, disposition FROM enquiry_events WHERE enquiry_id = ? ORDER BY seq DESC LIMIT 1;", [.text(id.uuidString)]).first
            return CaseEnquiryRecord(id: id, conflictID: r.s(1).flatMap(UUID.init(uuidString:)), action: r.s(2) ?? "", owner: r.s(3) ?? "", dueAt: r.date(4),
                               status: CaseEnquiryStatus(rawValue: last?.s(0) ?? "open") ?? .open, disposition: last?.s(1))
        }
    }

    func conflicts(in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseConflictRecord]> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            let db = try ledger()
            let hidden = try hiddenEvidence(db, caseID, from: actor)
            let enquiries = try enquiryRecords(db, caseID)
            return try db.query("SELECT id, point FROM conflicts WHERE case_id = ? ORDER BY at, rowid;", [.text(caseID.uuidString)]).compactMap { (r: [CaseSQL.Value]) -> CaseConflictRecord? in
                guard let id = r.s(0).flatMap(UUID.init(uuidString:)) else { return nil }
                let events = try db.query("SELECT action, detail FROM conflict_events WHERE conflict_id = ? ORDER BY seq;", [.text(id.uuidString)])
                let mine = enquiries.filter { $0.conflictID == id }
                let status: CaseConflictStatus
                if try openFlagCount(db, owner: "conflict", id) > 0 { status = .revisit }
                else if events.last?.s(0) == "resolved" { status = .resolved }
                else if mine.contains(where: { $0.status == .open }) { status = .enquiryOpen }
                else { status = .awaitingEnquiry }
                return CaseConflictRecord(id: id, point: r.s(1) ?? "", status: status, accounts: try citations(db, owner: "conflict", id),
                                          enquiries: mine, history: events.map { ($0.s(0) ?? "") + ": " + ($0.s(1) ?? "") }).hiding(hidden)
            }
        }
    }

    func enquiries(in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseEnquiryRecord]> {
        outcome(caseID.uuidString) { _ = try require(.read, actor, caseID); return try enquiryRecords(try ledger(), caseID) }
    }
}

// MARK: - Findings (inv.findings)

extension CaseStore {

    /// A finding answering a question, linked to exact passages (supporting and contrary), with its limits.
    func draftFinding(question: String, text: String, limits: String, citing: [CaseCitationInput], in caseID: UUID, as actor: CaseActor,
                      at date: Date = Date()) -> CaseOutcome<UUID> {
        outcome(question) {
            let role = try require(.work, actor, caseID)
            guard !text.trimmingCharacters(in: .whitespaces).isEmpty, !question.trimmingCharacters(in: .whitespaces).isEmpty else {
                throw CaseUnavailable(reason: .incomplete, intended: "finding")
            }
            let db = try ledger(), id = UUID()
            try transaction(db) {
                try db.exec("INSERT INTO findings (id, case_id, actor, at) VALUES (?,?,?,?);",
                            [.text(id.uuidString), .text(caseID.uuidString), .text(actor.name), .real(date.timeIntervalSince1970)])
                try insertFindingRevision(db, caseID, id, 1, question, text, limits, citing, actor, role, date)
                try log(db, caseID, "findingDrafted", actor, role, id.uuidString, date)
            }
            return id
        }
    }

    private func insertFindingRevision(_ db: CaseSQL, _ caseID: UUID, _ id: UUID, _ revision: Int, _ question: String, _ text: String, _ limits: String,
                                       _ citing: [CaseCitationInput], _ actor: CaseActor, _ role: CaseAccessRole, _ date: Date) throws {
        try db.exec("INSERT INTO finding_revisions (finding_id, revision, question, text, limits, actor, role, at) VALUES (?,?,?,?,?,?,?,?);",
                    [.text(id.uuidString), .int(Int64(revision)), .text(question), .text(text), .text(limits), .text(actor.name), .text(role.rawValue),
                     .real(date.timeIntervalSince1970)])
        try insertCitations(db, caseID, owner: "finding", id, revision: revision, citing, date)
    }

    private func findingCase(_ db: CaseSQL, _ id: UUID) throws -> UUID {
        guard let c = try db.query("SELECT case_id FROM findings WHERE id = ?;", [.text(id.uuidString)]).first?.s(0).flatMap(UUID.init(uuidString:)) else {
            throw CaseUnavailable(reason: .recordMissing, intended: id.uuidString)
        }
        return c
    }

    /// A new revision (the earlier ones and their decisions stay). It answers the finding's open review flags.
    func reviseFinding(_ id: UUID, question: String, text: String, limits: String, citing: [CaseCitationInput], as actor: CaseActor,
                       at date: Date = Date()) -> CaseOutcome<Int> {
        outcome(id.uuidString) {
            let db = try ledger()
            let caseID = try findingCase(db, id)
            let role = try require(.work, actor, caseID)
            let next = (try db.query("SELECT MAX(revision) FROM finding_revisions WHERE finding_id = ?;", [.text(id.uuidString)]).first?.i(0) ?? 0) + 1
            try transaction(db) {
                try insertFindingRevision(db, caseID, id, next, question, text, limits, citing, actor, role, date)
                try closeFlags(db, owner: "finding", id, note: "revised as revision \(next)", actor, role, date)
                try log(db, caseID, "findingRevised", actor, role, "\(id.uuidString) r\(next)", date)
            }
            return next
        }
    }

    /// A reviewer approves or returns the newest revision. Needs review rights; a finding with an open review flag or
    /// without a linked passage cannot be approved. The author may approve their own finding only when nobody else in
    /// the case may review (recorded as a solo review).
    func decideFinding(_ id: UUID, approve: Bool, note: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        outcome(id.uuidString) {
            let db = try ledger()
            let caseID = try findingCase(db, id)
            let role = try require(.review, actor, caseID)
            guard let head = try db.query("SELECT revision, actor FROM finding_revisions WHERE finding_id = ? ORDER BY revision DESC LIMIT 1;", [.text(id.uuidString)]).first else {
                throw CaseUnavailable(reason: .recordMissing, intended: id.uuidString)
            }
            let revision = head.i(0) ?? 1
            var solo = false
            if approve {
                guard try openFlagCount(db, owner: "finding", id) == 0 else { throw CaseUnavailable(reason: .incomplete, intended: "review the changed source first") }
                guard try !citations(db, owner: "finding", id, revision: revision).isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "passages") }
                if head.s(1) == actor.name {
                    let others = try members(db, caseID).filter { $0.name != actor.name && $0.role.operations.contains(.review) }
                    guard others.isEmpty else { throw CaseUnavailable(reason: .notPermitted, intended: "another reviewer") }
                    solo = true
                }
            } else if note.trimmingCharacters(in: .whitespaces).isEmpty {
                throw CaseUnavailable(reason: .incomplete, intended: "note")
            }
            try transaction(db) {
                try db.exec("INSERT INTO finding_decisions (id, finding_id, revision, decision, solo, note, actor, role, at) VALUES (?,?,?,?,?,?,?,?,?);",
                            [.text(UUID().uuidString), .text(id.uuidString), .int(Int64(revision)), .text(approve ? "approved" : "returned"), .int(solo ? 1 : 0),
                             .text(note), .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970)])
                try log(db, caseID, approve ? "findingApproved" : "findingReturned", actor, role, "\(id.uuidString) r\(revision)", date)
            }
        }
    }

    func findingRecords(_ db: CaseSQL, _ caseID: UUID) throws -> [CaseFindingRecord] {
        let ids = try db.query("SELECT id FROM findings WHERE case_id = ? ORDER BY at, rowid;", [.text(caseID.uuidString)]).compactMap { $0.s(0).flatMap(UUID.init(uuidString:)) }
        return try ids.compactMap { try findingRecord(db, $0, revision: nil) }
    }

    /// One finding at its newest revision (or at `revision`: an earlier one, as it was, with that revision's decisions).
    func findingRecord(_ db: CaseSQL, _ id: UUID, revision: Int?) throws -> CaseFindingRecord? {
        var sql = "SELECT revision, question, text, limits, actor FROM finding_revisions WHERE finding_id = ?"
        var binds: [CaseSQL.Value] = [.text(id.uuidString)]
        if let revision { sql += " AND revision = ?"; binds.append(.int(Int64(revision))) }
        guard let r = try db.query(sql + " ORDER BY revision DESC LIMIT 1;", binds).first else { return nil }
        let rev = r.i(0) ?? 1
        let decisions = try db.query("SELECT revision, decision, solo, note, actor, at FROM finding_decisions WHERE finding_id = ? ORDER BY at, rowid;",
                                     [.text(id.uuidString)]).map {
            CaseFindingDecision(revision: $0.i(0) ?? 0, decision: $0.s(1) ?? "", solo: ($0.i(2) ?? 0) != 0, note: $0.s(3) ?? "", actor: $0.s(4) ?? "", at: $0.date(5) ?? Date())
        }
        let mine = decisions.filter { $0.revision == rev }
        let status: CaseFindingStatus
        if revision == nil, try openFlagCount(db, owner: "finding", id) > 0 { status = .needsReview }
        else if mine.last?.decision == "approved" { status = .approved }
        else if mine.last?.decision == "returned" { status = .returned }
        else { status = .draft }
        return CaseFindingRecord(id: id, revision: rev, question: r.s(1) ?? "", text: r.s(2) ?? "", limits: r.s(3) ?? "", author: r.s(4) ?? "",
                                 status: status, citations: try citations(db, owner: "finding", id, revision: rev), decisions: decisions)
    }

    func findings(in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseFindingRecord]> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            let db = try ledger()
            let hidden = try hiddenEvidence(db, caseID, from: actor)
            return try findingRecords(db, caseID).map { $0.hiding(hidden) }
        }
    }

    func finding(_ id: UUID, revision: Int? = nil, as actor: CaseActor) -> CaseOutcome<CaseFindingRecord> {
        outcome(id.uuidString) {
            let db = try ledger()
            let caseID = try findingCase(db, id)
            _ = try require(.read, actor, caseID)
            guard let f = try findingRecord(db, id, revision: revision) else { throw CaseUnavailable(reason: .recordMissing, intended: id.uuidString) }
            return f.hiding(try hiddenEvidence(db, caseID, from: actor))
        }
    }
}

// MARK: - Roles, work products, closure, custody handover

extension CaseStore {

    func members(_ db: CaseSQL, _ caseID: UUID) throws -> [CaseMember] {
        try db.query("SELECT actor, role FROM case_members WHERE case_id = ? ORDER BY actor, role;", [.text(caseID.uuidString)]).compactMap { (r: [CaseSQL.Value]) -> CaseMember? in
            guard let name = r.s(0), let role = r.s(1).flatMap(CaseAccessRole.init(rawValue:)) else { return nil }
            return CaseMember(name: name, role: role)
        }
    }

    func members(of caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseMember]> {
        outcome(caseID.uuidString) { _ = try require(.read, actor, caseID); return try members(try ledger(), caseID) }
    }

    /// Give a person a role in this case (owner / investigator / reviewer / viewer / contributor). Administer rights only.
    func grantRole(_ role: CaseAccessRole, to person: String, in caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        outcome(person) {
            let mine = try require(.administer, actor, caseID)
            let name = person.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "name") }
            let db = try ledger()
            try transaction(db) {
                try db.exec("INSERT OR IGNORE INTO case_members (case_id, actor, role, granted_at, granted_by) VALUES (?,?,?,?,?);",
                            [.text(caseID.uuidString), .text(name), .text(role.rawValue), .real(date.timeIntervalSince1970), .text(actor.name)])
                try log(db, caseID, "roleGranted", actor, mine, "\(name): \(role.rawValue)", date)
            }
        }
    }

    /// Take a role away (the last owner stays). Copies already issued are not recalled — the screen says so.
    func revokeRole(_ role: CaseAccessRole, from person: String, in caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        outcome(person) {
            let mine = try require(.administer, actor, caseID)
            let db = try ledger()
            if role == .owner, try members(db, caseID).filter({ $0.role == .owner }).count <= 1 {
                throw CaseUnavailable(reason: .notPermitted, intended: "last owner")
            }
            try transaction(db) {
                try db.exec("DELETE FROM case_members WHERE case_id = ? AND actor = ? AND role = ?;", [.text(caseID.uuidString), .text(person), .text(role.rawValue)])
                try log(db, caseID, "roleRevoked", actor, mine, "\(person): \(role.rawValue)", date)
            }
        }
    }

    /// The Mac's completion rule for a job's work product: Ready to prepare / Draft / Needs reconciliation / Reviewed.
    /// "Reviewed" needs review rights; the other states need work rights.
    func setWorkProduct(_ jobID: String, _ state: CaseWorkProductState, note: String, in caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        outcome(jobID) {
            let role = try require(state == .reviewed ? .review : .work, actor, caseID)
            let db = try ledger()
            try transaction(db) {
                let seq = try nextSeq(db, "work_products", "case_id", caseID.uuidString)
                try db.exec("INSERT INTO work_products (case_id, seq, job_id, state, note, actor, role, at) VALUES (?,?,?,?,?,?,?,?);",
                            [.text(caseID.uuidString), .int(Int64(seq)), .text(jobID), .text(state.rawValue), .text(note), .text(actor.name),
                             .text(role.rawValue), .real(date.timeIntervalSince1970)])
                try log(db, caseID, "workProduct", actor, role, "\(jobID): \(state.rawValue)", date)
            }
        }
    }

    /// Each job's newest state (and, with `history`, every state in order).
    func workProducts(in caseID: UUID, history: Bool = false, as actor: CaseActor) -> CaseOutcome<[CaseWorkProductRecord]> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            let all = try ledger().query("SELECT job_id, state, note, actor, at FROM work_products WHERE case_id = ? ORDER BY seq;", [.text(caseID.uuidString)]).map {
                CaseWorkProductRecord(jobID: $0.s(0) ?? "", state: CaseWorkProductState(rawValue: $0.s(1) ?? "") ?? .draft, note: $0.s(2) ?? "",
                                      actor: $0.s(3) ?? "", at: $0.date(4) ?? Date())
            }
            if history { return all }
            var latest: [String: CaseWorkProductRecord] = [:]
            for r in all { latest[r.jobID] = r }
            return latest.values.sorted { $0.jobID < $1.jobID }
        }
    }

    /// What is still open in a case (named on closing and in the closure record).
    func unresolvedItems(_ db: CaseSQL, _ caseID: UUID) throws -> [String] {
        var out: [String] = []
        for e in try enquiryRecords(db, caseID) where e.status == .open { out.append("enquiry: " + e.action) }
        for r in try requestRecords(db, caseID) where r.status == .outstanding && !r.outstandingItems.isEmpty { out.append("request: " + r.description) }
        for f in try findingRecords(db, caseID) where f.status != .approved { out.append("finding (\(f.status.rawValue)): " + f.question) }
        out += try openJobItems(db, caseID)
        return out
    }

    /// inv.closure — close with a reason, the recipient and the conditions for reopening; what is still open is listed
    /// (with anything the person adds). Issued reports stay as issued.
    func closeCase(_ caseID: UUID, reason: String, recipient: String, reopenConditions: String, alsoUnresolved: [String] = [],
                   as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseStageRecord> {
        stageChange(caseID, closed: true, reason: reason, recipient: recipient, conditions: reopenConditions, extra: alsoUnresolved, actor, date)
    }

    func reopenCase(_ caseID: UUID, reason: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseStageRecord> {
        stageChange(caseID, closed: false, reason: reason, recipient: "", conditions: "", extra: [], actor, date)
    }

    private func stageChange(_ caseID: UUID, closed: Bool, reason: String, recipient: String, conditions: String, extra: [String],
                             _ actor: CaseActor, _ date: Date) -> CaseOutcome<CaseStageRecord> {
        outcome(caseID.uuidString) {
            let role = try require(.administer, actor, caseID)
            guard !reason.trimmingCharacters(in: .whitespaces).isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "reason") }
            guard try isClosed(caseID) != closed else { throw CaseUnavailable(reason: .incomplete, intended: closed ? "already closed" : "not closed") }
            let db = try ledger()
            let unresolved = closed ? try unresolvedItems(db, caseID) + extra.filter { !$0.isEmpty } : []
            try transaction(db) {
                let seq = try nextSeq(db, "case_stages", "case_id", caseID.uuidString)
                try db.exec("""
                    INSERT INTO case_stages (case_id, seq, stage, reason, unresolved_json, recipient, reopen_conditions, actor, role, at, tz) VALUES (?,?,?,?,?,?,?,?,?,?,?);
                    """, [.text(caseID.uuidString), .int(Int64(seq)), .text(closed ? "closed" : "reopened"), .text(reason), .text(Self.encode(unresolved)),
                          .text(recipient), .text(conditions), .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970), .text(Self.zone())])
                try log(db, caseID, closed ? "closed" : "reopened", actor, role, reason, date)
            }
            return CaseStageRecord(closed: closed, reason: reason, unresolved: unresolved, recipient: recipient, reopenConditions: conditions,
                                   actor: actor.name, at: date)
        }
    }

    func stageHistory(of caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseStageRecord]> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            return try ledger().query("SELECT stage, reason, unresolved_json, recipient, reopen_conditions, actor, at FROM case_stages WHERE case_id = ? ORDER BY seq;",
                                      [.text(caseID.uuidString)]).map {
                let unresolved = (try? JSONDecoder().decode([String].self, from: Data(($0.s(2) ?? "[]").utf8))) ?? []
                return CaseStageRecord(closed: $0.s(0) == "closed", reason: $0.s(1) ?? "", unresolved: unresolved, recipient: $0.s(3) ?? "",
                                       reopenConditions: $0.s(4) ?? "", actor: $0.s(5) ?? "", at: $0.date(6) ?? Date())
            }
        }
    }

    /// inv.evidence-custody — hand an item to another person in the case (with the purpose). The current holder is the
    /// last recipient, or the collector before any handover.
    func handOver(_ evidenceID: UUID, to person: String, purpose: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseHolderRecord> {
        outcome(evidenceID.uuidString) {
            let (caseID, role) = try requireEvidence(evidenceID, .work, actor)
            guard try self.role(of: CaseActor(name: person), in: caseID) != nil else { throw CaseUnavailable(reason: .notPermitted, intended: person) }
            guard !purpose.trimmingCharacters(in: .whitespaces).isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "purpose") }
            let db = try ledger()
            let from = try currentHolder(db, evidenceID)
            guard from != person else { throw CaseUnavailable(reason: .incomplete, intended: "already the holder") }
            let tz = Self.zone()
            try transaction(db) {
                let seq = try nextSeq(db, "custody_holders", "evidence_id", evidenceID.uuidString)
                try db.exec("INSERT INTO custody_holders (evidence_id, seq, holder, from_holder, purpose, actor, role, at, tz) VALUES (?,?,?,?,?,?,?,?,?);",
                            [.text(evidenceID.uuidString), .int(Int64(seq)), .text(person), .text(from), .text(purpose), .text(actor.name),
                             .text(role.rawValue), .real(date.timeIntervalSince1970), .text(tz)])
                try custody(db, evidenceID, caseID, action: "handedOver", actor: actor.name, role: role.rawValue,
                            detail: "from \(from) to \(person): \(purpose)", at: date, tz: tz)
            }
            return CaseHolderRecord(holder: person, from: from, purpose: purpose, actor: actor.name, at: date, timeZone: tz)
        }
    }

    func currentHolder(_ db: CaseSQL, _ evidenceID: UUID) throws -> String {
        if let h = try db.query("SELECT holder FROM custody_holders WHERE evidence_id = ? ORDER BY seq DESC LIMIT 1;", [.text(evidenceID.uuidString)]).first?.s(0) {
            return h
        }
        return try db.query("SELECT collector FROM evidence WHERE id = ?;", [.text(evidenceID.uuidString)]).first?.s(0) ?? ""
    }

    func holders(of evidenceID: UUID, as actor: CaseActor) -> CaseOutcome<(current: String, history: [CaseHolderRecord])> {
        outcome(evidenceID.uuidString) {
            _ = try requireEvidence(evidenceID, .read, actor)
            let db = try ledger()
            let history = try db.query("SELECT holder, from_holder, purpose, actor, at, tz FROM custody_holders WHERE evidence_id = ? ORDER BY seq;",
                                       [.text(evidenceID.uuidString)]).map {
                CaseHolderRecord(holder: $0.s(0) ?? "", from: $0.s(1) ?? "", purpose: $0.s(2) ?? "", actor: $0.s(3) ?? "", at: $0.date(4) ?? Date(), timeZone: $0.s(5) ?? "")
            }
            return (try currentHolder(db, evidenceID), history)
        }
    }
}
