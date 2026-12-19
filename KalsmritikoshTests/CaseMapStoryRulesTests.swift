//
//  CaseMapStoryRulesTests.swift
//  KalsmritikoshTests
//
//  Map story P1–P2 (docs/MAP_STORY_DESIGN_2026-12-09.md, acceptance checks of P1 and P2), on throwaway ledgers, no reader,
//  no network:
//  P1 the walked matter (one question, A1, five template tasks, no documents) draws exactly 6 lines, case → A1 and case →
//     each task, worded "Belongs to this matter — from the case file"; an approval is its own card joined by a ✓ line to the
//     payment, with the approval's passage as its source; an approver with a case person's name is NOT linked (a pending
//     "same name only" pairing); a withdrawn approval draws nothing; the same records in any order give the same line ids;
//     no line is drawn without an origin.
//  P2 a case person named in a document has a "mentions" line with the words; emails between two case people are one
//     dotted line "emailed · n" sender → recipient (Bcc never); a relationship keeps the document's verb; a profile's
//     organisation is a card; names that are not case people are a few faded cards (counted beyond the cap), never people;
//     a failed read is the part "people in the documents" not loaded; the repository reads exactly the case's documents.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Map story P1–P2 — lines the records prove", .serialized)
struct CaseMapStoryRulesTests {

    static let templateTasks = ["Collect the invoices and payment records", "Interview the accounts clerk", "Request the bank statements",
                                "Check who approved each payment", "Write up the findings"]

    /// The walked matter of docs/evidence/gui-walk-2026-12-08/41-matter-opened.png: the case question, A1 still the template
    /// placeholder, five template tasks, no document read.
    static func walkedMatter() async throws -> CaseFileTests.Fixture {
        let f = try await CaseFileTests.fixture(title: "Was the supplier paid twice, and who approved it")
        _ = try await f.file.addAllegation(caseID: f.caseID, text: "[Party] [breached / did] [what] on [date].", actor: "Ada")
        for t in templateTasks { _ = try await f.svc.addTask(caseID: f.caseID, workspaceID: f.workspaceID, title: t, assignee: nil, due: nil, actor: "Ada") }
        return f
    }

    /// Every line names at least one record it comes from, and both its ends are items of the map.
    static func everyLineHasAnOrigin(_ p: CaseMapProjection) -> Bool {
        p.links.allSatisfy { l in !l.origins.isEmpty && p.node(l.from) != nil && p.node(l.to) != nil && l.from != l.to }
    }

    @Test("P1 acceptance 1: the walked matter draws 6 lines — case → A1 and case → each of the five tasks — worded in the profession's word")
    func walkedMatterSixLines() async throws {
        let f = try await Self.walkedMatter()
        let p = try #require(await caseMapLoad(f).projection)
        #expect(p.nodes.count == 7, "the case, A1 and five tasks")
        #expect(p.links.count == 6)
        let caseNode = CaseMapNodeID(caseID: f.caseID, kind: .caseFile, id: f.caseID)
        #expect(p.links.allSatisfy { $0.type == .partOfCase && $0.from == caseNode })
        #expect(Set(p.links.map(\.to.kind)) == [.allegation, .task])
        #expect(p.links.filter { $0.to.kind == .task }.count == 5)
        #expect(p.links.allSatisfy { $0.status.text == CaseMapStoryRules.belongsText && $0.assertedBy.label.contains(AIFindingLabels.hint) })
        #expect(Self.everyLineHasAnOrigin(p))
        // Hover / list text in a lawyer's words.
        let l = try #require(p.links.first)
        let card = CaseMapHoverCard.link(l, in: p, caseWord: "matter")
        #expect(card.text.contains("Belongs to this matter — from the case file"))
        #expect(CaseMapHoverCard.worded(l.status.text, caseWord: "matter") == "Belongs to this matter — from the case file")
        #expect(CaseMapHoverCard.worded(l.status.text, caseWord: "file") == "Belongs to my file — from the case file")
        // The walked view (Overview) shows all seven items and all six lines.
        let r = CaseMapViewFilter.apply(p, view: .overview, filter: CaseMapFilter())
        #expect(r.shown.count == 7 && r.links.count == 6)
        // Path search never runs through the case card's structure unless asked.
        let tasks = p.links.filter { $0.to.kind == .task }.map(\.to)
        switch CaseMapPathSearch.run(CaseMapPathQuery(from: tasks[0], to: tasks[1]), in: p) {
        case .success(let found): #expect(found.paths.isEmpty, "two tasks are not connected through the case card")
        case .failure(let e): Issue.record("path search refused: \(e)")
        }
    }

    @Test("P1 acceptance 2–3: an approval is a card joined by a ✓ line to the payment, sourced from its passage; an approver with a case person's name is not linked")
    func approvals() async throws {
        let f = try await CaseFileTests.fixture(title: "Supplier paid twice")
        let doc = try await CaseFileTestSources.seedPassage(f.db, cases: f.cases, caseID: f.caseID, name: "board-minutes.md",
                                                            text: "Board minutes of 9 March 2026. Vikram Rao approved the second payment to Dalvoria Traders.")
        let vikram = try await f.file.addPerson(caseID: f.caseID, name: "Vikram Rao", role: .subject, entityID: nil, contact: nil, notes: nil, actor: "Ada")
        let acct = try await f.file.addMoneyAccount(caseID: f.caseID, identifier: "7718", institution: "City Bank", actor: "Ada")
        let st = try await f.file.addMoneyStatement(caseID: f.caseID, accountID: acct, periodStart: "2026-03-01", periodEnd: "2026-03-31", opening: nil, closing: nil,
                                                    currency: "INR", actor: "Ada")
        _ = try await f.file.importStatementRows(caseID: f.caseID, statementID: st,
                                                 text: "Date,Description,Reference,Debit,Credit\n2026-03-05,Dalvoria Traders,INV-2041,\"10,000.00\",\n2026-03-12,Dalvoria Traders,INV-2041,\"450,000.00\",\n", actor: "Ada")
        let ledger = try await f.file.moneyLedger(caseID: f.caseID)
        let payment = try #require(ledger.records.first { $0.date == "2026-03-12" })
        var input = CaseApprovalInput(subjectKind: .payment, moneyRecordID: payment.id, subject: "Second payment to Dalvoria Traders", approver: "Vikram Rao")
        input.approverRole = "director"; input.approvedText = "9 March 2026"
        input.sourceVersionID = doc.version; input.sourceName = "board-minutes.md"; input.quote = "Vikram Rao approved the second payment"
        let approvalID = try await f.file.recordApproval(caseID: f.caseID, input, actor: "Ada")
        var withdrawn = CaseApprovalInput(subjectKind: .payment, moneyRecordID: payment.id, subject: "Entered by mistake", approver: "Someone Else")
        withdrawn.approverRole = nil
        let gone = try await f.file.recordApproval(caseID: f.caseID, withdrawn, actor: "Ada")
        try await f.file.withdrawApproval(caseID: f.caseID, id: gone, reason: "Entered by mistake", actor: "Ada")

        let p = try #require(await caseMapLoad(f).projection)
        let card = try #require(p.node(CaseMapNodeID(caseID: f.caseID, kind: .approval, id: approvalID)))
        #expect(card.kind == .approval && card.title.contains("Vikram Rao") && card.title.contains("director"))
        #expect(p.node(CaseMapNodeID(caseID: f.caseID, kind: .approval, id: gone)) == nil, "a withdrawn approval draws nothing")
        let approved = try #require(p.links.first { $0.type == .approved })
        #expect(approved.from == card.id && approved.to == CaseMapNodeID(caseID: f.caseID, kind: .moneyRecord, id: payment.id))
        #expect(approved.sources.first?.sourceVersionID == doc.version && approved.sources.first?.quote == "Vikram Rao approved the second payment")
        #expect(approved.sources.first?.blockID != nil, "the passage the words were found in")
        #expect(CaseMapStyle.link(approved).marker == .check && CaseMapStyle.link(approved).color == .purple)
        // R4 — same name only: a pending pairing, never an approval line to the person.
        let person = CaseMapNodeID(caseID: f.caseID, kind: .person, id: vikram)
        #expect(!p.links.contains { $0.type == .approved && $0.to == person })
        let pair = try #require(p.links.first { $0.type == .possibleSamePerson && $0.from == card.id && $0.to == person })
        #expect(pair.review == .pendingReview && pair.status.kind == .unassessed && pair.status.text.hasPrefix("Same name only"))
        #expect(Self.everyLineHasAnOrigin(p))
        // The money lines carry the amount; the larger payment is drawn thicker (owner decision), capped.
        let largest = CaseMapStyle.largestAmounts(p)
        let moneyLines = p.links.filter { CaseMapStyle.isMoney($0.type) }
        #expect(!moneyLines.isEmpty)
        for l in moneyLines {
            #expect(CaseMapStyle.label(l, in: p).contains("INR"))
            #expect(CaseMapStyle.width(l, in: p, largest: largest, selected: false) <= CaseMapStyle.moneyMaxWidth)
        }
    }

    @Test("P1: the same records in any order give the same line ids")
    func deterministic() async throws {
        let f = try await Self.walkedMatter()
        let a = try #require(await caseMapLoad(f).projection)
        // The same case read with every list in reverse order.
        var s = caseMapSources(f)
        let read = s.snapshot
        s.snapshot = { id, custody in
            guard let x = try await read(id, custody) else { return nil }
            return CaseFileSnapshot(caseHeader: x.caseHeader, profile: x.profile, allegations: x.allegations.reversed(), grid: x.grid.reversed(),
                                    tasks: x.tasks.reversed(), journal: x.journal.reversed(), people: x.people.reversed(), contacts: x.contacts,
                                    interviews: x.interviews, credibility: x.credibility, exhibits: x.exhibits, holds: x.holds, redactions: x.redactions,
                                    batches: x.batches, conflicts: x.conflicts, actions: x.actions, custody: x.custody, addenda: x.addenda,
                                    reportItems: x.reportItems, supersededOrigins: x.supersededOrigins, attestations: x.attestations)
        }
        let b = try #require(await caseMapLoad(f, sources: s).projection)
        #expect(a.links.map(\.id) == b.links.map(\.id) && a.links.count == 6)
        #expect(Set(a.links.map(\.id)).count == a.links.count)
    }

    // MARK: P2 — what the documents say about people

    struct PeopleRig {
        let f: CaseFileTests.Fixture
        let a: (version: UUID, object: UUID, blocks: [UUID])
        let email: (version: UUID, object: UUID, blocks: [UUID])
        let ada: UUID, ben: UUID
        let adaEntity: UUID, benEntity: UUID, stranger: UUID
        let eventID: UUID
    }

    static func peopleRig() async throws -> PeopleRig {
        let f = try await CaseFileTests.fixture(title: "Who knew about the second payment")
        let a = try await CaseFileTestSources.seedPassage(f.db, cases: f.cases, caseID: f.caseID, name: "minutes.md",
                                                          text: "Ada Shah manages Ben Kumar. Ben Kumar met Carla Ruiz on 9 March 2026.")
        let email = try await CaseFileTestSources.seedPassage(f.db, cases: f.cases, caseID: f.caseID, name: "re-payment.eml",
                                                              text: "From Ada Shah to Ben Kumar. Please release the second payment.")
        let adaEntity = UUID(), benEntity = UUID(), stranger = UUID()
        let ada = try await f.file.addPerson(caseID: f.caseID, name: "Ada Shah", role: .subject, entityID: adaEntity, contact: nil, notes: nil, actor: "Ada")
        let ben = try await f.file.addPerson(caseID: f.caseID, name: "Ben Kumar", role: .witness, entityID: benEntity, contact: nil, notes: nil, actor: "Ada")
        _ = try await f.file.addPersonAttribute(caseID: f.caseID, personID: ada, kind: .organisation, value: "Dalvoria Traders", origin: .source,
                                                sourceVersionID: a.version, quote: "Ada Shah manages", actor: "Ada")
        return PeopleRig(f: f, a: a, email: email, ada: ada, ben: ben, adaEntity: adaEntity, benEntity: benEntity, stranger: stranger, eventID: UUID())
    }

    static func facts(_ r: PeopleRig, extraNames: Int = 0) -> CaseMapLedgerFacts {
        var f = CaseMapLedgerFacts()
        f.entities[r.adaEntity] = .init(id: r.adaEntity, name: "Ada Shah", kind: "person")
        f.entities[r.benEntity] = .init(id: r.benEntity, name: "Ben Kumar", kind: "person")
        f.entities[r.stranger] = .init(id: r.stranger, name: "Carla Ruiz", kind: "person")
        f.mentions = [.init(id: UUID(), entityID: r.adaEntity, objectID: r.a.object, surface: "Ada Shah"),
                      .init(id: UUID(), entityID: r.benEntity, objectID: r.a.object, surface: "Ben Kumar"),
                      .init(id: UUID(), entityID: r.stranger, objectID: r.a.object, surface: "Carla Ruiz")]
        for i in 0..<extraNames {
            let e = UUID()
            f.entities[e] = .init(id: e, name: "Name \(i)", kind: i % 2 == 0 ? "person" : "organization")
            f.mentions.append(.init(id: UUID(), entityID: e, objectID: r.email.object, surface: "Name \(i)"))
        }
        f.events = [.init(id: r.eventID, title: "Ben Kumar met Carla Ruiz", date: Date(timeIntervalSince1970: 1_773_014_400), endDate: nil,
                          objectID: r.a.object, entityIDs: [r.benEntity, r.stranger])]
        f.relationships = [.init(id: UUID(), kind: "manages", from: r.adaEntity, to: r.benEntity, objectID: r.a.object),
                           .init(id: UUID(), kind: "co_occurs", from: r.adaEntity, to: r.benEntity, objectID: r.a.object)]
        f.participants = [.init(objectID: r.email.object, entityID: r.adaEntity, role: "from"),
                          .init(objectID: r.email.object, entityID: r.benEntity, role: "to")]
        return f
    }

    static func load(_ r: PeopleRig, facts: CaseMapLedgerFacts) async -> CaseMapProjection? {
        var s = caseMapSources(r.f)
        s.ledger = { _, _, _ in facts }
        return await caseMapLoad(r.f, sources: s).projection
    }

    @Test("P2 acceptance 1–3: mentions with their words, one emailed line sender → recipient, the document's verb, the event a person is named in, the profile's organisation; other names are faded cards, never people")
    func ledgerLines() async throws {
        let r = try await Self.peopleRig()
        let p = try #require(await Self.load(r, facts: Self.facts(r)))
        let ada = CaseMapNodeID(caseID: r.f.caseID, kind: .person, id: r.ada), ben = CaseMapNodeID(caseID: r.f.caseID, kind: .person, id: r.ben)
        // R5 — "mentioned in", with the passage's words in hover.
        let mention = try #require(p.links.first { $0.type == .mentions && $0.to == ada })
        #expect(mention.sources.first?.quote == "Ada Shah" && mention.from.kind == .document)
        #expect(CaseMapHoverCard.link(mention, in: p).line("Sources")?.contains("“Ada Shah”") == true)
        // R7 — emailed · 1, Ada → Ben, cyan dotted, open arrow.
        let mail = try #require(p.links.first { $0.type == .communicated })
        #expect(mail.from == ada && mail.to == ben && mail.verb == "emailed · 1")
        #expect(CaseMapStyle.link(mail).color == .cyan && CaseMapStyle.link(mail).stroke == .dotted && CaseMapStyle.label(mail, in: p) == "emailed · 1")
        // R8 — the document's verb; a co-occurrence is not a relationship.
        let rel = p.links.filter { $0.type == .relatedAs }
        #expect(rel.count == 1 && rel.first?.verb == "manages" && rel.first?.from == ada)
        // R6 — the event, read from the document, not checked.
        let ev = try #require(p.node(CaseMapNodeID(caseID: r.f.caseID, kind: .ledgerEvent, id: r.eventID)))
        #expect(ev.kind == .event && ev.status.text == "Read from the document — not checked" && ev.eventDate != nil)
        #expect(p.links.contains { $0.type == .involvedIn && $0.from == ben && $0.to == ev.id })
        #expect(!p.links.contains { $0.type == .involvedIn && $0.from.kind == .ledgerEntity }, "a name that is not a case person is in no event line")
        // R9 — the organisation card.
        let org = try #require(p.nodes.first { $0.kind == .organisation && $0.title == "Dalvoria Traders" })
        let member = try #require(p.links.first { $0.type == .memberOf })
        #expect(member.from == ada && member.to == org.id && member.sources.first?.quote == "Ada Shah manages")
        // Names that are not case people: a faded card, never a person row; counted.
        let carla = try #require(p.node(CaseMapNodeID(caseID: r.f.caseID, kind: .ledgerEntity, id: r.stranger)))
        #expect(carla.status.text == CaseMapStoryRules.foundText && carla.review == .pendingReview)
        #expect(CaseMapStyle.node(carla).faded && CaseMapStyle.node(carla).dashed)
        #expect(p.foundNamesTotal == 1 && p.foundNamesDrawn == 1)
        #expect(p.nodes.filter { $0.id.kind == .person }.count == 2, "only the two case people are people of the case")
        #expect(Self.everyLineHasAnOrigin(p))
        #expect(p.parts[.ledgerLinks] == .loaded)
    }

    @Test("P2: Bcc is never read; names beyond the cap are counted, not drawn; adding a found name makes it a case person with its lines")
    func capsAndAdding() async throws {
        let r = try await Self.peopleRig()
        var facts = Self.facts(r, extraNames: 20)
        facts.participants.append(.init(objectID: r.email.object, entityID: r.adaEntity, role: "bcc"))
        let p = try #require(await Self.load(r, facts: facts))
        #expect(p.foundNamesTotal == 21 && p.foundNamesDrawn == CaseMapStoryRules.foundNamesCap)
        #expect(p.nodes.filter { $0.id.kind == .ledgerEntity }.count == CaseMapStoryRules.foundNamesCap)
        #expect(p.links.filter { $0.type == .communicated }.count == 1, "a Bcc row adds no line")
        // One click: the name becomes a case person linked to that name; the faded card is gone and the mention line is the person's.
        _ = try await r.f.file.addPerson(caseID: r.f.caseID, name: "Carla Ruiz", role: .other, entityID: r.stranger, contact: nil,
                                         notes: "Added from the map: the name was found in the case's documents.", actor: "Ada")
        let q = try #require(await Self.load(r, facts: facts))
        #expect(q.node(CaseMapNodeID(caseID: r.f.caseID, kind: .ledgerEntity, id: r.stranger)) == nil)
        let carla = try #require(q.nodes.first { $0.id.kind == .person && $0.title == "Carla Ruiz" })
        #expect(q.links.contains { $0.type == .mentions && $0.to == carla.id })
        #expect(q.links.contains { $0.type == .involvedIn && $0.from == carla.id })
        #expect(q.foundNamesTotal == 20)
    }

    @Test("P2 acceptance 4: a failed read of the documents' people is the part “people in the documents” not loaded, never “no lines”")
    func failedReadIsPartial() async throws {
        let r = try await Self.peopleRig()
        struct Boom: Error {}
        var s = caseMapSources(r.f)
        s.ledger = { _, _, _ in throw Boom() }
        let load = await caseMapLoad(r.f, sources: s)
        #expect(load.state == .partial([.ledgerLinks]))
        #expect(CaseMapPart.ledgerLinks.label == "people in the documents")
        let counts = try #require(load.projection.map { CaseMapViewFilter.apply($0, view: .overview, filter: CaseMapFilter()).counts })
        #expect(counts.summary.contains("not loaded: people in the documents"))
    }

    @Test("P2: the repository reads only the case's documents — mentions (not low-quality names), events naming a case person, stated relationships, and From/To/Cc but never Bcc")
    func repositoryReads() async throws {
        let r = try await Self.peopleRig()
        let db = r.f.db
        let other = try await CaseFileTestSources.seedPassage(db, cases: r.f.cases, caseID: r.f.caseID, name: "unrelated.md", text: "Ada Shah elsewhere.")
        func entity(_ id: UUID, _ name: String, _ object: UUID, tier: String = "T2") async throws {
            try await db.exec("INSERT INTO entities (id, kind, value, normalized, source_object_id, quality_tier) VALUES (?,?,?,?,?,?);",
                              [.uuid(id), .text("person"), .text(name), .text(name.lowercased()), .uuid(object), .text(tier)])
        }
        try await entity(r.adaEntity, "Ada Shah", r.a.object)
        try await entity(r.benEntity, "Ben Kumar", r.a.object)
        try await entity(r.stranger, "Carla Ruiz", r.a.object)
        let junk = UUID()
        try await entity(junk, "Xq", r.a.object, tier: "T3")
        for (e, o, s) in [(r.adaEntity, r.a.object, "Ada Shah"), (r.stranger, r.a.object, "Carla Ruiz"), (junk, r.a.object, "Xq"), (r.adaEntity, other.object, "Ada Shah")] {
            try await db.exec("INSERT INTO entity_mentions (id, entity_id, kind, surface, normalized, source_object_id) VALUES (?,?,?,?,?,?);",
                              [.uuid(UUID()), .uuid(e), .text("person"), .text(s), .text(s.lowercased()), .uuid(o)])
        }
        let ev = UUID()
        try await db.exec("INSERT INTO events (id, kind, date, title, source_object_id) VALUES (?,?,?,?,?);",
                          [.uuid(ev), .text("meeting"), .real(1_773_014_400), .text("Ben Kumar met Carla Ruiz"), .uuid(r.a.object)])
        try await db.exec("INSERT INTO event_entities (event_id, entity_id) VALUES (?,?);", [.uuid(ev), .uuid(r.benEntity)])
        try await db.exec("INSERT INTO relationships (id, kind, from_entity_id, to_entity_id, source_object_id) VALUES (?,?,?,?,?);",
                          [.uuid(UUID()), .text("manages"), .uuid(r.adaEntity), .uuid(r.benEntity), .uuid(r.a.object)])
        for (e, role) in [(r.adaEntity, "from"), (r.benEntity, "to"), (r.benEntity, "bcc")] {
            try await db.exec("INSERT INTO email_participant_occurrences (id, source_ko_id, entity_id, role, raw_address, created_at) VALUES (?,?,?,?,?,?);",
                              [.uuid(UUID()), .uuid(r.email.object), .uuid(e), .text(role), .text("x@example.com"), .real(0)])
        }
        let facts = try await CaseMapLedgerRepository(database: db).facts(objectIDs: [r.a.object, r.email.object], personEntities: [r.adaEntity, r.benEntity])
        #expect(facts.mentions.count == 2, "the other document and the low-quality name are not read")
        #expect(Set(facts.mentions.map(\.entityID)) == [r.adaEntity, r.stranger])
        #expect(facts.events.count == 1 && facts.events.first?.entityIDs == [r.benEntity])
        #expect(facts.relationships.count == 1 && facts.relationships.first?.kind == "manages")
        #expect(Set(facts.participants.map(\.role)) == ["from", "to"], "Bcc is never read")
        #expect(facts.notes.isEmpty)
        // Through the live sources: the same lines.
        let p = try #require(await caseMapLoad(r.f).projection)
        #expect(p.links.contains { $0.type == .communicated } && p.links.contains { $0.type == .relatedAs && $0.verb == "manages" })
        #expect(p.foundNamesTotal == 1)
    }
}
