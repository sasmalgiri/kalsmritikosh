//
//  CaseStoreKeyRotation.swift
//  KalsmritikoshViewer
//
//  iOS completion instructions 2026-12-13 §7 S7 — key rotation for the phone's case store. A new random store key replaces
//  the old one for the database (SQLCipher rekey) and for every object (each re-encrypted under the new files key). The
//  order survives a crash at any point, and the next open finishes or abandons the rotation once:
//
//    1. rotation.pending ← the new key sealed with the OLD key (both stay recoverable)
//    2. objects-next/    ← every object re-encrypted under the new files key (objects/ untouched)
//    3. PRAGMA rekey     (atomic: the database now opens only with the new key)
//    4. keychain         ← the new key
//    5. objects-next/ takes objects/'s place; rotation.pending removed
//
//  The old recovery kit no longer opens the store after step 3; the store records the rotation, and the screen asks for a
//  new kit until one is made. Keys never leave the device; the keychain item is the same one (CaseStore.swift, ST-29).
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif
import CryptoKit
import Security

extension CaseStore {

    var rotationFile: URL { root.appendingPathComponent("rotation.pending") }
    var nextObjectsURL: URL { root.appendingPathComponent("objects-next", isDirectory: true) }
    var oldObjectsURL: URL { root.appendingPathComponent("objects-old", isDirectory: true) }

    nonisolated static func opens(_ path: String, _ key: Data) -> Bool { (try? CaseSQL(path: path, key: key)) != nil }

    /// Rotate the store key. Refused while an admission is unfinished (its plan is sealed with the current files key).
    func rotateKey(at date: Date = Date()) -> CaseOutcome<Void> {
        outcome("rotate") {
            let db = try ledger()
            guard let oldFiles = filesKey, let old = try keyring.load() else { throw CaseUnavailable(reason: .keyMissing, intended: nil) }
            let fm = FileManager.default
            let staged = (try? fm.contentsOfDirectory(atPath: stagingURL.path)) ?? []
            guard staged.isEmpty else { throw CaseUnavailable(reason: .interrupted, intended: "staging") }
            var bytes = [UInt8](repeating: 0, count: 32)
            guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw CaseUnavailable(reason: .keyMissing, intended: nil) }
            let new = Data(bytes)
            let newFiles = Self.filesKey(for: new)
            // 1
            try SyncCrypto.seal(new, key: SymmetricKey(data: old)).write(to: rotationFile, options: .atomic)
            // 2
            try? fm.removeItem(at: nextObjectsURL)
            try fm.createDirectory(at: nextObjectsURL, withIntermediateDirectories: true)
            let scratch = stagingURL.appendingPathComponent("rotation-plain")
            defer { try? fm.removeItem(at: scratch) }
            for name in try fm.contentsOfDirectory(atPath: objectsURL.path) {
                try? fm.removeItem(at: scratch)
                try CompanionPackage.decryptFile(objectsURL.appendingPathComponent(name), to: scratch, key: oldFiles)
                try CompanionPackage.encryptFile(scratch, to: nextObjectsURL.appendingPathComponent(name), key: newFiles)
            }
            if CaseStoreFaults.hit(.rotationAfterObjects) { throw CaseStoreSimulatedCrash() }
            // 3 (the rotation is recorded first, inside the database it changes: a crash just after errs towards asking for a new kit)
            try setInfo(db, "key_rotated_at", String(date.timeIntervalSince1970))
            let hex = new.map { String(format: "%02x", $0) }.joined()
            try db.exec("PRAGMA rekey = \"x'\(hex)'\";")
            if CaseStoreFaults.hit(.rotationAfterRekey) { throw CaseStoreSimulatedCrash() }
            // 4
            try keyring.save(new)
            if CaseStoreFaults.hit(.rotationAfterKeySaved) { throw CaseStoreSimulatedCrash() }
            // 5
            swapRotatedObjects()
            try? fm.removeItem(at: rotationFile)
            close()
            guard open() == .ready else { throw CaseUnavailable(reason: .storeUnreadable, intended: "rotate") }
        }
    }

    func swapRotatedObjects() {
        let fm = FileManager.default
        if fm.fileExists(atPath: nextObjectsURL.path) {
            if fm.fileExists(atPath: objectsURL.path) {
                try? fm.removeItem(at: oldObjectsURL)
                try? fm.moveItem(at: objectsURL, to: oldObjectsURL)
            }
            try? fm.moveItem(at: nextObjectsURL, to: objectsURL)
        }
        try? fm.removeItem(at: oldObjectsURL)
    }

    /// At open: a rotation interrupted before the rekey is abandoned (the old key still opens everything); one interrupted
    /// after it is finished with the new key from rotation.pending. Returns the key that opens the store.
    func finishKeyRotation(_ loaded: Data) -> Data {
        let fm = FileManager.default
        guard let sealed = try? Data(contentsOf: rotationFile) else { return loaded }
        let path = databaseURL.path
        if let next = try? SyncCrypto.open(sealed, key: SymmetricKey(data: loaded)) {
            // The keychain still holds the old key.
            if Self.opens(path, loaded) {
                try? fm.removeItem(at: nextObjectsURL)
                try? fm.removeItem(at: rotationFile)
                return loaded
            }
            guard Self.opens(path, next), (try? keyring.save(next)) != nil else { return loaded }
            swapRotatedObjects()
            try? fm.removeItem(at: rotationFile)
            return next
        }
        // The keychain already holds the new key: only the objects' swap may be left.
        guard Self.opens(path, loaded) else { return loaded }
        swapRotatedObjects()
        try? fm.removeItem(at: rotationFile)
        return loaded
    }

    /// The recovery kit predates the last rotation (it no longer opens the store): the screen asks for a new one.
    func recoveryKitOutdated() -> Bool {
        guard let db = database, let r = try? info(db, "key_rotated_at"), let rotated = Double(r) else { return false }
        let made = (try? info(db, "recovery_kit_at")).flatMap { $0 }.flatMap { Double($0) } ?? 0
        return made < rotated
    }
}
