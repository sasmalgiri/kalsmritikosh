//
//  ExportCenterView.swift
//  Kalsmritikosh
//
//  W2-6 — export the timeline, the entity list or a set of sources (from a
//  search or a tag) in any of eight formats, with a pre-flight count first and
//  a signed receipt written beside the file. Core (2026-11-06): CSV, Word and PDF are
//  offered with the "More export formats" switch off; the switch adds the rest.
//

import SwiftUI
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import os

nonisolated enum LedgerExportSubject: String, CaseIterable, Identifiable, Sendable {
    case timeline, entities, sources
    var id: String { rawValue }
    var label: String {
        switch self {
        case .timeline: return "Timeline"
        case .entities: return "People, organisations and other entities"
        case .sources: return "Source documents (search or tag)"
        }
    }
}

extension AppState {
    func exportTable(_ subject: LedgerExportSubject, query: String, limit: Int = 50_000) async -> LedgerExportTable? {
        guard let database else { return nil }
        do {
            switch subject {
            case .timeline:
                let rows = try await database.query("""
                    SELECT e.date, e.kind, e.title, COALESCE(e.summary, ''), f.url, e.confidence
                    FROM events e JOIN knowledge_objects ko ON ko.id = e.source_object_id JOIN files f ON f.id = ko.file_id
                    ORDER BY e.date LIMIT ?;
                    """, [.integer(Int64(limit))])
                let iso = ISO8601DateFormatter()
                var t = LedgerExportTable(title: "Timeline", columns: ["Date", "Kind", "Event", "Summary", "Source", "Confidence"],
                                    rows: [], sources: [], passages: [])
                for r in rows {
                    let source = r.string(4).flatMap { URL(string: $0)?.lastPathComponent } ?? ""
                    let summary = r.string(3) ?? ""
                    t.rows.append([r.date(0).map { iso.string(from: $0) } ?? "", r.string(1) ?? "", r.string(2) ?? "",
                                   summary, source, String(format: "%.2f", r.double(5) ?? 0)])
                    t.sources.append(source); t.passages.append(summary.isEmpty ? (r.string(2) ?? "") : summary)
                }
                t.originals = Array(repeating: nil, count: t.rows.count)
                return t
            case .entities:
                let rows = try await database.query("""
                    SELECT e.kind, e.value, COUNT(m.id), COUNT(DISTINCT m.source_object_id),
                           (SELECT f.url FROM entity_mentions m2 JOIN knowledge_objects ko ON ko.id = m2.source_object_id
                              JOIN files f ON f.id = ko.file_id WHERE m2.entity_id = e.id LIMIT 1),
                           (SELECT m3.surface FROM entity_mentions m3 WHERE m3.entity_id = e.id LIMIT 1)
                    FROM entities e LEFT JOIN entity_mentions m ON m.entity_id = e.id
                    GROUP BY e.id ORDER BY COUNT(m.id) DESC LIMIT ?;
                    """, [.integer(Int64(limit))])
                var t = LedgerExportTable(title: "Entities", columns: ["Name", "Kind", "Mentions", "Documents", "Example source"],
                                    rows: [], sources: [], passages: [])
                for r in rows {
                    let source = r.string(4).flatMap { URL(string: $0)?.lastPathComponent } ?? ""
                    t.rows.append([r.string(1) ?? "", r.string(0) ?? "", String(r.int(2) ?? 0), String(r.int(3) ?? 0), source])
                    t.sources.append(source); t.passages.append(r.string(5) ?? (r.string(1) ?? ""))
                }
                t.originals = Array(repeating: nil, count: t.rows.count)
                return t
            case .sources:
                let trimmed = query.trimmingCharacters(in: .whitespaces)
                var ids: [UUID]
                if trimmed.hasPrefix("#") {
                    ids = (try? await tagsRepository?.subjects(taggedWith: String(trimmed.dropFirst()), kind: .object)) ?? []
                } else {
                    ids = await documentsMatching(trimmed)
                }
                ids = Array(ids.prefix(limit))
                var t = LedgerExportTable(title: "Sources: \(trimmed)", columns: ["Document", "Type", "Modified", "Path", "Text"],
                                    rows: [], sources: [], passages: [])
                var originals: [URL?] = []
                let iso = ISO8601DateFormatter()
                for start in stride(from: 0, to: ids.count, by: 400) {
                    let slice = Array(ids[start..<min(start + 400, ids.count)])
                    let marks = slice.map { _ in "?" }.joined(separator: ",")
                    for r in try await database.query("""
                        SELECT f.url, ko.source_type, f.modified_at, ko.content FROM knowledge_objects ko JOIN files f ON f.id = ko.file_id
                        WHERE ko.id IN (\(marks)) ORDER BY f.modified_at;
                        """, slice.map { .uuid($0) }) {
                        let url = r.string(0).flatMap(URL.init(string:))
                        let text = r.string(3) ?? ""
                        t.rows.append([url?.lastPathComponent ?? "", r.string(1) ?? "", r.date(2).map { iso.string(from: $0) } ?? "",
                                       url?.path ?? "", text])
                        t.sources.append(url?.lastPathComponent ?? ""); t.passages.append(String(text.prefix(2000)))
                        originals.append(url)
                    }
                }
                t.originals = originals
                return t
            }
        } catch {
            KalsmritikoshLog.app.error("Export table failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}

struct ExportCenterView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var subject: LedgerExportSubject = .timeline
    @State private var format: LedgerExportFormat = .csv
    @State private var query = ""
    @State private var table: LedgerExportTable?
    @State private var preflight: LedgerExportPreflight?
    @State private var status: String?
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Export").font(.title3.bold())
            Picker("What", selection: $subject) { ForEach(LedgerExportSubject.allCases) { Text($0.label).tag($0) } }
                .accessibilityIdentifier("exportCenter.subject")
            if subject == .sources {
                TextField("Search (e.g. type:email org:acme) or #tag", text: $query)
                    .accessibilityIdentifier("exportCenter.query")
            }
            Picker("Format", selection: $format) {
                ForEach(LedgerExportFormat.offered(specialistOn: ProductModuleFlags.isEnabled(.exportFormats))
                    .filter { !$0.needsOriginals || subject == .sources }) { Text($0.label).tag($0) }
            }
            .accessibilityIdentifier("exportCenter.format")
            if !ProductModuleFlags.isEnabled(.exportFormats) {
                Text("PDF, Word and CSV are always available. mbox, EML, TIFF, Excel, Markdown, JSON and HTML come with “More export formats” in Settings ▸ Modules. Case reports are exported from the case file.")
                    .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Check") { Task { await check() } }
                    .disabled(working || (subject == .sources && query.trimmingCharacters(in: .whitespaces).isEmpty))
                    .accessibilityIdentifier("exportCenter.check")
                Button("Export…") { Task { await export() } }
                    .disabled(working || preflight == nil)
                    .accessibilityIdentifier("exportCenter.export")
            }
            if let preflight { Text(preflight.summary).font(.callout) }
            if let status { Text(status).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("exportCenter.status") }
            Text("A signed receipt (.receipt.json) is kept for every export, one entry per row, so anyone can check the file was not changed — beside the file when macOS allows it, otherwise in the app's Export receipts folder.")
                .font(.caption2).foregroundStyle(.secondary)
            Spacer()
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(16)
        .platformFrame(minWidth: 560, minHeight: 380)
        #if os(macOS)
        .onExitCommand { dismiss() }   // Esc closes it, as the sheet's former second Done did
        #endif
        .onChange(of: subject) { _, _ in preflight = nil; table = nil; if subject != .sources && format.needsOriginals { format = .csv } }
        .onChange(of: format) { _, _ in preflight = nil }
        .onChange(of: query) { _, _ in preflight = nil }
    }

    /// The export's receipt beside the file when the sandbox allows it; otherwise in the app's own "Export receipts" folder.
    /// GUI walk 2026-12-09 (route 19): macOS lets the app write only the file the person chose in the save panel, so the
    /// receipt beside it was refused and the status said "Export failed" although the export had been written.
    /// Returns the sentence that says where the receipt is.
    static func writeReceipt(_ data: Data, besideExport url: URL) -> String {
        let beside = url.appendingPathExtension("receipt.json")
        do {
            try data.write(to: beside, options: .atomic)
            return String(localized: "Its receipt is beside it (\(beside.lastPathComponent)).", bundle: L10n.bundle)
        } catch {
            KalsmritikoshLog.app.info("Export receipt not allowed beside the file: \(error.localizedDescription, privacy: .public)")
        }
        do {
            // The unit-test host is this app in the same container: it keeps its receipts in its own temporary folder (QA-14).
            let base = TestHost.isActive
                ? FileManager.default.temporaryDirectory.appendingPathComponent("test-host-export-receipts", isDirectory: true)
                : try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            let folder = base.appendingPathComponent("Export receipts", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let kept = folder.appendingPathComponent("\(url.lastPathComponent) \(stamp).receipt.json")
            try data.write(to: kept, options: .atomic)
            return String(localized: "macOS lets the app write only the file you chose, so its receipt is kept in the app's Export receipts folder (\(kept.lastPathComponent)).", bundle: L10n.bundle)
        } catch {
            KalsmritikoshLog.app.error("Export receipt could not be kept: \(error.localizedDescription, privacy: .public)")
            return String(localized: "Its receipt could not be written (\(error.localizedDescription)); the export itself is complete.", bundle: L10n.bundle)
        }
    }

    private func check() async {
        working = true; defer { working = false }
        status = nil
        table = await appState.exportTable(subject, query: query)
        guard let table else { status = String(localized: "Could not read the library.", bundle: L10n.bundle); preflight = nil; return }
        preflight = LedgerExportRenderer.preflight(table, format: format)
    }

    private func export() async {
        guard let table else { return }
        let panel = NSSavePanel.makeForSaving()
        panel.nameFieldStringValue = "\(table.title.replacingOccurrences(of: "/", with: "-")).\(format.fileExtension)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        working = true; defer { working = false }
        let fmt = format
        // Speed PERF-30 (owner 2026-11-23) — not tested yet. Written straight to the file (mbox / .eml ZIP streamed).
        let result = await Task.detached { () -> Result<(Int, [String]), Error> in
            var missing: [String] = []
            do { return .success((try LedgerExportRenderer.renderToFile(table, format: fmt, url: url, missing: &missing), missing)) } catch {
                return .failure(error)
            }
        }.value
        do {
            let (written, missing) = try result.get()
            guard written > 0 || table.rows.isEmpty else { status = String(localized: "Nothing could be written in this format.", bundle: L10n.bundle); return }
            let sealed = VerifiableReceipt.seal(title: "Export: \(table.title) (\(fmt.label))", drafts: LedgerExportRenderer.receiptDrafts(table).filter { !Set(missing).contains($0.source) })
            let receiptPlace = Self.writeReceipt(Data(ReceiptSigner.exportJSON(sealed).utf8), besideExport: url)
            TrustedTimestamps.stampReceiptIfEnabled(appState.database, seal: sealed.seal)   // ALCOA ALC-12 (off by default)
            let exported = table.rows.count - missing.count
            var text = String(localized: "Exported \(exported) of \(table.rows.count) rows to \(url.lastPathComponent).", bundle: L10n.bundle) + " " + receiptPlace
                + PlatformExportPlace.sentence
            if !missing.isEmpty {
                var list = missing.prefix(5).joined(separator: ", ")
                if missing.count > 5 { list += " " + String(localized: "and \(missing.count - 5) more", bundle: L10n.bundle) }
                text += " " + String(localized: "Not exported (no readable original email): \(list).", bundle: L10n.bundle)
            }
            status = text
        } catch {
            KalsmritikoshLog.app.error("Export failed: \(error.localizedDescription, privacy: .public)")
            status = String(localized: "Export failed: \(error.localizedDescription)", bundle: L10n.bundle)
        }
    }
}
