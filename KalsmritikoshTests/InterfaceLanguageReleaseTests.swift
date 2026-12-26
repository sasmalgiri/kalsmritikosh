//
//  InterfaceLanguageReleaseTests.swift
//  KalsmritikoshTests
//
//  Owner 2026-12-22: "let go for english only for this release … dont remove them, just off them so in future we can on
//  them". With `InterfaceLanguage.otherLanguagesOn` off the app speaks English on every device, offers only English, hides
//  the chooser — and the ten translations stay in the catalogues, complete, reachable again by turning the switch on.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("English only in this release; the other languages kept, off", .serialized)
struct InterfaceLanguageReleaseTests {

    @Test("Off: English running and at the next launch, English the only offer, the English bundle; the help topic says so")
    func englishOnlyRelease() {
        #expect(!InterfaceLanguage.otherLanguagesOn)
        #expect(AppLanguage.offered == [.en])
        #expect(InterfaceLanguage.running == .en)
        #expect(InterfaceLanguage.atNextLaunch() == .en)
        #expect(L10n.bundle == L10n.englishBundle)
        let topic = HelpRegistry.interfaceLanguageTopic
        #expect(topic.summary.contains("English only") && topic.controls.isEmpty)
        #expect(topic.notes.contains { $0.contains("Hindi speech is written in Latin letters") })
    }

    @Test("Kept, not removed: a translation is still there for every language when asked for")
    func translationsKept() {
        for lang in AppLanguage.allCases where lang != .en {
            #expect(L10n.languageBundle(lang) != nil, "\(lang.rawValue).lproj is still built")
        }
        let german = L10n.withLanguage(.de) { String(localized: "Check every machine reading", bundle: L10n.bundle) }
        #expect(german == "Jede maschinelle Lesung prüfen")
    }

    @Test("Launch: English is set for the app (and marked as set by the release), once")
    func launchSetsEnglish() throws {
        let suite = "a8-english-only-\(UUID().uuidString)"
        let d = try #require(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        InterfaceLanguage.applyReleaseLanguage(d)
        #expect(d.stringArray(forKey: InterfaceLanguage.appleLanguagesKey) == ["en"])
        #expect(d.bool(forKey: InterfaceLanguage.forcedEnglishKey))
    }
}
