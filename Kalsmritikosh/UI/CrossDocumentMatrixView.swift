//
//  CrossDocumentMatrixView.swift
//  Kalsmritikosh
//
//  Ask one question across EVERY document at once and see what each source says,
//  as a cited table of verbatim passages. Deterministic full-text match — no
//  model, nothing summarized-away. The cross-source review lawyers/journalists
//  reach for, done evidence-first.
//

import SwiftUI
import os
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

public struct CrossDocumentMatrixView: View {
    @Environment(AppState.self) private var appState
    @State private var query: String = ""
    @State private var rows: [CrossDocMatrixRow] = []
    @State private var searching = false
    @State private var didRun = false
    /// S14 (SRC-01) — a passage's source opens through the pinned path (its version, checked), never the current file.
    @State private var openTarget: CitationOpenTarget?
    @State private var openedPassage: OpenedSource?

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if searching {
                ProgressView("Matching every document…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if rows.isEmpty {
                emptyState
            } else {
                results
            }
        }
        .padding(16)
        .navigationTitle("Cross-Document Matrix")
        .sheet(item: $openTarget) { target in CitationSourceSheet(target: target) { openTarget = nil } }
        .sheet(item: $openedPassage) { opened in CitedPassageSheet(opened: opened) { openedPassage = nil } }
        .toolbar {
            if !rows.isEmpty {
                ToolbarItem {
                    Menu {
                        Button {
                            exportMarkdown()
                        } label: {
                            Label("Markdown table", systemImage: "tablecells")
                        }
                        Button {
                            exportReceipt()
                        } label: {
                            Label("Verifiable receipt (.json)", systemImage: "checkmark.seal")
                        }
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ask across every document")
                .font(.title3.bold())
            Text("One question, one row per source — the best-matching passage from each document, verbatim and cited. No summarizing, no guessing.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("e.g. termination clause, payment terms, non-disclosure…", text: $query)
                    .textFieldStyle(.plain)
                    .onSubmit { run() }
                if !query.isEmpty {
                    Button { query = ""; rows = []; didRun = false } label: { Label("Clear", systemImage: "xmark.circle.fill").labelStyle(.iconOnly).foregroundStyle(.secondary) }.buttonStyle(.plain)
                }
                Button("Search all") { run() }
                    .buttonStyle(.borderedProminent)
                    .disabled(query.trimmingCharacters(in: .whitespaces).count < 2)
                    .guidance(GuidanceTip("Search all",
                                          what: "Asks your question across every document at once and returns one cited answer per source — the cross-document matrix.",
                                          enabledWhen: "Type at least two characters to search for."),
                              enabled: query.trimmingCharacters(in: .whitespaces).count >= 2)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Color.primary.opacity(0.05), in: Capsule())
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.grid.3x3.topleft.filled")
                .scaledFont(34, relativeTo: .largeTitle).foregroundStyle(.secondary)
            Text(didRun ? "No document mentions that." : "Enter a topic to see what each document says.")
                .foregroundStyle(.secondary)
            Text(didRun
                 ? "Try a person, an amount, or a phrase that appears in the files — or add more files."
                 : "Ask one question across every document at once — e.g. a party name, a clause, a payment.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button {
                SurfaceOpener.open(.sources)
            } label: { Label("Add your files", systemImage: "folder") }
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(rows.count) sources mention “\(query)”")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            List(rows) { row in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text").foregroundStyle(Theme.brand)
                        Text(row.filename).font(.subheadline.weight(.semibold))
                            .lineLimit(1).truncationMode(.middle)
                        if let page = row.pageNumber {
                            Text("p.\(page)").font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let date = row.date {
                            Text(date, style: .date).font(.caption2).foregroundStyle(.secondary)
                        }
                        Button {
                            openSource(row)
                        } label: { Label("Open", systemImage: "arrow.up.forward.square").labelStyle(.iconOnly) }
                        .buttonStyle(.borderless).controlSize(.small)
                        .help("Open the version this passage was read from, at the passage")
                    }
                    Text(row.passage)
                        .font(.callout)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .padding(.vertical, 4)
            }
            .listStyle(.inset)
        }
    }

    private func run() {
        let q = query
        searching = true
        Task {
            let result = await appState.crossDocumentMatrix(query: q)
            await MainActor.run {
                self.rows = result
                self.searching = false
                self.didRun = true
            }
        }
    }

    private func openSource(_ row: CrossDocMatrixRow) {
        Task { @MainActor in
            switch await CitedSourceOpening.resolve(appState, objectID: row.objectID, sourceVersionID: row.sourceVersionID,
                                                    quote: row.passage, blockID: row.evidenceBlockID) {
            case .viewer(let target): openTarget = target
            case .passage(let opened): openedPassage = opened
            }
        }
    }

    private func exportMarkdown() {
        #if canImport(AppKit)
        let md: String
        switch ProtectedExport.prepare(CrossDocumentMatrix.markdown(query: query, rows: rows)) {
        case .success(let safe): md = safe
        case .failure(let refusal): refusal.present(); return
        }
        let panel = NSSavePanel.makeForSaving()
        if let mdType = UTType(filenameExtension: "md") { panel.allowedContentTypes = [mdType] }
        let safe = query.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        panel.nameFieldStringValue = "matrix-\(safe.isEmpty ? "results" : safe).md"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Deep dive batch 4: checked again at write — a source protected while the panel was open still stops the file.
        Task { @MainActor in
            if case .failure(let refusal) = await ProtectedExport.writeRechecked(md, to: url, refuseIfPresent: false,
                                                                                names: { try await appState.protectedNamesNow() }) {
                KalsmritikoshLog.ui.error("Matrix export refused at write")
                refusal.present()
            }
        }
        #endif
    }

    /// Export a tamper-evident receipt: each source row becomes a claim pinned to
    /// its verbatim passage + SHA-256, linked in a hash chain anyone can re-check.
    private func exportReceipt() {
        #if canImport(AppKit)
        let capturedRows = rows
        let q = query
        Task {
            // Bind each entry to the source file's custody hash (court-grade).
            let ids = Set(capturedRows.map(\.objectID))
            let hashes = (try? await appState.objects?.sourceHashes(for: ids)) ?? [:]
            let drafts = capturedRows.map { r -> ReceiptDraft in
                var source = r.pageNumber.map { "\(r.filename) (p.\($0))" } ?? r.filename
                if let h = hashes[r.objectID] { source += " [sha256:\(h)]" }
                return ReceiptDraft(claim: "\"\(q)\" appears in \(r.filename)", source: source, date: r.date, passage: r.passage)
            }
            let sealed = VerifiableReceipt.seal(title: "Cross-document matrix: \(q)", drafts: drafts)
            let json = ReceiptSigner.exportJSON(sealed)
            let chosen: URL? = await MainActor.run {
                if case .failure(let refusal) = ProtectedExport.prepare(json, refuseIfPresent: true) { refusal.present(); return nil }
                let panel = NSSavePanel.makeForSaving()
                if let jsonType = UTType(filenameExtension: "json") { panel.allowedContentTypes = [jsonType] }
                let safe = q.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
                panel.nameFieldStringValue = "receipt-\(safe.isEmpty ? "results" : safe).json"
                panel.canCreateDirectories = true
                guard panel.runModal() == .OK, let url = panel.url else { return nil }
                return url
            }
            guard let url = chosen else { return }
            // Deep dive batch 4: checked again at write (a sealed receipt is refused, never altered).
            if case .failure(let refusal) = await ProtectedExport.writeRechecked(json, to: url, refuseIfPresent: true,
                                                                                names: { try await appState.protectedNamesNow() }) {
                KalsmritikoshLog.ui.error("Matrix receipt export refused at write")
                await MainActor.run { refusal.present() }
            }
        }
        #endif
    }
}
