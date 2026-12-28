//
//  OnboardingView.swift
//  Kalsmritikosh
//
//  First-run flow: introduces Kalsmritikosh, surfaces detected hardware tier,
//  lists which capability tiers will be auto-recommended, and lets the
//  user pick their first folder to index. Skippable; reappears only
//  when no folders + no KOs exist.
//

import SwiftUI
import UniformTypeIdentifiers

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

public struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var step: Step = .welcome
    @State private var detectedTier: String = "—"
    @State private var providerCount: Int = 0
    @State private var ramGB: Int = 0
    /// §1.1 (owner decision 2026-09-27) — the persona chosen during
    /// onboarding. Same key the sidebar's "For you" section and the
    /// change-focus sheet read, so there is one source of truth.
    @AppStorage("kalsmritikosh.persona") private var personaID: String = ""
    @AppStorage("kalsmritikosh.fromDevonthink") private var fromDevonthink = false
    @AppStorage("kalsmritikosh.standalone") private var standalone = false
    /// D1 — what the person is investigating, and the name of their first case.
    @State private var investigationKindID: String = WorkProfile.subject(AppDefaults.store) ?? ""
    @State private var workPersona: WorkPersona? = WorkProfile.persona(AppDefaults.store)
    @State private var firstCaseTitle: String = ""

    enum Step: Int {
        case welcome, persona, hardware, folder, scope, done

        /// The step after this one. iPhone and iPad skip "What this Mac can do" (memory and the on-device model are
        /// the Mac's).
        var next: Step {
            var s = Step(rawValue: rawValue + 1) ?? .done
            #if !os(macOS)
            if s == .hardware { s = .folder }
            #endif
            return s
        }

        /// The step before this one (the same skip).
        var previous: Step {
            var s = Step(rawValue: rawValue - 1) ?? .welcome
            #if !os(macOS)
            if s == .hardware { s = .persona }
            #endif
            return s
        }
    }

    /// Counts pulled from the live ledger after the user picks a
    /// folder, so the scope step can say "here's exactly what
    /// kalsmritikosh has indexed so far" rather than abstract claims.
    @State private var scopeCounts: ScopeCounts = .empty

    public struct ScopeCounts: Sendable {
        public var files: Int
        public var objects: Int
        public var entities: Int
        public var events: Int
        public var memoryObjects: Int

        public static let empty = ScopeCounts(files: 0, objects: 0, entities: 0, events: 0, memoryObjects: 0)
    }

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            #if os(macOS)
            content
                .padding(40)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            #else
            // iPhone and iPad: a sheet is shorter than a Mac window — the page scrolls, with less padding.
            ScrollView { content.padding(20) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            #endif
            Divider()
            footer
        }
        .platformFrame(minWidth: 640, minHeight: 480)
        // Always give the user a way out — a close button in the corner and
        // the standard ⎋ (Escape) shortcut. Onboarding is optional; they can
        // set everything up later from Sources / Settings.
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: { Label("Clear", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding(10) }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)   // Escape
            .help("Close — you can add folders later from Sources")
        }
        .task { await loadProfile() }
        .onChange(of: step) { _, newStep in
            if newStep == .scope {
                Task { await loadScopeCounts() }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Image(systemName: "books.vertical.fill")
                .scaledFont(32, relativeTo: .largeTitle)
                .foregroundStyle(.tint)
            Text("Welcome to Investigations Made Easy")
                .font(.title.bold())
            Text("From evidence to findings")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 20)
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .welcome:
            welcomeStep
        case .persona:
            personaStep
        case .hardware:
            hardwareStep
        case .folder:
            folderStep
        case .scope:
            scopeStep
        case .done:
            doneStep
        }
    }

    /// Trust-and-transparency panel: shows exactly which file
    /// categories kalsmritikosh processes, what the enrichment
    /// ladder produces, and (once any data exists) the live ledger
    /// counts so the user can verify what's actually been indexed.
    private var scopeStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What the app can see")
                .font(.headline)
            Text("From every folder you add, the app reads:")
                .font(.callout)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 6) {
                // P8.8 — advertise ONLY the formats in SUPPORTED_FORMATS_V1.
                // Locked exclusions (DOC/XLS/PPT, MSG/PST/OST/NSF) are NOT claimed.
                seeRow("Documents", "PDF, DOCX, TXT, Markdown, RTF, ODT, EPUB", "doc.text")
                seeRow("Spreadsheets", "XLSX, CSV, ODS", "tablecells")
                seeRow("Presentations", "PPTX", "rectangle.on.rectangle")
                seeRow("Email", "MBOX, EML, EMLX (Apple Mail)", "envelope")
                seeRow("Images", "PNG, JPG, HEIC, TIFF, WebP (with OCR)", "photo")
                seeRow("Audio & video", "MP3, WAV, M4A, video — transcribed on this Mac while importing (Apple Speech, in the case's language, otherwise this Mac's) while “Transcribe audio & video” is on in Settings ▸ Modules (the default); otherwise kept, and transcribable later in Transcripts", "waveform")
                seeRow("Archives", "ZIP — expanded, then read", "archivebox")
            }
            Divider().padding(.vertical, 6)
            Text("What it extracts (privacy-first, on-device):")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack(spacing: 18) {
                scopeCount("Files", scopeCounts.files)
                scopeCount("Objects", scopeCounts.objects)
                scopeCount("Entities", scopeCounts.entities)
                scopeCount("Events", scopeCounts.events)
                scopeCount("Memory", scopeCounts.memoryObjects)
            }
            Text("Open Evidence ▸ Sources anytime to see how each file was read, or Everything else ▸ Explore to browse what has been extracted.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: 560)
    }

    private func seeRow(_ title: String, _ formats: String, _ icon: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).foregroundStyle(.tint).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.medium))
                Text(formats).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func scopeCount(_ label: String, _ n: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(n)")
                .font(.title3.monospaced())
                .foregroundStyle(n > 0 ? .primary : .secondary)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(minWidth: 60)
    }

    /// §1.1 — choose your focus. Optional (Continue works without a pick);
    /// it tailors the sidebar only — every screen stays reachable, and the
    /// answers themselves never depend on it.
    private var personaStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Owner 2026-12-06: the one persona and subject chooser (WorkProfile) — the same one as Settings ▸ Your work.
            ScrollView {
                WorkProfilePicker(persona: Binding(get: { workPersona }, set: { p in
                    workPersona = p
                    if let p {
                        WorkProfile.choose(persona: p, subject: investigationKindID.isEmpty ? p.defaultSubject : investigationKindID)
                        personaID = p.sidebarFocus
                        ModulePreset.apply(persona: p.sidebarFocus)   // switches ON this role's tools; never off
                    }
                }), subject: Binding(get: { investigationKindID }, set: { id in
                    investigationKindID = id
                    if let p = workPersona { WorkProfile.choose(persona: p, subject: id) }
                }), compact: true)
                Text("The judgement stays yours: the app documents the investigation, it does not decide it. Answers and evidence are the same for everyone.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            #if os(macOS)
            .frame(maxHeight: 300)
            #endif
            if !investigationKindID.isEmpty {
                TextField("Name your first case (optional) — e.g. \u{201C}Acme expense complaint\u{201D}", text: $firstCaseTitle)
                    .textFieldStyle(.roundedBorder)
            }
            #if os(macOS)   // DEVONthink import and Spotlight are the Mac's
            Toggle("I\u{2019}m coming from DEVONthink (switch on the DEVONthink import and Send to DEVONthink)", isOn: Binding(
                get: { fromDevonthink },
                set: { on in fromDevonthink = on; if on { ModulePreset.apply(persona: "devonthink") } }))
                .font(.callout)
            Toggle("I\u{2019}ll use it on its own, without DEVONthink (switch on tags, highlights, rules and the other organising tools; Spotlight and sync stay off)", isOn: Binding(
                get: { standalone },
                set: { on in standalone = on; if on { ModulePreset.applyStandalone() } }))
                .font(.callout)
            #endif
            Text("Every focus starts with the same core: bring documents in, search them exactly, review the evidence, track what is open and export a cited report. A focus adds only the tools its work needs; specialist tools are listed by task in Settings \u{2192} Modules.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: 560)
    }

    /// §6.1 — three ways in, up front: the isolated sample with its tutorial, your own documents, or a
    /// case you already have. Private mode, the trial, Help and recovery in one plain sentence each.
    private var welcomeStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            // CS3 (owner 2026-12-10 §2.1): the display language first, before any profession is chosen.
            // Owner 2026-12-22: English only in this release — the chooser returns when the other languages are on.
            if InterfaceLanguage.otherLanguagesOn {
                LanguageChooser(compact: true)
                Divider()
            }
            // The four ways in: a row on the Mac, a column on iPhone and iPad (a row does not fit a sheet there).
            welcomeButtonLayout {
                Button {
                    UserDefaults.standard.set(true, forKey: "kalsmritikosh.onboarding.shown")
                    HelpTutorial.replay()
                } label: { Label("Try a sample case", systemImage: "graduationcap") }
                    .buttonStyle(.borderedProminent)
                    .help("Opens the bundled sample in its own separate library with a step-by-step tutorial. Nothing is mixed with your documents; no purchase is needed. The app relaunches.")
                    .accessibilityIdentifier("onboarding.trySample")
                // S12 (HELP-01) / Ease fixes B — the one "New case…" sheet in Cases, question first, no wizard.
                Button {
                    UserDefaults.standard.set(true, forKey: "kalsmritikosh.onboarding.shown")
                    AppDefaults.store.set(true, forKey: FirstCaseEntry.pendingKey)
                    dismiss()
                    SurfaceOpener.open(.cases)
                } label: { Label("New case…", systemImage: "questionmark.bubble") }
                    .help(CaseMapControlHelp.text("New case…"))
                    .accessibilityIdentifier("onboarding.startQuestion")
                Button {
                    step = .persona
                } label: { Label("Start with my documents", systemImage: "folder.badge.plus") }
                    .help("Choose what you are investigating, then the first folder to read.")
                    .accessibilityIdentifier("onboarding.startDocuments")
                Button {
                    dismiss()
                    SurfaceOpener.open(.cases)
                } label: { Label("Resume a case", systemImage: "folder.badge.person.crop") }
                    .help("Open Cases with the cases you can return to.")
                    .accessibilityIdentifier("onboarding.resumeCase")
            }
            .controlSize(.large)
            Divider()
            bullet("Private by default: in Private mode your documents are read on this Mac and the app opens no connection for them. AI is optional — your own Anthropic key or an AI plan — and no case document goes to the AI until you allow it for that case.")
            bullet("Documents, email, spreadsheets, presentations, scans and recordings become dated, cited facts; unreadable files are listed as unreadable, never filled in.")
            bullet("Ask a question or run a job: every claim carries a citation you can open. The quotation is checked; whether the document is right is your call.")
            bullet("The app is built to work with AI. \(OfflineSearchResults.withoutAI)")
            bullet("A 14-day free trial of Workbench (no AI) is offered when Apple finds your account eligible; after any trial or subscription ends, your cases stay readable and export, backup and recovery keep working.")
            bullet("Help is one keystroke away (⌘?) and works offline; a complete backup with its recovery key lives under Settings ▸ Your data.")
        }
        .frame(maxWidth: 560)
    }

    /// §6.1 — what this Mac can do, in plain words; the technical figures sit behind a disclosure.
    private var hardwareStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What this Mac can do").font(.headline)
            Text(plainCapabilitySummary)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 520, alignment: .leading)
            // RC-2 — requirements honesty, stated up front: what on-device AI
            // needs, and that evidence-only mode is a STATE, not an error.
            VStack(alignment: .leading, spacing: 6) {
                Label(Self.aiProseTitle, systemImage: "cpu")
                    .font(.callout.weight(.semibold))
                Text(Self.aiProseBody)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 520, alignment: .leading)
            }
            .padding(.top, 4)
            .accessibilityElement(children: .combine)
            // UI run h, H-6: the spoken text is the visible text, not a paraphrase.
            .accessibilityLabel("\(Self.aiProseTitle). \(Self.aiProseBody)")
            DisclosureGroup("Technical details") {
                VStack(spacing: 6) {
                    HStack {
                        Label("Memory", systemImage: "memorychip")
                        Spacer()
                        Text("\(ramGB) GB").font(.callout.monospaced())
                    }
                    HStack {
                        Label("Performance tier", systemImage: "speedometer")
                        Spacer()
                        Text(detectedTier.capitalized).font(.callout.monospaced())
                    }
                    HStack {
                        Label("AI providers ready", systemImage: "brain")
                        Spacer()
                        Text("\(providerCount)").font(.callout.monospaced())
                    }
                    Text("The app picks a model that fits this hardware; Settings ▸ Local model setup lets you change it.")
                        .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.top, 6)
            }
            .font(.callout)
        }
        .frame(maxWidth: 520)
    }

    static let aiProseTitle = "AI-written prose — what it needs"
    static let aiProseBody = "AI-written prose needs Apple silicon with Apple Intelligence enabled (English, supported regions). Without it, Investigations Made Easy still answers every question from your evidence — quotes, dates, and counts, each with citations — just in plainer prose. Answers may also be slower until first indexing completes."

    /// One paragraph a beginner can act on, from the detected hardware.
    private var plainCapabilitySummary: String {
        var parts: [String] = []
        if ramGB >= 16 {
            parts.append("This Mac has enough memory (\(ramGB) GB) to read large archives and run the on-device AI comfortably.")
        } else if ramGB > 0 {
            parts.append("This Mac has \(ramGB) GB of memory: reading documents, searching and cited answers work; very large archives and deep AI passes will be slower, so start with one folder.")
        } else {
            parts.append("Reading documents, searching and cited answers work on this Mac.")
        }
        parts.append(providerCount > 0
                     ? "An AI model is ready, so answers and summaries can be phrased in prose."
                     : "No AI model is ready yet, so answers come as quoted evidence with citations until one is set up in Settings.")
        parts.append("Scans are read by OCR and recordings are transcribed on this Mac; both take longer than text files.")
        return parts.joined(separator: " ")
    }

    @State private var showFolderPicker = false

    private var folderStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Pick your first folder").font(.headline)
            Text("Choose a folder Investigations Made Easy should monitor. Documents inside become searchable, summarizable, and answerable. You can add more later from Evidence ▸ Sources, or add files straight into a case with “Add documents…” on the case.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 520, alignment: .leading)
            Button {
                showFolderPicker = true
            } label: {
                Label("Choose folder…", systemImage: "folder.badge.plus")
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .fileImporter(isPresented: $showFolderPicker,
                          allowedContentTypes: [.folder],
                          allowsMultipleSelection: false) { result in
                if case .success(let urls) = result, let url = urls.first { registerFolder(url) }
            }
            // Phase L — App Store reviewer affordance. Lets a
            // reviewer (or a curious user) ingest the bundled
            // ProjectDelta fixture in one click instead of having
            // to provide their own data.
            if let demoURL = Self.bundledDemoArchiveURL() {
                Button {
                    tryDemoArchive(at: demoURL)
                } label: {
                    Label("Try the sample archive", systemImage: "sparkles")
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                }
                .controlSize(.small)
                Text("Opens the bundled Project Delta sample (eight emails and contracts) in its own separate library with the step-by-step tutorial, so you can see the path from documents to an exported report without adding your data \u{2014} nothing is mixed with your own documents. The app relaunches; \u{201C}Back to my archive\u{201D} returns you.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 520, alignment: .leading)
            }
            if !appState.bookmarks.roots.isEmpty {
                Text("\(appState.bookmarks.roots.count) folders added.")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        }
    }

    /// Resolve the bundled demo archive's URL. Returns nil when the
    /// fixture isn't shipped in this build. Delegates to DemoArchive,
    /// which also handles the FLATTENED resource layout the synchronized
    /// folder produces (the old subdirectory lookup returned nil there and
    /// this button silently vanished — RC physical proof, 2026-08-28).
    static func bundledDemoArchiveURL() -> URL? {
        DemoArchive.url()
    }

    /// §1.1 — the sample opens in its OWN ledger (relaunch), never in the
    /// user's. `url` stays in the signature: the button only appears when the
    /// fixtures resolve, and the sample boot re-resolves them itself.
    private func tryDemoArchive(at url: URL) {
        UserDefaults.standard.set(true, forKey: "kalsmritikosh.onboarding.shown")
        HelpTutorial.replay()   // §6.2 — the sample opens with its tutorial; replay() enters the sample mode
    }

    private var doneStep: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .scaledFont(36, relativeTo: .largeTitle)
                .foregroundStyle(.green)
            Text("You're ready.").font(.title3.bold())
            Text(Self.doneText(folders: appState.bookmarks.roots.count, canRead: PurchaseCenter.shared.entitlement.allowsPaidUse))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
                .fixedSize(horizontal: false, vertical: true)
            Button { SurfaceOpener.openHelp(HelpRegistry.getStarted.id); dismiss() } label: { Label("Open the Get started guide", systemImage: "book") }
                .controlSize(.small)
        }
    }

    /// Love programme L1 (2026-12-06): the last page says what is really happening — a folder is read only when a plan
    /// allows it; with no folder the person starts from the sample case or a new case.
    static func doneText(folders: Int, canRead: Bool) -> String {
        // CS3c: each case is one complete paragraph in the catalogue (the next steps included).
        if folders == 0 { return String(localized: "You can try the sample case at any time from Help ▸ Replay the Tutorial (Sample Case). Next: Cases ▸ “New case…” names your case and its question, “Add documents…” brings files into it, and “Ask about this case” answers with quotes you can open. When you are ready, export the report from the case as PDF or Word.", bundle: L10n.bundle) }
        if canRead { return String(localized: "Your folder is being read (Evidence ▸ Sources shows “Ready” when done). Next: Cases ▸ “New case…” names your case and its question, “Add documents…” brings files into it, and “Ask about this case” answers with quotes you can open. When you are ready, export the report from the case as PDF or Word.", bundle: L10n.bundle) }
        return String(localized: "Your folder is saved. Reading it starts when you choose a plan — Workbench starts with a 14-day free trial. Next: Cases ▸ “New case…” names your case and its question, “Add documents…” brings files into it, and “Ask about this case” answers with quotes you can open. When you are ready, export the report from the case as PDF or Word.", bundle: L10n.bundle)
    }

    private var footer: some View {
        HStack {
            if step != .welcome {
                Button("Back") {
                    step = step.previous
                }
            }
            Spacer()
            Button(step == .done ? "Finish" : "Continue") {
                if step == .done {
                    // D1 — open the first case for the persona chosen, when the person named it.
                    if let kind = InvestigationKindChoice.choice(subject: investigationKindID, persona: workPersona),
                       !firstCaseTitle.trimmingCharacters(in: .whitespaces).isEmpty {
                        let title = firstCaseTitle
                        Task { await appState.createStarterCase(title: title, kind: kind) }
                    }
                    dismiss()
                } else {
                    step = step.next
                }
            }
            .keyboardShortcut(.defaultAction)
            // Love programme L1: a folder is optional here (the sample case and "New case…" need none).
        }
        .padding()
    }

    private var welcomeButtonLayout: AnyLayout {
        #if os(macOS)
        AnyLayout(HStackLayout(spacing: 10))
        #else
        AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
        #endif
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.tint)
            Text(PlatformWording.device(text)).font(.callout)
        }
    }

    /// .fileImporter hands back a security-scoped folder URL — start access
    /// before creating the security-scoped bookmark.
    private func registerFolder(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        try? appState.bookmarks.register(url: url)
    }

    private func loadProfile() async {
        if let hw = appState.hardware {
            detectedTier = hw.tier.rawValue
            ramGB = Int(hw.totalRAMBytes / 1_073_741_824)
        }
        if let caps = appState.capabilities {
            providerCount = await caps.allProviders().count
        }
    }

    /// Pull live counts from each repo. Each lookup is independent
    /// so a single failing repo doesn't blank the panel — the field
    /// stays at its last value (zero on first load).
    private func loadScopeCounts() async {
        var next = ScopeCounts.empty
        if let files = appState.files {
            next.files = (try? await files.count()) ?? 0
        }
        if let objects = appState.objects {
            next.objects = (try? await objects.count()) ?? 0
        }
        if let entities = appState.entities {
            next.entities = (try? await entities.canonicalCount()) ?? 0
        }
        if let events = appState.events {
            next.events = (try? await events.count()) ?? 0
        }
        if let memories = appState.memoryRepo {
            next.memoryObjects = (try? await memories.count()) ?? 0
        }
        await MainActor.run { self.scopeCounts = next }
    }
}
