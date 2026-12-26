//
//  ImportReceiptViews.swift
//  Kalsmritikosh
//
//  W5 (owner 2026-12-18) — the import receipt in the sidebar: "Processing finished • 10 of 10 files accounted for", the
//  outcomes, pages and items inside counted separately, and every item that failed or needs review by name and page with
//  Open original and Retry recognition. It stays until dismissed; "Recent imports…" shows it (and earlier ones) again later.
//  It does not hide when the reading stage changes: it is read from the durable run record, not from the live counters.
//

import SwiftUI
import os

/// The words of a receipt (testable without a view).
nonisolated enum ImportReceiptText {
    static func headline(_ r: ImportReceipt) -> String {
        r.active
            ? String(localized: "Processing • \(r.accountedFor) of \(r.total) files accounted for", bundle: L10n.bundle,
                     comment: "Import receipt while running: files with a recorded outcome, of the import's files.")
            : String(localized: "Processing finished • \(r.accountedFor) of \(r.total) files accounted for", bundle: L10n.bundle,
                     comment: "Import receipt when the import is over: files with a recorded outcome, of the import's files.")
    }

    /// "9 fully read • 1 file needs review" (only the outcomes that occurred, in precedence order; cancellations apart).
    static func outcomes(_ r: ImportReceipt) -> String {
        var parts: [String] = []
        let read = r.count(.fullyRead), review = r.count(.needsReview), unreadable = r.count(.unreadable), failed = r.count(.failed)
        let skipped = r.count(.skipped), cancelled = r.count(.cancelled), reading = r.count(.inProgress)
        if read > 0 { parts.append(String(localized: "\(read) fully read", bundle: L10n.bundle)) }
        if review > 0 {
            parts.append(review == 1 ? String(localized: "1 file needs review", bundle: L10n.bundle)
                                     : String(localized: "\(review) files need review", bundle: L10n.bundle))
        }
        if unreadable > 0 { parts.append(String(localized: "\(unreadable) unreadable", bundle: L10n.bundle, comment: "Import receipt: files taken in whose content could not be read.")) }
        if failed > 0 { parts.append(String(localized: "\(failed) failed", bundle: L10n.bundle, comment: "Import receipt: files the import could not take in.")) }
        if skipped > 0 { parts.append(String(localized: "\(skipped) skipped", bundle: L10n.bundle, comment: "Import receipt: files not read in this import (already held, duplicate, deferred).")) }
        if cancelled > 0 { parts.append(String(localized: "\(cancelled) cancelled", bundle: L10n.bundle, comment: "Import receipt: files the import stopped before reading.")) }
        if reading > 0 { parts.append(String(localized: "\(reading) still being read", bundle: L10n.bundle)) }
        return parts.joined(separator: " • ")
    }

    /// Pages and items inside, counted apart from the files ("" when neither is known).
    static func extents(_ r: ImportReceipt) -> String {
        var parts: [String] = []
        if r.pages > 0 { parts.append(String(localized: "Pages: \(r.pages)", bundle: L10n.bundle, comment: "Import receipt: pages recorded across the import.")) }
        if r.childObjects > 0 { parts.append(String(localized: "Items inside files: \(r.childObjects)", bundle: L10n.bundle, comment: "Import receipt: messages and attachments inside the imported files.")) }
        return parts.joined(separator: " • ")
    }

    /// "scan-receipt-unreadable.pdf • Page 1 • No text detected" — one line per page needing review, or the item's reason.
    static func lines(_ item: ImportReceiptItem) -> [String] {
        switch item.outcome {
        case .needsReview where !item.attentionPages.isEmpty:
            return item.attentionPages.prefix(6).map { p in
                let finding = p.finding == .noTextDetected
                    ? String(localized: "No text detected", bundle: L10n.bundle, comment: "Import receipt: a page where no text was found (not proof it is blank).")
                    : String(localized: "Read with low certainty", bundle: L10n.bundle, comment: "Import receipt: a page recognised from an image or garbled.")
                return String(localized: "\(item.name) • Page \(p.page) • \(finding)", bundle: L10n.bundle, comment: "File name, page number, what was found on it.")
            } + (item.attentionPages.count > 6 ? [String(localized: "\(item.name) • and \(item.attentionPages.count - 6) more pages", bundle: L10n.bundle)] : [])
        case .failed:
            return [String(localized: "\(item.name) • Not imported: \(item.reason ?? "no reason recorded")", bundle: L10n.bundle)]
        case .unreadable:
            return [String(localized: "\(item.name) • Taken in, but its content could not be read: \(item.reason ?? "no reason recorded")", bundle: L10n.bundle)]
        default:
            return [String(localized: "\(item.name) • Needs review: \(item.reason ?? "no reason recorded")", bundle: L10n.bundle)]
        }
    }

    /// What follows from the outcome for the case's comparisons.
    static func consequence(_ item: ImportReceiptItem) -> String {
        switch item.outcome {
        case .needsReview:
            return item.attentionPages.count == 1
                ? String(localized: "This page was excluded from text comparisons.", bundle: L10n.bundle)
                : String(localized: "These pages were excluded from text comparisons.", bundle: L10n.bundle)
        default:
            return String(localized: "Nothing of this file is in text comparisons.", bundle: L10n.bundle)
        }
    }
}

/// The sidebar's import receipt: the latest import, until dismissed.
struct ImportReceiptCard: View {
    @Environment(AppState.self) private var appState
    @State private var receipt: ImportReceipt?
    @State private var signature: String?
    @State private var dismissed = false
    @State private var showingRecent = false
    @State private var status: String?
    @State private var working = false

    private var dismissals: ImportReceiptDismissals { ImportReceiptDismissals() }

    var body: some View {
        Group {
            if let r = receipt, !dismissed {
                card(r)
            } else if receipt != nil {
                Button(String(localized: "Recent imports…", bundle: L10n.bundle)) { showingRecent = true }
                    .buttonStyle(.platformLink).font(.caption2)
                    .accessibilityIdentifier("sidebar.importReceipt.recent")
            }
        }
        .task {
            // Polled like the activity panel, but the full receipt is read only when the run's record changed.
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
        .sheet(isPresented: $showingRecent) { RecentImportsSheet { showingRecent = false } }
    }

    private func refresh() async {
        guard let latest = await appState.latestImportRun() else { return }
        guard latest.signature != signature || receipt?.id != latest.run else { return }
        signature = latest.signature
        receipt = await appState.importReceipt(run: latest.run)
        dismissed = dismissals.isDismissed(latest.run)
    }

    private func card(_ r: ImportReceipt) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: r.attention.isEmpty ? "checkmark.circle" : "exclamationmark.triangle")
                    .foregroundStyle(r.attention.isEmpty ? Color.green : Color.orange)
                    .accessibilityHidden(true)
                Text(ImportReceiptText.headline(r)).font(.caption.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("sidebar.importReceipt.headline")
                Spacer(minLength: 0)
            }
            Text(ImportReceiptText.outcomes(r)).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("sidebar.importReceipt.outcomes")
            let extents = ImportReceiptText.extents(r)
            if !extents.isEmpty { Text(extents).font(.caption2).foregroundStyle(.secondary) }
            ForEach(r.attention.prefix(3)) { item in ImportReceiptItemRow(item: item, status: $status, working: $working) }
            if r.attention.count > 3 {
                Text(String(localized: "and \(r.attention.count - 3) more — see Recent imports", bundle: L10n.bundle)).font(.caption2).foregroundStyle(.secondary)
            }
            if let status { Text(status).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 10) {
                Button(String(localized: "Recent imports…", bundle: L10n.bundle)) { showingRecent = true }
                    .accessibilityIdentifier("sidebar.importReceipt.recent")
                Spacer(minLength: 0)
                if !r.active {
                    Button(String(localized: "Dismiss", bundle: L10n.bundle)) {
                        dismissals.dismiss(r.id)
                        dismissed = true
                    }
                    .accessibilityIdentifier("sidebar.importReceipt.dismiss")
                    .help(String(localized: "Hides this receipt. It stays under Recent imports.", bundle: L10n.bundle))
                }
            }
            .buttonStyle(.platformLink).font(.caption2)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sidebar.importReceipt")
    }
}

/// One item needing a person: its lines, what follows for comparisons, and the actions.
struct ImportReceiptItemRow: View {
    @Environment(AppState.self) private var appState
    let item: ImportReceiptItem
    @Binding var status: String?
    @Binding var working: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(ImportReceiptText.lines(item), id: \.self) { line in
                Text(line).font(.caption2.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    // D16 — the raw reader error (paths cut to the file name) only in the technical tooltip.
                    .help(item.technicalDetail.map {
                        String(localized: "Technical details — \($0)", bundle: L10n.bundle, comment: "Tooltip of a file that could not be read: the technical detail")
                    } ?? "")
            }
            Text(ImportReceiptText.consequence(item)).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button(String(localized: "Open original", bundle: L10n.bundle)) {
                    Task { status = await appState.openImportedOriginal(item) }
                }
                .accessibilityIdentifier("sidebar.importReceipt.open")
                Button(String(localized: "Retry recognition", bundle: L10n.bundle)) {
                    working = true
                    Task {
                        status = await appState.retryImportedItem(item)
                        working = false
                    }
                }
                .disabled(working)
                .accessibilityIdentifier("sidebar.importReceipt.retry")
            }
            .buttonStyle(.platformLink).font(.caption2)
            Text(String(localized: "To request a better copy, use the case's “Which files, and why…” list.", bundle: L10n.bundle))
                .font(.caption2).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 3)
        .accessibilityElement(children: .contain)
    }
}

/// The recent imports, each with its full receipt (dismissed ones included).
struct RecentImportsSheet: View {
    @Environment(AppState.self) private var appState
    let onClose: () -> Void
    @State private var receipts: [ImportReceipt] = []
    @State private var loaded = false
    @State private var status: String?
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Recent imports", bundle: L10n.bundle)).font(.title3.weight(.semibold))
            if !loaded {
                ProgressView().controlSize(.small)
            } else if receipts.isEmpty {
                Text(String(localized: "No import has been recorded yet.", bundle: L10n.bundle)).foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(receipts) { r in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(r.startedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                                Text(ImportReceiptText.headline(r)).font(.callout.weight(.semibold))
                                Text(ImportReceiptText.outcomes(r)).font(.caption)
                                let extents = ImportReceiptText.extents(r)
                                if !extents.isEmpty { Text(extents).font(.caption).foregroundStyle(.secondary) }
                                ForEach(r.attention) { item in ImportReceiptItemRow(item: item, status: $status, working: $working) }
                            }
                            Divider()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let status { Text(status).font(.caption).foregroundStyle(.secondary) }
            HStack { Spacer(); Button(String(localized: "Done", bundle: L10n.bundle), action: onClose).keyboardShortcut(.cancelAction) }
        }
        .padding(18)
        .platformFrame(minWidth: 520, minHeight: 380)
        .task {
            receipts = await appState.recentImportReceipts()
            loaded = true
        }
    }
}
