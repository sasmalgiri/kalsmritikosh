//
//  ViewerShell.swift
//  KalsmritikoshViewer
//
//  iOS gap analysis 2026-12-13:
//    C04 the app is covered in the app switcher (a window above every sheet and preview), previews are closed and removed
//        when the app leaves the foreground, and the app re-locks (Face ID, Touch ID or the passcode) when it returns;
//    C10 a Start tab for a first-time user: a fictional sample to try, the setup checklist, what needs a Mac, and help for
//        a missing folder, no connection or a wrong passphrase;
//    C12 the privacy policy and support links in the app.
//

#if os(iOS) && !KALS_APP_TESTS   // the Viewer's screens; not built into the app's test bundle
import SwiftUI
import UIKit
import LocalAuthentication

/// C04 + P0-03 — privacy cover, lock and the "close previews" signal. The lock decision itself is `ViewerAccessGate`
/// (one decision for every screen); this adds the cover window over EVERY scene (iPad windows included) and the
/// lifecycle: inactive covers, background covers, locks, closes previews and invalidates any pending unlock answer.
@MainActor
@Observable
final class PrivacyGuard {
    /// Bumped whenever the app leaves the foreground: every open preview closes and its file is removed.
    private(set) var epoch = 0
    let gate: ViewerAccessGate
    /// A signed snapshot is open in the Snapshot tab (protected material even without a saved archive).
    var snapshotOpen = false
    /// Set by the root view: is an archive saved on this device?
    var hasSavedArchive: () -> Bool = { false }
    private var covers: [ObjectIdentifier: UIWindow] = [:]

    init(gate: ViewerAccessGate) { self.gate = gate }

    var locked: Bool { gate.locked }
    /// How many scenes are covered right now (tests check every window scene is).
    var coverCount: Int { covers.count }

    func phaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .inactive, .background:
            showCover()
            if phase == .background {
                epoch += 1
                CompanionPreviewStore.standard().removeAll()
                gate.lock(protectedNow: hasSavedArchive() || snapshotOpen)
            }
        case .active:
            // The protected tabs show the lock screen themselves while locked, so the cover can go; the authentication
            // sheet's own inactive/active cycle therefore never re-prompts.
            hideCover()
        @unknown default: break
        }
    }

    /// A window above everything (sheets and Quick Look included) in every connected scene, so no app-switcher
    /// snapshot shows content.
    private func showCover() {
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            let key = ObjectIdentifier(scene)
            guard covers[key] == nil else { continue }
            let w = UIWindow(windowScene: scene)
            w.windowLevel = .alert + 1
            w.rootViewController = UIHostingController(rootView: PrivacyCover())
            w.accessibilityViewIsModal = true
            w.isHidden = false
            covers[key] = w
        }
    }

    private func hideCover() {
        for w in covers.values { w.isHidden = true }
        covers = [:]
    }
}

struct PrivacyCover: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.shield").font(.system(size: 56)).foregroundStyle(.tint).accessibilityHidden(true)
            Text(ViewerText.text("app.name", "Investigations Made Easy")).font(.title2.bold())
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.background)   // app theme (owner 2026-12-20): the theme's cream
    }
}

/// P0-03 — shown instead of the archive or a snapshot while locked. Nothing protected is built behind it, so nothing
/// can be read visually or through accessibility. Every non-success outcome stays here, with what to do next.
struct LockedArchiveView: View {
    let guardian: PrivacyGuard
    let library: SyncLibrary
    @State private var passphrase = ""
    @State private var proofProblem: String?

    private var gate: ViewerAccessGate { guardian.gate }

    var body: some View {
        Form {
            Section {
                Label(ViewerText.text("lock.locked", "Your archive is locked."), systemImage: "lock.fill").font(.headline)
                Button(ViewerText.text("lock.unlock", "Unlock")) {
                    Task { await gate.unlock(reason: ViewerText.text("lock.reason", "Unlock your archive")) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(gate.unlocking)
                .accessibilityIdentifier("lock.unlock")
                if let o = gate.lastOutcome, o != .success {
                    Text(Self.words(o)).font(.callout).foregroundStyle(.secondary).accessibilityIdentifier("lock.outcome")
                }
            }
            if let o = gate.lastOutcome, o == .unavailable || o == .noPasscode || o == .lockout {
                if library.hasSavedArchive {
                    Section(ViewerText.text("lock.proof.header", "Unlock with your sync passphrase")) {
                        SecureField(ViewerText.text("archive.passphrase.field", "Sync passphrase"), text: $passphrase).textContentType(.password)
                        Button(ViewerText.text("lock.proof.button", "Check passphrase")) {
                            let p = passphrase; passphrase = ""
                            Task {
                                if await library.verifyOwner(passphrase: p) { gate.unlockWithOwnerProof(); proofProblem = nil }
                                else { proofProblem = ViewerText.text("lock.proof.wrong", "That passphrase does not open the archive saved on this device. Nothing was changed.") }
                            }
                        }
                        .disabled(passphrase.isEmpty)
                        if let proofProblem { Text(proofProblem).font(.caption).foregroundStyle(.orange) }
                    }
                } else if CaseWorkspace.hasSavedCases() {
                    // §7 — standalone cases on this device: only this device's own authentication opens them.
                    Section { Text(ViewerText.text("lock.cases", "Your cases stay locked until this device can confirm it is you. Set a device passcode in Settings, then unlock. Nothing is deleted.")).font(.callout) }
                } else {
                    Section {
                        Button(ViewerText.text("lock.closeSnapshot", "Close the snapshot and continue")) {
                            guardian.snapshotOpen = false
                            gate.releaseNothingProtected()
                        }
                    } footer: {
                        Text(ViewerText.text("lock.closeSnapshot.footer", "The snapshot is closed; open it again with its passphrase."))
                    }
                }
            }
            Section {
                Text(ViewerText.text("lock.public", "Start, help and the fictional sample stay available without unlocking.")).font(.caption)
            }
        }
    }

    static func words(_ o: ViewerAuthOutcome) -> String {
        switch o {
        case .success: return ""
        case .unavailable: return ViewerText.text("lock.unavailable", "Face ID, Touch ID and the passcode are not available on this device, so the archive stays locked. Set a device passcode in Settings, or unlock with your sync passphrase.")
        case .noPasscode: return ViewerText.text("lock.noPasscode", "This device has no passcode, so it cannot confirm it is you. Set a passcode in Settings ▸ Face ID & Passcode, or unlock with your sync passphrase. Nothing is deleted.")
        case .cancelled: return ViewerText.text("lock.cancelled", "Unlocking was cancelled. The archive stays locked.")
        case .lockout: return ViewerText.text("lock.lockout", "Face ID or Touch ID is locked after too many tries. Unlock the device with its passcode, then try again.")
        case .failed: return ViewerText.text("lock.failed", "It could not be confirmed that it is you. The archive stays locked; try again.")
        case .stale: return ViewerText.text("lock.stale", "The app was left while unlocking. Try again.")
        }
    }
}

struct RootView: View {
    @Environment(\.scenePhase) private var phase
    @State private var library: SyncLibrary
    @State private var guardian: PrivacyGuard
    /// §7 — the standalone cases (Cases, Capture, Review), apart from the companion's archive and snapshots.
    @State private var workspace = CaseWorkspace.standard()

    init() {
        let library = SyncLibrary()
        _library = State(initialValue: library)
        let protected = library.hasSavedArchive || CaseWorkspace.hasSavedCases()
        _guardian = State(initialValue: PrivacyGuard(gate: ViewerAccessGate(protectedAtStart: protected)))
    }

    /// The protected screens are built only while the gate allows; otherwise the lock screen stands in their place.
    @ViewBuilder private func guarded<V: View>(_ content: () -> V) -> some View {
        if guardian.gate.mayShowProtected { content() } else { LockedArchiveView(guardian: guardian, library: library) }
    }

    /// UI review 2026-12-18 I2: a bottom tab bar holds five tabs; with seven, the system's More list pushed Reports, Your
    /// archive and Snapshot inside its own navigation bar, under their own (an empty bar above the title). Where the
    /// bar is at the bottom (iPhone, or a narrow iPad window) the app's own More tab lists them in one navigation stack.
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var bottomTabBar: Bool { UIDevice.current.userInterfaceIdiom == .phone || sizeClass == .compact }

    var body: some View {
        TabView {
            Tab(ViewerText.text("tab.start", "Start"), systemImage: "house") { StartView() }
            Tab(ViewerText.text("tab.cases", "Cases"), systemImage: "folder") { guarded { CasesTab(workspace: workspace) } }
            Tab(ViewerText.text("tab.capture", "Capture"), systemImage: "camera.viewfinder") { guarded { CaptureTab(workspace: workspace) } }
            Tab(ViewerText.text("tab.review", "Review"), systemImage: "checkmark.seal") { guarded { ReviewTab(workspace: workspace) } }
            if bottomTabBar {
                Tab(ViewerText.text("tab.more", "More"), systemImage: "ellipsis") { guarded { MoreTab(workspace: workspace, library: library) } }
            } else {
                Tab(ViewerText.text("tab.reports", "Reports"), systemImage: "doc.richtext") { guarded { ReportsTab(workspace: workspace) } }
                TabSection(ViewerText.text("tab.companion", "With your Mac")) {
                    Tab(ViewerText.text("tab.archive", "Your archive"), systemImage: "arrow.triangle.2.circlepath") { guarded { SyncLibraryView(library: library) } }
                    Tab(ViewerText.text("tab.snapshot", "Snapshot"), systemImage: "archivebox") { guarded { ContentView() } }
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .environment(guardian)
        .onAppear { guardian.hasSavedArchive = { [library] in library.hasSavedArchive || CaseWorkspace.hasSavedCases() } }
        .onChange(of: phase) { _, p in
            guardian.phaseChanged(p)
            if p == .background { library.lockScreen(); workspace.lockScreen() }
        }
        .task { CompanionPreviewStore.standard().removeAll() }   // previews left by a previous run are removed at launch
    }
}

/// A tab's own navigation stack — left out when the screen is already pushed inside one (the More tab).
struct TabStack<Content: View>: View {
    let embedded: Bool
    @ViewBuilder var content: Content
    var body: some View {
        if embedded { content } else { NavigationStack { content } }
    }
}

/// UI review 2026-12-18 I2 — the More tab where the tab bar is at the bottom: Reports and the two Mac companions, pushed
/// in this one stack (no second navigation bar). The open snapshot is kept here, so going back to the list does not
/// close it; locking the app removes this whole tab, and the snapshot with it, as before.
struct MoreTab: View {
    let workspace: CaseWorkspace
    let library: SyncLibrary
    @State private var snapshot = ViewerModel()

    var body: some View {
        NavigationStack {
            List {
                NavigationLink { ReportsTab(workspace: workspace, embedded: true) } label: {
                    Label(ViewerText.text("tab.reports", "Reports"), systemImage: "doc.richtext")
                }
                Section(ViewerText.text("tab.companion", "With your Mac")) {
                    NavigationLink { SyncLibraryView(library: library, embedded: true) } label: {
                        Label(ViewerText.text("tab.archive", "Your archive"), systemImage: "arrow.triangle.2.circlepath")
                    }
                    NavigationLink { ContentView(embedded: true, model: snapshot) } label: {
                        Label(ViewerText.text("tab.snapshot", "Snapshot"), systemImage: "archivebox")
                    }
                }
            }
            .navigationTitle(ViewerText.text("tab.more", "More"))
        }
    }
}

// MARK: - C10 · Start

nonisolated enum ViewerLinks {
    static let privacy = URL(string: "https://sasmalgiri.github.io/kalsmritikosh/privacy.html")
    static let support = URL(string: "https://sasmalgiri.github.io/kalsmritikosh/support.html")
}

struct StartView: View {
    @Environment(PrivacyGuard.self) private var guardian
    @AppStorage(ViewerSample.removedKey) private var sampleRemoved = false
    /// 3D kit stage 7: the 3D map is on for the release; this person may turn it off on this device.
    @AppStorage(SpatialMapFeature.enabledKey) private var map3D = SpatialMapFeature.defaultEnabled
    @AppStorage(SpatialMapFeature.enhancedKey) private var map3DEnhanced = SpatialMapFeature.defaultEnhanced

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(ViewerText.text("start.intro", "This app is the companion to Investigations Made Easy on a Mac. It shows your archive, lets you scan, note, tag and quote, and opens signed snapshots — on this device, offline."))
                        .font(.callout)
                    Text(ViewerText.text("start.cases", "Without a Mac: start a case under Cases and add evidence under Capture. Your cases stay on this device, encrypted."))
                        .font(.callout)
                }
                Section(ViewerText.text("start.try", "Try it first")) {
                    if sampleRemoved {
                        Button(ViewerText.text("sample.restore", "Show the sample again")) { sampleRemoved = false }
                    } else {
                        NavigationLink {
                            SampleView()
                        } label: {
                            Label(ViewerText.text("sample.open", "Open the sample archive (fictional)"), systemImage: "testtube.2")
                        }
                    }
                }
                Section(ViewerText.text("start.setup", "Set up with your Mac")) {
                    ChecklistRow(n: 1, text: ViewerText.text("setup.1", "On your Mac: Settings ▸ Your data ▸ Sync through a folder (turn it on in Settings ▸ Modules if it is not shown) ▸ choose a folder in iCloud Drive or another Files location and set a sync passphrase."))
                    ChecklistRow(n: 2, text: ViewerText.text("setup.2", "Here: Your archive ▸ Choose sync folder… and pick the same folder in Files."))
                    ChecklistRow(n: 3, text: ViewerText.text("setup.3", "Enter the same sync passphrase. Your notes, tags and scans then travel through the folder."))
                    ChecklistRow(n: 4, text: ViewerText.text("setup.4", "To give someone one case: on the Mac, Settings ▸ Your data ▸ Export signed snapshot… ▸ One case. They open it under Snapshot and compare your key fingerprint."))
                }
                Section(ViewerText.text("start.needsMac", "What needs your Mac")) {
                    Text(ViewerText.text("needsMac.1", "Asking questions of your documents, case work, reports and reading new files all happen on the Mac. Originals that live on the Mac open there; this device shows their marks and tags."))
                        .font(.callout)
                }
                Section(ViewerText.text("start.help", "If something goes wrong")) {
                    HelpRow(title: ViewerText.text("help.folder.title", "The folder cannot be found"),
                            text: ViewerText.text("help.folder", "It may have been moved or renamed in Files. Choose it again under Your archive; nothing in it is lost."))
                    HelpRow(title: ViewerText.text("help.offline.title", "No connection"),
                            text: ViewerText.text("help.offline", "What is already on this device still opens. Files not yet downloaded say so; your changes are kept here until the folder can be reached."))
                    HelpRow(title: ViewerText.text("help.passphrase.title", "Wrong passphrase"),
                            text: ViewerText.text("help.passphrase", "Use the sync passphrase set on your Mac (or the snapshot passphrase given by the sender) — not this device's passcode. A forgotten passphrase cannot be recovered."))
                }
                Section(ViewerText.text("map3d.title", "3D map")) {
                    Toggle(ViewerText.text("map3d.setting.toggle", "3D map"), isOn: $map3D)
                    Text(ViewerText.text("map3d.setting.note.touch", "Shows “Open 3D map” under a case's map summary. Turn it off to remove the 3D map from this device; the summary and its list stay."))
                        .font(.caption).foregroundStyle(.secondary)
                    if map3D {
                        Toggle(ViewerText.text("map3d.setting.enhanced", "High-detail 3D models"), isOn: $map3DEnhanced)
                        Text(ViewerText.text("map3d.setting.enhanced.note", "Draws accounts, rupee debits, statement pages, references and supported reversals as detailed models, with a caution marker beside missing, held or disputed records. Off by default until it has been measured on every supported device."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section(ViewerText.text("start.privacy", "Privacy")) {
                    // P0-03 — locking cannot be turned off from a locked session.
                    Toggle(ViewerText.text("lock.toggle", "Lock when I leave the app"),
                           isOn: Binding(get: { guardian.gate.lockEnabled }, set: { _ = guardian.gate.setLockEnabled($0) }))
                        .disabled(guardian.gate.locked)
                    if let u = ViewerLinks.privacy { Link(ViewerText.text("link.privacy", "Privacy policy"), destination: u) }
                    if let u = ViewerLinks.support { Link(ViewerText.text("link.support", "Support"), destination: u) }
                    Text(ViewerText.text("privacy.note", "This app sends nothing over the network itself. The folder's own service (iCloud Drive, Dropbox…) moves the folder's encrypted files."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(ViewerText.text("tab.start", "Start"))
        }
    }
}

struct ChecklistRow: View {
    let n: Int
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: "\(n)").font(.headline).frame(minWidth: 20).accessibilityHidden(true)
            Text(text).font(.callout)
        }
        .accessibilityElement(children: .combine)
    }
}

struct HelpRow: View {
    let title: String
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(text).font(.callout).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// C10 — the fictional sample: search it, choose an occurrence to quote (the same rule as real documents), remove it.
struct SampleView: View {
    @AppStorage(ViewerSample.removedKey) private var sampleRemoved = false
    /// 3D kit stage 7: the 3D map is on for the release; this person may turn it off on this device.
    @AppStorage(SpatialMapFeature.enabledKey) private var map3D = SpatialMapFeature.defaultEnabled
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var hits: [ViewerSample.Hit] = []
    @State private var quoted: ViewerSample.Hit?
    @State private var confirmRemove = false
    private let sample = ViewerSample.bundled()

    var body: some View {
        List {
            if let sample {
                Section { Label(sample.notice, systemImage: "info.circle").font(.callout) }
                if query.isEmpty {
                    Section(ViewerText.text("sample.documents", "Documents")) {
                        ForEach(sample.documents) { d in
                            NavigationLink(d.title) {
                                ScrollView { Text(d.pages.joined(separator: "\n\n— — —\n\n")).padding().textSelection(.enabled) }
                                    .navigationTitle(d.title)
                            }
                        }
                    }
                    Section { Text(ViewerText.text("sample.tryThis", "Try searching for HLS-2041 or 4,860.00, then choose which occurrence to quote.")).font(.caption) }
                } else {
                    Section(ViewerText.format("sample.found", "%1$@ occurrence(s) in %2$@ documents searched", String(hits.count), String(sample.documents.count))) {
                        ForEach(hits) { h in
                            Button { quoted = h } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(h.document.title).font(.caption.bold())
                                    if let p = h.occurrence.page { Text(ViewerText.format("quote.page", "Page %1$@", String(p))).font(.caption2) }
                                    (Text(verbatim: "…" + h.occurrence.before) + Text(h.occurrence.match).bold() + Text(h.occurrence.after + "…")).font(.callout)
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }
                if let q = quoted {
                    Section(ViewerText.text("sample.quoted", "Your quote")) {
                        Text(verbatim: "\u{201C}\(q.occurrence.match)\u{201D}")
                        Text(ViewerText.format("sample.quoted.where", "From “%1$@”, occurrence %2$@ — selected in the document, so it is a quote, not a note.", q.document.title, String(q.occurrence.index + 1)))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section {
                    Button(ViewerText.text("sample.remove", "Remove the sample"), role: .destructive) { confirmRemove = true }
                }
            } else {
                Text(ViewerText.text("sample.missing", "The sample could not be read from the app.")).foregroundStyle(.red)
            }
        }
        .navigationTitle(ViewerText.text("sample.title", "Sample archive"))
        .searchable(text: $query, prompt: ViewerText.text("sample.search", "Search the sample"))
        .onChange(of: query) { _, q in hits = sample?.search(q) ?? []; quoted = nil }
        .confirmationDialog(ViewerText.text("sample.remove.title", "Remove the sample?"), isPresented: $confirmRemove, titleVisibility: .visible) {
            Button(ViewerText.text("sample.remove", "Remove the sample"), role: .destructive) { sampleRemoved = true; dismiss() }
        } message: {
            Text(ViewerText.text("sample.remove.message", "It is hidden and nothing about it is kept. Your own archive is not affected."))
        }
    }
}
#endif
