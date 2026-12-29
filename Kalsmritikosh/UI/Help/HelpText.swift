//
//  HelpText.swift
//  Kalsmritikosh
//
//  CS3c (owner instructions 2026-12-10, Language and Country §1): the in-app Help in the person's interface language.
//
//  The registry (`HelpRegistry`, `HelpTutorial`, `CaseMapControlHelp`) keeps its English: it is the source of the
//  generated manual (docs/USER_MANUAL.md and the others stay English) and of the "Help" string table. Every field shown on
//  screen is looked up in that table by a stable key made of the topic id and the field —
//      help.<topic id>.title / .summary / .step.<n> / .note.<n>
//      help.kind.<kind>                      the Guide's section titles
//      help.tutorial.<step id>.title / .instruction / .expect, help.tutorialPath.<path>
//      help.control.<control name>           a control's tooltip and VoiceOver hint
//      help.caseMap.link|state|review.<raw>  the case map's explanations of a line, a state and a review state
//  — with the English as the default, so a key without a translation shows the current English.
//
//  The table's English is generated: `HelpRegistryTests.helpSourceMatches` renders `sourceEntries()` as
//  l10n/help-source.json (drift-checked like the manual) and `scripts/l10n/l10n.py sources` writes it into
//  Kalsmritikosh/Localization/Help.xcstrings. A translation whose English changed since it was translated is not merged
//  (l10n/translations/Help/_english.json records the English each translation was made from), so the Guide never shows
//  an out-of-date translation: it shows the new English until the translation is redone.
//

import Foundation

public nonisolated enum HelpText {
    public static let table = "Help"

    /// True when the words on screen are English: the registry's own text is then shown as it is (never a catalogue copy
    /// that could be older than the registry).
    static var speaksEnglish: Bool {
        if let o = L10n.overrideLanguage { return o == .en }
        return (Bundle.main.preferredLocalizations.first ?? "en").hasPrefix("en")
    }

    /// One Help string by key, with its English default.
    public static func text(_ key: String, _ english: String) -> String {
        // iPhone and iPad: the registry's Mac words in their device form (the catalogue's own variations are skipped here).
        if speaksEnglish { return PlatformWording.device(english) }
        return L10n.table(table, key, english)
    }

    // MARK: Keys

    public static func titleKey(_ id: String) -> String { "help.\(id).title" }
    public static func summaryKey(_ id: String) -> String { "help.\(id).summary" }
    public static func stepKey(_ id: String, _ index: Int) -> String { "help.\(id).step.\(index + 1)" }
    public static func noteKey(_ id: String, _ index: Int) -> String { "help.\(id).note.\(index + 1)" }
    static func kindKey(_ k: HelpKind) -> String { "help.kind.\(k.rawValue)" }
    static func tutorialKey(_ stepID: String, _ field: String) -> String { "help.tutorial.\(stepID).\(field)" }
    static func pathKey(_ p: TutorialPath) -> String { "help.tutorialPath.\(p.rawValue)" }
    static func controlKey(_ control: String) -> String { "help.control.\(control)" }
    static func linkKey(_ t: CaseMapLinkType) -> String { "help.caseMap.link.\(t.rawValue)" }
    static func stateKey(_ k: CaseMapStatus.Kind) -> String { "help.caseMap.state.\(k.rawValue)" }
    static func reviewKey(_ r: CaseMapReviewState) -> String { "help.caseMap.review.\(r.rawValue)" }

    // MARK: Lookups

    public static func kindTitle(_ k: HelpKind) -> String { text(kindKey(k), k.title) }
    public static func pathTitle(_ p: TutorialPath) -> String { text(pathKey(p), p.title) }
    public static func caseMapLink(_ t: CaseMapLinkType) -> String { text(linkKey(t), HelpRegistry.caseMapLinkHelp(t)) }
    public static func caseMapStatus(_ k: CaseMapStatus.Kind) -> String { text(stateKey(k), HelpRegistry.caseMapStatusHelp(k)) }
    public static func caseMapReview(_ r: CaseMapReviewState) -> String { text(reviewKey(r), HelpRegistry.caseMapReviewHelp(r)) }

    /// The case map's keyboard lines in the interface language: they are the keyboard topic's steps, so the legend and the
    /// Guide read the same translated text.
    public static func caseMapKeyboard(_ lines: [String]) -> [String] {
        var out: [String] = []
        for (i, line) in lines.enumerated() { out.append(text(stepKey("task-case-map-keyboard", i), line)) }
        return out
    }

    /// A control's tooltip and VoiceOver hint in the interface language (empty when it has none).
    static func control(_ control: String) -> String {
        guard let e = CaseMapControlHelp.entry(control) else { return "" }
        return text(controlKey(control), e.text)
    }

    /// A tutorial step in the interface language (its id, destination and controls unchanged).
    public static func localized(_ s: TutorialStep) -> TutorialStep {
        TutorialStep(id: s.id, title: text(tutorialKey(s.id, "title"), s.title),
                     instruction: text(tutorialKey(s.id, "instruction"), s.instruction),
                     expect: text(tutorialKey(s.id, "expect"), s.expect),
                     destination: s.destination, controls: s.controls)
    }

    /// Search in the interface language: a word matches the topic's shown text or its English (so "export" still finds
    /// the export topic in German). The topics come back in the interface language.
    public static func search(_ query: String) -> [HelpTopic] {
        let words = query.lowercased().split(whereSeparator: { $0.isWhitespace || $0 == "," }).map(String.init)
        let shown = HelpRegistry.all.map(\.localized)
        guard !words.isEmpty else { return shown }
        var out: [(topic: HelpTopic, inTitle: Bool)] = []
        for (english, mine) in zip(HelpRegistry.all, shown) {
            let text = mine.searchText + " " + english.searchText
            guard words.allSatisfy({ text.contains($0) }) else { continue }
            let title = (mine.title + " " + english.title).lowercased()
            out.append((mine, words.allSatisfy { title.contains($0) }))
        }
        return out.sorted { a, b in
            if a.inTitle != b.inTitle { return a.inTitle }
            return a.topic.kind.rawValue < b.topic.kind.rawValue
        }.map(\.topic)
    }

    // MARK: The table's English (generated into l10n/help-source.json)

    /// Every key of the Help table with its English, in a stable order (the registry's own).
    public static func sourceEntries() -> [(key: String, english: String)] {
        var out: [(String, String)] = []
        var seen = Set<String>()
        func add(_ key: String, _ english: String) {
            guard !english.isEmpty, seen.insert(key).inserted else { return }
            out.append((key, english))
        }
        for k in HelpKind.allCases { add(kindKey(k), k.title) }
        for t in HelpRegistry.all {
            add(titleKey(t.id), t.title)
            add(summaryKey(t.id), t.summary)
            for (i, s) in t.steps.enumerated() { add(stepKey(t.id, i), s) }
            for (i, n) in t.notes.enumerated() { add(noteKey(t.id, i), n) }
        }
        for p in TutorialPath.allCases {
            add(pathKey(p), p.title)
            for s in HelpTutorial.steps(for: p) {
                add(tutorialKey(s.id, "title"), s.title)
                add(tutorialKey(s.id, "instruction"), s.instruction)
                add(tutorialKey(s.id, "expect"), s.expect)
            }
        }
        for e in CaseMapControlHelp.entries { add(controlKey(e.control), e.text) }
        for t in CaseMapLinkType.allCases { add(linkKey(t), HelpRegistry.caseMapLinkHelp(t)) }
        for k in CaseMapStatus.Kind.allCases { add(stateKey(k), HelpRegistry.caseMapStatusHelp(k)) }
        for r in CaseMapReviewState.allCases { add(reviewKey(r), HelpRegistry.caseMapReviewHelp(r)) }
        return out
    }

    /// `sourceEntries()` as the JSON file l10n/help-source.json (sorted keys, so the file is stable).
    public static func sourceJSON() -> String {
        var dict: [String: String] = [:]
        for (k, v) in sourceEntries() { dict[k] = v }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? enc.encode(dict), let s = String(data: data, encoding: .utf8) else { return "{}\n" }
        return s + "\n"
    }
}

extension HelpTopic {
    /// The topic in the interface language: title, summary, steps and notes from the Help table (id, kind, controls,
    /// destination, keywords and profession unchanged).
    public var localized: HelpTopic {
        let id = self.id
        var steps: [String] = []
        for (i, s) in self.steps.enumerated() { steps.append(HelpText.text(HelpText.stepKey(id, i), s)) }
        var notes: [String] = []
        for (i, n) in self.notes.enumerated() { notes.append(HelpText.text(HelpText.noteKey(id, i), n)) }
        return HelpTopic(id: id, kind: kind, title: HelpText.text(HelpText.titleKey(id), title),
                         summary: HelpText.text(HelpText.summaryKey(id), summary), steps: steps, notes: notes,
                         controls: controls, destination: destination, keywords: keywords, persona: persona)
    }
}
