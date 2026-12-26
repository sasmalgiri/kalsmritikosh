//
//  CaseMapMotionPlanTests.swift
//  KalsmritikoshTests
//
//  Map story P7 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.6, "Tests" under P7): no continuous motion under Reduce Motion; the
//  budgets (60 money lines, 20 pulses, 40 draw-ins); the motion clock paused when nothing moves, the window is behind or the
//  map is being panned; Replay in date order under the past-checkpoint rule; Reduce Motion's step-through. Pure.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Map story P7 — motion plan and Replay the story")
struct CaseMapMotionPlanTests {
    let c = StoryFixture.c

    /// `n` payments between two people, `k` unreviewed contradictions, and a suggested line.
    func busy(payments n: Int, contradictions k: Int) -> CaseMapProjection {
        var nodes = [S3Synth.node(c, .person, "a", .person, "A"), S3Synth.node(c, .person, "b", .person, "B")]
        var links: [CaseMapLink] = []
        for i in 0..<n {
            nodes.append(S3Synth.node(c, .moneyRecord, String(format: "m%03d", i), .money, "Payment \(i)", money: CaseMapMoney(amount: 10, currency: "USD")))
            links.append(S3Synth.link(c, .moneyFrom, StoryFixture.id(.moneyRecord, String(format: "m%03d", i)), StoryFixture.id(.person, "a")))
            links.append(S3Synth.link(c, .moneyTo, StoryFixture.id(.moneyRecord, String(format: "m%03d", i)), StoryFixture.id(.person, "b")))
        }
        for i in 0..<k { nodes.append(S3Synth.node(c, .contradiction, String(format: "x%03d", i), .contradiction, "C \(i)", review: i % 2 == 0 ? .unreviewed : .reopened)) }
        nodes.append(S3Synth.node(c, .contradiction, "settled", .contradiction, "Settled", review: .explained))
        var suggestion = S3Synth.link(c, .supports, StoryFixture.id(.person, "a"), StoryFixture.id(.person, "b"), review: .pendingReview)
        suggestion = CaseMapLink(id: suggestion.id, caseID: c, from: suggestion.from, to: suggestion.to, type: .supports, origins: suggestion.origins, sources: [],
                                 assertedBy: .model("suggested"), review: .pendingReview, status: .recorded("Suggested"), basis: "test")
        links.append(suggestion)
        return S3Synth.projection(c, nodes, links)
    }

    @Test("Reduce Motion: nothing moves continuously and the clock never runs")
    func reduceMotionStill() {
        let p = busy(payments: 5, contradictions: 3)
        let plan = CaseMapMotionPlan.plan(p, links: p.links.map(\.id), nodes: p.nodes.map(\.id), positions: [:], centre: nil,
                                          fresh: Set(p.links.map(\.id)), reduceMotion: true)
        #expect(plan == CaseMapMotionPlan.Plan() && !plan.isContinuous)
        #expect(!CaseMapMotionPlan.clockRuns(plan: plan, replayPlaying: true, windowActive: true, interacting: false, reduceMotion: true))
    }

    @Test("Budgets: at most 60 money lines (the nearest to the middle), 20 pulses, 40 draw-ins; only unreviewed contradictions pulse; suggestions drift")
    func budgets() {
        let p = busy(payments: 100, contradictions: 30)
        var positions: [CaseMapNodeID: CaseMapPlacement] = [StoryFixture.id(.person, "a"): CaseMapPlacement(point: CaseMapPoint(x: 0, y: 0)),
                                                             StoryFixture.id(.person, "b"): CaseMapPlacement(point: CaseMapPoint(x: 0, y: 0))]
        for (i, n) in p.nodes.enumerated() where n.kind == .money { positions[n.id] = CaseMapPlacement(point: CaseMapPoint(x: Double(i) * 100, y: 0)) }
        let plan = CaseMapMotionPlan.plan(p, links: p.links.map(\.id), nodes: p.nodes.map(\.id), positions: positions, centre: CaseMapPoint(x: 0, y: 0),
                                          fresh: Set(p.links.map(\.id)), reduceMotion: false)
        #expect(plan.particles.count == CaseMapMotionPlan.maxMoneyLines)
        #expect(plan.pulses.count == CaseMapMotionPlan.maxPulses && plan.drawIns.count == CaseMapMotionPlan.maxDrawIns)
        #expect(!plan.pulses.contains(StoryFixture.id(.contradiction, "settled")), "an explained contradiction is still")
        #expect(plan.shimmer.count == 1)
        // The nearest money lines to the middle of the view move first.
        let farthest = plan.particles.compactMap { p.link($0) }.compactMap { positions[$0.from]?.point.x }.max() ?? 0
        let left = p.links.filter { CaseMapStyle.isMoney($0.type) && !plan.particles.contains($0.id) }.compactMap { positions[$0.from]?.point.x }.min() ?? .infinity
        #expect(farthest <= left)
        #expect(plan.isContinuous)
    }

    @Test("The clock runs only while something moves, the window is in front and nobody pans; money flows payer → payee")
    func clock() {
        let idle = CaseMapMotionPlan.Plan()
        #expect(!CaseMapMotionPlan.clockRuns(plan: idle, replayPlaying: false, windowActive: true, interacting: false, reduceMotion: false), "nothing moves: paused")
        var moving = CaseMapMotionPlan.Plan(); moving.particles = ["x"]
        #expect(CaseMapMotionPlan.clockRuns(plan: moving, replayPlaying: false, windowActive: true, interacting: false, reduceMotion: false))
        #expect(!CaseMapMotionPlan.clockRuns(plan: moving, replayPlaying: false, windowActive: false, interacting: false, reduceMotion: false), "window behind: paused")
        #expect(!CaseMapMotionPlan.clockRuns(plan: moving, replayPlaying: false, windowActive: true, interacting: true, reduceMotion: false), "panning: paused")
        #expect(CaseMapMotionPlan.clockRuns(plan: idle, replayPlaying: true, windowActive: true, interacting: false, reduceMotion: false), "a playing replay keeps time")
        for t in stride(from: 0.0, to: 9, by: 0.37) {
            for k in 0..<3 { let f = CaseMapMotionPlan.particle(k, time: t); #expect(f >= 0 && f < 1) }
            let pulse = CaseMapMotionPlan.pulse(time: t); #expect(pulse >= 0.6 - 1e-9 && pulse <= 1 + 1e-9)
        }
        #expect(CaseMapMotionPlan.drawIn(elapsed: -1) == 0 && CaseMapMotionPlan.drawIn(elapsed: 0.3) == 0.5 && CaseMapMotionPlan.drawIn(elapsed: 5) == 1)
        let p = busy(payments: 1, contradictions: 0)
        let from = p.links.first { $0.type == .moneyFrom }, to = p.links.first { $0.type == .moneyTo }
        #expect(from.map(CaseMapMotionPlan.flowsBackward) == true && to.map(CaseMapMotionPlan.flowsBackward) == false,
                "a payer line is drawn payment → payer, so its money runs back along it")
    }

    @Test("Replay: steps in date order (ties by identity); at each step nothing dated later shows; undated items come last; the stage stays")
    func replayOrder() throws {
        let p = StoryFixture.acceptance()
        let story = CaseMapStoryLayout.layout(p, kind: .storyAtAGlance, timeZone: StoryFixture.utc)
        var r = CaseMapReplay.make(p, ids: p.nodes.map(\.id), spine: story.spine, reduceMotion: false, timeZone: StoryFixture.utc)
        let days = r.steps.compactMap(\.day)
        #expect(days == days.sorted() && Set(days).count == days.count, "one step per day, in order")
        #expect(r.steps.last?.day == nil && r.steps.last?.items.contains(StoryFixture.id(.document, "d1")) == true, "undated items last")
        #expect(r.stage.contains(StoryFixture.id(.caseFile, "case")) && r.stage.contains(StoryFixture.id(.person, "vikram")))
        #expect(r.visible == r.stage, "before the first date only the stage shows")
        let dayOf = Dictionary(uniqueKeysWithValues: (story.spine?.marks ?? []).map { ($0.id, $0.day) })
        for i in r.steps.indices {
            r.scrub(to: i)
            guard let now = r.current?.day else { continue }
            for id in r.visible.subtracting(r.stage) {
                let d = try #require(dayOf[id], "\(id.key) shown at step \(i) has a date")
                #expect(d <= now, "the past-checkpoint rule: \(id.key) dated after the step is not shown")
            }
            #expect(r.lit == Set(r.steps[i].items))
            if let x = r.current?.x, let next = r.steps.indices.contains(i + 1) ? r.steps[i + 1].x : nil { #expect(x <= next, "the playhead moves forward") }
        }
        #expect(r.steps.contains { $0.hold && $0.items.contains(StoryFixture.id(.approval, "ap")) }, "the approval's day is held longer")
    }

    @Test("Replay plays by itself, faster at 4×, holds approvals longer and stops at the end; Reduce Motion is a step-through")
    func replayStateMachine() {
        let p = StoryFixture.acceptance()
        var r = CaseMapReplay.make(p, ids: p.nodes.map(\.id), spine: nil, reduceMotion: false, timeZone: StoryFixture.utc)
        #expect(r.play() && r.playing && r.index == -1)
        #expect(r.advance(by: CaseMapReplay.stepSeconds) && r.index == 0)
        #expect(!r.advance(by: CaseMapReplay.stepSeconds / 2) && r.index == 0, "half a step: still on it")
        r.speed = 4
        r.advance(by: 1_000)
        #expect(r.atEnd && !r.playing, "it stops by itself at the last step")
        #expect(r.play() && r.index == -1, "Play after the end starts again")
        r.pause(); #expect(!r.playing && !r.advance(by: 100))
        let held = r.steps.firstIndex { $0.hold } ?? 0
        #expect(r.seconds(for: held) > r.seconds(for: r.steps.firstIndex { !$0.hold } ?? 0))
        r.scrub(to: 99); #expect(r.index == r.steps.count - 1)
        r.scrub(to: -7); #expect(r.index == -1)

        var still = CaseMapReplay.make(p, ids: p.nodes.map(\.id), spine: nil, reduceMotion: true, timeZone: StoryFixture.utc)
        #expect(!still.play() && !still.playing, "Reduce Motion: it never plays by itself")
        #expect(!still.advance(by: 100) && still.index == -1)
        still.next(); still.next()
        #expect(still.index == 1)
        still.previous()
        #expect(still.index == 0 && !still.playing)
        #expect(still.caption.hasPrefix("Step 1 of \(still.steps.count)"))
        let again = CaseMapReplay.make(p, ids: p.nodes.map(\.id), spine: nil, reduceMotion: true, timeZone: StoryFixture.utc).resumed(from: still)
        #expect(again.index == still.index && !again.playing, "a reload keeps the step")
    }
}
