//
//  CaseMapDrawStoryTests.swift
//  KalsmritikoshTests
//
//  Map story P5 (docs/MAP_STORY_DESIGN_2026-12-09.md, "### P5"): "Draw the story" — the rules pass with AI off, and the AI's
//  link proposals (from the scripted reader of SmartMapS10Tests: no network, no key, no model) drawn as suggestions: violet,
//  dashed, a sparkle, the passages the case's verifier found; a model hypothesis only on request. Accept turns the line solid in
//  its kind's colour with the same passage; Reject removes it and it is not proposed again unchanged. The rules pass after
//  Auto-fill and after documents are added is asked for on the map's bus, deterministic.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Map story P5 — Draw the story (rules, and the AI's suggestions on the map)", .serialized)
struct CaseMapDrawStoryTests {

    static let quote = "A second transfer of ₹10,000 followed on 9 March 2026"

    /// The S10 case (a bank statement, an invoice, one open question) with the scripted reader proposing two links: a cited
    /// "supports" (statement → question) and an uncited "derivedFrom" (a model hypothesis).
    static func rig(identityOn: Bool = true) async throws -> S10Rig {
        try await S10Rig.make(identityOn: identityOn) { _, _ in
            s10Reply(proposals: [
                ["kind": "link", "type": "supports", "from": "doc:1", "to": "allegation:QKEY", "reason": "Two transfers against one invoice",
                 "citations": [["document": 1, "quote": quote]], "uncertainty": "medium"],
                ["kind": "link", "type": "derivedFrom", "from": "doc:2", "to": "doc:1", "reason": "Perhaps the statement pays the invoice"],
            ])
        }
    }

    /// The scripted reply with the question's real key.
    static func arm(_ r: S10Rig) {
        let q = r.qKey
        r.script.reply = { _, _ in
            s10Reply(proposals: [
                ["kind": "link", "type": "supports", "from": "doc:1", "to": q, "reason": "Two transfers against one invoice",
                 "citations": [["document": 1, "quote": quote]], "uncertainty": "medium"],
                ["kind": "link", "type": "derivedFrom", "from": "doc:2", "to": "doc:1", "reason": "Perhaps the statement pays the invoice"],
            ])
        }
    }

    static func model(_ r: S10Rig) async throws -> (CaseMapWorkspaceModel, CaseMapService) {
        let defaults = try #require(UserDefaults(suiteName: "map-p5-\(UUID().uuidString)"))
        let model = CaseMapWorkspaceModel(caseID: r.caseID, workspace: CaseWorkspaceHolder(caseID: r.caseID, defaults: defaults))
        model.startOnOverview()
        model.ai = r.ai
        let service = CaseMapService(sources: caseMapSources(r.f))
        await model.refresh(service)
        return (model, service)
    }

    @Test("P5 acceptance: with AI off, Draw the story draws the records' lines and says AI is off; nothing is sent")
    func aiOff() async throws {
        let r = try await Self.rig(identityOn: false)
        let (model, service) = try await Self.model(r)
        let before = Set(try #require(model.projection).links.map(\.id))
        let outcome = await CaseMapDrawStory.runAI(r.ai, caseID: r.caseID, focus: [], actor: "Ada")
        guard case .off = outcome else { Issue.record("AI should be off: \(outcome)"); return }
        await model.refresh(service)
        let p = try #require(model.projection)
        let s = CaseMapDrawStory.summary(p, before: before, ai: outcome)
        #expect(s.lines.contains { $0.hasPrefix(CaseMapDrawStory.aiOffLine) })
        #expect(s.lines.first?.hasPrefix("From your records: \(s.recordLines) line") == true && s.recordLines >= 1, "the question belongs to the case")
        #expect(s.suggested == 0 && r.script.sends.isEmpty, "nothing was sent")
        #expect(!p.links.contains { CaseMapStyle.isSuggestion($0) })
    }

    @Test("P5 acceptance: the AI's proposals appear violet and dashed with a sparkle, citing the verified passage; a hypothesis only on request")
    func suggestionsDrawn() async throws {
        let r = try await Self.rig()
        Self.arm(r)
        let (model, service) = try await Self.model(r)
        let p0 = try #require(model.projection)
        let before = Set(p0.links.map(\.id))
        let outcome = await CaseMapDrawStory.runAI(r.ai, caseID: r.caseID, focus: CaseMapDrawStory.focus(p0), actor: "Ada")
        guard case .ran(let n, _) = outcome else { Issue.record("the assistant should run: \(outcome)"); return }
        #expect(n == 2)
        await model.refresh(service)
        let p = try #require(model.projection)
        let suggestions = p.links.filter(CaseMapStyle.isSuggestion)
        #expect(suggestions.count == 2)
        let cited = try #require(suggestions.first { $0.type == .supports })
        let st = CaseMapStyle.link(cited)
        #expect(st.color == .violet && st.stroke == .dashed && st.marker == .sparkle && st.arrowhead == .filled)
        if case .model = cited.assertedBy {} else { Issue.record("asserted by the model") }
        #expect(cited.review == .pendingReview && cited.status.text.contains("not a decision"))
        #expect(cited.sources.count == 1 && cited.sources[0].quote == Self.quote && cited.sources[0].sourceVersionID == r.statement.version)
        #expect(cited.origins.first?.kind == .aiProposal && cited.suggestion?.cited == true)
        let guess = try #require(suggestions.first { $0.type == .derivedFrom })
        #expect(guess.suggestion?.cited == false && guess.sources.isEmpty && guess.status.text == CaseMapDrawStory.hypothesisText)
        // The map shows the hypothesis only when asked (with the Overview's groups open, so both documents are shown).
        var m = model.memory; var open = m.collapsed ?? [:]; open[model.view.key] = []; m.collapsed = open; model.memory = m
        #expect(model.result?.links.contains(cited.id) == true)
        #expect(model.result?.links.contains(guess.id) == false)
        model.showUnsupportedSuggestions = true
        #expect(model.result?.links.contains(guess.id) == true)
        model.showUnsupportedSuggestions = false
        // The sheet's honest counts.
        let s = CaseMapDrawStory.summary(p, before: before, ai: outcome)
        #expect(s.suggested == 2 && s.suggestedCited == 1 && s.suggestedUncited == 1)
        #expect(s.lines.contains("Suggested by the AI: 2 lines waiting for you (1 cite a passage, 1 do not)."))
        #expect(CaseMapDrawStory.reviewOrder(p, includeUncited: false) == [cited.id])
        // A suggestion is not "linked": material only a suggestion touches stays unlinked.
        #expect(CaseMapStoryRulesTests.everyLineHasAnOrigin(p))
    }

    @Test("P5 acceptance: Accept turns the line solid in its kind's colour with the same passage; Reject removes it and it is not proposed again unchanged")
    func acceptAndReject() async throws {
        let r = try await Self.rig()
        Self.arm(r)
        let (model, service) = try await Self.model(r)
        _ = await CaseMapDrawStory.runAI(r.ai, caseID: r.caseID, focus: [], actor: "Ada")
        await model.refresh(service)
        var p = try #require(model.projection)
        let cited = try #require(p.links.first { CaseMapStyle.isSuggestion($0) && $0.type == .supports })
        let guess = try #require(p.links.first { CaseMapStyle.isSuggestion($0) && $0.type == .derivedFrom })
        model.startSuggestionReview(CaseMapDrawStory.reviewOrder(p, includeUncited: true))
        #expect(model.suggestionReview?.current == cited.id && model.selection == .link(cited.id) && model.quickLook)
        await model.acceptSuggestion(cited, actor: "Ada")
        #expect(model.suggestionReview?.current == guess.id, "the review moves on")
        await model.declineSuggestion(guess, later: false, reason: "No sign of it in the documents", actor: "Ada")
        #expect(model.suggestionReview == nil)
        await model.refresh(service)
        p = try #require(model.projection)
        #expect(!p.links.contains(where: CaseMapStyle.isSuggestion))
        let accepted = try #require(p.links.first { $0.type == .supports && $0.origins.first?.kind == .investigatorLink })
        let st = CaseMapStyle.link(accepted)
        #expect(st.color == .green && st.stroke == .solid && st.marker == .none)
        #expect(accepted.sources.first?.quote == Self.quote && accepted.from == cited.from && accepted.to == cited.to)
        #expect(!p.links.contains { $0.type == .derivedFrom && $0.from == guess.from && $0.to == guess.to })
        // Asked again with the same reply: the rejected one is not proposed again; the accepted one is not either.
        let again = try await r.ai.run(caseID: r.caseID, task: CaseAIAssistTask(kind: .links, note: "again"), actor: "Ada")
        #expect(again.proposals.isEmpty && again.suppressed.count == 2, "\(again)")
    }

    @Test("P5: Correct opens the editor on the suggestion; saving records the person's line and the suggestion as edited")
    func correct() async throws {
        let r = try await Self.rig()
        Self.arm(r)
        let (model, service) = try await Self.model(r)
        _ = await CaseMapDrawStory.runAI(r.ai, caseID: r.caseID, focus: [], actor: "Ada")
        await model.refresh(service)
        let p = try #require(model.projection)
        let cited = try #require(p.links.first { CaseMapStyle.isSuggestion($0) && $0.type == .supports })
        model.correctSuggestion(cited)
        var request = try #require(model.linkEditor)
        guard case .correct(let pid) = request.mode else { Issue.record("correct mode"); return }
        #expect(request.draft.type == .supports && request.draft.source?.quote == Self.quote && request.draft.to == cited.to)
        request.draft.type = .qualifies
        request.draft.label = "one may be a refund"
        request.draft.rationale = "Two transfers, but one may be a refund"
        await model.saveFromEditor(request.draft, mode: request.mode, repository: service.repository, actor: "Ada")
        #expect(model.linkEditor == nil)
        let decided = try await r.proposal(pid)
        #expect(decided.state == .edited && decided.editedText == "Two transfers, but one may be a refund")
        await model.refresh(service)
        let line = try #require(model.projection?.links.first { $0.origins.first?.kind == .investigatorLink })
        #expect(line.type == .qualifies && line.verb == "one may be a refund" && line.sources.first?.quote == Self.quote)
    }

    @Test("Owner decision 5: the rules pass is asked for after Auto-fill and after documents are added — deterministic, never AI")
    func rulesPassAfterAutoFill() async throws {
        let bus = CaseMapRulesPass.shared
        let c = UUID()
        let start = bus.requests[c] ?? 0
        bus.request(caseID: c, after: "after Auto-fill")
        #expect(bus.requests[c] == start + 1 && bus.reasons[c] == "after Auto-fill")
        // The two places that ask for it.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let autoFill = try String(contentsOf: root.appendingPathComponent("Kalsmritikosh/App/AppState+AutoFill.swift"), encoding: .utf8)
        let docs = try String(contentsOf: root.appendingPathComponent("Kalsmritikosh/App/AppState+CaseDocuments.swift"), encoding: .utf8)
        #expect(autoFill.contains("CaseMapRulesPass.shared.request(caseID: caseID, after: \"after Auto-fill\")"))
        #expect(docs.contains("CaseMapRulesPass.shared.request(caseID: caseID, after: \"after documents were added\")"))
        // The pass itself is the projection: no AI call in it.
        let views = try String(contentsOf: root.appendingPathComponent("Kalsmritikosh/UI/CaseMapWorkspaceView.swift"), encoding: .utf8)
        #expect(views.contains("CaseMapRulesPass.shared.requests[model.caseID]"))
    }
}
