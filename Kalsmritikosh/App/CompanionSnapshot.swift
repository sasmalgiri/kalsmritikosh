//
//  CompanionSnapshot.swift
//  Kalsmritikosh
//
//  W4-6 (Mac side) — a signed, read-only snapshot of the ledger for a future
//  iPhone/iPad viewer. No sync service and no network: the user carries the
//  snapshot folder over (AirDrop, Files, a disk).
//
//    <name>.kalsnapshot/
//      <ledger>.sqlite        consistent copy (SQLite Online Backup, inside the Database actor),
//                             re-encrypted with a passphrase the person sets at export (W2-7)
//      <originals…>           optional: source files, so citations can open on the device
//      kalsnapshot-sources.json  file id → snapshot-relative path of each included original
//      manifest.json          every file's size + SHA-256 (BackupService)
//      signature.json         ECDSA P-256 over SHA-256(manifest.json) with this Mac's key
//
//  `verify` checks the signature AND every file against the manifest; a changed
//  byte anywhere, or a different signer, fails. The iPhone/iPad viewer is the
//  KalsmritikoshViewer target; it asks for the passphrase after verifying.
//

import Foundation
import CryptoKit
import os

nonisolated enum CompanionSnapshotCheck: Sendable, Equatable {
    case valid(fingerprint: String, keyStore: String, files: Int)
    case unsigned
    case badSignature
    case damaged(String)
}

nonisolated enum CompanionSnapshot {
    static let algorithm = "ECDSA-P256-SHA256"
    static let signatureName = "signature.json"

    static func sign(folder: URL) throws {
        guard let key = ConformanceSigningKey.loadOrGenerateBackend() else { throw CocoaError(.featureUnsupported) }
        let manifest = try Data(contentsOf: folder.appendingPathComponent(BackupService.manifestName))
        let digest = Data(SHA256.hash(data: manifest))
        let sig = try key.signature(for: digest)
        let obj: [String: String] = [
            "algorithm": algorithm,
            "manifestSHA256": digest.map { String(format: "%02x", $0) }.joined(),
            "publicKey": key.publicKey.x963Representation.base64EncodedString(),
            "value": sig.derRepresentation.base64EncodedString(),
            "signedAt": ISO8601DateFormatter().string(from: Date()),
            "keyStore": key.assurance
        ]
        try JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys, .prettyPrinted])
            .write(to: folder.appendingPathComponent(signatureName))
    }

    static func verify(folder: URL) -> CompanionSnapshotCheck {
        guard let manifest = try? Data(contentsOf: folder.appendingPathComponent(BackupService.manifestName)) else {
            return .damaged("manifest.json is missing")
        }
        guard let sigData = try? Data(contentsOf: folder.appendingPathComponent(signatureName)) else { return .unsigned }
        guard let obj = try? JSONSerialization.jsonObject(with: sigData) as? [String: String],
              obj["algorithm"] == algorithm,
              let keyData = obj["publicKey"].flatMap({ Data(base64Encoded: $0) }),
              let valueData = obj["value"].flatMap({ Data(base64Encoded: $0) }),
              let pub = try? P256.Signing.PublicKey(x963Representation: keyData),
              let sig = try? P256.Signing.ECDSASignature(derRepresentation: valueData),
              pub.isValidSignature(sig, for: Data(SHA256.hash(data: manifest))) else { return .badSignature }
        guard let (m, verdict) = try? BackupService().inspect(backupFolder: folder) else { return .damaged("manifest.json is unreadable") }
        guard verdict.ok else {
            let names = verdict.corrupt + verdict.missing + verdict.unsafe
            return .damaged("files do not match the manifest: " + names.prefix(5).joined(separator: ", "))
        }
        let fp = SHA256.hash(data: keyData).map { String(format: "%02x", $0) }.joined().prefix(16)
        return .valid(fingerprint: String(fp), keyStore: obj["keyStore"] ?? "unknown", files: m.entries.count)
    }
}

extension AppState {
    /// Shortest passphrase accepted for a snapshot's ledger copy.
    static let minimumSnapshotPassphrase = 8

    /// Write a signed snapshot of the whole library into `parent` (the personal archive; package format 2 — iOS gap C02:
    /// originals and their names encrypted inside). The case package and the choice between the two are in
    /// CompanionPackageExport.swift.
    func exportCompanionSnapshot(to parent: URL, includeOriginals: Bool, passphrase: String) async throws -> String {
        try await exportCompanionPackage(to: parent, scope: .personalArchive, includeOriginals: includeOriginals, passphrase: passphrase)
    }
}
