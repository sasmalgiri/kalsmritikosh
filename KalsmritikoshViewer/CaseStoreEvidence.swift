//
//  CaseStoreEvidence.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S2 — capture evidence offline into the encrypted case store. What is received
//  is kept exactly as received (each part hashed BEFORE it is encrypted, kept as source version 1) and apart from anything
//  made from it (a scan's PDF, OCR text, a transcript: `derivatives`, each naming the source version it came from). Every
//  item records when it was acquired (with the time zone), who collected it, where it came from, its case (or the safe
//  inbox), and a custody line for every action. Location is optional and off: nothing asks for it, and the item says
//  "not recorded". A scan made with the document camera is recorded as pages processed by the camera — never as a raw
//  camera original.
//
//  Writes are crash-safe: each part is encrypted into staging/, a sealed plan of the rows is written, the parts are moved
//  into objects/, then the rows are inserted in one transaction and the plan removed. At the next open a plan whose parts
//  all reached storage is finished (once — the rows' ids are in the plan); staged parts without a plan never completed and
//  are removed (the source still holds them; the person is told).
//

import Foundation
import CryptoKit
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

nonisolated enum EvidenceKind: String, Sendable, Codable, CaseIterable { case scan, file, photo, video, audio }

/// An optional place (off by default; the capture screens never ask for it).
nonisolated struct EvidenceLocation: Sendable, Equatable, Codable { let latitude: Double; let longitude: Double; let accuracyMeters: Double }

/// What is being admitted. `parts` are plaintext files the store reads once (a file, a photo, or a scan's pages in order).
nonisolated struct EvidenceInput: Sendable {
    var kind: EvidenceKind
    var title: String
    var origin: String
    var collector: String
    var acquiredAt: Date
    var timeZone: String
    var location: EvidenceLocation? = nil
    var rawCameraOriginal: Bool
    var captureNote: String
    var parts: [URL]
    var pageCount: Int? = nil
    var durationSeconds: Double? = nil
    /// Required for an interview recording: who agreed, to what (recorded as said).
    var consent: String? = nil
}

nonisolated struct EvidencePart: Sendable, Equatable { let sourceVersionID: UUID; let part: Int; let sha256: String; let byteSize: Int64; let objectFile: String }

nonisolated struct EvidenceDerivativeRecord: Sendable, Equatable { let id: UUID; let sourceVersionID: UUID; let kind: String; let sha256: String }

nonisolated struct CustodyLine: Sendable, Equatable { let seq: Int; let action: String; let actor: String; let role: String; let at: Date; let timeZone: String; let detail: String }

nonisolated struct EvidenceRecord: Sendable, Equatable, Identifiable {
    let id: UUID
    let context: CaseRecordContext
    let kind: EvidenceKind
    let title: String
    let origin: String
    let collector: String
    let acquiredAt: Date
    let acquiredTimeZone: String
    let location: EvidenceLocation?
    let rawCameraOriginal: Bool
    let captureNote: String
    let pageCount: Int?
    let durationSeconds: Double?
    let consent: String?
    /// The source version shown (the newest); `parts` are its parts.
    let version: Int
    let parts: [EvidencePart]
    let derivatives: [EvidenceDerivativeRecord]
    let custody: [CustodyLine]
}

/// The rows of one admission, sealed into staging/<id>.pending before the parts move into objects/.
private nonisolated struct AdmissionPlan: Codable, Sendable {
    struct Part: Codable, Sendable { let sourceVersionID: UUID; let part: Int; let sha256: String; let byteSize: Int64; let objectFile: String }
    let evidenceID: UUID
    let caseID: UUID?
    let kind: String
    let title: String
    let origin: String
    let collector: String
    let acquiredAt: Double
    let acquiredTZ: String
    let locationJSON: String?
    let raw: Bool
    let note: String
    let pageCount: Int?
    let duration: Double?
    let consent: String?
    let parts: [Part]
    let actor: String
    let role: String
    let createdAt: Double
}

extension CaseStore {

    static let inboxScope = "inbox"

    private static func sha256(of url: URL) throws -> (String, Int64) {
        let h = try FileHandle(forReadingFrom: url)
        defer { try? h.close() }
        var hasher = SHA256(); var size: Int64 = 0
        while let chunk = try h.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk); size += Int64(chunk.count) }
        return (hasher.finalize().map { String(format: "%02x", $0) }.joined(), size)
    }

    /// Room for `bytes` (twice: the staged copy and the object) plus a margin; nothing is written without it.
    private func hasRoom(for bytes: Int64) -> Bool {
        if CaseStoreFaults.hit(.lowStorage) { return false }
        let values = try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let free = values?.volumeAvailableCapacityForImportantUsage else { return true }
        return free > bytes * 2 + 20_000_000
    }

    /// Admit received material into a case (`caseID`) or the safe inbox (nil). Access: `.work` or `.contribute` in the case;
    /// the inbox is the collector's own. Returns the stored record, or why not (nothing half-written stays).
    func admit(_ input: EvidenceInput, to caseID: UUID?, as actor: CaseActor, at date: Date = Date()) throws -> CaseOutcome<EvidenceRecord> {
        let role: CaseAccessRole
        do {
            if let caseID {
                guard let r = try self.role(of: actor, in: caseID), r.operations.contains(.work) || r.operations.contains(.contribute) else {
                    return .unavailable(CaseUnavailable(reason: .notPermitted, intended: input.title))
                }
                if try isClosed(caseID) { return .unavailable(CaseUnavailable(reason: .caseClosed, intended: input.title)) }
                role = r
            } else {
                guard input.collector == actor.name else { return .unavailable(CaseUnavailable(reason: .notPermitted, intended: input.title)) }
                role = .owner
            }
        } catch let u as CaseUnavailable { return .unavailable(CaseUnavailable(reason: u.reason, intended: input.title)) }
        guard let db = database, filesKey != nil else { return .unavailable(CaseUnavailable(reason: .keyMissing, intended: input.title)) }
        guard !input.parts.isEmpty else { return .unavailable(CaseUnavailable(reason: .recordMissing, intended: input.title)) }
        if input.kind == .audio || input.kind == .video, (input.consent ?? "").trimmingCharacters(in: .whitespaces).isEmpty, input.origin == "interview" {
            return .unavailable(CaseUnavailable(reason: .notPermitted, intended: "consent"))
        }
        let fm = FileManager.default
        let total = input.parts.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        guard hasRoom(for: total) else { return .unavailable(CaseUnavailable(reason: .lowStorage, intended: input.title)) }

        let evidenceID = UUID()
        var planned: [AdmissionPlan.Part] = []
        var staged: [URL] = []
        func discardStaged() { for u in staged { try? fm.removeItem(at: u) } }
        do {
            for (i, url) in input.parts.enumerated() {
                let (sha, size) = try Self.sha256(of: url)                      // the received bytes, before anything else
                let name = "\(evidenceID.uuidString.lowercased())-\(i + 1).kenc"
                let part = stagingURL.appendingPathComponent(name + ".part")
                guard let key = filesKey else { throw CaseUnavailable(reason: .keyMissing, intended: nil) }
                try CompanionPackage.encryptFile(url, to: part, key: key)
                staged.append(part)
                planned.append(.init(sourceVersionID: UUID(), part: i + 1, sha256: sha, byteSize: size, objectFile: name))
            }
        } catch {
            discardStaged()
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: input.title))
        }
        if CaseStoreFaults.hit(.afterStaging) { throw CaseStoreSimulatedCrash() }
        let plan = AdmissionPlan(
            evidenceID: evidenceID, caseID: caseID, kind: input.kind.rawValue, title: input.title, origin: input.origin, collector: input.collector,
            acquiredAt: input.acquiredAt.timeIntervalSince1970, acquiredTZ: input.timeZone,
            locationJSON: input.location.map { Self.encode($0) }, raw: input.rawCameraOriginal, note: input.captureNote,
            pageCount: input.pageCount, duration: input.durationSeconds, consent: input.consent, parts: planned,
            actor: actor.name, role: role.rawValue, createdAt: date.timeIntervalSince1970)
        do {
            try writePlan(plan)
            for (i, p) in planned.enumerated() { try fm.moveItem(at: staged[i], to: objectsURL.appendingPathComponent(p.objectFile)) }
        } catch {
            discardStaged()
            for p in planned { try? fm.removeItem(at: objectsURL.appendingPathComponent(p.objectFile)) }
            try? fm.removeItem(at: planURL(evidenceID))
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: input.title))
        }
        if CaseStoreFaults.hit(.afterObjectCommit) { throw CaseStoreSimulatedCrash() }
        do {
            try insert(plan, db: db, recovered: false)
            try? fm.removeItem(at: planURL(evidenceID))
        } catch {
            // The parts are kept with their plan: the next open finishes the record (never a silent loss).
            return .unavailable(CaseUnavailable(reason: .interrupted, intended: input.title))
        }
        return evidence(evidenceID, as: actor)
    }

    private func planURL(_ id: UUID) -> URL { stagingURL.appendingPathComponent("\(id.uuidString.lowercased()).pending") }

    private func writePlan(_ plan: AdmissionPlan) throws {
        guard let key = filesKey else { throw CaseUnavailable(reason: .keyMissing, intended: nil) }
        let sealed = try SyncCrypto.seal(try JSONEncoder().encode(plan), key: key)
        try sealed.write(to: planURL(plan.evidenceID), options: .atomic)
    }

    private func insert(_ p: AdmissionPlan, db: CaseSQL, recovered: Bool) throws {
        let tz = Self.zone()
        try db.exec("BEGIN IMMEDIATE;")
        do {
            if try !db.query("SELECT 1 FROM evidence WHERE id = ?;", [.text(p.evidenceID.uuidString)]).isEmpty {
                try db.exec("ROLLBACK;"); return          // already recorded (a repeated recovery): once only
            }
            try db.exec("""
                INSERT INTO evidence (id, case_id, kind, title, origin, collector, acquired_at, acquired_tz, location_json, raw_camera_original,
                    capture_note, page_count, duration_seconds, consent, created_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.text(p.evidenceID.uuidString), p.caseID.map { .text($0.uuidString) } ?? .null, .text(p.kind), .text(p.title), .text(p.origin),
                      .text(p.collector), .real(p.acquiredAt), .text(p.acquiredTZ), p.locationJSON.map { .text($0) } ?? .null, .int(p.raw ? 1 : 0),
                      .text(p.note), p.pageCount.map { .int(Int64($0)) } ?? .null, p.duration.map { .real($0) } ?? .null,
                      p.consent.map { .text($0) } ?? .null, .real(p.createdAt)])
            for part in p.parts {
                try db.exec("""
                    INSERT INTO source_versions (id, evidence_id, version, part, object_file, sha256, byte_size, created_at) VALUES (?,?,?,?,?,?,?,?);
                    """, [.text(part.sourceVersionID.uuidString), .text(p.evidenceID.uuidString), .int(1), .int(Int64(part.part)),
                          .text(part.objectFile), .text(part.sha256), .int(part.byteSize), .real(p.createdAt)])
            }
            let detail = "received \(p.parts.count) part(s); SHA-256 " + p.parts.map { String($0.sha256.prefix(12)) }.joined(separator: ", ")
                + (recovered ? "; record completed after an interruption" : "")
            try custody(db, p.evidenceID, p.caseID, action: "received", actor: p.actor, role: p.role, detail: detail, at: Date(timeIntervalSince1970: p.createdAt), tz: tz)
            if let c = p.caseID {
                let rev = try currentRevision(db, c)
                try db.exec("""
                    INSERT INTO case_events (id, case_id, seq, revision, action, actor, role, detail, at, tz)
                    VALUES (?, ?, (SELECT COALESCE(MAX(seq), 0) + 1 FROM case_events WHERE case_id = ?), ?, 'evidenceAdmitted', ?, ?, ?, ?, ?);
                    """, [.text(UUID().uuidString), .text(c.uuidString), .text(c.uuidString), .int(Int64(rev)), .text(p.actor), .text(p.role),
                          .text(p.evidenceID.uuidString), .real(p.createdAt), .text(tz)])
            }
            try db.exec("COMMIT;")
        } catch { try? db.exec("ROLLBACK;"); throw error }
    }

    func custody(_ db: CaseSQL, _ evidenceID: UUID, _ caseID: UUID?, action: String, actor: String, role: String, detail: String,
                         at date: Date, tz: String) throws {
        try db.exec("""
            INSERT INTO custody_events (id, evidence_id, case_id, seq, action, actor, role, at, tz, detail)
            VALUES (?, ?, ?, (SELECT COALESCE(MAX(seq), 0) + 1 FROM custody_events WHERE evidence_id = ?), ?, ?, ?, ?, ?, ?);
            """, [.text(UUID().uuidString), .text(evidenceID.uuidString), caseID.map { .text($0.uuidString) } ?? .null, .text(evidenceID.uuidString),
                  .text(action), .text(actor), .text(role), .real(date.timeIntervalSince1970), .text(tz), .text(detail)])
    }

    /// At open: finish an admission whose parts all reached objects/ (once), remove staged parts that never completed.
    /// Returns (finished, discarded).
    @discardableResult
    func recoverInterruptedWrites() -> (finished: Int, discarded: Int) {
        let fm = FileManager.default
        guard let db = database, let key = filesKey else { return (0, 0) }
        var finished = 0, discarded = 0
        let names = (try? fm.contentsOfDirectory(atPath: stagingURL.path)) ?? []
        var planned = Set<String>()
        for name in names where name.hasSuffix(".pending") {
            let url = stagingURL.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: url), let plain = try? SyncCrypto.open(data, key: key),
                  let plan = try? JSONDecoder().decode(AdmissionPlan.self, from: plain) else { continue }   // kept for a later look
            for p in plan.parts {
                planned.insert(p.objectFile + ".part")
                let part = stagingURL.appendingPathComponent(p.objectFile + ".part")
                let object = objectsURL.appendingPathComponent(p.objectFile)
                if !fm.fileExists(atPath: object.path), fm.fileExists(atPath: part.path) { try? fm.moveItem(at: part, to: object) }
            }
            guard plan.parts.allSatisfy({ fm.fileExists(atPath: objectsURL.appendingPathComponent($0.objectFile).path) }) else { continue }
            do { try insert(plan, db: db, recovered: true); try? fm.removeItem(at: url); finished += 1 } catch { continue }
        }
        for name in names where name.hasSuffix(".part") && !planned.contains(name) {
            try? fm.removeItem(at: stagingURL.appendingPathComponent(name)); discarded += 1
        }
        lastRecovery = (finished, discarded)
        return (finished, discarded)
    }

    // MARK: Reading

    /// One item, as this actor may see it (the inbox: its collector only).
    func evidence(_ id: UUID, as actor: CaseActor) -> CaseOutcome<EvidenceRecord> {
        guard let db = database else { return .unavailable(CaseUnavailable(reason: .keyMissing, intended: id.uuidString)) }
        do {
            guard let r = try db.query("""
                SELECT case_id, kind, title, origin, collector, acquired_at, acquired_tz, location_json, raw_camera_original, capture_note,
                       page_count, duration_seconds, consent, created_at FROM evidence WHERE id = ?;
                """, [.text(id.uuidString)]).first else { return .unavailable(CaseUnavailable(reason: .recordMissing, intended: id.uuidString)) }
            let caseID = r.s(0).flatMap(UUID.init(uuidString:))
            let role: CaseAccessRole
            let revision: Int
            if let caseID {
                role = try require(.read, actor, caseID, intended: id.uuidString)
                // A restricted item (a health paper, a protected source's material …) only for the people its records allow.
                try requireOpenable(db, id, in: caseID, actor)
                revision = try currentRevision(db, caseID)
            } else {
                guard r.s(4) == actor.name else { return .unavailable(CaseUnavailable(reason: .notPermitted, intended: id.uuidString)) }
                role = .owner; revision = 0
            }
            // The newest source version's parts (S3: a replaced or added page is a new version; the earlier ones stay).
            let version = try db.query("SELECT COALESCE(MAX(version), 1) FROM source_versions WHERE evidence_id = ?;", [.text(id.uuidString)]).first?.i(0) ?? 1
            let parts = try db.query("SELECT id, part, sha256, byte_size, object_file FROM source_versions WHERE evidence_id = ? AND version = ? ORDER BY part;",
                                     [.text(id.uuidString), .int(Int64(version))]).compactMap { p -> EvidencePart? in
                guard let sv = p.s(0).flatMap(UUID.init(uuidString:)) else { return nil }
                return EvidencePart(sourceVersionID: sv, part: p.i(1) ?? 0, sha256: p.s(2) ?? "", byteSize: Int64(p.i(3) ?? 0), objectFile: p.s(4) ?? "")
            }
            let derived = try db.query("SELECT id, source_version_id, kind, sha256 FROM derivatives WHERE evidence_id = ? ORDER BY created_at;",
                                       [.text(id.uuidString)]).compactMap { d -> EvidenceDerivativeRecord? in
                guard let did = d.s(0).flatMap(UUID.init(uuidString:)), let sv = d.s(1).flatMap(UUID.init(uuidString:)) else { return nil }
                return EvidenceDerivativeRecord(id: did, sourceVersionID: sv, kind: d.s(2) ?? "", sha256: d.s(3) ?? "")
            }
            let custody = try db.query("SELECT seq, action, actor, role, at, tz, detail FROM custody_events WHERE evidence_id = ? ORDER BY seq;",
                                       [.text(id.uuidString)]).map {
                CustodyLine(seq: $0.i(0) ?? 0, action: $0.s(1) ?? "", actor: $0.s(2) ?? "", role: $0.s(3) ?? "", at: $0.date(4) ?? Date(),
                            timeZone: $0.s(5) ?? "", detail: $0.s(6) ?? "")
            }
            let location = r.s(7).flatMap { try? JSONDecoder().decode(EvidenceLocation.self, from: Data($0.utf8)) }
            let context = CaseRecordContext(caseID: caseID, recordID: id, sourceVersionID: parts.first?.sourceVersionID, actor: actor.name,
                                            scope: caseID == nil ? Self.inboxScope : "case", role: role.rawValue, revision: revision,
                                            timestamp: r.date(13) ?? Date())
            return .available(EvidenceRecord(
                id: id, context: context, kind: EvidenceKind(rawValue: r.s(1) ?? "") ?? .file, title: r.s(2) ?? "", origin: r.s(3) ?? "",
                collector: r.s(4) ?? "", acquiredAt: r.date(5) ?? Date(), acquiredTimeZone: r.s(6) ?? "", location: location,
                rawCameraOriginal: (r.i(8) ?? 0) != 0, captureNote: r.s(9) ?? "", pageCount: r.i(10), durationSeconds: r.d(11),
                consent: r.s(12), version: version, parts: parts, derivatives: derived, custody: custody))
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: id.uuidString))
        }
    }

    /// A case's items (or the actor's inbox when `caseID` is nil), newest first.
    func evidenceList(in caseID: UUID?, as actor: CaseActor) -> CaseOutcome<[EvidenceRecord]> {
        guard let db = database else { return .unavailable(CaseUnavailable(reason: .keyMissing, intended: nil)) }
        do {
            let rows: [[CaseSQL.Value]]
            if let caseID {
                _ = try require(.read, actor, caseID, intended: caseID.uuidString)
                // Restricted items this person may not open are not listed (not even their titles).
                let hidden = try hiddenEvidence(db, caseID, from: actor)
                rows = try db.query("SELECT id FROM evidence WHERE case_id = ? ORDER BY created_at DESC, id;", [.text(caseID.uuidString)])
                    .filter { !hidden.contains(($0.s(0) ?? "").uppercased()) }
            } else {
                rows = try db.query("SELECT id FROM evidence WHERE case_id IS NULL AND collector = ? ORDER BY created_at DESC, id;", [.text(actor.name)])
            }
            return .available(rows.compactMap { $0.s(0).flatMap(UUID.init(uuidString:)) }.compactMap { evidence($0, as: actor).value })
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: nil))
        }
    }

    /// Move an inbox item into a case (once; its collector, with work rights in the case). Custody records it.
    func assign(_ evidenceID: UUID, to caseID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<EvidenceRecord> {
        guard let db = database else { return .unavailable(CaseUnavailable(reason: .keyMissing, intended: nil)) }
        do {
            let role = try require(.work, actor, caseID)
            guard let r = try db.query("SELECT case_id, collector FROM evidence WHERE id = ?;", [.text(evidenceID.uuidString)]).first else {
                return .unavailable(CaseUnavailable(reason: .recordMissing, intended: evidenceID.uuidString))
            }
            guard r.s(0) == nil, r.s(1) == actor.name else { return .unavailable(CaseUnavailable(reason: .notPermitted, intended: evidenceID.uuidString)) }
            try db.exec("BEGIN IMMEDIATE;")
            do {
                try db.exec("UPDATE evidence SET case_id = ? WHERE id = ? AND case_id IS NULL;", [.text(caseID.uuidString), .text(evidenceID.uuidString)])
                try custody(db, evidenceID, caseID, action: "assigned", actor: actor.name, role: role.rawValue, detail: "from the inbox to the case",
                            at: date, tz: Self.zone())
                try db.exec("COMMIT;")
            } catch { try? db.exec("ROLLBACK;"); throw error }
            return evidence(evidenceID, as: actor)
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: nil))
        }
    }

    /// Record something made FROM a source version (a scan's PDF, OCR text, a transcript), kept apart from what was received.
    func addDerivative(_ kind: String, from file: URL, of evidenceID: UUID, sourceVersionID: UUID, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<EvidenceDerivativeRecord> {
        guard let db = database else { return .unavailable(CaseUnavailable(reason: .keyMissing, intended: nil)) }
        do {
            guard let r = try db.query("SELECT case_id, collector FROM evidence WHERE id = ?;", [.text(evidenceID.uuidString)]).first else {
                return .unavailable(CaseUnavailable(reason: .recordMissing, intended: evidenceID.uuidString))
            }
            let caseID = r.s(0).flatMap(UUID.init(uuidString:))
            let role: CaseAccessRole
            if let caseID {
                role = try require(.work, actor, caseID)
                try requireOpenable(db, evidenceID, in: caseID, actor)
            } else {
                guard r.s(1) == actor.name else { return .unavailable(CaseUnavailable(reason: .notPermitted, intended: nil)) }
                role = .owner
            }
            guard try !db.query("SELECT 1 FROM source_versions WHERE id = ? AND evidence_id = ?;", [.text(sourceVersionID.uuidString), .text(evidenceID.uuidString)]).isEmpty else {
                return .unavailable(CaseUnavailable(reason: .recordMissing, intended: sourceVersionID.uuidString))
            }
            let (sha, size) = try Self.sha256(of: file)
            let id = UUID()
            let name = "\(id.uuidString.lowercased())-derived.kenc"
            _ = try encryptedObject(from: file, name: name)
            try db.exec("BEGIN IMMEDIATE;")
            do {
                try db.exec("INSERT INTO derivatives (id, evidence_id, source_version_id, kind, object_file, sha256, byte_size, created_at) VALUES (?,?,?,?,?,?,?,?);",
                            [.text(id.uuidString), .text(evidenceID.uuidString), .text(sourceVersionID.uuidString), .text(kind), .text(name), .text(sha),
                             .int(size), .real(date.timeIntervalSince1970)])
                try custody(db, evidenceID, caseID, action: "derived", actor: actor.name, role: role.rawValue,
                            detail: "\(kind) from source version \(sourceVersionID.uuidString.prefix(8).lowercased()); SHA-256 \(sha.prefix(12))", at: date, tz: Self.zone())
                try db.exec("COMMIT;")
            } catch { try? db.exec("ROLLBACK;"); try? FileManager.default.removeItem(at: objectsURL.appendingPathComponent(name)); throw error }
            return .available(EvidenceDerivativeRecord(id: id, sourceVersionID: sourceVersionID, kind: kind, sha256: sha))
        } catch let u as CaseUnavailable { return .unavailable(u) } catch {
            return .unavailable(CaseUnavailable(reason: .storeUnreadable, intended: nil))
        }
    }

    /// Decrypt each received part and compare it with the digest recorded at receipt. Returns the parts that differ.
    func verifyOriginal(_ evidenceID: UUID, as actor: CaseActor) -> CaseOutcome<[Int]> {
        guard case .available(let record) = evidence(evidenceID, as: actor) else {
            return .unavailable(evidence(evidenceID, as: actor).unavailable ?? CaseUnavailable(reason: .recordMissing, intended: nil))
        }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("case-verify-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: temp) }
        var bad: [Int] = []
        for p in record.parts {
            do {
                try decryptObject(p.objectFile, to: temp)
                if try Self.sha256(of: temp).0 != p.sha256 { bad.append(p.part) }
                try? FileManager.default.removeItem(at: temp)
            } catch { bad.append(p.part) }
        }
        return .available(bad)
    }

    // MARK: Scans (P0-01 page slots)

    /// A scan whose every camera page is staged once (P0-01) becomes one item: the pages as delivered by the document
    /// camera (processed — never called a raw camera original) are the received parts; the PDF made from them, when
    /// given, is a derivative of the first source version with its page count read back. An incomplete scan is refused
    /// ("n of m pages") and its draft kept.
    func admitScan(_ draft: CompanionDraft, from drafts: CompanionDraftStore, pdf: Data?, to caseID: UUID?, as actor: CaseActor,
                   collector: String, acquiredAt: Date, timeZone: String) throws -> CaseOutcome<EvidenceRecord> {
        let pages: [Data]
        do { pages = try drafts.verifiedPages(of: draft) } catch {
            return .unavailable(CaseUnavailable(reason: .interrupted, intended: draft.title))
        }
        if let pdf, Self.pdfPageCount(pdf) != pages.count {
            return .unavailable(CaseUnavailable(reason: .interrupted, intended: draft.title))
        }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("case-scan-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        var urls: [URL] = []
        for (i, data) in pages.enumerated() {
            let u = temp.appendingPathComponent(String(format: "page-%03d.jpg", i + 1))
            try data.write(to: u); urls.append(u)
        }
        let input = EvidenceInput(kind: .scan, title: draft.title, origin: "camera scan", collector: collector, acquiredAt: acquiredAt,
                                  timeZone: timeZone, rawCameraOriginal: false,
                                  captureNote: "pages as delivered by the document camera (processed); no raw camera original exists",
                                  parts: urls, pageCount: pages.count)
        let outcome = try admit(input, to: caseID, as: actor)
        guard case .available(let record) = outcome else { return outcome }
        if let pdf, let first = record.parts.first {
            let pdfURL = temp.appendingPathComponent("scan.pdf")
            try pdf.write(to: pdfURL)
            _ = addDerivative("scanPDF", from: pdfURL, of: record.id, sourceVersionID: first.sourceVersionID, as: actor)
        }
        try? drafts.remove(draft.id)
        return evidence(record.id, as: actor)
    }

    nonisolated static func pdfPageCount(_ data: Data) -> Int {
        #if canImport(PDFKit)
        return PDFDocument(data: data)?.pageCount ?? 0
        #else
        return 0
        #endif
    }
}
