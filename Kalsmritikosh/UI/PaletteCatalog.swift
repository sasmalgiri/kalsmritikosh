//
//  PaletteCatalog.swift
//  Kalsmritikosh
//
//  D-10 (completion instructions §1.8b) — the ⌘K palette's ONE catalog:
//  every screen, every Settings group, and a registry of app actions, each
//  findable by real-life words ("delete", "sop", "subtitles"). Coverage is
//  enforced by ci/guards/palette-coverage.sh (a settingsGroup without an
//  anchor entry fails CI), and the safety rule is test-enforced: a
//  DESTRUCTIVE entry may only NAVIGATE and anchor — the type-to-confirm
//  sheet in Settings remains the sole trigger for the erase. There is no
//  code path from palette Enter to AppState's erase.
//

import Foundation

/// Registry of app actions reachable from the palette / menu bar.
/// One case per line — palette-coverage.sh extracts them by grep.
public enum PaletteActionID: String, CaseIterable, Sendable {
    case addFolder
    case ingestAll
    case deleteAllData
    case exportHandoff
    case copySignerFingerprint
    case newWorkspace
    case transcribeFile
    case openGuide
    case openSOPRegister
    case openWorkflowTemplates
}

/// Navigable Settings groups — one case per `settingsGroup` in SettingsView
/// (palette-coverage.sh fails CI when they drift apart).
public enum SettingsAnchor: String, CaseIterable, Sendable {
    case localModelSetup
    case answeringModes
    /// Love programme L1 — Private / Online, the AI plan or own key, usage.
    case online
    case modules
    case privacy
    case backgroundMaintenance
    case ingestOptions
    case yourData
    case helpFeedback
    case legalPrivacy
    /// §11 — subscription status, Manage subscription, Restore purchases.
    case subscription
    /// ALCOA ALC-20 — the retention register (per class of record; legal hold overrides).
    case retention
    /// Owner 2026-12-06 — the persona and subject (WorkProfile).
    case yourWork
}

public extension Notification.Name {
    /// Menu-bar → palette channel: object is a PaletteEntry id string
    /// (e.g. "act.addFolder"); RootView resolves it against the catalog,
    /// so menu items and palette rows can never diverge in behavior.
    static let kalsmritikoshPaletteEntry = Notification.Name("kalsmritikosh.paletteEntry")
}

/// What selecting a palette entry does. Destructive actions map to
/// `.settingsAnchor` — navigation only, never execution.
public enum PaletteTarget: Sendable, Equatable {
    case screen(Destination)
    case settingsAnchor(SettingsAnchor)
    case action(PaletteActionID)
}

public struct PaletteEntry: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let icon: String
    public let keywords: [String]
    public let target: PaletteTarget
}

public enum PaletteCatalog {

    /// Entries that erase or destroy: they may only navigate + anchor.
    public static let destructive: Set<PaletteActionID> = [.deleteAllData]

    /// Synonyms for screens whose names aren't daily words.
    static let screenKeywords: [Destination: [String]] = [
        .sutra:        ["workflow rules", "sop", "constitution"],
        .findings:     ["facts", "conclusions"],
        .dossier:      ["report", "profile"],
        .dataLab:      ["tables", "spreadsheet"],
        .handoff:      ["approve", "certificate", "deliverable"],
        .registers:    ["registers"],
        .transcripts:  ["subtitles", "speech to text"],
        .convert:      ["export format"],
        .redaction:    ["black out", "remove text"],
        .authenticity: ["tamper", "forged"],
        .assertions:   ["claims"],
        .freshness:    ["stale", "re-check"],
    ]

    /// A screen's search words. Persona walk follow-up 2026-12-08: the everyday names Everything else shows are found too.
    static func keywords(for dest: Destination) -> [String] {
        var out: [String] = screenKeywords[dest] ?? []
        let plainNames = Destination.plainNames
        if let plain = plainNames[dest] { out.append(plain.lowercased()) }
        if dest == .work { out.append("guided steps") }
        // CS3 (owner 2026-12-10 §1): translated names AND the English ones are found — a person who learnt the app in
        // English, or who types an English professional acronym, still finds the screen in another interface language.
        let english = dest.title(L10n.englishBundle)
        if english != dest.title { out.append(english.lowercased()) }
        if let plainEN = Destination.plainNames(L10n.englishBundle)[dest], plainEN != plainNames[dest] { out.append(plainEN.lowercased()) }
        if dest == .cases {
            let words = ShellWords.current()
            out.append(words.casesTitle.lowercased())
            out += words.commandAliases.map { $0.lowercased() }
        }
        if dest == .work { out.append(ShellWords.current().jobsTitle.lowercased()) }
        // Track B (2026-12-09): a screen merged into another is found by the merged screen's name too.
        if let m = MergedScreen.of(dest) { out.append(m.title.lowercased()) }
        return out
    }

    /// The complete catalog: screens + Settings anchors + actions.
    public static func entries() -> [PaletteEntry] {
        var out: [PaletteEntry] = Destination.allCases.map { dest in
            PaletteEntry(id: "go.\(dest.rawValue)", title: dest.title,
                         subtitle: dest.blurb, icon: dest.icon,
                         keywords: keywords(for: dest),
                         target: .screen(dest))
        }
        // Settings anchors (yourData is the deleteAllData action below —
        // titled by what the user wants, not by where it lives).
        out += [
            PaletteEntry(id: "set.localModelSetup", title: String(localized: "palette.set.localModelSetup.title", defaultValue: "Local model setup", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.set.localModelSetup.subtitle", defaultValue: "Settings — dev-build model install guidance", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "cpu",
                         keywords: ["model", "ollama"], target: .settingsAnchor(.localModelSetup)),
            PaletteEntry(id: "set.answeringModes", title: String(localized: "palette.set.answeringModes.title", defaultValue: "Answering & modes", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.set.answeringModes.subtitle", defaultValue: "Settings — answer depth, Fast vs Full Evidence", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "slider.horizontal.3",
                         keywords: ["depth", "fast", "full evidence", "modes"], target: .settingsAnchor(.answeringModes)),
            PaletteEntry(id: "set.modules", title: String(localized: "palette.set.modules.title", defaultValue: "Modules", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.set.modules.subtitle", defaultValue: "Settings — turn optional capabilities on and off", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "square.grid.2x2",
                         keywords: ["module", "modules", "feature", "features", "capability",
                                    "enable", "disable", "toggle", "turn on", "turn off"],
                         target: .settingsAnchor(.modules)),
            PaletteEntry(id: "set.privacy", title: String(localized: "palette.set.privacy.title", defaultValue: "Privacy settings", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.set.privacy.subtitle", defaultValue: "Settings — on-device guarantees and options", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "hand.raised",
                         keywords: ["private", "cloud", "threads", "t3"], target: .settingsAnchor(.privacy)),
            PaletteEntry(id: "set.backgroundMaintenance", title: String(localized: "palette.set.backgroundMaintenance.title", defaultValue: "Background maintenance", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.set.backgroundMaintenance.subtitle", defaultValue: "Settings — idle tidying, memory distillation", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "moon.zzz",
                         keywords: ["idle", "maintenance", "distill"], target: .settingsAnchor(.backgroundMaintenance)),
            PaletteEntry(id: "set.ingestOptions", title: String(localized: "palette.set.ingestOptions.title", defaultValue: "Document reading", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.set.ingestOptions.subtitle", defaultValue: "Settings — optional readers and how documents are read", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "tray.and.arrow.down",
                         keywords: ["import", "loaders", "imessage", "browser"], target: .settingsAnchor(.ingestOptions)),
            PaletteEntry(id: "set.retention", title: String(localized: "palette.set.retention.title", defaultValue: "Retention register", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.set.retention.subtitle", defaultValue: "Settings — how long each kind of record is kept; a legal hold overrides; nothing is deleted on its own", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "archivebox",
                         keywords: ["retention", "keep", "how long", "records", "legal hold", "logs"], target: .settingsAnchor(.retention)),
            PaletteEntry(id: "set.helpFeedback", title: String(localized: "palette.set.helpFeedback.title", defaultValue: "Help & feedback", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.set.helpFeedback.subtitle", defaultValue: "Settings — report a problem, send an idea", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "envelope",
                         keywords: ["support", "contact", "bug", "problem"], target: .settingsAnchor(.helpFeedback)),
            PaletteEntry(id: "set.yourWork", title: String(localized: "palette.set.yourWork.title", defaultValue: "Your work — profession and subject", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.set.yourWork.subtitle", defaultValue: "Settings — your profession and what your cases are usually about: tools first, your words, how a new case starts", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "person.crop.rectangle",
                         keywords: ["persona", "profession", "role", "subject", "lawyer", "journalist", "investigator", "researcher", "focus", "my work"], target: .settingsAnchor(.yourWork)),
            PaletteEntry(id: "set.online", title: String(localized: "palette.set.online.title", defaultValue: "Online — AI plan or own key, Private or Online", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.set.online.subtitle", defaultValue: "Settings — turn Online on, choose an AI plan or save your Anthropic key, see what was sent", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "network",
                         keywords: ["online", "ai", "key", "anthropic", "claude", "private", "connection", "credits"], target: .settingsAnchor(.online)),
            PaletteEntry(id: "set.subscription", title: String(localized: "palette.set.subscription.title", defaultValue: "Subscription — plan, trial, restore, manage", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.set.subscription.subtitle", defaultValue: "Settings — the verified plan and dates; Restore purchases; manage or cancel through your Apple Account", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "creditcard",
                         keywords: ["subscription", "subscribe", "trial", "price", "billing", "cancel", "restore", "purchase", "renew"], target: .settingsAnchor(.subscription)),
            PaletteEntry(id: "set.legalPrivacy", title: String(localized: "palette.set.legalPrivacy.title", defaultValue: "Legal & privacy notices", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.set.legalPrivacy.subtitle", defaultValue: "Settings — terms, disclaimers, acknowledgments", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "checkmark.shield",
                         keywords: ["terms", "license", "disclaimer", "eula"], target: .settingsAnchor(.legalPrivacy)),
        ]
        // Actions. deleteAllData NAVIGATES to the Your-data group only —
        // the type-to-confirm sheet there is the single erase trigger.
        out += [
            PaletteEntry(id: "act.addFolder", title: String(localized: "palette.act.addFolder.title", defaultValue: "Add Folder…", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.act.addFolder.subtitle", defaultValue: "Watch a new folder", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "folder.badge.plus",
                         keywords: ["import", "watch", "open"], target: .action(.addFolder)),
            PaletteEntry(id: "act.ingestAll", title: String(localized: "palette.act.ingestAll.title", defaultValue: "Read all folders", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.act.ingestAll.subtitle", defaultValue: "Re-scan every watched folder now", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "arrow.triangle.2.circlepath",
                         keywords: ["rescan", "reindex", "refresh", "ingest"], target: .action(.ingestAll)),
            PaletteEntry(id: "act.deleteAllData", title: String(localized: "palette.act.deleteAllData.title", defaultValue: "Delete all my data", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.act.deleteAllData.subtitle", defaultValue: "Erase the entire library — your original files are never touched", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "trash",
                         keywords: ["delete", "erase", "wipe", "clear", "remove", "reset", "privacy"],
                         target: .settingsAnchor(.yourData)),
            PaletteEntry(id: "act.exportHandoff", title: String(localized: "palette.act.exportHandoff.title", defaultValue: "Export a work product", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.act.exportHandoff.subtitle", defaultValue: "Handoff & Review — build, approve, export", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "square.and.arrow.up",
                         keywords: ["export", "pdf", "docx", "deliverable"], target: .screen(.handoff)),
            PaletteEntry(id: "act.copySignerFingerprint", title: String(localized: "palette.act.copySignerFingerprint.title", defaultValue: "Copy my signer fingerprint", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.act.copySignerFingerprint.subtitle", defaultValue: "Compliance Board — bundle identity", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "key",
                         keywords: ["fingerprint", "signature", "verify", "key"], target: .screen(.sopBoard)),
            PaletteEntry(id: "act.newWorkspace", title: String(localized: "palette.act.newWorkspace.title", defaultValue: "New workspace", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.act.newWorkspace.subtitle", defaultValue: "Create a workspace for a matter", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "plus.rectangle.on.folder",
                         keywords: ["matter", "case", "project"], target: .screen(.workspaces)),
            PaletteEntry(id: "act.transcribeFile", title: String(localized: "palette.act.transcribeFile.title", defaultValue: "Transcribe an audio file", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.act.transcribeFile.subtitle", defaultValue: "Transcripts — on-demand, on-device", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "waveform",
                         keywords: ["speech", "audio", "subtitles", "dictation"], target: .screen(.transcripts)),
            PaletteEntry(id: "act.openGuide", title: String(localized: "palette.act.openGuide.title", defaultValue: "Open the guide", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.act.openGuide.subtitle", defaultValue: "How Investigations Made Easy works, term by term", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "book",
                         keywords: ["manual", "docs", "glossary"], target: .screen(.guide)),
            PaletteEntry(id: "act.openSOPRegister", title: String(localized: "palette.act.openSOPRegister.title", defaultValue: "Open the SOP register", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.act.openSOPRegister.subtitle", defaultValue: "Sūtra — every standing procedure the app binds itself to", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "list.bullet.rectangle",
                         keywords: ["sop", "standards", "rules", "register"], target: .screen(.sutra)),
            // Case workflow (owner 2026-12-10).
            PaletteEntry(id: "act.openWorkflowTemplates", title: String(localized: "palette.act.openWorkflowTemplates.title", defaultValue: "Manage templates", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry."),
                         subtitle: String(localized: "palette.act.openWorkflowTemplates.subtitle", defaultValue: "Your ways of working: versions, edit, copy, withdraw, compare, export and import", table: "Shell", bundle: L10n.bundle, comment: "Command palette (⌘K) entry: the line under its title."), icon: "list.bullet.rectangle",
                         keywords: ["template", "templates", "workflow", "way of working", "playbook", "checklist", "steps", "save as template"],
                         target: .action(.openWorkflowTemplates)),
        ]
        return out
    }

    /// What the palette LISTS: the complete catalog minus retired surfaces whose module is off (scope
    /// decision 2026-11-06), so the beginner path never meets them. `entries()` stays complete, so a menu
    /// item or saved route to a retired screen still resolves and lands on that screen, never a blank one.
    public static func visibleEntries() -> [PaletteEntry] {
        entries().filter { entry in
            if case .screen(.ccStudio) = entry.target { return ProductModuleFlags.isEnabled(.contentCreatorPersona) }
            return true
        }
    }

    // MARK: - Matching & ranking

    /// Fuzzy subsequence primitive (the palette's original matcher).
    public static func fuzzySubsequence(_ needle: String, _ haystack: String) -> Bool {
        let n = Array(needle.lowercased()), h = Array(haystack.lowercased())
        guard !n.isEmpty else { return true }
        var i = 0
        for c in h where c == n[i] {
            i += 1
            if i == n.count { return true }
        }
        return false
    }

    /// Score: 4 = title prefix, 3 = word-boundary match in title OR an exact
    /// keyword word ("erase" must surface Delete-all-my-data above an entry
    /// whose TITLE merely contains e-r-a-s-e as a subsequence), 2 = subsequence
    /// in title, 1 = subsequence in keywords + subtitle, 0 = miss.
    public static func score(query: String, entry: PaletteEntry) -> Int {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return 0 }
        let title = entry.title.lowercased()
        if title.hasPrefix(q) { return 4 }
        if title.split(separator: " ").contains(where: { $0.hasPrefix(q) }) { return 3 }
        if entry.keywords.contains(where: { kw in
            kw.lowercased().split(separator: " ").contains(where: { $0.hasPrefix(q) })
        }) { return 3 }
        if fuzzySubsequence(q, title) { return 2 }
        let rest = entry.keywords.joined(separator: " ") + " " + entry.subtitle
        if rest.lowercased().contains(q) || fuzzySubsequence(q, rest) { return 1 }
        return 0
    }

    /// Ranked matches: score descending, then title, so results are stable.
    public static func matches(query: String, in entries: [PaletteEntry]? = nil) -> [PaletteEntry] {
        let all = entries ?? Self.entries()
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return all }
        var scored: [(entry: PaletteEntry, score: Int)] = []
        for entry in all {
            let s = score(query: q, entry: entry)
            if s > 0 { scored.append((entry, s)) }
        }
        scored.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            return a.entry.title < b.entry.title
        }
        return scored.map(\.entry)
    }
}
