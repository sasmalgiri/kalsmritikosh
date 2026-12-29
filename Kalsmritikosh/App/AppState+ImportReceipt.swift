//
//  AppState+ImportReceipt.swift
//  Kalsmritikosh
//
//  W5 (owner 2026-12-18) — the per-import receipt behind the sidebar (ImportReceipt): the latest import's receipt until it
//  is dismissed, the recent imports for later, and the actions on an item that failed or needs review — Open original and
//  Retry recognition. (Request replacement belongs to a case — a request for a better copy is made to a case's source —
//  so the sidebar points to the case's "Which files, and why…" list for it rather than offering it here.)
//

import Foundation
import os
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

extension AppState {

    /// The receipt of one import (nil: no ledger, or no such run).
    func importReceipt(run: UUID) async -> ImportReceipt? {
        guard let db = database else { return nil }
        do { return try await ImportReceiptLoader(database: db).receipt(run: run) } catch {
            KalsmritikoshLog.app.error("Import receipt unreadable: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// The latest import and its signature (cheap; polled by the sidebar).
    func latestImportRun() async -> (run: UUID, signature: String)? {
        guard let db = database else { return nil }
        do {
            let loader = ImportReceiptLoader(database: db)
            guard let run = try await loader.recentRuns(limit: 1).first, let sig = try await loader.signature(run: run) else { return nil }
            return (run, sig)
        } catch {
            KalsmritikoshLog.app.error("Latest import unreadable: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// The recent imports' receipts, newest first (dismissed ones included — a dismissed receipt is still reachable).
    func recentImportReceipts(limit: Int = 10) async -> [ImportReceipt] {
        guard let db = database else { return [] }
        do {
            let loader = ImportReceiptLoader(database: db)
            var out: [ImportReceipt] = []
            for run in try await loader.recentRuns(limit: limit) {
                if let r = try await loader.receipt(run: run) { out.append(r) }
            }
            return out
        } catch {
            KalsmritikoshLog.app.error("Recent imports unreadable: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// Open the exact original of an item: its recorded version when there is one, else the file where it was imported from
    /// (shown in the Finder). Returns a sentence when it could not be opened.
    func openImportedOriginal(_ item: ImportReceiptItem) async -> String? {
        if let version = item.sourceVersionID, let unlock = protectedSourceUnlock {
            do {
                let url = try await unlock.inspectOriginal(sourceVersionID: version)
                guard NSWorkspace.shared.open(url) else { return String(localized: "The original cannot be opened now.", bundle: L10n.bundle) }
                return nil
            } catch {
                KalsmritikoshLog.app.error("Import receipt: original not opened: \(error.localizedDescription, privacy: .public)")
                return String(localized: "The exact original could not be opened (\(error.localizedDescription)). Nothing else was opened in its place.", bundle: L10n.bundle)
            }
        }
        #if canImport(AppKit)
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
        #else
        // No Finder on iPhone and iPad: the file itself is shown when it can be, else the person is told.
        guard NSWorkspace.shared.open(URL(fileURLWithPath: item.path)) else { return String(localized: "The original cannot be opened now.", bundle: L10n.bundle) }
        #endif
        return nil
    }

    /// Read an item again: a version already in the library is re-read (recognition included); a file that failed to be
    /// taken in is read again from where it was imported. Returns what happened, in one sentence.
    func retryImportedItem(_ item: ImportReceiptItem) async -> String {
        if let version = item.sourceVersionID, let ingest {
            do {
                _ = try await ingest.ensureUpgrade(sourceVersionID: version, goal: .evidenceReady, execution: .foreground)
                let outcome = try await ingest.reprocess(sourceVersionID: version)
                return outcome == .upToDate
                    ? String(localized: "Already read with the current reader — nothing changed. Open the original to check the pages listed.", bundle: L10n.bundle)
                    : String(localized: "Read again.", bundle: L10n.bundle)
            } catch {
                KalsmritikoshLog.app.error("Import receipt: re-read failed: \(error.localizedDescription, privacy: .public)")
                return String(localized: "Could not read it again: \(error.localizedDescription). The original and everything read before are kept.", bundle: L10n.bundle)
            }
        }
        return await readAgain(URL(fileURLWithPath: item.path))
    }
}
