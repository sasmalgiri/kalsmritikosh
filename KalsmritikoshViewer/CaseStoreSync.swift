//
//  CaseStoreSync.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S7 — continue a case safely between devices. The Mac is optional: a case moves
//  as a signed, encrypted package (SyncCore/CaseTransfer.swift) by any route the person chooses (Files, AirDrop, a USB
//  disk, the sync folder), to the same person's iPad or Mac, to a colleague who already holds a role in the case, or into
//  a backup for a replacement device.
//
//  On arrival everything is applied or nothing is: the sender's signature, the passphrase and every original's SHA-256
//  are checked and the originals stored before one transaction writes the rows; any failure refuses the whole package and
//  says why, and the receipt says so too, so a partial transfer is never invisible. Each row is a case event with a
//  unique operation ID: a row already here is counted as already present (no duplicate evidence, ever). The author of
//  every new row must have held a role allowing it at the time (the shared rule); a row that fails is kept aside, shown
//  and never applied. Two devices deciding the same thing differently while apart (a finding approved here and returned
//  there, the case closed on one and worked on the other, two revisions numbered alike) is a CONFLICT: both decisions are
//  kept, the conflict is shown, a report waits until a person chooses, and the choice travels to every copy.
//
//  Delivery is only what a signed receipt confirms. Pending changes are the case's events a device is not known to hold.
//  Taking a device off the list (lost, replaced) refuses its later packages here and on every copy that hears of it; it
//  cannot erase what is already on that device — the screen says so.
//

import Foundation
import CryptoKit
import os
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

// MARK: - Results

nonisolated enum CaseTransferRefusal: String, Sendable, Equatable {
    case notAPackage, newerVersion, badSignature, wrongPassphrase, damaged, objectMissing, objectChanged
    case revokedDevice, deviceKeyChanged, notForYou, notInCase, unknownColumns, storeFailed
    /// Release list A7 (2026-12-22): the device is locked, so complete file protection refused the protected copy. Not a
    /// fault of the package: nothing is recorded as refused, and opening it again after unlocking imports it.
    case deviceLocked
}

nonisolated struct CaseTransferSent: Sendable, Equatable {
    let packageID: UUID
    let folder: URL
    let cases: [UUID]
    let events: Int
    let objects: Int
    /// What a colleague's copy left out on purpose (restricted items and records), listed in the package too.
    var omitted: [CaseTransferOmission] = []
}

nonisolated struct CaseTransferReceived: Sendable, Equatable {
    let packageID: UUID?
    let receipt: CaseTransferReceipt?
    let refusal: CaseTransferRefusal?
    let detail: String
    let cases: [UUID]
    let applied: Int
    let duplicates: Int
    let held: Int
    let refused: Int
    let conflicts: Int
}

nonisolated struct CaseSyncSide: Sendable, Equatable, Identifiable {
    enum Origin: String, Sendable { case local, incoming }
    let op: String
    let origin: Origin
    let actor: String
    let at: Date?
    let value: String
    /// Kept aside (not in force) until a person chooses it.
    let held: Bool
    var id: String { op }
}

nonisolated struct CaseSyncConflict: Sendable, Equatable, Identifiable {
    let key: String
    let table: String
    let subject: String
    let sides: [CaseSyncSide]
    let openedAt: Date
    let resolvedSide: CaseSyncSide.Origin?
    let resolvedBy: String?
    let note: String?
    var id: String { key }
    var isOpen: Bool { resolvedSide == nil }
}

nonisolated struct CasePeerState: Sendable, Equatable, Identifiable {
    enum Kind: String, Sendable { case own, colleague }
    let deviceID: String
    let name: String
    let kind: Kind
    let person: String
    let fingerprint: String
    let revokedAt: Date?
    let revokedReason: String?
    let lastConfirmed: Date?
    /// This case's events that device is not known to hold (nil: it has never had this case).
    let pending: Int?
    var id: String { deviceID }
}

nonisolated struct CaseTransferRecord: Sendable, Equatable, Identifiable {
    let id: UUID
    let direction: String
    let purpose: String
    let person: String
    let status: String
    let detail: String
    let at: Date
    let receiptOutcome: String?
    let receiptReason: String?
}

nonisolated struct CaseContinuity: Sendable, Equatable {
    let device: SyncDeviceInfo
    let fingerprint: String
    let events: Int
    let peers: [CasePeerState]
    let transfers: [CaseTransferRecord]
    let conflicts: [CaseSyncConflict]
    let heldForRole: Int
    /// No copy of this case is confirmed anywhere else.
    var onlyOnThisDevice: Bool { !peers.contains { $0.lastConfirmed != nil && $0.revokedAt == nil } }
    var awaitingReceipt: [CaseTransferRecord] { transfers.filter { $0.direction == "sent" && $0.receiptOutcome == nil } }
    var openConflicts: [CaseSyncConflict] { conflicts.filter(\.isOpen) }
}

nonisolated struct CaseHeldRow: Sendable, Equatable { let table: String; let reason: String; let actor: String }

typealias CaseSyncRow = [String: SyncValue]

// MARK: - Rows ↔ case events

extension CaseStore {

    nonisolated static func syncValue(_ v: CaseSQL.Value) -> SyncValue {
        switch v {
        case .null: return .null
        case .int(let n): return .int(n)
        case .real(let r): return .real(r)
        case .text(let t): return .text(t)
        }
    }

    nonisolated static func sqlValue(_ v: SyncValue) -> CaseSQL.Value {
        switch v {
        case .null: return .null
        case .int(let n): return .int(n)
        case .real(let r): return .real(r)
        case .text(let t): return .text(t)
        }
    }

    nonisolated static func digest(_ r: CaseSyncRow, excluding: Set<String> = []) -> String {
        let kept = r.filter { !excluding.contains($0.key) }
        return SyncCrypto.sha256Hex((try? CaseTransferPackage.encoder().encode(kept)) ?? Data())
    }

    nonisolated static func time(_ r: CaseSyncRow, _ k: String?) -> Double? {
        guard let k else { return nil }
        switch r[k] { case .real(let v): return v; case .int(let v): return Double(v); default: return nil }
    }

    func columns(_ db: CaseSQL, _ table: String) throws -> [String] {
        try db.query("PRAGMA table_info(\(table));").compactMap { $0.s(1) }
    }

    func select(_ db: CaseSQL, _ table: String, _ filter: String, _ caseID: UUID) throws -> [CaseSyncRow] {
        let cols = try columns(db, table)
        let rows = try db.query("SELECT \(cols.joined(separator: ", ")) FROM \(table) WHERE \(filter) ORDER BY rowid;", [.text(caseID.uuidString)])
        return rows.map { r in
            var out: CaseSyncRow = [:]
            for (i, c) in cols.enumerated() { out[c] = Self.syncValue(r[i]) }
            return out
        }
    }

    /// The operation ID of a row (coverage records take their index's content as part of theirs).
    nonisolated static func op(_ spec: CaseSyncTable, _ r: CaseSyncRow) -> String {
        switch spec.identity {
        case .uuid(let col, _): return spec.name + ":" + (r[col]?.text ?? "")
        case .sequenced(let seq, _): return spec.name + ":" + digest(r, excluding: [seq])
        case .keyed, .member: return spec.name + ":" + digest(r)
        case .coverage: return spec.name + ":" + digest(r, excluding: ["index_revision"])
        }
    }

    /// Every row of a case as case events, in insertion order.
    func caseEvents(_ db: CaseSQL, _ caseID: UUID) throws -> [CaseTransferRow] {
        var out: [CaseTransferRow] = []
        for spec in CaseSyncTable.all {
            let rows = try select(db, spec.name, spec.filter, caseID)
            for r in rows { out.append(CaseTransferRow(op: Self.op(spec, r), table: spec.name, columns: r)) }
            if case .coverage = spec.identity {
                var indexDigest: [Int64: String] = [:]
                for r in rows { indexDigest[CaseSyncTable.n(r, "index_revision")] = Self.digest(r, excluding: ["index_revision"]) }
                for r in try select(db, "coverage_records", "case_id = ?", caseID) {
                    let parent = indexDigest[CaseSyncTable.n(r, "index_revision")] ?? ""
                    out.append(CaseTransferRow(op: "coverage_records:" + SyncCrypto.sha256Hex(Data((parent + Self.digest(r, excluding: ["index_revision"])).utf8)),
                                               table: "coverage_records", columns: r))
                }
            }
        }
        return out
    }

    /// The encrypted files a case's rows refer to, with the SHA-256 recorded for each.
    nonisolated static func objects(of rows: [CaseTransferRow]) -> [CaseTransferObject] {
        var seen = Set<String>()
        var out: [CaseTransferObject] = []
        for r in rows {
            guard let spec = CaseSyncTable.named(r.table), let (fileCol, shaCol) = spec.object,
                  let file = r.columns[fileCol]?.text, let sha = r.columns[shaCol]?.text, !file.isEmpty, seen.insert(file).inserted else { continue }
            out.append(CaseTransferObject(file: file, sha256: sha, byteSize: CaseSyncTable.n(r.columns, "byte_size"), included: true))
        }
        return out
    }
}

// MARK: - This device

extension CaseStore {

    func info(_ db: CaseSQL, _ k: String) throws -> String? {
        try db.query("SELECT v FROM store_info WHERE k = ?;", [.text(k)]).first?.s(0)
    }

    func setInfo(_ db: CaseSQL, _ k: String, _ v: String) throws {
        try db.exec("INSERT INTO store_info (k, v) VALUES (?, ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v;", [.text(k), .text(v)])
    }

    nonisolated static var platform: String {
        #if os(iOS)
        return "iOS"
        #else
        return "macOS"
        #endif
    }

    /// This store's device identity: an id and an Ed25519 key kept inside the encrypted store (made once).
    func deviceIdentity() throws -> (info: SyncDeviceInfo, key: Curve25519.Signing.PrivateKey) {
        let db = try ledger()
        if let id = try info(db, "device_id"), let raw = try info(db, "device_key").flatMap({ Data(base64Encoded: $0) }),
           let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) {
            let name = try info(db, "device_name") ?? Self.platform
            return (SyncDeviceInfo(id: id, name: name, publicKey: key.publicKey.rawRepresentation.base64EncodedString(), platform: Self.platform), key)
        }
        let key = Curve25519.Signing.PrivateKey()
        let id = UUID().uuidString.lowercased()
        try setInfo(db, "device_id", id)
        try setInfo(db, "device_key", key.rawRepresentation.base64EncodedString())
        if try info(db, "device_name") == nil { try setInfo(db, "device_name", Self.platform) }
        return try deviceIdentity()
    }

    /// The name other devices see for this one (the person chooses it; nothing is read from the system).
    func setDeviceName(_ name: String) -> CaseOutcome<Void> {
        outcome(name) {
            let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !n.isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "name") }
            _ = try deviceIdentity()
            try setInfo(try ledger(), "device_name", n)
        }
    }

    nonisolated static func fingerprint(_ publicKey: String) -> String {
        let raw = Data(base64Encoded: publicKey) ?? Data()
        return CompanionPackage.grouped(String(SyncCrypto.sha256Hex(raw).prefix(16)))
    }
}

// MARK: - Sending

extension CaseStore {

    /// Send one case to the same person's other device (read access is enough: it is their own copy) or to a colleague who
    /// already holds a role that lets them open the case (managing the case is needed to share it). The package goes to
    /// `folder` (a new `.kcase` folder); the passphrase is the person's, never kept. A colleague's copy leaves restricted
    /// items out (listed as left out) unless `including` names them and the colleague may open them
    /// (CaseStoreRestricted.colleagueCopy); the person's own devices and backups keep everything.
    func sendCase(_ caseID: UUID, purpose: CaseTransferPurpose, colleague: String? = nil, including: Set<UUID> = [], passphrase: String,
                  to folder: URL, as actor: CaseActor, rounds: Int = SyncCrypto.defaultRounds, at date: Date = Date()) -> CaseOutcome<CaseTransferSent> {
        outcome(caseID.uuidString) {
            let db = try ledger()
            var audience = actor.name
            var audienceRole: String?
            let role: CaseAccessRole
            switch purpose {
            case .ownDevice, .backup:
                role = try require(.read, actor, caseID)
            case .colleague:
                role = try require(.read, actor, caseID)
                let name = (colleague ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, name != actor.name else { throw CaseUnavailable(reason: .incomplete, intended: "colleague") }
                // A contributor sees only what is asked of them, never the case: they get the request letter instead.
                guard let theirs = try self.role(of: CaseActor(name: name), in: caseID), theirs.operations.contains(.read) else {
                    throw CaseUnavailable(reason: .notPermitted, intended: name)
                }
                // Sharing is for someone who manages the case — or returning work to someone who does.
                guard role.operations.contains(.administer) || theirs.operations.contains(.administer) else {
                    throw CaseUnavailable(reason: .notPermitted, intended: name)
                }
                audience = name; audienceRole = theirs.rawValue
            }
            guard !passphrase.isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "passphrase") }
            var detail = audience
            if purpose == .colleague {
                // Checked before anything is written: an item included on purpose for someone who may not open it refuses the send.
                let left = try colleagueCopy(db, caseID, try caseEvents(db, caseID), audience: CaseActor(name: audience), sender: actor, including: including).omissions
                let items = left.filter { $0.kind == .evidence }.count
                if !left.isEmpty { detail += "; left out \(items) restricted item(s), \(left.count - items) restricted record(s)" }
                if !including.isEmpty { detail += "; included on purpose \(including.count) restricted item(s)" }
            }
            try transaction(db) {
                try log(db, caseID, purpose == .colleague ? "sharedWithColleague" : "sentToDevice", actor, role, detail, date)
            }
            return try writePackage([caseID], purpose: purpose, audience: audience, audienceRole: audienceRole, passphrase: passphrase,
                                    folder: folder, actor: actor, including: including, rounds: rounds, date: date)
        }
    }

    /// A backup of every case this person may open, for a restore on a replacement device (with the same passphrase).
    /// The safe inbox (items not yet in a case) is not included — the screen says so.
    func backup(passphrase: String, to folder: URL, as actor: CaseActor, rounds: Int = SyncCrypto.defaultRounds, at date: Date = Date()) -> CaseOutcome<CaseTransferSent> {
        outcome("backup") {
            guard !passphrase.isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "passphrase") }
            let ids = try ledger().query("SELECT DISTINCT case_id FROM case_members WHERE actor = ? ORDER BY case_id;", [.text(actor.name)])
                .compactMap { $0.s(0).flatMap(UUID.init(uuidString:)) }
            guard !ids.isEmpty else { throw CaseUnavailable(reason: .caseMissing, intended: "backup") }
            return try writePackage(ids, purpose: .backup, audience: actor.name, audienceRole: nil, passphrase: passphrase,
                                    folder: folder, actor: actor, rounds: rounds, date: date)
        }
    }

    private func writePackage(_ ids: [UUID], purpose: CaseTransferPurpose, audience: String, audienceRole: String?, passphrase: String,
                              folder: URL, actor: CaseActor, including: Set<UUID> = [], rounds: Int, date: Date) throws -> CaseTransferSent {
        let db = try ledger()
        guard let fileKey = filesKey else { throw CaseUnavailable(reason: .keyMissing, intended: nil) }
        guard !FileManager.default.fileExists(atPath: folder.path) else { throw CaseUnavailable(reason: .incomplete, intended: folder.lastPathComponent) }
        let me = try deviceIdentity()
        var cases: [CaseTransferCase] = []
        for id in ids {
            var rows = try caseEvents(db, id)
            var omissions: [CaseTransferOmission]?
            if purpose == .colleague {
                let copy = try colleagueCopy(db, id, rows, audience: CaseActor(name: audience), sender: actor, including: including)
                rows = copy.rows; omissions = copy.omissions
            }
            let title = try db.query("SELECT title FROM case_revisions WHERE case_id = ? ORDER BY revision DESC LIMIT 1;", [.text(id.uuidString)]).first?.s(0) ?? ""
            cases.append(CaseTransferCase(caseID: id, title: title, rows: rows, objects: Self.objects(of: rows), omissions: omissions))
        }
        let revoked = try db.query("SELECT device_id, name, revoked_at, revoked_reason FROM sync_peers WHERE revoked_at IS NOT NULL AND kind = 'own';").map {
            CaseTransferRevokedDevice(deviceID: $0.s(0) ?? "", name: $0.s(1) ?? "", revokedAt: $0.date(2) ?? date, reason: $0.s(3) ?? "")
        }
        let manifest = CaseTransferManifest(packageID: UUID(), purpose: purpose, audience: audience, audienceRole: audienceRole,
                                            senderDevice: me.info.id, sentBy: actor.name, createdAt: date, cases: cases,
                                            revokedDevices: purpose == .colleague ? [] : revoked)
        let objectsDir = objectsURL
        do {
            try CaseTransferPackage.write(manifest, sender: me.info, signingKey: me.key, passphrase: passphrase, rounds: rounds, to: folder) { file, url in
                try CompanionPackage.decryptFile(objectsDir.appendingPathComponent(file), to: url, key: fileKey)
            }
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw CaseUnavailable(reason: .storeUnreadable, intended: folder.lastPathComponent)
        }
        let events = cases.reduce(0) { $0 + $1.rows.count }
        try transaction(db) {
            try db.exec("""
                INSERT INTO sync_packages (id, direction, peer_device, purpose, person, actor, status, detail, applied, duplicates, held, refused, at)
                VALUES (?, 'sent', NULL, ?, ?, ?, 'sent', ?, ?, 0, 0, 0, ?);
                """, [.text(manifest.packageID.uuidString), .text(purpose.rawValue), .text(audience), .text(actor.name),
                      .text(audienceRole ?? ""), .int(Int64(events)), .real(date.timeIntervalSince1970)])
            for c in cases { try recordOps(db, manifest.packageID, c) }
        }
        return CaseTransferSent(packageID: manifest.packageID, folder: folder, cases: ids, events: events, objects: cases.reduce(0) { $0 + $1.objects.count },
                                omitted: cases.flatMap { $0.omissions ?? [] })
    }

    private func recordOps(_ db: CaseSQL, _ packageID: UUID, _ c: CaseTransferCase) throws {
        try db.exec("INSERT OR IGNORE INTO sync_package_cases (package_id, case_id) VALUES (?, ?);", [.text(packageID.uuidString), .text(c.caseID.uuidString)])
        for r in c.rows {
            try db.exec("INSERT OR IGNORE INTO sync_package_ops (package_id, case_id, op) VALUES (?, ?, ?);",
                        [.text(packageID.uuidString), .text(c.caseID.uuidString), .text(r.op)])
        }
    }

    /// The receiver's signed receipt, read and checked: only now are the package's events "delivered" to that device.
    func acceptReceipt(_ url: URL, at date: Date = Date()) -> CaseOutcome<CaseTransferReceipt> {
        outcome(url.lastPathComponent) {
            let db = try ledger()
            guard let receipt = try? CaseTransferPackage.readReceipt(url) else { throw CaseUnavailable(reason: .storeUnreadable, intended: url.lastPathComponent) }
            let me = try deviceIdentity()
            guard receipt.senderDevice == me.info.id,
                  let sent = try db.query("SELECT purpose, person FROM sync_packages WHERE id = ? AND direction = 'sent';", [.text(receipt.packageID.uuidString)]).first else {
                throw CaseUnavailable(reason: .recordMissing, intended: receipt.packageID.uuidString)
            }
            let kind: CasePeerState.Kind = sent.s(0) == CaseTransferPurpose.colleague.rawValue ? .colleague : .own
            try transaction(db) {
                try notePeer(db, receipt.receiver, kind: kind, person: sent.s(1) ?? "", date)
                try db.exec("UPDATE sync_packages SET peer_device = ? WHERE id = ?;", [.text(receipt.receiver.id), .text(receipt.packageID.uuidString)])
                try db.exec("""
                    INSERT OR IGNORE INTO sync_receipts (package_id, receiver_device, outcome, applied, duplicates, held, refused, reason, receipt_at, recorded_at)
                    VALUES (?,?,?,?,?,?,?,?,?,?);
                    """, [.text(receipt.packageID.uuidString), .text(receipt.receiver.id), .text(receipt.outcome.rawValue), .int(Int64(receipt.applied)),
                          .int(Int64(receipt.duplicates)), .int(Int64(receipt.held)), .int(Int64(receipt.refused)),
                          receipt.reason.map { .text($0) } ?? .null, .real(receipt.at.timeIntervalSince1970), .real(date.timeIntervalSince1970)])
            }
            return receipt
        }
    }

    /// A device met through a package or a receipt. A known device that shows another key is refused elsewhere.
    func notePeer(_ db: CaseSQL, _ d: SyncDeviceInfo, kind: CasePeerState.Kind, person: String, _ date: Date) throws {
        try db.exec("""
            INSERT INTO sync_peers (device_id, name, public_key, platform, kind, person, first_seen) VALUES (?,?,?,?,?,?,?)
            ON CONFLICT(device_id) DO UPDATE SET name = excluded.name, public_key = CASE WHEN sync_peers.public_key = '' THEN excluded.public_key ELSE sync_peers.public_key END;
            """, [.text(d.id), .text(d.name), .text(d.publicKey), .text(d.platform), .text(kind.rawValue), .text(person), .real(date.timeIntervalSince1970)])
    }
}

// MARK: - Receiving

extension CaseStore {

    private func refusal(_ r: CaseTransferRefusal, _ detail: String, header: CaseTransferHeader?, actor: CaseActor, _ date: Date) -> CaseTransferReceived {
        var receipt: CaseTransferReceipt?
        if let h = header, let db = database, let me = try? deviceIdentity() {
            try? db.exec("""
                INSERT OR IGNORE INTO sync_packages (id, direction, peer_device, purpose, person, actor, status, detail, applied, duplicates, held, refused, at)
                VALUES (?, 'received', ?, ?, ?, ?, 'refused', ?, 0, 0, 0, 0, ?);
                """, [.text(h.packageID.uuidString), .text(h.sender.id), .text(h.purpose.rawValue), .text(actor.name), .text(actor.name),
                      .text(r.rawValue + (detail.isEmpty ? "" : ": " + detail)), .real(date.timeIntervalSince1970)])
            let r0 = CaseTransferReceipt(packageID: h.packageID, senderDevice: h.sender.id, receiver: me.info, outcome: .refused, applied: 0,
                                         duplicates: 0, held: 0, refused: 0, reason: r.rawValue, at: date)
            receipt = try? CaseTransferPackage.sign(r0, with: me.key)
        }
        return CaseTransferReceived(packageID: header?.packageID, receipt: receipt, refusal: r, detail: detail, cases: [], applied: 0, duplicates: 0,
                                    held: 0, refused: 0, conflicts: 0)
    }

    /// Receive a package: everything or nothing, with a signed receipt either way.
    func receive(_ folder: URL, passphrase: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<CaseTransferReceived> {
        guard let db = database, state == .ready, let fileKey = filesKey else {
            return .unavailable(CaseUnavailable(reason: .keyMissing, intended: folder.lastPathComponent))
        }
        let header: CaseTransferHeader
        do { header = try CaseTransferPackage.header(at: folder) } catch CaseTransferError.unsupportedVersion(let v) {
            return .available(refusal(.newerVersion, String(v), header: nil, actor: actor, date))
        } catch { return .available(refusal(.notAPackage, "", header: nil, actor: actor, date)) }
        // A device taken off the list (lost or replaced) is refused before anything is opened.
        if let peer = try? db.query("SELECT public_key, revoked_at FROM sync_peers WHERE device_id = ?;", [.text(header.sender.id)]).first {
            if peer.date(1) != nil { return .available(refusal(.revokedDevice, header.sender.name, header: header, actor: actor, date)) }
            if let known = peer.s(0), !known.isEmpty, known != header.sender.publicKey {
                return .available(refusal(.deviceKeyChanged, header.sender.name, header: header, actor: actor, date))
            }
        }
        let opened: (header: CaseTransferHeader, manifest: CaseTransferManifest, key: SymmetricKey)
        do { opened = try CaseTransferPackage.open(folder, passphrase: passphrase) } catch let e as CaseTransferError {
            switch e {
            case .badSignature: return .available(refusal(.badSignature, "", header: header, actor: actor, date))
            case .wrongPassphrase: return .available(refusal(.wrongPassphrase, "", header: header, actor: actor, date))
            default: return .available(refusal(.damaged, "", header: header, actor: actor, date))
            }
        } catch { return .available(refusal(.damaged, "", header: header, actor: actor, date)) }
        let m = opened.manifest
        if (try? db.query("SELECT 1 FROM sync_packages WHERE id = ? AND direction = 'received' AND status = 'applied';", [.text(m.packageID.uuidString)]).isEmpty) == false {
            // Delivered twice: nothing new; the same answer again.
            return .available(repeatedDelivery(m, actor: actor, date))
        }
        // Who it is for: a colleague's copy only for that colleague; the person's own copies and backups only for them.
        let intended = m.purpose == .colleague ? m.audience : m.sentBy
        guard intended == actor.name else { return .available(refusal(.notForYou, intended, header: header, actor: actor, date)) }
        // Every table and column must be known here (a newer device's would otherwise be dropped without a word).
        let tables = Set(CaseSyncTable.all.map(\.name) + ["coverage_records"])
        for c in m.cases {
            for r in c.rows {
                guard tables.contains(r.table) else { return .available(refusal(.unknownColumns, r.table, header: header, actor: actor, date)) }
                guard let cols = try? Set(columns(db, r.table)), !cols.isEmpty, Set(r.columns.keys).isSubset(of: cols) else {
                    return .available(refusal(.unknownColumns, r.table, header: header, actor: actor, date))
                }
            }
        }
        // Originals first: every file a row needs is here already or carried and matches its SHA-256 — or nothing is applied.
        let fm = FileManager.default
        var staged: [(URL, URL)] = []
        defer { for (s, _) in staged { try? fm.removeItem(at: s) } }
        for c in m.cases {
            for o in c.objects {
                let target = objectsURL.appendingPathComponent(o.file)
                if fm.fileExists(atPath: target.path) { continue }
                guard o.included else { return .available(refusal(.objectMissing, o.file, header: header, actor: actor, date)) }
                let plain = stagingURL.appendingPathComponent(o.file + ".transfer-plain")
                let enc = stagingURL.appendingPathComponent(o.file + ".transfer")
                do {
                    try CaseTransferPackage.extract(o, from: folder, key: opened.key, to: plain)
                    try CompanionPackage.encryptFile(plain, to: enc, key: fileKey)
                    try? fm.removeItem(at: plain)
                    staged.append((enc, target))
                } catch CaseTransferError.objectMissing(let f) {
                    try? fm.removeItem(at: plain)
                    return .available(refusal(.objectMissing, f, header: header, actor: actor, date))
                } catch let error where error as? CaseTransferError == .deviceLocked
                                        || (!(error is CaseTransferError) && CompanionPackage.completeProtectionRefusedNow()) {
                    try? fm.removeItem(at: plain)
                    Logger(subsystem: "ecosanskritiinnovation.Kalsmritikosh", category: "fileProtection").error("Case package not imported: the device is locked (protected copy refused)")
                    return .available(CaseTransferReceived(packageID: header.packageID, receipt: nil, refusal: .deviceLocked, detail: o.file,
                                                           cases: [], applied: 0, duplicates: 0, held: 0, refused: 0, conflicts: 0))
                } catch {
                    try? fm.removeItem(at: plain)
                    return .available(refusal(.objectChanged, o.file, header: header, actor: actor, date))
                }
            }
        }
        for (s, t) in staged where !fm.fileExists(atPath: t.path) {
            do { try fm.moveItem(at: s, to: t) } catch { return .available(refusal(.storeFailed, t.lastPathComponent, header: header, actor: actor, date)) }
        }
        if CaseStoreFaults.hit(.transferAfterObjects) { return .unavailable(CaseUnavailable(reason: .interrupted, intended: "transfer")) }
        // Then the rows, in one transaction.
        var totals = (applied: 0, duplicates: 0, held: 0, refused: 0, conflicts: 0)
        do {
            try db.exec("BEGIN IMMEDIATE;")
            do {
                try db.exec("""
                    INSERT INTO sync_packages (id, direction, peer_device, purpose, person, actor, status, detail, applied, duplicates, held, refused, at)
                    VALUES (?, 'received', ?, ?, ?, ?, 'applied', '', 0, 0, 0, 0, ?)
                    ON CONFLICT(id) DO UPDATE SET status = 'applied', detail = '';
                    """, [.text(m.packageID.uuidString), .text(opened.header.sender.id), .text(m.purpose.rawValue), .text(m.sentBy), .text(actor.name),
                          .real(date.timeIntervalSince1970)])
                for c in m.cases {
                    let r = try apply(db, c, packageID: m.packageID, receiver: actor, date)
                    totals.applied += r.applied; totals.duplicates += r.duplicates; totals.held += r.held
                    totals.refused += r.refused; totals.conflicts += r.conflicts
                    try recordOps(db, m.packageID, c)
                }
                let kind: CasePeerState.Kind = m.purpose == .colleague ? .colleague : .own
                try notePeer(db, opened.header.sender, kind: kind, person: m.sentBy, date)
                if m.purpose != .colleague {
                    for d in m.revokedDevices {
                        try db.exec("""
                            INSERT INTO sync_peers (device_id, name, public_key, platform, kind, person, first_seen, revoked_at, revoked_reason)
                            VALUES (?, ?, '', '', 'own', ?, ?, ?, ?)
                            ON CONFLICT(device_id) DO UPDATE SET revoked_at = COALESCE(sync_peers.revoked_at, excluded.revoked_at),
                                revoked_reason = COALESCE(sync_peers.revoked_reason, excluded.revoked_reason);
                            """, [.text(d.deviceID), .text(d.name), .text(m.sentBy), .real(date.timeIntervalSince1970),
                                  .real(d.revokedAt.timeIntervalSince1970), .text(d.reason)])
                    }
                }
                try db.exec("UPDATE sync_packages SET applied = ?, duplicates = ?, held = ?, refused = ? WHERE id = ?;",
                            [.int(Int64(totals.applied)), .int(Int64(totals.duplicates)), .int(Int64(totals.held)), .int(Int64(totals.refused)),
                             .text(m.packageID.uuidString)])
                try db.exec("COMMIT;")
            } catch { try? db.exec("ROLLBACK;"); throw error }
        } catch let u as CaseUnavailable where u.reason == .notPermitted {
            return .available(refusal(.notInCase, u.intended ?? "", header: header, actor: actor, date))
        } catch {
            return .available(refusal(.damaged, (error as? CaseUnavailable)?.intended ?? "", header: header, actor: actor, date))
        }
        let me = try? deviceIdentity()
        let receipt = me.flatMap { me in
            try? CaseTransferPackage.sign(CaseTransferReceipt(packageID: m.packageID, senderDevice: m.senderDevice, receiver: me.info, outcome: .applied,
                                                              applied: totals.applied, duplicates: totals.duplicates, held: totals.held,
                                                              refused: totals.refused, reason: nil, at: date), with: me.key)
        }
        return .available(CaseTransferReceived(packageID: m.packageID, receipt: receipt, refusal: nil, detail: "", cases: m.cases.map(\.caseID),
                                               applied: totals.applied, duplicates: totals.duplicates, held: totals.held, refused: totals.refused,
                                               conflicts: totals.conflicts))
    }

    private func repeatedDelivery(_ m: CaseTransferManifest, actor: CaseActor, _ date: Date) -> CaseTransferReceived {
        let total = m.cases.reduce(0) { $0 + $1.rows.count }
        let me = try? deviceIdentity()
        let receipt = me.flatMap { me in
            try? CaseTransferPackage.sign(CaseTransferReceipt(packageID: m.packageID, senderDevice: m.senderDevice, receiver: me.info, outcome: .applied,
                                                              applied: 0, duplicates: total, held: 0, refused: 0, reason: nil, at: date), with: me.key)
        }
        return CaseTransferReceived(packageID: m.packageID, receipt: receipt, refusal: nil, detail: "", cases: m.cases.map(\.caseID), applied: 0,
                                    duplicates: total, held: 0, refused: 0, conflicts: 0)
    }

    /// The receipt for a package received earlier (to send it again).
    func receipt(for packageID: UUID, at date: Date = Date()) -> CaseOutcome<CaseTransferReceipt> {
        outcome(packageID.uuidString) {
            let db = try ledger()
            guard let r = try db.query("SELECT peer_device, status, detail, applied, duplicates, held, refused FROM sync_packages WHERE id = ? AND direction = 'received';",
                                       [.text(packageID.uuidString)]).first else { throw CaseUnavailable(reason: .recordMissing, intended: packageID.uuidString) }
            let me = try deviceIdentity()
            let applied = r.s(1) == "applied"
            let reason = applied ? nil : r.s(2).map { String($0.split(separator: ":").first ?? "") }
            let receipt = CaseTransferReceipt(packageID: packageID, senderDevice: r.s(0) ?? "", receiver: me.info, outcome: applied ? .applied : .refused,
                                              applied: r.i(3) ?? 0, duplicates: r.i(4) ?? 0, held: r.i(5) ?? 0, refused: r.i(6) ?? 0, reason: reason, at: date)
            return try CaseTransferPackage.sign(receipt, with: me.key)
        }
    }
}

// MARK: - Applying one case's events

extension CaseStore {

    /// Who held which role when: grants (rows and recorded grants) and recorded removals, from both sides.
    nonisolated struct RoleTimeline: Sendable {
        var grants: [(name: String, role: CaseAccessRole, at: Double)] = []
        var revokes: [(name: String, role: CaseAccessRole, at: Double)] = []

        static func parse(_ detail: String) -> (String, CaseAccessRole)? {
            guard let r = detail.range(of: ": ", options: .backwards), let role = CaseAccessRole(rawValue: String(detail[r.upperBound...])) else { return nil }
            return (String(detail[..<r.lowerBound]), role)
        }

        init(_ rows: [CaseTransferRow]) {
            for r in rows {
                let c = r.columns
                if r.table == "case_members", let role = CaseAccessRole(rawValue: CaseSyncTable.t(c, "role")) {
                    grants.append((CaseSyncTable.t(c, "actor"), role, CaseStore.time(c, "granted_at") ?? 0))
                } else if r.table == "case_events", let at = CaseStore.time(c, "at"), let (name, role) = Self.parse(CaseSyncTable.t(c, "detail")) {
                    if CaseSyncTable.t(c, "action") == "roleGranted" { grants.append((name, role, at)) }
                    if CaseSyncTable.t(c, "action") == "roleRevoked" { revokes.append((name, role, at)) }
                }
            }
        }

        /// Held `role` at time `t`: granted at or before it, and not taken away since that grant.
        func held(_ name: String, _ role: CaseAccessRole, at t: Double) -> Bool {
            grants.contains { g in
                g.name == name && g.role == role && g.at <= t && !revokes.contains { $0.name == name && $0.role == role && $0.at > g.at && $0.at <= t }
            }
        }

        func permitted(_ name: String, _ op: CaseAccessOperation, at t: Double) -> Bool {
            CaseAccessRole.allCases.contains { $0.operations.contains(op) && held(name, $0, at: t) }
        }

        func revokedAfter(_ name: String, _ role: CaseAccessRole, grantedAt g: Double) -> Bool {
            revokes.contains { $0.name == name && $0.role == role && $0.at >= g }
        }
    }

    nonisolated static let parentColumns = ["evidence_id", "request_id", "conflict_id", "enquiry_id", "finding_id", "flag_id", "citation_id", "owner_id"]

    /// The held marker of a keyed row ("finding_id/r2"), so the work that cites that revision waits with it.
    nonisolated static func revisionMarker(_ r: CaseSyncRow) -> String? {
        if r["finding_id"] != nil, r["revision"] != nil { return CaseSyncTable.t(r, "finding_id") + "/r" + String(CaseSyncTable.n(r, "revision")) }
        if CaseSyncTable.t(r, "owner_kind") == "finding" { return CaseSyncTable.t(r, "owner_id") + "/r" + String(CaseSyncTable.n(r, "owner_revision")) }
        return nil
    }

    nonisolated static func conflictKey(_ table: String, _ subject: String, _ ops: [String]) -> String {
        String(SyncCrypto.sha256Hex(Data((table + "|" + subject + "|" + ops.sorted().joined(separator: ",")).utf8)).prefix(32))
    }

    struct Applied { var applied = 0, duplicates = 0, held = 0, refused = 0, conflicts = 0 }

    func apply(_ db: CaseSQL, _ c: CaseTransferCase, packageID: UUID, receiver: CaseActor, _ date: Date) throws -> Applied {
        var result = Applied()
        let localRows = try caseEvents(db, c.caseID)
        let localOps = Set(localRows.map(\.op))
        let incomingOps = Set(c.rows.map(\.op))
        let timeline = RoleTimeline(localRows + c.rows)
        guard CaseAccessRole.allCases.contains(where: { $0.operations.contains(.read) && timeline.held(receiver.name, $0, at: date.timeIntervalSince1970) }) else {
            throw CaseUnavailable(reason: .notPermitted, intended: c.title)
        }
        let createdAt = c.rows.first { $0.table == "cases" }.flatMap { Self.time($0.columns, "created_at") }
            ?? localRows.first { $0.table == "cases" }.flatMap { Self.time($0.columns, "created_at") } ?? 0
        var heldIDs = Set<String>()
        var heldMarkers = Set<String>()
        var appliedOps = Set<String>()
        let fresh = c.rows.filter { !localOps.contains($0.op) }
        result.duplicates = c.rows.count - fresh.count

        func hold(_ r: CaseTransferRow, _ reason: String, key: String?) throws {
            try db.exec("INSERT OR IGNORE INTO sync_held (op, case_id, package_id, tbl, row_json, reason, conflict_key, at) VALUES (?,?,?,?,?,?,?,?);",
                        [.text(r.op), .text(c.caseID.uuidString), .text(packageID.uuidString), .text(r.table),
                         .text(String(decoding: (try? CaseTransferPackage.encoder().encode(r.columns)) ?? Data(), as: UTF8.self)),
                         .text(reason), key.map { .text($0) } ?? .null, .real(date.timeIntervalSince1970)])
            for col in ["id", "flag_id"] { if let v = r.columns[col]?.text { heldIDs.insert(v) } }
            if let mk = Self.revisionMarker(r.columns), r.table == "finding_revisions" { heldMarkers.insert(mk) }
            if reason == "role" { result.refused += 1 } else { result.held += 1 }
        }

        func openConflict(_ table: String, _ subject: String, local: [String], incoming: [String]) throws -> String {
            let key = Self.conflictKey(table, subject, local + incoming)
            let existing = try db.query("SELECT 1 FROM sync_conflicts WHERE case_id = ? AND conflict_key = ?;", [.text(c.caseID.uuidString), .text(key)])
            if existing.isEmpty {
                try db.exec("""
                    INSERT INTO sync_conflicts (case_id, conflict_key, package_id, tbl, subject, local_ops, incoming_ops, opened_at) VALUES (?,?,?,?,?,?,?,?);
                    """, [.text(c.caseID.uuidString), .text(key), .text(packageID.uuidString), .text(table), .text(subject),
                          .text(Self.encode(local.sorted())), .text(Self.encode(incoming.sorted())), .real(date.timeIntervalSince1970)])
                // One already settled elsewhere (its resolution is here) is recorded, not counted as new.
                let settled = try db.query("SELECT 1 FROM case_sync_resolutions WHERE case_id = ? AND conflict_key = ?;", [.text(c.caseID.uuidString), .text(key)])
                if settled.isEmpty { result.conflicts += 1 }
            }
            return key
        }

        let coverageRecords = fresh.filter { $0.table == "coverage_records" }
        for spec in CaseSyncTable.all {
            for r in fresh where r.table == spec.name {
                let cols = r.columns
                // Work that depends on something kept aside waits with it.
                if Self.parentColumns.contains(where: { cols[$0]?.text.map(heldIDs.contains) == true })
                    || Self.revisionMarker(cols).map(heldMarkers.contains) == true {
                    try hold(r, "dependent", key: nil); continue
                }
                // The author held a role that allowed it, at the time.
                if let actorCol = spec.actor, let at = Self.time(cols, spec.time) {
                    let needed: CaseAccessOperation?
                    if spec.name == "case_sync_resolutions" { needed = CaseSyncTable.named(CaseSyncTable.t(cols, "tbl"))?.operation(cols) }
                    else if spec.name == "case_revisions", CaseSyncTable.n(cols, "revision") == 1 { needed = nil }
                    else if spec.name == "case_members", at == createdAt { needed = nil }
                    else { needed = spec.operation(cols) }
                    if let needed, !timeline.permitted(CaseSyncTable.t(cols, actorCol), needed, at: at) {
                        try hold(r, "role", key: nil); continue
                    }
                }
                switch spec.identity {
                case .keyed(let keyCols):
                    let whereSQL = keyCols.map { "\($0) = ?" }.joined(separator: " AND ")
                    let local = try db.query("SELECT 1 FROM \(spec.name) WHERE \(whereSQL);", keyCols.map { Self.sqlValue(cols[$0] ?? .null) })
                    if !local.isEmpty {
                        let subject = keyCols.map { CaseSyncTable.t(cols, $0).isEmpty ? String(CaseSyncTable.n(cols, $0)) : CaseSyncTable.t(cols, $0) }.joined(separator: "/")
                        let localOp = localRows.first { l in l.table == spec.name && keyCols.allSatisfy { l.columns[$0] == cols[$0] } }?.op ?? ""
                        let key = try openConflict(spec.name, subject, local: [localOp], incoming: [r.op])
                        try hold(r, "competing", key: key); continue
                    }
                    try insertRow(db, spec.name, cols)
                case .uuid(_, let seq):
                    var row = cols
                    if let (seqCol, scope) = seq { row[seqCol] = .int(try freeSeq(db, spec.name, seqCol, scope, row)) }
                    try insertRow(db, spec.name, row)
                    if spec.name == "case_events", CaseSyncTable.t(cols, "action") == "roleRevoked",
                       let (name, role) = RoleTimeline.parse(CaseSyncTable.t(cols, "detail")) {
                        let owners = try members(db, c.caseID).filter { $0.role == .owner }.count
                        if role != .owner || owners > 1 {
                            try db.exec("DELETE FROM case_members WHERE case_id = ? AND actor = ? AND role = ? AND granted_at <= ?;",
                                        [.text(c.caseID.uuidString), .text(name), .text(role.rawValue), .real(Self.time(cols, "at") ?? 0)])
                        }
                    }
                case .sequenced(let seqCol, let scope):
                    var row = cols
                    row[seqCol] = .int(try freeSeq(db, spec.name, seqCol, scope, row))
                    try insertRow(db, spec.name, row)
                case .member:
                    let name = CaseSyncTable.t(cols, "actor")
                    guard let role = CaseAccessRole(rawValue: CaseSyncTable.t(cols, "role")) else { continue }
                    if timeline.revokedAfter(name, role, grantedAt: Self.time(cols, "granted_at") ?? 0) { result.duplicates += 1; continue }
                    try db.exec("""
                        INSERT OR IGNORE INTO case_members (case_id, actor, role, granted_at, granted_by) VALUES (?,?,?,?,?);
                        """, [.text(c.caseID.uuidString), .text(name), .text(role.rawValue), Self.sqlValue(cols["granted_at"] ?? .null),
                              Self.sqlValue(cols["granted_by"] ?? .null)])
                case .coverage:
                    let next = (try db.query("SELECT COALESCE(MAX(index_revision), 0) FROM coverage_index WHERE case_id = ?;", [.text(c.caseID.uuidString)]).first?.i(0) ?? 0) + 1
                    let theirs = CaseSyncTable.n(cols, "index_revision")
                    var row = cols; row["index_revision"] = .int(Int64(next))
                    try insertRow(db, "coverage_index", row)
                    for rec in coverageRecords where CaseSyncTable.n(rec.columns, "index_revision") == theirs {
                        var rr = rec.columns; rr["index_revision"] = .int(Int64(next))
                        try insertRow(db, "coverage_records", rr)
                        appliedOps.insert(rec.op); result.applied += 1
                    }
                }
                appliedOps.insert(r.op)
                result.applied += 1
            }
        }
        // A coverage record whose index was already here is a duplicate.
        result.duplicates += coverageRecords.filter { !appliedOps.contains($0.op) }.count

        // Decisions taken on both devices while apart: both kept, the conflict opened.
        for spec in CaseSyncTable.all {
            guard let subjectOf = spec.subject else { continue }
            var localBy: [String: [String]] = [:], incomingBy: [String: [String]] = [:]
            for r in localRows where r.table == spec.name && !incomingOps.contains(r.op) {
                if let s = subjectOf(r.columns) { localBy[s, default: []].append(r.op) }
            }
            for r in fresh where r.table == spec.name && appliedOps.contains(r.op) {
                if let s = subjectOf(r.columns) { incomingBy[s, default: []].append(r.op) }
            }
            for (subject, incoming) in incomingBy {
                guard let local = localBy[subject], !local.isEmpty else { continue }
                _ = try openConflict(spec.name, subject, local: local, incoming: incoming)
            }
        }
        return result
    }

    /// The row's sequence number, or the next free one in its scope when that number is already taken here.
    private func freeSeq(_ db: CaseSQL, _ table: String, _ seqCol: String, _ scope: String, _ row: CaseSyncRow) throws -> Int64 {
        let mine = CaseSyncTable.n(row, seqCol)
        let scopeValue = Self.sqlValue(row[scope] ?? .null)
        let taken = try !db.query("SELECT 1 FROM \(table) WHERE \(scope) = ? AND \(seqCol) = ?;", [scopeValue, .int(mine)]).isEmpty
        guard taken else { return mine }
        return Int64((try db.query("SELECT COALESCE(MAX(\(seqCol)), 0) FROM \(table) WHERE \(scope) = ?;", [scopeValue]).first?.i(0) ?? 0) + 1)
    }

    private func insertRow(_ db: CaseSQL, _ table: String, _ row: CaseSyncRow) throws {
        let keys = row.keys.sorted()
        let marks = Array(repeating: "?", count: keys.count).joined(separator: ", ")
        try db.exec("INSERT INTO \(table) (\(keys.joined(separator: ", "))) VALUES (\(marks));", keys.map { Self.sqlValue(row[$0] ?? .null) })
    }
}

// MARK: - Conflicts, status, devices

extension CaseStore {

    func openSyncConflictCount(_ db: CaseSQL, _ caseID: UUID) throws -> Int {
        try db.query("""
            SELECT COUNT(*) FROM sync_conflicts c WHERE c.case_id = ?
            AND NOT EXISTS (SELECT 1 FROM case_sync_resolutions r WHERE r.case_id = c.case_id AND r.conflict_key = c.conflict_key);
            """, [.text(caseID.uuidString)]).first?.i(0) ?? 0
    }

    nonisolated static func sideValue(_ r: CaseSyncRow) -> String {
        for k in ["decision", "state", "stage", "holder", "value", "outcome", "title", "text", "status", "action", "question"] {
            if let v = r[k]?.text, !v.isEmpty { return v }
        }
        return ""
    }

    private func side(_ op: String, _ origin: CaseSyncSide.Origin, rows: [String: CaseTransferRow], held: [String: CaseSyncRow]) -> CaseSyncSide {
        let r = rows[op]?.columns ?? held[op] ?? [:]
        let actor = CaseSyncTable.t(r, "actor")
        return CaseSyncSide(op: op, origin: origin, actor: actor, at: Self.time(r, "at").map { Date(timeIntervalSince1970: $0) },
                            value: Self.sideValue(r), held: rows[op] == nil)
    }

    func syncConflicts(_ db: CaseSQL, _ caseID: UUID) throws -> [CaseSyncConflict] {
        let rows = Dictionary(try caseEvents(db, caseID).map { ($0.op, $0) }, uniquingKeysWith: { a, _ in a })
        var held: [String: CaseSyncRow] = [:]
        for h in try db.query("SELECT op, row_json FROM sync_held WHERE case_id = ?;", [.text(caseID.uuidString)]) {
            if let op = h.s(0), let json = h.s(1), let r = try? JSONDecoder().decode(CaseSyncRow.self, from: Data(json.utf8)) { held[op] = r }
        }
        return try db.query("SELECT conflict_key, tbl, subject, local_ops, incoming_ops, opened_at FROM sync_conflicts WHERE case_id = ? ORDER BY opened_at, conflict_key;",
                            [.text(caseID.uuidString)]).map { c in
            let key = c.s(0) ?? ""
            let local = (try? JSONDecoder().decode([String].self, from: Data((c.s(3) ?? "[]").utf8))) ?? []
            let incoming = (try? JSONDecoder().decode([String].self, from: Data((c.s(4) ?? "[]").utf8))) ?? []
            let res = try db.query("SELECT kept_side, actor, note FROM case_sync_resolutions WHERE case_id = ? AND conflict_key = ? ORDER BY at LIMIT 1;",
                                   [.text(caseID.uuidString), .text(key)]).first
            let sides = local.map { side($0, .local, rows: rows, held: held) } + incoming.map { side($0, .incoming, rows: rows, held: held) }
            return CaseSyncConflict(key: key, table: c.s(1) ?? "", subject: c.s(2) ?? "", sides: sides, openedAt: c.date(5) ?? Date(),
                                    resolvedSide: res?.s(0).flatMap(CaseSyncSide.Origin.init(rawValue:)), resolvedBy: res?.s(1), note: res?.s(2))
        }
    }

    /// A person chooses which decision stands. Both stay in the record; the chosen one is put in force (appended as the
    /// newest, or — for a competing revision — added as the next revision), and the choice travels to every copy.
    func resolveSyncConflict(_ key: String, in caseID: UUID, keep op: String, note: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        outcome(key) {
            let db = try ledger()
            guard let conflict = try syncConflicts(db, caseID).first(where: { $0.key == key }) else { throw CaseUnavailable(reason: .recordMissing, intended: key) }
            guard conflict.isOpen else { throw CaseUnavailable(reason: .incomplete, intended: "already resolved") }
            guard let chosen = conflict.sides.first(where: { $0.op == op }) else { throw CaseUnavailable(reason: .recordMissing, intended: op) }
            guard !note.trimmingCharacters(in: .whitespaces).isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "note") }
            guard let spec = CaseSyncTable.named(conflict.table) else { throw CaseUnavailable(reason: .recordMissing, intended: conflict.table) }
            let rows = try caseEvents(db, caseID)
            let heldRow = try db.query("SELECT row_json FROM sync_held WHERE case_id = ? AND op = ? LIMIT 1;", [.text(caseID.uuidString), .text(op)])
                .first?.s(0).flatMap { try? JSONDecoder().decode(CaseSyncRow.self, from: Data($0.utf8)) }
            let inTable = rows.first(where: { $0.op == op })?.columns
            guard let row = inTable ?? heldRow else { throw CaseUnavailable(reason: .recordMissing, intended: op) }
            let role = try require(spec.operation(row) ?? .work, actor, caseID)
            try transaction(db) {
                try putInForce(db, spec, row, held: inTable == nil, caseID: caseID, packageKey: key, date)
                try db.exec("""
                    INSERT INTO case_sync_resolutions (id, case_id, conflict_key, tbl, kept_op, kept_side, note, actor, role, at) VALUES (?,?,?,?,?,?,?,?,?,?);
                    """, [.text(UUID().uuidString), .text(caseID.uuidString), .text(key), .text(conflict.table), .text(op),
                          .text(chosen.origin.rawValue), .text(note), .text(actor.name), .text(role.rawValue), .real(date.timeIntervalSince1970)])
                try log(db, caseID, "syncConflictResolved", actor, role, "\(conflict.table) \(conflict.subject): \(note)", date)
            }
        }
    }

    private func putInForce(_ db: CaseSQL, _ spec: CaseSyncTable, _ row: CaseSyncRow, held: Bool, caseID: UUID, packageKey: String, _ date: Date) throws {
        switch spec.identity {
        case .keyed(let keyCols) where spec.name == "review_flag_closures":
            guard held else { return }
            // The closure here is kept aside (replaced), the chosen one takes its place.
            let flag = CaseSyncTable.t(row, "flag_id")
            if let local = try select(db, spec.name, "flag_id = ?", UUID(uuidString: flag) ?? UUID()).first {
                try db.exec("INSERT OR IGNORE INTO sync_held (op, case_id, package_id, tbl, row_json, reason, conflict_key, at) VALUES (?,?,?,?,?,'replaced',?,?);",
                            [.text(Self.op(spec, local)), .text(caseID.uuidString), .text(packageKey), .text(spec.name),
                             .text(Self.encode(local)), .text(packageKey), .real(date.timeIntervalSince1970)])
            }
            try db.exec("DELETE FROM review_flag_closures WHERE \(keyCols[0]) = ?;", [.text(flag)])
            try insertRow(db, spec.name, row)
        case .keyed:
            guard held else { return }
            // A competing revision becomes the next revision; the passages it cited come with it.
            let parent = spec.name == "finding_revisions" ? "finding_id" : spec.name == "job_record_revisions" ? "record_id" : "case_id"
            let next = (try db.query("SELECT COALESCE(MAX(revision), 0) FROM \(spec.name) WHERE \(parent) = ?;", [Self.sqlValue(row[parent] ?? .null)]).first?.i(0) ?? 0) + 1
            var r = row; r["revision"] = .int(Int64(next)); r["at"] = .real(date.timeIntervalSince1970)
            try insertRow(db, spec.name, r)
            if spec.name == "finding_revisions", let marker = Self.revisionMarker(row) {
                for h in try db.query("SELECT row_json FROM sync_held WHERE case_id = ? AND tbl = 'citations' AND reason = 'dependent';", [.text(caseID.uuidString)]) {
                    guard var cite = h.s(0).flatMap({ try? JSONDecoder().decode(CaseSyncRow.self, from: Data($0.utf8)) }), Self.revisionMarker(cite) == marker else { continue }
                    cite["id"] = .text(UUID().uuidString); cite["owner_revision"] = .int(Int64(next))
                    try insertRow(db, "citations", cite)
                }
            }
        case .uuid(let idCol, let seq) where spec.name != "report_issues":
            var r = row
            r[idCol] = .text(UUID().uuidString)
            r["at"] = .real(date.timeIntervalSince1970)
            if let (seqCol, scope) = seq {
                let scopeValue = Self.sqlValue(row[scope] ?? .null)
                r[seqCol] = .int(Int64((try db.query("SELECT COALESCE(MAX(\(seqCol)), 0) FROM \(spec.name) WHERE \(scope) = ?;", [scopeValue]).first?.i(0) ?? 0) + 1))
            }
            try insertRow(db, spec.name, r)
        case .sequenced(let seqCol, let scope):
            var r = row
            r["at"] = .real(date.timeIntervalSince1970)
            let scopeValue = Self.sqlValue(row[scope] ?? .null)
            r[seqCol] = .int(Int64((try db.query("SELECT COALESCE(MAX(\(seqCol)), 0) FROM \(spec.name) WHERE \(scope) = ?;", [scopeValue]).first?.i(0) ?? 0) + 1))
            try insertRow(db, spec.name, r)
        default:
            return   // two issued reports both stay issued; the choice is recorded
        }
    }

    /// Where this case stands between devices: this device, the others (own and colleagues' apart), pending changes and
    /// the last confirmed delivery for each, packages without a receipt, refused packages, conflicts and held rows.
    func continuity(of caseID: UUID, as actor: CaseActor) -> CaseOutcome<CaseContinuity> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            let db = try ledger()
            let me = try deviceIdentity()
            let current = Set(try caseEvents(db, caseID).map(\.op))
            let id = caseID.uuidString
            let peers = try db.query("""
                SELECT device_id, name, kind, person, public_key, revoked_at, revoked_reason FROM sync_peers
                WHERE device_id IN (SELECT peer_device FROM sync_packages p JOIN sync_package_cases pc ON pc.package_id = p.id WHERE pc.case_id = ?)
                   OR revoked_at IS NOT NULL ORDER BY kind DESC, name;
                """, [.text(id)]).map { p -> CasePeerState in
                let device = p.s(0) ?? ""
                let known = Set(try db.query("""
                    SELECT o.op FROM sync_package_ops o JOIN sync_packages p ON p.id = o.package_id WHERE o.case_id = ? AND (
                      (p.direction = 'received' AND p.status = 'applied' AND p.peer_device = ?)
                      OR (p.direction = 'sent' AND EXISTS (SELECT 1 FROM sync_receipts r WHERE r.package_id = p.id AND r.receiver_device = ? AND r.outcome = 'applied')));
                    """, [.text(id), .text(device), .text(device)]).compactMap { $0.s(0) })
                let confirmed = try db.query("""
                    SELECT MAX(r.recorded_at) FROM sync_receipts r JOIN sync_package_cases pc ON pc.package_id = r.package_id
                    WHERE pc.case_id = ? AND r.receiver_device = ? AND r.outcome = 'applied';
                    """, [.text(id), .text(device)]).first?.date(0)
                let had = !known.isEmpty
                return CasePeerState(deviceID: device, name: p.s(1) ?? "", kind: CasePeerState.Kind(rawValue: p.s(2) ?? "") ?? .own, person: p.s(3) ?? "",
                                     fingerprint: Self.fingerprint(p.s(4) ?? ""), revokedAt: p.date(5), revokedReason: p.s(6),
                                     lastConfirmed: confirmed, pending: had ? current.subtracting(known).count : nil)
            }
            let transfers = try db.query("""
                SELECT p.id, p.direction, p.purpose, p.person, p.status, p.detail, p.at, r.outcome, r.reason FROM sync_packages p
                LEFT JOIN sync_receipts r ON r.package_id = p.id
                WHERE p.id IN (SELECT package_id FROM sync_package_cases WHERE case_id = ?) OR (p.status = 'refused' AND p.direction = 'received')
                ORDER BY p.at DESC;
                """, [.text(id)]).compactMap { r -> CaseTransferRecord? in
                guard let pid = r.s(0).flatMap(UUID.init(uuidString:)) else { return nil }
                return CaseTransferRecord(id: pid, direction: r.s(1) ?? "", purpose: r.s(2) ?? "", person: r.s(3) ?? "", status: r.s(4) ?? "",
                                          detail: r.s(5) ?? "", at: r.date(6) ?? Date(), receiptOutcome: r.s(7), receiptReason: r.s(8))
            }
            let heldForRole = try db.query("SELECT COUNT(*) FROM sync_held WHERE case_id = ? AND reason = 'role';", [.text(id)]).first?.i(0) ?? 0
            return CaseContinuity(device: me.info, fingerprint: Self.fingerprint(me.info.publicKey), events: current.count, peers: peers,
                                  transfers: transfers, conflicts: try syncConflicts(db, caseID), heldForRole: heldForRole)
        }
    }

    /// Rows kept aside because their author had no role for them at the time (shown; never applied).
    func heldRows(in caseID: UUID, as actor: CaseActor) -> CaseOutcome<[CaseHeldRow]> {
        outcome(caseID.uuidString) {
            _ = try require(.read, actor, caseID)
            return try ledger().query("SELECT tbl, reason, row_json FROM sync_held WHERE case_id = ? ORDER BY at, op;", [.text(caseID.uuidString)]).map { r in
                let row = r.s(2).flatMap { try? JSONDecoder().decode(CaseSyncRow.self, from: Data($0.utf8)) } ?? [:]
                return CaseHeldRow(table: r.s(0) ?? "", reason: r.s(1) ?? "", actor: CaseSyncTable.t(row, "actor"))
            }
        }
    }

    /// Take a device off the list (lost, stolen, replaced): its later packages are refused here, and every own device
    /// that receives a package from here learns it too. What is already on that device cannot be erased from here.
    func revokeDevice(_ deviceID: String, reason: String, as actor: CaseActor, at date: Date = Date()) -> CaseOutcome<Void> {
        outcome(deviceID) {
            let db = try ledger()
            guard !reason.trimmingCharacters(in: .whitespaces).isEmpty else { throw CaseUnavailable(reason: .incomplete, intended: "reason") }
            guard let peer = try db.query("SELECT name, kind FROM sync_peers WHERE device_id = ?;", [.text(deviceID)]).first else {
                throw CaseUnavailable(reason: .recordMissing, intended: deviceID)
            }
            let cases = try db.query("""
                SELECT DISTINCT pc.case_id FROM sync_package_cases pc JOIN sync_packages p ON p.id = pc.package_id WHERE p.peer_device = ?;
                """, [.text(deviceID)]).compactMap { $0.s(0).flatMap(UUID.init(uuidString:)) }
            try transaction(db) {
                try db.exec("UPDATE sync_peers SET revoked_at = ?, revoked_reason = ? WHERE device_id = ? AND revoked_at IS NULL;",
                            [.real(date.timeIntervalSince1970), .text(reason), .text(deviceID)])
                for c in cases {
                    if let role = try role(of: actor, in: c) {
                        try log(db, c, "deviceRevoked", actor, role, "\(peer.s(0) ?? deviceID) (\(peer.s(1) ?? "")): \(reason)", date)
                    }
                }
            }
        }
    }
}
