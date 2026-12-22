//
//  InterfaceLanguage.swift
//  Kalsmritikosh
//
//  CS3 (owner instructions 2026-12-10, Language and Country §1–§2; Deep Engineering §3): the interface language.
//
//  • Eleven selectable interface variants ship together (SHIP_DECISIONS 2026-12-10), each shown by its native name, plus
//    "Same as this Mac" (the system's own order of preferred languages).
//  • The choice belongs to the person (user level), never to a case and never to the working country: a person in India
//    working in French on an England-and-Wales matter gets French controls and the matter's own procedure.
//  • It is stored the standard way — `AppleLanguages` in the app's own preferences domain — so Foundation, SwiftUI and
//    AppKit (menus, alerts, the Open panel) all follow it. macOS reads that value when the app starts, so a change applies
//    after a relaunch; the chooser says so and offers "Relaunch now". (Re-rendering only part of the window live would mix
//    two languages on one screen — AppKit menus and text computed in models would stay in the old one.)
//  • A separate export language preference is stored for CS5 (a particular export owns its language); nothing reads it yet.
//  • Off-screen renders and tests can speak a language without touching preferences: `L10n.withLanguage(_:)` points every
//    `L10n.bundle` lookup at that language's compiled strings, task-locally. The app never sets it.
//

import Foundation
import os

/// One of the eleven interface variants. The raw value is the localization identifier used by the string catalogues, the
/// `.lproj` folders and `AppleLanguages`.
public nonisolated enum AppLanguage: String, CaseIterable, Sendable, Identifiable, Codable {
    case en, de, es, fr, hi, it, ja, ko
    case ptBR = "pt-BR"
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"

    public var id: String { rawValue }

    /// The language's own name for itself — never translated, so a person can always find their language.
    public var nativeName: String {
        switch self {
        case .en: return "English"
        case .de: return "Deutsch"
        case .es: return "Español"
        case .fr: return "Français"
        case .hi: return "हिन्दी"
        case .it: return "Italiano"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .ptBR: return "Português (Brasil)"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        }
    }

    /// The name in English (documentation, logs and the coverage list).
    public var englishName: String {
        switch self {
        case .en: return "English"
        case .de: return "German"
        case .es: return "Spanish"
        case .fr: return "French"
        case .hi: return "Hindi"
        case .it: return "Italian"
        case .ja: return "Japanese"
        case .ko: return "Korean"
        case .ptBR: return "Brazilian Portuguese"
        case .zhHans: return "Simplified Chinese"
        case .zhHant: return "Traditional Chinese"
        }
    }

    public var locale: Locale { Locale(identifier: rawValue) }

    /// The interface variants offered in this release: all eleven when `InterfaceLanguage.otherLanguagesOn`, otherwise
    /// English alone (owner 2026-12-22). Every chooser and report-language picker lists these.
    public static var offered: [AppLanguage] { InterfaceLanguage.otherLanguagesOn ? allCases : [.en] }

    /// The interface variant a system language identifier resolves to ("de-CH" → German, "zh-Hant-HK" → Traditional
    /// Chinese, "pt-PT" → none: only Brazilian Portuguese is offered), using Foundation's own matching.
    public static func matching(_ identifier: String) -> AppLanguage? {
        if let exact = AppLanguage(rawValue: identifier) { return exact }
        let best = Bundle.preferredLocalizations(from: allCases.map(\.rawValue), forPreferences: [identifier]).first
        guard let best, let lang = AppLanguage(rawValue: best) else { return nil }
        // preferredLocalizations falls back to the first entry when nothing matches; accept only a real language match.
        let wanted = Locale(identifier: identifier).language
        let offered = lang.locale.language
        guard wanted.languageCode == offered.languageCode else { return nil }
        if lang == .ptBR, let region = wanted.region, region.identifier != "BR" { return nil }
        return lang
    }
}

/// The person's interface language (user level).
public nonisolated enum InterfaceLanguage {
    /// Owner 2026-12-22: "let go for english only for this release … dont remove them, just off them so in future we can on
    /// them". OFF: the app (Mac, iPhone, iPad) shows English whatever the device's language, the language chooser is
    /// hidden and report pickers offer English; the ten translations stay in the catalogues, kept complete, untouched.
    /// Turning this on restores the eleven-language interface of 2026-12-10 exactly (a release decision, not a setting).
    public static let otherLanguagesOn = false

    /// Set by `applyReleaseLanguage` when it forced English, so turning the languages on later releases only what it set.
    static let forcedEnglishKey = "kalsmritikosh.interface.englishForcedByRelease"

    /// Called first thing at launch (before any text is looked up): with the other languages off, the app's own
    /// `AppleLanguages` is English, so Foundation, SwiftUI and AppKit all speak English; turned on again, an English that
    /// this switch forced is released (a person's own earlier choice is left as it was).
    public static func applyReleaseLanguage(_ d: UserDefaults = .standard) {
        if otherLanguagesOn {
            guard d.bool(forKey: forcedEnglishKey) else { return }
            d.removeObject(forKey: appleLanguagesKey)
            d.removeObject(forKey: forcedEnglishKey)
            return
        }
        guard d.bool(forKey: forcedEnglishKey) == false || d.stringArray(forKey: appleLanguagesKey) != ["en"] else { return }
        d.set(["en"], forKey: appleLanguagesKey)
        d.set(true, forKey: forcedEnglishKey)
        KalsmritikoshLog.app.notice("Interface language: English only in this release (other languages off)")
    }

    /// The app's own record of the choice: an `AppLanguage` raw value, or `system`. `AppleLanguages` is the mechanism;
    /// this key is the record (in a test host's injected store `AppleLanguages` is also visible from the global domain,
    /// so it cannot tell "not chosen" apart).
    public static let choiceKey = "kalsmritikosh.interface.language"
    public static let systemChoice = "system"
    /// The standard per-app language override, read by macOS when the app starts.
    public static let appleLanguagesKey = "AppleLanguages"
    /// CS5 — the person's preferred language for exports: the default the output dialog proposes (CaseIssuanceDefaults).
    public static let exportLanguageKey = "kalsmritikosh.export.language"

    /// The chosen interface language; nil = "Same as this Mac".
    public static func chosen(_ d: UserDefaults = AppDefaults.store) -> AppLanguage? {
        guard let raw = d.string(forKey: choiceKey), raw != systemChoice else { return nil }
        return AppLanguage(rawValue: raw)
    }

    /// Record the choice and set the app's `AppleLanguages` (removed for "Same as this Mac"). Takes effect at the next
    /// launch. Returns true when the language the app will start in differs from the one it runs in now.
    @discardableResult
    public static func choose(_ language: AppLanguage?, _ d: UserDefaults = AppDefaults.store) -> Bool {
        if let language {
            d.set(language.rawValue, forKey: choiceKey)
            d.set([language.rawValue], forKey: appleLanguagesKey)
        } else {
            d.set(systemChoice, forKey: choiceKey)
            d.removeObject(forKey: appleLanguagesKey)
        }
        KalsmritikoshLog.app.info("Interface language chosen: \(language?.rawValue ?? systemChoice, privacy: .public) (applies after relaunch)")
        return needsRelaunch(d)
    }

    /// The language the interface shows now (the bundle's resolved localization).
    public static var running: AppLanguage {
        guard otherLanguagesOn else { return .en }
        return Bundle.main.preferredLocalizations.first.flatMap(AppLanguage.matching) ?? .en
    }

    /// The language the app will start in next time.
    /// `languagesOn`: the release switch (a test of the kept eleven-language machinery passes true).
    public static func atNextLaunch(_ d: UserDefaults = AppDefaults.store, system: [String] = systemLanguages,
                                    languagesOn: Bool = otherLanguagesOn) -> AppLanguage {
        guard languagesOn else { return .en }
        return chosen(d) ?? systemResolved(system)
    }

    /// The variant "Same as this Mac" gives: the first of the Mac's preferred languages the app offers, else English.
    public static func systemResolved(_ system: [String] = systemLanguages) -> AppLanguage {
        for id in system { if let lang = AppLanguage.matching(id) { return lang } }
        return .en
    }

    /// This Mac's own order of preferred languages (the global setting, not this app's override).
    public static var systemLanguages: [String] {
        (UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?[appleLanguagesKey] as? [String]) ?? Locale.preferredLanguages
    }

    /// True when a relaunch would change the interface language.
    public static func needsRelaunch(_ d: UserDefaults = AppDefaults.store) -> Bool { atNextLaunch(d) != running }

    // MARK: CS5 — export language (the output dialog's default)

    /// The person's preferred export language; nil = the same as the interface. A particular export records its own.
    /// `offered`: the languages this release offers (a test of the kept machinery passes all eleven).
    public static func exportLanguage(_ d: UserDefaults = AppDefaults.store, offered: [AppLanguage] = AppLanguage.offered) -> AppLanguage? {
        d.string(forKey: exportLanguageKey).flatMap(AppLanguage.init(rawValue:)).flatMap { offered.contains($0) ? $0 : nil }
    }

    public static func setExportLanguage(_ language: AppLanguage?, _ d: UserDefaults = AppDefaults.store) {
        if let language { d.set(language.rawValue, forKey: exportLanguageKey) } else { d.removeObject(forKey: exportLanguageKey) }
    }
}

/// Where display text is looked up. In the app this is the main bundle, which follows the interface language. Renders and
/// tests may speak another language for a moment (`withLanguage`) without touching any preference.
public nonisolated enum L10n {
    /// The language an off-screen render or test asked for (nil in the app). Task-local, so a render or test in one task
    /// never changes the words another task reads.
    @TaskLocal public static var overrideLanguage: AppLanguage?

    /// The bundle every `String(localized:…, bundle: L10n.bundle)` and table lookup reads.
    public static var bundle: Bundle {
        guard let lang = overrideLanguage else { return InterfaceLanguage.otherLanguagesOn ? .main : englishBundle }
        return languageBundle(lang) ?? .main
    }

    /// The compiled strings of one language (`<lang>.lproj` inside the app), when the build has them.
    public static func languageBundle(_ lang: AppLanguage) -> Bundle? {
        let candidates = [lang.rawValue, lang.rawValue.lowercased(), lang.rawValue.replacingOccurrences(of: "-", with: "_")]
        for name in candidates {
            if let path = Bundle.main.path(forResource: name, ofType: "lproj"), let b = Bundle(path: path) { return b }
        }
        return nil
    }

    /// The source language's words, whatever the interface language: the English help personalisation and anything
    /// whose English text is itself the record. A bundle with no translated strings returns every English default.
    public static let englishBundle: Bundle = {
        if let en = languageBundle(.en) { return en }
        // No en.lproj in this build: an empty directory bundle answers every lookup with its English default.
        return Bundle(url: FileManager.default.temporaryDirectory) ?? .main
    }()

    /// The locale the current lookups speak (formatting of numbers, dates and plurals follows it).
    public static var locale: Locale { overrideLanguage?.locale ?? .current }

    /// Run `body` with every lookup in `lang` (renders and tests only).
    public static func withLanguage<T>(_ lang: AppLanguage?, _ body: () throws -> T) rethrows -> T {
        try $overrideLanguage.withValue(lang, operation: body)
    }

    public static func withLanguage<T>(_ lang: AppLanguage?, _ body: () async throws -> T) async rethrows -> T {
        try await $overrideLanguage.withValue(lang, operation: body)
    }

    /// One string from a table by key, with its English default (tables whose keys are built from stable IDs at runtime:
    /// `WorkCenterJobs`, `CaseContext`). An empty default stays empty.
    public static func table(_ table: String, _ key: String, _ english: String) -> String {
        guard !english.isEmpty else { return english }
        return bundle.localizedString(forKey: key, value: english, table: table)
    }
}
