//
//  CaseMapLinkSourceTests.swift
//  KalsmritikoshTests
//
//  Map story P4 (docs/MAP_STORY_DESIGN_2026-12-09.md, "### P4"): lines drawn by hand with where they are said, withdrawn and
//  undone; automatic lines dismissed. Schema v229 (case_map_links rebuilt with the passage and label columns and the wider
//  drawable types; case_map_link_dismissals). Deterministic throwaway ledgers, no reader and no network.
//

import Foundation
import Testing
@testable import Kalsmritikosh

/// A case with a board-minutes document, a person and a payment (the approval story of P1, before any approval is recorded).
@MainActor
struct CaseMapP4Rig {
    let f: CaseFileTests.Fixture
    let doc: (version: UUID, object: UUID, blocks: [UUID])
    let person: CaseMapNodeID
    let payment: CaseMapNodeID
    let question: CaseMapNodeID
    var caseID: UUID { f.caseID }
    var repo: CaseMapRepository { CaseMapRepository(database: f.db) }

    static let quote = "Vikram Rao approved the second payment"

    static func make() async throws -> CaseMapP4Rig {
        let f = try await CaseFileTests.fixture(title: "Supplier paid twice")
        let doc = try await CaseFileTestSources.seedPassage(f.db, cases: f.cases, caseID: f.caseID, name: "board-minutes.md",
                                                            text: "Board minutes of 9 March 2026. Vikram Rao approved the second payment to Dalvoria Traders.")
        let vikram = try await f.file.addPerson(caseID: f.caseID, name: "Vikram Rao", role: .subject, entityID: nil, contact: nil, notes: nil, actor: "Ada")
        let acct = try await f.file.addMoneyAccount(caseID: f.caseID, identifier: "7718", institution: "City Bank", actor: "Ada")
        let st = try await f.file.addMoneyStatement(caseID: f.caseID, accountID: acct, periodStart: "2026-03-01", periodEnd: "2026-03-31", opening: nil, closing: nil,
                                                    currency: "INR", actor: "Ada")
        _ = try await f.file.importStatementRows(caseID: f.caseID, statementID: st,
                                                 text: "Date,Description,Reference,Debit,Credit\n2026-03-12,Dalvoria Traders,INV-2041,\"450,000.00\",\n", actor: "Ada")
        let payment = try #require(try await f.file.moneyLedger(caseID: f.caseID).records.first)
        let q = try await f.file.addAllegation(caseID: f.caseID, text: "Was the supplier paid twice?", actor: "Ada")
        return CaseMapP4Rig(f: f, doc: doc, person: CaseMapNodeID(caseID: f.caseID, kind: .person, id: vikram),
                            payment: CaseMapNodeID(caseID: f.caseID, kind: .moneyRecord, id: payment.id),
                            question: CaseMapNodeID(caseID: f.caseID, kind: .allegation, id: q))
    }

    var passage: CaseMapSourceRef {
        CaseMapSourceRef(sourceVersionID: doc.version, objectID: doc.object, blockID: doc.blocks.first, documentName: "board-minutes.md", quote: Self.quote)
    }

    func model() async throws -> (CaseMapWorkspaceModel, CaseMapService) {
        let defaults = try #require(UserDefaults(suiteName: "map-p4-\(UUID().uuidString)"))
        let model = CaseMapWorkspaceModel(caseID: caseID, workspace: CaseWorkspaceHolder(caseID: caseID, defaults: defaults))
        let service = CaseMapService(sources: caseMapSources(f))
        await model.refresh(service)
        return (model, service)
    }
}

// MARK: - The repository (v229)

@MainActor
@Suite("Map story P4 — hand-drawn links with a source (repository)", .serialized)
struct CaseMapRepositoryTests {

    @Test("A link keeps the passage it rests on and its words; the line shows the passage; with no passage it is the person's own judgement, dotted")
    func sourceRoundTrip() async throws {
        let r = try await CaseMapP4Rig.make()
        let id = try await r.repo.addLink(caseID: r.caseID, type: .approved, from: r.person, to: r.payment, rationale: "The board minutes say so",
                                          source: r.passage, label: "approved (board, 9 Mar)", actor: "Ada")
        let stored = try #require(try await r.repo.links(caseID: r.caseID).first { $0.id == id })
        #expect(stored.source?.sourceVersionID == r.doc.version && stored.source?.objectID == r.doc.object && stored.source?.blockID == r.doc.blocks.first)
        #expect(stored.source?.quote == CaseMapP4Rig.quote && stored.label == "approved (board, 9 Mar)")
        let p = try #require(await caseMapLoad(r.f).projection)
        let line = try #require(p.links.first { $0.origins.first?.recordID == id.uuidString.lowercased() })
        #expect(line.type == .approved && line.sources.count == 1 && line.sources[0].quote == CaseMapP4Rig.quote)
        #expect(line.sources[0].documentName == "board-minutes.md", "the document's name is read for the line")
        #expect(line.verb == "approved (board, 9 Mar)" && CaseMapStyle.label(line, in: p) == "approved (board, 9 Mar)")
        #expect(!CaseMapStyle.isOwnJudgement(line) && CaseMapStyle.link(line).stroke == .solid)
        #expect(CaseMapHoverCard.link(line, in: p).line("Sources")?.contains(CaseMapP4Rig.quote) == true, "the passage is in the line's card")
        // None — my own judgement: no source, drawn dotted, says so.
        let own = try await r.repo.addLink(caseID: r.caseID, type: .supports, from: CaseMapNodeID(caseID: r.caseID, kind: .document, id: try logical(r)),
                                           to: r.question, rationale: "I think it does", actor: "Ada")
        let p2 = try #require(await caseMapLoad(r.f).projection)
        let ownLine = try #require(p2.links.first { $0.origins.first?.recordID == own.uuidString.lowercased() })
        #expect(ownLine.sources.isEmpty && CaseMapStyle.isOwnJudgement(ownLine) && CaseMapStyle.link(ownLine).stroke == .dotted)
        #expect(ownLine.status.text.hasPrefix(CaseMapStyle.ownJudgementText))
        #expect(CaseMapStyle.dash(ownLine) == [2, 4])
    }

    func logical(_ r: CaseMapP4Rig) async throws -> UUID {
        try #require(try await r.f.db.query("SELECT logical_source_id FROM source_versions WHERE id = ?;", [.uuid(r.doc.version)]).first?.uuid(0))
    }

    @Test("v229 CHECK: the new drawable kinds are accepted, an unknown kind is refused; the passage and the words are fixed once written")
    func checkAcceptsNewTypes() async throws {
        let r = try await CaseMapP4Rig.make()
        let other = try await r.f.file.addPerson(caseID: r.caseID, name: "Asha Rao", role: .witness, entityID: nil, contact: nil, notes: nil, actor: "Ada")
        let asha = CaseMapNodeID(caseID: r.caseID, kind: .person, id: other)
        for (t, a, b) in [(CaseMapLinkType.approved, r.person, r.payment), (.communicated, r.person, asha), (.memberOf, r.person, asha),
                          (.relatedAs, asha, r.person), (.involvedIn, r.person, r.payment)] {
            #expect(t.drawable)
            _ = try await r.repo.addLink(caseID: r.caseID, type: t, from: a, to: b, rationale: "\(t.rawValue) by hand", actor: "Ada")
        }
        #expect(try await r.repo.links(caseID: r.caseID).count == 5)
        await #expect(throws: (any Error).self) {
            try await r.f.db.exec("INSERT INTO case_map_links (id, case_id, link_type, from_kind, from_id, to_kind, to_id, rationale, created_by, created_at) VALUES (?,?,?,?,?,?,?,?,?,?);",
                                  [.uuid(UUID()), .uuid(r.caseID), .text("caused"), .text("person"), .text(r.person.recordID), .text("moneyRecord"),
                                   .text(r.payment.recordID), .text("x"), .text("Ada"), .real(1)])
        }
        // Structure stays the records' own: an item's place in the case is never drawn by hand.
        await #expect(throws: CaseMapError.notDrawable(CaseMapLinkType.partOfCase.label)) {
            _ = try await r.repo.addLink(caseID: r.caseID, type: .partOfCase, from: r.person, to: r.payment, rationale: "x", actor: "Ada")
        }
        let id = try await r.repo.addLink(caseID: r.caseID, type: .approved, from: r.person, to: r.payment, rationale: "minutes", source: r.passage, label: "ok", actor: "Ada")
        for sql in ["UPDATE case_map_links SET quote = 'other words' WHERE id = ?;", "UPDATE case_map_links SET label = 'changed' WHERE id = ?;",
                    "UPDATE case_map_links SET source_version_id = NULL WHERE id = ?;"] {
            await #expect(throws: (any Error).self) { try await r.f.db.exec(sql, [.uuid(id)]) }
        }
        // Words on the line: at most 80 characters; a passage must be of this case and say something.
        await #expect(throws: CaseMapError.labelTooLong(80)) {
            _ = try await r.repo.addLink(caseID: r.caseID, type: .approved, from: r.person, to: r.payment, rationale: "x", label: String(repeating: "a", count: 81), actor: "Ada")
        }
        let elsewhere = try await CaseFileTests.fixture(title: "Another case")
        let foreign = try await CaseFileTestSources.seedPassage(elsewhere.db, cases: elsewhere.cases, caseID: elsewhere.caseID, name: "x.md", text: "Other words entirely.")
        await #expect(throws: CaseMapError.sourceNotInCase) {
            _ = try await r.repo.addLink(caseID: r.caseID, type: .approved, from: r.person, to: r.payment, rationale: "x",
                                         source: CaseMapSourceRef(sourceVersionID: foreign.version, objectID: nil, documentName: nil, quote: "Other words"), actor: "Ada")
        }
        await #expect(throws: CaseMapError.blank("The words where it is said")) {
            _ = try await r.repo.addLink(caseID: r.caseID, type: .approved, from: r.person, to: r.payment, rationale: "x",
                                         source: CaseMapSourceRef(sourceVersionID: r.doc.version, objectID: nil, documentName: nil, quote: "  "), actor: "Ada")
        }
    }

    @Test("Withdrawing never deletes: the row stays with its reason and passage; a revision keeps the passage unless the person changes it")
    func withdrawNeverDeletes() async throws {
        let r = try await CaseMapP4Rig.make()
        let id = try await r.repo.addLink(caseID: r.caseID, type: .approved, from: r.person, to: r.payment, rationale: "minutes", source: r.passage, actor: "Ada")
        let revised = try await r.repo.reviseLink(caseID: r.caseID, id: id, type: .approved, rationale: "minutes, page 1", certainty: .statedBySource,
                                                  validity: nil, reason: "more exact", actor: "Ada")
        var all = try await r.repo.links(caseID: r.caseID)
        #expect(all.first { $0.id == revised }?.source?.quote == CaseMapP4Rig.quote, "the revision keeps the passage")
        try await r.repo.withdrawLink(caseID: r.caseID, id: revised, reason: "wrong payment", actor: "Ada")
        all = try await r.repo.links(caseID: r.caseID)
        #expect(all.count == 2 && all.allSatisfy { !$0.isActive })
        #expect(all.first { $0.id == revised }?.withdrawnReason == "wrong payment" && all.first { $0.id == revised }?.source != nil)
        #expect(try await r.f.db.query("SELECT COUNT(*) FROM case_map_links WHERE case_id = ?;", [.uuid(r.caseID)]).first?.int(0) == 2)
        let p = try #require(await caseMapLoad(r.f).projection)
        #expect(p.withdrawnLinks == 2 && !p.links.contains { $0.origins.first?.kind == .investigatorLink })
    }

    @Test("Undo of a revision withdraws it (“Undone”) and draws the earlier link again, unchanged; both stay in the record")
    func undoRevision() async throws {
        let r = try await CaseMapP4Rig.make()
        let id = try await r.repo.addLink(caseID: r.caseID, type: .approved, from: r.person, to: r.payment, rationale: "minutes", source: r.passage,
                                          label: "approved", actor: "Ada")
        let revision = try await r.repo.reviseLink(caseID: r.caseID, id: id, type: .involvedIn, rationale: "only named", certainty: .possible,
                                                   validity: nil, reason: "not sure", source: nil, label: nil, keepsSourceAndLabel: false, actor: "Ada")
        #expect(try await r.repo.links(caseID: r.caseID).first { $0.id == revision }?.source == nil)
        let restored = try await r.repo.undoRevision(caseID: r.caseID, revision: revision, actor: "Ada")
        let all = try await r.repo.links(caseID: r.caseID)
        #expect(all.count == 3)
        #expect(all.first { $0.id == revision }?.withdrawnReason == CaseMapRepository.undoneReason)
        let back = try #require(all.first { $0.id == restored })
        #expect(back.isActive && back.type == .approved && back.rationale == "minutes" && back.label == "approved" && back.source?.quote == CaseMapP4Rig.quote)
        #expect(back.revisesLinkID == revision, "the chain stays readable")
        await #expect(throws: CaseMapError.alreadyWithdrawn) { _ = try await r.repo.undoRevision(caseID: r.caseID, revision: revision, actor: "Ada") }
    }

    @Test("P4 acceptance: a dismissed automatic line is hidden and counted, the record it comes from is unchanged, and it can be shown again")
    func dismissAutomaticLine() async throws {
        let f = try await CaseMapStoryRulesTests.walkedMatter()
        let repo = CaseMapRepository(database: f.db)
        let before = try #require(await caseMapLoad(f).projection)
        #expect(before.links.count == 6)
        let task = try #require(before.links.first { $0.to.kind == .task })
        let taskTitle = try #require(before.node(task.to)?.title)
        #expect(CaseMapRuleLineWords.whereToCorrect(task, in: before).contains("change or withdraw the item itself"))
        #expect(CaseMapRuleLineWords.recordEnd(task, in: before) == task.to)
        _ = try await repo.dismissLine(caseID: f.caseID, task, described: "case — belongs to — \(taskTitle)", reason: "Not this case's work", actor: "Ada")
        let after = try #require(await caseMapLoad(f).projection)
        #expect(after.links.count == 5 && after.link(task.id) == nil)
        #expect(after.dismissedLines.count == 1 && after.dismissedLines[0].reason == "Not this case's work")
        #expect(after.node(task.to)?.title == taskTitle, "the task itself is unchanged and still on the map")
        #expect(CaseMapCanvas.dismissedLine(after.dismissedLines.count) == "1 automatic line you dismissed")
        // A person's own link is not dismissed (it is withdrawn with a reason).
        let id = try await repo.addLink(caseID: f.caseID, type: .dependsOn, from: task.to, to: try #require(after.links.first { $0.to.kind == .task && $0.to != task.to }?.to),
                                        rationale: "waits for it", actor: "Ada")
        let withOwn = try #require(await caseMapLoad(f).projection)
        let own = try #require(withOwn.links.first { $0.origins.first?.recordID == id.uuidString.lowercased() })
        await #expect(throws: CaseMapError.notAutomatic) { _ = try await repo.dismissLine(caseID: f.caseID, own, described: "x", reason: "x", actor: "Ada") }
        // Append-only.
        await #expect(throws: (any Error).self) { try await f.db.exec("UPDATE case_map_link_dismissals SET reason = 'edited';", []) }
        await #expect(throws: (any Error).self) { try await f.db.exec("DELETE FROM case_map_link_dismissals;", []) }
        // Shown again: the line is back; both rows stay.
        _ = try await repo.restoreLine(caseID: f.caseID, after.dismissedLines[0], reason: "Shown again", actor: "Ada")
        let again = try #require(await caseMapLoad(f).projection)
        #expect(again.link(task.id) != nil && again.dismissedLines.isEmpty)
        #expect(try await repo.dismissals(caseID: f.caseID).count == 2)
        await #expect(throws: CaseMapError.notDismissed) { _ = try await repo.restoreLine(caseID: f.caseID, after.dismissedLines[0], reason: "again", actor: "Ada") }
        // The inventory registers the new table, and a case erasure removes it.
        #expect(CaseDataInventory.entry("case_map_link_dismissals")?.lifecycle == .caseID)
        #expect(try await f.db.withSavepoint("p4inv") { db in try CaseDataInventory.unregistered(db) }.isEmpty)
        _ = try await CaseEraser(database: f.db).erase(caseID: f.caseID, sourceVersionIDs: [], eraseExclusiveSources: false, reason: "Retention ended", legalBasis: nil, actor: "Ada")
        #expect(try await f.db.query("SELECT COUNT(*) FROM case_map_link_dismissals;", []).first?.int(0) == 0)
    }

    @Test("The audit chain seals a hand-drawn link's passage, and leaves the payload of a link without one exactly as before v229")
    func auditPayload() async throws {
        let r = try await CaseMapP4Rig.make()
        let plain = try await r.repo.addLink(caseID: r.caseID, type: .attributedTo, from: CaseMapNodeID(caseID: r.caseID, kind: .document, id: try logical(r)),
                                             to: r.person, rationale: "his words", actor: "Ada")
        let sourced = try await r.repo.addLink(caseID: r.caseID, type: .approved, from: r.person, to: r.payment, rationale: "minutes", source: r.passage, actor: "Ada")
        let events = try await CaseAuditSources.events(r.f.db).filter { $0.source == .mapLink }
        let a = try #require(events.first { $0.eventID == plain }), b = try #require(events.first { $0.eventID == sourced })
        #expect(!a.canonicalPayload.contains("source=") && !a.canonicalPayload.contains("labelDigest="))
        #expect(b.canonicalPayload.contains(";source=\(r.doc.version.uuidString.lowercased()):"))
    }
}

// MARK: - The table of what may be drawn

@Suite("Map story P4 — which lines may be drawn by hand")
struct CaseMapLinkRulesTests {
    let c = UUID()
    func n(_ k: CaseMapRecordKind) -> CaseMapNodeID { CaseMapNodeID(caseID: c, kind: k, id: UUID()) }

    @Test("Only the kinds that join the two kinds of item are offered; every one is drawable")
    func allowedTable() {
        let person = n(.person), other = n(.person), payment = n(.moneyRecord), doc = n(.document), q = n(.allegation), task = n(.task), req = n(.request)
        #expect(CaseMapLinkRules.allowed(from: person, to: payment).contains(.approved))
        #expect(CaseMapLinkRules.allowed(from: person, to: payment).contains(.involvedIn))
        #expect(!CaseMapLinkRules.allowed(from: payment, to: person).contains(.approved), "a payment does not approve a person")
        #expect(Set(CaseMapLinkRules.allowed(from: person, to: other)).isSuperset(of: [.communicated, .relatedAs, .memberOf]))
        #expect(Set(CaseMapLinkRules.allowed(from: doc, to: q)).isSuperset(of: [.supports, .challenges, .qualifies]))
        #expect(!CaseMapLinkRules.allowed(from: doc, to: q).contains(.approved) && !CaseMapLinkRules.allowed(from: doc, to: q).contains(.communicated))
        #expect(CaseMapLinkRules.allowed(from: task, to: q).contains(.requestsEvidenceFor))
        #expect(CaseMapLinkRules.allowed(from: doc, to: req).contains(.receivedInResponseTo))
        #expect(CaseMapLinkRules.allowed(from: person, to: person).isEmpty, "the same item")
        #expect(CaseMapLinkRules.allowed(from: n(.contradiction), to: q).isEmpty, "a record a hand link cannot point at")
        for a in CaseMapRecordKind.linkable { for b in CaseMapRecordKind.linkable {
            for t in CaseMapLinkRules.allowed(from: a, to: b) { #expect(t.drawable, "\(t)") }
        } }
        // Every drawable kind joins at least one pair of items.
        let offered = Set(CaseMapRecordKind.linkable.flatMap { a in CaseMapRecordKind.linkable.flatMap { CaseMapLinkRules.allowed(from: a, to: $0) } })
        #expect(offered == Set(CaseMapLinkType.allCases.filter(\.drawable)))
        #expect(CaseMapLinkRules.suggested(from: person, to: payment) != nil)
    }

    @Test("The editor's draft says what is missing, in words, until it can be saved")
    func draftProblems() {
        var d = CaseMapLinkDraft(from: n(.person))
        #expect(d.problem == "Choose the other item." && d.allowedTypes.count == CaseMapLinkType.allCases.filter(\.drawable).count)
        d.to = n(.moneyRecord)
        d.type = .supports
        #expect(d.problem?.contains("does not join") == true)
        d.type = .approved
        #expect(d.problem == "Say why they are linked.")
        d.rationale = "the minutes"
        #expect(d.problem == nil)
        d.label = String(repeating: "x", count: 81)
        #expect(d.problem?.contains("80") == true)
        d.label = "  approved  "
        #expect(d.problem == nil && d.cleanLabel == "approved")
        let fresh = CaseMapLinkDraft(from: n(.person), to: n(.moneyRecord))
        #expect(fresh.type != nil && fresh.allowedTypes.contains(fresh.type!), "a dragged line starts on a kind that fits")
    }
}

// MARK: - Undo on the map

@MainActor
@Suite("Map story P4 — Undo of a drawn or revised link", .serialized)
struct CaseMapUndoTests {

    @Test("P4 acceptance: drag A → B, choose “approved”, pick a passage, save — the line shows the passage; Undo withdraws it (“Undone”), still in the ledger")
    func dragSaveUndo() async throws {
        let r = try await CaseMapP4Rig.make()
        let (model, service) = try await r.model()
        var draft = CaseMapLinkDraft(from: r.person, to: r.payment)
        draft.type = .approved
        draft.source = r.passage
        draft.rationale = "The board minutes say he approved it"
        #expect(draft.problem == nil)
        let failed = await model.recordLink(draft, repository: service.repository, actor: "Ada")
        #expect(failed == nil && model.canUndo && model.undoChangesLink)
        await model.refresh(service)
        let p = try #require(model.projection)
        let line = try #require(p.links.first { $0.type == .approved && $0.origins.first?.kind == .investigatorLink })
        #expect(line.from == r.person && line.to == r.payment)
        #expect(CaseMapHoverCard.link(line, in: p).line("Sources")?.contains(CaseMapP4Rig.quote) == true)
        await model.undo(repository: service.repository, actor: "Ada")
        await model.refresh(service)
        let after = try #require(model.projection)
        #expect(!after.links.contains { $0.id == line.id } && after.withdrawnLinks == 1)
        let row = try #require(try await r.repo.links(caseID: r.caseID).first)
        #expect(row.withdrawnReason == "Undone" && row.source?.quote == CaseMapP4Rig.quote, "kept in the ledger, counted as withdrawn")
        #expect(!model.canUndo)
    }

    @Test("Undo of a revision puts the earlier link back; positions and links share one Undo, newest first")
    func undoRevisionOnMap() async throws {
        let r = try await CaseMapP4Rig.make()
        let (model, service) = try await r.model()
        let id = try await r.repo.addLink(caseID: r.caseID, type: .approved, from: r.person, to: r.payment, rationale: "minutes", actor: "Ada")
        let revision = try await r.repo.reviseLink(caseID: r.caseID, id: id, type: .involvedIn, rationale: "named only", certainty: .possible,
                                                   validity: nil, reason: "not sure", actor: "Ada")
        model.noteLinkRevised(revision)
        await model.refresh(service)
        // A move after the revision is undone first.
        let item = try #require(model.placements.keys.first)
        let was = try #require(model.placements[item])
        await model.move(item, to: CaseMapPoint(x: was.point.x + 50, y: was.point.y), repository: service.repository)
        #expect(!model.undoChangesLink)
        await model.undo(repository: service.repository, actor: "Ada")
        #expect(model.placements[item]?.point == was.point && model.undoChangesLink)
        await model.undo(repository: service.repository, actor: "Ada")
        await model.refresh(service)
        let p = try #require(model.projection)
        let active = p.links.filter { $0.origins.first?.kind == .investigatorLink }
        #expect(active.count == 1 && active[0].type == .approved && active[0].basis == "minutes")
    }
}

// MARK: - v229

@Suite("Map story P4 — v229 migration")
struct CaseMapLinkMigrationV229Tests {

    @Test("A fresh database reaches v229: the link table has the passage and label columns, its guards, and the dismissals table")
    func freshV229() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 229)
        #expect(try await db.currentUserVersion() == 229)
        #expect(try await MigrationFixtureBuilder.columns(db, "case_map_links").isSuperset(of: ["source_version_id", "object_id", "block_id", "quote", "label", "certainty", "revises_link_id"]))
        #expect(try await MigrationFixtureBuilder.tableExists(db, "case_map_link_dismissals"))
        let triggers = Set(try await db.query("SELECT name FROM sqlite_master WHERE type = 'trigger' AND tbl_name = 'case_map_links';", []).compactMap { $0.string(0) })
        #expect(triggers.isSuperset(of: ["case_map_links_fixed", "case_map_links_v179_fixed", "case_map_links_v229_fixed", "case_map_links_case_v190",
                                          "audit_seal_tombstone_case_map_links"]))
        #expect(SchemaMigrations.createdTables(inMigration: 229) == ["case_map_link_dismissals"])
    }

    @Test("v228 → v229 keeps every link row exactly, with no passage invented")
    func preservesRows() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 228)
        let ws = UUID(), c = UUID(), link = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);", [.uuid(ws), .text("W"), .real(1), .real(1)])
        try await db.exec("INSERT INTO investigation_cases (id, workspace_id, title, status, revision, actor, created_at, updated_at) VALUES (?,?,?,?,?,?,?,?);",
                          [.uuid(c), .uuid(ws), .text("C"), .text("open"), .integer(1), .text("u"), .real(1), .real(1)])
        try await db.exec("""
            INSERT INTO case_map_links (id, case_id, link_type, from_kind, from_id, to_kind, to_id, rationale, created_by, created_at, certainty, withdrawn_by, withdrawn_at, withdrawn_reason)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?);
            """, [.uuid(link), .uuid(c), .text("qualifies"), .text("document"), .text("a"), .text("allegation"), .text("b"), .text("why"), .text("Ada"), .real(5),
                  .text("probable"), .text("Ada"), .real(6), .text("gone")])
        try await SchemaMigrations.migrate(db, through: 229)
        let r = try #require(try await db.query("SELECT link_type, rationale, certainty, withdrawn_reason, source_version_id, quote, label FROM case_map_links WHERE id = ?;", [.uuid(link)]).first)
        #expect(r.string(0) == "qualifies" && r.string(1) == "why" && r.string(2) == "probable" && r.string(3) == "gone")
        #expect(r.isNull(4) && r.isNull(5) && r.isNull(6))
        #expect(try await MigrationFaultHarness.integrityOK(db))
    }

    @Test("The self-heal sentinel needs the v229 table; a repeat run is a no-op; a failure inside v229 rolls it back")
    func sentinelRepeatRollback() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        try await db.setUserVersion(99)
        try await SchemaMigrations.migrate(db)
        #expect(try await db.currentUserVersion() == SchemaMigrations.latestVersion)
        try await SchemaMigrations.migrate(db)
        #expect(try await MigrationFaultHarness.integrityOK(db))
        let old = try await MigrationFixtureBuilder.database(atVersion: 228)
        await #expect(throws: (any Error).self) {
            try await SchemaMigrations.migrate(old, through: 229, fault: MigrationFaultHarness.hook(throwingAt: .afterSQLBeforeVersionStamp(version: 229)))
        }
        #expect(try await old.currentUserVersion() == 228)
        #expect(!(try await MigrationFixtureBuilder.tableExists(old, "case_map_link_dismissals")))
        #expect(!(try await MigrationFixtureBuilder.columns(old, "case_map_links").contains("quote")))
    }
}
