//
//  CompanionPackage.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  iOS gap analysis 2026-12-13 — the snapshot package the Mac writes for the iPhone/iPad companion, version 2:
//    • C02 originals and their names are encrypted inside the package with a key from the snapshot passphrase (the
//      ledger copy already was); nothing readable without the passphrase names or holds a document. Version 1 packages
//      (originals as plain files, a readable file map) still open, with a warning.
//    • C03 the package says what it is — a personal full archive, or a case package built from one case's permitted
//      records only — so the viewer can say so.
//    • C07 the package names its sender (a signed file: the sender's display name and the full fingerprint of the
//      signing key), and the viewer tells signature validity apart from recognising the sender.
//
//    <name>.kalsnapshot/
//      <ledger>.sqlite              SQLCipher, keyed with the passphrase (as in version 1)
//      kalsnapshot-package.json     format 2, kind, KDF salt and rounds, a check sealed with the package key
//      kalsnapshot-sender.json      sender name + key fingerprint (listed in the signed manifest)
//      kalsnapshot-sources.kenc     sealed map: file id → encrypted original's name, original file name, size
//      <random>.kenc                each original, encrypted in 1 MB chunks (AES-GCM, chunk index and end bound)
//      manifest.json, signature.json
//

import Foundation
import CryptoKit
import os

nonisolated enum CompanionPackage {
    static let format = 2
    static let packageFile = "kalsnapshot-package.json"
    static let senderFile = "kalsnapshot-sender.json"
    static let sealedSourcesFile = "kalsnapshot-sources.kenc"
    static let legacySourcesFile = "kalsnapshot-sources.json"
    static let encryptedExtension = "kenc"
    static let keyInfo = "kalsmritikosh.companion.package.v2"
    static let checkPlaintext = Data("kalsmritikosh-companion-package-v2".utf8)
    static let chunkSize = 1 << 20
    private static let magic = Data("KSNAPENC".utf8)

    enum Kind: String, Codable, Sendable {
        /// Everything in the library (the owner's own transfer; an explicit choice).
        case personalArchive
        /// One case's permitted records only, for a named recipient.
        case casePackage
    }

    /// `kalsnapshot-package.json` — readable without the passphrase; carries nothing about content.
    struct Info: Codable, Hashable, Sendable {
        var format: Int
        var kind: Kind
        var salt: String
        var rounds: Int
        var check: String
        var originalsEncrypted: Bool
        var createdAt: Date
    }

    /// One original inside the package (only in the sealed map).
    struct Source: Codable, Hashable, Sendable {
        var file: String
        var name: String
        var byteSize: Int64
    }

    /// `kalsnapshot-sender.json`.
    struct Sender: Codable, Hashable, Sendable {
        var name: String
        var fingerprint: String
    }

    enum Failure: Error, Equatable, LocalizedError {
        /// `deviceLocked`: the decrypted copy must be written with complete file protection, and the device (the Mac) is
        /// locked, so the protected write is refused — nothing is wrong with the package.
        case wrongPassphrase, damaged(String), newerFormat(Int), deviceLocked
        var errorDescription: String? {
            switch self {
            case .deviceLocked: return "The device is locked, so the protected copy could not be written. Unlock it and try again."
            case .wrongPassphrase: return "That passphrase does not open this snapshot."
            case .damaged(let what): return "The snapshot is damaged: \(what)."
            case .newerFormat(let v): return "This snapshot was made by a newer version of Investigations Made Easy (package format \(v)). Update the app to open it."
            }
        }
    }

    // MARK: Keys

    static func newInfo(kind: Kind, passphrase: String, originalsEncrypted: Bool, rounds: Int = SyncCrypto.defaultRounds,
                        now: Date = Date()) throws -> (Info, SymmetricKey) {
        let salt = SyncCrypto.randomSalt()
        let key = try SyncCrypto.derivedKey(passphrase: passphrase, salt: salt, rounds: rounds, info: keyInfo)
        let check = try SyncCrypto.seal(checkPlaintext, key: key).base64EncodedString()
        return (Info(format: format, kind: kind, salt: salt.base64EncodedString(), rounds: rounds, check: check,
                     originalsEncrypted: originalsEncrypted, createdAt: now), key)
    }

    /// The package key for `passphrase`; throws `.wrongPassphrase` unless it opens the package's check.
    static func key(for info: Info, passphrase: String) throws -> SymmetricKey {
        guard info.format <= format else { throw Failure.newerFormat(info.format) }
        guard let salt = Data(base64Encoded: info.salt) else { throw Failure.damaged("the package description is unreadable") }
        let key = try SyncCrypto.derivedKey(passphrase: passphrase, salt: salt, rounds: info.rounds, info: keyInfo)
        guard let sealed = Data(base64Encoded: info.check), let opened = try? SyncCrypto.open(sealed, key: key),
              opened == checkPlaintext else { throw Failure.wrongPassphrase }
        return key
    }

    /// The package description in `folder`, or nil for a version-1 snapshot.
    static func info(in folder: URL) throws -> Info? {
        let url = folder.appendingPathComponent(packageFile)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard let data = try? Data(contentsOf: url), let info = try? SyncStore.decoder.decode(Info.self, from: data) else {
            throw Failure.damaged("the package description is unreadable")
        }
        return info
    }

    static func sender(in folder: URL) -> Sender? {
        (try? Data(contentsOf: folder.appendingPathComponent(senderFile))).flatMap { try? SyncStore.decoder.decode(Sender.self, from: $0) }
    }

    // MARK: The sealed map of originals

    static func sealSources(_ map: [String: Source], key: SymmetricKey) throws -> Data {
        try SyncCrypto.seal(try SyncStore.encoder.encode(map), key: key)
    }

    static func openSources(_ data: Data, key: SymmetricKey) throws -> [String: Source] {
        guard let plain = try? SyncCrypto.open(data, key: key), let map = try? SyncStore.decoder.decode([String: Source].self, from: plain) else {
            throw Failure.damaged("the list of original files cannot be opened")
        }
        return map
    }

    // MARK: Files, encrypted in chunks

    /// Encrypt `source` into `destination` in chunks: a header (magic, version, a random file id), then each chunk as
    /// [length][AES-GCM box], each bound to the file id, its index and whether it is the last — so chunks cannot be
    /// reordered, dropped, cut short or moved to another file.
    static func encryptFile(_ source: URL, to destination: URL, key: SymmetricKey) throws {
        let fm = FileManager.default
        guard fm.createFile(atPath: destination.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        let fileID = Data(UUID().uuidString.utf8)
        var header = magic
        header.append(1)
        header.append(fileID)
        try output.write(contentsOf: header)
        var index: UInt64 = 0
        var next = try input.read(upToCount: chunkSize) ?? Data()
        repeat {
            let chunk = next
            next = try input.read(upToCount: chunkSize) ?? Data()
            let last = next.isEmpty
            let box = try AES.GCM.seal(chunk, using: key, authenticating: aad(fileID, index, last))
            guard let combined = box.combined else { throw SyncCrypto.Failure.unreadable }
            var length = UInt32(combined.count).bigEndian
            try output.write(contentsOf: Data(bytes: &length, count: 4))
            try output.write(contentsOf: combined)
            index += 1
            if last { break }
        } while true
    }

    /// Decrypt a file written by `encryptFile` (all or nothing: a failure removes the partial output).
    static func decryptFile(_ source: URL, to destination: URL, key: SymmetricKey) throws {
        let fm = FileManager.default
        do {
            guard fm.createFile(atPath: destination.path, contents: nil, attributes: [.protectionKey: FileProtectionType.complete]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            let input = try FileHandle(forReadingFrom: source)
            defer { try? input.close() }
            let output = try FileHandle(forWritingTo: destination)
            defer { try? output.close() }
            guard let head = try input.read(upToCount: magic.count + 1 + 36), head.count == magic.count + 37,
                  head.prefix(magic.count) == magic, head[head.startIndex + magic.count] == 1 else {
                throw Failure.damaged("an original file is not in the expected format")
            }
            let fileID = head.suffix(36)
            var index: UInt64 = 0
            var sawLast = false
            while let lenData = try input.read(upToCount: 4), lenData.count == 4 {
                guard !sawLast else { throw Failure.damaged("an original file has data after its end") }
                let length = lenData.reduce(0) { ($0 << 8) | Int($1) }
                guard length > 0, length <= chunkSize + 64, let combined = try input.read(upToCount: length), combined.count == length else {
                    throw Failure.damaged("an original file is cut short")
                }
                let box = try AES.GCM.SealedBox(combined: combined)
                let plain: Data
                if let p = try? AES.GCM.open(box, using: key, authenticating: aad(fileID, index, false)) {
                    plain = p
                } else if let p = try? AES.GCM.open(box, using: key, authenticating: aad(fileID, index, true)) {
                    plain = p; sawLast = true
                } else {
                    throw Failure.damaged("an original file does not open with this passphrase or was changed")
                }
                try output.write(contentsOf: plain)
                index += 1
            }
            guard sawLast else { throw Failure.damaged("an original file is cut short") }
        } catch {
            try? fm.removeItem(at: destination)
            // Locked-Mac handling (2026-12-21): a refused protected write while the device is locked is said as that, not
            // as a changed or damaged file. File protection itself is unchanged.
            if !(error is Failure), completeProtectionRefusedNow() {
                lockLog.error("Decrypted copy not written: the device is locked (complete file protection refused the write)")
                throw Failure.deviceLocked
            }
            lockLog.error("Decrypted copy not written: \(String(describing: error), privacy: .private)")
            throw error
        }
    }

    /// For a test: what the probe answers (nil: probe this device). A device cannot be locked from a test.
    @TaskLocal static var lockedForTest: Bool?

    private static let lockLog = Logger(subsystem: "ecosanskritiinnovation.Kalsmritikosh", category: "fileProtection")

    /// Whether a file with complete file protection cannot be written right now (the device is locked) while an ordinary
    /// one can: a one-byte probe in the temporary folder, removed at once. Nothing about any document is written.
    static func completeProtectionRefusedNow() -> Bool {
        if let answer = lockedForTest { return answer }
        let fm = FileManager.default
        let probe = fm.temporaryDirectory.appendingPathComponent("kprot-probe-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: probe) }
        do {
            try Data([1]).write(to: probe, options: [.atomic, .completeFileProtection])
            return false
        } catch {
            lockLog.info("Complete file protection refused a probe write: \(String(describing: error), privacy: .private)")
            do {
                try Data([1]).write(to: probe, options: .atomic)
                return true
            } catch {
                lockLog.error("Ordinary probe write refused too (not a locked device): \(String(describing: error), privacy: .private)")
                return false
            }
        }
    }

    private static func aad(_ fileID: Data, _ index: UInt64, _ last: Bool) -> Data {
        var d = Data("kals-original".utf8)
        d.append(fileID)
        var i = index.bigEndian
        d.append(Data(bytes: &i, count: 8))
        d.append(last ? 1 : 0)
        return d
    }

    // MARK: Signer fingerprints

    /// The full fingerprint of a signing key: SHA-256 of its X9.63 bytes, lower-case hex (64 characters).
    static func fingerprint(publicKey: Data) -> String { SyncCrypto.sha256Hex(publicKey) }

    /// In groups of four for reading aloud or comparing ("1a2b 3c4d …").
    static func grouped(_ fingerprint: String) -> String {
        var out = "", n = 0
        for c in fingerprint.lowercased() { if n > 0 && n % 4 == 0 { out.append(" ") }; out.append(c); n += 1 }
        return out
    }

    /// The hex digits of a typed or pasted fingerprint (spaces, colons and dashes ignored; case ignored).
    static func normalisedFingerprint(_ typed: String) -> String {
        String(typed.lowercased().filter { $0.isHexDigit })
    }
}

// MARK: - C07 · Recognising the sender

/// A sender this device has confirmed: by comparing the fingerprint the sender gave separately, or by the person's
/// explicit choice to trust this key.
nonisolated struct CompanionSender: Codable, Hashable, Sendable, Identifiable {
    enum How: String, Codable, Sendable { case compared, trusted }
    var name: String
    var fingerprint: String
    var how: How
    var enrolledAt: Date
    var id: String { fingerprint }
}

/// What the device can say about who signed a package — separate from whether the signature is valid.
nonisolated enum CompanionSenderTrust: Equatable, Sendable {
    /// The signing key is one this device confirmed, as this sender.
    case recognised(CompanionSender)
    /// Never seen: the signature is valid, but nothing says whose key this is.
    case unknown(fingerprint: String, claimedName: String?)
    /// The package names a sender this device knows, but is signed with a DIFFERENT key (a new Mac, a rotated key — or
    /// someone else). Never shown as that sender.
    case changed(previous: CompanionSender, fingerprint: String, claimedName: String)

    var isRecognised: Bool { if case .recognised = self { return true }; return false }
}

nonisolated struct CompanionSenderBook: Codable, Hashable, Sendable {
    private(set) var senders: [CompanionSender] = []

    /// Recognition is by the full fingerprint only. A claimed name is used to warn about a changed key, never to recognise.
    func trust(fingerprint: String, claimedName: String?) -> CompanionSenderTrust {
        let fp = CompanionPackage.normalisedFingerprint(fingerprint)
        if let known = senders.first(where: { $0.fingerprint == fp }) { return .recognised(known) }
        let name = claimedName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !name.isEmpty, let previous = senders.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            return .changed(previous: previous, fingerprint: fp, claimedName: name)
        }
        return .unknown(fingerprint: fp, claimedName: name.isEmpty ? nil : name)
    }

    /// Does a fingerprint the sender gave separately (typed or pasted) match the package's?
    static func matches(typed: String, fingerprint: String) -> Bool {
        let t = CompanionPackage.normalisedFingerprint(typed)
        return t.count == 64 && t == CompanionPackage.normalisedFingerprint(fingerprint)
    }

    /// Enrol a key (only by an explicit choice). A second key for the same name is kept as a second entry: two
    /// legitimate Macs of one sender are both recognised.
    mutating func enrol(name: String, fingerprint: String, how: CompanionSender.How, now: Date = Date()) {
        let fp = CompanionPackage.normalisedFingerprint(fingerprint)
        guard fp.count == 64 else { return }
        senders.removeAll { $0.fingerprint == fp }
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        senders.append(CompanionSender(name: n.isEmpty ? String(fp.prefix(8)) : n, fingerprint: fp, how: how, enrolledAt: now))
    }

    mutating func forget(_ fingerprint: String) { senders.removeAll { $0.fingerprint == CompanionPackage.normalisedFingerprint(fingerprint) } }
}
