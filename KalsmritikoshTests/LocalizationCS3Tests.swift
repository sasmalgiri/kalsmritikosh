//
//  LocalizationCS3Tests.swift
//  KalsmritikoshTests
//
//  CS3 part A (owner instructions 2026-12-10, Language and Country §1, §2, §5.5; Deep Engineering §3, §9 row 3):
//    • every catalogue, for each of the 11 locales: no broken substitution, plural forms where the source has them, help
//      links valid, the generated tables complete, every core-surface key translated (a valid source-language fallback —
//      a do-not-translate name or a key with no words — is not counted as missing); the same rules as
//      `scripts/l10n/l10n.py check`, so a broken catalogue fails here too;
//    • the interface language: eleven native names, "Same as this Mac", stored at user level through AppleLanguages,
//      independent of the working country and the profession; the export language hook stores only;
//    • stable concepts instead of English grammar: complete phrases per concept, identifiers and names kept literal,
//      the palette matching both the translated and the English names;
//    • resolution is language-independent: with each of the 11 locales active (a task-local bundle override), every Work
//      Center job, its gates and a case's professional context resolve to the same stable results.
//  Reads the repository's catalogues and the app's compiled language bundles; writes nothing.
//

import Foundation
import Testing
@testable import Kalsmritikosh

nonisolated enum L10nTestSupport {
    static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static let targets: [String] = AppLanguage.allCases.filter { $0 != .en }.map(\.rawValue)
    static let catalogues: [(String, String)] = [
        ("Localizable", "Kalsmritikosh/Localizable.xcstrings"),
        ("Shell", "Kalsmritikosh/Localization/Shell.xcstrings"),
        ("CaseContext", "Kalsmritikosh/Localization/CaseContext.xcstrings"),
        ("WorkCenterJobs", "Kalsmritikosh/Localization/WorkCenterJobs.xcstrings"),
        ("Help", "Kalsmritikosh/Localization/Help.xcstrings"),
        ("InfoPlist", "Kalsmritikosh/InfoPlist.xcstrings"),
        ("AppShortcuts", "Kalsmritikosh/AppShortcuts.xcstrings"),
        ("ShareInfoPlist", "KalsmritikoshShare/InfoPlist.xcstrings"),
        ("NetworkHelperInfoPlist", "KalsmritikoshNetworkHelper/InfoPlist.xcstrings"),
        ("ViewerInfoPlist", "KalsmritikoshViewer/KalsmritikoshViewer-InfoPlist.xcstrings"),
        ("Viewer", "KalsmritikoshViewer/Viewer.xcstrings"),
    ]
    static let plurals: [String: Set<String>] = ["de": ["one", "other"], "es": ["one", "other"], "fr": ["one", "other"],
                                                 "hi": ["one", "other"], "it": ["one", "other"], "pt-BR": ["one", "other"],
                                                 "ja": ["other"], "ko": ["other"], "zh-Hans": ["other"], "zh-Hant": ["other"]]

    static func json(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: repoRoot.appendingPathComponent(path))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    static func strings(_ path: String) throws -> [String: [String: Any]] {
        try #require(try json(path)["strings"] as? [String: [String: Any]])
    }

    /// The values of one localization (a plain string, a phrase set, or each plural form keyed by form).
    static func values(_ loc: [String: Any]?) -> [String: String] {
        guard let loc else { return [:] }
        if let u = loc["stringUnit"] as? [String: Any], let v = u["value"] as? String { return ["": v] }
        if let s = loc["stringSet"] as? [String: Any], let v = s["values"] as? [String] {
            return Dictionary(uniqueKeysWithValues: v.enumerated().map { ("set\($0.offset)", $0.element) })
        }
        // One universal app (2026-12-27): a value worded per device ("this Mac" / "this device") is checked by its Mac form.
        if let d = (loc["variations"] as? [String: Any])?["device"] as? [String: Any] {
            return values((d["mac"] ?? d["other"]) as? [String: Any])
        }
        var out: [String: String] = [:]
        if let p = (loc["variations"] as? [String: Any])?["plural"] as? [String: [String: Any]] {
            for (form, unit) in p { if let v = (unit["stringUnit"] as? [String: Any])?["value"] as? String { out[form] = v } }
        }
        return out
    }

    static func english(_ key: String, _ entry: [String: Any]) -> (value: String, plural: Bool) {
        let en = (entry["localizations"] as? [String: Any])?["en"] as? [String: Any]
        let v = values(en)
        if let other = v["other"] { return (other, true) }
        return (v[""] ?? v["set0"] ?? key, false)
    }

    /// Placeholders as sorted (position, kind) — the same rule as scripts/l10n/l10n.py.
    static func placeholders(_ s: String) -> [String] {
        let rx = try? NSRegularExpression(pattern: #"%(?:(\d+)\$)?([-+ #0]*\d*(?:\.\d+)?)(lld|llu|ld|lu|hhd|hd|d|i|u|x|X|o|f|e|g|@|c|s|S|%)"#)
        var out: [String] = [], n = 0
        let ns = s as NSString
        for m in rx?.matches(in: s, range: NSRange(location: 0, length: ns.length)) ?? [] {
            let type = ns.substring(with: m.range(at: 3))
            if type == "%" { continue }
            n += 1
            let pos = m.range(at: 1).location != NSNotFound ? Int(ns.substring(with: m.range(at: 1))) ?? n : n
            let kind = ["lld", "llu", "ld", "lu", "hhd", "hd", "d", "i", "u", "x", "X", "o"].contains(type) ? "int"
                : ["f", "e", "g"].contains(type) ? "float" : "object"
            out.append("\(pos):\(kind)")
        }
        return out.sorted()
    }

    static func hasWords(_ s: String) -> Bool {
        let stripped = s.replacingOccurrences(of: #"%(\d+\$)?[-+ #0]*\d*(\.\d+)?(lld|llu|ld|lu|d|i|u|f|@|%)"#, with: "", options: .regularExpression)
        return stripped.unicodeScalars.contains { CharacterSet.letters.contains($0) }
    }

    static func doNotTranslate() throws -> [String: Set<String>] {
        var out: [String: Set<String>] = [:]
        for (k, v) in try json("l10n/do-not-translate.json") where !k.hasPrefix("_") {
            out[k] = Set((v as? [String: Any])?.keys.map { $0 } ?? [])
        }
        return out
    }

    static func coreKeys() throws -> [String: Set<String>] {
        let core = try json("l10n/core-surfaces.json")
        var out: [String: Set<String>] = [:]
        for (name, path) in catalogues {
            if core[name] as? String == "*" { out[name] = Set(try strings(path).keys) }
            else if let list = core[name] as? [String] { out[name] = Set(list) }
            else { out[name] = [] }
        }
        return out
    }
}

// MARK: - Catalogues

@Suite("CS3 — every catalogue checked for each of the 11 locales")
@MainActor
struct LocalizationCatalogueTests {

    @Test("No broken substitution, plural forms where the source has them, valid help links, every core-surface key translated; fallbacks told apart from missing translations")
    func everyCatalogueEveryLocale() throws {
        let core = try L10nTestSupport.coreKeys()
        let dnt = try L10nTestSupport.doNotTranslate()
        let help = Set(HelpRegistry.all.map(\.id))
        var problems: [String] = [], translated = 0, fallbacks = 0, coreNeeded = 0
        for (name, path) in L10nTestSupport.catalogues {
            for (key, entry) in try L10nTestSupport.strings(path) {
                let (en, plural) = L10nTestSupport.english(key, entry)
                let srcPH = L10nTestSupport.placeholders(en)
                let fallback = (entry["shouldTranslate"] as? Bool) == false || dnt[name]?.contains(key) == true || !L10nTestSupport.hasWords(en)
                if fallback { fallbacks += 1 }
                for link in en.matches(of: /kalsmritikosh:\/\/help\/([a-z0-9-]+)/) where !help.contains(String(link.1)) {
                    problems.append("\(name) \(key): help link to an unknown topic \(link.1)")
                }
                let locs = entry["localizations"] as? [String: Any] ?? [:]
                for lang in L10nTestSupport.targets {
                    let vals = L10nTestSupport.values(locs[lang] as? [String: Any])
                    let isCore = core[name]?.contains(key) == true && !fallback
                    if isCore { coreNeeded += 1 }
                    if vals.isEmpty {
                        if isCore { problems.append("\(name) [\(lang)] missing core key \(key)") }
                        continue
                    }
                    translated += 1
                    if plural {
                        let forms = Set(vals.keys)
                        if !(L10nTestSupport.plurals[lang] ?? ["other"]).isSubset(of: forms) { problems.append("\(name) [\(lang)] \(key): plural forms \(forms.sorted())") }
                        for (form, v) in vals {
                            let ph = L10nTestSupport.placeholders(v)
                            if !Set(ph).isSubset(of: Set(srcPH)) || (form == "other" && ph != srcPH) { problems.append("\(name) [\(lang)] \(key) (\(form)): \(ph) vs \(srcPH)") }
                        }
                    } else {
                        if vals.keys.contains(where: { ["one", "other", "few", "many", "two", "zero"].contains($0) }) {
                            problems.append("\(name) [\(lang)] \(key): plural forms where the source has none")
                        }
                        for (form, v) in vals where !form.hasPrefix("set") && L10nTestSupport.placeholders(v) != srcPH {
                            problems.append("\(name) [\(lang)] \(key): placeholders \(L10nTestSupport.placeholders(v)) vs \(srcPH)")
                        }
                        for (form, v) in vals where form.hasPrefix("set") && !v.contains("${applicationName}") {
                            problems.append("\(name) [\(lang)] \(key): a shortcut phrase without ${applicationName}")
                        }
                    }
                }
            }
        }
        #expect(problems.isEmpty, "\(problems.prefix(20).joined(separator: "\n"))")
        #expect(coreNeeded >= 10 * 1_400, "core surfaces: \(coreNeeded) key × language pairs")
        #expect(translated >= coreNeeded && fallbacks > 0)
    }

    @Test("The generated tables hold every key their code reads: 4,441 Work Center job strings, every professional-context label")
    func generatedTemplateCoverage() throws {
        let wc = try L10nTestSupport.strings("Kalsmritikosh/Localization/WorkCenterJobs.xcstrings")
        final class Keys: @unchecked Sendable { var set = Set<String>(); let lock = NSLock() }
        let seen = Keys()
        let recorder = WCTextSource { k, e in seen.lock.lock(); seen.set.insert(k); seen.lock.unlock(); return e }
        for spec in WCJobDefinitions.byJobID.values {
            for rev in spec.revisions { _ = try #require(WCJobDefinitions.resolve(spec, revision: rev.revision, text: recorder)) }
        }
        _ = recorder.yes; _ = recorder.no
        let keys = seen.set
        let missing = keys.subtracting(wc.keys)
        #expect(missing.isEmpty, "\(missing.sorted().prefix(10))")
        #expect(wc.count >= 4_417)
        let ctx = try L10nTestSupport.strings("Kalsmritikosh/Localization/CaseContext.xcstrings")
        for a in CaseAssignmentCatalog.all { #expect(ctx[a.labelKey] != nil, "\(a.labelKey)") }
    }

    @Test("Every shipped target's Info.plist catalogue speaks all 11 languages: permission purposes, the Share and Viewer names")
    func purposeStringsInEveryTarget() throws {
        let dnt = try L10nTestSupport.doNotTranslate()
        var purposes = 0
        for (name, path) in L10nTestSupport.catalogues where name.contains("InfoPlist") || name == "AppShortcuts" {
            for (key, entry) in try L10nTestSupport.strings(path) {
                let (en, _) = L10nTestSupport.english(key, entry)
                guard L10nTestSupport.hasWords(en), dnt[name]?.contains(key) != true else { continue }
                if key.hasSuffix("UsageDescription") { purposes += 1 }
                let locs = entry["localizations"] as? [String: Any] ?? [:]
                for lang in L10nTestSupport.targets {
                    #expect(!L10nTestSupport.values(locs[lang] as? [String: Any]).isEmpty, "\(name) \(key) [\(lang)]")
                }
            }
        }
        #expect(purposes >= 5, "desktop, documents, downloads, speech (main app) and camera (Viewer)")
    }

    /// GUI walk 2026-12-12 remaining 4: the application menu's title read "Kalsmritikosh" (the bundle name) in every
    /// language. macOS takes that title from the localized CFBundleName, so each language's InfoPlist.strings — English
    /// included — names the product as the App Store listing does. The bundle identifier, executable and paths are unchanged.
    @Test("The application menu names the product, Investigations Made Easy, in all 11 languages; the bundle identifier stays")
    func applicationMenuName() throws {
        let entry = try #require(try L10nTestSupport.strings("Kalsmritikosh/InfoPlist.xcstrings")["CFBundleName"])
        let locs = entry["localizations"] as? [String: Any] ?? [:]
        for lang in ["en"] + L10nTestSupport.targets {
            #expect(Array(L10nTestSupport.values(locs[lang] as? [String: Any]).values) == ["Investigations Made Easy"], "\(lang)")
        }
        #expect(entry["shouldTranslate"] as? Bool != false, "a do-not-translate entry is not compiled into any InfoPlist.strings")
        // The app as built (the test host): the compiled English and German names, and the identifier.
        for lang in ["en", "de", "hi", "zh-Hans"] {
            let url = try #require(Bundle.main.url(forResource: "InfoPlist", withExtension: "strings", subdirectory: nil, localization: lang), "\(lang)")
            let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
            #expect(table["CFBundleName"] == "Investigations Made Easy", "\(lang)")
        }
        #expect(Bundle.main.bundleIdentifier == "ecosanskritiinnovation.Kalsmritikosh")
        #expect(Bundle.main.executableURL?.lastPathComponent == "Kalsmritikosh")
    }

    @Test("The glossary names every concept in every interface language, with the acronyms kept in the original")
    func glossaryComplete() throws {
        let g = try L10nTestSupport.json("docs/localization/glossary.json")
        let concepts = try #require(g["concepts"] as? [String: Any])
        let per = try #require(g["perLanguage"] as? [String: [String: Any]])
        for lang in L10nTestSupport.targets {
            let terms = try #require(per[lang], "\(lang)")
            for id in concepts.keys { #expect(terms[id] != nil, "\(lang) \(id)") }
        }
        let keep = try #require((g["keepOriginalEverywhere"] as? [String: Any])?["acronyms"] as? [String])
        #expect(keep.contains("SIU") && keep.contains("CNR"))
        for c in CaseNoun.allCases { #expect(concepts[c.conceptID] != nil) }
    }
}

// MARK: - The interface language

@Suite("CS3 — the interface language: native names, Same as this Mac, user level, after a relaunch")
@MainActor
struct InterfaceLanguageTests {

    static func suite() -> UserDefaults { UserDefaults(suiteName: "cs3.tests.\(UUID().uuidString)") ?? .standard }

    @Test("Eleven variants with their native names, both Chinese scripts kept apart")
    func nativeNames() {
        #expect(AppLanguage.allCases.map(\.rawValue) == ["en", "de", "es", "fr", "hi", "it", "ja", "ko", "pt-BR", "zh-Hans", "zh-Hant"])
        #expect(AppLanguage.allCases.map(\.nativeName) == ["English", "Deutsch", "Español", "Français", "हिन्दी", "Italiano", "日本語", "한국어",
                                                           "Português (Brasil)", "简体中文", "繁體中文"])
        #expect(AppLanguage.matching("de-CH") == .de && AppLanguage.matching("fr-CA") == .fr && AppLanguage.matching("hi-IN") == .hi)
        #expect(AppLanguage.matching("zh-Hant-TW") == .zhHant && AppLanguage.matching("zh-Hans-CN") == .zhHans)
        #expect(AppLanguage.matching("pt-BR") == .ptBR && AppLanguage.matching("pt-PT") == nil && AppLanguage.matching("nl") == nil)
        #expect(InterfaceLanguage.systemResolved(["nl-NL", "de-AT", "en"]) == .de && InterfaceLanguage.systemResolved(["sv"]) == .en)
    }

    /// The eleven-language machinery is kept, off, in this release (owner 2026-12-22): run as if the languages were on.
    @Test("The choice is stored at user level through AppleLanguages; Same as this Mac removes it; country and profession are untouched")
    func storedAtUserLevel() {
        let d = Self.suite()
        d.set("IN", forKey: WorkingCountry.key)
        WorkProfile.choose(persona: .lawyer, subject: nil, d)
        #expect(InterfaceLanguage.chosen(d) == nil)
        InterfaceLanguage.choose(.fr, d)
        #expect(InterfaceLanguage.chosen(d) == .fr && d.stringArray(forKey: InterfaceLanguage.appleLanguagesKey) == ["fr"])
        #expect(InterfaceLanguage.atNextLaunch(d, system: ["hi-IN"], languagesOn: true) == .fr)
        #expect(d.string(forKey: WorkingCountry.key) == "IN" && WorkProfile.persona(d) == .lawyer, "language is independent of country and profession")
        InterfaceLanguage.choose(nil, d)
        #expect(InterfaceLanguage.chosen(d) == nil && d.string(forKey: InterfaceLanguage.choiceKey) == InterfaceLanguage.systemChoice)
        #expect(d.persistentDomain(forName: "x") == nil)
        #expect(InterfaceLanguage.atNextLaunch(d, system: ["ja-JP"], languagesOn: true) == .ja)
        // CS5 hook — stored only.
        #expect(InterfaceLanguage.exportLanguage(d) == nil)
        InterfaceLanguage.setExportLanguage(.de, d)
        #expect(InterfaceLanguage.exportLanguage(d, offered: AppLanguage.allCases) == .de && InterfaceLanguage.chosen(d) == nil, "the export language is its own preference")
        #expect(InterfaceLanguage.exportLanguage(d) == nil, "English only in this release: a stored German export language is not offered")
    }

    @Test("The app carries every language's compiled strings; a lookup in each speaks that language, task-locally")
    func compiledLanguages() async throws {
        let shell = try L10nTestSupport.strings("Kalsmritikosh/Localization/Shell.xcstrings")
        for lang in AppLanguage.allCases where lang != .en {
            let b = try #require(L10n.languageBundle(lang), "\(lang.rawValue).lproj")
            let want = try #require(L10nTestSupport.values((shell["dest.cases"]?["localizations"] as? [String: Any])?[lang.rawValue] as? [String: Any])[""])
            #expect(Destination.cases.title(b) == want)
            let inside = L10n.withLanguage(lang) { Destination.cases.title }
            #expect(inside == want && inside != "Cases", "\(lang)")
            // Plural forms come from the catalogue.
            let forms = L10nTestSupport.values((shell["noun.case.count"]?["localizations"] as? [String: Any])?[lang.rawValue] as? [String: Any])
            let five = L10n.withLanguage(lang) { CaseNoun.case.count(5) }
            let other = try #require(forms["other"])
            #expect(five == other.replacingOccurrences(of: "%lld", with: "5"), "\(lang): \(five)")
        }
        #expect(Destination.cases.title == "Cases", "outside an override the test host speaks English")
        // Two tasks with two languages do not see each other's words.
        async let de = L10n.withLanguage(.de) { () async -> String in await Task.yield(); return Destination.settings.title }
        async let ja = L10n.withLanguage(.ja) { () async -> String in await Task.yield(); return Destination.settings.title }
        let (a, b) = await (de, ja)
        #expect(a != b && a != "Settings" && b != "Settings")
    }
}

// MARK: - Concepts, not English grammar

@Suite("CS3 — stable concepts: complete phrases, literal identifiers, palette in both languages")
@MainActor
struct LocalizationConceptTests {

    @Test("No code builds a label from English grammar: no word comparisons, articles, plural s or cut-off labels")
    func noEnglishGrammar() throws {
        let files = ["Kalsmritikosh/UI/ShellWords.swift", "Kalsmritikosh/UI/PersonaEveryday.swift", "Kalsmritikosh/Localization/CaseNoun.swift",
                     "Kalsmritikosh/Investigate/CaseFile/CaseMapHoverCard.swift", "Kalsmritikosh/UI/WorkProfilePicker.swift", "Kalsmritikosh/UI/HomeView.swift"]
        for f in files {
            let src = try String(contentsOf: L10nTestSupport.repoRoot.appendingPathComponent(f), encoding: .utf8)
            for banned in ["caseWord == \"", "\"aeiou\"", "dropFirst(\"Resume", "dropFirst(\"Start", "caseWord)s", "\"this \\(caseWord)\"", "\"Search \\(caseWord)"] {
                #expect(!src.contains(banned), "\(f) still contains \(banned)")
            }
        }
        let wp = try String(contentsOf: L10nTestSupport.repoRoot.appendingPathComponent("Kalsmritikosh/App/WorkProfile.swift"), encoding: .utf8)
        #expect(!wp.contains("\"aeiou\".contains"), "PersonaLanguage's article is a phrase now")
    }

    /// CS3b — an English plural ending is never glued to a placeholder ("%lld document%@", "Search %@s…"): every count is
    /// a complete phrase with plural forms in the catalogue, and a literal percent sign is written as %%.
    @Test("No English plural ending glued to a placeholder, in the catalogue or in a localized literal; no bare % in a key")
    func noGluedPluralEndings() throws {
        let keys = try L10nTestSupport.strings("Kalsmritikosh/Localizable.xcstrings").keys
        let gluedKey = try NSRegularExpression(pattern: #"[A-Za-z]%(\d+\$)?@|%(\d+\$)?@(s|es|ies)(…|\.|,|;|:|\)|\s|$)"#)
        let token = try NSRegularExpression(pattern: #"%(\d+\$)?[-+ #0]*\d*(\.\d+)?(lld|llu|ld|lu|d|i|u|f|@)|%%"#)
        var problems: [String] = []
        for key in keys {
            let r = NSRange(key.startIndex..., in: key)
            if gluedKey.firstMatch(in: key, range: r) != nil { problems.append("glued ending: \(key)") }
            let stripped = token.stringByReplacingMatches(in: key, range: r, withTemplate: "")
            if stripped.contains("%") { problems.append("bare % (write %% or pass the number): \(key)") }
        }
        // The Swift sources: a localized literal never builds a plural from a suffix argument ("job\(n == 1 ? "" : "s")"),
        // and no label gets an "s" appended (`label + (n > 1 ? "s" : "")`).
        let opener = try NSRegularExpression(pattern: #"(Text|Label|Button|DisclosureGroup|Stepper|\.help|TextField|Toggle|Section|String\(localized:)\s*\(?\s*""#)
        let suffix = try NSRegularExpression(pattern: #"[A-Za-z]\\\([^"\n]*?\?\s*"[a-z ]*"\s*:\s*"[a-z ]*"\s*\)"#)
        let plusS = try NSRegularExpression(pattern: #"\+\s*\([^()\n]*\?\s*"(s|es)"\s*:\s*""\s*\)"#)
        let root = L10nTestSupport.repoRoot.appendingPathComponent("Kalsmritikosh")
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        #expect(files.count > 100)
        for file in files {
            let src = try String(contentsOf: file, encoding: .utf8)
            for (i, line) in src.components(separatedBy: "\n").enumerated() {
                let r = NSRange(line.startIndex..., in: line)
                if (opener.firstMatch(in: line, range: r) != nil && suffix.firstMatch(in: line, range: r) != nil) || plusS.firstMatch(in: line, range: r) != nil {
                    problems.append("\(file.lastPathComponent):\(i + 1) builds an English plural in code")
                }
            }
        }
        #expect(problems.isEmpty, "\(problems.prefix(20).joined(separator: "\n"))")
        // English keeps its singular through the catalogue's plural forms.
        #expect(CaseMapCanvas.dismissedLine(1) == "1 automatic line you dismissed" && CaseMapCanvas.dismissedLine(3) == "3 automatic lines you dismissed")
        #expect(CaseAutoFillPanel.autoFillGroupTitle(.person, count: 1) == "1 person" && CaseAutoFillPanel.autoFillGroupTitle(.chronology, count: 2) == "2 chronology entries")
        #expect(CasePeopleTab.roleHeading(.witness, count: 2) == "Witnesses" && CasePeopleTab.roleHeading(.subject, count: 1) == "Subject (no wrongdoing implied)")
        // Each language's compiled plural forms are used (German one/other; Japanese other).
        let de = try #require(L10n.languageBundle(.de))
        #expect(String(localized: "\(1) automatic lines you dismissed", bundle: de) == "1 automatische Linie, die Sie verworfen haben")
        #expect(String(localized: "\(4) automatic lines you dismissed", bundle: de) == "4 automatische Linien, die Sie verworfen haben")
        let ja = try #require(L10n.languageBundle(.ja))
        #expect(String(localized: "\(4) documents", bundle: ja) == "書類4件")
    }

    /// CS3c — the core screens build no English sentence outside the catalogue: no plural ending chosen in code, no status
    /// or message line assigned an English literal, no `Text(verbatim:)` with words, no English fragment glued to a value
    /// with `+`. Text that is a record (a stored task title, a recorded search receipt) is marked `// l10n-exempt: why`.
    static let coreScreenFiles = [
        "UI/RootView.swift", "UI/HomeView.swift", "UI/OnboardingView.swift", "UI/WorkProfilePicker.swift", "UI/LanguageChooser.swift",
        "UI/CaseContextViews.swift", "UI/CasesView.swift", "UI/NavigationAreas.swift", "UI/PaletteCatalog.swift",
        "UI/CaseMapWorkspaceView.swift", "UI/CaseMapCanvas.swift", "UI/CaseMapInspector.swift", "UI/CaseFileView.swift",
        "UI/CaseMapWorkCommands.swift", "UI/CaseMapItemWorkBlock.swift", "UI/CaseMapStoryViews.swift", "UI/CaseMapPresentations.swift",
        "UI/CaseMapAccessibility.swift", "UI/CaseMapVersionBar.swift", "UI/CaseMapOriginsBlock.swift", "UI/CaseMapDrawStoryViews.swift",
        "UI/AnswersView.swift", "UI/AskView.swift", "UI/QualityStrip.swift", "UI/TimelineView.swift", "UI/GuideView.swift",
        "UI/ExportCenterView.swift", "UI/NavigationMap.swift", "UI/CaseMapWorkspaceModel.swift", "UI/KnowledgeView.swift",
        "UI/CaseMapToolsPanel.swift", "UI/CaseSearchPanel.swift", "UI/Help/DisabledReason.swift", "UI/Help/HelpTutorial.swift",
        "UI/Shared/InfoPopoverButton.swift", "Investigate/CaseFile/CaseMapHoverCard.swift", "Retrieval/CaseSearchService.swift",
        "App/AppState+AutoFill.swift", "Forensics/AuditChain.swift",
    ]

    /// CS3d — the less-used screens, the paywall, the job summaries and the erasure messages, converted file by file.
    static let lessUsedScreenFiles = [
        "UI/PersonaSliceEditors.swift", "UI/PersonaJobsView.swift", "UI/JobResultView.swift", "UI/PersonaStudioShell.swift",
        "UI/PersonaStudiosViews.swift", "Personas/PersonaJobService.swift", "UI/WorkProductHandoffView.swift",
        "UI/SettingsView.swift", "UI/StudioStorage.swift", "UI/StudioCaseControls.swift", "UI/StudioOutputsView.swift",
        "UI/WorkspacesView.swift", "UI/DossierView.swift", "UI/CaseTeamFolderTool.swift", "App/AppState+Erasure.swift",
        "UI/ErasureBackupsChoice.swift", "UI/RetentionSettingsSection.swift", "UI/LegacyDatasetsSection.swift",
        "UI/HealthPanelView.swift", "App/Store/AICredits.swift", "UI/CaseDraftsSection.swift", "UI/CaseWorkflowTool.swift",
        "UI/FundFlowView.swift", "UI/ConnectionFinderView.swift", "UI/CaseMoneyStatementImportSheet.swift",
        "UI/CaseMapUnifiedTools.swift", "UI/CaseProcedureViews.swift", "UI/CaseMapChangesPanel.swift",
        "UI/CaseMapBriefPanel.swift", "UI/CaseMapPeopleTools.swift", "UI/CaseMapExportRoutes.swift",
        "UI/CaseEvidenceRequestsSection.swift", "UI/CaseMethodReviewSheet.swift", "UI/CaseMapClosingTool.swift",
        "UI/CaseHistoryReviewBlock.swift", "UI/CaseAIConflictViews.swift", "UI/CaseSliceView.swift",
        "Investigate/CaseFile/CaseMoneyModel.swift", "UI/WorkflowTemplatesView.swift", "UI/ReferenceShelfView.swift",
        "UI/DataLabView.swift", "UI/WorkCenterView.swift", "UI/TextRecognitionView.swift", "UI/SourcesView.swift",
        "UI/NotesImportView.swift", "UI/TranscriptsView.swift", "UI/Shared/SourceViewer.swift", "UI/SeeAlsoPanel.swift",
        "UI/SearchView.swift", "UI/ReportEditorView.swift", "UI/RedactionView.swift", "UI/ReceiptVerifierView.swift",
        "UI/PrivilegeLogStudioView.swift", "UI/OnlineToolsView.swift", "UI/HistoryView.swift", "UI/ForensicStudioView.swift",
        "UI/DevonthinkImportView.swift", "UI/CustomProtocolStudioView.swift", "UI/CrossDocumentMatrixView.swift",
        "UI/ChangesView.swift", "UI/CaptureView.swift", "UI/AuditView.swift", "UI/LegalProductionView.swift",
        "UI/PurchaseGate.swift", "UI/StatementDriftView.swift", "UI/CaseContradictionsSection.swift", "UI/ACHMatrixView.swift",
        "UI/InsightsView.swift", "UI/WhatIsMissingView.swift", "UI/OnlineViews.swift", "UI/AISetupViews.swift",
        "Sync/SyncSettingsView.swift", "UI/ReasoningStudioView.swift",
    ]

    @Test("The core screens build no English sentence outside the catalogue (plural endings, status literals, verbatim text, glued fragments)")
    func noEnglishBuiltOutsideTheCatalogue() throws {
        // (name, rule, also applies inside String(localized:)) — a "(s)" ending is wrong even in a catalogue key: the key
        // gets real plural forms instead.
        let rules: [(String, NSRegularExpression, Bool)] = try [
            ("plural ending chosen in code", NSRegularExpression(pattern: #"== 1 \? "(|s|es|y|ies| is| was)" : "(s|es|ies|s are|s were)"|!= 1 \? "s" : ""|> 1 \? "s" : ""|== 1 \? "[a-z]+" : "[a-z]+""#), false),
            ("status line from an English literal", NSRegularExpression(pattern: #"\b\w*(?:[Ss]tatus|[Mm]essage|[Nn]otice|[Ee]rror|[Bb]anner|[Hh]int|[Oo]utcome|[Rr]esult)\s*(?:=|\+=)\s*\(?"(?:[A-Z]|\\\(|[a-z]+ )[^"]* [^"]*""#), false),
            ("Text(verbatim:) with words", NSRegularExpression(pattern: #"Text\(verbatim:\s*"[^"]*[A-Za-z]{3}"#), false),
            ("English fragment glued with +", NSRegularExpression(pattern: #""[A-Z][a-z]+[^"]* "\s*\+|\+\s*" [a-z]+[^"]*[a-z][^"]*"|\)\s*\+\s*"\s*[·,(—]?\s*[A-Za-z]"#), false),
            ("\"(s)\" ending instead of plural forms", NSRegularExpression(pattern: #""[^"]*(?<![.\w])[a-z]+\((?:s|es|ies)\)"#), true),
        ]
        var problems: [String] = []
        for f in Self.coreScreenFiles + Self.lessUsedScreenFiles {
            let src = try String(contentsOf: L10nTestSupport.repoRoot.appendingPathComponent("Kalsmritikosh/" + f), encoding: .utf8)
            for (i, line) in src.components(separatedBy: "\n").enumerated() {
                let t = line.trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("//") || line.contains("KalsmritikoshLog") || line.contains("l10n-exempt") || line.contains("L10n.table") { continue }
                let localized = line.contains("String(localized")
                let r = NSRange(line.startIndex..., in: line)
                for (what, rx, always) in rules where (always || !localized) && rx.firstMatch(in: line, range: r) != nil {
                    problems.append("\(f):\(i + 1) \(what): \(t.prefix(120))")
                }
            }
        }
        #expect(problems.isEmpty, "\(problems.count) English strings built outside the catalogue:\n\(problems.prefix(25).joined(separator: "\n"))")
        // The messages moved into the catalogue speak the interface language.
        let de = try #require(L10n.languageBundle(.de))
        #expect(String(localized: "\(3) events exported to \("a.csv").", bundle: de) != "3 events exported to a.csv.")
        #expect(L10n.withLanguage(.de) { ContextLabel.caseHeadline(.init(title: "Delta", inScope: 1, excluded: 0)) } != "Active case: Delta")
        #expect(L10n.withLanguage(.fr) { CaseMapRulesPass.notice(count: 2, reason: "after Auto-fill") } != "2 new lines your records prove, after Auto-fill.")
        #expect(CaseMapRulesPass.notice(count: 1, reason: "after Auto-fill") == "1 new line your records prove, after Auto-fill.")
        #expect(ContextLabel.evidenceDetail(.init(title: "One", inScope: 1, excluded: 0)).hasPrefix("1 document in this case. "))
        // CS3d: one English word, two meanings — each meaning its own key and its own translation.
        let deFinding = L10n.withLanguage(.de) { ActionWords.dismissFinding }
        let deNotice = L10n.withLanguage(.de) { ActionWords.dismissNotice }
        #expect(ActionWords.dismissFinding == "Dismiss" && ActionWords.dismissNotice == "Dismiss" && deFinding != deNotice)
        #expect(L10n.withLanguage(.de) { LegalHoldsSection.releaseHoldLabel } != "Version" && LegalHoldsSection.releaseHoldLabel == "Release")
        #expect(L10n.withLanguage(.ja) { StatementDriftView.title } != "口座の変化" && StatementDriftView.title == "How an account changed")
        // The paywall's reasons are complete phrases, never "Subscribe to " + an English fragment.
        #expect(PaywallWords.subscribeTitle("add documents") == "Subscribe to add documents")
        #expect(L10n.withLanguage(.fr) { PaywallWords.subscribeTitle("add documents") } != "Subscribe to add documents")
        #expect(PaidUse.refusal("record money", sample: false, entitlement: .notStarted)?.reason.hasPrefix("A subscription is needed to record money. ") == true)
        // A notification speaks the interface language too.
        #expect(L10n.withLanguage(.ja) { CaseReminders.title } != "A case task is due today")
    }

    @Test("Each concept has its own phrases (open, resume, plural, column, alias, spoken) in every language; names and titles stay literal")
    func phrasesPerConcept() throws {
        for lang in AppLanguage.allCases {
            let b = lang == .en ? L10n.englishBundle : try #require(L10n.languageBundle(lang))
            var opens = Set<String>()
            for noun in CaseNoun.allCases {
                let phrases = [noun.openLabel(b), noun.resumeLabel(b), noun.plural(b), noun.column(b), noun.commandAliases(b), noun.spoken("X", b), noun.newLabel(b)]
                #expect(phrases.allSatisfy { !$0.isEmpty }, "\(lang) \(noun)")
                opens.insert(noun.openLabel(b))
                // Identifiers, names and quotations pass through untouched.
                #expect(noun.spoken("Harbour v Wells · CNR DLHC010012342024", b).contains("Harbour v Wells · CNR DLHC010012342024"))
                #expect(noun.addFoundName(name: "Meera Shah", b).contains("Meera Shah"))
                #expect(noun.askPrompt(example: "“without authorisation”?", b).contains("“without authorisation”?"))
                #expect(noun.personAdded(name: "Arjun Mehta", b).contains("Arjun Mehta"))
            }
            #expect(opens.count >= 7, "\(lang): the concepts are told apart (\(opens.count))")
            for p in WorkPersona.allCases {
                let w = ShellWords.for(p, bundle: b)
                #expect(w.noun == p.caseNoun && w.takesInReports == ShellWords.for(p, bundle: L10n.englishBundle).takesInReports)
                #expect(PersonaLanguage.for(p, bundle: b) == PersonaLanguage.for(p, bundle: L10n.englishBundle), "the same concept in every language")
            }
        }
        let en = ShellWords.for(.lawyer, bundle: L10n.englishBundle)
        #expect(en.openLabel == "Open matter" && en.resumeLabel == "Resume a matter" && en.casesTitle == "Matters" && en.caseColumn == "Matter")
        #expect(en.spokenRow("Harbour v Wells") == "Matter: Harbour v Wells" && en.commandAliases.contains("matters"))
        #expect(CaseNoun.matter.count(1, L10n.englishBundle) == "1 matter" && CaseNoun.matter.count(3, L10n.englishBundle) == "3 matters")
    }

    @Test("⌘K finds a screen by its translated name, its English name and an original-language acronym")
    func paletteInBothLanguages() throws {
        for lang in [AppLanguage.de, .hi, .ja, .zhHant] {
            L10n.withLanguage(lang) {
                let settings = Destination.settings.title
                #expect(PaletteCatalog.matches(query: settings).contains { $0.id == "go.settings" }, "\(lang): \(settings)")
                #expect(PaletteCatalog.matches(query: "settings").contains { $0.id == "go.settings" }, "\(lang): the English name still works")
                #expect(PaletteCatalog.matches(query: "cases").contains { $0.id == "go.cases" })
                let words = ShellWords.for(.siu, bundle: L10n.bundle)
                #expect(words.commandAliases.contains("SIU"), "\(lang): the acronym stays")
            }
        }
    }

    @Test("Reports keep their own language (English until CS5) whatever the interface's; the screens follow the interface")
    func reportsKeepTheirLanguage() {
        let screen = L10n.withLanguage(.fr) { PersonaLanguage.for(.lawyer).findingsHeading }
        let report = L10n.withLanguage(.fr) { PersonaLanguage.for(.lawyer, bundle: L10n.englishBundle).findingsHeading }
        #expect(report == "Issues and findings" && screen != report)
        #expect(L10n.withLanguage(.fr) { WorkPersona.lawyer.reportName(L10n.englishBundle) } == "Matter report")
    }
}

// MARK: - Resolution is language-independent

@Suite("CS3 — with each of the 11 locales active, jobs, gates and case contexts resolve to the same stable results", .serialized)
@MainActor
struct LocaleIndependentResolutionTests {

    @Test("Every Work Center job (every revision) resolves to the same operation IDs, fields, choice IDs, gates and destinations in all 11 interface languages")
    func workCenterJobs() throws {
        var english: [String: String] = [:]
        for (jobID, spec) in WCJobDefinitions.byJobID {
            for rev in spec.revisions.map(\.revision) {
                english["\(jobID)#\(rev)"] = WCTestSupport.signature(try #require(WCJobDefinitions.resolve(spec, revision: rev, text: .english)))
            }
        }
        #expect(english.count >= 184)
        for lang in AppLanguage.allCases {
            try L10n.withLanguage(lang) {
                for (jobID, spec) in WCJobDefinitions.byJobID {
                    for rev in spec.revisions.map(\.revision) {
                        let live = try #require(WCJobDefinitions.resolve(spec, revision: rev, text: .bundle))
                        #expect(WCTestSupport.signature(live) == english["\(jobID)#\(rev)"], "\(jobID) r\(rev) [\(lang.rawValue)]")
                    }
                }
            }
        }
    }

    @Test("Gates open on stored values in every language; the displayed word never opens one")
    func gatesEveryLanguage() throws {
        var checked = 0
        for lang in AppLanguage.allCases {
            try L10n.withLanguage(lang) {
                for (_, spec) in WCJobDefinitions.byJobID {
                    let def = try #require(WCJobDefinitions.resolve(spec, revision: spec.currentRevision, text: .bundle))
                    for op in def.operations {
                        for f in op.fields where f.kind == .choice && f.mustEqual != nil {
                            let want = try #require(f.mustEqual)
                            #expect(WCFieldValidation.unsatisfiedAssertions([f], values: [f.key: want]).isEmpty, "\(lang) \(f.key)")
                            if let other = f.choices.first(where: { $0.id != want }) {
                                #expect(!WCFieldValidation.unsatisfiedAssertions([f], values: [f.key: other.id]).isEmpty)
                            }
                            checked += 1
                        }
                        for gate in op.gates {
                            guard case .fieldEquals(let seq, let key, let value) = gate.rule else { continue }
                            let gated = WCOperation(seq: op.seq, key: op.key, title: op.title, hint: op.hint, postsDocType: nil, gates: [gate])
                            #expect(WCGatePolicy.lockedReasons(gated, state: .init(confirmed: [], fieldValues: [seq: [key: value]])).isEmpty)
                            #expect(!WCGatePolicy.lockedReasons(gated, state: .init(confirmed: [], fieldValues: [seq: [key: "⟦\(value)⟧"]])).isEmpty)
                            checked += 1
                        }
                    }
                }
            }
        }
        #expect(checked >= 10 * 11, "the ten gated choices and gates of the current revisions, in each of the 11 languages (\(checked))")
    }

    @Test("An Indian court-linked matter and an England-and-Wales investigation resolve to the same stored context in every language; only the words differ")
    func caseContextsEveryLanguage() async throws {
        let r = try await CaseContextTests.rig()
        let a = try await r.cases.createCase(workspaceID: r.workspaceID, title: "Harbour v Wells", context: CaseContextTests.contextA, actor: "Ada", at: Date())
        let b = try await r.cases.createCase(workspaceID: r.workspaceID, title: "Night-shift complaint", context: CaseContextTests.contextB, actor: "Ada", at: Date())
        func stable(_ c: CaseProfessionalContext) -> String {
            "\(c.revision)|\(c.personaID ?? "-")|\(c.assignmentID ?? "-")|\(c.country)|\(c.jurisdictions.map { "\($0.id):\($0.kind):\($0.secondary)" })|\(c.packID ?? "general")|\(c.isGeneralWorkflow)"
        }
        let baseA = stable(try #require(try await r.contexts.resolve(caseID: a.id).context))
        let baseB = stable(try #require(try await r.contexts.resolve(caseID: b.id).context))
        var summaries = Set<String>()
        for lang in AppLanguage.allCases {
            try await L10n.withLanguage(lang) {
                let ca = try #require(try await r.contexts.resolve(caseID: a.id).context)
                let cb = try #require(try await r.contexts.resolve(caseID: b.id).context)
                #expect(stable(ca) == baseA && stable(cb) == baseB, "\(lang)")
                #expect(ca.persona == .lawyer && cb.persona == .compliance)
                #expect(ca.summary.contains("IN-DL") && ca.summary.contains("High Court of Delhi"), "identifiers and names stay literal: \(ca.summary)")
                summaries.insert(ca.summary)
                // The catalogue of assignments and what each asks for are the same IDs in every language.
                #expect(CaseAssignmentCatalog.all.map(\.id) == CaseAssignmentCatalog.all.map(\.id) && CaseAssignmentCatalog.defaultID(forPersona: "lawyer") == "lawyer.litigation")
                #expect(CaseAssignmentCatalog.type("lawyer.litigation")?.asksFor == "forum")
                let d = InterfaceLanguageTests.suite()
                WorkProfile.choose(persona: .siu, subject: nil, d)
                let p = CaseContextProposal.forNewWork(persona: nil, d)
                #expect(p.personaID == "siu" && p.assignmentID == "siu.referralTriage" && p.country == CaseCountry.unspecified)
            }
        }
        #expect(summaries.count >= 10, "the summary speaks each language (\(summaries.count) different)")
        try? FileManager.default.removeItem(at: r.url)
    }
}
