//
//  KalsmritikoshApp.swift
//  Kalsmritikosh
//
//  App entry. Owns the single AppState instance and hosts RootView.
//  AppState boots SQLite + sqlite-vec + migrations in the background;
//  RootView reads `phase` and shows the right surface as soon as the
//  database is ready.
//

import SwiftUI
import os
import CoreSpotlight
#if canImport(TipKit)
import TipKit
#endif

@main
struct KalsmritikoshApp: App {
    /// §1.1 — in sample-archive mode the folder store is in-memory only, so
    /// the user's saved folders are neither loaded nor overwritten.
    #if !os(macOS)
    /// iPhone and iPad: an app is suspended, not asked to quit — pending studio writes are flushed when it goes to the
    /// background (the Mac's quit guard, AppTerminationGuard, does this on Quit).
    @Environment(\.scenePhase) private var scenePhase
    #endif

    @State private var appState = KalsmritikoshApp.ephemeralFolderStoreRequested
        ? AppState(bookmarks: BookmarkStore(ephemeral: true))
        : AppState()

    /// The saved folders are neither loaded nor overwritten in sample-archive mode, nor (DEBUG only)
    /// under the acceptance-case fixture. The fixture's launch argument is not read in Release
    /// (App Store completion §5).
    private static var ephemeralFolderStoreRequested: Bool {
        #if DEBUG
        UITestIsolation.prepare()   // Track C — before any preference is read (saves or restores the owner's preferences)
        #endif
        if SampleArchiveMode.isActive { return true }
        #if DEBUG
        return AcceptanceCaseGUIFixture.isRequested
        #else
        return false
        #endif
    }

    /// K7 — on Quit, pending studio writes finish (or the person is asked) before the app exits.
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppTerminationGuard.self) private var terminationGuard
    #endif

    /// N-6 — the menu-bar panel's switch (the module's own persisted key). Its value only re-runs the update below,
    /// which reads the module switch itself (on by default since 2026-11-15).
    @AppStorage("kalsmritikosh.product.menuBarAsk") private var menuBarAskOn = ProductModule.menuBarAsk.spec.defaultEnabled

    init() {
        InterfaceLanguage.applyReleaseLanguage()   // owner 2026-12-22: English only in this release (first, before any text)
        #if canImport(TipKit)
        if #available(macOS 15.0, *) {
            try? Tips.configure([
                .displayFrequency(.immediate),
                .datastoreLocation(.applicationDefault)
            ])
        }
        #endif
        DiagnosticsReporter.shared.start()   // U-4 — MetricKit crash/hang reports, saved on this Mac only
        ModuleScopeMigration.run()                // 2026-11-06 scope: an earlier install keeps its old defaults
        ModulePreset.refreshInvestigationRole()   // an earlier Investigator gets the role's current tools, once
        #if DEBUG
        // GUI walk (DEBUG only): `--ui-walk-simulated-plan=aiIncluded|aiPro` with `--acceptance-case` or the sample
        // archive — a simulated verified AI plan and credit receipt; nothing can be sent or bought. Refused otherwise.
        UIWalkSimulatedPlan.activate(arguments: CommandLine.arguments, sampleMode: SampleArchiveMode.isActive,
                                     center: PurchaseCenter.shared, meter: AICreditMeter.shared, publishProcessWide: true)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            // Owner 2026-12-24: the Terms of Use and Privacy Policy are agreed to before the app is used.
            AgreementGated { RootView() }
                .environment(appState)
                #if !os(macOS)
                // iOS: a library switch (the sample archive) makes a new app state; every screen is rebuilt for it.
                .id(ObjectIdentifier(appState))
                .task {
                    for await _ in NotificationCenter.default.notifications(named: .kalsmritikoshSwitchLibraryInPlace) {
                        await switchLibraryInPlace()
                    }
                }
                #endif
                // O-3/O-7 — the Online badge with one-click return to Private, and the failure banner, sit at the top of
                // the split view's detail column (RootView.main): GUI walk 2026-12-09 — as a window-level safeAreaInset the
                // split view's columns ignored it and every screen's header was drawn under the bar.
                // O-5, plan A, AI-36 — the three permission sheets (kept in one modifier: the long chain
                // timed out the CI type-checker on Xcode 26).
                .modifier(ConsentSheets())
                // UB1 — after a verified AI plan purchase or restore, or "Turn on AI…": the one-step setup
                // (terms + "Allow AI to read case documents you permit"); never over the plans sheet.
                .sheet(item: Binding(get: { PurchaseCenter.shared.paywallRequested == nil ? AISetupCenter.shared.offer : nil },
                                     set: { AISetupCenter.shared.offer = $0 })) { kind in
                    AISetupSheet(kind: kind).environment(appState)
                }
                // UI review 2026-12-18 (M1): the app follows the system appearance (Light or Dark), like Apple's own apps.
                .purchaseGate()                 // subscription with a 14-day introductory trial; legacy unlock honoured (Purchase.swift)
                .appLockOverlay()               // W2-7 — Touch ID / password lock
                // W1-5 — kalsmritikosh:// links (scheme registered in the target's URL Types).
                .onOpenURL { url in Task { await appState.handleDeepLink(url) } }
                #if os(macOS)
                // P-3 — File ▸ Import from iPhone or iPad (Continuity Camera), with "Import from iPhone or iPad" on.
                .importsItemProviders(ProductModuleFlags.isEnabled(.captureExtensions) ? DeviceImport.acceptedTypes : []) { providers in
                    Task { await appState.importFromDevice(providers) }
                    return true
                }
                #endif
                // W3-7 — a Spotlight result was opened.
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    if let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String {
                        Task { await appState.openSpotlightItem(id) }
                    }
                }
                .sheet(item: Binding(get: { appState.deepLinkTarget },
                                     set: { appState.deepLinkTarget = $0 })) { target in
                    CitationSourceSheet(target: target) { appState.deepLinkTarget = nil }
                        .environment(appState)
                }
                .sheet(item: Binding(get: { appState.deepLinkPassage },
                                     set: { appState.deepLinkPassage = $0 })) { opened in
                    CitedPassageSheet(opened: opened) { appState.deepLinkPassage = nil }
                        .environment(appState)
                }
                .alert("Link", isPresented: Binding(get: { appState.deepLinkMessage != nil },
                                                   set: { if !$0 { appState.deepLinkMessage = nil } })) {
                    Button("OK") { appState.deepLinkMessage = nil }
                } message: {
                    Text(appState.deepLinkMessage ?? "")
                }
                // N-6 — the menu-bar item follows its module switch (AppKit status item, not a scene).
                #if os(macOS)
                .onChange(of: menuBarAskOn, initial: true) { _, _ in MenuBarAskController.shared.update(appState: appState) }
                #endif
                .task {
                    // W2-7 — when this process is only the unit-test host, never open the person's
                    // ledger: tests boot their own AppState on temporary ledgers. Booting the real
                    // one here would convert it with the TEST Keychain key and lock the person out.
                    if TestHost.isActive { return }
                    // GUI walk D1 — this task runs once per WINDOW (File ▸ New Window opens another). The launch
                    // sequence runs once per process; a later window attaches to the state already booted, and a
                    // window opened while it runs waits for it. Nothing is booted, re-created or erased twice.
                    await appState.startOnce { await Self.launch(appState) }
                }
        }
        .defaultSize(width: 1100, height: 720)
        #if !os(macOS)
        .onChange(of: scenePhase) { _, phase in
            guard phase == .background else { return }
            Task { @MainActor in
                if await !StudioStorage.flushAll() {
                    KalsmritikoshLog.app.error("Going to the background: a studio change could not be written yet")
                }
            }
        }
        #endif
        // GUI walk D1 — a launch always presents the main window, even when the restored window state holds none
        // (the walk's first launch showed only the menu bar).
        #if os(macOS)
        .defaultLaunchBehavior(.presented)
        #endif
        .commands {
            #if os(macOS)
            ImportFromDevicesCommands()   // P-3 — Take Photo / Scan Documents from a nearby iPhone or iPad
            #endif
            CaseReviewCommands()          // ⌥⌘↓ ⌥⌘↑ ⌥⌘Y ⌥⌘N ⌥⌘L in a case's contradiction review, the note field focused too
            // D-10 — menu-bar mirrors of palette entries. Each item posts its
            // catalog entry id; RootView resolves it through the SAME target
            // router as ⌘K, so the menu can never drift from the palette.
            // Bonus: macOS Help-menu search now finds these by name.
            CommandGroup(after: .newItem) {
                // Ease fixes B — the one way to start a case, also from the menu.
                Button("New case…") { FirstCaseEntry.requestNewCase() }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Button("Add Folder…") { postPaletteEntry("act.addFolder") }
                Button("Read all folders") { postPaletteEntry("act.ingestAll") }
            }
            // Unified path MAP-14 (owner 2026-11-22, round 2) — not tested yet. Menu commands for the five screens, routed
            // through the palette's go.* entries (one behaviour table, D-10) to the screen that hosts each.
            // Persona walk 2026-12-07: named in everyday words (were "Evidence Bar Chart (Answer Journal)", "Claim Canvas",
            // "Graph Explorer", "Report Editor", "Table Workbench (DataLab)"); the two Answer Journal entries opened the
            // same screen and are one item.
            CommandMenu("Go") {
                Button("Past Answers and Their Evidence") { postPaletteEntry("go.\(Destination.answers.rawValue)") }
                Button("People and Connections") { postPaletteEntry("go.\(Destination.connections.rawValue)") }
                Button("Report and Sign-Off") { postPaletteEntry("go.\(Destination.handoff.rawValue)") }
                Button("Tables and Figures") { postPaletteEntry("go.\(Destination.dataLab.rawValue)") }
            }
            // UI review 2026-12-18 (M6): the app menu's standard "Settings…" item with ⌘, (Apple's convention), opening the
            // Settings page through the same palette route as the sidebar.
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { postPaletteEntry("go.\(Destination.settings.rawValue)") }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(after: .appSettings) {
                // Navigation only: opens Settings anchored at "Your data".
                // The type-to-confirm sheet there remains the sole erase trigger.
                Button("Delete All My Data…") { postPaletteEntry("act.deleteAllData") }
            }
            // §6.6 — the Help menu: the searchable offline help, the Get started guide, the replayable
            // tutorial and introduction, subscription management and the support page. All of it stays
            // reachable before a purchase and after a subscription ends.
            CommandGroup(replacing: .help) {
                Button("Investigations Made Easy Help") { SurfaceOpener.open(.guide) }
                    .keyboardShortcut("?", modifiers: .command)
                Button("Get Started Guide") { SurfaceOpener.openHelp(HelpRegistry.getStarted.id) }
                Divider()
                Button("Replay the Tutorial (Sample Case)") { HelpTutorial.replay() }
                Button("Replay the Case Map Tutorial") { HelpTutorial.replay(.caseMap) }
                Button("Replay the Smart Map Guide") { HelpTutorial.replay(.smartMap) }
                Button("Case Map Keyboard Shortcuts") { SurfaceOpener.openHelp("task-case-map-keyboard") }
                Button("Replay the Introduction") { SurfaceOpener.replayOnboarding() }
                Divider()
                Button("Subscription, Trial and Cancelling") { SurfaceOpener.openHelp("subscription-plans") }
                Button("Manage Subscription (Apple Account)…") { NSWorkspace.shared.open(PurchaseProducts.manageSubscriptionsURL) }
                Divider()
                Button("Support (Privacy-Safe Bug Reports)…") { NSWorkspace.shared.open(HelpLinks.support) }
                Button("Privacy Policy…") { NSWorkspace.shared.open(HelpLinks.privacy) }
            }
        }
    }

    #if !os(macOS)
    /// iOS — the Mac relaunches to enter or leave the sample archive; iOS cannot, so the current ledger is shut down, a
    /// fresh app state is made for the other library (the sample's folder store in memory only, as on the Mac) and the
    /// launch sequence runs again. The person's own archive is never mixed with the sample.
    @MainActor
    private func switchLibraryInPlace() async {
        await appState.shutdown()
        let fresh = Self.ephemeralFolderStoreRequested
            ? AppState(bookmarks: BookmarkStore(ephemeral: true))
            : AppState()
        appState = fresh
        await fresh.startOnce { await Self.launch(fresh) }
    }
    #endif

    /// The launch sequence: the DEBUG fixtures, or the first-run mode choice and the ledger boot. Called only through
    /// `AppState.startOnce`, so it runs once per process however many windows open (GUI walk D1).
    @MainActor
    private static func launch(_ appState: AppState) async {
        IntentBridge.appState = appState   // W1-6 — Shortcuts actions act on the live ledger
        CaptureServiceProvider.shared.install(appState: appState)   // W3-6 — Services menu
        #if DEBUG
        // PA-PROD B5 — DEBUG-only manual GUI checkpoint. When launched with
        // `--pa-prod-gui-smoke`, boot against a disposable database and seed the
        // VALID/BLOCKED workspaces instead of the normal path. Absent from release.
        if PAProdGUISmokeFixture.isRequested {
            await PAProdGUISmokeFixture.bootAndSeed(appState)
            return
        }
        // Investigator workflow review 2026-10-30 — DEBUG-only: `--acceptance-case` boots a
        // disposable ledger holding the supplier-payment acceptance case for a UI walk-through.
        if AcceptanceCaseGUIFixture.isRequested {
            await AcceptanceCaseGUIFixture.boot(appState)
            return
        }
        #endif
        // First run: wait for the user to pick a system mode so
        // the engine boots in the chosen mode. Returns at once on
        // later launches.
        await appState.awaitModeSelectionIfNeeded()
        if SampleArchiveMode.isActive, let sampleDB = SampleArchiveMode.databaseURL {
            // §1.1 — the sample ledger: its own database file, the
            // bundled fixtures as its only folder (the empty-root
            // auto-ingest picks them up on first entry).
            if let demo = DemoArchive.url() {
                try? appState.bookmarks.register(url: demo)
            }
            await appState.boot(databaseURL: sampleDB)
        } else {
            await appState.boot()
        }
    }

    private func postPaletteEntry(_ id: String) {
        NotificationCenter.default.post(name: .kalsmritikoshPaletteEntry, object: id)
    }
}

#if os(macOS)   // quitting is the Mac's; on iOS pending writes are flushed when the app goes to the background (P2)
/// K7 — pending studio saves are written before the app quits. Edits are saved as they happen, but a
/// write still in flight at Quit used to be abandoned; one that failed is now named, not lost silently.
final class AppTerminationGuard: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // The test host quits at the runner's request; it must never wait on a dialog.
        if TestHost.isActive { return .terminateNow }
        Task { @MainActor in
            let saved = await Self.flushWithin(seconds: 5)
            if saved {
                sender.reply(toApplicationShouldTerminate: true)
                return
            }
            let alert = NSAlert()
            alert.messageText = "A studio change has not been saved"
            alert.informativeText = "One or more studio changes could not be written to the ledger. If you quit now, they are lost. Cancel to go back and choose Retry."
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Quit Anyway")
            sender.reply(toApplicationShouldTerminate: alert.runModal() == .alertSecondButtonReturn)
        }
        return .terminateLater
    }

    /// True when every open studio's writes landed within the time allowed.
    @MainActor static func flushWithin(seconds: Double) async -> Bool {
        await withTaskGroup(of: Bool?.self) { group in
            group.addTask { @MainActor in await StudioStorage.flushAll() }
            group.addTask { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first ?? false
        }
    }
}
#endif

