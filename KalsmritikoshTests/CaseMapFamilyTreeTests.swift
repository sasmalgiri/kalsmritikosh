//
//  CaseMapFamilyTreeTests.swift
//  KalsmritikoshTests
//
//  Map story P8 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.2 "familyTree", "### P8"): the genealogist's family tree — parents above
//  their children, spouses side by side, every relationship with its source in hover (GPS), more than two parents for one
//  child shown with a red ✕ and never settled; the genealogist opens on it. The fishbone's bones hold what the person put on
//  them. The Timeline's "Not tied to a person" lane carries its account. Schema v230: parentOf and spouseOf may be drawn by
//  hand (the CHECK widened, every guard and the audit-chain trigger kept). Pure layouts on synthetic projections, plus
//  throwaway ledgers for the repository and the migration.
//

import Foundation
import Testing
@testable import Kalsmritikosh

enum FamilyFixture {
    static let c = StoryFixture.c
    static func id(_ r: String) -> CaseMapNodeID { StoryFixture.id(.person, r) }

    static func source(_ quote: String) -> CaseMapSourceRef {
        CaseMapSourceRef(sourceVersionID: UUID(), objectID: UUID(), blockID: nil, documentName: "baptism-register-1871.pdf", quote: quote)
    }

    /// A person's hand-drawn family line with a passage (or none).
    static func line(_ t: CaseMapLinkType, _ a: String, _ b: String, quote: String? = "Baptised John, son of Thomas Mills and Ann Reid") -> CaseMapLink {
        var l = S3Synth.link(c, t, id(a), id(b))
        l = CaseMapLink(id: l.id, caseID: c, from: l.from, to: l.to, type: t, origins: [CaseMapOrigin(.investigatorLink, UUID().uuidString)],
                        sources: quote.map { [source($0)] } ?? [], assertedBy: .investigator("Ada"), review: .notApplicable,
                        status: .recorded("Recorded"), basis: "from the register")
        return l
    }

    /// Three generations: William + Mary → Thomas; Thomas + Ann → John and Jane; John + Ellen. Plus a person not in the tree,
    /// a register and a dated baptism.
    static func family(extra: [CaseMapLink] = []) -> CaseMapProjection {
        var nodes = [S3Synth.node(c, .caseFile, "case", .question, "Is John Mills the son of Ann Reid?")]
        for (r, name) in [("william", "William Mills"), ("mary", "Mary Mills"), ("thomas", "Thomas Mills"), ("ann", "Ann Reid"),
                          ("john", "John Mills"), ("jane", "Jane Mills"), ("ellen", "Ellen Shaw"), ("vicar", "Rev. Arthur Pike")] {
            nodes.append(S3Synth.node(c, .person, r, .person, name))
        }
        nodes.append(S3Synth.node(c, .document, "register", .evidence, "baptism-register-1871.pdf"))
        nodes.append(S3Synth.node(c, .journal, "bapt", .event, "John baptised at St Mary's", date: StoryFixture.day("1871-04-02"), precision: .day))
        let links = [line(.spouseOf, "william", "mary"), line(.parentOf, "william", "thomas"), line(.parentOf, "mary", "thomas"),
                     line(.spouseOf, "thomas", "ann"), line(.parentOf, "thomas", "john"), line(.parentOf, "ann", "john"),
                     line(.parentOf, "thomas", "jane"), line(.parentOf, "ann", "jane"), line(.spouseOf, "ellen", "john")] + extra
        return S3Synth.projection(c, nodes, links)
    }
}

@Suite("Map story P8 — the family tree, the fishbone's bones and the Timeline's loose lane")
struct CaseMapFamilyTreeTests {
    let c = FamilyFixture.c
    func id(_ r: String) -> CaseMapNodeID { FamilyFixture.id(r) }

    @Test("Parent → child rows: each parent above each child; spouses side by side on one row; no card on another; same records, same tree")
    func generations() throws {
        let p = FamilyFixture.family()
        let r = CaseMapStoryLayout.layout(p, kind: .familyTree)
        func pt(_ s: String) throws -> CaseMapPoint { try #require(r.placements[id(s)]?.point, "\(s) placed") }
        for l in p.links where l.type == .parentOf {
            #expect(try #require(r.placements[l.from]?.point).y < (try #require(r.placements[l.to]?.point)).y, "\(l.from.recordID) above \(l.to.recordID)")
        }
        // Rows: grandparents, parents, children (with the spouse who married in on the children's row).
        #expect(try pt("william").y == pt("mary").y && pt("thomas").y == pt("ann").y && pt("john").y == pt("jane").y && pt("john").y == pt("ellen").y)
        #expect(try pt("william").y < pt("thomas").y && pt("thomas").y < pt("john").y)
        // Spouses next to each other (one card's width and the gap apart).
        let step = CaseMapCardSize.story.width + 28
        for (a, b) in [("william", "mary"), ("thomas", "ann"), ("john", "ellen")] {
            #expect(abs(try pt(a).x - pt(b).x) == step, "\(a) and \(b) side by side")
        }
        let pts = r.placements.values.map(\.point)
        for i in pts.indices { for j in pts.indices where j > i { #expect(!CaseMapStoryLayout.overlaps(pts[i], pts[j], margin: 0)) } }
        // The lane says the rule (GPS) and holds the tree; the person outside it waits under it; the register is a record.
        let family = try #require(r.lanes.first { $0.id == "lane:family" })
        #expect(family.title.contains(CaseMapStoryLayout.familyRule) && family.members.count == 7)
        #expect(CaseMapStoryLayout.familyRule == "Every relationship cites its source; conflicts are shown, not resolved by the app.")
        #expect(r.lanes.first { $0.id == "lane:notInTree" }?.members == [id("vicar")])
        #expect(r.lanes.first { $0.id == "lane:records" }?.members.contains(StoryFixture.id(.document, "register")) == true)
        #expect(r.spine?.marks.contains { $0.id == StoryFixture.id(.journal, "bapt") } == true, "the dated baptism is on the timeline")
        #expect(r.conflicts.isEmpty && r.badges.isEmpty, "every line here cites its source and no child has more than two parents")
        // Deterministic: the same records in another order give the same tree.
        let shuffled = S3Synth.projection(c, p.nodes.reversed(), p.links.reversed())
        #expect(CaseMapStoryLayout.layout(shuffled, kind: .familyTree) == r)
    }

    @Test("Conflicts are shown, not resolved: a third parent recorded for John gives a red ✕ above him and says so; a line with no source says so")
    func conflictsShownNotResolved() throws {
        let other = FamilyFixture.line(.parentOf, "vicar", "john", quote: "John, son of Arthur Pike (1881 census)")
        let unsourced = FamilyFixture.line(.spouseOf, "jane", "vicar", quote: nil)
        let p = FamilyFixture.family(extra: [other, unsourced])
        let r = CaseMapStoryLayout.layout(p, kind: .familyTree)
        #expect(r.badges[id("john")] == "Parents conflict — both shown")
        let cross = try #require(r.conflicts.first)
        #expect(r.conflicts.count == 1 && cross.item == id("john"))
        let john = try #require(r.placements[id("john")]?.point)
        #expect(cross.at.x == john.x && cross.at.y < john.y, "the ✕ sits above the child, between the lines that reach it")
        // Every recorded parent is still placed above him: none is dropped or chosen.
        for parent in ["thomas", "ann", "vicar"] { #expect((r.placements[id(parent)]?.point.y ?? .infinity) < john.y, "\(parent)") }
        #expect(r.badges[id("vicar")] == "No source cited" || r.badges[id("jane")] == "No source cited")
    }

    @Test("Sources in hover: a family line's card gives the record it rests on, and the line is the family's style and words")
    func sourcesInHover() throws {
        let p = FamilyFixture.family()
        let l = try #require(p.links.first { $0.type == .parentOf && $0.from == id("ann") && $0.to == id("john") })
        let card = CaseMapHoverCard.link(l, in: p)
        let sources = try #require(card.line("Sources"))
        #expect(sources.contains("baptism-register-1871.pdf") && sources.contains("Baptised John, son of Thomas Mills and Ann Reid"))
        #expect(CaseMapStyle.link(l).verb == "parent of" && CaseMapStyle.link(l).arrowhead == .filled)
        #expect(CaseMapStyle.link(type: .spouseOf).arrowhead == .none && !CaseMapLinkType.spouseOf.directed)
        #expect(CaseMapLinkType.parentOf.family == .people && CaseMapLinkType.parentOf.drawable && CaseMapLinkType.spouseOf.drawable)
        #expect(!HelpRegistry.caseMapLinkHelp(.parentOf).isEmpty && HelpRegistry.caseMapLinkHelp(.spouseOf).contains("source"))
        // Drawn by hand only between two people.
        let a = CaseMapNodeID(caseID: c, kind: .person, id: UUID()), b = CaseMapNodeID(caseID: c, kind: .person, id: UUID())
        let doc = CaseMapNodeID(caseID: c, kind: .document, id: UUID())
        #expect(Set(CaseMapLinkRules.allowed(from: a, to: b)).isSuperset(of: [.parentOf, .spouseOf]))
        #expect(!CaseMapLinkRules.allowed(from: doc, to: a).contains(.parentOf))
    }

    @Test("The genealogist opens on the Family tree; with no family lines yet it shows how to draw one and the people waiting")
    func genealogistDefaultAndEmptyTree() {
        #expect(CaseMapStoryLayout.defaultKind(for: .genealogist) == .familyTree)
        #expect(CaseMapStoryLayout.Kind.familyTree.title == "Family tree" && CaseMapStoryLayout.Kind.familyTree.frameKey == "story:familyTree")
        let nodes = [S3Synth.node(c, .caseFile, "case", .question, "Who were John's parents?"),
                     S3Synth.node(c, .person, "a", .person, "Ann Reid"), S3Synth.node(c, .person, "b", .person, "Thomas Mills")]
        let r = CaseMapStoryLayout.layout(S3Synth.projection(c, nodes, []), kind: .familyTree)
        #expect(r.slots.first?.text.contains("parent of") == true)
        #expect(r.lanes.first { $0.id == "lane:notInTree" }?.members.count == 2)
        // An AI suggestion of a parent is drawn as a suggestion but never shapes the tree.
        var s = FamilyFixture.line(.parentOf, "a", "b")
        s = CaseMapLink(id: s.id, caseID: c, from: s.from, to: s.to, type: .parentOf, origins: s.origins, sources: s.sources, assertedBy: .model("suggested"),
                        review: .pendingReview, status: .recorded("Suggested"), basis: "AI")
        s.suggestion = CaseMapSuggestion(proposalID: UUID(), cited: true, uncertainty: "")
        let withSuggestion = CaseMapStoryLayout.layout(S3Synth.projection(c, nodes, [s]), kind: .familyTree)
        #expect(withSuggestion.lanes.first { $0.id == "lane:family" }?.members.isEmpty == true)
    }

    @Test("Fishbone: an item the person dragged onto a bone is that bone's and leaves the tray; the app still places nothing on a bone")
    func fishbonePlacedByThePerson() throws {
        let p = StoryFixture.acceptance()
        let plain = CaseMapStoryLayout.layout(p, kind: .fishbone)
        #expect(plain.lanes.filter { $0.style == .bone }.allSatisfy { $0.members.isEmpty }, "nothing on a bone by itself")
        #expect(plain.slots.count == 4)
        let process = try #require(plain.lanes.first { $0.id == "bone:process" })
        let finding = StoryFixture.id(.reportItem, "f1")
        let r = CaseMapStoryLayout.layout(p, kind: .fishbone, stored: [finding: CaseMapPlacement(point: process.rect.center)])
        #expect(r.lanes.first { $0.id == "bone:process" }?.members == [finding])
        #expect(r.slots.count == 3, "the bone with an item no longer says “drag an item here”")
        #expect(r.lanes.first { $0.id == "lane:tray" }?.members.contains(finding) == false)
        #expect(r.placements[finding]?.point == process.rect.center, "the person's own place wins")
    }

    @Test("Timeline: an undated account heads the “Not tied to a person” lane beside its payments, not the tray under the timeline")
    func looseLaneCarriesItsAccount() throws {
        // The acceptance case without the account's holder link: its payments are tied to no person.
        let base = StoryFixture.acceptance()
        let links = base.links.filter { $0.type != .accountRelation && !($0.type == .moneyTo && $0.to.recordID == "dalvoria") && !($0.type == .moneyFrom && $0.to.recordID == "dalvoria") }
        let p = S3Synth.projection(c, base.nodes, links)
        let r = CaseMapStoryLayout.layout(p, kind: .chronology)
        let loose = try #require(r.lanes.first { $0.id == "lane:loose" })
        let acct = StoryFixture.id(.moneyAccount, "acct")
        #expect(loose.members.first == acct, "the account heads the lane")
        #expect(r.lanes.first { $0.id == "lane:undated" }?.members.contains(acct) != true)
        let pts = r.placements.values.map(\.point)
        for i in pts.indices { for j in pts.indices where j > i { #expect(!CaseMapStoryLayout.overlaps(pts[i], pts[j], margin: 0)) } }
    }

    @Test("Weak spot 2026-12-12: a spouse who married in is not pulled across their partner's brothers and sisters — no two parent lines cross")
    func parentLinesDoNotCross() throws {
        // Albert + Beatrice → Edward and George; Charles + Dora → Frances; Edward married Frances. By name the row read
        // Edward, Frances (pulled beside him), George — George's lines from Albert and Beatrice crossed Frances's from Charles and Dora.
        var nodes = [S3Synth.node(c, .caseFile, "case", .question, "Who were Frances Lowe's parents?")]
        for (r, name) in [("albert", "Albert Hale"), ("beatrice", "Beatrice Hale"), ("charles", "Charles Lowe"), ("dora", "Dora Lowe"),
                          ("edward", "Edward Hale"), ("george", "George Hale"), ("frances", "Frances Lowe")] {
            nodes.append(S3Synth.node(c, .person, r, .person, name))
        }
        let links = [FamilyFixture.line(.spouseOf, "albert", "beatrice"), FamilyFixture.line(.spouseOf, "charles", "dora"),
                     FamilyFixture.line(.parentOf, "albert", "edward"), FamilyFixture.line(.parentOf, "beatrice", "edward"),
                     FamilyFixture.line(.parentOf, "albert", "george"), FamilyFixture.line(.parentOf, "beatrice", "george"),
                     FamilyFixture.line(.parentOf, "charles", "frances"), FamilyFixture.line(.parentOf, "dora", "frances"),
                     FamilyFixture.line(.spouseOf, "edward", "frances")]
        let p = S3Synth.projection(c, nodes, links)
        let r = CaseMapStoryLayout.layout(p, kind: .familyTree)
        func pt(_ s: String) throws -> CaseMapPoint { try #require(r.placements[id(s)]?.point, "\(s) placed") }
        // Straight segments parent → child. Lines of one couple to their children may meet (two parents, two children); lines
        // of different families must not cross.
        let parentLinks = p.links.filter { $0.type == .parentOf }
        var parentsOf: [CaseMapNodeID: Set<CaseMapNodeID>] = [:]
        for l in parentLinks { parentsOf[l.to, default: []].insert(l.from) }
        let family = parentLinks.map { parentsOf[$0.to] ?? [] }
        let segments = try parentLinks.map { (try #require(r.placements[$0.from]?.point), try #require(r.placements[$0.to]?.point)) }
        func cross(_ a: (CaseMapPoint, CaseMapPoint), _ b: (CaseMapPoint, CaseMapPoint)) -> Bool {
            func side(_ p: CaseMapPoint, _ q: CaseMapPoint, _ r: CaseMapPoint) -> Double { (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x) }
            let d1 = side(a.0, a.1, b.0), d2 = side(a.0, a.1, b.1), d3 = side(b.0, b.1, a.0), d4 = side(b.0, b.1, a.1)
            return d1 * d2 < 0 && d3 * d4 < 0
        }
        var crossings = 0
        for i in segments.indices { for j in segments.indices where j > i && family[i] != family[j] && cross(segments[i], segments[j]) { crossings += 1 } }
        #expect(crossings == 0, "\(crossings) lines of different families cross")
        // Still: the couple side by side, every child under its parents' row, the same tree from the records in another order.
        #expect(abs(try pt("edward").x - pt("frances").x) == CaseMapCardSize.story.width + 28)
        #expect(try pt("george").x < pt("edward").x && pt("edward").x < pt("frances").x, "George by his parents, Frances towards hers")
        #expect(CaseMapStoryLayout.layout(S3Synth.projection(c, p.nodes.reversed(), p.links.reversed()), kind: .familyTree) == r)
    }
}

// MARK: - The family lines in the ledger (v230)

@MainActor
@Suite("Map story P8 — family lines drawn by hand with their source (repository)", .serialized)
struct CaseMapFamilyLineRepositoryTests {
    @Test("parentOf and spouseOf are recorded with their passage, read back on the map, and the tree puts the parent above the child")
    func roundTrip() async throws {
        let r = try await CaseMapP4Rig.make()
        let child = try await r.f.file.addPerson(caseID: r.caseID, name: "Asha Rao", role: .witness, entityID: nil, contact: nil, notes: nil, actor: "Ada")
        let wife = try await r.f.file.addPerson(caseID: r.caseID, name: "Meera Rao", role: .other, entityID: nil, contact: nil, notes: nil, actor: "Ada")
        let asha = CaseMapNodeID(caseID: r.caseID, kind: .person, id: child), meera = CaseMapNodeID(caseID: r.caseID, kind: .person, id: wife)
        _ = try await r.repo.addLink(caseID: r.caseID, type: .parentOf, from: r.person, to: asha, rationale: "the minutes name her his daughter",
                                     source: r.passage, actor: "Ada")
        _ = try await r.repo.addLink(caseID: r.caseID, type: .spouseOf, from: r.person, to: meera, rationale: "married", actor: "Ada")
        let (model, _) = try await r.model()
        let p = try #require(model.projection)
        let parent = try #require(p.links.first { $0.type == .parentOf })
        #expect(parent.from == r.person && parent.to == asha && parent.sources.first?.quote == CaseMapP4Rig.quote)
        let spouse = try #require(p.links.first { $0.type == .spouseOf })
        #expect(CaseMapStyle.isOwnJudgement(spouse), "a family line with no source says so")
        let tree = CaseMapStoryLayout.layout(p, kind: .familyTree)
        let py = try #require(tree.placements[r.person]?.point.y), cy = try #require(tree.placements[asha]?.point.y)
        #expect(py < cy && tree.placements[meera]?.point.y == py)
        #expect(tree.badges[meera] == "No source cited" && tree.badges[asha] == nil)
    }
}

@Suite("Map story P8 — v230 migration")
struct CaseMapLinkMigrationV230Tests {

    @Test("A fresh database reaches v230: the family lines are accepted, an unknown kind is refused, every guard and the audit-chain trigger are there")
    func freshV230() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 230)
        #expect(try await db.currentUserVersion() == 230)
        let sql = try await db.query("SELECT sql FROM sqlite_master WHERE type='table' AND name='case_map_links';", []).first?.string(0) ?? ""
        #expect(sql.contains("'parentOf'") && sql.contains("'spouseOf'") && sql.contains("'involvedIn'"))
        #expect(try await MigrationFixtureBuilder.columns(db, "case_map_links").isSuperset(of: ["source_version_id", "object_id", "block_id", "quote", "label", "certainty", "revises_link_id"]))
        let triggers = Set(try await db.query("SELECT name FROM sqlite_master WHERE type = 'trigger' AND tbl_name = 'case_map_links';", []).compactMap { $0.string(0) })
        #expect(triggers == ["case_map_links_fixed", "case_map_links_v179_fixed", "case_map_links_v229_fixed", "case_map_links_case_v190",
                             "audit_seal_tombstone_case_map_links"])
        let indexes = Set(try await db.query("SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'case_map_links' AND name LIKE 'idx_%';", []).compactMap { $0.string(0) })
        #expect(indexes == ["idx_case_map_links_case", "idx_case_map_links_from", "idx_case_map_links_to", "idx_case_map_links_revises"])
        #expect(SchemaMigrations.createdTables(inMigration: 230).isEmpty && SchemaMigrations.addedColumns(inMigration: 230).isEmpty)
        let ws = UUID(), c = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);", [.uuid(ws), .text("W"), .real(1), .real(1)])
        try await db.exec("INSERT INTO investigation_cases (id, workspace_id, title, status, revision, actor, created_at, updated_at) VALUES (?,?,?,?,?,?,?,?);",
                          [.uuid(c), .uuid(ws), .text("C"), .text("open"), .integer(1), .text("u"), .real(1), .real(1)])
        func insert(_ type: String) async throws {
            try await db.exec("INSERT INTO case_map_links (id, case_id, link_type, from_kind, from_id, to_kind, to_id, rationale, created_by, created_at) VALUES (?,?,?,?,?,?,?,?,?,?);",
                              [.uuid(UUID()), .uuid(c), .text(type), .text("person"), .text("a"), .text("person"), .text("b"), .text("x"), .text("Ada"), .real(1)])
        }
        try await insert("parentOf")
        try await insert("spouseOf")
        await #expect(throws: (any Error).self) { try await insert("caused") }
        await #expect(throws: (any Error).self) { try await insert("siblingOf") }
    }

    @Test("v229 → v230 keeps every link row exactly, passage and words included; a link is still never edited")
    func preservesRows() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 229)
        let ws = UUID(), c = UUID(), link = UUID(), version = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,?,?);", [.uuid(ws), .text("W"), .real(1), .real(1)])
        try await db.exec("INSERT INTO investigation_cases (id, workspace_id, title, status, revision, actor, created_at, updated_at) VALUES (?,?,?,?,?,?,?,?);",
                          [.uuid(c), .uuid(ws), .text("C"), .text("open"), .integer(1), .text("u"), .real(1), .real(1)])
        try await db.exec("""
            INSERT INTO case_map_links (id, case_id, link_type, from_kind, from_id, to_kind, to_id, rationale, created_by, created_at, certainty,
                                        source_version_id, quote, label)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?);
            """, [.uuid(link), .uuid(c), .text("approved"), .text("person"), .text("a"), .text("moneyRecord"), .text("b"), .text("why"), .text("Ada"), .real(5),
                  .text("probable"), .uuid(version), .text("approved the second payment"), .text("approved it")])
        try await SchemaMigrations.migrate(db, through: 230)
        let r = try #require(try await db.query("SELECT link_type, rationale, certainty, source_version_id, quote, label, created_at FROM case_map_links WHERE id = ?;", [.uuid(link)]).first)
        #expect(r.string(0) == "approved" && r.string(1) == "why" && r.string(2) == "probable")
        #expect(r.uuid(3) == version && r.string(4) == "approved the second payment" && r.string(5) == "approved it" && r.double(6) == 5)
        await #expect(throws: (any Error).self) {
            try await db.exec("UPDATE case_map_links SET rationale = 'changed' WHERE id = ?;", [.uuid(link)])
        }
        await #expect(throws: (any Error).self) {
            try await db.exec("UPDATE case_map_links SET quote = 'changed' WHERE id = ?;", [.uuid(link)])
        }
        #expect(try await MigrationFaultHarness.integrityOK(db))
    }

    @Test("The self-heal never stamps a v229 ledger v230 without the wider CHECK; a failure inside v230 rolls it back; a repeat run is a no-op")
    func sentinelRollbackRepeat() async throws {
        // A v229 ledger migrated to the latest: v230 really runs (the sentinel looks for the new family line in the table).
        let db = try await MigrationFixtureBuilder.database(atVersion: 229)
        try await SchemaMigrations.migrate(db)
        #expect(try await db.currentUserVersion() == SchemaMigrations.latestVersion)
        let sql = try await db.query("SELECT sql FROM sqlite_master WHERE type='table' AND name='case_map_links';", []).first?.string(0) ?? ""
        #expect(sql.contains("'spouseOf'"), "v230 was applied, not just stamped")
        try await SchemaMigrations.migrate(db)
        #expect(try await MigrationFaultHarness.integrityOK(db))
        let old = try await MigrationFixtureBuilder.database(atVersion: 229)
        await #expect(throws: (any Error).self) {
            try await SchemaMigrations.migrate(old, through: 230, fault: MigrationFaultHarness.hook(throwingAt: .afterSQLBeforeVersionStamp(version: 230)))
        }
        #expect(try await old.currentUserVersion() == 229)
        let after = try await old.query("SELECT sql FROM sqlite_master WHERE type='table' AND name='case_map_links';", []).first?.string(0) ?? ""
        #expect(!after.contains("'parentOf'"), "rolled back with its savepoint")
        let triggers = Set(try await old.query("SELECT name FROM sqlite_master WHERE type = 'trigger' AND tbl_name = 'case_map_links';", []).compactMap { $0.string(0) })
        #expect(triggers.contains("audit_seal_tombstone_case_map_links") && triggers.contains("case_map_links_v229_fixed"))
    }
}
