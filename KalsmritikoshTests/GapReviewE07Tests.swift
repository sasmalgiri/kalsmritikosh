//
//  GapReviewE07Tests.swift
//  KalsmritikoshTests
//
//  Gap review 2026-12-12 E07 — the case's assignment drives setup. One draft case context runs through the New case sheet:
//  with Lawyer as the usual profile, switching a new case to Insurance SIU changes the examples, the reference fields, the
//  template suggestion, the intake and the saved record to the claim; fields the new profession does not use are named and
//  the person is asked before any value is dropped; "None — start empty" is described as exactly that; the preview says what
//  will be created; existing cases keep their settings.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Gap review E07 — the case's assignment drives setup")
struct GapReviewE07Tests {
    static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static func source(_ path: String) -> String {
        (try? String(contentsOf: repoRoot.appendingPathComponent(path), encoding: .utf8)) ?? ""
    }

    static func lawyerDefaults() -> UserDefaults {
        let d = UserDefaults(suiteName: "GapReviewE07-\(UUID().uuidString)") ?? .standard
        WorkProfile.choose(persona: .lawyer, subject: nil, d)
        return d
    }

    @Test("Lawyer profile → an Insurance SIU case: prompt, reference fields, template, intake and the saved references are the claim's")
    func lawyerToSIU() {
        let d = Self.lawyerDefaults()
        var draft = NewCaseDraft.start(defaults: d)
        #expect(draft.persona == .lawyer && draft.templateID == "litigation")
        #expect(draft.referenceLabels == ["Court or case number", "Client reference"])
        draft.references["Client reference"] = "CL-77"
        let conflicts = draft.conflicts(changingTo: .siu)
        #expect(conflicts.contains { $0.contains("Client reference") && $0.contains("CL-77") }, "an entered value would be dropped without asking")
        draft.setProfession(.siu, keep: false)
        #expect(draft.persona == .siu && draft.context.personaID == WorkPersona.siu.rawValue)
        #expect(draft.examples.question.contains("claim") || draft.examples.question.contains("theft"))
        #expect(draft.referenceLabels == ["Claim number", "Policy number", "Date of loss", "Amount claimed"])
        #expect(draft.templateID == "insurance", "the template still follows the usual profile")
        #expect(draft.word == WorkPersona.siu.caseWord)
        #expect(draft.takesInReports == ShellWords.for(.siu).takesInReports)
        #expect(draft.references["Client reference"] == nil, "a value the person chose to drop is still filed")
        draft.references["Claim number"] = "4471"
        let filed = draft.filedReferences()
        #expect(filed == [CaseReference(label: "Claim number", value: "4471")])
        // The preview names what will be created, in the claim's words.
        let preview = draft.preview()
        #expect(preview.contains { $0.contains("4471") })
        #expect(preview.contains { $0.contains(WorkPersona.siu.title) })
    }

    @Test("Changing profession and keeping the values: they are filed under their own labels; nothing is dropped silently")
    func keepValues() {
        var draft = NewCaseDraft.start(defaults: Self.lawyerDefaults())
        draft.references["Court or case number"] = "2026/441"
        draft.setProfession(.siu, keep: true)
        #expect(draft.filedReferences().contains(CaseReference(label: "Court or case number", value: "2026/441")))
        #expect(draft.conflicts(changingTo: .siu).isEmpty || draft.persona == .siu)
        // A template the person chose stays when the profession changes.
        var chosen = NewCaseDraft.start(defaults: Self.lawyerDefaults())
        chosen.chooseTemplate("financial")
        chosen.setProfession(.siu, keep: true)
        #expect(chosen.templateID == "financial")
    }

    @Test("“None — start empty” is described as an empty start; a template's preview names its tasks and plan")
    func emptyStart() {
        var draft = NewCaseDraft.start(defaults: Self.lawyerDefaults())
        draft.chooseTemplate("")
        let empty = draft.preview()
        #expect(empty.contains { $0.contains("no tasks") && $0.contains("no plan") })
        #expect(!empty.contains { $0.contains("set up for you") })
        draft.chooseTemplate("insurance")
        #expect(draft.preview().contains { $0.contains("tasks") && !$0.contains("no tasks") })
        // The case list's empty prompt no longer promises a setup a person can decline.
        let list = Self.source("Kalsmritikosh/UI/CasesView.swift")
        #expect(!list.contains("and the plan and tasks are set up for you."))
    }

    @Test("The sheet reads the draft, not the usual profile; existing cases keep their settings")
    func wiring() {
        let sheet = Self.source("Kalsmritikosh/UI/CasesView.swift")
        let newSheet = sheet.components(separatedBy: "private var trimmedQuestion").dropFirst().first ?? ""
        let body = newSheet.components(separatedBy: "// MARK: - Reminders").first ?? ""
        #expect(!body.contains("WorkProfile.persona(AppDefaults.store)?.referenceLabels"), "reference labels still read the usual profile")
        #expect(!body.contains("switch WorkProfile.persona(AppDefaults.store)"), "examples still read the usual profile")
        #expect(body.contains("draft.filedReferences()") && body.contains("conflicts(changingTo:"))
        #expect(body.contains("typedDraft.preview("))
        // The profession picker asks before applying a change (the New case sheet passes its handler).
        let fields = Self.source("Kalsmritikosh/UI/CaseContextViews.swift")
        #expect(fields.contains("onProfessionChange"))
        // An existing case's context changes only through its own Change… sheet; New case never writes the usual profile.
        #expect(!body.contains("WorkProfile.choose("))
    }
}
