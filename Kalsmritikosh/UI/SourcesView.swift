//
//  SourcesView.swift
//  Kalsmritikosh
//
//  Folder picker + recently ingested KnowledgeObjects.
//

import SwiftUI
import OSLog
import UniformTypeIdentifiers

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

public struct SourcesView: View {
    @Environment(AppState.self) private var appState
    @State private var recents: [KnowledgeObjectSummaryRow] = []
    /// The recently-ingested document whose insights panel is open.
    @State private var expandedDocID: KnowledgeObject.ID?
    @State private var fileCount: Int = 0
    @State private var ingesting = false
    @State private var showFolderPicker = false
    /// ING-002 — the last bulk ingest's outcome; drives the failure banner.
    @State private var ingestSummary: IngestBatchSummary?
    /// UX-002 / ING-007 — LIVE ingest activity (parse/embed progress), NOT durable readiness.
    @State private var readiness: AppState.IngestProgress?
    /// USF-002 — durable, multi-dimensional source readiness (searchable / evidence-ready /
    /// analytical / needs-attention). Distinct from live activity above.
    @State private var durableReadiness: SourceReadinessSummary?
    /// UI journey 2026-10-30b, D-2: files whose last ingest attempt failed, by name, with the stage
    /// and reason — the "Needs attention" count was a number with no rows behind it.
    @State private var failedAttempts: [IngestAttemptsRepository.Attempt] = []
    /// Format coverage D13 — password-protected files inside archives (recorded at expansion, never read).
    @State private var protectedMembers: [ContainerReadingSummary.ProtectedMember] = []
    @State private var readingAgain: String?
    @State private var readAgainResult: String?
    /// Format coverage D5 — the password prompt open for one failed file's exact version.
    @State private var unlockTarget: UnlockTarget?

    struct UnlockTarget: Identifiable, Hashable {
        let sourceVersionID: UUID
        let filename: String
        var id: UUID { sourceVersionID }
    }
    @State private var rootPendingRemoval: BookmarkStore.Root?
    @State private var rootPendingRemovalCount: Int = 0
    @State private var holdBlock: String?
    /// LS26 — what "Stop and forget" removed and kept.
    @State private var forgetReport: String?
    /// A8–A11 — the Online tools sheet.
    @State private var showOnlineTools = false
    /// Minimum-touch: drop folders anywhere on this screen to add them —
    /// no picker panel needed.
    @State private var dropTargeted = false

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let summary = ingestSummary, !summary.failures.isEmpty {
                ingestFailureBanner(summary)
            }
            // UI review M11 (2026-12-18): one reading summary (the live counts and the durable ones together), not two
            // strips whose numbers disagreed ("Read 10/10" beside "1 could not be read" and "Ready").
            if (readiness.map { $0.filesTotal > 0 || $0.embedTotal > 0 } ?? false) || (durableReadiness?.total ?? 0) > 0 {
                readingSummary(readiness, durableReadiness)
            }
            ScrollView {
                // M11: where the per-case work is kept is said once, in the Evidence area's case line above (one
                // "Open Cases" button, not two).
                rootsSection
                    .padding(.horizontal)
                    .padding(.top, 8)
                Divider().padding(.vertical, 12)
                failedSection
                    .padding(.horizontal)
                    .padding(.bottom, failedAttempts.isEmpty && protectedMembers.isEmpty ? 0 : 12)
                recentsSection
                    .padding(.horizontal)
            }
            .scrollContentBackground(.hidden)
        }
        .background(AuroraBackdrop(intensity: 0.5))
        .contentShape(Rectangle())   // the whole screen takes a dropped folder (the backdrop no longer takes hits)
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            handleFolderDrop(providers)
        }
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.brand, style: StrokeStyle(lineWidth: 3, dash: [9]))
                    .background(Theme.brand.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        Label("Drop folders to add them", systemImage: "folder.badge.plus")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Theme.brand)
                    )
                    .padding(10)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: dropTargeted)
        .task {
            // Initial load + cheap polling refresh while the view is
            // visible. The task is cancelled by SwiftUI when the view
            // disappears, so this never runs unnecessarily.
            await refresh()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if Task.isCancelled { break }
                await refresh()
            }
        }
        .sheet(isPresented: $showOnlineTools) { OnlineToolsView().modifier(ConsentSheets(nested: true)) }
        .sheet(item: $unlockTarget) { target in
            ProtectedSourceUnlockSheet(sourceVersionID: target.sourceVersionID, filename: target.filename,
                                       onUnlocked: { _ in Task { await refresh() } })
        }
        .alert("Legal hold", isPresented: Binding(get: { holdBlock != nil }, set: { if !$0 { holdBlock = nil } })) {
            Button("OK", role: .cancel) { holdBlock = nil }
        } message: {
            Text(holdBlock ?? "")
        }
        .alert("Folder forgotten", isPresented: Binding(get: { forgetReport != nil }, set: { if !$0 { forgetReport = nil } })) {
            Button("OK", role: .cancel) { forgetReport = nil }
        } message: {
            Text(forgetReport ?? "")
        }
        .confirmationDialog(
            rootRemovalTitle,
            isPresented: Binding(
                get: { rootPendingRemoval != nil },
                set: { if !$0 { rootPendingRemoval = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Stop watching (keep what was learned)") {
                if let root = rootPendingRemoval {
                    Task {
                        await appState.removeRoot(root, strategy: .stopWatching)
                        rootPendingRemoval = nil
                        await refresh()
                    }
                }
            }
            Button("Stop and forget everything from this folder", role: .destructive) {
                if let root = rootPendingRemoval {
                    Task {
                        await appState.removeRoot(root, strategy: .stopAndForget)
                        rootPendingRemoval = nil
                        holdBlock = appState.legalHoldBlock
                        appState.legalHoldBlock = nil
                        if holdBlock == nil { forgetReport = appState.forgetFolderReport }
                        appState.forgetFolderReport = nil
                        await refresh()
                    }
                }
            }
            Button("Cancel", role: .cancel) { rootPendingRemoval = nil }
        } message: {
            Text("\(rootPendingRemovalCount) files from this folder are in your library. “Stop and forget” also removes the app's stored copies of these files, except copies another source or a case still uses.")
        }
    }

    /// Persona walk 2026-12-07: the persona's words for what they add, read from Your work.
    private var words: EvidenceWords { EvidenceWords.current() }

    private var rootRemovalTitle: String {
        if let root = rootPendingRemoval {
            return String(localized: "Remove \(root.displayName)?", bundle: L10n.bundle, comment: "Alert title; the argument is the folder name")
        }
        return String(localized: "Remove folder?", bundle: L10n.bundle)
    }

    /// One row on the Mac and iPad; on iPhone the title above its buttons (beside them the title had 135 pt and read
    /// "Eviden…", 2026-12-27).
    @ViewBuilder
    private var header: some View {
        if PlatformDevice.isPhone {
            VStack(alignment: .leading, spacing: 10) {
                headerTitle
                HStack { headerControls }
            }
            .padding()
        } else {
            HStack {
                headerTitle
                headerControls
            }
            .padding()
        }
    }

    private var headerTitle: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(words.sourcesHeading)
                .font(Theme.display(28, .bold))
            Text(words.sourcesLead)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(words.count(fileCount)) added")
                .font(.caption)
                .foregroundStyle(.secondary)
            // P3.2 — a background refresh is bringing older records up to
            // the current rules; say so, and say when it is done.
            if let pending = appState.ledgerRefreshPending {
                Label("Refreshing \(pending) records with newer rules…",
                      systemImage: "arrow.triangle.2.circlepath")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Refreshing \(pending) records with newer rules in the background")
            }
        }
    }

    @ViewBuilder
    private var headerControls: some View {
        InfoPopoverButton(
            title: "Sources — where your documents come from",
            message: "Add folders here. Investigations Made Easy watches them and reads every supported file where it is, so you can search it and ask about it.",
            systemImage: "folder.badge.plus",
            bullets: [
                "New files dropped into a watched folder are read automatically",
                "“Read all folders” re-scans every folder now",
                "This is different from Convert, which is one-shot and saves nothing"
            ]
        )
        Spacer()
        if ConnectivityMode.current == .online {
            Button { showOnlineTools = true } label: { Label("Online tools…", systemImage: "globe") }
                .help("Exchange rate at a date, sanctions lists, company registry, court records, web capture and recording transcription.")
                .accessibilityIdentifier("sources.onlineTools")
        }
        Button {
            Task { await runIngestion() }
        } label: {
            if ingesting {
                ProgressView().controlSize(.small)
            } else {
                Label("Read all folders", systemImage: "arrow.triangle.2.circlepath")
            }
        }
        .disabled(ingesting || appState.bookmarks.roots.isEmpty)
        .accessibilityIdentifier("sources.readAll")
        Button(action: pickFolder) {
            Label("Add Folder…", systemImage: "plus")
        }
        .fileImporter(isPresented: $showFolderPicker,
                      allowedContentTypes: [.folder],
                      allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first { registerFolder(url) }
        }
    }

    private var rootsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Folders")
                .font(.headline)
            if appState.bookmarks.roots.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Add the folder that holds your \(words.items). Files are read where they are; nothing is moved or copied.")
                        .foregroundStyle(.secondary)
                    // Minimum-touch: the primary action lives right in the
                    // empty state, so the user doesn't have to find the
                    // button in the header.
                    Button(action: pickFolder) {
                        Label("Add Folder…", systemImage: "folder.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
                .padding(.vertical, 8)
            } else {
                ForEach(appState.bookmarks.roots) { root in
                    HStack {
                        Image(systemName: "folder")
                            .foregroundStyle(Theme.brand)
                        VStack(alignment: .leading) {
                            Text(root.displayName)
                            Text(resolvedPath(for: root))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            Task {
                                rootPendingRemovalCount = await appState.countFiles(underRoot: root)
                                rootPendingRemoval = root
                            }
                        } label: { Label("Delete", systemImage: "trash").labelStyle(.iconOnly) }
                        .buttonStyle(.borderless)
                    }
                    .padding(12)
                    .cardSurface(cornerRadius: 12)
                }
            }
        }
    }

    private var recentsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recently read")
                .font(.headline)
            if recents.isEmpty {
                Text("Run \"Read all folders\" after adding a folder to see its documents here.")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(recents) { row in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            Image(systemName: icon(for: row.sourceType))
                                .foregroundStyle(Theme.brand)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.sourceFile.lastPathComponent)
                                    .font(.body)
                                Text(row.preview)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            Spacer()
                            // U-3.6 — every file shows an explicit status.
                            fileStatusChip(for: row)
                            Text(row.sourceType.rawValue.uppercased())
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                            Image(systemName: expandedDocID == row.id ? "chevron.down" : "chevron.right")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                expandedDocID = expandedDocID == row.id ? nil : row.id
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint(expandedDocID == row.id ? "Hides the details." : "Shows who is named here and what else to read.")
                        .accessibilityAction { expandedDocID = expandedDocID == row.id ? nil : row.id }   // L8
                        // COMPETITOR-DNA — who's named here + what else to read.
                        if expandedDocID == row.id {
                            DocumentInsightsPanel(objectID: row.id)
                                .padding(.top, 8)
                        }
                    }
                    .padding(12)
                    .cardSurface(cornerRadius: 12)
                    .help("Click to see who is named in this document and related documents")
                }
            }
        }
    }

    private func refresh() async {
        guard let files = appState.files, let objects = appState.objects else { return }
        fileCount = (try? await files.count()) ?? 0
        let all = (try? await objects.recent(limit: 25)) ?? []
        recents = await appState.screenAuthorizer?.filterRows(all, boundary: .globalOwner) ?? []
        readiness = await appState.ingestProgress()   // UX-002 / ING-007 — LIVE activity
        durableReadiness = await appState.sourceReadinessSummary()   // USF-002 — durable readiness
        failedAttempts = await appState.ingestAttempts?.recentFailures(limit: 50) ?? []
        if let db = appState.database { protectedMembers = await ContainerReadingSummary.protectedMembers(database: db) }
    }

    /// Why "Read with AI" is off: another file is being read, or Online mode is off (nil when it can run).
    static func readWithAIBlocked(busy: Bool) -> String? {
        if busy { return String(localized: "Another file is being read.", bundle: L10n.bundle) }
        if OnlineSettings.cloudAllowed { return nil }
        if let explanation = AIRegion.current.explanation { return explanation }
        return String(localized: "Online mode is off.", bundle: L10n.bundle)
    }

    static func readWithAIRemedy() -> String {
        if OnlineSettings.cloudAllowed { return String(localized: "Wait for it to finish.", bundle: L10n.bundle) }
        return String(localized: "Switch on Online mode in Settings ▸ Modules and choose AI Included or your own provider.", bundle: L10n.bundle)
    }

    /// The technical stage and detail of a failed attempt (shown as a tooltip, not as the reason).
    static func technicalDetails(_ a: IngestAttemptsRepository.Attempt) -> String {
        // Format coverage D16: no staging path in the tooltip — every path is cut to the file's name.
        let detail = UnreadSourceReason.technicalDetail(a.detail).map { String($0.prefix(160)) }
        if let stage = a.stage {
            if let detail {
                return String(localized: "Technical details — stage: \(stage) — \(detail)", bundle: L10n.bundle, comment: "Tooltip of a file that could not be read: the reading stage that failed, then the technical detail")
            }
            return String(localized: "Technical details — stage: \(stage)", bundle: L10n.bundle, comment: "Tooltip of a file that could not be read: the reading stage that failed")
        }
        if let detail {
            return String(localized: "Technical details — \(detail)", bundle: L10n.bundle, comment: "Tooltip of a file that could not be read: the technical detail")
        }
        return String(localized: "Technical details", bundle: L10n.bundle)
    }

    /// Format coverage D5 — the remedies Needs attention offers for one failed attempt (UnreadSourceReason.remedies).
    static func remedies(_ a: IngestAttemptsRepository.Attempt) -> [UnreadSourceReason.Remedy] {
        let ext = URL(string: a.url)?.pathExtension ?? (a.url as NSString).pathExtension
        return UnreadSourceReason.remedies(stage: a.stage, detail: a.detail, fileExtension: ext, hasVersion: a.sourceVersionID != nil)
    }

    /// Format coverage D5 — one plain sentence when reading the file again cannot help (nil otherwise).
    static func remedyNote(_ a: IngestAttemptsRepository.Attempt) -> String? {
        remedyNote(UnreadSourceReason.failureKind(stage: a.stage, detail: a.detail))
    }

    static func remedyNote(_ kind: ParserFailureKind?) -> String? {
        let b = L10n.bundle
        switch kind {
        case .passwordNeeded?:
            return String(localized: "Enter its password, or ask whoever supplied it for an unprotected copy.", bundle: b,
                          comment: "Sources ▸ Needs attention: what to do about a password-protected file")
        case .protectedCannotOpen?:
            return String(localized: "This app cannot open password-protected Word, Excel or PowerPoint files. Ask for an unprotected copy, or save one from the app that made it, and add it.", bundle: b,
                          comment: "Sources ▸ Needs attention: what to do about an encrypted Office file")
        case .damaged?:
            return String(localized: "Reading it again will not help. Ask for a fresh copy and add it; the damaged original is kept.", bundle: b,
                          comment: "Sources ▸ Needs attention: what to do about a damaged file")
        case .empty?:
            return String(localized: "The file has no content at all. Ask for a complete copy and add it.", bundle: b,
                          comment: "Sources ▸ Needs attention: what to do about an empty (zero-byte) file")
        case .unsupported?:
            return String(localized: "This kind of file is kept but not read. Add a PDF or text copy beside it.", bundle: b,
                          comment: "Sources ▸ Needs attention: what to do about a file type the app does not read")
        case nil:
            return nil
        }
    }

    /// Format coverage D13 — what can be done about a password-protected file inside an archive.
    static func protectedMemberNote(_ m: ContainerReadingSummary.ProtectedMember) -> String {
        m.passwordOpensIt
            ? String(localized: "Enter the archive's password to read the files inside it, or ask for an unprotected copy.", bundle: L10n.bundle,
                     comment: "Sources ▸ Needs attention: a password-protected file inside a 7z or RAR archive")
            : String(localized: "This app cannot open password-protected files inside a ZIP archive. Ask whoever supplied it for an unprotected copy and add it.", bundle: L10n.bundle,
                     comment: "Sources ▸ Needs attention: a password-protected file inside a ZIP archive")
    }

    /// Format coverage D5 / D13 — "Request a copy": an evidence request in each open case that holds the file.
    @ViewBuilder
    private func copyRequestButton(sourceVersionID: UUID?, filename: String, reason: String, key: String) -> some View {
        Button(String(localized: "Request a copy", bundle: L10n.bundle, comment: "Sources ▸ Needs attention: makes an evidence request for a readable copy of a file that cannot be read")) {
            guard let version = sourceVersionID, let db = appState.database else { return }
            Task {
                readingAgain = key
                defer { readingAgain = nil }
                do {
                    let made = try await UnreadSourceCopyRequest(database: db)
                        .request(sourceVersionID: version, filename: filename, reason: reason, actor: InvestigatorProfile.name)
                    readAgainResult = made.isEmpty
                        ? String(localized: "\(filename) is not in an open case, so no request was made. Add a fresh copy with Add Folder….", bundle: L10n.bundle,
                                 comment: "Sources ▸ Needs attention: a copy request could not be made because the file belongs to no open case; the argument is the file name")
                        : String(localized: "Requested a copy of \(filename). The request is in the evidence requests of each open case that holds it.", bundle: L10n.bundle,
                                 comment: "Sources ▸ Needs attention: a copy request was made; the argument is the file name")
                } catch {
                    KalsmritikoshLog.ui.error("Copy request failed: \(String(describing: error), privacy: .public)")
                    readAgainResult = String(localized: "The request could not be saved. Try again.", bundle: L10n.bundle)
                }
            }
        }
        .controlSize(.small)
        .disabled(reason: sourceVersionID == nil ? String(localized: "This file was not taken in.", bundle: L10n.bundle)
                    : (readingAgain != nil ? String(localized: "Another file is being read.", bundle: L10n.bundle) : nil),
                  remedy: sourceVersionID == nil ? String(localized: "Add a fresh copy with Add Folder….", bundle: L10n.bundle) : String(localized: "Wait for it to finish.", bundle: L10n.bundle),
                  help: String(localized: "Ask whoever supplied it for a readable copy: the request is added to each open case that holds this file. The original is kept unchanged.", bundle: L10n.bundle))
        .accessibilityIdentifier("sources.requestCopy")
    }

    /// D-2 — every file that could not be read, named, with the stage that failed and the reason.
    @ViewBuilder
    private var failedSection: some View {
        if !failedAttempts.isEmpty || !protectedMembers.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                // UI review M17: the words in the primary colour (orange text was below 4.5:1); the icon keeps the orange.
                Label {
                    Text("Needs attention — \(failedAttempts.count + protectedMembers.count) files could not be read")
                } icon: {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                .font(.headline)
                // UI review M11: one sentence; the ways to fix it are buttons — Read again and Read with AI… on each file,
                // Add Folder… for a readable copy or a re-scan, and the full list of choices behind the info button.
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("These files hold no readable text, so no answer, job or report uses them until they are read.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button(action: pickFolder) { Label("Add Folder…", systemImage: "folder.badge.plus") }
                        .controlSize(.small)
                        .help(String(localized: "Add the folder that holds a readable copy or a re-scan with text (OCR).", bundle: L10n.bundle))
                        .accessibilityIdentifier("sources.failed.addCopy")
                    InfoPopoverButton(
                        title: String(localized: "What you can do", bundle: L10n.bundle, comment: "Title of the pop-up listing the ways to make an unreadable file readable"),
                        message: String(localized: "These files are in the archive but hold no readable text, so no answer, job or report draws on them. Press Read again (text recognition can fail while the Mac is busy), Read with AI (Online mode: the pages are read by your Online AI and added as a marked transcription), re-scan with text (OCR), supply a readable copy, or record that the original is unreadable.", bundle: L10n.bundle),
                        systemImage: "wrench.and.screwdriver")
                }
                if let readAgainResult { Text(readAgainResult).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("sources.readAgain.result") }
                ForEach(failedAttempts) { a in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "doc.badge.ellipsis").foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(URL(string: a.url)?.lastPathComponent ?? a.url).font(.body)
                            // GUI walk D5 — the same plain-words reason the Add-sources sheet and the case overview give;
                            // the technical stage and detail stay in the tooltip.
                            Text(UnreadSourceReason.failureReason(stage: a.stage, detail: a.detail))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                .help(Self.technicalDetails(a))
                            // Format coverage D5: what can be done when reading again cannot help.
                            if let note = Self.remedyNote(a) {
                                Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            Text(a.attemptedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(.secondary)   // M17: .tertiary was below 4.5:1
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 6) {
                            Text("unreadable").font(.caption2.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.orange.opacity(0.18), in: Capsule())
                            let remedies = Self.remedies(a)
                            if remedies.contains(.enterPassword), let version = a.sourceVersionID {
                                Button(String(localized: "Enter password…", bundle: L10n.bundle, comment: "Sources ▸ Needs attention: opens the password prompt for a password-protected file")) {
                                    unlockTarget = UnlockTarget(sourceVersionID: version, filename: URL(string: a.url)?.lastPathComponent ?? a.url)
                                }
                                .controlSize(.small)
                                .help(String(localized: "Type the file's password. A readable copy is made and linked to the original; the password is not kept.", bundle: L10n.bundle))
                                .accessibilityIdentifier("sources.enterPassword")
                            }
                            if remedies.contains(.requestCopy) {
                                copyRequestButton(sourceVersionID: a.sourceVersionID, filename: URL(string: a.url)?.lastPathComponent ?? a.url,
                                                  reason: UnreadSourceReason.failureDetail(stage: a.stage, detail: a.detail), key: a.url)
                            }
                            if let url = URL(string: a.url), url.isFileURL, remedies.contains(.readAgain) {
                                Button("Read again") {
                                    Task {
                                        readingAgain = a.url
                                        readAgainResult = await appState.readAgain(url)
                                        readingAgain = nil
                                        await refresh()
                                    }
                                }
                                .controlSize(.small)
                                .disabled(reason: readingAgain != nil ? String(localized: "Another file is being read.", bundle: L10n.bundle) : nil, remedy: String(localized: "Wait for it to finish.", bundle: L10n.bundle),
                                          help: String(localized: "Read this file again. A scan whose text recognition failed while the Mac was busy is often read the second time.", bundle: L10n.bundle))
                                .accessibilityIdentifier("sources.readAgain")
                                // A4 — scans the Mac could not read, read by the Online AI with consent.
                                if remedies.contains(.readWithAI) {
                                    Button("Read with AI…") {
                                        Task {
                                            readingAgain = a.url
                                            readAgainResult = await appState.readWithAI(url)
                                            readingAgain = nil
                                            await refresh()
                                        }
                                    }
                                    .controlSize(.small)
                                    .disabled(reason: Self.readWithAIBlocked(busy: readingAgain != nil),
                                              remedy: Self.readWithAIRemedy(),
                                              help: String(localized: "Send the page images to your Online AI (shown to you first) and add its transcription as a separate, clearly marked document that cites this file. The file itself is not changed.", bundle: L10n.bundle))
                                    .accessibilityIdentifier("sources.readWithAI")
                                }
                            }
                        }
                    }
                    .padding(12)
                    .cardSurface(cornerRadius: 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("sources.failed.\(URL(string: a.url)?.lastPathComponent ?? a.url)")
                }
                // Format coverage D13: a password-protected file inside an archive, with what can be done about it.
                ForEach(protectedMembers) { m in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lock.doc").foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.memberName).font(.body)
                            Text(String(localized: "Inside \(m.containerName): it needs a password, so it was not read.", bundle: L10n.bundle,
                                        comment: "Sources ▸ Needs attention: a file inside an archive is password-protected; the argument is the archive's name"))
                                .font(.caption).foregroundStyle(.secondary)
                            Text(Self.protectedMemberNote(m)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 6) {
                            if m.passwordOpensIt {
                                Button(String(localized: "Enter password…", bundle: L10n.bundle, comment: "Sources ▸ Needs attention: opens the password prompt for a password-protected file")) {
                                    unlockTarget = UnlockTarget(sourceVersionID: m.containerVersionID, filename: m.containerName)
                                }
                                .controlSize(.small)
                                .accessibilityIdentifier("sources.member.enterPassword")
                            }
                            copyRequestButton(sourceVersionID: m.containerVersionID, filename: m.memberName,
                                              reason: String(localized: "it is password-protected inside \(m.containerName)", bundle: L10n.bundle,
                                                             comment: "Reason in a copy request: the file is password-protected inside an archive; the argument is the archive's name"),
                                              key: m.id)
                        }
                    }
                    .padding(12)
                    .cardSurface(cornerRadius: 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("sources.protectedMember.\(m.memberName)")
                }
            }
        }
    }

    private func runIngestion() async {
        ingesting = true
        _ = await appState.ingestAllRoots()
        ingestSummary = appState.lastIngestSummary   // ING-002 — surface which files failed
        await refresh()
        ingesting = false
    }

    /// UI review M11 (2026-12-18) — ONE reading summary. Line 1: the files, and of those processed how many were read,
    /// partly read, or could not be read (the same count Needs attention lists below), then Ready — or, when a file could
    /// not be read, a pointer to Needs attention instead of "Ready". Line 2: what the read files can do now (USF-002
    /// durable counts — searchable, ready to cite, analysed — never one percentage) and the live "Ready for questions".
    @ViewBuilder
    private func readingSummary(_ r: AppState.IngestProgress?, _ d: SourceReadinessSummary?) -> some View {
        let tally = ReadingTally(progress: r ?? AppState.IngestProgress(),
                                 partial: d?.byCompletionState[SourceCompletionState.searchablePartial.rawValue] ?? 0)
        VStack(alignment: .leading, spacing: 6) {
            if tally.total > 0 {
                HStack(spacing: 10) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .foregroundStyle(tally.busy ? Theme.brand : .secondary)
                        .accessibilityHidden(true)
                    Text(tally.line)
                        .font(.callout.weight(.medium)).monospacedDigit()
                        .accessibilityIdentifier("sources.reading.summary")
                    if tally.busy { ProgressView().controlSize(.mini) }
                    if !tally.busy, r?.idle ?? true {
                        if tally.unreadable == 0 {
                            Label { Text("Ready") } icon: { Image(systemName: "checkmark.seal.fill").foregroundStyle(.green) }
                                .font(.caption.weight(.semibold))
                        } else {
                            Label { Text("Finished — see Needs attention below").foregroundStyle(.secondary) }
                                icon: { Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange) }
                                .font(.caption)
                                .accessibilityIdentifier("sources.live.failed")
                        }
                    }
                    Spacer()
                }
            }
            if PlatformDevice.isPhone {
                // iPhone: two columns (four in a row broke the words mid-word, 2026-12-29).
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                          alignment: .leading, spacing: 8) {
                    readinessCounts(d, r)
                }
            } else {
                HStack(spacing: 16) {
                    readinessCounts(d, r)
                    Spacer()
                }
            }
        }
        .padding(.horizontal).padding(.top, 8)
    }

    @ViewBuilder
    private func readinessCounts(_ d: SourceReadinessSummary?, _ r: AppState.IngestProgress?) -> some View {
        if let d, d.total > 0 {
            durableCount("Searchable", d.searchable, "magnifyingglass", .blue)
            durableCount("Ready to cite", d.evidenceReady, "checkmark.seal", .green)
            durableCount("Analysed", d.analyticallyReady, "chart.bar.doc.horizontal", .purple)
        }
        if let r, r.embedTotal > 0 {
            readinessDimension(
                title: "Ready for questions", done: r.embedDone, total: r.embedTotal,
                busy: r.embedding, symbol: "sparkles")
        }
    }

    @ViewBuilder
    private func durableCount(_ title: String, _ count: Int, _ symbol: String, _ tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text("\(count)").font(.caption.weight(.semibold).monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func readinessDimension(title: String, done: Int, total: Int,
                                    busy: Bool, symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .foregroundStyle(busy ? Theme.brand : .secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption2).foregroundStyle(.secondary)
                Text(total > 0 ? "\(done)/\(total)" : "—")
                    .font(.caption.weight(.semibold)).monospacedDigit()
            }
            if busy { ProgressView().controlSize(.mini) }
        }
    }

    /// ING-002 — a neutral banner naming the files that couldn't be processed, so a
    /// bulk ingest never silently drops files. Preserve-not-hide: rows stay on disk;
    /// this only reports what the run could not turn into evidence.
    @ViewBuilder
    private func ingestFailureBanner(_ summary: IngestBatchSummary) -> some View {
        let shown = summary.failures.prefix(5)
        VStack(alignment: .leading, spacing: 4) {
            Label(summary.headline, systemImage: "exclamationmark.triangle.fill")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.orange)
            ForEach(Array(shown.enumerated()), id: \.offset) { _, f in
                Text("• \(f.fileName) — \(f.stage == .timeout ? "timed out" : "couldn't be processed")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if summary.failures.count > shown.count {
                Text("…and \(summary.failures.count - shown.count) more")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private func resolvedPath(for root: BookmarkStore.Root) -> String {
        do {
            let url = try appState.bookmarks.resolve(root)
            defer { appState.bookmarks.stopAccessing(url) }
            #if os(macOS)
            return url.path
            #else
            // iPhone/iPad: the folder and its parent — the full path is the app's container (a long system path that
            // says nothing to the person, 2026-12-27).
            return "…/" + url.deletingLastPathComponent().lastPathComponent + "/" + url.lastPathComponent
            #endif
        } catch {
            return "<unavailable>"
        }
    }

    /// U-3.6 — the honest per-file status chip. Classified from the source
    /// type and a cheap "produced text" proxy (a non-empty preview), so
    /// every file in the list carries an account of what happened to it
    /// without an N-query fan-out.
    @ViewBuilder
    private func fileStatusChip(for row: KnowledgeObjectSummaryRow) -> some View {
        let status = FileIndexStatus.classify(
            sourceType: row.sourceType,
            chunkCount: row.preview.isEmpty ? 0 : 1,
            soundNotRead: MediaSoundNotRead.isMarked(row.preview))
        // A2 (module .importLifecycle) — when on, show the unified lifecycle state
        // (adds needs-password / failed / partial with omission disclosure). Off ⇒
        // the original FileIndexStatus label.
        if KnowledgeModuleFlags.isEnabled(.importLifecycle) {
            let life = SourceLifecycle.derive(.init(index: status))
            let lc: Color = {
                switch life {
                case .searchable:                 return .green
                case .partial:                    return .yellow
                case .processing, .queued:        return .blue
                case .needsPassword:              return .orange
                case .failed, .excluded:          return .secondary
                }
            }()
            Text(Self.plainLabel(life))
                .font(.caption2.weight(.medium))
                .foregroundStyle(lc)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(lc.opacity(0.12), in: Capsule())
                .help(life.disclosesOmission
                      ? String(localized: "Results may leave this file out until it is fully read. (\(life.label))", bundle: L10n.bundle, comment: "Tooltip; the argument is the reader's own term for the file's state")
                      : String(localized: "How this file was read (\(life.label))", bundle: L10n.bundle, comment: "Tooltip; the argument is the reader's own term for the file's state"))
        } else {
        let color: Color = {
            switch status {
            case .indexed, .transcribed, .expanded: return .green
            case .limitedScan:                      return .yellow
            case .notTranscribed, .notExpanded, .soundNotRead: return .orange
            case .unsupported:                      return .secondary
            }
        }()
        Text(Self.plainLabel(status))
            .font(.caption2.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.12), in: Capsule())
            .help(String(localized: "How this file was read (\(status.label))", bundle: L10n.bundle, comment: "Tooltip; the argument is the reader's own term for the file's state"))
        }
    }

    /// Persona walk 2026-12-07: the status in everyday words; the reader's own term stays in the tooltip.
    static func plainLabel(_ s: FileIndexStatus) -> String {
        switch s {
        case .indexed: return String(localized: "Read", bundle: L10n.bundle, comment: "A file's reading state, short label")
        case .limitedScan: return String(localized: "Partly read (scan)", bundle: L10n.bundle, comment: "A file's reading state, short label")
        case .transcribed: return String(localized: "Transcribed", bundle: L10n.bundle, comment: "A file's reading state, short label")
        case .notTranscribed: return String(localized: "Not transcribed yet", bundle: L10n.bundle, comment: "A file's reading state, short label")
        case .soundNotRead: return String(localized: "Sound not read on this Mac", bundle: L10n.bundle, comment: "A video's reading state, short label: the file is kept but its sound could not be read on this Mac")
        case .expanded: return String(localized: "Opened", bundle: L10n.bundle, comment: "A file's reading state, short label")
        case .notExpanded: return String(localized: "Not opened yet", bundle: L10n.bundle, comment: "A file's reading state, short label")
        case .unsupported: return String(localized: "Kept, not read", bundle: L10n.bundle, comment: "A file's reading state, short label")
        }
    }

    static func plainLabel(_ s: SourceLifecycleState) -> String {
        switch s {
        case .queued: return String(localized: "Waiting to be read", bundle: L10n.bundle, comment: "A file's reading state, short label")
        case .processing: return String(localized: "Being read", bundle: L10n.bundle, comment: "A file's reading state, short label")
        case .searchable: return String(localized: "Read", bundle: L10n.bundle, comment: "A file's reading state, short label")
        case .partial: return String(localized: "Partly read", bundle: L10n.bundle, comment: "A file's reading state, short label")
        case .needsPassword: return String(localized: "Needs password", bundle: L10n.bundle, comment: "A file's reading state, short label")
        case .failed: return String(localized: "Couldn't read", bundle: L10n.bundle, comment: "A file's reading state, short label")
        case .excluded: return String(localized: "Left out", bundle: L10n.bundle, comment: "A file's reading state, short label")
        }
    }

    private func icon(for type: SourceType) -> String {
        switch type.category {
        case .document: return "doc.text"
        case .spreadsheet: return "tablecells"
        case .presentation: return "rectangle.on.rectangle"
        case .email: return "envelope"
        case .image: return "photo"
        case .audio: return "waveform"
        case .video: return "video"
        case .archive: return "archivebox"
        case .chat: return "message"
        case .browserHistory: return "safari"
        case .hostArtifact: return "cpu"          // HOST-* — machine evidence
        case .unknown: return "doc"
        }
    }

    /// Register every dropped directory as a watched root. Files (non-dirs)
    /// are ignored — this screen watches folders, not individual files.
    private func handleFolderDrop(_ providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            handled = true
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url, url.hasDirectoryPath else { return }
                Task { @MainActor in
                    do { try appState.bookmarks.register(url: url) }
                    catch {
                        KalsmritikoshLog.ui.error("Drop-registered folder failed: \(String(describing: error), privacy: .public)")
                        await refresh()
                        return
                    }
                    // IN-01 — a dropped folder is read now (as a chosen one is), its files recorded as dropped in the batch receipt.
                    if !ingesting {
                        ingesting = true
                        _ = await appState.ingestAllRoots(arrivals: IntakeArrivalHint(channel: .dragDrop, roots: [url]))
                        ingestSummary = appState.lastIngestSummary
                        ingesting = false
                    }
                    await refresh()
                }
            }
        }
        return handled
    }

    private func pickFolder() { showFolderPicker = true }

    /// .fileImporter hands back a security-scoped folder URL — start access
    /// before creating the security-scoped bookmark.
    private func registerFolder(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do { try appState.bookmarks.register(url: url) }
        catch { KalsmritikoshLog.ui.error("Bookmark registration failed: \(error.localizedDescription, privacy: .public)"); return }
        // UI journey run d (D-4): a folder the person just chose is read now, not after a second
        // press of "Ingest All" (unchanged files in other folders skip by hash).
        guard !ingesting else { return }
        ingesting = true
        Task { @MainActor in
            defer { ingesting = false }
            _ = await appState.ingestAllRoots(arrivals: IntakeArrivalHint(channel: .fileImport, roots: [url]))
            await refresh()
        }
    }
}

/// UI review M11 (2026-12-18) — the Evidence page's reading counts, made to add up: of the files processed, each is read,
/// partly read, kept with no text read, or could not be read (read + partly + kept + unreadable = processed ≤ total). "Could not be read" is the failed-attempt
/// count, the same one Needs attention lists by name; "partly read" comes from the durable readiness (searchable, partial).
nonisolated struct ReadingTally: Equatable, Sendable {
    let total: Int
    let processed: Int
    let read: Int
    let partly: Int
    let unreadable: Int
    /// A10 (2026-12-22): kept with no text read (a blank scan, a deferred recording) — processed, not read, not failed.
    var keptNoText = 0

    init(progress p: AppState.IngestProgress, partial: Int) {
        total = max(p.filesTotal, 0)
        processed = min(max(p.filesDone, 0), total)
        unreadable = min(max(p.filesFailed, 0), processed)
        keptNoText = min(max(p.filesKeptNoText, 0), processed - unreadable)
        partly = min(max(partial, 0), processed - unreadable - keptNoText)
        read = processed - unreadable - keptNoText - partly
    }

    /// Still reading: some files are not processed yet.
    var busy: Bool { processed < total }

    /// "10 files · 9 read · 1 could not be read" (while reading: "… · 7 processed so far · …"). Each part is its own
    /// complete, translated phrase; a zero "partly read" or "could not be read" is left out.
    var line: String {
        var parts = [String(localized: "\(total) files", bundle: L10n.bundle)]
        if busy {
            parts.append(String(localized: "\(processed) processed so far", bundle: L10n.bundle, comment: "Evidence reading summary: how many of the files have been handled so far"))
        }
        parts.append(String(localized: "\(read) read", bundle: L10n.bundle, comment: "Evidence reading summary: how many files had their text read"))
        if partly > 0 {
            parts.append(String(localized: "\(partly) partly read", bundle: L10n.bundle, comment: "Evidence reading summary: how many files were only partly read"))
        }
        if keptNoText > 0 {
            parts.append(String(localized: "\(keptNoText) kept, no text read", bundle: L10n.bundle, comment: "Evidence reading summary: how many files were kept but gave no text (a blank scan, a recording not transcribed)"))
        }
        if unreadable > 0 {
            parts.append(String(localized: "\(unreadable) could not be read", bundle: L10n.bundle, comment: "Evidence reading summary: how many files could not be read (listed under Needs attention)"))
        }
        return parts.joined(separator: " · ")
    }
}
