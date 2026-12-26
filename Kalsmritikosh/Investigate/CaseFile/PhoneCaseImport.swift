//
//  PhoneCaseImport.swift
//  Kalsmritikosh
//
//  iOS completion instructions 2026-12-13 §7 S7 — the Mac receives a case made on an iPhone or iPad. Two ways, both
//  starting from the signed, encrypted package the phone made (SyncCore/CaseTransfer.swift):
//
//  • Read it — `readPhoneCases`: the package is opened and checked (the phone's signature, the passphrase) and shown as it
//    is: title, question, members, items with their SHA-256, findings with their decisions, chronology. Nothing is stored.
//  • Import it — `importPhoneCase`: an explicit, authorised import into a case on this Mac. The person needs work rights in
//    that case (CaseAccessPolicy). Every original is written, byte for byte, into a folder the person chose, named with its
//    SHA-256 and checked against the digest the phone recorded at receipt — never edited, never overwritten (a file already
//    there with the same bytes is reported as already present). The case's question, people and dated events come in
//    through the documented exchange (`ime-case-exchange`, importExchange): stamped with their phone identifiers, so a second
//    import matches them instead of doubling them. The phone's findings and decisions are listed in the receipt, not turned
//    into Mac decisions. The package itself is never changed.
//

import Foundation
import CryptoKit
import os

public nonisolated struct PhoneCaseOriginal: Sendable, Equatable {
    public let evidenceTitle: String
    public let part: Int
    public let sha256: String
    public let file: URL
    /// A file with the same bytes was already in the folder (nothing written).
    public let alreadyPresent: Bool
}

public nonisolated struct PhoneCaseImportReceipt: Sendable, Equatable {
    public let packageID: UUID
    public let phoneCaseID: UUID
    public let phoneDevice: String
    public let originals: [PhoneCaseOriginal]
    public let exchange: CaseExchangeReceipt
    /// The phone's findings, as text with their decision (not decisions on this Mac).
    public let findingsListed: [String]
}

public nonisolated enum PhoneCaseImportError: Error, Equatable, Sendable {
    case package(String), caseNotInPackage, originalChanged(String)
    /// Locked-Mac handling (2026-12-21): the Mac is locked, so an original could not be written with its file protection
    /// (nothing is wrong with the package; unlock the Mac and import again).
    case macLocked
}

extension CaseFileRepository {

    /// Open a phone package read-only: every case in it, as the phone holds it. Nothing is stored.
    nonisolated static func readPhoneCases(_ folder: URL, passphrase: String) throws -> (device: SyncDeviceInfo, cases: [CaseTransferSummary]) {
        do {
            let opened = try CaseTransferPackage.open(folder, passphrase: passphrase)
            return (opened.header.sender, opened.manifest.cases.map(CaseTransferSummary.init))
        } catch let e as CaseTransferError {
            throw PhoneCaseImportError.package(String(describing: e))
        }
    }

    /// The explicit, authorised import of one phone case into `caseID` on this Mac (work rights needed), with the originals
    /// kept byte for byte in `originalsFolder`.
    public func importPhoneCase(caseID: UUID, package folder: URL, passphrase: String, phoneCaseID: UUID, originalsFolder: URL,
                                actor: String, at date: Date = Date()) async throws -> PhoneCaseImportReceipt {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let opened: (header: CaseTransferHeader, manifest: CaseTransferManifest, key: SymmetricKey)
        do { opened = try CaseTransferPackage.open(folder, passphrase: passphrase) } catch let e as CaseTransferError {
            throw PhoneCaseImportError.package(String(describing: e))
        }
        guard let c = opened.manifest.cases.first(where: { $0.caseID == phoneCaseID }) else { throw PhoneCaseImportError.caseNotInPackage }
        let summary = CaseTransferSummary(c)
        let originals = try Self.keepOriginals(c, summary, from: folder, key: opened.key, into: originalsFolder)
        let exchange = try await importExchange(caseID: caseID, data: try CaseExchange.encode(Self.exchangeDocument(summary, date)), actor: actor, at: date)
        let findings = summary.findings.map { "\($0.question) — \($0.text) [r\($0.revision): \($0.decision ?? "no decision")]" }
        return PhoneCaseImportReceipt(packageID: opened.manifest.packageID, phoneCaseID: phoneCaseID, phoneDevice: opened.header.sender.name,
                                      originals: originals, exchange: exchange, findingsListed: findings)
    }

    /// Each item's newest parts, decrypted, checked against the recorded SHA-256 and written once (named by the digest).
    nonisolated static func keepOriginals(_ c: CaseTransferCase, _ summary: CaseTransferSummary, from folder: URL, key: SymmetricKey,
                                          into destination: URL) throws -> [PhoneCaseOriginal] {
        let fm = FileManager.default
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        let objects = Dictionary(c.objects.map { ($0.file, $0) }, uniquingKeysWith: { a, _ in a })
        var out: [PhoneCaseOriginal] = []
        for e in summary.evidence {
            for (i, p) in e.parts.enumerated() {
                guard let o = objects[p.file], o.included else { continue }
                let target = destination.appendingPathComponent("\(p.sha256.prefix(16))-\(i + 1).original")
                if fm.fileExists(atPath: target.path) {
                    guard (try? CaseTransferPackage.sha256(of: target)) == p.sha256 else { throw PhoneCaseImportError.originalChanged(target.lastPathComponent) }
                    out.append(PhoneCaseOriginal(evidenceTitle: e.title, part: i + 1, sha256: p.sha256, file: target, alreadyPresent: true))
                    continue
                }
                let temp = destination.appendingPathComponent(".\(UUID().uuidString).partial")
                do { try CaseTransferPackage.extract(o, from: folder, key: key, to: temp) } catch CaseTransferError.deviceLocked {
                    try? fm.removeItem(at: temp)
                    KalsmritikoshLog.ui.error("Phone case import stopped: the Mac is locked (an original's protected copy was refused)")
                    throw PhoneCaseImportError.macLocked
                } catch {
                    try? fm.removeItem(at: temp)
                    KalsmritikoshLog.ui.error("Phone case import: an original did not open or match: \(String(describing: error), privacy: .private)")
                    throw PhoneCaseImportError.originalChanged(p.file)
                }
                try fm.moveItem(at: temp, to: target)
                out.append(PhoneCaseOriginal(evidenceTitle: e.title, part: i + 1, sha256: p.sha256, file: target, alreadyPresent: false))
            }
        }
        return out
    }

    /// The phone case's question, people and dated events as an `ime-case-exchange` document (stable phone identifiers).
    nonisolated static func exchangeDocument(_ s: CaseTransferSummary, _ date: Date) -> CaseExchange.Document {
        var records: [CaseExchange.Record] = []
        if !s.question.isEmpty {
            records.append(CaseExchange.Record(id: "phone-case-" + s.caseID.uuidString.lowercased(), kind: "question", text: s.question, date: nil, role: nil, sources: []))
        }
        for p in s.people {
            let text = p.description.isEmpty ? p.name : p.name + " — " + p.description
            records.append(CaseExchange.Record(id: "phone-person-" + p.id.lowercased(), kind: "person", text: text, date: nil, role: nil, sources: []))
        }
        for e in s.chronology {
            let money = [e.amount, e.currency].compactMap { $0 }.joined(separator: " ")
            let text = money.isEmpty ? e.what : e.what + " (" + money + ")"
            records.append(CaseExchange.Record(id: "phone-event-" + e.id.lowercased(), kind: "event", text: text, date: e.day, role: nil, sources: []))
        }
        return CaseExchange.Document(format: CaseExchange.format, version: CaseExchange.version, sourceSystem: "kalsmritikosh-iphone-ipad",
                                     exportedAt: ISO8601DateFormatter().string(from: date), caseTitle: s.title, records: records, relationships: [])
    }
}
