//
//  CaseMapMotionPlan.swift
//  Kalsmritikosh
//
//  Map story P7 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.6): what moves on the map, PURE and testable. Motion is purposeful
//  and subtle, and every bit of it says something the static map already says in another way:
//  • money flow — three small dots travel each money line from payer to payee (4 s a loop); the arrowhead says the same;
//  • a pulse on a contradiction nobody has reviewed yet (or one reopened) — the ✕ and "Needs review" say the same;
//  • a slow drift along a suggested line that is not settled;
//  • draw-in — a line new since the person last looked strokes from its source to its target once (0.6 s);
//  • Replay the story — the case in date order, step by step (CaseMapReplay).
//  Budgets: at most 60 money lines (the nearest to the middle of the view), 20 pulses and 40 draw-ins at a time.
//  Reduce Motion: no continuous motion at all (`plan(reduceMotion: true)` is empty) and Replay is a step-through with Next
//  and Previous. The view runs its motion layer only while the plan has something to move AND the window is in front, the
//  map is not being panned, and a replay (if any) is playing — otherwise its clock is paused and costs nothing.
//

import Foundation

public nonisolated enum CaseMapMotionPlan {
    public static let maxMoneyLines = 60
    public static let maxPulses = 20
    public static let maxDrawIns = 40
    public static let particlesPerLine = 3
    /// Seconds for a dot to travel a money line once.
    public static let particlePeriod = 4.0
    /// Seconds for one pulse of an unreviewed contradiction.
    public static let pulsePeriod = 2.0
    /// Seconds for a new line to draw itself in.
    public static let drawInDuration = 0.6
    /// The motion layer's frame interval (30 a second at most).
    public static let frameInterval = 1.0 / 30

    public struct Plan: Equatable, Sendable {
        /// Money lines whose dots travel payer → payee.
        public var particles: [String] = []
        /// Contradictions not reviewed yet (or reopened): their card pulses.
        public var pulses: [CaseMapNodeID] = []
        /// Lines touching a pulsing contradiction (their ✕ pulses with it).
        public var pulseLinks: [String] = []
        /// Suggested lines not settled yet.
        public var shimmer: [String] = []
        /// Lines drawing themselves in.
        public var drawIns: [String] = []
        public init() {}
        /// Whether anything moves (the motion layer's clock runs only then).
        public var isContinuous: Bool { !particles.isEmpty || !pulses.isEmpty || !shimmer.isEmpty || !drawIns.isEmpty }
    }

    /// Whether a contradiction is waiting for the person (it pulses until it is reviewed).
    public static func awaitsReview(_ n: CaseMapNode) -> Bool { n.kind == .contradiction && n.review.awaitingReview }

    /// Whether a line is an unsettled suggestion (an AI proposal not decided yet).
    public static func isSuggestion(_ l: CaseMapLink) -> Bool {
        if case .model = l.assertedBy { return l.review.awaitingReview }
        return false
    }

    /// Whether money on this line travels against the drawn direction: a `moneyFrom` line is drawn from the payment to its
    /// payer, so its money moves from the line's end to its start.
    public static func flowsBackward(_ l: CaseMapLink) -> Bool { l.type == .moneyFrom }

    /// What moves, for the drawn lines and items. `fresh`: lines new since the person last looked that have not drawn in
    /// yet this session. `onlyMoney`: during a replay, the money lines of the step being shown (nil: every money line).
    public static func plan(_ p: CaseMapProjection, links: [String], nodes: [CaseMapNodeID],
                            positions: [CaseMapNodeID: CaseMapPlacement], centre: CaseMapPoint?,
                            fresh: Set<String> = [], onlyMoney: Set<String>? = nil, reduceMotion: Bool) -> Plan {
        var plan = Plan()
        guard !reduceMotion else { return plan }
        let drawn = links.compactMap { p.link($0) }
        func distance(_ l: CaseMapLink) -> Double {
            guard let c = centre, let a = positions[l.from]?.point, let b = positions[l.to]?.point else { return .greatestFiniteMagnitude }
            return CaseMapPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2).distance(to: c)
        }
        let money = drawn.filter { CaseMapStyle.isMoney($0.type) && (onlyMoney?.contains($0.id) ?? true) }
            .sorted { distance($0) != distance($1) ? distance($0) < distance($1) : $0.id < $1.id }
        plan.particles = money.prefix(maxMoneyLines).map(\.id)
        let pulsing = nodes.compactMap { p.node($0) }.filter(awaitsReview).map(\.id).sorted().prefix(maxPulses)
        plan.pulses = Array(pulsing)
        let pulseSet = Set(pulsing)
        plan.pulseLinks = drawn.filter { (pulseSet.contains($0.from) || pulseSet.contains($0.to)) && CaseMapStyle.link($0).marker == .cross }.map(\.id).sorted()
        plan.shimmer = drawn.filter(isSuggestion).map(\.id).sorted()
        plan.drawIns = drawn.map(\.id).filter { fresh.contains($0) }.sorted().prefix(maxDrawIns).map { $0 }
        return plan
    }

    /// Where dot `k` (of `particlesPerLine`) is along its line at `time` seconds (0 at the payer, 1 at the payee).
    public static func particle(_ k: Int, time: Double) -> Double {
        let t = time / particlePeriod + Double(k) / Double(particlesPerLine)
        return t - t.rounded(.down)
    }

    /// A pulsing card's border opacity at `time` (0.6 … 1).
    public static func pulse(time: Double) -> Double { 0.8 + 0.2 * cos(2 * .pi * time / pulsePeriod) }

    /// How far a new line has drawn itself in (0 … 1), `elapsed` seconds after it started.
    public static func drawIn(elapsed: Double) -> Double { min(1, max(0, elapsed / drawInDuration)) }

    /// The dash phase of a suggested line at `time` (a slow drift).
    public static func shimmerPhase(time: Double) -> Double { (time * 6).truncatingRemainder(dividingBy: 24) }

    /// Whether the motion layer's clock runs: something moves, the window is in front, the map is not being panned or
    /// zoomed, and the person has not asked for stillness. Otherwise it is paused (no frames, no cost).
    public static func clockRuns(plan: Plan, replayPlaying: Bool, windowActive: Bool, interacting: Bool, reduceMotion: Bool) -> Bool {
        guard !reduceMotion, windowActive, !interacting else { return false }
        return plan.isContinuous || replayPlaying
    }
}

/// "Replay the story" (§3.6): the case in date order. The question, its issues, the people and the accounts are the stage and
/// stay; every other item appears on its date (at time t only items dated on or before t show — the past-checkpoint rule);
/// items with no date appear in a last step. Lines draw when both their ends are shown. Steps holding a contradiction or an
/// approval are held a little longer. Under Reduce Motion it never plays by itself: Next and Previous step through it.
public nonisolated struct CaseMapReplay: Equatable, Sendable {
    public struct Step: Equatable, Sendable {
        /// The day (days since 1970, in each item's own zone); nil: the items with no date.
        public let day: Int?
        public let items: [CaseMapNodeID]
        /// Where the playhead stands on the spine (nil: no spine, or the undated step).
        public let x: Double?
        public let label: String
        /// Held longer: a contradiction or an approval happens here.
        public let hold: Bool
    }

    public let steps: [Step]
    public let stage: Set<CaseMapNodeID>
    public let reduceMotion: Bool
    /// The step shown (−1: only the stage, before the first date).
    public private(set) var index: Int = -1
    public private(set) var playing = false
    /// Seconds spent on the current step while playing.
    public private(set) var elapsed: Double = 0
    /// 1×, 2× or 4×.
    public var speed: Double = 1
    public static let speeds: [Double] = [1, 2, 4]
    public static let stepSeconds = 1.4
    public static let holdSeconds = 2.8

    /// Items that are the stage of the story: shown throughout a replay.
    public static func isStage(_ n: CaseMapNode) -> Bool {
        n.id.kind == .caseFile || [.question, .hypothesis, .person, .organisation].contains(n.kind) || n.id.kind == .moneyAccount
    }

    /// The replay of these items, in date order (ties by identity). `spine` gives each step its playhead position.
    public static func make(_ p: CaseMapProjection, ids: [CaseMapNodeID], spine: CaseMapStoryLayout.Spine?, reduceMotion: Bool,
                            timeZone: TimeZone = .current) -> CaseMapReplay {
        var stage = Set<CaseMapNodeID>()
        var byDay: [Int: [CaseMapNodeID]] = [:]
        var undated: [CaseMapNodeID] = []
        let marks = Dictionary((spine?.marks ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for id in ids {
            guard let n = p.node(id), n.kind != .group else { continue }
            if isStage(n) { stage.insert(id); continue }
            if let m = marks[id] { byDay[m.day, default: []].append(id) }
            else if let d = n.eventDate { byDay[Self.day(d, zone: n.dateTimeZone, timeZone: timeZone), default: []].append(id) }
            else { undated.append(id) }
        }
        var steps: [Step] = []
        for day in byDay.keys.sorted() {
            let items = (byDay[day] ?? []).sorted()
            let x = items.compactMap { marks[$0]?.x }.min()
            let first = items.compactMap { p.node($0) }.first
            let when = marks[items[0]]?.label ?? first?.dateLabel ?? ""
            let what = items.count == 1 ? (first.map { "\(CaseMapStyle.shortWord($0.kind, account: $0.id.kind == .moneyAccount)): \($0.title)" } ?? "")
                : "\(items.count) items"
            let hold = items.contains { [.contradiction, .approval].contains(p.node($0)?.kind ?? .note) }
            steps.append(Step(day: day, items: items, x: x, label: "\(when) — \(what)", hold: hold))
        }
        if !undated.isEmpty {
            steps.append(Step(day: nil, items: undated.sorted(), x: nil, label: "Items with no date — \(undated.count)", hold: false))
        }
        return CaseMapReplay(steps: steps, stage: stage, reduceMotion: reduceMotion)
    }

    init(steps: [Step], stage: Set<CaseMapNodeID>, reduceMotion: Bool) {
        self.steps = steps; self.stage = stage; self.reduceMotion = reduceMotion
    }

    /// The day an item falls on in its own zone (else `timeZone`).
    public static func day(_ d: Date, zone: String?, timeZone: TimeZone) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone.flatMap(TimeZone.init(identifier:)) ?? timeZone
        let c = cal.dateComponents([.year, .month, .day], from: d)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let at = utc.date(from: DateComponents(year: c.year, month: c.month, day: c.day)) ?? d
        return Int((at.timeIntervalSince1970 / 86_400).rounded(.down))
    }

    /// The same replay made again (the records or layout changed): it keeps its step, speed and whether it plays.
    public func resumed(from old: CaseMapReplay) -> CaseMapReplay {
        var r = self
        r.speed = old.speed
        r.index = min(old.index, steps.count - 1)
        r.playing = old.playing && !reduceMotion
        r.elapsed = 0
        return r
    }

    // MARK: State machine

    public var atEnd: Bool { index >= steps.count - 1 }
    public var current: Step? { steps.indices.contains(index) ? steps[index] : nil }

    /// Play from where it stands (from the start once it has finished). Refused under Reduce Motion: step through instead.
    @discardableResult
    public mutating func play() -> Bool {
        guard !reduceMotion, !steps.isEmpty else { return false }
        if atEnd { index = -1 }
        playing = true
        elapsed = 0
        return true
    }

    public mutating func pause() { playing = false }

    public mutating func next() {
        playing = false
        if index < steps.count - 1 { index += 1 }
        elapsed = 0
    }

    public mutating func previous() {
        playing = false
        if index > -1 { index -= 1 }
        elapsed = 0
    }

    /// The scrubber: go straight to a step (−1: the stage only).
    public mutating func scrub(to i: Int) {
        index = max(-1, min(steps.count - 1, i))
        elapsed = 0
    }

    /// How long a step is shown while playing.
    public func seconds(for step: Int) -> Double {
        let base = steps.indices.contains(step) && steps[step].hold ? Self.holdSeconds : Self.stepSeconds
        return base / max(0.25, speed)
    }

    /// Time passes while playing; returns whether the step changed. It stops by itself after the last step.
    @discardableResult
    public mutating func advance(by dt: Double) -> Bool {
        guard playing, dt > 0 else { return false }
        elapsed += dt
        var changed = false
        while playing, elapsed >= seconds(for: index) {
            elapsed -= seconds(for: index)
            if index < steps.count - 1 { index += 1; changed = true } else { playing = false; elapsed = 0 }
        }
        return changed
    }

    /// The items shown at the current step: the stage, and every step up to this one.
    public var visible: Set<CaseMapNodeID> {
        var out = stage
        if index >= 0 { for s in steps.prefix(index + 1) { out.formUnion(s.items) } }
        return out
    }

    /// The items appearing at the current step (they light up).
    public var lit: Set<CaseMapNodeID> { Set(current?.items ?? []) }

    /// "Step 3 of 12 — 12 Mar 2026 — Money: INR 10,000.00"
    public var caption: String {
        guard let s = current else { return steps.isEmpty ? "Nothing dated to replay yet" : "Before the first date — \(steps.count) step(s) to go" }
        return "Step \(index + 1) of \(steps.count) — \(s.label)"
    }
}
