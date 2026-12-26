//
//  ReferenceShelfView.swift
//  Kalsmritikosh
//
//  Unified path SEARCH-17 (owner 2026-11-22) — not tested yet. The reference shelf: folders of reference
//  documents (acts, rules, manuals) the person adds. Answers quote them in their own labelled block;
//  they never count as evidence in your documents or in a case.
//

import SwiftUI
import os
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

struct ReferenceShelfView: View {
    @Environment(AppState.self) private var appState
    let onDone: () -> Void
    @State private var folders: [ReferenceShelfRepository.Folder] = []
    @State private var documents: [UUID: [ReferenceShelfRepository.DocumentSummary]] = [:]
    @State private var working = false
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Reference shelf").font(.title3.bold())
                Spacer()
                Button("Done", action: onDone).keyboardShortcut(.cancelAction)
            }
            Text("Add folders of reference documents — laws, rules, manuals, guidelines. When your documents don't answer a question, or you ask what a rule or term means, the answer shows matching passages from the shelf in a separate block labelled “From your reference shelf”. Shelf documents are never treated as evidence and never become part of a case.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button { addFolder() } label: { Label("Add a folder…", systemImage: "folder.badge.plus") }
                    .disabled(working)
                Button { reread() } label: { Label("Read again", systemImage: "arrow.clockwise") }
                    .disabled(working || folders.isEmpty)
                    .help("Read changed files in every shelf folder again.")
                if working { ProgressView().controlSize(.small) }
            }
            if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
            if folders.isEmpty {
                Text("The shelf is empty.").foregroundStyle(.secondary)
            }
            List {
                ForEach(folders) { f in
                    Section {
                        ForEach(documents[f.id] ?? []) { d in
                            HStack {
                                Image(systemName: d.status == "read" ? "doc.text" : "exclamationmark.triangle")
                                    .foregroundStyle(d.status == "read" ? Color.secondary : Color.orange)
                                Text(d.title).lineLimit(1)
                                Spacer()
                                Text(Self.statusLine(d))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    } header: {
                        HStack {
                            Text(f.label)
                            Spacer()
                            Button("Remove from shelf", role: .destructive) { remove(f) }
                                .buttonStyle(.borderless).font(.caption)
                                .help("Take this folder off the shelf. Your files are not touched.")
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
        .padding(16)
        .platformFrame(minWidth: 620, minHeight: 460)
        .task { await reload() }
    }

    private func reload() async {
        guard let shelf = appState.referenceShelf else { return }
        do {
            let fs = try await shelf.folders()
            var docs: [UUID: [ReferenceShelfRepository.DocumentSummary]] = [:]
            for f in fs { docs[f.id] = try await shelf.documents(folderID: f.id) }
            folders = fs; documents = docs
        } catch {
            KalsmritikoshLog.ui.error("Reference shelf view: \(String(describing: error), privacy: .public)")
            message = String(localized: "The shelf could not be read.", bundle: L10n.bundle)
        }
    }

    private func summary(_ r: ReferenceShelfReader.Report?) -> String {
        guard let r else { return String(localized: "The shelf could not be updated.", bundle: L10n.bundle) }
        var parts = [String(localized: "Read \(r.read) documents; \(r.unchanged) unchanged; \(r.unreadable) could not be read.", bundle: L10n.bundle,
                            comment: "Reference shelf update: documents read, documents unchanged, documents that could not be read")]
        if r.skippedNotDocuments > 0 {
            parts.append(String(localized: "\(r.skippedNotDocuments) files were not documents and were left out.", bundle: L10n.bundle))
        }
        if r.stoppedAtLimit {
            parts.append(String(localized: "Stopped at \(ReferenceShelfReader.fileLimit) files.", bundle: L10n.bundle, comment: "Reference shelf: the file limit that was reached"))
        }
        return parts.joined(separator: " ")
    }

    /// The right-hand status of one shelf document: its passage count when read, else why it was not.
    private static func statusLine(_ d: ReferenceShelfRepository.DocumentSummary) -> String {
        if d.status == "read" {
            return String(localized: "\(d.passageCount) passages", bundle: L10n.bundle, comment: "Reference shelf: passages read from one document")
        }
        if let detail = d.detail { return detail }
        return String(localized: "Could not be read", bundle: L10n.bundle)
    }

    private func addFolder() {
        #if canImport(AppKit)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Add to shelf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        working = true
        Task {
            let report = await appState.addReferenceShelfFolder(url)
            message = summary(report)
            await reload()
            working = false
        }
        #endif
    }

    private func reread() {
        working = true
        Task {
            message = summary(await appState.rereadReferenceShelf())
            await reload()
            working = false
        }
    }

    private func remove(_ f: ReferenceShelfRepository.Folder) {
        guard let shelf = appState.referenceShelf else { return }
        Task {
            do { try await shelf.removeFolder(id: f.id) } catch {
                KalsmritikoshLog.ui.error("Reference shelf remove failed: \(String(describing: error), privacy: .public)")
                message = String(localized: "The folder could not be removed.", bundle: L10n.bundle)
            }
            await reload()
        }
    }
}
