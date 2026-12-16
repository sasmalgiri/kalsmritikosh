//
//  CaseStoreRestricted.swift
//  KalsmritikoshViewer
//
//  Privacy fix 2026-12-14 — a restricted record now restricts the EVIDENCE it names, not only itself. Before, a health
//  paper selected in `ind.health-scope` (or a family paper marked sensitive) was hidden as a record but the scanned paper
//  still followed the case's ordinary evidence access: a viewer could open the scan, read its page text, find it in a
//  search and receive it in a colleague's copy. The rule (shared: CaseExpansionRules.evidenceRestriction):
//    • allow list   — health papers and sensitive family papers: only the people the record names, and the case owner;
//    • restricted   — the evidence of a record the person kept restricted (a privileged document, an HR witness note):
//                     people with work or review rights, and the owner;
//    • protected source — a journalist's source not on the record: people with work or review rights, and the owner.
//  Whoever may not open an item cannot find or open anything made from it either: the item, its parts and derivatives
//  (page text, transcripts, the scan PDF, a thumbnail), its passages and search hits, its place in coverage and page gaps,
//  the passages other records cite from it, its review flags and its title in a record's notes. A colleague's copy leaves
//  every restricted item out (with everything made from it) and lists what it left out, unless the sender includes an
//  item on purpose for a colleague who may open it; it also leaves out restricted records the colleague may not see. The
//  person's own devices and backups keep everything (encrypted). The restriction is worked out from the records each time,
//  so it holds after a relaunch and on every copy that holds the record.
//

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

/// One record keeping an item restricted (its newest revision).
nonisolated struct CaseEvidenceRestriction: Sendable, Equatable {
    let recordID: UUID
    let jobID: String
    let kind: CaseEvidenceRestrictionKind
    /// The people an allow-list record names (empty for the other kinds).
    let allowed: [String]
}

/// A restricted item as someone who may open it sees it (to choose what a colleague's copy includes).
nonisolated struct CaseRestrictedItem: Sendable, Equatable, Identifiable {
    let id: UUID
    let title: String
    let kinds: [CaseEvidenceRestrictionKind]
    /// The people named by its allow-list records (who may receive it on purpose).
    let allowed: [String]
}

// MARK: - The rule

extension CaseStore {

    /// Every restricted item of a case (uppercased id) with the records restricting it — or only the records mentioning
    /// `evidenceID` (a quick check for one item).
    func evidenceRestrictions(_ db: CaseSQL, _ caseID: UUID, mentioning evidenceID: String? = nil) throws -> [String: [CaseEvidenceRestriction]] {
        var sql = """
            SELECT r.id, r.job_id, v.fields_json, v.restricted FROM job_records r JOIN job_record_revisions v ON v.record_id = r.id
            WHERE r.case_id = ? AND v.revision = (SELECT MAX(x.revision) FROM job_record_revisions x WHERE x.record_id = r.id)
            """
        var binds: [CaseSQL.Value] = [.text(caseID.uuidString)]
        if let evidenceID {
            sql += " AND upper(v.fields_json) LIKE ?"
            binds.append(.text("%" + evidenceID.uppercased() + "%"))
        }
        var out: [String: [CaseEvidenceRestriction]] = [:]
        for row in try db.query(sql + " ORDER BY r.at, r.rowid;", binds) {
            guard let id = row.s(0).flatMap(UUID.init(uuidString:)), let job = row.s(1), let d = CaseJobCatalog.definition(job) else { continue }
            let v = (try? JSONDecoder().decode([String: String].self, from: Data((row.s(2) ?? "{}").utf8))) ?? [:]
            guard let kind = CaseExpansionRules.evidenceRestriction(job, v, restricted: (row.i(3) ?? 0) != 0) else { continue }
            let allowed = kind == .allowList ? CaseExpansionRules.evidenceAllowList(job, v) : []
            let r = CaseEvidenceRestriction(recordID: id, jobID: job, kind: kind, allowed: allowed)
            for f in d.fields where f.type == .evidence {
                for e in CaseJobRules.ids(v[f.id]) { out[e.uppercased(), default: []].append(r) }
            }
        }
        return out
    }

    /// May someone with this role open an item with these restrictions? The case owner always; otherwise every record
    /// restricting it must let them: an allow list names them, the other kinds need work or review rights.
    nonisolated func mayOpen(_ restrictions: [CaseEvidenceRestriction], _ actor: CaseActor, role: CaseAccessRole?) -> Bool {
        guard let role else { return false }
        if role == .owner { return true }
        let worker = !role.operations.isDisjoint(with: [.work, .review])
        return restrictions.allSatisfy { r in
            r.kind == .allowList ? r.allowed.contains { CaseExpansionRules.sameName($0, actor.name) } : worker
        }
    }

    /// The items of a case this person may not open (uppercased ids; empty for the owner).
    func hiddenEvidence(_ db: CaseSQL, _ caseID: UUID, from actor: CaseActor) throws -> Set<String> {
        let role = try self.role(of: actor, in: caseID)
        if role == .owner { return [] }
        return Set(try evidenceRestrictions(db, caseID).filter { !mayOpen($0.value, actor, role: role) }.keys)
    }

    /// Refuses (not permitted) an item this person may not open.
    func requireOpenable(_ db: CaseSQL, _ evidenceID: UUID, in caseID: UUID, _ actor: CaseActor) throws {
        let role = try self.role(of: actor, in: caseID)
        if role == .owner { return }
        let key = evidenceID.uuidString.uppercased()
        let found = try evidenceRestrictions(db, caseID, mentioning: key)[key] ?? []
        if !found.isEmpty, !mayOpen(found, actor, role: role) { throw CaseUnavailable(reason: .notPermitted, intended: evidenceID.uuidString) }
    }

    /// The restricted items of a case this person may open, with who may receive them (for a colleague's copy).
    func restrictedItems(in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseRestrictedItem]> {
        outcome(caseID.uuidString) {
            let role = try require(.read, actor, caseID)
            let db = try ledger()
            var out: [CaseRestrictedItem] = []
            for (id, rs) in try evidenceRestrictions(db, caseID) where mayOpen(rs, actor, role: role) {
                let row = try db.query("SELECT title FROM evidence WHERE upper(id) = ? AND case_id = ?;", [.text(id), .text(caseID.uuidString)]).first
                guard let u = UUID(uuidString: id), let title = row?.s(0) else { continue }
                var allowed: [String] = []
                for name in rs.flatMap(\.allowed) where !allowed.contains(where: { CaseExpansionRules.sameName($0, name) }) { allowed.append(name) }
                out.append(CaseRestrictedItem(id: u, title: title, kinds: rs.map(\.kind), allowed: allowed))
            }
            return out.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
    }
}

// MARK: - Opening an item and what is made from it (previews, thumbnails)

extension CaseStore {

    /// A decrypted private copy of one part of an item's newest version (to preview it) — only for someone who may open it.
    func openPart(_ evidenceID: UUID, part: Int, to destination: URL, as actor: CaseActor) -> CaseOutcome<URL> {
        outcome(evidenceID.uuidString) {
            let record = try evidence(evidenceID, as: actor).get()
            guard let p = record.parts.first(where: { $0.part == part }) else { throw CaseUnavailable(reason: .recordMissing, intended: "part \(part)") }
            try decryptObject(p.objectFile, to: destination)
            return destination
        }
    }

    /// Something made from an item (its scan PDF, page text, a transcript), decrypted — only for someone who may open the item.
    func openDerivative(_ derivativeID: UUID, to destination: URL, as actor: CaseActor) -> CaseOutcome<URL> {
        outcome(derivativeID.uuidString) {
            let db = try ledger()
            guard let row = try db.query("SELECT evidence_id, object_file FROM derivatives WHERE id = ?;", [.text(derivativeID.uuidString)]).first,
                  let evidenceID = row.s(0).flatMap(UUID.init(uuidString:)), let object = row.s(1) else {
                throw CaseUnavailable(reason: .recordMissing, intended: derivativeID.uuidString)
            }
            _ = try evidence(evidenceID, as: actor).get()
            try decryptObject(object, to: destination)
            return destination
        }
    }

    /// A small picture (PNG) of a scan's first page or a photo — only for someone who may open the item.
    func thumbnail(_ evidenceID: UUID, maxPixel: Int = 240, as actor: CaseActor) -> CaseOutcome<Data> {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("case-thumb-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temp) }
        return outcome(evidenceID.uuidString) {
            let record = try evidence(evidenceID, as: actor).get()
            guard [.scan, .photo].contains(record.kind), let first = record.parts.first else {
                throw CaseUnavailable(reason: .recordMissing, intended: "thumbnail")
            }
            try decryptObject(first.objectFile, to: temp)
            guard let png = Self.thumbnailPNG(temp, maxPixel: maxPixel) else { throw CaseUnavailable(reason: .recordMissing, intended: "thumbnail") }
            return png
        }
    }

    nonisolated static func thumbnailPNG(_ image: URL, maxPixel: Int) -> Data? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel,
                                        kCGImageSourceCreateThumbnailWithTransform: true]
        guard let source = CGImageSourceCreateWithURL(image as CFURL, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out as CFMutableData, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, small, nil)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }
}

// MARK: - Records as one person sees them (cited passages of items they may not open left out)

nonisolated extension Array where Element == CaseCitation {
    func hiding(_ hidden: Set<String>) -> [CaseCitation] {
        hidden.isEmpty ? self : filter { !hidden.contains($0.evidenceID.uuidString.uppercased()) }
    }
}

nonisolated extension CaseFindingRecord {
    func hiding(_ h: Set<String>) -> CaseFindingRecord {
        CaseFindingRecord(id: id, revision: revision, question: question, text: text, limits: limits, author: author, status: status,
                          citations: citations.hiding(h), decisions: decisions)
    }
}

nonisolated extension CaseJobRecord {
    func hiding(_ h: Set<String>) -> CaseJobRecord {
        CaseJobRecord(id: id, caseID: caseID, jobID: jobID, revision: revision, fields: fields, restricted: restricted, author: author, role: role,
                      at: at, timeZone: timeZone, status: status, citations: citations.hiding(h), decisions: decisions)
    }
}

nonisolated extension CaseChronologyEntry {
    func hiding(_ h: Set<String>) -> CaseChronologyEntry {
        let kept = citations.hiding(h)
        return CaseChronologyEntry(id: id, day: day, what: what, kind: kind, amount: amount, currency: currency, reference: reference,
                                   citations: kept, account: account, transactionID: transactionID, originalTransactionID: originalTransactionID,
                                   citationsWithheld: citationsWithheld || kept.count != citations.count)
    }
}

nonisolated extension CaseConflictRecord {
    func hiding(_ h: Set<String>) -> CaseConflictRecord {
        CaseConflictRecord(id: id, point: point, status: status, accounts: accounts.hiding(h), enquiries: enquiries, history: history)
    }
}

// MARK: - Outputs

extension CaseStore {

    /// The restricted items an output may carry because the person included them on purpose: an individual's output
    /// (secure share, emergency or handover binder) in the draft that says "include" and goes to someone every allow
    /// list of the item names. Restricted-record items never; a protected source's material is quoted under the
    /// journalist's rule (identity withheld) and is not blocked here.
    func releasedEvidence(_ db: CaseSQL, _ d: CaseReportDraft, _ caseID: UUID, _ restrictions: [String: [CaseEvidenceRestriction]]) throws -> Set<String> {
        var out = Set<String>()
        for id in d.jobRecordIDs {
            guard let r = try jobRecordRow(db, id, revision: nil, restrictedVisible: true), r.caseID == caseID,
                  let fields = CaseExpansionRules.outputPapers[r.jobID], r.fields["healthRecordsIncluded"] == "yes" else { continue }
            let to = r.fields["recipient"] ?? d.recipient
            for e in fields.flatMap({ CaseJobRules.ids(r.fields[$0]) }).map({ $0.uppercased() }) {
                let rs = restrictions[e] ?? []
                let allowed = rs.allSatisfy { x in x.kind == .allowList && x.allowed.contains { CaseExpansionRules.sameName($0, to) } }
                if !rs.isEmpty, allowed, CaseExpansionRules.sameName(to, d.recipient) { out.insert(e) }
            }
        }
        return out
    }

    /// What an output may not carry for this person: items they may not open, and restricted items not included on purpose.
    func blockedInOutput(_ db: CaseSQL, _ d: CaseReportDraft, _ caseID: UUID, _ actor: CaseActor) throws -> Set<String> {
        let restrictions = try evidenceRestrictions(db, caseID)
        let released = try releasedEvidence(db, d, caseID, restrictions)
        let blocked = restrictions.filter { e in e.value.contains { $0.kind != .protectedSource } && !released.contains(e.key) }.keys
        return Set(blocked).union(try hiddenEvidence(db, caseID, from: actor))
    }
}

// MARK: - A colleague's copy

extension CaseStore {

    /// A job revision carrying a value in a restricted field (a protected source's identity …).
    nonisolated static func carriesRestrictedField(_ jobID: String?, _ fieldsJSON: String) -> Bool {
        guard let d = jobID.flatMap(CaseJobCatalog.definition), d.fields.contains(where: \.restricted) else { return false }
        let v = (try? JSONDecoder().decode([String: String].self, from: Data(fieldsJSON.utf8))) ?? [:]
        return d.fields.contains { $0.restricted && !(v[$0.id] ?? "").isEmpty }
    }

    /// One case's rows as a colleague's copy carries them: every restricted item left out with everything made from it,
    /// unless included on purpose (only for a colleague who may open it, by a sender who may); restricted records (and
    /// revisions with a restricted field) left out for a colleague without work or review rights — except the records
    /// that keep an included item restricted, so it stays restricted on their device. What is left out is listed.
    func colleagueCopy(_ db: CaseSQL, _ caseID: UUID, _ rows: [CaseTransferRow], audience: CaseActor, sender: CaseActor,
                       including: Set<UUID>) throws -> (rows: [CaseTransferRow], omissions: [CaseTransferOmission]) {
        let restrictions = try evidenceRestrictions(db, caseID)
        let theirs = try role(of: audience, in: caseID)
        let mine = try role(of: sender, in: caseID)
        var keepRecords = Set<String>()
        for id in including {
            guard let rs = restrictions[id.uuidString.uppercased()] else { continue }
            guard mayOpen(rs, sender, role: mine), mayOpen(rs, audience, role: theirs) else {
                throw CaseUnavailable(reason: .notPermitted, intended: "include " + id.uuidString)
            }
            for r in rs { keepRecords.insert(r.recordID.uuidString.uppercased()) }
        }
        let leftOut = Set(restrictions.keys).subtracting(including.map { $0.uuidString.uppercased() })
        let seesRestricted = theirs.map { $0 == .owner || !$0.operations.isDisjoint(with: [.work, .review]) } ?? false
        let t = CaseSyncTable.t, n = CaseSyncTable.n
        var jobOf: [String: String] = [:]
        for r in rows where r.table == "job_records" { jobOf[t(r.columns, "id").uppercased()] = t(r.columns, "job_id") }
        // Revisions the colleague may not see.
        var revisionsOut = Set<String>(), counts: [String: (all: Int, out: Int)] = [:]
        for r in rows where r.table == "job_record_revisions" {
            let rec = t(r.columns, "record_id").uppercased()
            counts[rec, default: (0, 0)].all += 1
            guard !seesRestricted, !keepRecords.contains(rec) else { continue }
            let hidden = n(r.columns, "restricted") != 0 || Self.carriesRestrictedField(jobOf[rec], t(r.columns, "fields_json"))
            if hidden { revisionsOut.insert(rec + "/r" + String(n(r.columns, "revision"))); counts[rec]?.out += 1 }
        }
        let recordsOut = Set(counts.filter { $0.value.out > 0 && $0.value.out == $0.value.all }.keys)
        let recordsTouched = Set(counts.filter { $0.value.out > 0 }.keys)
        // Citations and review flags hanging on what is left out.
        var citationsOut = Set<String>(), flagsOut = Set<String>()
        for r in rows where r.table == "citations" {
            let c = r.columns
            let owner = t(c, "owner_id").uppercased() + "/r" + String(n(c, "owner_revision"))
            if leftOut.contains(t(c, "evidence_id").uppercased()) || (t(c, "owner_kind") == "jobRecord" && revisionsOut.contains(owner)) {
                citationsOut.insert(t(c, "id"))
            }
        }
        for r in rows where r.table == "review_flags" && citationsOut.contains(t(r.columns, "citation_id")) { flagsOut.insert(t(r.columns, "id")) }
        let kept = rows.filter { r in
            let c = r.columns
            if r.table == "evidence" { return !leftOut.contains(t(c, "id").uppercased()) }
            // A case log line naming a left-out item (admitted, its language or scope chosen, a search's limits) stays here.
            if r.table == "case_events", leftOut.contains(where: { t(c, "detail").uppercased().contains($0) }) { return false }
            if let e = c["evidence_id"]?.text, leftOut.contains(e.uppercased()) { return false }
            let rec = t(c, "record_id").uppercased()
            switch r.table {
            case "job_records": return !recordsOut.contains(t(c, "id").uppercased())
            case "job_record_revisions", "job_record_decisions":
                return !recordsOut.contains(rec) && !revisionsOut.contains(rec + "/r" + String(n(c, "revision")))
            case "citations": return !citationsOut.contains(t(c, "id"))
            case "review_flags": return !flagsOut.contains(t(c, "id"))
            case "review_flag_closures": return !flagsOut.contains(t(c, "flag_id"))
            default: return true
            }
        }
        let items = Set(rows.filter { $0.table == "evidence" }.map { t($0.columns, "id").uppercased() }).intersection(leftOut)
        let omissions = items.sorted().map { CaseTransferOmission(kind: .evidence, id: $0, reason: "restricted") }
            + recordsTouched.sorted().map { CaseTransferOmission(kind: .jobRecord, id: $0, reason: "restricted") }
        return (kept, omissions)
    }
}
