//
//  CaseMapAuditTrailTests.swift
//  KalsmritikoshTests
//
//  Map history (owner 2026-12-10: "also check if audit trail is working or not") — each newly sealed source (a map link's
//  withdrawal, a version, a layout change, a dismissed line, an Auto-fill run and its undo) is in the chain and an edit or a
//  removal of it breaks verify(); audit_chain refuses UPDATE and DELETE outside a full erase; a case erasure of a case with a
//  map history and a full erase still verify; the v231 migration keeps every sealed row and adds the guards. Synthetic
//  throwaway ledgers only.
//

import Foundation
import Testing
@testable import Kalsmritikosh

private func count(_ db: Database, _ sql: String, _ binds: [SQLValue] = []) async throws -> Int {
    Int(try await db.query(sql, binds).first?.int(0) ?? -1)
}

@MainActor
@Suite("Map history — the audit trail seals the map's history and refuses edits", .serialized)
struct CaseMapAuditTrailTests {

    static func chain(_ db: Database) -> AuditChainService {
        AuditChainService(database: db, secret: Data("map-history-test".utf8), eventProvider: { try await CaseAuditSources.events(db) })
    }

    @Test("Each newly sealed source is in the chain — a link's withdrawal, a version, a layout change, a dismissal, an Auto-fill run and its undo — and an edit or a removal of any of them breaks verify()")
    func newSourcesSealedAndTamperBreaks() async throws {
        let r = try await CaseMapVersionHistoryTests.make()
        let db = r.db, c = r.caseID
        let a1 = try await r.f.file.addAllegation(caseID: c, text: "Q1", actor: "Ada")
        let a2 = try await r.f.file.addAllegation(caseID: c, text: "Q2", actor: "Ada")
        let link = try await r.repo.addLink(caseID: c, type: .supports, from: r.rig.node(.allegation, a1), to: r.rig.node(.allegation, a2), rationale: "Same", actor: "Ada")
        try await r.repo.withdrawLink(caseID: c, id: link, reason: "Wrong", actor: "Ada")
        let places = try await CaseMapVersionHistoryTests.places(r)
        let (card, place) = try #require(places.first)
        try await r.repo.savePlacements(caseID: c, [card: CaseMapPlacement(point: CaseMapPoint(x: place.point.x + 5, y: 0))], actor: "Ada")
        let version = try #require(await r.history.recordAutomaticIfChanged(caseID: c, actor: "Ada"))
        let dismissal = UUID()
        try await db.exec("""
            INSERT INTO case_map_link_dismissals (id, case_id, link_id, action, link_type, from_key, to_key, described, reason, recorded_by, recorded_at)
            VALUES (?,?,?,?,?,?,?,?,?,?,?);
            """, [.uuid(dismissal), .uuid(c), .text("rule:x"), .text("dismissed"), .text("supports"), .text("a"), .text("b"), .text("a line"), .text("Wrong"), .text("Ada"), .date(Date())])
        let autofill = CaseAutoFillRepository(database: db)
        let run = try await autofill.startRun(caseID: c, trigger: "button", actor: "Ada")
        try await autofill.finishRun(run, summary: "Added 1 date")
        try await autofill.markUndone(caseID: c, runID: run, by: "Ada")
        let chain = Self.chain(db)
        #expect(try await chain.seal() > 0)
        #expect(try await chain.verify().isIntact)
        func sealed(_ source: String, _ id: UUID) async throws -> Bool {
            try await count(db, "SELECT COUNT(*) FROM audit_chain WHERE source = ? AND event_id = ?;", [.text(source), .uuid(id)]) == 1
        }
        #expect(try await sealed("mapLink", AuditChainLedgerSources.derivedID(link, "withdrawn")), "the withdrawal is its own event")
        #expect(try await sealed("mapVersion", version.id))
        let layoutID = try #require(try await r.repo.layoutEvents(caseID: c).first { $0.kind == .move }?.id)
        #expect(try await sealed("mapLayout", layoutID))
        #expect(try await sealed("mapLineDismissal", dismissal))
        #expect(try await sealed("autofillRun", run))
        #expect(try await sealed("autofillRun", AuditChainLedgerSources.derivedID(run, "undone")), "the undo is its own event")
        // The case's own record check counts them.
        let check = try await chain.checkCase { AuditChainService.names(case: c, $0) }
        #expect(check.isIntact && check.sealed >= 6 && check.waiting == 0 && check.changed == 0, "\(check.lines)")
        // Tamper with each (a writer with the file can drop a guard first) — verify() catches it; put back — intact again.
        func broken(_ sql: String, _ undo: String, binds: [SQLValue]) async throws {
            try await db.exec(sql, binds)
            let v = try await chain.verify()
            #expect(!v.isIntact, "\(sql): \(v.statusLine)")
            let caseCheck = try await chain.checkCase { AuditChainService.names(case: c, $0) }
            #expect(!caseCheck.isIntact, "\(sql): the case check sees it too")
            try await db.exec(undo, binds)
            #expect(try await chain.verify().isIntact, "\(undo)")
        }
        try await db.exec("DROP TRIGGER IF EXISTS case_map_links_fixed;")
        try await broken("UPDATE case_map_links SET withdrawn_reason = 'Edited' WHERE id = ?;", "UPDATE case_map_links SET withdrawn_reason = 'Wrong' WHERE id = ?;", binds: [.uuid(link)])
        try await db.exec("DROP TRIGGER IF EXISTS case_map_layout_events_fixed;")
        try await broken("UPDATE case_map_layout_events SET recorded_by = 'Mallory' WHERE id = ?;", "UPDATE case_map_layout_events SET recorded_by = 'Ada' WHERE id = ?;", binds: [.uuid(layoutID)])
        try await db.exec("DROP TRIGGER IF EXISTS case_checkpoints_fixed;")
        try await db.exec("DROP TRIGGER IF EXISTS case_checkpoints_v231_fixed;")
        try await broken("UPDATE case_checkpoints SET version_digest = 'forged' WHERE id = ?;",
                         "UPDATE case_checkpoints SET version_digest = '\(version.contentDigest)' WHERE id = ?;", binds: [.uuid(version.id)])
        try await db.exec("DROP TRIGGER IF EXISTS case_map_link_dismissals_fixed;")
        try await broken("UPDATE case_map_link_dismissals SET reason = 'Edited' WHERE id = ?;", "UPDATE case_map_link_dismissals SET reason = 'Wrong' WHERE id = ?;", binds: [.uuid(dismissal)])
        try await db.exec("DROP TRIGGER IF EXISTS case_autofill_runs_fixed_v225;")
        try await broken("UPDATE case_autofill_runs SET undone_by = 'Mallory' WHERE id = ?;", "UPDATE case_autofill_runs SET undone_by = 'Ada' WHERE id = ?;", binds: [.uuid(run)])
        // A removal is a break too.
        try await db.exec("DROP TRIGGER IF EXISTS case_map_layout_events_kept;")
        try await db.exec("DELETE FROM case_map_layout_events WHERE id = ?;", [.uuid(layoutID)])
        let v = try await chain.verify()
        #expect(v.missingEventSeq != nil, "\(v.statusLine)")
    }

    @Test("audit_chain itself refuses UPDATE and DELETE; only a full erase's marker lets a DELETE through")
    func auditChainAppendOnly() async throws {
        let r = try await CaseMapVersionHistoryTests.make()
        _ = try await r.f.file.addAllegation(caseID: r.caseID, text: "Q", actor: "Ada")
        _ = try await r.history.record(caseID: r.caseID, kind: .manual, actor: "Ada")
        let chain = Self.chain(r.db)
        #expect(try await chain.seal() > 0)
        await #expect(throws: (any Error).self) { try await r.db.exec("UPDATE audit_chain SET payload_hash = 'x' WHERE seq = 1;", []) }
        await #expect(throws: (any Error).self) { try await r.db.exec("DELETE FROM audit_chain WHERE seq = 1;", []) }
        // A case or person erasure's marker does not let it through (they leave tombstones; they never delete seals).
        try await r.db.exec("INSERT INTO ledger_case_erase (case_id) VALUES (?);", [.uuid(r.caseID)])
        await #expect(throws: (any Error).self) { try await r.db.exec("DELETE FROM audit_chain;", []) }
        try await r.db.exec("DELETE FROM ledger_case_erase;", [])
        #expect(try await chain.verify().isIntact)
        try await r.db.exec("INSERT INTO ledger_full_erase (started_at) VALUES (?);", [.date(Date())])
        try await r.db.exec("DELETE FROM audit_chain;", [])
        try await r.db.exec("DELETE FROM ledger_full_erase;", [])
        #expect(try await count(r.db, "SELECT COUNT(*) FROM audit_chain;") == 0)
    }

    @Test("A case erasure of a case with a map history leaves verify intact (its seals tombstoned, derived events too); a full erase empties the chain")
    func erasureStillVerifies() async throws {
        let f = try await CaseErasureTests.boot()
        defer { try? FileManager.default.removeItem(at: f.temp) }
        let chain = try #require(f.state.auditChain)
        let file = try #require(f.state.caseFiles).file
        let service = try #require(CaseMapServiceFactory.map(f.state))
        let history = CaseHistoryService(database: f.db, map: service)
        let a1 = try await file.addAllegation(caseID: f.caseA, text: "Q1", actor: "Tester")
        let a2 = try await file.addAllegation(caseID: f.caseA, text: "Q2", actor: "Tester")
        let n1 = CaseMapNodeID(caseID: f.caseA, kind: .allegation, id: a1), n2 = CaseMapNodeID(caseID: f.caseA, kind: .allegation, id: a2)
        let link = try await service.repository.addLink(caseID: f.caseA, type: .supports, from: n1, to: n2, rationale: "Same", actor: "Tester")
        try await service.repository.withdrawLink(caseID: f.caseA, id: link, reason: "Wrong", actor: "Tester")
        _ = await service.load(caseID: f.caseA, generation: 1)
        try await service.repository.savePlacements(caseID: f.caseA, [n1: CaseMapPlacement(point: CaseMapPoint(x: 3, y: 4))], actor: "Tester")
        _ = try #require(await history.recordAutomaticIfChanged(caseID: f.caseA, actor: "Tester"))
        let autofill = CaseAutoFillRepository(database: f.db)
        let run = try await autofill.startRun(caseID: f.caseA, trigger: "button", actor: "Tester")
        try await autofill.finishRun(run, summary: "Added nothing")
        try await autofill.markUndone(caseID: f.caseA, runID: run, by: "Tester")
        #expect(try await chain.seal() > 0)
        #expect(try await chain.verify().isIntact)
        let out = try await f.state.eraseCase(f.caseA, eraseExclusiveSources: false, reason: "Client request", legalBasis: nil, actor: "Tester")
        #expect(out.report.refused == nil, "\(out.report.refused ?? "")")
        let v = try await chain.verify()
        #expect(v.isIntact, "\(v.statusLine)")
        let tables = Set(try await f.db.query("SELECT DISTINCT tbl FROM audit_chain_tombstones;", []).compactMap { $0.string(0) })
        #expect(tables.isSuperset(of: ["case_map_links", "case_map_layout_events", "case_checkpoints", "case_autofill_runs"]), "\(tables)")
        #expect(try await count(f.db, "SELECT COUNT(*) FROM audit_chain_tombstones WHERE event_id = ?;", [.uuid(AuditChainLedgerSources.derivedID(link, "withdrawn"))]) == 1)
        #expect(try await count(f.db, "SELECT COUNT(*) FROM audit_chain_tombstones WHERE event_id = ?;", [.uuid(AuditChainLedgerSources.derivedID(run, "undone"))]) == 1)
        #expect(try await chain.seal() > 0)
        #expect(try await chain.verify().isIntact)
        _ = await f.state.deleteAllData()
        #expect(try await count(f.db, "SELECT COUNT(*) FROM audit_chain;") == 0)
        #expect(try await chain.verify().isIntact)
        await f.state.shutdown()
    }

    @Test("v230 → v231: every sealed row kept, the new sources admitted, the chain's guards and the new tombstone triggers made, the layout log registered")
    func migrationV231() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 230)
        try await db.exec("INSERT INTO audit_chain (seq, source, event_id, occurred_at, payload_hash, prev_hash, entry_hash, sealed_at, key_id) VALUES (1,'mapLink',?,1,'p','g','e',1,'k');",
                          [.uuid(UUID())])
        await #expect(throws: (any Error).self, "v230 does not admit the new sources") {
            try await db.exec("INSERT INTO audit_chain (seq, source, event_id, occurred_at, payload_hash, prev_hash, entry_hash, sealed_at) VALUES (2,'mapLayout',?,1,'p','e','f',1);", [.uuid(UUID())])
        }
        try await SchemaMigrations.migrate(db)
        #expect(try await db.currentUserVersion() == SchemaMigrations.latestVersion)
        let kept = try #require(try await db.query("SELECT entry_hash, key_id FROM audit_chain WHERE seq = 1;").first)
        #expect(kept.string(0) == "e" && kept.string(1) == "k")
        try await db.exec("INSERT INTO audit_chain (seq, source, event_id, occurred_at, payload_hash, prev_hash, entry_hash, sealed_at) VALUES (2,'mapLayout',?,1,'p','e','f',1);", [.uuid(UUID())])
        for s in ["mapVersion", "mapLineDismissal", "autofillRun"] {
            try await db.exec("INSERT INTO audit_chain (seq, source, event_id, occurred_at, payload_hash, prev_hash, entry_hash, sealed_at) VALUES ((SELECT MAX(seq) + 1 FROM audit_chain),?,?,1,'p','e','f',1);",
                              [.text(s), .uuid(UUID())])
        }
        await #expect(throws: (any Error).self) { try await db.exec("UPDATE audit_chain SET entry_hash = 'x';", []) }
        await #expect(throws: (any Error).self) { try await db.exec("DELETE FROM audit_chain;", []) }
        let triggers = Set(try await db.query("SELECT name FROM sqlite_master WHERE type = 'trigger' AND name LIKE 'audit_seal_tombstone_%';").compactMap { $0.string(0) })
        for t in ["case_map_layout_events", "case_map_link_dismissals", "case_checkpoints", "case_autofill_runs", "case_access_events", "case_map_links", "case_actions"] {
            #expect(triggers.contains("audit_seal_tombstone_\(t)"), "\(t)")
        }
        #expect(CaseDataInventory.entry("case_map_layout_events")?.lifecycle == .caseID)
        #expect(try await db.withSavepoint("inv") { d in try CaseDataInventory.unregistered(d) }.isEmpty)
        #expect(try await count(db, "SELECT COUNT(*) FROM append_only_logs WHERE table_name IN ('audit_chain','case_map_layout_events');") == 2)
        #expect(try await MigrationFaultHarness.integrityOK(db))
    }
}
