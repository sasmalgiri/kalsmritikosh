//
//  ScanReadingReviewViews.swift
//  Kalsmritikosh
//
//  Evidence reading W7 (owner 2026-12-18; Human Review brief §3) — the case file's "Scan readings to check" section (the
//  count of pages waiting and the review queue) and the review screen: the original page on the left, "Scan reading ·
//  Unverified" on the right in a plain editor (no spelling, quote, dash or text substitutions), the required whole-page
//  check, and Approve / Hold / Withdraw. Nothing here approves by itself: no default Return shortcut on Approve, no
//  approval when the window closes.
//  Owner 2026-12-20: region marking on the page (line boxes where the reader recorded them, drawn regions, missed /
//  spurious / crossed out / unclear marks linked to the reading both ways), "Request a better copy…" and "No readable text".
//  Colours: the theme's tokens (AppTheme) for selection and line boxes; the system's orange for unresolved status.
//

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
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
                    subtitle: "\(String(localized: "AI page readings, typed text and risky machine readings (handwriting, unclear or wrong-language readings, readings a finding cites) are used in this case only after a person compares them with the original and approves them. Other readings of scans, photos and recordings are used at once, labelled “Machine read, not checked”.", bundle: L10n.bundle))") {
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
        // Release list A3 (owner 2026-12-21): the case's review rule, and what the rule let through.
        Toggle(String(localized: "Check every machine reading", bundle: L10n.bundle), isOn: Binding(
            get: { model.checksEveryReading },
            set: { on in Task { await model.setChecksEveryReading(on) } }))
            .toggleStyle(.platformCheckbox)
            .disabled(closed || model.loading)
            .help(String(localized: "On: every scan, photo and recording reading waits for a person's check. Off: only risky readings wait (handwriting, unclear or wrong-language readings, readings a finding cites); the others are used at once, labelled “Machine read, not checked”.", bundle: L10n.bundle))
            .accessibilityIdentifier("case.scanReadings.checkEvery")
        if model.uncheckedCount > 0 {
            Text(String(localized: "\(model.uncheckedCount) readings are used without a check, labelled “Machine read, not checked”. You can still check them.", bundle: L10n.bundle))
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("case.scanReadings.unchecked")
        }
        let noText = model.rows.filter { $0.state == .noReadableText }.count
        if noText > 0 {
            Text(String(localized: "\(noText) pages checked: no readable text (not used in the case).", bundle: L10n.bundle))
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("case.scanReadings.noText")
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
            },
            caseLanguages: { caseID in await CaseDocumentAdder.readingLanguages(database: db, caseID: caseID) },
            readAgain: { [weak appState] version, language in
                guard let appState else { return String(localized: "The app isn't ready yet; nothing was read again.", bundle: L10n.bundle) }
                return await appState.readAgain(sourceVersionID: version, inLanguage: language, caseID: caseID)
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
            // ALCOA ALC-11 — the access log records an original only once it was actually opened.
            guard NSWorkspace.shared.open(url) else { return String(localized: "The original cannot be opened now.", bundle: L10n.bundle) }
            await CaseAccessLog.note(appState.database, caseID: caseID, kind: .originalOpened, subject: version, actor: InvestigatorProfile.name)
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
            Image(systemName: row.displaySymbol).foregroundStyle(row.state.awaiting && row.needsPerson ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                .accessibilityHidden(true)
            Text(row.documentName).lineLimit(1).truncationMode(.middle)
            Text(row.pageLabel).foregroundStyle(.secondary).monospacedDigit()
            Text(row.methodLabel).font(.caption).foregroundStyle(.secondary)
            if row.possiblyWrongLanguage {
                Label(String(localized: "Possibly wrong language", bundle: L10n.bundle), systemImage: "character.bubble")
                    .font(.caption).foregroundStyle(.orange)
                    .accessibilityIdentifier("case.scanReadings.wrongLanguage")
            }
            Spacer()
            Text(row.displayLabel).font(.caption.weight(.semibold))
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
    @State private var showingCopyRequest = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if let row = model.selected {
                HSplitView {
                    originalPane(row).platformFrame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                    readingPane(row).platformFrame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                }
                Divider()
                decisionBar(row)
            } else {
                Text(String(localized: "Choose a page in the queue.", bundle: L10n.bundle))
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .platformFrame(minWidth: 900, idealWidth: 1200, maxWidth: .infinity, minHeight: 600, idealHeight: 800, maxHeight: .infinity)
        // Subject-case run (2026-12-22): on a plain stack the screen's identifier was handed down to the controls and
        // replaced theirs (Approve, the page check, Previous / Next / Close all read "scanReview.screen"); as a containing
        // element it names the screen only.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scanReview.screen")
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.selected?.isRecording == true
                     ? String(localized: "Check a recording transcript", bundle: L10n.bundle)
                     : String(localized: "Check a scan reading", bundle: L10n.bundle)).font(.title3.bold())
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
                        .accessibilityLabel(Text(String(localized: "The original page", bundle: L10n.bundle)))
                        .overlay { ScanRegionLayer(model: model, editable: !closed) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView([.horizontal, .vertical]) {
                        Image(nsImage: image).accessibilityLabel(Text(String(localized: "The original page", bundle: L10n.bundle)))
                            .overlay { ScanRegionLayer(model: model, editable: !closed) }
                    }
                }
                Text(model.lineBoxes.isEmpty
                     ? String(localized: "Where each line sits on this page is not known: find the text on the page yourself. Drag on the page to draw a region.", bundle: L10n.bundle)
                     : String(localized: "Click a line box to select its words in the reading; drag to draw a region.", bundle: L10n.bundle))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("scanReview.regionHint")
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
            riskBanner(row)
            languageBanner(row)
            if case .onHold(let reason) = row.state, !reason.isEmpty {
                Text(String(localized: "On hold: \(reason)", bundle: L10n.bundle)).font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            if row.state == .noReadableText {
                Label(String(localized: "Checked: no readable text on this page. It adds no text to the case.", bundle: L10n.bundle),
                      systemImage: "text.badge.xmark")
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("scanReview.noTextState")
            }
            copyBanner(row)
            PlainTextEditor(text: $model.editorText, editable: !closed && !model.busy,
                            focus: model.editorFocus, onSelection: { model.editorSelectionChanged($0) })
                .frame(minHeight: 140, maxHeight: .infinity)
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
            if !closed { markPanel }
            if !model.marks.isEmpty { marksList }
        }
        .padding(12)
    }

    /// Release list A3 — why this reading waits for a person, or that it is in use unchecked.
    @ViewBuilder
    private func riskBanner(_ row: ScanReadingReviewModel.Row) -> some View {
        if row.state.awaiting && row.assessed {
            VStack(alignment: .leading, spacing: 2) {
                if row.reasons.isEmpty {
                    Label(String(localized: "Machine read, not checked — in use in the case. Approve it to confirm it.", bundle: L10n.bundle),
                          systemImage: "text.viewfinder").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                } else {
                    Text(String(localized: "Why a person checks it:", bundle: L10n.bundle)).font(.caption.weight(.semibold))
                    ForEach(row.reasons, id: \.self) { r in
                        Text("• " + ScanReadingReviewModel.reasonText(r)).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("scanReview.risk")
        }
    }

    /// D2 / D8 — what the reading was made in; "Possibly read in the wrong language" with "Read again in …".
    @ViewBuilder
    private func languageBanner(_ row: ScanReadingReviewModel.Row) -> some View {
        let line = ScanReadingReviewModel.languageLine(row)
        if row.possiblyWrongLanguage || line != nil {
            VStack(alignment: .leading, spacing: 4) {
                if row.possiblyWrongLanguage {
                    Label(String(localized: "Possibly read in the wrong language", bundle: L10n.bundle), systemImage: "character.bubble")
                        .font(.caption.weight(.semibold)).foregroundStyle(.orange)
                        .accessibilityIdentifier("scanReview.wrongLanguage")
                }
                if let line {
                    Text(line).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                let choices = model.readAgainLanguages(row)
                if row.possiblyWrongLanguage, model.canReadAgain, !closed, let first = choices.first {
                    HStack(spacing: 8) {
                        Button(String(localized: "Read again in \(EvidenceLanguage.languageName(first))", bundle: L10n.bundle)) {
                            Task { await model.readAgain(in: first) }
                        }
                        .disabled(model.busy)
                        .help(String(localized: "Reads the same original again on this Mac in this language. The original and the reading shown are kept; the new reading is a new draft to compare.", bundle: L10n.bundle))
                        .accessibilityIdentifier("scanReview.readAgainIn")
                        if choices.count > 1 {
                            Menu(String(localized: "Another language", bundle: L10n.bundle)) {
                                ForEach(choices.dropFirst(), id: \.self) { code in
                                    Button(EvidenceLanguage.languageName(code)) { Task { await model.readAgain(in: code) } }
                                }
                            }
                            .fixedSize()
                            .disabled(model.busy)
                        }
                        if model.busy { ProgressView().controlSize(.small) }
                    }
                    .font(.caption)
                }
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary.opacity(0.4)))
            .accessibilityElement(children: .contain)
        }
    }

    @ViewBuilder
    private func copyBanner(_ row: ScanReadingReviewModel.Row) -> some View {
        if let copy = row.receivedCopies.first {
            HStack(spacing: 8) {
                Label(String(localized: "A better copy was received on \(copy.receivedAt.formatted(date: .abbreviated, time: .shortened)).", bundle: L10n.bundle),
                      systemImage: "doc.badge.arrow.up")
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(String(localized: "Review the new copy", bundle: L10n.bundle)) { Task { await model.reviewReceivedCopy() } }
                    .disabled(model.busy || closed)
                    .accessibilityIdentifier("scanReview.reviewCopy")
            }
        } else if let outcome = row.outcome, outcome.kind == .betterCopyRequested {
            Label(String(localized: "Better copy requested on \(outcome.createdAt.formatted(date: .abbreviated, time: .shortened)). The request is in the case's evidence requests; this page stays on hold until a copy is received against it.", bundle: L10n.bundle),
                  systemImage: "envelope.badge")
                .font(.caption).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("scanReview.copyRequested")
        }
    }

    /// Mark the chosen region (a drawn rectangle, a line box, or words selected in the reading).
    private var markPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(String(localized: "Mark", bundle: L10n.bundle)).font(.subheadline.weight(.semibold))
                Text(markTarget).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                    .accessibilityIdentifier("scanReview.markTarget")
                Spacer()
                if model.pendingRegion != nil {
                    Button(String(localized: "Clear region", bundle: L10n.bundle)) { model.clearPendingRegion() }
                        .controlSize(.small)
                }
            }
            HStack(spacing: 6) {
                TextField(String(localized: "Words (missed text: the words left out)", bundle: L10n.bundle), text: $model.markText)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("scanReview.markText")
                TextField(String(localized: "Reason", bundle: L10n.bundle), text: $model.markReason)
                    .textFieldStyle(.roundedBorder).frame(maxWidth: 180)
                    .accessibilityIdentifier("scanReview.markReason")
            }
            HStack(spacing: 6) {
                markButton(.missedText, String(localized: "Add missed text", bundle: L10n.bundle), id: "scanReview.mark.missed")
                markButton(.spuriousText, String(localized: "Remove spurious text", bundle: L10n.bundle), id: "scanReview.mark.spurious")
                markButton(.crossedOut, String(localized: "Mark crossed out", bundle: L10n.bundle), id: "scanReview.mark.crossedOut")
                markButton(.unclear, String(localized: "Mark unclear", bundle: L10n.bundle), id: "scanReview.mark.unclear")
            }
            .controlSize(.small)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary.opacity(0.35)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scanReview.markPanel")
    }

    private var markTarget: String {
        if model.pendingRegion != nil { return String(localized: "a region you drew", bundle: L10n.bundle) }
        if let id = model.selectedLineID, let line = model.lineBoxes.first(where: { $0.id == id }) {
            return String(localized: "the line “\(line.text)”", bundle: L10n.bundle)
        }
        if model.editorSelection.length > 0 { return String(localized: "the words selected in the reading", bundle: L10n.bundle) }
        return String(localized: "draw a region, click a line or select words", bundle: L10n.bundle)
    }

    private func markButton(_ kind: TranscriptionRegionMark.Kind, _ title: String, id: String) -> some View {
        Button {
            model.addMark(kind)
        } label: {
            Label(title, systemImage: ScanReadingReviewModel.markSymbol(kind))
        }
        .disabled(model.busy || (!model.canMark && kind != .missedText))
        .accessibilityIdentifier(id)
    }

    /// The marks on this page: what each is, its words, and — for crossed out or unclear — whether it is resolved.
    private var marksList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(model.marks) { mark in
                    markRow(mark)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 110)
        .accessibilityIdentifier("scanReview.marks")
    }

    private func markRow(_ mark: TranscriptionRegionMark) -> some View {
        let selected = model.selectedMarkID == mark.id
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: ScanReadingReviewModel.markSymbol(mark.kind))
                    .foregroundStyle(mark.blocksApproval ? AnyShapeStyle(.orange) : AnyShapeStyle(AppTheme.primary))
                    .accessibilityHidden(true)
                Text(ScanReadingReviewModel.markLabel(mark.kind)).font(.caption.weight(.semibold))
                Text(mark.resolution.flatMap { $0.isEmpty ? nil : $0 } ?? (mark.text.isEmpty ? String(localized: "(no words)", bundle: L10n.bundle) : mark.text))
                    .font(.caption).lineLimit(1).truncationMode(.tail)
                Spacer()
                if mark.kind == .crossedOut || mark.kind == .unclear {
                    Text(mark.blocksApproval ? String(localized: "Unresolved", bundle: L10n.bundle) : String(localized: "Resolved", bundle: L10n.bundle))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(mark.blocksApproval ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                }
                if mark.region == nil {
                    Text(String(localized: "whole page", bundle: L10n.bundle)).font(.caption2).foregroundStyle(.secondary)
                }
                Button(String(localized: "Show", bundle: L10n.bundle)) { model.selectMark(mark.id) }.controlSize(.mini)
                if !closed {
                    Button(String(localized: "Remove mark", bundle: L10n.bundle)) { model.removeMark(mark.id) }.controlSize(.mini)
                }
            }
            if selected, mark.blocksApproval, !closed {
                HStack(spacing: 6) {
                    TextField(mark.kind == .crossedOut ? String(localized: "The struck words as you read them (empty: they cannot be read)", bundle: L10n.bundle)
                                                       : String(localized: "The words the original shows", bundle: L10n.bundle),
                              text: $model.resolutionText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("scanReview.resolution")
                    Button(String(localized: "Resolve", bundle: L10n.bundle)) { model.resolveMark(mark.id) }
                        .controlSize(.small)
                        .accessibilityIdentifier("scanReview.resolve")
                }
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 4).fill(selected ? AnyShapeStyle(AppTheme.primary.opacity(0.12)) : AnyShapeStyle(.clear)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scanReview.markRow")
    }

    /// "Request a better copy": the request's description, prefilled and editable, shown under the decision bar; creating
    /// it holds the page.
    private var copyRequestForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "Request a better copy", bundle: L10n.bundle)).font(.headline)
            Text(String(localized: "An evidence request is added to the case and this page is put on hold. When a copy is received against the request, it is offered here for review.", bundle: L10n.bundle))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField(String(localized: "What to ask for", bundle: L10n.bundle), text: $model.copyRequestText, axis: .vertical)
                .textFieldStyle(.roundedBorder).lineLimit(2...4)
                .accessibilityIdentifier("scanReview.copyRequestText")
            HStack {
                Spacer()
                Button(String(localized: "Cancel", bundle: L10n.bundle)) { showingCopyRequest = false }
                Button(String(localized: "Create the request and hold the page", bundle: L10n.bundle)) {
                    Task { await model.requestBetterCopy(); if model.error == nil { showingCopyRequest = false } }
                }
                .disabled(!model.canRequestBetterCopy)
                .accessibilityIdentifier("scanReview.createCopyRequest")
            }
        }
        .padding(10)
        .frame(maxWidth: 560, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary.opacity(0.35)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("scanReview.copyRequestForm")
    }

    static func readingTitle(_ state: ScanReadingReviewModel.State) -> String {
        switch state {
        case .approved: return String(localized: "Scan reading · Approved", bundle: L10n.bundle)
        case .onHold: return String(localized: "Scan reading · On hold", bundle: L10n.bundle)
        case .noReadableText: return String(localized: "Scan reading · Checked: no readable text", bundle: L10n.bundle)
        case .unverified, .legacyUnverified: return String(localized: "Scan reading · Unverified", bundle: L10n.bundle)
        }
    }

    // MARK: Bottom — the decision

    private func decisionBar(_ row: ScanReadingReviewModel.Row) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $model.confirmed) {
                Text(String(localized: "I compared the whole page with the original, including anything the reading left out", bundle: L10n.bundle))
            }
            .toggleStyle(.platformCheckbox)
            .disabled(closed || model.busy)
            .accessibilityIdentifier("scanReview.confirm")
            HStack(spacing: 10) {
                Button(row.state == .approved ? String(localized: "Approve correction", bundle: L10n.bundle)
                                              : String(localized: "Approve", bundle: L10n.bundle)) {
                    Task { await model.approve() }
                }
                .disabled(closed || !model.canApprove)
                .accessibilityIdentifier("scanReview.approve")
                if row.state != .approved {
                    Button(String(localized: "No readable text", bundle: L10n.bundle)) { Task { await model.recordNoReadableText() } }
                        .disabled(closed || !model.canRecordNoText)
                        .accessibilityHint(Text(String(localized: "Record that you checked this page and it has no readable text. No text is approved.", bundle: L10n.bundle)))
                        .accessibilityIdentifier("scanReview.noText")
                    Button(String(localized: "Request a better copy…", bundle: L10n.bundle)) { showingCopyRequest.toggle() }
                        .disabled(closed || model.busy || row.outcome?.kind == .betterCopyRequested)
                        .accessibilityIdentifier("scanReview.requestCopy")
                }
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
            if showingCopyRequest, row.state != .approved, row.outcome?.kind != .betterCopyRequested, !closed {
                copyRequestForm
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

#if os(macOS)
/// A text editor that keeps exactly what is typed: no spelling or grammar correction, no smart quotes or dashes, no text
/// replacement, no automatic links (Human Review brief §3.5). The system font, not monospaced.
struct PlainTextEditor: NSViewRepresentable {
    @Binding var text: String
    var editable = true
    /// A range to select and show (a new token each time it is asked for).
    var focus: (range: NSRange, token: UUID)? = nil
    /// Told when the selection (or the caret) moves.
    var onSelection: ((NSRange) -> Void)? = nil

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
        context.coordinator.onSelection = onSelection
        if view.string != text { view.string = text }
        view.isEditable = editable
        if let focus, focus.token != context.coordinator.lastFocus {
            context.coordinator.lastFocus = focus.token
            let length = (view.string as NSString).length
            if focus.range.location != NSNotFound, NSMaxRange(focus.range) <= length {
                view.setSelectedRange(focus.range)
                view.scrollRangeToVisible(focus.range)
                if view.window != nil { view.showFindIndicator(for: focus.range) }
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        var onSelection: ((NSRange) -> Void)?
        var lastFocus: UUID?
        init(text: Binding<String>) { self.text = text }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            text.wrappedValue = view.string
        }
        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? NSTextView, let onSelection else { return }
            let range = view.selectedRange()
            // Reported after the view update that moved it (never while SwiftUI is drawing).
            Task { @MainActor in onSelection(range) }
        }
    }
}
#else
/// iPhone and iPad: the same plain editor on UIKit — exactly what is typed, with no correction, smart punctuation,
/// text replacement or automatic links (Human Review brief §3.5).
struct PlainTextEditor: UIViewRepresentable {
    @Binding var text: String
    var editable = true
    var focus: (range: NSRange, token: UUID)? = nil
    var onSelection: ((NSRange) -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.font = .preferredFont(forTextStyle: .body)
        view.autocorrectionType = .no
        view.spellCheckingType = .no
        view.autocapitalizationType = .none
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.smartInsertDeleteType = .no
        view.dataDetectorTypes = []
        view.textContainerInset = UIEdgeInsets(top: 6, left: 4, bottom: 6, right: 4)
        view.delegate = context.coordinator
        view.text = text
        view.isEditable = editable
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.text = $text
        context.coordinator.onSelection = onSelection
        if view.text != text { view.text = text }
        view.isEditable = editable
        if let focus, focus.token != context.coordinator.lastFocus {
            context.coordinator.lastFocus = focus.token
            let length = (view.text as NSString).length
            if focus.range.location != NSNotFound, NSMaxRange(focus.range) <= length {
                view.selectedRange = focus.range
                view.scrollRangeToVisible(focus.range)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>
        var onSelection: ((NSRange) -> Void)?
        var lastFocus: UUID?
        init(text: Binding<String>) { self.text = text }
        func textViewDidChange(_ view: UITextView) { text.wrappedValue = view.text }
        func textViewDidChangeSelection(_ view: UITextView) {
            guard let onSelection else { return }
            let range = view.selectedRange
            Task { @MainActor in onSelection(range) }
        }
    }
}
#endif

// MARK: - Regions on the page

/// The layer over the original page: the machine-read line boxes (where the reader recorded them), the reviewer's marks,
/// the region being drawn, and the drag that draws one. Coordinates are the page as shown, normalised (top-left origin).
struct ScanRegionLayer: View {
    @Bindable var model: ScanReadingReviewModel
    var editable = true
    @State private var dragStart: CGPoint?
    @State private var dragNow: CGPoint?

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(editable ? drawGesture(size) : nil)
                ForEach(model.lineBoxes) { line in
                    let selected = model.selectedLineID == line.id
                    let r = Self.rect(line.region, in: size)
                    Rectangle()
                        .fill(selected ? AppTheme.primary.opacity(0.18) : Color.clear)
                        .overlay(Rectangle().stroke(selected ? AppTheme.primary : AppTheme.secondary.opacity(0.55), lineWidth: selected ? 2 : 1))
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                        .allowsHitTesting(false)
                        .accessibilityElement()
                        .accessibilityLabel(Text(String(localized: "Line on the page: \(line.text)", bundle: L10n.bundle)))
                        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { model.selectLine(line.id) }
                        .accessibilityIdentifier("scanReview.lineBox")
                }
                ForEach(model.marks.filter { $0.region != nil }) { mark in
                    if let region = mark.region {
                        let r = Self.rect(region, in: size)
                        let selected = model.selectedMarkID == mark.id
                        let tint: Color = mark.blocksApproval ? .orange : AppTheme.primary
                        Rectangle()
                            .fill(tint.opacity(selected ? 0.22 : 0.08))
                            .overlay(Rectangle().stroke(tint, style: StrokeStyle(lineWidth: selected ? 2.5 : 1.5, dash: [5, 3])))
                            .overlay(alignment: .topLeading) {
                                Image(systemName: ScanReadingReviewModel.markSymbol(mark.kind))
                                    .font(.caption2.weight(.bold)).foregroundStyle(tint)
                                    .padding(2).background(.background.opacity(0.8))
                                    .accessibilityHidden(true)
                            }
                            .frame(width: r.width, height: r.height)
                            .position(x: r.midX, y: r.midY)
                            .allowsHitTesting(false)
                            .accessibilityElement()
                            .accessibilityLabel(Text("\(ScanReadingReviewModel.markLabel(mark.kind)): \(mark.text)"))
                            .accessibilityAction { model.selectMark(mark.id) }
                            .accessibilityIdentifier("scanReview.markBox")
                    }
                }
                if let pending = model.pendingRegion {
                    let r = Self.rect(pending, in: size)
                    Rectangle()
                        .stroke(AppTheme.primary, style: StrokeStyle(lineWidth: 2, dash: [6, 3]))
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                        .allowsHitTesting(false)
                        .accessibilityLabel(Text(String(localized: "The region you drew", bundle: L10n.bundle)))
                        .accessibilityIdentifier("scanReview.pendingRegion")
                }
                if let a = dragStart, let b = dragNow {
                    let r = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
                    Rectangle()
                        .stroke(AppTheme.primary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 2]))
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }

    private func drawGesture(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                if dragStart == nil { dragStart = value.startLocation }
                dragNow = value.location
            }
            .onEnded { value in
                defer { dragStart = nil; dragNow = nil }
                guard size.width > 0, size.height > 0 else { return }
                let a = value.startLocation, b = value.location
                model.drewRegion(TranscriptionRegion(x: a.x / size.width, y: a.y / size.height,
                                                     width: (b.x - a.x) / size.width, height: (b.y - a.y) / size.height))
            }
    }

    /// A normalised region in the layer's points.
    static func rect(_ r: TranscriptionRegion, in size: CGSize) -> CGRect {
        CGRect(x: r.x * size.width, y: r.y * size.height, width: max(r.width * size.width, 1), height: max(r.height * size.height, 1))
    }
}
