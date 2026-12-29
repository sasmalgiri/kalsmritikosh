//
//  HelpRegistryTests.swift
//  KalsmritikoshTests
//
//  App Store completion instructions §6: the one help registry is complete, current and honest.
//  - every topic id is unique and stable in form;
//  - every sidebar destination has a screen topic; the nine professions each have a derived recipe;
//  - every control name a topic or tutorial step quotes exists as a literal in the UI sources, so
//    help never names a button that is not there;
//  - no help, guide, onboarding or home text makes an absolute claim the mandate forbids;
//  - the tutorial has the mandated path and runs only in the sample case;
//  - search finds tasks by plain words;
//  - the generated manual and coverage matrix match the registry (drift tests; regenerate with
//    HELP_DOCS_WRITE=1).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite struct HelpRegistryTests {
    static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    /// Every Swift source under Kalsmritikosh/UI and Kalsmritikosh/App, concatenated once.
    static let uiSources: String = {
        let fm = FileManager.default
        var out = ""
        for dir in ["Kalsmritikosh/UI", "Kalsmritikosh/App"] {
            let root = repoRoot.appendingPathComponent(dir)
            guard let e = fm.enumerator(at: root, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in e where url.pathExtension == "swift" {
                if let s = try? String(contentsOf: url, encoding: .utf8) { out += s; out += "\n" }
            }
        }
        return out
    }()

    @Test("Topic ids are unique, lowercase-kebab, and every topic has a title and summary")
    func idsAndShape() {
        let ids = HelpRegistry.all.map(\.id)
        #expect(Set(ids).count == ids.count, "duplicate ids: \(Dictionary(grouping: ids, by: { $0 }).filter { $0.value.count > 1 }.keys.sorted())")
        for t in HelpRegistry.all {
            #expect(t.id.range(of: "^[a-z0-9]+(-[a-z0-9]+)*$", options: .regularExpression) != nil, "id \(t.id)")
            #expect(!t.title.isEmpty && !t.summary.isEmpty, "\(t.id)")
        }
        #expect(HelpRegistry.all.count >= 60)
    }

    @Test("Every sidebar destination has a screen topic")
    func screensCoverEveryDestination() {
        for group in Destination.Group.allCases {
            for dest in group.items {
                #expect(HelpRegistry.screenTopic(for: dest) != nil, "no screen topic for \(dest.rawValue)")
            }
        }
        // Navigation merge: every destination, not only the listed ones — a screen whose optional pack is off
        // is not listed, and explains itself when its route is followed.
        for dest in Destination.allCases {
            if let pack = dest.requiredPack, !ProductModuleFlags.isEnabled(pack) {
                #expect(PackNotice.text(for: dest)?.contains(PackNotice.remedy) == true, "\(dest.rawValue)")
            } else {
                #expect(HelpRegistry.screenTopic(for: dest) != nil, "no screen topic for \(dest.rawValue)")
            }
        }
        for dest in Destination.primaries + [.moreTools] {
            #expect(HelpRegistry.screenTopic(for: dest)?.title.hasPrefix(dest.title) == true, "\(dest.rawValue) has only a generated topic")
        }
        #expect(HelpRegistry.topic("task-find-your-way") != nil)
    }

    @Test("Nine persona recipes, derived from the real jobs, in the mandate's order")
    func nineRecipes() {
        let recipes = HelpRegistry.topics(of: .persona)
        #expect(recipes.count == 9)
        #expect(recipes.map(\.persona) == ["Investigator", "Lawyer / Professional Reviewer", "Compliance / HR Investigator", "Forensic Accountant", "Insurance Fraud (SIU)", "Journalist", "Researcher / Historian", "Genealogist / Family Historian", "Individual"])
        for r in recipes {
            let persona = HelpRegistry.personaOrder.first { $0.label == r.persona }!.applicationID
            let jobs = PersonaJobCatalogComposer.listedJobs(forPersona: persona)
            #expect(!jobs.isEmpty, "\(r.id)")
            for job in jobs { #expect(r.steps.contains { $0.contains("“\(job.title)”") }, "\(r.id) misses job \(job.title)") }
            // Ease fixes B — a job the profession's list leaves out is named in a note, never silently dropped.
            for job in PersonaJobCatalogComposer.jobs(forPersona: persona) where PersonaJobCatalogComposer.notListedReason(job, forPersona: persona) != nil {
                #expect(r.notes.contains { $0.contains("“\(job.title)”") && $0.contains("Show all jobs") }, "\(r.id) hides \(job.title) without saying so")
            }
            #expect(r.notes.contains { $0.hasPrefix("Professional limits:") }, "\(r.id)")
            // Persona walk 2026-12-07: the first step names the profession's own New label ("New matter…"), as Professional Jobs shows it.
            #expect(r.steps.first?.contains(ShellWords.for(WorkPersona(applicationID: persona)).newLabel) == true && r.steps.last?.contains("Case file report…") == true, "\(r.id)")
        }
        #expect(!recipes.contains { $0.persona == "Content Creator" })
    }

    @Test("Every quoted control name exists as a literal in the UI sources")
    func controlsExist() {
        // Built up step by step: one long `+` chain timed out the type checker on the CI runners.
        var all: [String] = HelpRegistry.all.flatMap(\.controls)
        all += HelpTutorial.steps.flatMap(\.controls)
        all += HelpTutorial.caseMapSteps.flatMap(\.controls)
        all += HelpTutorial.smartMapSteps.flatMap(\.controls)
        all += CaseMapCommand.allCases.flatMap(\.controls)
        all += CaseMapControlHelp.entries.map(\.control)
        all += JobResultDestination.allCases.map(\.control)
        let names = Set(all)
        #expect(names.count >= 20)
        for name in names {
            #expect(Self.uiSources.contains("\"\(name)") || Self.uiSources.contains("\(name)\""), "control “\(name)” not found in UI sources")
        }
        // Persona walk follow-up 2026-12-08: inside a case (and on Cases) the buttons say the persona's own word. Help quotes
        // the investigator's names (the literals above, kept in ShellWords) and the Guide says each persona's — the names
        // that persona's screens show, made by the same ShellWords the buttons use.
        for p in WorkPersona.allCases {
            let w = ShellWords.for(p)
            let pairs: [(String, String)] = [("New case…", w.newLabel), ("Ask about this case", w.askCaseLabel),
                                             ("Search case evidence", w.searchCaseLabel), ("Auto-fill this case", w.autoFillLabel)]
            for (base, mine) in pairs {
                #expect(names.contains(base), "help no longer quotes “\(base)”")
                #expect(PersonaEveryday.personalised("Press “\(base)”.", p) == "Press “\(mine)”.", "\(p): \(base)")
            }
        }
        for used in ["Label(words.newLabel", "Label(caseWords.autoFillLabel", "Label(caseWords.searchCaseLabel", "Label(caseWords.askCaseLabel",
                     "Label(words.autoFillLabel"] {
            #expect(Self.uiSources.contains(used), "\(used)")
        }
    }

    @Test("No forbidden absolute claims in help, guide, onboarding or home text")
    func noAbsoluteClaims() throws {
        let forbidden = ["never invent", "never invents", "100% on your mac", "nothing ever leaves", "calibrated, not a guess", "calibrated, not a vibe",
                         "cannot be wrong", "always correct", "guarantee", "fully on-device", "works offline forever", "never auto-transcribed", "never automatic"]
        var texts: [(String, String)] = HelpRegistry.all.map { ($0.id, $0.searchText) }
        for file in ["Kalsmritikosh/UI/GuideContent.swift", "Kalsmritikosh/UI/GuideView.swift", "Kalsmritikosh/UI/OnboardingView.swift",
                     "Kalsmritikosh/UI/HomeView.swift", "Kalsmritikosh/UI/PurchaseGate.swift", "docs/GLOSSARY.md", "release/SUPPORT.md", "docs/USER_MANUAL.md"] {
            let s = try String(contentsOf: Self.repoRoot.appendingPathComponent(file), encoding: .utf8)
            texts.append((file, s.lowercased()))
        }
        for (where_, text) in texts {
            for phrase in forbidden { #expect(!text.contains(phrase), "“\(phrase)” in \(where_)") }
        }
    }

    @Test("The tutorial follows the mandated path, names its controls, and runs only in the sample case")
    func tutorialPath() async {
        let ids = HelpTutorial.steps.map(\.id)
        #expect(ids == ["open-sample", "question", "authorise", "overview", "ask", "citation", "conflict", "decide", "review", "carry", "request", "export", "finish"])
        for s in HelpTutorial.steps { #expect(!s.instruction.isEmpty && !s.expect.isEmpty, "\(s.id)") }
        // Both a supported conclusion and an insufficient one are shown.
        let all = HelpTutorial.steps.map(\.expect).joined(separator: " ")
        #expect(all.contains("2 May 2024") && all.contains("invoice 432") && all.contains("none is invented"))
        // Progress is one observable integer mirrored to the preference store; it clamps to the steps.
        let p = await MainActor.run { HelpTutorial.progress }
        await MainActor.run {
            p.stop()
            #expect(!p.isRunning)
            p.set(7)
            #expect(p.isRunning && p.index == 7 && AppDefaults.store.integer(forKey: TutorialProgress.stepKey) == 7)
            p.set(99)
            #expect(p.index == HelpTutorial.steps.count - 1)
            p.stop()
            #expect(AppDefaults.store.object(forKey: TutorialProgress.stepKey) == nil)
        }
        // The panel is gated on the sample mode in RootView (source check: the overlay condition).
        #expect(Self.uiSources.contains("SampleArchiveMode.isActive && HelpTutorial.progress.isRunning"))
    }

    /// M9 (plan §10) — the case map tutorial teaches the real workflow, in order, manually stepped, in the sample
    /// case only; it has its own path in the same progress object, and stopping returns to the default path.
    @Test("The case map tutorial: question → document → passage → review → request → new evidence → revised view → report")
    func caseMapTutorialPath() async {
        let ids = HelpTutorial.caseMapSteps.map(\.id)
        #expect(ids == ["map-open", "map-question", "map-document", "map-passage", "map-review", "map-request", "map-new-evidence", "map-revised", "map-report", "map-finish"])
        for s in HelpTutorial.caseMapSteps { #expect(!s.instruction.isEmpty && !s.expect.isEmpty && !s.controls.isEmpty, "\(s.id)") }
        #expect(HelpTutorial.steps(for: .caseMap) == HelpTutorial.caseMapSteps && HelpTutorial.steps(for: .caseToReport) == HelpTutorial.steps)
        await MainActor.run {
            let p = HelpTutorial.progress
            p.stop()
            p.start(.caseMap)
            #expect(p.isRunning && p.index == 0 && p.path == .caseMap && p.steps.count == HelpTutorial.caseMapSteps.count)
            #expect(AppDefaults.store.string(forKey: TutorialProgress.pathKey) == TutorialPath.caseMap.rawValue)
            // Nothing advances by itself: only set() moves it, and it clamps to this path.
            p.set(99)
            #expect(p.index == HelpTutorial.caseMapSteps.count - 1)
            p.stop()
            #expect(!p.isRunning && p.path == .caseToReport && AppDefaults.store.object(forKey: TutorialProgress.pathKey) == nil)
        }
        // Replay enters the sample case (the same gate as the main tutorial) and is reachable from Help and the Guide.
        let tutorialSource = (try? String(contentsOf: Self.repoRoot.appendingPathComponent("Kalsmritikosh/UI/Help/HelpTutorial.swift"), encoding: .utf8)) ?? ""
        #expect(tutorialSource.contains("if !SampleArchiveMode.isActive { SampleArchiveMode.enter() }"))
        let app = (try? String(contentsOf: Self.repoRoot.appendingPathComponent("Kalsmritikosh/KalsmritikoshApp.swift"), encoding: .utf8)) ?? ""
        #expect(app.contains("HelpTutorial.replay(.caseMap)") && app.contains("Case Map Keyboard Shortcuts"))
        #expect(Self.uiSources.contains("HelpTutorial.replay(.caseMap)"))
    }

    /// M9 (plan §10) — first-use explanation, keyboard instructions, context help for every link type, item state
    /// and review state, the error topic; the legend shows the same explanations as text.
    @Test("Case map help: first use, keyboard, every link type and state, errors; the legend reads the same text")
    func caseMapContextHelp() {
        for id in ["task-case-map-first-use", "task-case-map-keyboard", "task-case-map-tutorial", "trouble-case-map", "concept-case-map-legend", "task-case-map-reset-view"] {
            #expect(HelpRegistry.topic(id) != nil, "\(id)")
        }
        let firstUse = HelpRegistry.topic("task-case-map-first-use")?.searchText ?? ""
        for word in ["item", "link", "review state", "what changed"] { #expect(firstUse.contains(word), "\(word)") }
        for t in CaseMapLinkType.allCases {
            #expect(HelpRegistry.topic("concept-case-map-link-" + HelpRegistry.slug(t.rawValue))?.summary.contains(HelpRegistry.caseMapLinkHelp(t)) == true, "\(t)")
        }
        for k in CaseMapStatus.Kind.allCases { #expect(HelpRegistry.topic("concept-case-map-state-" + HelpRegistry.slug(k.rawValue)) != nil, "\(k)") }
        for r in CaseMapReviewState.allCases { #expect(HelpRegistry.topic("concept-case-map-review-" + HelpRegistry.slug(r.rawValue)) != nil, "\(r)") }
        #expect(HelpRegistry.topic("task-case-map-keyboard")?.steps == CaseMapKeyboard.lines)
        #expect(HelpRegistry.search("keyboard case map").contains { $0.id == "task-case-map-keyboard" })
        // The legend renders the explanations (not hover-only) and is always in the footer.
        let view = (try? String(contentsOf: Self.repoRoot.appendingPathComponent("Kalsmritikosh/UI/CaseMapWorkspaceView.swift"), encoding: .utf8)) ?? ""
        // CS3c: the same explanations, in the interface language (HelpText reads the Help table, English = the registry's).
        #expect(view.contains("HelpText.caseMapLink(t)") && view.contains("HelpText.caseMapStatus(k)") && view.contains("CaseMapKeyboard.lines"))
        for t in CaseMapLinkType.allCases { #expect(L10n.withLanguage(.en) { HelpText.caseMapLink(t) } == HelpRegistry.caseMapLinkHelp(t)) }
        #expect(view.contains("accessibilityIdentifier(\"case.map.legend\")"))
    }

    @Test("Search finds tasks by plain words and ranks title matches first")
    func search() {
        #expect(HelpRegistry.search("export").contains { $0.id == "task-review-approve-export" })
        #expect(HelpRegistry.search("refund").contains { $0.id == "task-money" })
        #expect(HelpRegistry.search("namesake").contains { $0.id == "task-people-and-namesakes" })
        #expect(HelpRegistry.search("cancel trial").first?.id == "subscription-plans")
        #expect(HelpRegistry.search("recovery key").contains { $0.id == "task-keys-backup-erase" })
        #expect(HelpRegistry.search("zzzz-nothing").isEmpty)
        #expect(HelpRegistry.search("   ").count == HelpRegistry.all.count)
    }

    @Test("Information buttons read the registry")
    func infoTopics() {
        for id in ["task-review-approve-export", "task-private-online", "task-keys-backup-erase", "task-people-and-namesakes", "subscription-plans", "safety-amounts"] {
            #expect(HelpRegistry.topic(id) != nil, "\(id)")
        }
        #expect(HelpRegistry.topic("no-such-topic") == nil)
    }

    // MARK: - Generated documents (drift)

    @Test("docs/USER_MANUAL.md and docs/HELP_COVERAGE_MATRIX.md are generated from the registry")
    func generatedDocsMatch() throws {
        let manual = HelpDocsRenderer.manual()
        let matrix = HelpDocsRenderer.coverageMatrix()
        let manualURL = Self.repoRoot.appendingPathComponent("docs/USER_MANUAL.md")
        let matrixURL = Self.repoRoot.appendingPathComponent("docs/HELP_COVERAGE_MATRIX.md")
        if ProcessInfo.processInfo.environment["HELP_DOCS_WRITE"] == "1" {
            try manual.write(to: manualURL, atomically: true, encoding: .utf8)
            try matrix.write(to: matrixURL, atomically: true, encoding: .utf8)
        }
        let onDiskManual = (try? String(contentsOf: manualURL, encoding: .utf8)) ?? ""
        let onDiskMatrix = (try? String(contentsOf: matrixURL, encoding: .utf8)) ?? ""
        // The sandboxed test host cannot write into the repository (and its container is not readable
        // from a shell), so a differing rendering is printed to the console between markers; the
        // regeneration script `scripts/help-docs-from-console.py` cuts it out and writes docs/.
        // xcodebuild does not stream the test host's console: the rendering is also attached to the result
        // (`xcrun xcresulttool export attachments`), named as the file it replaces.
        if onDiskManual != manual {
            print("===HELP_DOCS_BEGIN USER_MANUAL.md===\n" + manual + "===HELP_DOCS_END===")
            Attachment.record(Data(manual.utf8), named: "USER_MANUAL.md")
        }
        if onDiskMatrix != matrix {
            print("===HELP_DOCS_BEGIN HELP_COVERAGE_MATRIX.md===\n" + matrix + "===HELP_DOCS_END===")
            Attachment.record(Data(matrix.utf8), named: "HELP_COVERAGE_MATRIX.md")
        }
        #expect(onDiskManual == manual, "docs/USER_MANUAL.md differs from the registry rendering; run scripts/help-docs-from-console.py on this run's console log")
        #expect(onDiskMatrix == matrix, "docs/HELP_COVERAGE_MATRIX.md differs from the registry rendering; run scripts/help-docs-from-console.py on this run's console log")
        #expect(manual.contains("# Investigations Made Easy — user manual") && !manual.lowercased().contains("team review"))
    }

    // MARK: - CS3c: Help in the interface language

    /// The Help table's English is generated from the registry: l10n/help-source.json must be the current rendering (then
    /// `l10n.py sources` writes it into Help.xcstrings). Regenerate from this run's console with
    /// scripts/help-docs-from-console.py, as the manual.
    @Test("l10n/help-source.json is the registry's English, by stable key (topic id + field)")
    func helpSourceMatches() throws {
        let json = HelpText.sourceJSON()
        let url = Self.repoRoot.appendingPathComponent("l10n/help-source.json")
        let onDisk = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        if onDisk != json {
            print("===HELP_DOCS_BEGIN l10n/help-source.json===\n" + json + "===HELP_DOCS_END===")
            Attachment.record(Data(json.utf8), named: "help-source.json")
        }
        #expect(onDisk == json, "l10n/help-source.json differs from the registry; run scripts/help-docs-from-console.py on this run's console log, then l10n.py sources + merge")
        let entries = HelpText.sourceEntries()
        #expect(Set(entries.map(\.key)).count == entries.count)
        for t in HelpRegistry.all {
            #expect(entries.contains { $0.key == HelpText.titleKey(t.id) }, "\(t.id)")
        }
        // In English the registry's own words are shown, never a catalogue copy (on iPhone and iPad in the device's words).
        let get = try #require(HelpRegistry.topic("get-started"))
        let shown = L10n.withLanguage(.en) { get.localized }
        #expect(shown.title == PlatformWording.device(get.title) && shown.summary == PlatformWording.device(get.summary))
        #expect(shown.steps == get.steps.map(PlatformWording.device) && shown.notes == get.notes.map(PlatformWording.device))
        #if os(macOS)
        #expect(shown == get)
        #endif
    }

    /// The translation of a control's label in one language: its Localizable key, or a Shell phrase whose English is it.
    /// CS3d — an English control word with two meanings has one key per meaning; Help quotes the meaning named here.
    static let homonymControls: [String: (table: String, key: String)] = [
        "Dismiss": ("Localizable", "action.dismiss.finding"),
        "Release": ("Localizable", "hold.release"),
        "Return": ("CaseContext", "procedure.ew.return"),
        "This automatic line is wrong…": ("Shell", "map.line.dismiss"),
    ]

    static func controlLabel(_ control: String, _ lang: String, localizable: [String: [String: Any]], shell: [String: [String: Any]],
                             caseContext: [String: [String: Any]] = [:]) -> String? {
        if let homonym = homonymControls[control] {
            let tables = ["Localizable": localizable, "Shell": shell, "CaseContext": caseContext]
            let e = tables[homonym.table]?[homonym.key]
            return L10nTestSupport.values((e?["localizations"] as? [String: Any])?[lang] as? [String: Any])[""]
        }
        if let e = localizable[control] {
            return L10nTestSupport.values((e["localizations"] as? [String: Any])?[lang] as? [String: Any])[""]
        }
        for (key, e) in shell where L10nTestSupport.english(key, e).value == control {
            return L10nTestSupport.values((e["localizations"] as? [String: Any])?[lang] as? [String: Any])[""]
        }
        return nil
    }

    /// Help shows the interface language: each translated field comes from the Help table, and every control a topic
    /// quotes is named in that language exactly as the control's own translated label (from Localizable or Shell).
    @Test("Help in each interface language: topics from the Help table; quoted controls match the translated labels")
    func helpInEveryLanguage() throws {
        let help = try L10nTestSupport.strings("Kalsmritikosh/Localization/Help.xcstrings")
        let localizable = try L10nTestSupport.strings("Kalsmritikosh/Localizable.xcstrings")
        let shell = try L10nTestSupport.strings("Kalsmritikosh/Localization/Shell.xcstrings")
        let caseContext = try L10nTestSupport.strings("Kalsmritikosh/Localization/CaseContext.xcstrings")
        let source = HelpText.sourceEntries()
        let missing = source.filter { help[$0.key] == nil }.map(\.key)
        #expect(missing.isEmpty, "Help keys not in Help.xcstrings (run l10n.py sources): \(missing.prefix(5))")
        var problems: [String] = []
        var translatedFields = 0
        for lang in L10nTestSupport.targets {
            let language = try #require(AppLanguage(rawValue: lang))
            for topic in HelpRegistry.all {
                let shown = L10n.withLanguage(language) { topic.localized }
                var fields: [(String, String, String)] = [(HelpText.titleKey(topic.id), topic.title, shown.title),
                                                          (HelpText.summaryKey(topic.id), topic.summary, shown.summary)]
                for (i, s) in topic.steps.enumerated() { fields.append((HelpText.stepKey(topic.id, i), s, shown.steps[i])) }
                for (i, n) in topic.notes.enumerated() { fields.append((HelpText.noteKey(topic.id, i), n, shown.notes[i])) }
                for (key, english, mine) in fields {
                    let want = L10nTestSupport.values((help[key]?["localizations"] as? [String: Any])?[lang] as? [String: Any])[""]
                    guard let want else { continue }
                    translatedFields += 1
                    if mine != want { problems.append("[\(lang)] \(key) does not show its translation") }
                    for c in topic.controls where english.contains("“\(c)”") {
                        guard let label = Self.controlLabel(c, lang, localizable: localizable, shell: shell, caseContext: caseContext) else { continue }
                        if !mine.contains(label) { problems.append("[\(lang)] \(key) quotes “\(c)” but not its label “\(label)”") }
                    }
                }
            }
            for s in HelpTutorial.steps + HelpTutorial.caseMapSteps + HelpTutorial.smartMapSteps {
                let mine = L10n.withLanguage(language) { HelpText.localized(s) }
                guard mine.instruction != s.instruction else { continue }
                for c in s.controls where s.instruction.contains("“\(c)”") {
                    guard let label = Self.controlLabel(c, lang, localizable: localizable, shell: shell, caseContext: caseContext) else { continue }
                    if !mine.instruction.contains(label) { problems.append("[\(lang)] tutorial \(s.id) quotes “\(c)” but not “\(label)”") }
                }
            }
        }
        #expect(problems.isEmpty, "\(problems.count) problems:\n\(problems.prefix(25).joined(separator: "\n"))")
        #expect(translatedFields > 0, "no Help field is translated in any language")
        // The Guide's section titles and search speak the interface language; an English word still finds its topic.
        for lang in [AppLanguage.de, .ja] {
            let title = L10n.withLanguage(lang) { HelpText.kindTitle(.getStarted) }
            #expect(title != HelpKind.getStarted.title, "\(lang)")
            let found = L10n.withLanguage(lang) { HelpText.search("export") }
            #expect(!found.isEmpty && found.first?.title != HelpRegistry.topic(found.first?.id ?? "")?.title, "\(lang): search returns the shown language")
        }
    }

    /// S12 (HELP-06) — the beginner guide is a separate, short document generated from the same registry; ADAPT-04/09 — the
    /// interoperability contracts are generated from InteropContracts. Both drift-checked the same way as the manual.
    @Test("docs/BEGINNER_GUIDE.md and docs/INTEROP_CONTRACTS.md are generated (beginner path separate from the full manual)")
    func beginnerGuideAndInteropMatch() throws {
        let guide = HelpDocsRenderer.beginnerGuide()
        let interop = InteropContracts.markdown()
        for (name, text) in [("BEGINNER_GUIDE.md", guide), ("INTEROP_CONTRACTS.md", interop)] {
            let onDisk = (try? String(contentsOf: Self.repoRoot.appendingPathComponent("docs/" + name), encoding: .utf8)) ?? ""
            if onDisk != text {
                print("===HELP_DOCS_BEGIN \(name)===\n" + text + "===HELP_DOCS_END===")
                Attachment.record(Data(text.utf8), named: name)
            }
            #expect(onDisk == text, "docs/\(name) differs from its rendering; run scripts/help-docs-from-console.py on this run's console log")
        }
        #expect(guide.count < HelpDocsRenderer.manual().count / 2, "the beginner guide is the short path")
        for word in ["New case…", "Add documents…", "Smart Map Guide", "team"] { #expect(guide.contains(word), "\(word)") }
        for product in ["i2 Analyst's Notebook", "Maltego", "DataWalk", "Casefleet", "Palantir"] {
            #expect(InteropContracts.products.first { $0.product.hasPrefix(product) }?.support == "None", "\(product)")
        }
    }

    /// §6.9 — an empty ledger-reading screen names the document reason only when it is true: nothing
    /// added, or every file failed; while reading is under way or once something was read, the screen
    /// keeps its own words. The outside-scope state names the control that fixes it, which exists.
    @Test func emptyStateReasons() {
        typealias P = AppState.IngestProgress
        #expect(EmptyStateKind.ledgerReason(P()) == .noFiles)
        #expect(EmptyStateKind.ledgerReason(P(filesDone: 3, filesTotal: 3, filesFailed: 3)) == .unreadableFiles(count: 3))
        #expect(EmptyStateKind.ledgerReason(P(filesDone: 1, filesTotal: 3, filesFailed: 1)) == nil)   // still reading
        #expect(EmptyStateKind.ledgerReason(P(filesDone: 3, filesTotal: 3, filesFailed: 1)) == nil)   // two were read
        #expect(EmptyStateKind.outsideScope(available: 2).message.contains("“Review new documents”"))
        #expect(Self.uiSources.contains("\"Review new documents\""))
        #expect(EmptyStateKind.outsideScope(available: 1).remedy == nil)
        #expect(EmptyStateKind.noFiles.remedy?.destination == .sources)
    }
}
