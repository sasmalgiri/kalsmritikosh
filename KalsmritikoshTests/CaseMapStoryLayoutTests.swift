//
//  CaseMapStoryLayoutTests.swift
//  KalsmritikoshTests
//
//  Map story P6 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.2, "Tests" under P6): the story layouts are deterministic, never put
//  one card on another, read the timeline in date order at each date's precision (a money day is its UTC day), put money
//  left → right, open each profession on its own layout, and keep the person's own moves and pins. Pure: synthetic
//  projections (S3Synth); nothing here touches a ledger, a model or the network.
//

import Foundation
import Testing
@testable import Kalsmritikosh

enum StoryFixture {
    static let c = UUID(uuidString: "5A5A5A5A-0000-4000-8000-000000000001") ?? UUID()

    static func day(_ s: String, zone: String = "UTC") -> Date {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: zone); f.locale = Locale(identifier: "en_US_POSIX")
        return f.date(from: s) ?? Date(timeIntervalSince1970: 0)
    }

    static func id(_ kind: CaseMapRecordKind, _ r: String) -> CaseMapNodeID { CaseMapNodeID(caseID: c, kind: kind, recordID: r) }

    /// The acceptance-style case (the persona walk's): the question, an allegation and a lead, three people, an account and its
    /// three payments (the third a refund back), the approval of the second, two documents, a statement, two events (a day
    /// and a month), an unreviewed contradiction, a finding and a task.
    static func acceptance() -> CaseMapProjection {
        var nodes: [CaseMapNode] = [
            S3Synth.node(c, .caseFile, "case", .question, "Was the supplier paid twice for invoice INV-2041?"),
            S3Synth.node(c, .allegation, "a1", .question, "A1 — Invoice INV-2041 was paid twice to Dalvoria Traders"),
            S3Synth.node(c, .hypothesis, "h1", .hypothesis, "The second payment was a duplicate entry"),
            S3Synth.node(c, .person, "vikram", .person, "Vikram Rao"),
            S3Synth.node(c, .person, "asha", .person, "Asha Rao"),
            S3Synth.node(c, .person, "dalvoria", .organisation, "Dalvoria Traders"),
            S3Synth.node(c, .moneyAccount, "acct", .money, "Account 7718 — City Bank"),
            S3Synth.node(c, .document, "d1", .evidence, "bank-statement-7718-march.md"),
            S3Synth.node(c, .document, "d2", .evidence, "statement-asha-rao.md"),
            S3Synth.node(c, .interview, "s1", .statement, "Asha Rao: Vikram approved the second payment", date: day("2026-03-09"), precision: .day),
            S3Synth.node(c, .journal, "e1", .event, "First payment of INR 10,000", date: day("2026-03-05"), precision: .day),
            S3Synth.node(c, .journal, "e2", .event, "Supplier statements reconciled", date: day("2026-03-01"), precision: .month),
            S3Synth.node(c, .contradiction, "x1", .contradiction, "Two amounts for the same invoice", review: .unreviewed),
            S3Synth.node(c, .reportItem, "f1", .finding, "INV-2041 appears twice on the statement"),
            S3Synth.node(c, .task, "t1", .action, "Request the April statement", workOpen: true),
            S3Synth.node(c, .approval, "ap", .approval, "Approved by Vikram Rao (director)", date: day("2026-03-09"), precision: .day),
        ]
        for (r, d, amt) in [("m1", "2026-03-05", 10_000), ("m2", "2026-03-12", 10_000), ("m3", "2026-03-19", 2_000)] {
            var n = S3Synth.node(c, .moneyRecord, r, .money, "INR \(amt) — \(r == "m3" ? "Refund" : "Dalvoria Traders")", date: day(d), precision: .day,
                                 money: CaseMapMoney(amount: Decimal(amt), currency: "INR"))
            n.dateTimeZone = "UTC"
            nodes.append(n)
        }
        func L(_ c: UUID, _ t: CaseMapLinkType, _ a: CaseMapNodeID, _ b: CaseMapNodeID) -> CaseMapLink { S3Synth.link(c, t, a, b) }
        let links: [CaseMapLink] = [
            L(c, .partOfCase, id(.caseFile, "case"), id(.allegation, "a1")),
            L(c, .moneyFrom, id(.moneyRecord, "m1"), id(.moneyAccount, "acct")),
            L(c, .moneyTo, id(.moneyRecord, "m1"), id(.person, "dalvoria")),
            L(c, .moneyFrom, id(.moneyRecord, "m2"), id(.moneyAccount, "acct")),
            L(c, .moneyTo, id(.moneyRecord, "m2"), id(.person, "dalvoria")),
            L(c, .moneyFrom, id(.moneyRecord, "m3"), id(.person, "dalvoria")),
            L(c, .moneyTo, id(.moneyRecord, "m3"), id(.moneyAccount, "acct")),
            L(c, .accountRelation, id(.moneyAccount, "acct"), id(.person, "vikram")),
            L(c, .approved, id(.approval, "ap"), id(.moneyRecord, "m2")),
            L(c, .supports, id(.document, "d1"), id(.allegation, "a1")),
            L(c, .challenges, id(.document, "d2"), id(.allegation, "a1")),
            L(c, .attributedTo, id(.interview, "s1"), id(.person, "asha")),
            L(c, .derivedFrom, id(.interview, "s1"), id(.document, "d2")),
            L(c, .derivedFrom, id(.journal, "e1"), id(.document, "d1")),
            L(c, .derivedFrom, id(.contradiction, "x1"), id(.document, "d1")),
            L(c, .derivedFrom, id(.contradiction, "x1"), id(.document, "d2")),
            L(c, .derivedFrom, id(.reportItem, "f1"), id(.document, "d1")),
            L(c, .involvedIn, id(.person, "vikram"), id(.journal, "e1")),
        ]
        return S3Synth.projection(c, nodes, links)
    }

    /// A larger synthetic case: `n` items of every kind, money chains payer → payment → payee (no circle), dates over two
    /// years with one long gap.
    static func large(_ n: Int = 200) -> CaseMapProjection {
        var nodes: [CaseMapNode] = [S3Synth.node(c, .caseFile, "case", .question, "Where did the grant money go?")]
        var links: [CaseMapLink] = []
        let kinds: [(CaseMapRecordKind, CaseMapNodeKind)] = [(.allegation, .question), (.person, .person), (.document, .evidence), (.interview, .statement),
                                                             (.journal, .event), (.task, .action), (.reportItem, .finding), (.contradiction, .contradiction),
                                                             (.hypothesis, .hypothesis), (.approval, .approval)]
        var i = 0
        while nodes.count < n - 30 {
            let (rk, nk) = kinds[i % kinds.count]
            let dated = [.event, .statement, .approval].contains(nk)
            // Dates in 2024, then a long gap, then 2026 (a break on the spine).
            let date = dated ? Date(timeIntervalSince1970: (i % 3 == 0 ? 1_704_067_200 : 1_767_225_600) + Double(i) * 86_400) : nil
            nodes.append(S3Synth.node(c, rk, String(format: "%04d", i), nk, "\(nk.label) number \(i) with a fairly long title to wrap", date: date,
                                      precision: dated ? (i % 4 == 0 ? .month : .day) : nil))
            i += 1
        }
        let people = nodes.filter { $0.kind == .person }.map(\.id)
        for k in 0..<30 {
            let pay = id(.moneyRecord, String(format: "m%03d", k))
            var m = S3Synth.node(c, .moneyRecord, String(format: "m%03d", k), .money, "Payment \(k)", date: Date(timeIntervalSince1970: 1_767_225_600 + Double(k) * 86_400),
                                 precision: .day, money: CaseMapMoney(amount: Decimal(1_000 * (k + 1)), currency: "USD"))
            m.dateTimeZone = "UTC"
            nodes.append(m)
            // Payers are the first half of the people, payees the second half: money never comes back.
            let payer = people[k % max(1, people.count / 2)], payee = people[people.count / 2 + k % max(1, people.count - people.count / 2)]
            links.append(S3Synth.link(c, .moneyFrom, pay, payer))
            links.append(S3Synth.link(c, .moneyTo, pay, payee))
        }
        let docs = nodes.filter { $0.kind == .evidence }.map(\.id), issues = nodes.filter { $0.kind == .question && $0.id.kind != .caseFile }.map(\.id)
        for (k, d) in docs.enumerated() where !issues.isEmpty {
            links.append(S3Synth.link(c, k % 3 == 0 ? .challenges : .supports, d, issues[k % issues.count]))
        }
        for (k, s) in nodes.filter({ $0.kind == .statement }).map(\.id).enumerated() where !people.isEmpty {
            links.append(S3Synth.link(c, .attributedTo, s, people[k % people.count]))
            if !docs.isEmpty { links.append(S3Synth.link(c, .derivedFrom, s, docs[k % docs.count])) }
        }
        return S3Synth.projection(c, nodes, links)
    }

    static let utc = TimeZone(identifier: "UTC") ?? .gmt

    /// Every pair of cards apart (no overlap).
    static func overlapping(_ r: CaseMapStoryLayout.Result) -> [(CaseMapNodeID, CaseMapNodeID)] {
        let list = r.placements.sorted { $0.key < $1.key }
        var out: [(CaseMapNodeID, CaseMapNodeID)] = []
        for i in list.indices {
            for j in list.indices where j > i {
                if CaseMapStoryLayout.overlaps(list[i].value.point, list[j].value.point, margin: 0) { out.append((list[i].key, list[j].key)) }
            }
        }
        return out
    }
}

@Suite("Map story P6 — story layouts")
struct CaseMapStoryLayoutTests {
    typealias Kind = CaseMapStoryLayout.Kind

    @Test("Each profession opens on its own layout (owner decision 3); the genealogist on the Family tree (map story P8)")
    func defaultPerProfession() {
        let expected: [WorkPersona: Kind] = [
            .investigator: .storyAtAGlance, .siu: .storyAtAGlance, .compliance: .storyAtAGlance, .individual: .storyAtAGlance,
            .forensicAccountant: .moneyFlow, .lawyer: .issueTree, .journalist: .claimToSource, .researcher: .claimToSource,
            .contentCreator: .claimToSource, .genealogist: .familyTree,
        ]
        for p in WorkPersona.allCases { #expect(CaseMapStoryLayout.defaultKind(for: p) == expected[p], "\(p)") }
        #expect(CaseMapStoryLayout.defaultKind(for: nil) == .storyAtAGlance)
        #expect(Set(Kind.allCases.map(\.title)) == ["Story", "Money trail", "Issues and proof", "Claims and sources", "Timeline", "Why it happened", "Family tree"])
        #expect(Kind.allCases.allSatisfy { $0.frameKey == "story:" + $0.rawValue && !$0.explanation.isEmpty })
        #expect(CaseMapViewKind.allCases.first == .story, "Story leads the strip")
    }

    @Test("Deterministic: the same records give the same positions, whatever order they came in, for every layout and both cases")
    func deterministic() {
        for p in [StoryFixture.acceptance(), StoryFixture.large()] {
            let reversed = CaseMapProjection(caseID: p.caseID, title: p.title, stage: p.stage, isClosed: p.isClosed, question: p.question,
                                             nodes: p.nodes.reversed(), links: p.links.reversed(), groups: p.groups, parts: p.parts,
                                             danglingLinks: 0, withdrawnLinks: 0)
            for k in Kind.allCases {
                let a = CaseMapStoryLayout.layout(p, kind: k, timeZone: StoryFixture.utc)
                let b = CaseMapStoryLayout.layout(p, kind: k, timeZone: StoryFixture.utc)
                let r = CaseMapStoryLayout.layout(reversed, kind: k, timeZone: StoryFixture.utc)
                #expect(a == b, "\(k): twice the same")
                #expect(a.placements == r.placements && a.lanes == r.lanes && a.spine == r.spine, "\(k): row order does not matter")
                #expect(Set(a.placements.keys) == Set(p.nodes.filter { $0.kind != .group }.map(\.id)), "\(k): every item has a place")
            }
        }
    }

    @Test("No card lies on another, in every layout, for the acceptance case and a 200-item case; each lane holds its cards")
    func noOverlap() {
        for (name, p) in [("acceptance", StoryFixture.acceptance()), ("large", StoryFixture.large())] {
            for k in Kind.allCases {
                let r = CaseMapStoryLayout.layout(p, kind: k, timeZone: StoryFixture.utc)
                let bad = StoryFixture.overlapping(r)
                #expect(bad.isEmpty, "\(name) \(k): \(bad.prefix(3).map { "\($0.0.key) on \($0.1.key)" })")
                for lane in r.lanes {
                    for m in lane.members {
                        guard let c = r.placements[m]?.point else { continue }
                        #expect(lane.rect.contains(c), "\(name) \(k): \(m.key) inside “\(lane.title)”")
                    }
                    #expect(!lane.title.isEmpty)
                }
            }
        }
    }

    @Test("Story at a glance: the question on top, people left, money in the middle, documents right, the timeline at the bottom")
    func storyAtAGlanceShape() throws {
        let p = StoryFixture.acceptance()
        let r = CaseMapStoryLayout.layout(p, kind: .storyAtAGlance, timeZone: StoryFixture.utc)
        let id = StoryFixture.id
        func pt(_ i: CaseMapNodeID) throws -> CaseMapPoint { try #require(r.placements[i]?.point) }
        let q = try pt(id(.caseFile, "case")), a1 = try pt(id(.allegation, "a1"))
        #expect(r.placements.values.allSatisfy { $0.point.y >= q.y }, "the question is the top card")
        #expect(a1.y > q.y, "its issue beneath it")
        let people = try #require(r.lanes.first { $0.id == "lane:people" }), money = try #require(r.lanes.first { $0.id == "lane:money" })
        let docs = try #require(r.lanes.first { $0.id == "lane:documents" })
        #expect(people.rect.maxX < money.rect.minX && money.rect.maxX < docs.rect.minX, "people | money | documents, left to right")
        // Money left → right: the refund comes into the account, the account pays the two payments.
        #expect(try pt(id(.moneyRecord, "m3")).x < pt(id(.moneyAccount, "acct")).x)
        #expect(try pt(id(.moneyAccount, "acct")).x < pt(id(.moneyRecord, "m1")).x)
        #expect(try pt(id(.moneyAccount, "acct")).x < pt(id(.moneyRecord, "m2")).x)
        // The approval sits just above the payment it approves.
        let ap = try pt(id(.approval, "ap")), m2 = try pt(id(.moneyRecord, "m2"))
        #expect(ap.x == m2.x && ap.y < m2.y)
        // Money columns leave room for the amount written on the line.
        let xs = Set(money.members.compactMap { r.placements[$0]?.point.x }).sorted()
        for (a, b) in zip(xs, xs.dropFirst()) { #expect(b - a - CaseMapCardSize.story.width >= 150, "room for the amount between money columns") }
        let spine = try #require(r.spine)
        #expect(r.placements.values.allSatisfy { $0.point.y < spine.y }, "the timeline is below every card")
        #expect(try pt(id(.journal, "e1")).y > people.rect.maxY, "events sit above the spine, below the middle row")
    }

    @Test("Money trail: payers that receive nothing on the left of their payees (200 items), and the circle in the acceptance case reads left → right with one line back")
    func moneyLeftToRight() throws {
        let big = StoryFixture.large()
        for k in [Kind.moneyFlow, .storyAtAGlance] {
            let r = CaseMapStoryLayout.layout(big, kind: k, timeZone: StoryFixture.utc)
            for l in big.links where CaseMapStyle.isMoney(l.type) {
                let pay = try #require(r.placements[l.from]?.point.x), other = try #require(r.placements[l.to]?.point.x)
                if l.type == .moneyFrom { #expect(other < pay, "\(k): payer \(l.to.key) left of \(l.from.key)") }
                else { #expect(pay < other, "\(k): payee \(l.to.key) right of \(l.from.key)") }
            }
        }
        let p = StoryFixture.acceptance(), id = StoryFixture.id
        let r = CaseMapStoryLayout.layout(p, kind: .moneyFlow, timeZone: StoryFixture.utc)
        func x(_ i: CaseMapNodeID) throws -> Double { try #require(r.placements[i]?.point.x) }
        #expect(try x(id(.moneyAccount, "acct")) < x(id(.moneyRecord, "m1")) && x(id(.moneyRecord, "m1")) < x(id(.person, "dalvoria")))
        #expect(try x(id(.person, "dalvoria")) < x(id(.moneyRecord, "m3")), "the refund flows on from the supplier; only its line back to the account runs right to left")
        // The account's holder stands under the account.
        #expect(try x(id(.person, "vikram")) == x(id(.moneyAccount, "acct")))
        #expect(try #require(r.placements[id(.person, "vikram")]).point.y > #require(r.placements[id(.moneyAccount, "acct")]).point.y)
    }

    @Test("The timeline: marks in date order, a day is a dot and a month a bar, a money day is its UTC day, a long gap is a break")
    func spine() throws {
        let p = StoryFixture.acceptance(), id = StoryFixture.id
        let r = CaseMapStoryLayout.layout(p, kind: .storyAtAGlance, timeZone: StoryFixture.utc)
        let s = try #require(r.spine)
        for (a, b) in zip(s.marks, s.marks.dropFirst()) {
            #expect(a.day <= b.day && a.x <= b.x, "date order: \(a.label) then \(b.label)")
        }
        #expect(s.mark(id(.journal, "e1"))?.shape == .dot)
        let month = try #require(s.mark(id(.journal, "e2")))
        #expect(month.shape == .bar && month.endX > month.x, "a month-only date is a bar across the month, never a day")
        #expect(Set(s.marks.map(\.id)) == Set(p.nodes.filter { $0.eventDate != nil }.map(\.id)), "every dated item has its mark")
        #expect(!s.ticks.isEmpty && s.ticks.first?.x == s.marks.first?.x)
        // The UTC money-day rule: a payment on 12 March (UTC midnight, zone UTC) and an event on 12 March read in Los Angeles
        // (no zone: the reader's) fall on the same day, though the instants are eight hours apart.
        let la = try #require(TimeZone(identifier: "America/Los_Angeles"))
        var pay = S3Synth.node(StoryFixture.c, .moneyRecord, "pay", .money, "Payment", date: StoryFixture.day("2026-03-12"), precision: .day,
                               money: CaseMapMoney(amount: 5, currency: "USD"))
        pay.dateTimeZone = "UTC"
        let ev = S3Synth.node(StoryFixture.c, .journal, "ev", .event, "Meeting", date: StoryFixture.day("2026-03-12", zone: "America/Los_Angeles"), precision: .day)
        let other = S3Synth.node(StoryFixture.c, .journal, "ev2", .event, "Later", date: StoryFixture.day("2026-03-20", zone: "America/Los_Angeles"), precision: .day)
        let q = S3Synth.projection(StoryFixture.c, [pay, ev, other], [])
        let sq = try #require(CaseMapStoryLayout.layout(q, kind: .storyAtAGlance, timeZone: la).spine)
        let mp = try #require(sq.mark(pay.id)), me = try #require(sq.mark(ev.id))
        #expect(mp.day == me.day && mp.x == me.x, "the payment's day is 12 March everywhere")
        // A gap far longer than the others is shortened and labelled.
        let big = try #require(CaseMapStoryLayout.layout(StoryFixture.large(), kind: .storyAtAGlance, timeZone: StoryFixture.utc).spine)
        #expect(big.breaks.contains { $0.label.hasPrefix("≈") }, "the two-year gap is a break: \(big.breaks.map(\.label))")
    }

    @Test("The person's own moves and pins win; no computed card lands on one; undisturbed cards keep their places")
    func storedWin() throws {
        let p = StoryFixture.acceptance(), id = StoryFixture.id
        let base = CaseMapStoryLayout.layout(p, kind: .storyAtAGlance, timeZone: StoryFixture.utc)
        // Move the task onto the first person's spot, and pin the question far away.
        let person = try #require(base.placements[id(.person, "asha")]).point
        let stored: [CaseMapNodeID: CaseMapPlacement] = [
            id(.task, "t1"): CaseMapPlacement(point: person),
            id(.caseFile, "case"): CaseMapPlacement(point: CaseMapPoint(x: -900, y: -900), pinned: true),
        ]
        let r = CaseMapStoryLayout.layout(p, kind: .storyAtAGlance, stored: stored, timeZone: StoryFixture.utc)
        #expect(r.placements[id(.task, "t1")] == stored[id(.task, "t1")])
        #expect(r.placements[id(.caseFile, "case")] == stored[id(.caseFile, "case")] && r.placements[id(.caseFile, "case")]?.pinned == true)
        #expect(StoryFixture.overlapping(r).isEmpty, "Asha stepped aside rather than lie under the moved task")
        #expect(r.placements[id(.person, "asha")]?.point != person)
        // Cards nobody disturbed keep their places.
        for k in [id(.moneyRecord, "m1"), id(.document, "d1"), id(.journal, "e1")] { #expect(r.placements[k] == base.placements[k], "\(k.key)") }
    }

    @Test("Issues and proof: supports on the left, challenges on the right, an empty dashed slot where nothing is recorded")
    func issueTree() throws {
        let p = StoryFixture.acceptance(), id = StoryFixture.id
        let r = CaseMapStoryLayout.layout(p, kind: .issueTree, timeZone: StoryFixture.utc)
        let a1 = try #require(r.placements[id(.allegation, "a1")]).point
        let d1 = try #require(r.placements[id(.document, "d1")]).point, d2 = try #require(r.placements[id(.document, "d2")]).point
        #expect(d1.x < d2.x && d1.y > a1.y && d2.y > a1.y, "supports left, challenges right, both under their issue")
        #expect(r.slots.contains { $0.text == "Nothing recorded in support yet" }, "the lead has no evidence yet: its slot says so")
        let q = try #require(r.placements[id(.caseFile, "case")]).point
        #expect(r.placements.values.allSatisfy { $0.point.y >= q.y })
    }

    @Test("Claims and sources: claims left of their sources; a claim with one source says so")
    func claimToSource() throws {
        let p = StoryFixture.acceptance(), id = StoryFixture.id
        let r = CaseMapStoryLayout.layout(p, kind: .claimToSource, timeZone: StoryFixture.utc)
        let claims = try #require(r.lanes.first { $0.id == "lane:claims" }), sources = try #require(r.lanes.first { $0.id == "lane:sources" })
        #expect(claims.rect.maxX < sources.rect.minX)
        #expect(claims.members.contains(id(.reportItem, "f1")) && sources.members.contains(id(.document, "d1")))
        #expect(r.badges[id(.reportItem, "f1")] == "One source")
    }

    @Test("Why it happened: four named bones, and the app places nothing on them")
    func fishbone() {
        let r = CaseMapStoryLayout.layout(StoryFixture.acceptance(), kind: .fishbone, timeZone: StoryFixture.utc)
        let bones = r.lanes.filter { $0.style == .bone }
        #expect(bones.map(\.title) == ["People", "Process", "Policy", "Place and systems"])
        for b in bones { #expect(r.placements.values.allSatisfy { !b.rect.contains($0.point) }, "\(b.title) is empty until the person drags an item there") }
        #expect(r.fishSpine != nil)
    }

    @Test("Timeline: one lane per person with their dated items along it, in date order")
    func chronology() throws {
        let p = StoryFixture.acceptance(), id = StoryFixture.id
        let r = CaseMapStoryLayout.layout(p, kind: .chronology, timeZone: StoryFixture.utc)
        let vikram = try #require(r.lanes.first { $0.id == "lane:person:" + id(.person, "vikram").key })
        #expect(vikram.members.contains(id(.journal, "e1")), "the event naming Vikram is on his lane")
        let asha = try #require(r.lanes.first { $0.id == "lane:person:" + id(.person, "asha").key })
        #expect(asha.members.contains(id(.interview, "s1")))
        #expect(r.lanes.contains { $0.id == "lane:undated" && $0.style == .tray })
    }

    @Test("Words on a line go where they cover no card and no other words; nowhere free means they wait for hover")
    func labelPlacement() throws {
        let c = CaseMapEdgeGeometry.curve(from: CaseMapPoint(x: 0, y: 0), to: CaseMapPoint(x: 400, y: 0), halfWidth: 0, halfHeight: 0)
        let free = try #require(CaseMapEdgeGeometry.labelPlacement(c, width: 80, height: 16, avoiding: [], labels: []))
        #expect(abs(free.x - 200) < 1 && abs(free.y) < 1, "the middle of the line when it is free")
        let card = CaseMapRect(minX: 150, minY: -20, maxX: 250, maxY: 20)
        let moved = try #require(CaseMapEdgeGeometry.labelPlacement(c, width: 80, height: 16, avoiding: [card], labels: []))
        let pill = CaseMapRect(minX: moved.x - 40, minY: moved.y - 8, maxX: moved.x + 40, maxY: moved.y + 8)
        #expect(!CaseMapEdgeGeometry.intersects(pill, card), "moved off the card")
        let wall = CaseMapRect(minX: -100, minY: -200, maxX: 500, maxY: 200)
        #expect(CaseMapEdgeGeometry.labelPlacement(c, width: 80, height: 16, avoiding: [wall], labels: []) == nil)
    }

    @Test("A card shows a short kind word (never “Person or…”) or the profession's own short word")
    func shortWords() {
        let p = StoryFixture.acceptance()
        for n in p.nodes {
            let w = CaseMapStyle.cardWord(n, professionWord: n.kind.label)
            #expect(w.count <= 14 && !w.contains(" or "), "\(n.kind): \(w)")
        }
        let issue = p.nodes.first { $0.id.kind == .allegation }
        #expect(issue.map { CaseMapStyle.cardWord($0, professionWord: "Issue") } == "Issue")
        #expect(p.nodes.first { $0.id.kind == .moneyAccount }.map { CaseMapStyle.cardWord($0, professionWord: "Money movement") } == "Account")
    }
}
