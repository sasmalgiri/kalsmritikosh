//
//  CaseMapStoryViews.swift
//  Kalsmritikosh
//
//  Map story P6–P7 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.2, §3.6): the views around the Story.
//  • CaseMapMotionLayer — a second Canvas over the map, inside a TimelineView whose clock is PAUSED unless something moves,
//    the window is in front and nobody is panning (CaseMapMotionPlan.clockRuns): money dots travel payer → payee, an
//    unreviewed contradiction pulses, a new line draws itself in once, a suggestion drifts, and a playing replay's playhead
//    travels along the timeline. The static map is not redrawn for any of it. It is not created at all under Reduce Motion.
//  • CaseMapReplayBar — "Replay the story": play, pause, Previous and Next, speed and a scrubber; under Reduce Motion it is a
//    step-through (Next and Previous only). Reachable with the keyboard (⌃⌘R starts and stops it, ⌥⌘← and ⌥⌘→ step) and
//    VoiceOver; it never moves the view.
//  • CaseMapStorySpoken — what VoiceOver says for each lane and for the timeline.
//

import SwiftUI

struct CaseMapMotionLayer: View {
    /// The replay's playhead while it plays: from this step's date towards the next (screen points).
    struct Playhead: Equatable {
        let fromX: Double
        let toX: Double
        let y: Double
        let seconds: Double
        let step: Int
    }

    let map: CaseMapWorkspaceModel
    let plan: CaseMapMotionPlan.Plan
    /// Each drawn line's curve in screen points.
    let curves: [String: CaseMapCurve]
    /// Lines whose money moves from their end to their start.
    let backward: Set<String>
    let cards: [CaseMapNodeID: CGRect]
    let running: Bool
    let replayPlaying: Bool
    let playhead: Playhead?
    @State private var stepStarted: Date?
    @State private var stepSeen = Int.min

    var body: some View {
        SwiftUI.TimelineView(.animation(minimumInterval: CaseMapMotionPlan.frameInterval, paused: !running)) { timeline in
            Canvas { ctx, _ in draw(&ctx, at: timeline.date) }
                .onChange(of: timeline.date) { _, now in tick(now) }
        }
    }

    /// The replay moves on when its step has been shown long enough (the model changes only at a step's end).
    private func tick(_ now: Date) {
        guard replayPlaying, let r = map.replay, r.playing else { stepStarted = nil; return }
        guard let started = stepStarted, stepSeen == r.index else { stepStarted = now; stepSeen = r.index; return }
        let due = r.seconds(for: r.index)
        if now.timeIntervalSince(started) >= due {
            map.replay?.advance(by: due)
            stepStarted = now
            stepSeen = map.replay?.index ?? r.index
        }
    }

    private func draw(_ ctx: inout GraphicsContext, at now: Date) {
        let t = now.timeIntervalSinceReferenceDate
        let p = map.projection
        // New lines stroke themselves in from source to target.
        if let start = map.drawInStarted, let p {
            let f = CaseMapMotionPlan.drawIn(elapsed: now.timeIntervalSince(start))
            for id in plan.drawIns {
                guard let c = curves[id], let l = p.link(id) else { continue }
                var path = Path()
                path.move(to: CGPoint(x: c.start.x, y: c.start.y))
                path.addQuadCurve(to: CGPoint(x: c.end.x, y: c.end.y), control: CGPoint(x: c.control.x, y: c.control.y))
                ctx.stroke(path.trimmedPath(from: 0, to: f), with: .color(CaseMapPalette.color(CaseMapStyle.link(l).color)),
                           style: StrokeStyle(lineWidth: CaseMapStyle.link(l).width.width + 0.5, lineCap: .round))
            }
        }
        // Money moving along its lines, payer to payee.
        let mint = CaseMapPalette.color(.mint)
        for id in plan.particles {
            guard let c = curves[id] else { continue }
            for k in 0..<CaseMapMotionPlan.particlesPerLine {
                let f = CaseMapMotionPlan.particle(k, time: t)
                let pt = c.point(backward.contains(id) ? 1 - f : f)
                let dot = CGRect(x: pt.x - 3.2, y: pt.y - 3.2, width: 6.4, height: 6.4)
                ctx.fill(Path(ellipseIn: dot), with: .color(mint))
                ctx.stroke(Path(ellipseIn: dot), with: .color(.white.opacity(0.9)), lineWidth: 1)
            }
        }
        // A contradiction waiting for review pulses (its card and the ✕ on its lines).
        let pulse = CaseMapMotionPlan.pulse(time: t)
        let red = CaseMapPalette.color(.red)
        for id in plan.pulses {
            guard let r = cards[id] else { continue }
            ctx.stroke(Path(roundedRect: r.insetBy(dx: -3, dy: -3), cornerRadius: 10), with: .color(red.opacity(pulse)), lineWidth: 2.5)
        }
        for id in plan.pulseLinks {
            guard let c = curves[id] else { continue }
            let m = c.point(0.5)
            ctx.stroke(Path(ellipseIn: CGRect(x: m.x - 9, y: m.y - 9, width: 18, height: 18)), with: .color(red.opacity(pulse)), lineWidth: 2)
        }
        // A suggestion is not settled: its dashes drift slowly.
        for id in plan.shimmer {
            guard let c = curves[id] else { continue }
            var path = Path()
            path.move(to: CGPoint(x: c.start.x, y: c.start.y))
            path.addQuadCurve(to: CGPoint(x: c.end.x, y: c.end.y), control: CGPoint(x: c.control.x, y: c.control.y))
            ctx.stroke(path, with: .color(CaseMapPalette.color(.violet).opacity(0.7)),
                       style: StrokeStyle(lineWidth: 1.5, dash: [6, 6], dashPhase: CaseMapMotionPlan.shimmerPhase(time: t)))
        }
        // The replay's playhead travels towards the next date.
        if let ph = playhead, let started = stepStarted, stepSeen == ph.step, ph.seconds > 0 {
            let f = min(1, max(0, now.timeIntervalSince(started) / ph.seconds))
            let eased = f * f * (3 - 2 * f)
            let x = ph.fromX + (ph.toX - ph.fromX) * eased
            ctx.fill(Path(ellipseIn: CGRect(x: x - 4, y: ph.y - 4, width: 8, height: 8)), with: .color(.accentColor.opacity(0.8)))
        }
    }
}

/// "Replay the story" — the case in date order. Under Reduce Motion: Next and Previous only, never playing by itself.
struct CaseMapReplayBar: View {
    let map: CaseMapWorkspaceModel
    let reduceMotion: Bool

    var body: some View {
        HStack(spacing: 6) {
            if let r = map.replay {
                Button { map.replay?.previous() } label: { Label("Previous step", systemImage: "backward.end.fill") }
                    .labelStyle(.iconOnly)
                    .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                    .accessibilityLabel("Previous step")
                    .accessibilityIdentifier("case.map.replay.previous")
                    .help("The step before (⌥⌘←)")
                    .disabled(reason: r.index < 0 ? "This is the start of the story." : nil)
                if !reduceMotion {
                    Button { if r.playing { map.replay?.pause() } else { map.replay?.play() } } label: {
                        Label(r.playing ? "Pause" : "Play", systemImage: r.playing ? "pause.fill" : "play.fill")
                    }
                    .labelStyle(.iconOnly)
                    .accessibilityLabel(r.playing ? "Pause the replay" : "Play the replay")
                    .accessibilityIdentifier("case.map.replay.playPause")
                    .help(r.playing ? "Pause the replay" : "Play the replay from here")
                }
                Button { map.replay?.next() } label: { Label("Next step", systemImage: "forward.end.fill") }
                    .labelStyle(.iconOnly)
                    .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                    .accessibilityLabel("Next step")
                    .accessibilityIdentifier("case.map.replay.next")
                    .help("The next date (⌥⌘→)")
                    .disabled(reason: r.atEnd ? "This is the end of the story." : nil)
                if !reduceMotion {
                    Picker("Speed", selection: Binding(get: { map.replay?.speed ?? 1 }, set: { map.replay?.speed = $0 })) {
                        ForEach(CaseMapReplay.speeds, id: \.self) { Text("\(Int($0))×").tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                    .accessibilityLabel("Replay speed")
                }
                if !r.steps.isEmpty {
                    Slider(value: Binding(get: { Double(map.replay?.index ?? -1) }, set: { map.replay?.scrub(to: Int($0.rounded())) }),
                           in: -1...Double(max(0, r.steps.count - 1)), step: 1)
                        .frame(width: 140)
                        .accessibilityLabel("Replay position")
                        .accessibilityValue(r.caption)
                }
                Text(r.caption).font(.caption).lineLimit(2).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 340, alignment: .leading)
                    .accessibilityIdentifier("case.map.replay.caption")
                Button("Stop replay") { map.endReplay() }
                    .accessibilityIdentifier("case.map.replay.stop")
                    .keyboardShortcut("r", modifiers: [.command, .control])
                    .help("Shows the whole map again (⌃⌘R)")
            } else {
                Button { map.startReplay(reduceMotion: reduceMotion) } label: {
                    Label(reduceMotion ? "Step through the story" : "Replay the story", systemImage: "play.circle")
                }
                .keyboardShortcut("r", modifiers: [.command, .control])
                .disabled(reason: map.replayHasDates ? nil
                          : "Nothing on this map has a date yet. Dates recorded in the chronology, money and events — Auto-fill offers those found in the documents — give the replay its steps.")
                .accessibilityIdentifier("case.map.replay.start")
                .help(reduceMotion
                      ? "Shows the case in date order, one date at a time: Next and Previous move between dates (⌃⌘R). The view does not move by itself."
                      : "Plays the case in date order: each item appears on its date, and money moves on each payment as it happens (⌃⌘R). The view does not move by itself.")
            }
        }
        .buttonStyle(.bordered).controlSize(.small)
        .padding(6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Replay the story")
        .accessibilityIdentifier("case.map.replay")
    }
}

/// VoiceOver for the Story's lanes and timeline.
nonisolated enum CaseMapStorySpoken {
    static func lane(_ lane: CaseMapStoryLayout.Lane) -> String {
        let n = lane.members.count
        return n == 0 ? String(localized: "Lane: \(lane.title) — empty")
                      : String(localized: "Lane: \(lane.title) — \(String(localized: "\(n) items"))")
    }

    static func spine(_ spine: CaseMapStoryLayout.Spine) -> String {
        guard let first = spine.marks.first, let last = spine.marks.last else { return String(localized: "Timeline: nothing dated yet") }
        var s = String(localized: "Timeline: \(String(localized: "\(spine.marks.count) dated items")), from \(first.label) to \(last.label)")
        if !spine.undated.isEmpty { s += "; " + String(localized: "\(spine.undated.count) with no date to place") }
        if !spine.breaks.isEmpty { s += "; " + String(localized: "long gaps are shortened (\(spine.breaks.map(\.label).joined(separator: ", ")))") }
        return s
    }
}
