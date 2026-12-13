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

#if os(iOS)
import SwiftUI
import UIKit
import LocalAuthentication

/// C04 — privacy cover, re-lock and the "close previews" signal.
@MainActor
@Observable
final class PrivacyGuard {
    /// Bumped whenever the app leaves the foreground: every open preview closes and its file is removed.
    private(set) var epoch = 0
    private(set) var locked = false
    var lockEnabled: Bool = UserDefaults.standard.object(forKey: PrivacyGuard.lockKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(lockEnabled, forKey: Self.lockKey) }
    }
    var unlockProblem: String?
    private var cover: UIWindow?

    static let lockKey = "kalsmritikosh.viewer.lockOnLeave"

    func phaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .inactive, .background:
            showCover()
            if phase == .background {
                epoch += 1
                CompanionPreviewStore.standard().removeAll()
                if lockEnabled { locked = true }
            }
        case .active:
            if !locked { hideCover() }
        @unknown default: break
        }
    }

    func unlock() async {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No passcode on this device: nothing to check against; the cover is lifted.
            locked = false; hideCover(); return
        }
        do {
            if try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: ViewerText.text("lock.reason", "Unlock your archive")) {
                locked = false; unlockProblem = nil; hideCover()
            }
        } catch {
            unlockProblem = error.localizedDescription
        }
    }

    /// A window above everything (sheets and Quick Look included), so the app switcher's snapshot shows no content.
    private func showCover() {
        guard cover == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = UIWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        w.rootViewController = UIHostingController(rootView: PrivacyCover(guardian: self))
        w.makeKeyAndVisible()
        cover = w
    }

    private func hideCover() {
        cover?.isHidden = true
        cover = nil
    }
}

struct PrivacyCover: View {
    let guardian: PrivacyGuard
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.shield").font(.system(size: 56)).foregroundStyle(.tint).accessibilityHidden(true)
            Text(ViewerText.text("app.name", "Investigations Made Easy")).font(.title2.bold())
            if guardian.locked {
                Button(ViewerText.text("lock.unlock", "Unlock")) { Task { await guardian.unlock() } }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                if let p = guardian.unlockProblem { Text(p).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center) }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
    }
}

struct RootView: View {
    @Environment(\.scenePhase) private var phase
    @State private var guardian = PrivacyGuard()

    var body: some View {
        TabView {
            StartView()
                .tabItem { Label(ViewerText.text("tab.start", "Start"), systemImage: "house") }
            SyncLibraryView()
                .tabItem { Label(ViewerText.text("tab.archive", "Your archive"), systemImage: "arrow.triangle.2.circlepath") }
            ContentView()
                .tabItem { Label(ViewerText.text("tab.snapshot", "Snapshot"), systemImage: "archivebox") }
        }
        .environment(guardian)
        .onChange(of: phase) { _, p in guardian.phaseChanged(p) }
        .task { CompanionPreviewStore.standard().removeAll() }   // previews left by a previous run are removed at launch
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

    var body: some View {
        @Bindable var guardian = guardian
        NavigationStack {
            List {
                Section {
                    Text(ViewerText.text("start.intro", "This app is the companion to Investigations Made Easy on a Mac. It shows your archive, lets you scan, note, tag and quote, and opens signed snapshots — on this device, offline."))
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
                Section(ViewerText.text("start.privacy", "Privacy")) {
                    Toggle(ViewerText.text("lock.toggle", "Lock when I leave the app"), isOn: $guardian.lockEnabled)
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
