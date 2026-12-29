//
//  LegalNoticeTranslationTests.swift
//  KalsmritikoshTests
//
//  Owner 2026-12-12: the legal notices and App Store purchase terms in the ten interface languages — machine translations
//  that say the English text governs. The English constants stay the record and the notices version does not change.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Legal notices in the interface language — machine translations, English governs (owner 2026-12-12)")
struct LegalNoticeTranslationTests {
    private static let english: [String: String] = [
        "accuracyStatement": LegalNotice.accuracyStatement,
        "aiOutputStatement": LegalNotice.aiOutputStatement,
        "privacyStatement": LegalNotice.privacyStatement,
        "termsStatement": LegalNotice.termsStatement,
        "noRelationshipStatement": LegalNotice.noRelationshipStatement,
        "sopStatement": LegalNotice.sopStatement,
        "liabilityStatement": LegalNotice.liabilityStatement,
        "responsibilityStatement": LegalNotice.responsibilityStatement,
        "subscriptionStatement": LegalNotice.subscriptionStatement,
        "changesStatement": LegalNotice.changesStatement,
        "thirdPartyStatement": LegalNotice.thirdPartyStatement,
    ]

    @Test("In English the catalogue's text is exactly the LegalNotice constant (a changed notice is a changed source key)")
    func englishEqualsTheRecord() {
        let sections = L10n.withLanguage(.en) { LegalNoticeText.sections() }
        #expect(sections.count == Self.english.count)
        for s in sections {
            #expect(s.body == Self.english[s.id].map(PlatformWording.device), Comment(rawValue: s.id))   // iPhone/iPad: "this device"
        }
        #expect(L10n.withLanguage(.en) { LegalNoticeText.headline() } == LegalNotice.disclaimerHeadline)
        #expect(L10n.withLanguage(.en) { LegalNoticeText.isTranslated } == false)
        #expect(L10n.withLanguage(.en) { LegalNoticeText.termsPageURL()?.lastPathComponent } == "terms.html")
    }

    @Test("Every other language shows every notice translated, says it is a machine translation, and links its own terms page")
    func everyLanguageTranslated() {
        let englishTitles = Set(LegalNoticeText.sections(inEnglish: true).map(\.title))
        for lang in AppLanguage.allCases where lang != .en {
            L10n.withLanguage(lang) {
                #expect(LegalNoticeText.isTranslated, Comment(rawValue: lang.rawValue))
                for s in LegalNoticeText.sections() {
                    #expect(s.body != Self.english[s.id], Comment(rawValue: "\(lang.rawValue) \(s.id)"))
                    #expect(!englishTitles.contains(s.title) || s.title == "AI Pro", Comment(rawValue: "\(lang.rawValue) \(s.title)"))
                }
                #expect(LegalNoticeText.headline() != LegalNotice.disclaimerHeadline, Comment(rawValue: lang.rawValue))
                let note = LegalNoticeText.machineTranslationNote()
                #expect(!note.isEmpty && !note.hasPrefix("These notices are a machine translation"), Comment(rawValue: lang.rawValue))
                #expect(LegalNoticeText.showEnglishLabel() != "Show the English text (governs)", Comment(rawValue: lang.rawValue))
                #expect(LegalNoticeText.termsPageURL()?.lastPathComponent == "terms-\(lang.rawValue).html")
            }
        }
    }

    @Test("Asked for English inside a translated interface, the governing English text is shown; the notices version is unchanged")
    func englishOnRequest() {
        let sections = L10n.withLanguage(.de) { LegalNoticeText.sections(inEnglish: true) }
        for s in sections { #expect(s.body == Self.english[s.id], Comment(rawValue: s.id)) }
        #expect(L10n.withLanguage(.de) { LegalNoticeText.headline(inEnglish: true) } == LegalNotice.disclaimerHeadline)
        #expect(LegalNotice.termsVersion == "1.17 (2026-12-24)")
    }

    @Test("Plan amounts and names survive translation of the payment terms")
    func paymentTermsKeepFigures() {
        for lang in AppLanguage.allCases where lang != .en {
            let body = L10n.withLanguage(lang) { LegalNoticeText.body("subscriptionStatement", LegalNotice.subscriptionStatement) }
            #expect(body.contains("US$0.01") || body.contains("0,01 US$") || body.contains("0,01"), Comment(rawValue: lang.rawValue))
            #expect(body.contains("App Store"), Comment(rawValue: lang.rawValue))
        }
    }
}
