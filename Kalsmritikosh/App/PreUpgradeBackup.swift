//
//  PreUpgradeBackup.swift
//  Kalsmritikosh
//
//  CS2 (owner instructions 2026-12-10, Deep Engineering §2 "Keep a recoverable pre-upgrade backup") — before an existing
//  library is upgraded to a newer schema (v234 adds each case's professional context), a consistent copy of it as it was is
//  kept beside it in "Before update", as an ordinary ledger backup: SQLite's Online Backup snapshot (encrypted with the same
//  key), a manifest with its size and SHA-256 at the OLD schema version, signed when a key is available. It restores through
//  Settings ▸ Backup like any backup (an older schema is migrated forward on restore). Only the newest such copy is kept, so
//  repeated updates do not fill the disk; it is listed with this Mac's backups, so an erasure can name it as still holding
//  what it erased. A new library (schema 0) and a library already current make no copy. A copy that cannot be made (no
//  room, a write error) does not stop the update — the migration itself is atomic — and the person is told.
//

import Foundation
import os

enum PreUpgradeBackup {
    static let folderName = "Before update"

    /// The folder the copy is kept in, beside the ledger.
    static func folder(besideLedgerAt ledgerURL: URL) -> URL {
        ledgerURL.deletingLastPathComponent().appendingPathComponent(folderName, isDirectory: true)
    }

    /// Make the copy when `database` is about to be upgraded. Returns a sentence for the person when the copy could not be
    /// made (nil when it was made, or when nothing is being upgraded).
    static func makeIfUpgrading(database db: Database, ledgerURL: URL, signingKey: LedgerKey?,
                                latest target: Int? = nil, now: Date = Date()) async -> String? {
        let latest = target ?? SchemaMigrations.latestVersion
        let current: Int
        do { current = try await db.currentUserVersion() } catch {
            KalsmritikoshLog.storage.error("Pre-update copy: the schema version could not be read: \(error.localizedDescription, privacy: .private)")
            return nil
        }
        guard current > 0, current < latest else { return nil }
        let fm = FileManager.default
        let parent = folder(besideLedgerAt: ledgerURL)
        let destination = parent.appendingPathComponent("Library at schema \(current) before update to \(latest)", isDirectory: true)
        if fm.fileExists(atPath: destination.appendingPathComponent(BackupService.manifestName).path) { return nil }
        let staging = parent.appendingPathComponent(".writing-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            // Room for one more copy of the ledger (and its write-ahead log) plus a margin.
            let sizes = ["", "-wal"].map { suffix -> Int64 in
                let url = URL(fileURLWithPath: ledgerURL.path + suffix)
                return Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
            if let available = try? parent.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage {
                try BackupService.requireSpace(needed: sizes.reduce(0, +), available: available)
            }
            let snapshot = staging.appendingPathComponent(ledgerURL.lastPathComponent)
            try await db.backupSnapshot(to: snapshot)
            let measured = try BackupService.measure(snapshot)
            let manifest = BackupPlanner.manifest(schemaVersion: current, createdAtEpoch: now.timeIntervalSince1970,
                                                  entries: [BackupEntry(relativePath: snapshot.lastPathComponent, byteSize: measured.byteSize,
                                                                        sha256: measured.sha256, kind: .database)],
                                                  coverage: .ledgerOnly)
            let json = try JSONEncoder().encode(manifest)
            try json.write(to: staging.appendingPathComponent(BackupService.manifestName))
            try BackupService.writeSignature(manifestData: json, key: signingKey, in: staging)
            // Only the newest copy is kept.
            // Compared by name: the listing can spell the same folder differently (/private/var vs /var — on CI run
            // 48731897063 the copy being written was taken for an old one and removed).
            for old in (try? fm.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? []
            where old.lastPathComponent != staging.lastPathComponent {
                do { try fm.removeItem(at: old) } catch {
                    KalsmritikoshLog.storage.error("Pre-update copy: an older copy was not removed: \(error.localizedDescription, privacy: .private)")
                }
            }
            try fm.moveItem(at: staging, to: destination)
            if let unlisted = BackupLog.record(folder: destination, kind: .beforeUpdate, createdAt: now.timeIntervalSince1970, besideLedgerAt: ledgerURL) {
                KalsmritikoshLog.storage.error("Pre-update copy: not listed with this Mac's backups: \(unlisted, privacy: .public)")
            }
            KalsmritikoshLog.storage.info("Pre-update copy kept (schema \(current, privacy: .public) → \(latest, privacy: .public))")
            return nil
        } catch {
            KalsmritikoshLog.storage.error("Pre-update copy failed: \(error.localizedDescription, privacy: .private)")
            do { if fm.fileExists(atPath: staging.path) { try fm.removeItem(at: staging) } } catch {
                KalsmritikoshLog.storage.error("Pre-update copy: the unfinished copy was not removed: \(error.localizedDescription, privacy: .private)")
            }
            return "A copy of your library from before this update could not be kept (\(error.localizedDescription)). Your library was updated as usual; make a backup in Settings ▸ Backup."
        }
    }
}
