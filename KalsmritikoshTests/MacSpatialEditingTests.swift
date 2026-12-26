//
//  MacSpatialEditingTests.swift
//  KalsmritikoshTests
//
//  Owner 2026-12-17 (3D editing before release) — the Mac 3D map's record menu and carrying, through the existing
//  audited paths: a record carried in 3D lands at the 2D position it means (one layout for both maps); a note about a
//  record and a dispute of a record are case notes whose reference names it, drawn beside it ("mentions" / "challenges")
//  and shown as "Disputed" in 3D; the reference parses and verifies as a note, never as documentary support; the menu
//  refuses changes in a recorded state and in a closed case and says why; only a line drawn by hand can be made doubtful.
//

import Foundation
import simd
import Testing
@testable import Kalsmritikosh

private func editingDefaults() -> UserDefaults {
    let name = "spatial.editing.\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name) ?? .standard
    d.removePersistentDomain(forName: name)
    return d
}

@MainActor
private func editingModel(_ p: CaseMapProjection) -> CaseMapWorkspaceModel {
    let m = CaseMapWorkspaceModel(caseID: p.caseID, workspace: CaseWorkspaceHolder(caseID: p.caseID, defaults: editingDefaults()))
    m.startOnOverview()
    let g = m.beginLoad()
    _ = m.apply(CaseMapLoad(caseID: p.caseID, generation: g, scopeFingerprint: "scope-1", fence: nil, projection: p,
                            placements: CaseMapLayout.placeNew(p, existing: [:]), views: [], state: .complete))
    return m
}

@MainActor
private func editingMapping(_ m: CaseMapWorkspaceModel) throws -> MacSpatialMapping {
    let p = try #require(m.projection), r = try #require(m.result)
    return try #require(MacSpatialAdapter.mapping(MacSpatialAdapter.Input(map: m, projection: p, result: r)))
}

@MainActor
@Suite("3D map editing on the Mac — menu, carry, notes and disputes through the audited paths", .serialized)
struct MacSpatialEditingTests {

    @Test("The record reference: record:/disputed: + the map key parse, verify as a note and say when they name nothing")
    func reference() {
        #expect(CaseEvidenceReference.parse("record:person:pa") == .mapRecord(key: "person:pa", disputed: false))
        #expect(CaseEvidenceReference.parse("disputed:person:pa") == .mapRecord(key: "person:pa", disputed: true))
        #expect(CaseEvidenceReference.parse(CaseEvidenceReference.mapRecord("money:x1", disputed: true)) == .mapRecord(key: "money:x1", disputed: true))
        #expect(CaseEvidenceReference.parse("record:") == .unresolved("record:"))
        #expect(CaseFileRepository.defaultSupport(for: "disputed:person:pa") == .note, "a note, never documentary support")
    }

    @Test("A record carried in 3D lands at the 2D position it means: both maps move, through the audited move (Undo included)")
    func carriedRecordMovesInTwoD() async throws {
        let c = UUID()
        let a = S3Synth.node(c, .person, "pa", .person, "Asha")
        let b = S3Synth.node(c, .person, "pb", .person, "Bala")
        let d = S3Synth.node(c, .person, "pd", .person, "Dev")
        let m = editingModel(S3Synth.projection(c, [a, b, d], [S3Synth.link(c, .mentions, a.id, b.id)]))
        m.go(to: .builtIn(.people))
        let before = try editingMapping(m)
        let sid = MacSpatialAdapter.id(a.id)
        let start = try #require(m.displayPlacements[a.id]?.point)
        let fit = try #require(before.fit)
        // The placement a drop at "120 points to the right in 2D" means, on the record's own lane.
        let plane = fit.plane(SIMD2(start.x + 120, start.y))
        let depth = try #require(before.snapshot.node(sid)).placement.depth
        let target = try #require(MacSpatialAdapter.planarPoint(SpatialPlacement(u: plane.x, v: plane.y, depth: depth), mapping: before))
        #expect(target == CaseMapPoint(x: (start.x + 120).rounded(), y: start.y.rounded()))
        await m.move(a.id, to: target, repository: nil)
        #expect(m.displayPlacements[a.id]?.point == target, "the 2D map moved")
        let after = try editingMapping(m)
        let u0 = try #require(before.snapshot.node(sid)).placement.u, u1 = try #require(after.snapshot.node(sid)).placement.u
        #expect(u1 > u0, "the 3D map moved the same way")
        await m.undo(repository: nil, actor: "Ada")
        #expect(m.displayPlacements[a.id]?.point == start, "Undo puts it back")
    }

    @Test("The menu: pin, hide, note, dispute and link on a live record; a recorded state and a closed case refuse with the reason")
    func menuRules() async throws {
        let c = UUID()
        let a = S3Synth.node(c, .person, "pa", .person, "Asha")
        let b = S3Synth.node(c, .person, "pb", .person, "Bala")
        let rule = S3Synth.link(c, .mentions, a.id, b.id)
        let p = S3Synth.projection(c, [a, b], [rule])
        let m = editingModel(p)
        m.go(to: .builtIn(.people))
        let map = try editingMapping(m)
        let items = MacSpatialMenu.items(for: MacSpatialAdapter.id(a.id), mapping: map, map: m, projection: p)
        #expect(items.map(\.id) == [MacSpatialMenu.pin, MacSpatialMenu.hide, MacSpatialMenu.note, MacSpatialMenu.dispute, MacSpatialMenu.link])
        #expect(items.allSatisfy { $0.enabled }, "\(items)")
        // A line the rules drew cannot be made doubtful from the map; the menu says what to do instead.
        let lineID = try #require(map.linkOf.first { $0.value == rule.id }?.key)
        let line = MacSpatialMenu.items(for: lineID, mapping: map, map: m, projection: p)
        #expect(line.count == 1 && line[0].id == MacSpatialMenu.dispute && !line[0].enabled && line[0].note != nil)
        // A closed case: nothing that changes the case is offered as enabled; hiding (a view filter) still is.
        let closed = CaseMapProjection(caseID: c, title: "Closed", stage: .closed, isClosed: true, question: nil, nodes: p.nodes, links: p.links,
                                       groups: p.groups, parts: p.parts, danglingLinks: 0, withdrawnLinks: 0)
        let cm = editingModel(closed)
        cm.go(to: .builtIn(.people))
        let shut = MacSpatialMenu.items(for: MacSpatialAdapter.id(a.id), mapping: try editingMapping(cm), map: cm, projection: closed)
        #expect(shut.filter(\.enabled).map(\.id) == [MacSpatialMenu.hide])
        #expect(shut.first { $0.id == MacSpatialMenu.note }?.note == MacSpatialText.t("map3d.edit.closed", "The case is closed"))
        #expect(MacSpatialMenu.readOnlyReason(map: cm, projection: closed) != nil)
    }

    @Test("A note about a record and a dispute of it are case notes drawn beside it; the disputed record says so in 3D")
    func notesAndDisputesOnTheMap() async throws {
        let f = try await CaseFileTests.fixture(title: "3D notes")
        let person = try await f.file.addPerson(caseID: f.caseID, name: "Ravi Kumar", role: .witness, entityID: nil, contact: nil, notes: nil, actor: "Ada")
        let pid = CaseMapNodeID(caseID: f.caseID, kind: .person, id: person)
        _ = try await f.file.addJournal(caseID: f.caseID, kind: .note, text: "Spoke to him on 3 March", eventDate: nil,
                                        evidenceRef: CaseEvidenceReference.mapRecord(pid.key, disputed: false), actor: "Ada")
        _ = try await f.file.addJournal(caseID: f.caseID, kind: .note, text: "His role as approver is not shown by any document", eventDate: nil,
                                        evidenceRef: CaseEvidenceReference.mapRecord(pid.key, disputed: true), actor: "Ada")
        let model = CaseMapWorkspaceModel(caseID: f.caseID, workspace: CaseWorkspaceHolder(caseID: f.caseID, defaults: editingDefaults()))
        model.startOnOverview()
        await model.refresh(CaseMapService(sources: caseMapSources(f)))
        let p = try #require(model.projection)
        let toPerson = p.links.filter { $0.to == pid && $0.from.kind == .journal }
        #expect(Set(toPerson.map(\.type)) == [.mentions, .challenges], "\(toPerson.map(\.type))")
        #expect(toPerson.allSatisfy { $0.status.kind == .unsupported }, "a note is never documentary support")
        let disputeNote = try #require(toPerson.first { $0.type == .challenges }.flatMap { p.node($0.from) })
        #expect(disputeNote.kind == .note && disputeNote.title.hasPrefix("Disputed — "))
        #expect(MacSpatialAdapter.disputedRecords(p) == [pid])
        for g in model.result?.collapsedGroups.map(\.id) ?? [] { await model.toggleCollapse(g, repository: nil, actor: "Ada") }
        let map = try editingMapping(model)
        if let n = map.snapshot.node(MacSpatialAdapter.id(pid)) {
            #expect(n.reason.hasPrefix(MacSpatialText.t("map3d.disputed", "Disputed")), "\(n.reason)")
        }
    }
}
