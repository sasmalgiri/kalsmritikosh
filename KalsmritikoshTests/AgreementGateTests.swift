//
//  AgreementGateTests.swift
//  KalsmritikoshTests
//
//  Owner 2026-12-24 — the agreement asked before the app is used: given once per terms version, recorded with its time,
//  asked again when the terms change; the iPhone/iPad app asks the same; the terms page says how it is given.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Agreement at first launch: the Terms of Use and the Privacy Policy agreed to before use")
struct AgreementGateTests {
    static func scratch() -> UserDefaults {
        let name = "agreement-test-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    @Test("Not agreed: asked. Agreed: the version and the time are kept, and it is not asked again")
    func agreeOnce() throws {
        let d = Self.scratch()
        #expect(AgreementGate.mustAsk(d, arguments: ["app"]))
        #expect(AgreementGate.acceptedAt(d) == nil)
        let at = try #require(ISO8601DateFormatter().date(from: "2026-12-24T10:00:00Z"))
        AgreementGate.accept(d, at: at)
        #expect(!AgreementGate.mustAsk(d, arguments: ["app"]))
        #expect(d.string(forKey: AgreementGate.versionKey) == LegalNotice.termsVersion)
        #expect(AgreementGate.acceptedAt(d) == at)
        #expect(AgreementGate.acceptedEarlierVersion(d) == nil)
    }

    @Test("A new terms version asks again, and the screen names the version agreed to before")
    func newVersionAsksAgain() {
        let d = Self.scratch()
        d.set("1.16 (2026-12-12)", forKey: AgreementGate.versionKey)
        #expect(AgreementGate.mustAsk(d, arguments: ["app"]))
        #expect(AgreementGate.acceptedEarlierVersion(d) == "1.16 (2026-12-12)")
        #expect(AgreementGate.acceptedAt(d) == nil, "an agreement to an earlier version is not shown as the current one")
    }

    @Test("Only the DEBUG automated walks skip it, and they can ask for it")
    func walksSkip() {
        let d = Self.scratch()
        #expect(!AgreementGate.mustAsk(d, arguments: ["app", "--ui-test", "--acceptance-case"]))
        #expect(AgreementGate.mustAsk(d, arguments: ["app", "--ui-test", "--ui-show-agreement"]))
        #expect(AgreementGate.mustAsk(d, arguments: ["app", "--acceptance-case"]), "no other argument skips it")
    }

    @Test("The points say what the terms say: no advice, AI can be wrong, measured accuracy, your data duty, human review, 18+, as is")
    func pointsCoverTheTerms() {
        let all = AgreementGate.points.joined(separator: " ")
        for phrase in ["not legal, financial, medical or other professional advice", "can be incomplete or wrong",
                       "92–95 %", "graded by an AI, not a person", "not fully checked", "lawful basis", "GDPR", "DPDP",
                       "qualified person must review it first", "18 or older", "“as is”", "keeps no content"] {
            #expect(all.contains(phrase), Comment(rawValue: phrase))
        }
        #expect(AgreementGate.checkbox == "I have read and agree to the Terms of Use and the Privacy Policy")
    }

    @Test("The iPhone/iPad app asks the same agreement at the same version; the terms page and policy describe it")
    func phoneAndPagesInStep() throws {
        let viewer = try String(contentsOf: Self.repo.appendingPathComponent("KalsmritikoshViewer/ViewerAgreement.swift"), encoding: .utf8)
        #expect(viewer.contains("static let version = \"\(LegalNotice.termsVersion)\""), "the phone asks for the Mac's terms version")
        #expect(viewer.contains("static let checkbox = \"\(AgreementGate.checkbox)\""))
        // The points about advice, data duty, human review and age are word for word the Mac's (the phone has no AI).
        for i in [0, 2, 5] {
            #expect(viewer.contains(AgreementGate.points[i]), Comment(rawValue: "point \(i + 1)"))
        }
        let app = try String(contentsOf: Self.repo.appendingPathComponent("KalsmritikoshViewer/KalsmritikoshViewerApp.swift"), encoding: .utf8)
        #expect(app.contains("ViewerAgreementGated { RootView() }"))
        let mac = try String(contentsOf: Self.repo.appendingPathComponent("Kalsmritikosh/KalsmritikoshApp.swift"), encoding: .utf8)
        #expect(mac.contains("AgreementGated { RootView() }"))

        let terms = try String(contentsOf: Self.repo.appendingPathComponent("docs/terms.html"), encoding: .utf8)
        #expect(terms.contains("version 1.17"))
        #expect(terms.contains("I have read and agree to the Terms of Use and the Privacy Policy"))
        #expect(terms.contains("Measured accuracy") && terms.contains("92–95 %"))
        #expect(terms.contains("Nothing in these terms limits or\n  excludes liability that the law does not allow"))
        let privacy = try String(contentsOf: Self.repo.appendingPathComponent("docs/privacy.html"), encoding: .utf8)
        #expect(privacy.contains("they are not sent to us"))
    }
}
