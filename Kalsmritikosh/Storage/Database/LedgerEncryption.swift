//
//  LedgerEncryption.swift
//  Kalsmritikosh
//
//  W2-7 (owner decision 2026-10-15, SHIP_DECISIONS change log) — the ledger
//  database is encrypted at rest with SQLCipher (AES-256, the library's default
//  page format). The key is 32 random bytes made on this Mac and kept in the
//  Keychain for this device only. The same bytes, written as 64 hex characters,
//  are the person's recovery key: it opens the ledger on another Mac (a restored
//  backup) or after the Keychain item is lost. There is no other copy and no
//  fallback — without the key the ledger cannot be read, which is the point.
//
//  An existing plaintext ledger is converted once (`LedgerEncryptionMigrator`):
//  exported into a new encrypted file, verified (quick_check, schema version and
//  per-table row counts), then swapped in. The plaintext file is removed only
//  after the encrypted copy verifies; an interrupted swap is finished or undone
//  on the next launch, never left half-done.
//

import Foundation
import CryptoKit
import Security
import SQLCipher
import os

public struct LedgerKey: Sendable, Equatable {
    public let raw: Data

    nonisolated public init?(raw: Data) {   // Speed PERF-40 torrent (owner 2026-11-23) — not tested yet: usable off the main actor.
        guard raw.count == 32 else { return nil }
        self.raw = raw
    }

    nonisolated private init(checked raw: Data) { self.raw = raw }

    /// 32 bytes from the system CSPRNG (SystemRandomNumberGenerator is arc4random_buf on Apple platforms).
    nonisolated public static func random() -> LedgerKey {
        var g = SystemRandomNumberGenerator()
        return LedgerKey(checked: Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &g) }))
    }

    nonisolated var hex: String { raw.map { String(format: "%02X", $0) }.joined() }

    /// K11 — a key for one app-managed file beside the ledger (HKDF-SHA256 over the ledger key, salted
    /// by purpose), so a cache is sealed with the ledger's protection but never with the ledger key itself.
    public func derivedKey(for purpose: String) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: raw), salt: Data("kalsmritikosh.\(purpose)".utf8),
                               info: Data("v1".utf8), outputByteCount: 32)
    }

    /// `PRAGMA key = "x'…'";` — a raw 256-bit key (no passphrase derivation).
    nonisolated var pragmaValue: String { "\"x'\(hex)'\"" }

    /// 64 hex characters in 16 groups of 4, for the person to write down.
    public var recoveryText: String {
        stride(from: 0, to: hex.count, by: 4).map { i -> String in
            let a = hex.index(hex.startIndex, offsetBy: i)
            return String(hex[a..<hex.index(a, offsetBy: 4)])
        }.joined(separator: "-")
    }

    /// Accepts the recovery text with or without dashes/spaces, any letter case.
    public init?(recoveryText: String) {
        let hex = recoveryText.uppercased().filter { "0123456789ABCDEF".contains($0) }
        guard hex.count == 64, recoveryText.uppercased().allSatisfy({ "0123456789ABCDEF- \n\t".contains($0) }) else { return nil }
        var bytes = [UInt8]()
        var i = hex.startIndex
        while i < hex.endIndex {
            let j = hex.index(i, offsetBy: 2)
            guard let b = UInt8(hex[i..<j], radix: 16) else { return nil }
            bytes.append(b); i = j
        }
        self.init(raw: Data(bytes))
    }
}

/// The Keychain item holding the ledger key (this Mac only, available after first unlock).
public enum LedgerKeychain {
    static let service = "ecosanskritiinnovation.Kalsmritikosh.ledger-key"
    static let account = "ledger"

    /// The unit-test host IS this app (same bundle id, same Keychain). Under it the ledger key
    /// lives only in memory for the life of the process: a test can never replace the person's
    /// key, and tests never wait on a Keychain that a headless CI runner cannot unlock (a locked
    /// keychain blocks the call, and with main-actor isolation that stalled every test).
    static let usesMemoryStore = TestHost.isActive
    private static let memory = MemoryKeyStore()

    /// The person's own ledger key, READ ONLY, even from the test host — for the owner-archive
    /// harnesses that copy the live ledger. Nothing may ever store under this service from tests.
    static func loadPersonKey() -> LedgerKey? {
        load(service: service)
    }

    public static func load() -> LedgerKey? {
        usesMemoryStore ? memory.key : load(service: service)
    }

    private static func load(service: String) -> LedgerKey? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return LedgerKey(raw: data)
    }

    public static func store(_ key: LedgerKey) throws {
        try store(key, account: account, memoryStore: memory)
    }

    // MARK: ALCOA ALC-21 — the key a rotation is moving to, held apart until the swap completes

    static let nextAccount = "ledger-next"
    private static let nextMemory = MemoryKeyStore()

    /// The new key of a rotation in progress (nil: none). Kept until the rotation finishes, so a crash part-way can resume.
    public static func loadNext() -> LedgerKey? {
        if usesMemoryStore { return nextMemory.key }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: nextAccount,
            kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return LedgerKey(raw: data)
    }

    public static func storeNext(_ key: LedgerKey) throws { try store(key, account: nextAccount, memoryStore: nextMemory) }

    public static func clearNext() {
        if usesMemoryStore { nextMemory.key = nil; return }
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: nextAccount]
        let rc = SecItemDelete(base as CFDictionary)
        if rc != errSecSuccess && rc != errSecItemNotFound {
            KalsmritikoshLog.storage.error("Rotation key not cleared from the Keychain (OSStatus \(rc, privacy: .public))")
        }
    }

    private static func store(_ key: LedgerKey, account: String, memoryStore: MemoryKeyStore) throws {
        if usesMemoryStore { memoryStore.key = key; return }
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = key.raw
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let rc = SecItemAdd(add as CFDictionary, nil)
        guard rc == errSecSuccess else {
            KalsmritikoshLog.storage.error("Ledger key could not be saved to the Keychain (OSStatus \(rc, privacy: .public))")
            throw LedgerEncryptionError.keychain(rc)
        }
    }
}

private final class MemoryKeyStore: @unchecked Sendable {
    private let lock = NSLock()
    private var value: LedgerKey?
    var key: LedgerKey? {
        get { lock.lock(); defer { lock.unlock() }; return value }
        set { lock.lock(); value = newValue; lock.unlock() }
    }
}

public enum LedgerEncryptionError: Error, LocalizedError, Sendable {
    case keychain(OSStatus)
    case cipherUnavailable
    case wrongKey
    case conversionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .keychain(let rc): return "The ledger key could not be saved in the Keychain (error \(rc))."
        case .cipherUnavailable: return "This build cannot encrypt the ledger (the encryption library is missing), so it will not open it."
        case .wrongKey: return "This ledger is encrypted with a different key."
        case .conversionFailed(let m): return "The ledger could not be encrypted: \(m). The original, unencrypted ledger is unchanged."
        }
    }
}

public enum LedgerFileState: Equatable, Sendable {
    case missing, plaintext, encrypted

    /// A plaintext SQLite file starts with "SQLite format 3\0"; an SQLCipher file starts with random salt.
    public static func of(_ url: URL) -> LedgerFileState {
        guard let h = try? FileHandle(forReadingFrom: url) else { return .missing }
        defer { try? h.close() }
        let head = (try? h.read(upToCount: 16)) ?? Data()
        if head.isEmpty { return .missing }
        return head == Data("SQLite format 3\0".utf8) ? .plaintext : .encrypted
    }
}

/// Applying and checking a key on a raw handle — the single place every connection goes through.
enum LedgerCipher {
    /// Key the connection, prove the cipher is really present, and prove the key opens the file.
    /// Throws instead of ever leaving a connection that would read or write plaintext.
    nonisolated static func apply(_ key: LedgerKey, to handle: OpaquePointer) throws {
        guard sqlite3_exec(handle, "PRAGMA key = \(key.pragmaValue);", nil, nil, nil) == SQLITE_OK else {
            throw LedgerEncryptionError.cipherUnavailable
        }
        // Without SQLCipher, `PRAGMA key` is silently ignored — cipher_version is the proof it is not.
        guard let version = scalarText(handle, "PRAGMA cipher_version;"), !version.isEmpty else {
            throw LedgerEncryptionError.cipherUnavailable
        }
        // The first real read fails with SQLITE_NOTADB when the key is wrong.
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(handle, "SELECT count(*) FROM sqlite_master;", -1, &stmt, nil) == SQLITE_OK,
              sqlite3_step(stmt) == SQLITE_ROW else {
            throw LedgerEncryptionError.wrongKey
        }
    }

    nonisolated static func scalarText(_ handle: OpaquePointer, _ sql: String) -> String? {
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, sqlite3_step(stmt) == SQLITE_ROW,
              let t = sqlite3_column_text(stmt, 0) else { return nil }
        return String(cString: t)
    }

    nonisolated static func scalarInt(_ handle: OpaquePointer, _ sql: String) -> Int64? {
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        return sqlite3_column_int64(stmt, 0)
    }

    nonisolated static func quote(_ path: String) -> String { "'" + path.replacingOccurrences(of: "'", with: "''") + "'" }

    /// A PLAINTEXT working copy of a ledger (encrypted with `key`, or plaintext when nil), read
    /// without modifying it. Only for the owner-archive test harnesses, which boot a throwaway
    /// copy of the live ledger; boot then encrypts that copy with the test key.
    static func plaintextCopy(from source: URL, key: LedgerKey?, to destination: URL) throws {
        try? FileManager.default.removeItem(at: destination)
        var src: OpaquePointer?
        guard sqlite3_open_v2(source.path, &src, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK, let db = src else {
            sqlite3_close(src)
            throw LedgerEncryptionError.conversionFailed("the ledger could not be opened")
        }
        defer { sqlite3_close(db) }
        if let key, LedgerFileState.of(source) == .encrypted { try apply(key, to: db) }
        let userVersion = scalarInt(db, "PRAGMA user_version;") ?? 0
        for sql in ["ATTACH DATABASE \(quote(destination.path)) AS plaincopy KEY '';",
                    "SELECT sqlcipher_export('plaincopy');",
                    "PRAGMA plaincopy.user_version = \(userVersion);",
                    "DETACH DATABASE plaincopy;"] {
            var err: UnsafeMutablePointer<CChar>?
            if sqlite3_exec(db, sql, nil, nil, &err) != SQLITE_OK {
                let m = err.map { String(cString: $0) } ?? "unknown"
                sqlite3_free(err)
                try? FileManager.default.removeItem(at: destination)
                throw LedgerEncryptionError.conversionFailed(m)
            }
        }
    }

    /// Speed PERF-40 torrent (owner 2026-11-23) — not tested yet. Copy a ledger file keyed with `key` into `destination`
    /// keyed with `newKey` (both raw 256-bit keys), integrity-checked — a team swarm shard is published under its own
    /// piece key and re-keyed to this Mac's ledger key before the merge attaches it. Plaintext never touches the disk.
    nonisolated static func rekeyedCopy(from source: URL, key: LedgerKey, to destination: URL, newKey: LedgerKey?) throws {
        let fm = FileManager.default
        try? fm.removeItem(at: destination)
        var src: OpaquePointer?
        // Speed torrent test phase (2026-11-23) — defect fixed: ATTACH inherits the connection's open flags, so a READONLY
        // source connection could never create the re-keyed target ("unable to open database") and every swarm piece failed
        // to merge. READWRITE | CREATE as in plaintextCopy / encrypt; the source is this Mac's own fetched copy (never the
        // folder's), and only read.
        guard sqlite3_open_v2(source.path, &src, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK, let db = src else {
            sqlite3_close(src)
            throw LedgerEncryptionError.conversionFailed("the shard could not be opened")
        }
        defer { sqlite3_close(db) }
        try apply(key, to: db)
        let userVersion = scalarInt(db, "PRAGMA user_version;") ?? 0
        // A nil new key: this Mac's ledger is not encrypted, so neither is the copy it attaches.
        let keyClause = newKey.map { "\"x'\($0.hex)'\"" } ?? "''"
        for sql in ["ATTACH DATABASE \(quote(destination.path)) AS rekeyed KEY \(keyClause);",
                    "SELECT sqlcipher_export('rekeyed');",
                    "PRAGMA rekeyed.user_version = \(userVersion);",
                    "DETACH DATABASE rekeyed;"] {
            var err: UnsafeMutablePointer<CChar>?
            if sqlite3_exec(db, sql, nil, nil, &err) != SQLITE_OK {
                let m = err.map { String(cString: $0) } ?? "unknown"
                sqlite3_free(err)
                try? fm.removeItem(at: destination)
                throw LedgerEncryptionError.conversionFailed(m)
            }
        }
        var check: OpaquePointer?
        defer { sqlite3_close(check) }
        guard sqlite3_open_v2(destination.path, &check, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let c = check else {
            try? fm.removeItem(at: destination)
            throw LedgerEncryptionError.conversionFailed("the re-keyed shard did not open")
        }
        if let newKey { do { try apply(newKey, to: c) } catch {
            try? fm.removeItem(at: destination)
            throw error
        } }
        guard scalarText(c, "PRAGMA quick_check;") == "ok" else {
            try? fm.removeItem(at: destination)
            throw LedgerEncryptionError.conversionFailed("the re-keyed shard did not verify")
        }
    }

    /// iOS gap C03 — a new, empty database file keyed with `key` (a case package's ledger is built in it, then re-keyed to
    /// the export passphrase by `exportCopy`; plaintext never touches the disk).
    nonisolated static func createKeyed(at url: URL, key: LedgerKey) throws {
        try? FileManager.default.removeItem(at: url)
        var h: OpaquePointer?
        guard sqlite3_open_v2(url.path, &h, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK, let db = h else {
            sqlite3_close(h)
            throw LedgerEncryptionError.conversionFailed("the package ledger could not be created")
        }
        defer { sqlite3_close(db) }
        try apply(key, to: db)
        guard sqlite3_exec(db, "CREATE TABLE IF NOT EXISTS package_info (k TEXT PRIMARY KEY NOT NULL, v TEXT);", nil, nil, nil) == SQLITE_OK else {
            throw LedgerEncryptionError.conversionFailed("the package ledger could not be written")
        }
    }

    /// ALCOA ALC-21 — run statements with text/blob/real binds on a keyed ledger file (a rotation writes its record into the
    /// re-keyed copy before the swap, so a crash can never leave a rotated ledger without it). Raw sqlite3 stays here, as
    /// for the other file-level conversions.
    enum Bind { case text(String), blob(Data), real(Double), integer(Int64) }
    nonisolated static func execute(on url: URL, key: LedgerKey, _ statements: [(String, [Bind])]) throws {
        var h: OpaquePointer?
        guard sqlite3_open_v2(url.path, &h, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let db = h else {
            sqlite3_close(h)
            throw LedgerEncryptionError.conversionFailed("the re-keyed ledger could not be opened")
        }
        defer { sqlite3_close(db) }
        try apply(key, to: db)
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        guard sqlite3_exec(db, "BEGIN IMMEDIATE;", nil, nil, nil) == SQLITE_OK else { throw LedgerEncryptionError.conversionFailed("could not begin") }
        for (sql, binds) in statements {
            var st: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK, let stmt = st else {
                let m = String(cString: sqlite3_errmsg(db))
                sqlite3_finalize(st); _ = sqlite3_exec(db, "ROLLBACK;", nil, nil, nil)
                throw LedgerEncryptionError.conversionFailed(m)
            }
            for (i, b) in binds.enumerated() {
                let idx = Int32(i + 1)
                switch b {
                case .text(let t): sqlite3_bind_text(stmt, idx, t, -1, transient)
                case .blob(let d): _ = d.withUnsafeBytes { sqlite3_bind_blob(stmt, idx, $0.baseAddress, Int32(d.count), transient) }
                case .real(let r): sqlite3_bind_double(stmt, idx, r)
                case .integer(let n): sqlite3_bind_int64(stmt, idx, n)
                }
            }
            let rc = sqlite3_step(stmt)
            sqlite3_finalize(stmt)
            guard rc == SQLITE_DONE else {
                let m = String(cString: sqlite3_errmsg(db))
                _ = sqlite3_exec(db, "ROLLBACK;", nil, nil, nil)
                throw LedgerEncryptionError.conversionFailed(m)
            }
        }
        guard sqlite3_exec(db, "COMMIT;", nil, nil, nil) == SQLITE_OK else { throw LedgerEncryptionError.conversionFailed("could not commit") }
    }

    /// W4-6 — the iPhone/iPad snapshot: copy `source` (encrypted with `key`, or plaintext when nil)
    /// into `destination` encrypted with a PASSPHRASE the person chose, so this Mac's raw key never
    /// leaves it. SQLCipher derives the page key from the passphrase (PBKDF2-HMAC-SHA512).
    /// The copy is reopened with the passphrase and integrity-checked before it is returned.
    /// Speed PERF-25 (owner 2026-11-23) — not tested yet. `progress` (0…1, estimated from the copy's size against the
    /// source's) is reported while SQLCipher writes, through SQLite's progress handler (about every 64k VM steps).
    static func exportCopy(from source: URL, key: LedgerKey?, to destination: URL, passphrase: String,
                           progress: (@Sendable (Double) -> Void)? = nil) throws {
        let fm = FileManager.default
        try? fm.removeItem(at: destination)
        var src: OpaquePointer?
        guard sqlite3_open_v2(source.path, &src, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK, let db = src else {
            sqlite3_close(src)
            throw LedgerEncryptionError.conversionFailed("the snapshot copy could not be opened")
        }
        defer { sqlite3_close(db) }
        let reporter = progress.map { ExportProgress(destination: destination, total: StreamingFileCopy.stamp(source)?.size ?? 0, report: $0) }
        let context = reporter.map { Unmanaged.passRetained($0) }
        defer {
            sqlite3_progress_handler(db, 0, nil, nil)
            context?.release()
            progress?(1)
        }
        if let context {
            sqlite3_progress_handler(db, 65_536, { ctx in
                guard let ctx else { return 0 }
                Unmanaged<ExportProgress>.fromOpaque(ctx).takeUnretainedValue().tick()
                return 0
            }, context.toOpaque())
        }
        if let key { try apply(key, to: db) }
        let userVersion = scalarInt(db, "PRAGMA user_version;") ?? 0
        for sql in ["ATTACH DATABASE \(quote(destination.path)) AS passcopy KEY \(quote(passphrase));",
                    "SELECT sqlcipher_export('passcopy');",
                    "PRAGMA passcopy.user_version = \(userVersion);",
                    "DETACH DATABASE passcopy;"] {
            var err: UnsafeMutablePointer<CChar>?
            if sqlite3_exec(db, sql, nil, nil, &err) != SQLITE_OK {
                let m = err.map { String(cString: $0) } ?? "unknown"
                sqlite3_free(err)
                try? fm.removeItem(at: destination)
                throw LedgerEncryptionError.conversionFailed(m)
            }
        }
        var check: OpaquePointer?
        defer { sqlite3_close(check) }
        guard sqlite3_open_v2(destination.path, &check, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let c = check,
              sqlite3_exec(c, "PRAGMA key = \(quote(passphrase));", nil, nil, nil) == SQLITE_OK,
              scalarText(c, "PRAGMA quick_check;") == "ok", LedgerFileState.of(destination) == .encrypted else {
            try? fm.removeItem(at: destination)
            throw LedgerEncryptionError.conversionFailed("the passphrase-protected copy did not verify")
        }
    }
}

public enum LedgerEncryptionMigrator {
    public struct Report: Sendable, Equatable {
        public let tables: Int
        public let rows: Int64
    }

    static func pendingURL(_ url: URL) -> URL { url.appendingPathExtension("plaintext-pending") }
    static func stagingURL(_ url: URL) -> URL { url.appendingPathExtension("encrypting") }

    /// Finish or undo a swap a previous launch did not complete. Safe to call every launch.
    public static func recoverInterruptedSwap(at url: URL) {
        let fm = FileManager.default
        let pending = pendingURL(url)
        guard fm.fileExists(atPath: pending.path) else {
            try? fm.removeItem(at: stagingURL(url))          // an unfinished export; the plaintext is intact
            return
        }
        if LedgerFileState.of(url) == .encrypted {
            // The encrypted file is in place (it verified before the swap began): finish removing the plaintext.
            removeWithSidecars(pending)
            KalsmritikoshLog.storage.notice("Ledger encryption: finished removing the previous unencrypted file")
        } else {
            // The swap stopped before the encrypted file arrived: put the plaintext back.
            try? fm.removeItem(at: url)
            try? fm.moveItem(at: pending, to: url)
            KalsmritikoshLog.storage.notice("Ledger encryption: restored the unencrypted ledger after an interrupted swap")
        }
    }

    /// Convert a plaintext ledger at `url` to an encrypted one with `key`. No-op unless it is plaintext.
    @discardableResult
    public static func encryptIfPlaintext(at url: URL, key: LedgerKey) throws -> Report? {
        recoverInterruptedSwap(at: url)
        guard LedgerFileState.of(url) == .plaintext else { return nil }
        let fm = FileManager.default
        let staging = stagingURL(url)
        try? fm.removeItem(at: staging)

        var src: OpaquePointer?
        guard sqlite3_open_v2(url.path, &src, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, let db = src else {
            sqlite3_close(src)
            throw LedgerEncryptionError.conversionFailed("the ledger could not be opened")
        }
        var closed = false
        defer { if !closed { sqlite3_close(db) } }
        guard let version = LedgerCipher.scalarText(db, "PRAGMA cipher_version;"), !version.isEmpty else {
            throw LedgerEncryptionError.cipherUnavailable
        }
        // (SQLITE_OPEN_CREATE above: ATTACH inherits the connection's flags, and the encrypted
        // target does not exist yet.) Fold the WAL into the main file so the export sees every committed row.
        _ = sqlite3_exec(db, "PRAGMA wal_checkpoint(TRUNCATE);", nil, nil, nil)
        let before = try counts(db)
        let userVersion = LedgerCipher.scalarInt(db, "PRAGMA user_version;") ?? 0

        let attach = "ATTACH DATABASE \(LedgerCipher.quote(staging.path)) AS encrypted KEY \(key.pragmaValue);"
        for sql in [attach, "SELECT sqlcipher_export('encrypted');", "PRAGMA encrypted.user_version = \(userVersion);", "DETACH DATABASE encrypted;"] {
            var err: UnsafeMutablePointer<CChar>?
            if sqlite3_exec(db, sql, nil, nil, &err) != SQLITE_OK {
                let m = err.map { String(cString: $0) } ?? "unknown"
                sqlite3_free(err)
                try? fm.removeItem(at: staging)
                throw LedgerEncryptionError.conversionFailed(m)
            }
        }
        sqlite3_close(db); closed = true

        // Verify the encrypted copy on its own before anything is replaced.
        var enc: OpaquePointer?
        guard sqlite3_open_v2(staging.path, &enc, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let e = enc else {
            sqlite3_close(enc); try? fm.removeItem(at: staging)
            throw LedgerEncryptionError.conversionFailed("the encrypted copy could not be opened")
        }
        do {
            try LedgerCipher.apply(key, to: e)
            guard LedgerCipher.scalarText(e, "PRAGMA quick_check;") == "ok" else { throw LedgerEncryptionError.conversionFailed("the encrypted copy failed its integrity check") }
            guard LedgerCipher.scalarInt(e, "PRAGMA user_version;") == userVersion else { throw LedgerEncryptionError.conversionFailed("the schema version did not carry over") }
            let after = try counts(e)
            guard after == before else { throw LedgerEncryptionError.conversionFailed("row counts differ after encryption") }
        } catch {
            sqlite3_close(e); try? fm.removeItem(at: staging)
            throw error
        }
        sqlite3_close(e)
        guard LedgerFileState.of(staging) == .encrypted else {
            try? fm.removeItem(at: staging)
            throw LedgerEncryptionError.conversionFailed("the new file is not encrypted")
        }

        // Swap: plaintext aside → encrypted in → plaintext (and its WAL/SHM) removed.
        let pending = pendingURL(url)
        try? fm.removeItem(at: pending)
        try fm.moveItem(at: url, to: pending)
        for side in ["-wal", "-shm"] {
            let s = URL(fileURLWithPath: url.path + side)
            if fm.fileExists(atPath: s.path) { try? fm.moveItem(at: s, to: URL(fileURLWithPath: pending.path + side)) }
        }
        try fm.moveItem(at: staging, to: url)
        removeWithSidecars(pending)
        let rows = before.values.reduce(0, +)
        KalsmritikoshLog.storage.notice("Ledger encrypted: \(before.count, privacy: .public) tables, \(rows, privacy: .public) rows verified")
        return Report(tables: before.count, rows: rows)
    }

    /// Row count per ordinary table (virtual FTS tables are rebuilt from their content tables).
    static func counts(_ db: OpaquePointer) throws -> [String: Int64] {
        var names: [String] = []
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT name FROM sqlite_master WHERE type='table' AND sql NOT LIKE 'CREATE VIRTUAL%' AND name NOT LIKE 'sqlite_%';", -1, &stmt, nil) == SQLITE_OK else {
            throw LedgerEncryptionError.conversionFailed(String(cString: sqlite3_errmsg(db)))
        }
        while sqlite3_step(stmt) == SQLITE_ROW { if let t = sqlite3_column_text(stmt, 0) { names.append(String(cString: t)) } }
        sqlite3_finalize(stmt)
        var out: [String: Int64] = [:]
        for n in names {
            guard let c = LedgerCipher.scalarInt(db, "SELECT count(*) FROM \"\(n.replacingOccurrences(of: "\"", with: "\"\""))\";") else {
                throw LedgerEncryptionError.conversionFailed("could not count \(n)")
            }
            out[n] = c
        }
        return out
    }

    private static func removeWithSidecars(_ url: URL) {
        let fm = FileManager.default
        for p in [url.path, url.path + "-wal", url.path + "-shm"] where fm.fileExists(atPath: p) {
            try? fm.removeItem(atPath: p)
        }
    }
}

/// Speed PERF-25 (owner 2026-11-23) — not tested yet. The progress of a passphrase export: the copy's size so far over the
/// source's size (SQLCipher writes the copy page by page), reported when it moved by at least 1 %.
private nonisolated final class ExportProgress: @unchecked Sendable {
    let destination: URL
    let total: Int64
    let report: @Sendable (Double) -> Void
    private var last = -1.0
    init(destination: URL, total: Int64, report: @escaping @Sendable (Double) -> Void) {
        self.destination = destination; self.total = total; self.report = report
    }
    func tick() {
        guard total > 0, let size = StreamingFileCopy.stamp(destination)?.size else { return }
        let p = min(0.99, Double(size) / Double(total))
        if p - last >= 0.01 { last = p; report(p) }
    }
}
