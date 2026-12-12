//
//  CaseMapStoryModelTests.swift
//  KalsmritikoshTests
//
//  Map story P6–P7 in the workspace model (docs/MAP_STORY_DESIGN_2026-12-09.md §3.2 and the owner's decision 3): a case opens
//  on its Story in its profession's layout; a move or pin there is kept under the layout's own key ("story:<layout>") and
//  never moves the hand layout; Undo and Reset view stay inside the Story; switching layout or view and replaying never move
//  the viewport (SmartMapS12Tests.noAutoPan's rule). A throwaway ledger; nothing is sent anywhere.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Map story P6–P7 — the Story in the workspace", .serialized)
struct CaseMapStoryModelTests {

    func fresh(_ f: CaseFileTests.Fixture, _ defaults: UserDefaults) -> CaseMapWorkspaceModel {
        CaseMapWorkspaceModel(caseID: f.caseID, workspace: CaseWorkspaceHolder(caseID: f.caseID, defaults: defaults))
    }

    @Test("A case opens on its Story; a move there is the person's own, kept under the layout's key; the hand layout never moves")
    func storyOwnPositions() async throws {
        let rig = try await CaseMapRig.make()
        let f = rig.f
        let service = CaseMapService(sources: caseMapSources(f))
        let defaults = try #require(UserDefaults(suiteName: "story-model-\(UUID().uuidString)"))
        let model = fresh(f, defaults)
        await model.refresh(service)
        #expect(model.view == .builtIn(.story) && model.isStoryView && model.cardSize == .story)
        #expect(model.storyKind == .storyAtAGlance, "no profession chosen: the Story at a glance")
        let story = try #require(model.story)
        #expect(model.placements == story.placements && model.displayPlacements == story.placements)
        #expect(model.activeFrameKey == "story:storyAtAGlance")
        let hand = try await service.repository.layout(caseID: f.caseID, frame: "")
        #expect(!hand.isEmpty, "the hand layout was placed and stored as before")
        let id = try #require(model.result?.shown.first)
        let target = CaseMapPoint(x: -2_000, y: -2_000)
        await model.move(id, to: target, repository: service.repository)
        #expect(model.displayPlacements[id]?.point == target)
        #expect(try await service.repository.layout(caseID: f.caseID, frame: "story:storyAtAGlance")[id]?.point == target)
        #expect(try await service.repository.layout(caseID: f.caseID, frame: "") == hand, "the hand layout is untouched")
        // No computed card lies on the moved one.
        let pts = model.displayPlacements.values.map(\.point)
        for (i, a) in pts.enumerated() { for b in pts[(i + 1)...] { #expect(!CaseMapStoryLayout.overlaps(a, b, margin: 0)) } }
        // A fresh model reads the person's own position back.
        let again = fresh(f, defaults)
        await again.refresh(service)
        #expect(again.displayPlacements[id]?.point == target)
        // Undo puts it back (and stays in the Story); the Overview shows the hand layout.
        await model.undo(repository: service.repository)
        #expect(model.displayPlacements[id]?.point == story.placements[id]?.point)
        model.go(to: .builtIn(.overview))
        #expect(!model.isStoryView && model.story == nil && model.cardSize == .standard)
        #expect(model.displayPlacements.mapValues(\.point) == hand.mapValues(\.point), "the Overview draws the hand layout")
        model.goBack()
        #expect(model.isStoryView && model.displayPlacements == model.story?.placements)
        // Reset view in the Story resets that layout's positions only.
        await model.move(id, to: target, repository: service.repository)
        await model.resetView(repository: service.repository, service: service)
        #expect(try await service.repository.layout(caseID: f.caseID, frame: "story:storyAtAGlance").isEmpty)
        #expect(try await service.repository.layout(caseID: f.caseID, frame: "").mapValues(\.point) == hand.mapValues(\.point))
        #expect(model.displayPlacements[id]?.point != target)
    }

    @Test("Each profession's case opens on its own layout; the person's choice is kept for the case; neither switching layout nor replaying moves the view")
    func layoutChoiceAndNoAutoPan() async throws {
        let rig = try await CaseMapRig.make()
        let f = rig.f
        PersonaJobsModel.rememberPersona(WorkPersona.lawyer.applicationID, for: f.caseID)
        defer { PersonaWalkCaseTests.forget(f.caseID) }
        let service = CaseMapService(sources: caseMapSources(f))
        let defaults = try #require(UserDefaults(suiteName: "story-model-\(UUID().uuidString)"))
        let model = fresh(f, defaults)
        await model.refresh(service)
        #expect(model.storyKind == .issueTree, "a lawyer's matter opens on Issues and proof")
        let vp = CaseMapViewport(scale: 1.3, originX: 10, originY: 20)
        model.setViewport(vp)
        let before = model.memory.viewports
        await model.setStoryKind(.chronology, service: service)
        #expect(model.storyKind == .chronology && model.story?.kind == .chronology && model.activeFrameKey == "story:chronology")
        #expect(model.memory.viewports == before && model.viewport() == vp, "switching layout did not move the view")
        model.startReplay(reduceMotion: false)
        #expect(model.replay?.playing == true)
        model.replay?.advance(by: 30)
        #expect(model.memory.viewports == before, "replaying did not move the view")
        model.go(to: .builtIn(.people))
        #expect(model.replay == nil, "leaving the Story ends the replay")
        model.goBack()
        #expect(model.memory.viewports == before && model.viewport() == vp)
        let again = fresh(f, defaults)
        await again.refresh(service)
        #expect(again.storyKind == .chronology, "the choice is kept for this case")
        // A view saved from the Story is based on the Overview's items (the saved-view store knows the strip's first views).
        let saved = try #require(await again.saveCurrentView(named: "From the story", repository: service.repository, actor: "Ada"))
        #expect(again.savedViews.first { $0.id == saved }?.base == .overview)
    }
}
