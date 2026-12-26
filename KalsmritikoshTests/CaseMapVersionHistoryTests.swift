//
//  CaseMapVersionHistoryTests.swift
//  KalsmritikoshTests
//
//  Map history (owner 2026-12-10: "there should be a map change view … if we dont presearve all the versions like git we cant
//  track what whappen, where we lost track"). Synthetic throwaway ledgers only: every burst of writes becomes exactly one
//  version, naming its parent and what made it (and the scheduler coalesces a burst); positions are logged and Reset view is
//  recorded; the diff classes (added / withdrawn / changed / moved); "Where track was lost" on a scripted multi-day case;
//  putting the cards back is itself a version and Undo puts them back. The audit trail is CaseMapAuditTrailTests.
//

import Foundation
import Testing
@testable import Kalsmritikosh

private func count(_ db: Database, _ sql: String, _ binds: [SQLValue] = []) async throws -> Int {
    Int(try await db.query(sql, binds).first?.int(0) ?? -1)
}

@MainActor
@Suite("Map history — every change is a version, the change view, where track was lost", .serialized)
struct CaseMapVersionHistoryTests {

    struct Rig {
        let rig: CaseMapRig
        let service: CaseMapService
        let history: CaseHistoryService
        var f: CaseFileTests.Fixture { rig.f }
        var db: Database { rig.f.db }
        var caseID: UUID { rig.f.caseID }
        var repo: CaseMapRepository { service.repository }
    }

    static func make() async throws -> Rig {
        let rig = try await CaseMapRig.make()
        let service = CaseMapService(sources: caseMapSources(rig.f))
        return Rig(rig: rig, service: service, history: CaseHistoryService(database: rig.f.db, map: service))
    }

    /// The case's cards as the map placed them (a load places new ones).
    static func places(_ r: Rig) async throws -> [CaseMapNodeID: CaseMapPlacement] {
        _ = await r.service.load(caseID: r.caseID, generation: 1)
        return try await r.repo.layout(caseID: r.caseID)
    }

    @Test("Every write burst makes exactly one version, with its parent and what made it; an unchanged case records nothing")
    func burstMakesOneVersion() async throws {
        let r = try await Self.make()
        let first = try #require(await r.history.recordAutomaticIfChanged(caseID: r.caseID, actor: "Ada"))
        #expect(first.parentID == nil && first.kind == .automatic)
        #expect(await r.history.recordAutomaticIfChanged(caseID: r.caseID, actor: "Ada") == nil, "nothing changed: nothing recorded")
        // A burst: two questions, three links drawn, one withdrawn, every card moved.
        let a1 = try await r.f.file.addAllegation(caseID: r.caseID, text: "Was the supplier paid twice?", actor: "Ada")
        let a2 = try await r.f.file.addAllegation(caseID: r.caseID, text: "Who approved the second payment?", actor: "Ben")
        let n1 = r.rig.node(.allegation, a1), n2 = r.rig.node(.allegation, a2)
        var links: [UUID] = []
        for why in ["Same invoice", "Same payee", "Same week"] {
            links.append(try await r.repo.addLink(caseID: r.caseID, type: .supports, from: n1, to: n2, rationale: why, actor: "Ada"))
        }
        try await r.repo.withdrawLink(caseID: r.caseID, id: links[0], reason: "Duplicate of the payee link", actor: "Ada")
        var moved: [CaseMapNodeID: CaseMapPlacement] = [:]
        for (id, p) in try await Self.places(r) { moved[id] = CaseMapPlacement(point: CaseMapPoint(x: p.point.x + 40, y: p.point.y + 10), pinned: p.pinned) }
        #expect(moved.count >= 3)
        for (id, p) in moved { try await r.repo.savePlacements(caseID: r.caseID, [id: p], actor: "Ada") }   // a drag: one write per card
        let v = try #require(await r.history.recordAutomaticIfChanged(caseID: r.caseID, actor: "Ada"))
        #expect(v.parentID == first.id, "the history is a chain")
        let t = try #require(v.trigger)
        #expect(t.counts["linksDrawn"] == 3 && t.counts["linksWithdrawn"] == 1, "\(t.counts)")
        #expect(t.counts["cardsMoved"] == moved.count, "\(t.counts)")
        #expect(t.counts["questions"] == 2, "\(t.counts)")
        #expect(t.actors == ["Ada", "Ben"])
        #expect(t.summary.contains("3 links drawn") && t.summary.contains("1 link withdrawn") && t.summary.contains("\(moved.count) cards moved"), "\(t.summary)")
        // Exactly one version for the burst; nothing more until something changes.
        #expect(try await r.history.checkpoints(caseID: r.caseID).count == 2)
        #expect(await r.history.recordAutomaticIfChanged(caseID: r.caseID, actor: "Ada") == nil)
        // A move alone (no record changed) is a change too.
        let one = try #require(moved.first)
        try await r.repo.savePlacements(caseID: r.caseID, [one.key: CaseMapPlacement(point: CaseMapPoint(x: 1, y: 2))], actor: "Ada")
        let v3 = try #require(await r.history.recordAutomaticIfChanged(caseID: r.caseID, actor: "Ada"))
        #expect(v3.parentID == v.id && v3.trigger?.counts["cardsMoved"] == 1)
        // The parent, trigger and digest are fixed once written.
        await #expect(throws: (any Error).self) { try await r.db.exec("UPDATE case_checkpoints SET trigger_json = '{}' WHERE id = ?;", [.uuid(v3.id)]) }
    }

    @Test("The scheduler coalesces a burst: ten notes in quick succession make one version after the quiet period; flush records at once")
    func schedulerCoalesces() async throws {
        let r = try await Self.make()
        _ = await r.history.recordAutomaticIfChanged(caseID: r.caseID, actor: "Ada")
        let scheduler = CaseVersionScheduler()
        scheduler.quiet = .milliseconds(300)
        let history = r.history, caseID = r.caseID
        for i in 0..<10 {
            _ = try await r.f.file.addJournal(caseID: caseID, kind: .note, text: "Note \(i)", eventDate: nil, evidenceRef: nil, actor: "Ada")
            scheduler.note(caseID) { _ = await history.recordAutomaticIfChanged(caseID: caseID, actor: "Ada") }
        }
        #expect(scheduler.isPending(caseID))
        try await Task.sleep(for: .milliseconds(1_200))
        #expect(!scheduler.isPending(caseID))
        #expect(try await r.history.checkpoints(caseID: caseID).count == 2, "one version for the burst")
        // Flush (the map closed): recorded now, not after the quiet period.
        _ = try await r.f.file.addJournal(caseID: caseID, kind: .note, text: "Last note", eventDate: nil, evidenceRef: nil, actor: "Ada")
        scheduler.quiet = .seconds(60)
        scheduler.note(caseID) { _ = await history.recordAutomaticIfChanged(caseID: caseID, actor: "Ada") }
        await scheduler.flush(caseID)
        #expect(try await r.history.checkpoints(caseID: caseID).count == 3)
    }

    @Test("Positions are logged with where each card was; pin and arrange are named; Reset view logs every place it forgets and is a version")
    func positionsLoggedAndResetRecorded() async throws {
        let r = try await Self.make()
        let start = try await Self.places(r)
        let (id, p) = try #require(start.first)
        try await r.repo.savePlacements(caseID: r.caseID, [id: CaseMapPlacement(point: CaseMapPoint(x: 500, y: 600), pinned: p.pinned)], actor: "Ada")
        try await r.repo.savePlacements(caseID: r.caseID, [id: CaseMapPlacement(point: CaseMapPoint(x: 500, y: 600), pinned: true)], actor: "Ada")
        try await r.repo.savePlacements(caseID: r.caseID, [id: CaseMapPlacement(point: CaseMapPoint(x: 10, y: 20), pinned: true)], kind: .arrange, actor: "Ada")
        // Saving the same place again changes nothing and logs nothing.
        #expect(try await r.repo.savePlacements(caseID: r.caseID, [id: CaseMapPlacement(point: CaseMapPoint(x: 10, y: 20), pinned: true)], actor: "Ada") == nil)
        let mine = try await r.repo.layoutEvents(caseID: r.caseID).filter { $0.node == id && $0.kind != .placed }
        #expect(mine.map(\.kind) == [.move, .pin, .arrange])
        #expect(mine[0].before?.point == p.point && mine[0].after?.point == CaseMapPoint(x: 500, y: 600))
        #expect(mine[2].before?.pinned == true && mine[2].recordedBy == "Ada")
        _ = await r.history.recordAutomaticIfChanged(caseID: r.caseID, actor: "Ada")
        let stored = try await r.repo.layout(caseID: r.caseID)
        let removed = try await r.repo.resetLayout(caseID: r.caseID, actor: "Ada")
        #expect(removed == stored.count && removed > 0)
        let resets = try await r.repo.layoutEvents(caseID: r.caseID).filter { $0.kind == .reset }
        #expect(resets.count == stored.count && resets.allSatisfy { $0.after == nil && $0.before != nil })
        #expect(Set(resets.map(\.batchID)).count == 1, "one Reset view is one batch")
        #expect(resets.first { $0.node == id }?.before == CaseMapPlacement(point: CaseMapPoint(x: 10, y: 20), pinned: true))
        #expect(try await r.repo.layout(caseID: r.caseID).isEmpty)
        let v = try #require(await r.history.recordAutomaticIfChanged(caseID: r.caseID, actor: "Ada"))
        #expect((v.trigger?.counts["cardsReset"] ?? 0) == stored.count, "\(v.trigger?.counts ?? [:])")
        // The log is append-only.
        await #expect(throws: (any Error).self) { try await r.db.exec("UPDATE case_map_layout_events SET x = 0;", []) }
        await #expect(throws: (any Error).self) { try await r.db.exec("DELETE FROM case_map_layout_events;", []) }
    }

    @Test("The diff between two versions: added, withdrawn, changed and moved, by identity; the text comparison lists the moves too")
    func diffClasses() async throws {
        let r = try await Self.make()
        let a1 = try await r.f.file.addAllegation(caseID: r.caseID, text: "Was the supplier paid twice?", actor: "Ada")
        let person = try await r.f.file.addPerson(caseID: r.caseID, name: "Vikram Rao", role: .subject, entityID: nil, contact: nil, notes: nil, actor: "Ada")
        let pn = r.rig.node(.person, person), an = r.rig.node(.allegation, a1)
        let link = try await r.repo.addLink(caseID: r.caseID, type: .supports, from: pn, to: an, rationale: "He approved it", actor: "Ada")
        let placed = try await Self.places(r)
        let v1 = try await r.history.record(caseID: r.caseID, kind: .manual, actor: "Ada")
        // Changes: a new question (added), the person withdrawn and the link withdrawn (withdrawn), the question decided
        // (changed), and a card moved.
        let a2 = try await r.f.file.addAllegation(caseID: r.caseID, text: "Who approved it?", actor: "Ada")
        try await r.repo.withdrawLink(caseID: r.caseID, id: link, reason: "Wrong person", actor: "Ada")
        try await r.f.file.retractPerson(caseID: r.caseID, id: person, actor: "Ada")
        try await r.f.file.decide(allegationID: a1, caseID: r.caseID, disposition: .inconclusive, rationale: "Not enough yet", actor: "Ada")
        let doc = try #require(placed.keys.first { $0.kind == .document })
        try await r.repo.savePlacements(caseID: r.caseID, [doc: CaseMapPlacement(point: CaseMapPoint(x: 900, y: 900))], actor: "Ada")
        let v2 = try await r.history.record(caseID: r.caseID, kind: .manual, actor: "Ada")
        let p1 = try await r.history.open(id: v1.id, caseID: r.caseID).payload, p2 = try await r.history.open(id: v2.id, caseID: r.caseID).payload
        let d = CaseMapVersionDiff.compute(from: p1, to: p2, fromLabel: "v1", toLabel: "v2")
        #expect(d.addedNodes.contains(r.rig.node(.allegation, a2).key))
        #expect(d.withdrawnNodes.contains { $0.key == pn.key && $0.title == "Vikram Rao" && $0.at != nil }, "the ghost sits where the card was")
        #expect(!d.withdrawnLinks.isEmpty, "the withdrawn link is a ghost line")
        _ = link
        #expect(d.changedNodes[an.key] != nil, "\(d.changedNodes)")
        #expect(d.moved[doc.key]?.to == CaseMapPoint(x: 900, y: 900) && d.moved[doc.key]?.from == placed[doc]?.point)
        #expect(d.mark(an.key) == .changed && d.mark(doc.key) == .moved && d.mark(r.rig.node(.allegation, a2).key) == .added)
        #expect(d.count(.withdrawn) >= 2 && d.count(.moved) == 1 && !d.isEmpty)
        #expect(CaseMapVersionDiff.hoverWords(d, nodeKey: an.key)?.contains("Changed since v1") == true)
        let text = CaseHistoryComparison.compare(p1, p2)
        #expect(text.entries.contains { $0.change == .moved && $0.id == "place:\(doc.key)" && $0.detail.contains("Moved about") })
        // The model's diff for a version is against its parent, or against now.
        let defaults = try #require(UserDefaults(suiteName: "maphistory-\(UUID().uuidString)"))
        let model = CaseMapWorkspaceModel(caseID: r.caseID, workspace: CaseWorkspaceHolder(caseID: r.caseID, defaults: defaults))
        await model.refresh(r.service)
        model.versions = try await r.history.versions(caseID: r.caseID)
        await model.openVersion(1, history: r.history)
        #expect(model.isHistorical && model.versionIndex == 1)
        model.diffBase = .parent
        model.showDiff(model.diffFor(1))
        #expect(model.diff?.count(.moved) == 1 && model.diff?.fromLabel.hasPrefix("version 1 (") == true)
        await model.stepVersion(-1, history: r.history)
        #expect(model.versionIndex == 0 && model.diff == nil, "the first version has nothing before it")
        model.returnToCurrent()
        #expect(!model.isHistorical && model.versionIndex == nil)
    }

    /// A version of `p` recorded `day` days after `start`, written in `order`.
    static func version(_ p: CaseCheckpointPayload, day: Double, order: Int64, start: Date) -> CaseMapVersion {
        var s = CaseCheckpointSummary(id: UUID(), caseID: p.caseID, kind: .automatic, name: nil, recordedAt: start.addingTimeInterval(day * 86_400), recordedBy: "Ada",
                                      contentDigest: "d", scopeFingerprint: "s", fence: "f", nodeCount: p.nodes.count, linkCount: p.links.count, erasedAt: nil, erasedReason: nil)
        s.order = order
        return CaseMapVersion(summary: s, payload: p, problem: nil)
    }

    @Test("Where track was lost, on a scripted multi-day case: a quiet question, a line withdrawn and never replaced, a document that changed under the work, a decision reversed, a long gap, hidden items — each pointing at its version")
    func whereTrackWasLost() async throws {
        let r = try await Self.make()
        let q = try await r.f.file.addAllegation(caseID: r.caseID, text: "Was the supplier paid twice?", actor: "Ada")
        let q2 = try await r.f.file.addAllegation(caseID: r.caseID, text: "Was the refund real?", actor: "Ada")
        let qn = r.rig.node(.allegation, q), q2n = r.rig.node(.allegation, q2)
        _ = try await r.repo.addLink(caseID: r.caseID, type: .supports, from: qn, to: q2n, rationale: "Same payment", actor: "Ada")
        let base = try await r.history.open(id: try await r.history.record(caseID: r.caseID, kind: .manual, actor: "Ada").id, caseID: r.caseID).payload
        let contradiction = r.rig.node(.contradiction, r.rig.contradictionID).key
        #expect(base.nodes.contains { $0.key == contradiction } && base.links.count >= 1)
        let start = Date().addingTimeInterval(-60 * 86_400)
        // Day 0: the base. Day 1: the line between the two questions withdrawn (never drawn again).
        var d1 = base; d1.links.removeAll { $0.fromID == q.uuidString.lowercased() || $0.toID == q.uuidString.lowercased() || $0.fromID == q.uuidString || $0.toID == q.uuidString }
        // Day 2: the contradiction decided "confirmed"; day 3: reversed to "dismissed".
        var d2 = d1; if let i = d2.nodes.firstIndex(where: { $0.key == contradiction }) { d2.nodes[i].review = "confirmed" }
        var d3 = d2; if let i = d3.nodes.firstIndex(where: { $0.key == contradiction }) { d3.nodes[i].review = "dismissed" }
        // Day 4: the other question's document changed under it (needs review) — and still does at the end.
        var d4 = d3; if let i = d4.nodes.firstIndex(where: { $0.key == q2n.key }) { d4.nodes[i].statusKind = CaseMapStatus.Kind.stale.rawValue; d4.nodes[i].revision = "r4" }
        // Days 5–8: other work (a journal note's wording changes) while the first question stays as it was.
        var others: [CaseCheckpointPayload] = []
        var cur = d4
        for i in 0..<4 { cur.title = "Supplier payments \(i)"; others.append(cur) }
        let versions = [Self.version(base, day: 0, order: 1, start: start), Self.version(d1, day: 1, order: 2, start: start),
                        Self.version(d2, day: 2, order: 3, start: start), Self.version(d3, day: 3, order: 4, start: start),
                        Self.version(d4, day: 4, order: 5, start: start)]
            + others.enumerated().map { Self.version($0.element, day: 5 + Double($0.offset), order: Int64(6 + $0.offset), start: start) }
            // A long stretch with nothing recorded (30 days), then one more.
            + [Self.version(cur, day: 40, order: 10, start: start)]
        let found = CaseMapTrackLoss.find(versions, hidden: [(view: "Overview", count: 3)], now: start.addingTimeInterval(41 * 86_400))
        func one(_ k: CaseMapTrackLossFinding.Kind) -> [CaseMapTrackLossFinding] { found.filter { $0.kind == k } }
        #expect(one(.withdrawnUnreplaced).contains { $0.versionID == versions[1].id && $0.text.contains("nothing has linked them since") }, "\(found.map(\.text))")
        #expect(one(.decisionReversed).contains { $0.versionID == versions[3].id && $0.text.contains("from confirmed to dismissed") }, "\(found.map(\.text))")
        #expect(one(.documentTrouble).contains { $0.versionID == versions[4].id && $0.itemKey == q2n.key }, "\(found.map(\.text))")
        #expect(one(.quietQuestion).contains { $0.itemKey == qn.key && $0.versionID == versions[0].id }, "\(found.map(\.text))")
        #expect(one(.gap).contains { $0.versionID == versions[8].id && $0.text.contains("32 days") }, "\(found.map(\.text))")
        #expect(one(.hidden).first?.text.contains("3 items are hidden in the view “Overview”") == true)
        // Plain words, no percentages, never a certainty.
        #expect(!found.contains { $0.text.contains("%") || $0.text.lowercased().contains("certainly") })
        // A case whose work goes on with no dropped thread finds no quiet question or withdrawn line.
        let calm = (0..<4).map { Self.version(base, day: Double($0), order: Int64($0 + 1), start: Date().addingTimeInterval(-5 * 86_400)) }
        #expect(CaseMapTrackLoss.find(calm).filter { $0.kind != .hidden }.isEmpty)
    }

    @Test("Putting the cards back as they were is itself a version, names the version it came from, changes no record, and Undo puts the cards back")
    func restoreIsAVersionAndUndoable() async throws {
        let r = try await Self.make()
        let start = try await Self.places(r)
        let v1 = try await r.history.record(caseID: r.caseID, kind: .manual, actor: "Ada")
        var moved: [CaseMapNodeID: CaseMapPlacement] = [:]
        for (id, p) in start { moved[id] = CaseMapPlacement(point: CaseMapPoint(x: p.point.x + 300, y: p.point.y - 50), pinned: p.pinned) }
        try await r.repo.savePlacements(caseID: r.caseID, moved, kind: .arrange, actor: "Ada")
        _ = await r.history.recordAutomaticIfChanged(caseID: r.caseID, actor: "Ada")
        let fence = try await r.repo.revisionFence(caseID: r.caseID)
        let restore = try await r.history.restorePositions(caseID: r.caseID, versionID: v1.id, actor: "Ada")
        #expect(restore.moved == start.count)
        let v = try #require(restore.version)
        #expect(v.trigger?.restoredFrom == v1.id && v.trigger?.counts["cardsRestored"] == start.count, "\(v.trigger?.counts ?? [:])")
        #expect(try await r.repo.layout(caseID: r.caseID) == start)
        #expect(try await r.repo.revisionFence(caseID: r.caseID) == fence, "no record changed")
        // Undo: the places before the restore, as their own batch — another version.
        try await r.repo.savePlacements(caseID: r.caseID, restore.before, kind: .undo, actor: "Ada")
        #expect(try await r.repo.layout(caseID: r.caseID) == moved)
        let u = try #require(await r.history.recordAutomaticIfChanged(caseID: r.caseID, actor: "Ada"))
        #expect(u.parentID == v.id && u.trigger?.counts["cardsUndone"] == start.count)
        // Nothing is rewritten: every earlier place is still in the log.
        #expect(try await r.repo.layoutEvents(caseID: r.caseID).filter { $0.kind == .restore }.count == start.count)
        // Through the model: the restore returns to the live case with an Undo step that puts the cards back.
        let defaults = try #require(UserDefaults(suiteName: "maphistory-\(UUID().uuidString)"))
        let model = CaseMapWorkspaceModel(caseID: r.caseID, workspace: CaseWorkspaceHolder(caseID: r.caseID, defaults: defaults))
        model.startOnOverview()
        await model.refresh(r.service)
        model.openHistory(try await r.history.open(id: v1.id, caseID: r.caseID))
        await model.restoreVersionPlaces(history: r.history, service: r.service, actor: "Ada")
        #expect(!model.isHistorical && model.canUndo && model.notice?.contains("put back as they were") == true, "\(model.notice ?? "")")
        #expect(try await r.repo.layout(caseID: r.caseID) == start)
        await model.undo(repository: r.repo, actor: "Ada")
        #expect(try await r.repo.layout(caseID: r.caseID) == moved)
        // A version saved as a view hides what the version did not have.
        let extra = try await r.f.file.addAllegation(caseID: r.caseID, text: "Added after the version", actor: "Ada")
        let viewID = try await r.history.saveVersionAsView(caseID: r.caseID, versionID: v1.id, name: "As on day one", actor: "Ada")
        let saved = try #require(try await r.repo.views(caseID: r.caseID).first { $0.id == viewID })
        #expect(saved.base == .overview && saved.filter.hidden.contains(r.rig.node(.allegation, extra)))
    }
}
