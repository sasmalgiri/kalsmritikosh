//
//  CaseTransfer.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  iOS completion instructions 2026-12-13 §7 S7 — continue a case safely between devices, with no sync service needed.
//  This extends the archive sync format (SyncFormat: passphrase-derived AES-GCM keys, Ed25519 device signatures, chunked
//  encrypted files) with VERSIONED CASE EVENTS: every row of a standalone case is one event with a unique operation ID
//  (`table:uuid` for rows with their own identity; `table:sha256(content)` for rows ordered by a local sequence, so the
//  same decision carried twice is recognised whatever number each device gave it). A package is a folder:
//
//    <name>.kcase/header.json      format, version, package ID, purpose, audience, the sender device's public key, the
//                                  passphrase salt, and the device's signature over the sealed manifest (no content)
//    <name>.kcase/manifest.kenc    the sealed manifest: every case's events and the list of originals with their SHA-256
//    <name>.kcase/objects/<file>   each original or derivative, encrypted in bound chunks (CompanionPackage.encryptFile)
//
//  A package always carries a case's WHOLE state (never a delta), so the receiver can tell which decisions the sender had
//  not seen — the basis for keeping both sides of a competing decision instead of choosing one silently. The receiver
//  applies everything or nothing and answers with a signed receipt; the sender counts a change as delivered only when a
//  receipt for it comes back ("last confirmed delivery").
//
//  The Mac reads a package with `CaseTransferPackage.open` and `CaseTransferSummary` (read-only), and imports explicitly
//  (an authorised import that keeps the originals byte for byte — PhoneCaseImport on the Mac).
//

import Foundation
import CryptoKit

nonisolated enum CaseTransferFormat {
    static let format = "kalsmritikosh-case-transfer"
    static let version = 1
    static let headerFile = "header.json"
    static let manifestFile = "manifest.kenc"
    static let objectsFolder = "objects"
    static let packageExtension = "kcase"
    static let receiptExtension = "kreceipt"
    static let keyInfo = "kalsmritikosh.caseTransfer.v1"
}

/// Why the package was made — decides how the receiver treats its sender.
nonisolated enum CaseTransferPurpose: String, Codable, Sendable, CaseIterable {
    /// The same person's other device (phone → iPad / Mac).
    case ownDevice
    /// A colleague who already holds a role in the case (the role travels; it is checked again on arrival).
    case colleague
    /// Every case on this device, for a restore on a replacement device.
    case backup
}

/// One case event: one row of one table, as the sending device holds it.
nonisolated struct CaseTransferRow: Codable, Sendable, Hashable {
    var op: String
    var table: String
    var columns: [String: SyncValue]
}

/// An encrypted file the rows refer to (an original's part, a derivative, an issued report).
nonisolated struct CaseTransferObject: Codable, Sendable, Hashable {
    var file: String
    /// SHA-256 of the plaintext (as recorded when it was received or made).
    var sha256: String
    var byteSize: Int64
    /// False when the receiver already confirmed it holds this file (it is then not carried again).
    var included: Bool
}

nonisolated struct CaseTransferCase: Codable, Sendable, Hashable {
    var caseID: UUID
    var title: String
    var rows: [CaseTransferRow]
    var objects: [CaseTransferObject]
    /// What a colleague's copy leaves out on purpose (a restricted item and everything made from it, a restricted record
    /// the colleague may not see), listed so the gap is never silent. nil in packages made before 2026-12-14.
    var omissions: [CaseTransferOmission]? = nil
}

/// One thing left out of a colleague's copy: its id and why (never its title or content).
nonisolated struct CaseTransferOmission: Codable, Sendable, Hashable {
    enum Kind: String, Codable, Sendable { case evidence, jobRecord }
    var kind: Kind
    var id: String
    /// "restricted" (an item or record restricted in the case).
    var reason: String
}

/// A device the sender has stopped trusting (lost or replaced), carried so every copy refuses its later packages.
nonisolated struct CaseTransferRevokedDevice: Codable, Sendable, Hashable {
    var deviceID: String
    var name: String
    var revokedAt: Date
    var reason: String
}

nonisolated struct CaseTransferManifest: Codable, Sendable {
    var format = CaseTransferFormat.format
    var version = CaseTransferFormat.version
    var packageID: UUID
    var purpose: CaseTransferPurpose
    /// The person the package is for (the same person for own devices and backups; the colleague otherwise).
    var audience: String
    /// The colleague's role in the case when the package was made (nil for own devices and backups).
    var audienceRole: String?
    var senderDevice: String
    var sentBy: String
    var createdAt: Date
    var cases: [CaseTransferCase]
    var revokedDevices: [CaseTransferRevokedDevice]
}

/// `header.json` — readable without the passphrase; carries nothing about the cases.
nonisolated struct CaseTransferHeader: Codable, Sendable {
    var format = CaseTransferFormat.format
    var version = CaseTransferFormat.version
    var packageID: UUID
    var purpose: CaseTransferPurpose
    var sender: SyncDeviceInfo
    var createdAt: Date
    var salt: String
    var rounds: Int
    /// Ed25519 signature of the sender device over the sealed manifest's bytes.
    var signature: String
}

/// The receiver's signed answer: what it did with the package (applied or refused, with the counts).
nonisolated struct CaseTransferReceipt: Codable, Sendable, Equatable {
    enum Outcome: String, Codable, Sendable { case applied, refused }
    var format = CaseTransferFormat.format
    var packageID: UUID
    var senderDevice: String
    var receiver: SyncDeviceInfo
    var outcome: Outcome
    /// Events newly applied, already present, kept aside for review, refused by the role check.
    var applied: Int
    var duplicates: Int
    var held: Int
    var refused: Int
    var reason: String?
    var at: Date
    var signature: String = ""

    func signedBytes() -> Data {
        var copy = self
        copy.signature = ""
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; e.dateEncodingStrategy = .secondsSince1970
        return (try? e.encode(copy)) ?? Data()
    }
}

nonisolated enum CaseTransferError: Error, Equatable, Sendable {
    case notAPackage, unsupportedVersion(Int), wrongPassphrase, badSignature, damaged(String), objectMissing(String), objectChanged(String)
    /// Locked-Mac handling (2026-12-21): the device is locked, so the protected copy of an original could not be written;
    /// the package is fine — unlock and try again.
    case deviceLocked
}

/// Writing and opening packages. No database here: rows come in and go out as `CaseTransferRow`s.
nonisolated enum CaseTransferPackage {

    static func key(passphrase: String, salt: Data, rounds: Int) throws -> SymmetricKey {
        try SyncCrypto.derivedKey(passphrase: passphrase, salt: salt, rounds: rounds, info: CaseTransferFormat.keyInfo)
    }

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; e.dateEncodingStrategy = .secondsSince1970
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970
        return d
    }

    /// Write a package into `folder` (created; must not exist). `plainObject(file, url)` writes an object's plaintext to
    /// `url` (the store decrypts it with its own key); only objects marked `included` are carried.
    static func write(_ manifest: CaseTransferManifest, sender: SyncDeviceInfo, signingKey: Curve25519.Signing.PrivateKey,
                      passphrase: String, rounds: Int, to folder: URL, plainObject: (String, URL) throws -> Void) throws {
        let fm = FileManager.default
        let objects = folder.appendingPathComponent(CaseTransferFormat.objectsFolder, isDirectory: true)
        try fm.createDirectory(at: objects, withIntermediateDirectories: true)
        let salt = SyncCrypto.randomSalt()
        let key = try key(passphrase: passphrase, salt: salt, rounds: rounds)
        let scratch = fm.temporaryDirectory.appendingPathComponent("kcase-" + UUID().uuidString)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }
        for c in manifest.cases {
            for o in c.objects where o.included {
                let plain = scratch.appendingPathComponent(o.file)
                try plainObject(o.file, plain)
                guard try sha256(of: plain) == o.sha256 else { throw CaseTransferError.objectChanged(o.file) }
                try CompanionPackage.encryptFile(plain, to: objects.appendingPathComponent(o.file), key: key)
                try? fm.removeItem(at: plain)
            }
        }
        let sealed = try SyncCrypto.seal(try encoder().encode(manifest), key: key)
        try sealed.write(to: folder.appendingPathComponent(CaseTransferFormat.manifestFile), options: .atomic)
        let header = CaseTransferHeader(packageID: manifest.packageID, purpose: manifest.purpose, sender: sender, createdAt: manifest.createdAt,
                                        salt: salt.base64EncodedString(), rounds: rounds, signature: try SyncCrypto.sign(sealed, with: signingKey))
        // The header goes last: a folder without it is not a package (an interrupted write is never mistaken for one).
        try encoder().encode(header).write(to: folder.appendingPathComponent(CaseTransferFormat.headerFile), options: .atomic)
    }

    /// The header alone (no passphrase): who sent it and why.
    static func header(at folder: URL) throws -> CaseTransferHeader {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(CaseTransferFormat.headerFile)),
              let h = try? decoder().decode(CaseTransferHeader.self, from: data), h.format == CaseTransferFormat.format else {
            throw CaseTransferError.notAPackage
        }
        guard h.version <= CaseTransferFormat.version else { throw CaseTransferError.unsupportedVersion(h.version) }
        return h
    }

    /// Open and check a package: the signature of the device named in the header over the sealed manifest, then the
    /// passphrase, then that the manifest repeats the header. Returns the key for the objects.
    static func open(_ folder: URL, passphrase: String) throws -> (header: CaseTransferHeader, manifest: CaseTransferManifest, key: SymmetricKey) {
        let h = try header(at: folder)
        guard let sealed = try? Data(contentsOf: folder.appendingPathComponent(CaseTransferFormat.manifestFile)) else {
            throw CaseTransferError.damaged("the manifest is missing")
        }
        do { try SyncCrypto.verifySignature(h.signature, of: sealed, publicKey: h.sender.publicKey) } catch { throw CaseTransferError.badSignature }
        guard let salt = Data(base64Encoded: h.salt) else { throw CaseTransferError.damaged("header") }
        let key = try key(passphrase: passphrase, salt: salt, rounds: h.rounds)
        guard let plain = try? SyncCrypto.open(sealed, key: key) else { throw CaseTransferError.wrongPassphrase }
        guard let m = try? decoder().decode(CaseTransferManifest.self, from: plain) else { throw CaseTransferError.damaged("manifest") }
        guard m.packageID == h.packageID, m.purpose == h.purpose, m.senderDevice == h.sender.id else {
            throw CaseTransferError.damaged("the manifest does not match its header")
        }
        return (h, m, key)
    }

    /// Decrypt one carried object to `destination`, checking it against the SHA-256 the manifest records.
    static func extract(_ object: CaseTransferObject, from folder: URL, key: SymmetricKey, to destination: URL) throws {
        let src = folder.appendingPathComponent(CaseTransferFormat.objectsFolder).appendingPathComponent(object.file)
        guard FileManager.default.fileExists(atPath: src.path) else { throw CaseTransferError.objectMissing(object.file) }
        do { try CompanionPackage.decryptFile(src, to: destination, key: key) } catch CompanionPackage.Failure.deviceLocked {
            throw CaseTransferError.deviceLocked
        } catch {
            throw CaseTransferError.objectChanged(object.file)
        }
        guard try sha256(of: destination) == object.sha256 else {
            try? FileManager.default.removeItem(at: destination)
            throw CaseTransferError.objectChanged(object.file)
        }
    }

    static func sha256(of url: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: url)
        defer { try? h.close() }
        var hasher = SHA256()
        while let chunk = try h.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Receipts

    static func sign(_ receipt: CaseTransferReceipt, with key: Curve25519.Signing.PrivateKey) throws -> CaseTransferReceipt {
        var r = receipt
        r.signature = try SyncCrypto.sign(r.signedBytes(), with: key)
        return r
    }

    static func verify(_ receipt: CaseTransferReceipt) throws {
        do { try SyncCrypto.verifySignature(receipt.signature, of: receipt.signedBytes(), publicKey: receipt.receiver.publicKey) }
        catch { throw CaseTransferError.badSignature }
    }

    static func writeReceipt(_ receipt: CaseTransferReceipt, to url: URL) throws {
        try encoder().encode(receipt).write(to: url, options: .atomic)
    }

    static func readReceipt(_ url: URL) throws -> CaseTransferReceipt {
        guard let data = try? Data(contentsOf: url), let r = try? decoder().decode(CaseTransferReceipt.self, from: data) else {
            throw CaseTransferError.notAPackage
        }
        try verify(r)
        return r
    }
}

// MARK: - Reading a case without importing it (the Mac's read-only view)

/// What a package says about one case, read straight from its events — nothing is stored or changed.
nonisolated struct CaseTransferSummary: Sendable, Equatable {
    struct Part: Sendable, Equatable { let file: String; let sha256: String }
    struct Evidence: Sendable, Equatable { let id: String; let title: String; let kind: String; let parts: [Part] }
    struct Finding: Sendable, Equatable { let id: String; let revision: Int; let question: String; let text: String; let decision: String? }
    struct Event: Sendable, Equatable { let id: String; let day: String; let what: String; let amount: String?; let currency: String? }
    struct Person: Sendable, Equatable { let id: String; let name: String; let description: String }

    let caseID: UUID
    let title: String
    let question: String
    let members: [String]
    let evidence: [Evidence]
    let findings: [Finding]
    let chronology: [Event]
    let people: [Person]
    let logLines: Int

    init(_ c: CaseTransferCase) {
        func rows(_ t: String) -> [[String: SyncValue]] { c.rows.filter { $0.table == t }.map(\.columns) }
        func s(_ r: [String: SyncValue], _ k: String) -> String { r[k]?.text ?? "" }
        func n(_ r: [String: SyncValue], _ k: String) -> Int { if case .int(let v) = r[k] { return Int(v) }; return 0 }
        func t(_ r: [String: SyncValue]) -> Double { if case .real(let v) = r["at"] { return v }; return 0 }
        caseID = c.caseID
        let head = rows("case_revisions").max { n($0, "revision") < n($1, "revision") }
        title = head.map { s($0, "title") } ?? c.title
        question = head.map { s($0, "question") } ?? ""
        members = rows("case_members").map { s($0, "actor") + " (" + s($0, "role") + ")" }.sorted()
        let versions = rows("source_versions")
        evidence = rows("evidence").map { e in
            let id = s(e, "id")
            let mine = versions.filter { s($0, "evidence_id") == id }
            let newest = mine.map { n($0, "version") }.max() ?? 1
            let parts = mine.filter { n($0, "version") == newest }.sorted { n($0, "part") < n($1, "part") }
                .map { Part(file: s($0, "object_file"), sha256: s($0, "sha256")) }
            return Evidence(id: id, title: s(e, "title"), kind: s(e, "kind"), parts: parts)
        }.sorted { $0.title < $1.title }
        let revisions = rows("finding_revisions"), decisions = rows("finding_decisions")
        findings = Set(revisions.map { s($0, "finding_id") }).sorted().compactMap { fid in
            guard let r = revisions.filter({ s($0, "finding_id") == fid }).max(by: { n($0, "revision") < n($1, "revision") }) else { return nil }
            let rev = n(r, "revision")
            let d = decisions.filter { s($0, "finding_id") == fid && n($0, "revision") == rev }.max { t($0) < t($1) }
            return Finding(id: fid, revision: rev, question: s(r, "question"), text: s(r, "text"), decision: d.map { s($0, "decision") })
        }
        chronology = rows("chronology").map { Event(id: s($0, "id"), day: s($0, "day"), what: s($0, "what"), amount: $0["amount"]?.text, currency: $0["currency"]?.text) }
            .sorted { ($0.day, $0.id) < ($1.day, $1.id) }
        people = rows("people").map { Person(id: s($0, "id"), name: s($0, "name"), description: s($0, "description")) }.sorted { $0.name < $1.name }
        logLines = rows("case_events").count
    }
}
