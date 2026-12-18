//
//  ScanReadingReviewViews.swift
//  Kalsmritikosh
//
//  Evidence reading W7 (owner 2026-12-18; Human Review brief §3) — the case file's "Scan readings to check" section (the
//  count of pages waiting and the review queue) and the review screen: the original page on the left, "Scan reading ·
//  Unverified" on the right in a plain editor (no spelling, quote, dash or text substitutions), the required whole-page
//  check, and Approve / Hold / Withdraw. Nothing here approves by itself: no default Return shortcut on Approve, no
//  approval when the window closes.
//

import AppKit
import SwiftUI
import os

// MARK: - The case file section

struct CaseScanReadingsSection: View {
    @Environment(AppState.self) private var appState
    let caseID: UUID
    let closed: Bool
    @State private var model: ScanReadingReviewModel?
    @State private var showingReview = false

    static let anchor = "case.scanReadings"

    var body: some View {
        CaseSection(title: "\(String(localized: "Scan readings to check", bundle: L10n.bundle))",
                    subtitle: "\(String(localized: "Scanned pages, pictures, OCR text, AI page readings and typed text are used in this case only after a person compares them with the original and approves them.", bundle: L10n.bundle))") {
            if let model {
                content(model)
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .task(id: caseID) {
            guard model == nil, let db = appState.database else { return }
            let m = Self.makeModel(appState, database: db, caseID: caseID)
            model = m
            await m.load()
        }
        .sheet(isPresented: $showingReview, onDismiss: { Task { await model?.load(register: false) } }) {
            if let model {
                ScanReadingReviewScreen(model: model, closed: closed, openOriginal: openOriginal, close: { showingReview = false })
            }
        }
    }

    @ViewBuilder
    private func content(_ model: ScanReadingReviewModel) -> some View {
        HStack(spacing: 10) {
            Text(Self.countLine(model.pendingCount))
                .font(.callout.weight(model.pendingCount > 0 ? .semibold : .regular))
                .accessibilityIdentifier("case.scanReadings.count")
            Spacer()
            if model.loading { ProgressView().controlSize(.small) }
            Button(String(localized: "Refresh", bundle: L10n.bundle)) { Task { await model.load() } }
                .disabled(model.loading)
                .accessibilityIdentifier("case.scanReadings.refresh")
            Button(String(localized: "Review next", bundle: L10n.bundle)) {
                Task { await model.reviewNext(); showingReview = true }
            }
            .disabled(model.rows.isEmpty || model.loading)
            .accessibilityIdentifier("case.scanReadings.reviewNext")
        }
        if let e = model.loadError {
            Text(e).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
        } else if model.loaded && model.rows.isEmpty {
            Text(String(localized: "No scanned or transcribed page of this case's documents is waiting for review.", bundle: L10n.bundle))
                .font(.caption).foregroundStyle(.secondary)
        }
        ForEach(model.rows.prefix(Self.listed)) { row in
            Button {
                Task { await model.select(row.id); showingReview = true }
            } label: {
                ScanReadingQueueRow(row: row)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("case.scanReadings.row")
        }
        if model.rows.count > Self.listed {
            Text(String(localized: "and \(model.rows.count - Self.listed) more — open Review next to go through them all.", bundle: L10n.bundle))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    static let listed = 8

    static func countLine(_ n: Int) -> String {
        n == 0 ? String(localized: "No page is waiting for your check.", bundle: L10n.bundle)
               : String(localized: "\(n) pages waiting for your check — not used in the case until you approve them.", bundle: L10n.bundle)
    }

    static func makeModel(_ appState: AppState, database db: Database, caseID: UUID) -> ScanReadingReviewModel {
        let answers = appState.investigationAnswers
        let resolver = SourceVersionByteResolver(database: db, vault: appState.evidenceVault)
        let model = ScanReadingReviewModel(
            caseID: caseID, actor: InvestigatorProfile.name, database: db,
            scope: { caseID in
                guard let answers else { return [] }
                return try await answers.scopeContext(caseID: caseID).scope.authorizedSourceVersionIDs
            },
            original: { version in
                let resolved = try await resolver.resolve(sourceVersionID: version, at: Date())
                defer { _ = SecureStaging.remove(resolved.cleanupDirectory) }
                let data = try Data(contentsOf: resolved.snapshotURL, options: .mappedIfSafe)
                return ScanReviewOriginal(data: Data(data), type: resolved.sourceType, fileName: resolved.identityURL.lastPathComponent)
            })
        model.onOriginalShown = { version in
            await CaseAccessLog.note(db, caseID: caseID, kind: .originalOpened, subject: version, actor: InvestigatorProfile.name)
        }
        return model
    }

    /// "Open original": the exact original of the version in the Mac's own viewer (zoom, rotate, every page).
    private func openOriginal(_ version: UUID) async -> String? {
        guard let unlock = appState.protectedSourceUnlock else {
            return String(localized: "The original cannot be opened now.", bundle: L10n.bundle)
        }
        do {
            let url = try await unlock.inspectOriginal(sourceVersionID: version)
            await CaseAccessLog.note(appState.database, caseID: caseID, kind: .originalOpened, subject: version, actor: InvestigatorProfile.name)
            NSWorkspace.shared.open(url)
            return nil
        } catch {
            KalsmritikoshLog.ui.error("Scan review: original not opened: \(error.localizedDescription, privacy: .public)")
            return String(localized: "The exact original could not be opened (\(error.localizedDescription)). Nothing else was opened in its place.", bundle: L10n.bundle)
        }
    }
}

struct ScanReadingQueueRow: View {
    let row: ScanReadingReviewModel.Row
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: row.state.symbol).foregroundStyle(row.state.awaiting ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                .accessibilityHidden(true)
            Text(row.documentName).lineLimit(1).truncationMode(.middle)
            Text(row.pageLabel).foregroundStyle(.secondary).monospacedDigit()
            Text(row.methodLabel).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text(row.state.label).font(.caption.weight(.semibold))
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The review screen

struct ScanReadingReviewScreen: View {
    @Bindable var model: ScanReadingReviewModel
    var closed = false
    /// Opens the exact original in the Mac's viewer; returns why it could not (nil: opened).
    var openOriginal: ((UUID) async -> String?)?
    var close: () -> Void = {}
    @State private var originalNote: String?
    @State private var fit = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if let row = model.selected {
                HSplitView {
                    originalPane(row).frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                    readingPane(row).frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                }
                Divider()
                decisionBar(row)
            } else {
                Text(String(localized: "Choose a page in the queue.", bundle: L10n.bundle))
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 900, idealWidth: 1200, maxWidth: .infinity, minHeight: 600, idealHeight: 800, maxHeight: .infinity)
        .accessibilityIdentifier("scanReview.screen")
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "Check a scan reading", bundle: L10n.bundle)).font(.title3.bold())
                if let row = model.selected {
                    Text("\(row.documentName) · \(row.pageLabel)").font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        .accessibilityIdentifier("scanReview.page")
                }
            }
            Spacer()
            Text(String(localized: "\(model.pendingCount) waiting", bundle: L10n.bundle)).font(.caption).foregroundStyle(.secondary)
            Button(String(localized: "Previous page", bundle: L10n.bundle)) { Task { await model.previous() } }
                .disabled(!model.hasPrevious || model.busy)
                .accessibilityIdentifier("scanReview.previous")
            Button(String(localized: "Next page", bundle: L10n.bundle)) { Task { await model.next() } }
                .disabled(!model.hasNext || model.busy)
                .accessibilityIdentifier("scanReview.next")
            Button(String(localized: "Close", bundle: L10n.bundle)) { close() }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("scanReview.close")
        }
        .padding(12)
    }

    // MARK: Left — the original

    private func originalPane(_ row: ScanReadingReviewModel.Row) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(String(localized: "Original", bundle: L10n.bundle)).font(.headline)
                Spacer()
                Picker(String(localized: "Size", bundle: L10n.bundle), selection: $fit) {
                    Text(String(localized: "Fit page", bundle: L10n.bundle)).tag(true)
                    Text(String(localized: "Actual size", bundle: L10n.bundle)).tag(false)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                if let openOriginal {
                    Button(String(localized: "Open original", bundle: L10n.bundle)) {
                        let version = row.occurrence.sourceVersionID
                        Task { originalNote = await openOriginal(version) }
                    }
                    .accessibilityIdentifier("scanReview.openOriginal")
                }
            }
            if let image = model.pageImage {
                if fit {
                    Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityLabel(Text(String(localized: "The original page", bundle: L10n.bundle)))
                } else {
                    ScrollView([.horizontal, .vertical]) {
                        Image(nsImage: image).accessibilityLabel(Text(String(localized: "The original page", bundle: L10n.bundle)))
                    }
                }
            } else if model.pageNote == nil {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spacer()
            }
            if let note = model.pageNote {
                Text(note).font(.caption).foregroundStyle(model.pageImage == nil ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("scanReview.pageNote")
            }
            if let originalNote {
                Text(originalNote).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
    }

    // MARK: Right — the reading

    private func readingPane(_ row: ScanReadingReviewModel.Row) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(Self.readingTitle(row.state)).font(.headline)
                    .accessibilityIdentifier("scanReview.readingTitle")
                Spacer()
                Label(row.state.label, systemImage: row.state.symbol).font(.caption.weight(.semibold))
            }
            if let line = model.engineLine {
                Text(line).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            } else {
                Text(String(localized: "The reader returned no text for this page. Type the page's text from the original, or hold the page with a reason.", bundle: L10n.bundle))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if case .onHold(let reason) = row.state, !reason.isEmpty {
                Text(String(localized: "On hold: \(reason)", bundle: L10n.bundle)).font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            PlainTextEditor(text: $model.editorText, editable: !closed && !model.busy)
                .frame(minHeight: 220, maxHeight: .infinity)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
                .accessibilityLabel(Text(String(localized: "Scan reading text", bundle: L10n.bundle)))
                .accessibilityIdentifier("scanReview.editor")
            if model.unresolvedMarks > 0 {
                Text(String(localized: "Unresolved marks: \(model.unresolvedMarks). Replace each [illegible], [uncertain …] or [inaudible] with the words on the original, or hold the page.", bundle: L10n.bundle))
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("scanReview.unresolved")
            }
            if model.edited {
                TextField(String(localized: "Reason for your changes (optional)", bundle: L10n.bundle), text: $model.editReason)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("scanReview.editReason")
            }
        }
        .padding(12)
    }

    static func readingTitle(_ state: ScanReadingReviewModel.State) -> String {
        switch state {
        case .approved: return String(localized: "Scan reading · Approved", bundle: L10n.bundle)
        case .onHold: return String(localized: "Scan reading · On hold", bundle: L10n.bundle)
        case .unverified, .legacyUnverified: return String(localized: "Scan reading · Unverified", bundle: L10n.bundle)
        }
    }

    // MARK: Bottom — the decision

    private func decisionBar(_ row: ScanReadingReviewModel.Row) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $model.confirmed) {
                Text(String(localized: "I compared the whole page with the original, including anything the reading left out", bundle: L10n.bundle))
            }
            .toggleStyle(.checkbox)
            .disabled(closed || model.busy)
            .accessibilityIdentifier("scanReview.confirm")
            HStack(spacing: 10) {
                Button(row.state == .approved ? String(localized: "Approve correction", bundle: L10n.bundle)
                                              : String(localized: "Approve", bundle: L10n.bundle)) {
                    Task { await model.approve() }
                }
                .disabled(closed || !model.canApprove)
                .accessibilityIdentifier("scanReview.approve")
                if model.busy { ProgressView().controlSize(.small) }
                Spacer()
                if row.state == .approved {
                    TextField(String(localized: "Reason to withdraw", bundle: L10n.bundle), text: $model.withdrawReason)
                        .textFieldStyle(.roundedBorder).frame(maxWidth: 260)
                        .accessibilityIdentifier("scanReview.withdrawReason")
                    Button(String(localized: "Withdraw", bundle: L10n.bundle)) { Task { await model.withdraw() } }
                        .disabled(closed || model.busy || model.withdrawReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("scanReview.withdraw")
                } else {
                    TextField(String(localized: "Reason to hold", bundle: L10n.bundle), text: $model.holdReason)
                        .textFieldStyle(.roundedBorder).frame(maxWidth: 260)
                        .accessibilityIdentifier("scanReview.holdReason")
                    Button(String(localized: "Hold", bundle: L10n.bundle)) { Task { await model.hold() } }
                        .disabled(closed || model.busy || model.holdReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("scanReview.hold")
                }
            }
            if let e = model.error {
                Text(e).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("scanReview.error")
            } else if let n = model.notice {
                Label(n, systemImage: "checkmark.circle").font(.callout).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("scanReview.notice")
            }
            if closed {
                Text(String(localized: "This case is closed: its readings can be looked at but not decided.", bundle: L10n.bundle))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(12)
    }
}

// MARK: - A plain editor

/// A text editor that keeps exactly what is typed: no spelling or grammar correction, no smart quotes or dashes, no text
/// replacement, no automatic links (Human Review brief §3.5). The system font, not monospaced.
struct PlainTextEditor: NSViewRepresentable {
    @Binding var text: String
    var editable = true

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        guard let view = scroll.documentView as? NSTextView else { return scroll }
        view.isRichText = false
        view.allowsUndo = true
        view.font = .preferredFont(forTextStyle: .body)
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.smartInsertDeleteEnabled = false
        view.textContainerInset = NSSize(width: 4, height: 6)
        view.delegate = context.coordinator
        view.string = text
        view.isEditable = editable
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView else { return }
        context.coordinator.text = $text
        if view.string != text { view.string = text }
        view.isEditable = editable
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            text.wrappedValue = view.string
        }
    }
}
