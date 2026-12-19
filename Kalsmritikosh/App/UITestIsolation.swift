//
//  UITestIsolation.swift
//  Kalsmritikosh
//
//  Track C (owner 2026-12-06: "a thorough automated UI check") — DEBUG ONLY; see the comment inside `#if DEBUG` below.
//

#if DEBUG
// The UI tests launch the real app with `--ui-test --acceptance-case`: the acceptance fixture gives a disposable ledger and
// folder (never the owner's), and this file keeps the owner's PREFERENCES safe. At a `--ui-test` launch the app's preference
// domain is saved to a backup file and cleared, so each run starts as a first launch; at the next launch WITHOUT `--ui-test`
// the backup is put back and removed. A test killed mid-run therefore never leaves the owner's settings changed for long.
import Foundation
import os

enum UITestIsolation {
    static let argument = "--ui-test"
    static var isActive: Bool { CommandLine.arguments.contains(argument) }

    static var backupURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("ui-test-preferences-backup.plist")
    }

    private static let done = OSAllocatedUnfairLock(initialState: false)

    /// Run once, before any preference is read.
    static func prepare() {
        guard done.withLock({ let was = $0; $0 = true; return !was }) else { return }
        guard let domain = Bundle.main.bundleIdentifier else { return }
        let fm = FileManager.default
        if isActive {
            if !fm.fileExists(atPath: backupURL.path) {
                let current = UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
                do {
                    try fm.createDirectory(at: backupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                    let data = try PropertyListSerialization.data(fromPropertyList: current, format: .binary, options: 0)
                    try data.write(to: backupURL, options: .atomic)
                } catch {
                    KalsmritikoshLog.app.error("UI test: preferences not backed up, run refused to clear them: \(String(describing: error), privacy: .private)")
                    return
                }
            }
            UserDefaults.standard.setPersistentDomain([:], forName: domain)
        } else if fm.fileExists(atPath: backupURL.path) {
            do {
                let data = try Data(contentsOf: backupURL)
                if let saved = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
                    UserDefaults.standard.setPersistentDomain(saved, forName: domain)
                }
                try fm.removeItem(at: backupURL)
                KalsmritikoshLog.app.info("UI test: the preferences saved before a UI test run were put back")
            } catch {
                KalsmritikoshLog.app.error("UI test: preferences backup not restored: \(String(describing: error), privacy: .private)")
            }
        }
    }
}
#endif
