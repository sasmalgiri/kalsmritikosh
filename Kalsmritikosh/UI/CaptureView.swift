//
//  CaptureView.swift
//  Kalsmritikosh
//
//  W3-6 — capture into an intake folder inside the app's own container. Drop
//  files or paste text here; each item is saved into Intake/<date>/ with a
//  custody line (when, where it came from, SHA-256 of the saved bytes) appended
//  to intake-custody.jsonl (beside the folder), and the intake folder is read like any source.
//  The app makes no connection. The Services menu (CaptureServices.swift) and the
//  Share extension's inbox drop into this same folder.
//

import SwiftUI
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import CryptoKit
import UniformTypeIdentifiers
import os

nonisolated enum CaptureIntake {
    static var folder: URL? {
        // S18 (QA-14): the test host's own folder, never the owner's intake.
        TestHost.applicationSupport()?.appendingPathComponent("Kalsmritikosh/Intake", isDirectory: true)
    }

    struct Saved: Sendable { let file: URL; let sha256: String }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Save bytes into today's intake folder and append a custody line. Never overwrites.
    static func save(_ data: Data, name: String, origin: String) throws -> Saved {
        guard let root = folder else { throw CocoaError(.fileNoSuchFile) }
        let day = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
        let dir = root.appendingPathComponent(day, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        var target = dir.appendingPathComponent(safe.isEmpty ? "Captured" : safe)
        var n = 2
        while FileManager.default.fileExists(atPath: target.path) {
            let ext = (safe as NSString).pathExtension, stem = (safe as NSString).deletingPathExtension
            target = dir.appendingPathComponent("\(stem) \(n)" + (ext.isEmpty ? "" : ".\(ext)")); n += 1
        }
        try data.write(to: target, options: .withoutOverwriting)
        let digest = sha256(data)
        let line: [String: String] = ["capturedAt": ISO8601DateFormatter().string(from: Date()), "origin": origin,
                                      "file": target.path, "sha256": digest, "bytes": String(data.count)]
        if let json = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys]) {
            // Beside the intake folder, not in it, so the log is not read as a document.
            let log = root.deletingLastPathComponent().appendingPathComponent("intake-custody.jsonl")
            if !FileManager.default.fileExists(atPath: log.path) { FileManager.default.createFile(atPath: log.path, contents: nil) }
            let h = try FileHandle(forWritingTo: log)
            try h.seekToEnd(); try h.write(contentsOf: json + Data("\n".utf8)); try h.close()
        }
        return Saved(file: target, sha256: digest)
    }
}

extension AppState {
    /// W3-6 — register the intake folder as a source once, then read new items. Nil when the
    /// folder could not be registered. Shared by the Capture window, the Services menu and the
    /// Share-extension inbox.
    func readCaptureIntake(arrivals: IntakeArrivalHint? = nil) async -> Int? {
        // N4 — never in the sample case, and silent (no paywall) when nothing paid stands; the files wait.
        guard PaidUse.refusal("read captured items", importing: true) == nil else { return nil }
        guard let folder = CaptureIntake.folder else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let registered = bookmarks.roots.contains { root in
            guard let url = try? bookmarks.resolve(root) else { return false }
            defer { bookmarks.stopAccessing(url) }
            return url.standardizedFileURL == folder.standardizedFileURL
        }
        if !registered {
            do { try bookmarks.register(url: folder) }
            catch {
                KalsmritikoshLog.app.error("Intake source failed: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
        // IN-01 — what this read brings from the intake folder is recorded with its channel (capture unless the caller
        // names the exact files, e.g. the Share inbox).
        return await ingestAllRoots(arrivals: arrivals ?? IntakeArrivalHint(channel: .capture, roots: [folder]))
    }
}

struct CaptureView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var title = ""
    @State private var log: [String] = []
    @State private var targeted = false
    /// Case plan 2026-11-16 (IN-13/14): photos, recordings and videos wait here, previewed, until the person adds them.
    @State private var pending: [CapturePendingItem] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Capture").font(.title3.bold())
            Text("Drop files here, or paste text, to add them to your archive. Each item is saved in the app's intake folder with a custody record (time, origin, SHA-256). Nothing goes online.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6]))
                .foregroundStyle(targeted ? Color.accentColor : .secondary)
                .frame(height: 110)
                .overlay(Text("Drop files").foregroundStyle(.secondary))
                .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                    for p in providers {
                        _ = p.loadObject(ofClass: URL.self) { url, _ in
                            guard let url else { return }
                            Task { @MainActor in captureFile(url) }
                        }
                    }
                    return true
                }
            pendingSection
            TextField("Title for pasted text", text: $title)
            TextEditor(text: $text).font(.body).frame(height: 100)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
            HStack {
                Button("Save text") { captureText() }.disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Read intake now") { Task { await readIntake() } }
                #if os(macOS)
                // The intake folder is in the app's private Library, which the Files app cannot show on iPhone and iPad.
                Button("Show intake folder") { if let f = CaptureIntake.folder { NSWorkspace.shared.activateFileViewerSelecting([f]) } }
                #endif
            }
            List(log, id: \.self) { Text($0).font(.caption2) }.frame(minHeight: 90)
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(16)
        .platformFrame(minWidth: 560, minHeight: 520)
        .task { reloadPending() }
    }

    @ViewBuilder private var pendingSection: some View {
        let waiting = pending.filter { $0.state == .pending }
        if !waiting.isEmpty {
            Text("Waiting for you to check (\(waiting.count))").font(.headline)
            Text("Photos, recordings and videos are not added until you check what was read from them. Correct a line, untick what should be left out, then add the item; the original is kept unchanged and your corrections are saved beside it.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(waiting) { item in pendingRow(item) }
                }
            }
            .frame(maxHeight: 260)
        }
    }

    private func pendingRow(_ item: CapturePendingItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(item.name) · \(item.kind.rawValue) · sha256 \(item.sha256.prefix(12))…").font(.caption.weight(.semibold))
            if let note = item.previewNote { Text(note).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            ForEach(item.lines) { line in
                HStack(spacing: 6) {
                    Toggle("", isOn: Binding(get: { line.kept }, set: { edit(item, line, corrected: line.corrected, kept: $0) }))
                        .toggleStyle(.platformCheckbox).labelsHidden()
                    Text(line.locator).font(.caption2.monospacedDigit()).foregroundStyle(.secondary).frame(width: 150, alignment: .leading)
                    TextField(line.recognised, text: Binding(get: { line.text }, set: { edit(item, line, corrected: $0, kept: line.kept) }))
                        .textFieldStyle(.plain).font(.caption)
                    if line.confidence < 0.5 { Text("uncertain").font(.caption2).foregroundStyle(.orange) }
                }
            }
            HStack {
                Button("Add to archive") { admit(item) }.caseMapControlHelp("Add to archive")
                Button("Discard") { discard(item) }.caseMapControlHelp("Discard")
            }
            .controlSize(.small)
        }
        .padding(8)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
    }

    private func reloadPending() { pending = CapturePendingInbox.standard?.items() ?? [] }

    private func edit(_ item: CapturePendingItem, _ line: CapturePendingItem.Line, corrected: String?, kept: Bool) {
        do { try CapturePendingInbox.standard?.edit(item.id, line: line.id, corrected: corrected, kept: kept); reloadPending() } catch {
            KalsmritikoshLog.app.error("Capture edit failed: \(error.localizedDescription, privacy: .public)")
            log.insert(error.localizedDescription, at: 0)
        }
    }

    private func admit(_ item: CapturePendingItem) {
        guard let inbox = CapturePendingInbox.standard else { return }
        do {
            let r = try inbox.admit(item.id) { data, name, origin in try CaptureIntake.save(data, name: name, origin: origin).file }
            let original = r.original.lastPathComponent
            if let textFile = r.text?.lastPathComponent {
                log.insert(String(localized: "Added \(original) and \(textFile)", bundle: L10n.bundle, comment: "Capture log: the original file and its text file were added"), at: 0)
            } else {
                log.insert(String(localized: "Added \(original)", bundle: L10n.bundle, comment: "Capture log: the file name that was added"), at: 0)
            }
            reloadPending()
            Task { await readIntake() }
        } catch {
            KalsmritikoshLog.app.error("Capture admit failed: \(error.localizedDescription, privacy: .public)")
            log.insert(String(localized: "Not added: \(error.localizedDescription)", bundle: L10n.bundle), at: 0)
        }
    }

    private func discard(_ item: CapturePendingItem) {
        do { try CapturePendingInbox.standard?.discard(item.id); log.insert(String(localized: "Discarded \(item.name); nothing was added.", bundle: L10n.bundle, comment: "Capture log: the file name that was discarded"), at: 0); reloadPending() } catch {
            KalsmritikoshLog.app.error("Capture discard failed: \(error.localizedDescription, privacy: .public)")
            log.insert(error.localizedDescription, at: 0)
        }
    }

    private func captureFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            // IN-13: a photo, recording or video waits for the person to check it; other files are added as before.
            if CapturePendingItem.kind(of: url.lastPathComponent) != .other, let inbox = CapturePendingInbox.standard {
                let item = try inbox.receive(data, name: url.lastPathComponent, origin: "drop: \(url.path)")
                log.insert(String(localized: "\(item.name) is waiting for you to check it (reading it on this Mac…)", bundle: L10n.bundle, comment: "Capture log: the file name waiting to be checked"), at: 0)
                reloadPending()
                Task {
                    let preview = await CapturePreview.make(item, at: inbox.originalURL(item))
                    do { try inbox.setPreview(item.id, lines: preview.lines, note: preview.note) } catch {
                        KalsmritikoshLog.app.error("Capture preview not saved: \(error.localizedDescription, privacy: .public)")
                    }
                    reloadPending()
                }
                return
            }
            let s = try CaptureIntake.save(data, name: url.lastPathComponent, origin: "drop: \(url.path)")
            log.insert(Self.savedLine(s.file.lastPathComponent, sha256: s.sha256), at: 0)
            Task { await readIntake() }
        } catch {
            KalsmritikoshLog.app.error("Capture failed: \(error.localizedDescription, privacy: .public)")
            log.insert(String(localized: "Could not save \(url.lastPathComponent): \(error.localizedDescription)", bundle: L10n.bundle, comment: "Capture log: file name, then the reason"), at: 0)
        }
    }

    private func captureText() {
        let name = (title.trimmingCharacters(in: .whitespaces).isEmpty ? "Note" : title) + ".txt"
        do {
            let s = try CaptureIntake.save(Data(text.utf8), name: name, origin: "pasted text")
            log.insert(Self.savedLine(s.file.lastPathComponent, sha256: s.sha256), at: 0)
            text = ""; title = ""
            Task { await readIntake() }
        } catch {
            KalsmritikoshLog.app.error("Capture failed: \(error.localizedDescription, privacy: .public)")
            log.insert(String(localized: "Could not save the text: \(error.localizedDescription)", bundle: L10n.bundle), at: 0)
        }
    }

    private static func savedLine(_ fileName: String, sha256: String) -> String {
        let shortHash = String(sha256.prefix(12))
        return String(localized: "Saved \(fileName) · sha256 \(shortHash)…", bundle: L10n.bundle, comment: "Capture log: file name, then the start of its SHA-256 fingerprint")
    }

    private func readIntake() async {
        if let n = await appState.readCaptureIntake() { log.insert(String(localized: "Read \(n) new files.", bundle: L10n.bundle), at: 0) }
        else { log.insert(String(localized: "Could not add the intake folder as a source.", bundle: L10n.bundle), at: 0) }
    }
}
