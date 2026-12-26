//
//  CaseMapCanvas.swift
//  Kalsmritikosh
//
//  Living case map, M3: the spatial map and its equivalent list.
//  • The map draws in WORLD coordinates through the view's viewport: pan (drag the background), zoom
//    (pinch or the buttons), fit everything shown, fit the selection; drag an item to move it (stored in the
//    ledger, undoable), pin/unpin, hide from this view, collapse/expand groups. Rendering is bounded: only
//    items in the visible area are drawn, at most `drawCap`, and the screen says how many were held back.
//  • Icons, text and line style carry the meaning (never colour alone); every item has the same size.
//  • The list shows exactly the same items under the same filters, with the same selection and inspector,
//    usable with the keyboard and VoiceOver.
//  Map story P1–P3 (docs/MAP_STORY_DESIGN_2026-12-09.md): each kind has its colour, shape and picture (CaseMapStyle,
//  CaseMapPalette); each line its colour, dash, arrowhead ON the target card's edge, ✕ / ✓ marker and words, bent apart
//  from the lines it shares two cards with (CaseMapEdgeGeometry). Hovering an item or a line shows its card
//  (CaseMapHoverCard) and dims what is not connected to it; Space shows the same card for the selection, the arrow keys
//  move the selection, and VoiceOver reads the same lines. Reduce Motion: the dimming changes at once.
//  Map story P6–P7: in the Story the cards are wider (a short kind word and the title on two lines), drawn over their
//  labelled lanes, with the timeline spine, its marks at their precision, drop lines and each person's thread; words on a
//  line go where they cover no card. The motion layer (CaseMapMotionLayer) moves money, pulses unreviewed contradictions and
//  draws new lines in — only while something moves, the window is in front and nobody is panning; Replay the story shows
//  the case in date order (Reduce Motion: a step-through with Next and Previous). Nothing here moves the view by itself.
//  Map story P8 (§3.7): at most 1,500 lines are drawn in view, the most important first (CaseMapScale), and the map says how
//  many were held back; zoomed right out, lines between areas are drawn as one bundle with "×n"; at the compact zoom lines of
//  one kind between two cards merge into one; with more than 400 items in view, cards of one kind in one area become a
//  bubble ("people ×37") that opens on a click. Curves come from the model's cache; hovering asks a grid index of the curves.
//

import SwiftUI

struct CaseMapCanvas: View {
    let map: CaseMapWorkspaceModel
    let projection: CaseMapProjection
    let result: CaseMapViewResult
    let repository: CaseMapRepository?
    let actor: String
    /// Map story P2 — "Add to the case" for a name found in the documents (one click; nil: not offered here).
    var addFoundName: ((CaseMapNodeID) -> Void)? = nil
    /// Map story P4 — read the case again after a line is drawn, dismissed or shown again (nil: not offered here).
    var reload: (() async -> Void)? = nil

    static let drawCap = 400
    /// Map story P8 — at most this many lines are drawn in the visible area (§3.7).
    static let linkDrawCap = CaseMapScale.linkDrawCap
    @State private var size: CGSize = .zero
    /// GUI walk 2026-12-10 — two or more notes about the view fold into one line until the person opens them.
    @State private var notesOpen = false
    @State private var dragNode: CaseMapNodeID?
    @State private var dragOffset: CGSize = .zero
    @State private var panStart: CaseMapViewport?
    /// Map story P4 — a line being drawn from a card's link handle: where it starts, and where the pointer is.
    @State private var linkDragFrom: CaseMapNodeID?
    @State private var linkDragAt: CGPoint = .zero
    @State private var zoomStart: CaseMapViewport?
    /// Map story P3 — the dwell before a card shows (300 ms).
    @State private var dwell: Task<Void, Never>?
    @State private var pendingHover: CaseMapWorkspaceModel.Selection?
    /// The card's measured height, so it is flipped and kept inside the map at the bottom edge.
    @State private var cardHeight: CGFloat = 260
    @FocusState private var focused: Bool
    @AppStorage(CaseMapPictureStyle.key, store: AppDefaults.store) private var pictureStyle = CaseMapPictureStyle.symbols.rawValue
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    /// Map story P7 — drawn as with Reduce Motion on (the off-screen pictures of a step-through); the system setting always wins.
    var stillPicture = false
    private var reduceMotion: Bool { systemReduceMotion || stillPicture }
    /// Map story P7 — the motion layer runs only while the window is in front.
    #if os(macOS)
    @Environment(\.controlActiveState) private var controlActive
    private var windowIsActive: Bool { controlActive != .inactive }
    #else
    @Environment(\.scenePhase) private var scenePhase
    private var windowIsActive: Bool { scenePhase == .active }
    #endif

    private var viewport: CaseMapViewport { map.viewport(default: openingView(size) ?? CaseMapViewport()) }
    /// The cards' size: the Story's wider cards, else the hand layout's.
    private var cardSize: CaseMapCardSize { map.cardSize }
    /// What is drawn: during a replay, only what has happened by its step (the stage, then each date in turn).
    private var shownNow: [CaseMapNodeID] {
        guard let r = map.replay else { return result.shown }
        let v = r.visible
        return result.shown.filter { v.contains($0) }
    }
    private var persona: WorkPersona? { WorkProfile.persona(forCase: map.caseID, AppDefaults.store) }
    private var caseWord: String { persona?.caseWord ?? "case" }

    /// One drawn line, in screen points.
    struct DrawnLink {
        let link: CaseMapLink
        let curve: CaseMapCurve
    }

    /// Map story P8 — one bundle drawn for several lines (between areas when zoomed right out, or to a bubble), in screen points.
    struct DrawnBundle {
        let bundle: CaseMapBundle
        let curve: CaseMapCurve
    }

    /// Map story P8 — what one drawing holds: the cards, bubbles, lines and bundles in view, and the hit-test index.
    struct Frame {
        var cull: (drawn: [CaseMapNodeID], offScreen: Int, overCap: Int)
        var clusters: [CaseMapClusterCard]
        var scene: CaseMapLinkScene
        var lines: [DrawnLink]
        var bundles: [DrawnBundle]
        var index: CaseMapEdgeIndex
    }

    var body: some View {
        GeometryReader { geo in
            let vp = viewport
            let groups = groupCards
            let frame = makeFrame(vp: vp, size: geo.size, groups: groups)
            let cull = frame.cull
            let lines = frame.lines
            let focus = focusSet(map.hovered)
            let motion = motionPlan(lines: lines, drawn: cull.drawn, vp: vp, size: geo.size)
            let running = CaseMapMotionPlan.clockRuns(plan: motion, replayPlaying: map.replay?.playing == true, windowActive: windowIsActive,
                                                      interacting: dragNode != nil || panStart != nil || zoomStart != nil, reduceMotion: reduceMotion)
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in draw(&ctx, vp: vp, drawn: cull.drawn, lines: lines, groups: groups, focus: focus, drawingIn: running ? map.drawingIn : [], frame: frame) }
                    .contentShape(Rectangle())
                    .gesture(dragGesture(vp: vp, drawn: cull.drawn))
                    .simultaneousGesture(SpatialTapGesture().onEnded { tap($0.location, vp: vp, drawn: cull.drawn, index: frame.index, groups: groups, clusters: frame.clusters) })
                    .simultaneousGesture(MagnifyGesture().onChanged { v in
                        map.hideCard()
                        let start = zoomStart ?? vp
                        if zoomStart == nil { zoomStart = vp }
                        zoom(to: start.scale * v.magnification, around: v.startLocation, from: start)
                    }.onEnded { _ in zoomStart = nil })
                    .onContinuousHover(coordinateSpace: .local) { phase in hover(phase, vp: vp, drawn: cull.drawn, index: frame.index) }
                    .focusable()
                    .focused($focused)
                    .focusEffectDisabled()
                    .onKeyPress(.space) { quickLook() }
                    .onKeyPress("l") { linkFromKeyboard(vp: vp) }
                    .onKeyPress(.escape) {
                        guard map.cardTarget != nil else { return .ignored }
                        map.hideCard(); return .handled
                    }
                    .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow]) { press in arrow(press.key, drawn: cull.drawn) }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Case map: \(cull.drawn.count) items drawn. The list shows the same items for the keyboard and VoiceOver.")
                    .accessibilityChildren { accessibilityItems(drawn: cull.drawn, groups: groups, clusters: frame.clusters, vp: vp) }
                    .accessibilityIdentifier("case.map.canvas")
                if !reduceMotion {
                    CaseMapMotionLayer(map: map, plan: motion, curves: Dictionary(lines.map { ($0.link.id, $0.curve) }, uniquingKeysWith: { a, _ in a }),
                                       backward: Set(lines.filter { CaseMapMotionPlan.flowsBackward($0.link) }.map(\.link.id)),
                                       cards: cardRects(cull.drawn, vp: vp), running: running, replayPlaying: map.replay?.playing == true,
                                       playhead: playheadTrack(vp: vp))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                if let target = map.cardTarget, let card = card(for: target) {
                    // CS6 — the card never runs past the map (over the footer): it fits the map's height, with "N more" when cut.
                    CaseMapHoverCardView(card: card, opaque: reduceTransparency, maxHeight: geo.size.height - 8)
                        .frame(width: 320, alignment: .topLeading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
                        .offset(cardOffset(target, vp: vp, size: geo.size))
                        .allowsHitTesting(false)
                        .task(id: target) { await map.loadPlaces(for: sources(of: target), database: repository?.database) }
                    // Map story P5 — a suggestion's card, pinned open (Space or the one-by-one review), carries its decisions.
                    if map.quickLook, map.suggestionReview == nil, case .link(let lid) = target, let l = projection.link(lid), CaseMapStyle.isSuggestion(l) {
                        CaseMapSuggestionActions(map: map, link: l, actor: actor, reload: { await reload?() })
                            .padding(8)
                            .frame(width: 320, alignment: .leading)
                            .background(reduceTransparency ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.regularMaterial),
                                        in: RoundedRectangle(cornerRadius: 8))
                            .offset(cardOffset(target, vp: vp, size: geo.size))
                            .offset(y: min(cardHeight + 6, max(0, geo.size.height - 110)))
                    }
                }
                CaseMapSuggestionReviewBar(map: map, projection: projection, actor: actor, reload: { await reload?() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(10)
                controls(vp: vp, geo: geo.size, cull: cull, frame: frame)
                // Map history — the legend of the changes drawn on the map.
                if let d = map.diff {
                    CaseMapDiffLegend(diff: d) { map.showDiff(nil) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: map.suggestionReview == nil ? .bottomTrailing : .topTrailing)
                        .padding(10)
                }
                // Map story P4 — the link editor, beside where the line was dropped (or the selected card, from the keyboard).
                Color.clear.frame(width: 1, height: 1)
                    .offset(x: map.linkEditor?.anchor?.x ?? geo.size.width / 2, y: map.linkEditor?.anchor?.y ?? geo.size.height / 3)
                    .popover(item: Binding(get: { map.linkEditor?.anchor != nil ? map.linkEditor : nil }, set: { map.linkEditor = $0 }), arrowEdge: .trailing) { request in
                        CaseMapLinkEditor(projection: projection, caseID: map.caseID, request: request) { draft in
                            let mode = request.mode
                            Task {
                                await map.saveFromEditor(draft, mode: mode, repository: repository, actor: actor)
                                await reload?()
                            }
                        } cancel: { map.linkEditor = nil }
                    }
                    .accessibilityHidden(true)
                CaseMapReplayBar(map: map, reduceMotion: reduceMotion)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(8)
            }
            .animation(CaseMapMotion.animation(reduceMotion: reduceMotion), value: map.hovered)
            // Map story P7 — lines new since the person last looked draw themselves in, once each this session.
            .onChange(of: map.freshLinks, initial: true) { _, fresh in
                guard !reduceMotion, !fresh.isEmpty else { return }
                map.beginDrawIn(fresh)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(Int(CaseMapMotionPlan.drawInDuration * 1000) + 100))
                    map.finishDrawIn()
                }
            }
            .onAppear { size = geo.size; map.canvasSize = (geo.size.width, geo.size.height) }
            .onChange(of: geo.size) { _, new in size = new; map.canvasSize = (new.width, new.height) }
            .clipped()
        }
    }

    // MARK: Geometry

    private func position(_ id: CaseMapNodeID) -> CaseMapPoint? {
        guard var p = map.displayPlacements[id]?.point else { return nil }
        if id == dragNode { p.x += dragOffset.width / viewport.scale; p.y += dragOffset.height / viewport.scale }
        return p
    }

    private func screen(_ p: CaseMapPoint, _ vp: CaseMapViewport) -> CaseMapPoint {
        let s = vp.toScreen(p)
        return CaseMapPoint(x: s.x, y: s.y)
    }

    /// Map story P8 — one drawing's cards, bubbles, lines and bundles. Cards in view (more than 400: cards of one kind in one
    /// area become a bubble, then at most `drawCap` cards); the lines between what is drawn at this zoom's level of detail, at
    /// most `linkDrawCap`; and a grid index over the drawn curves for hover and click.
    private func makeFrame(vp: CaseMapViewport, size: CGSize, groups: [(CaseMapGroup, CaseMapPoint)]) -> Frame {
        let rect = vp.worldRect(width: size.width, height: size.height)
        let positions = map.displayPlacements
        let inside = CaseMapLayout.cull(shownNow, positions: positions, in: rect, cap: .max, size: cardSize)
        let laneOf = storyLaneOf
        var keep = map.multiSelection
        for case .node(let id)? in [map.selection, map.hovered] { keep.insert(id) }
        let clustered = CaseMapScale.clusters(inside.drawn, in: projection, positions: positions, area: laneOf, keep: keep, expanded: map.expandedClusters)
        let capped = CaseMapLayout.cull(clustered.shown, positions: positions, in: rect, cap: Self.drawCap, size: cardSize)
        let cull = (drawn: capped.drawn, offScreen: inside.offScreen, overCap: capped.overCap)
        var clusterOf: [CaseMapNodeID: String] = [:]
        for c in clustered.clusters { for m in c.group.members { clusterOf[m] = c.id } }
        let detail = CaseMapZoomDetail.level(vp.scale)
        // Zoomed right out, the members of collapsed groups are reached by bundles to their group's card too.
        var groupOf: [CaseMapNodeID: String] = [:]
        if detail == .outline { for (g, _) in groups { for m in g.members { groupOf[m] = g.id } } }
        let drawnSet = Set(cull.drawn)
        let links = result.links.compactMap { projection.link($0) }.filter { l in
            func there(_ id: CaseMapNodeID) -> Bool { drawnSet.contains(id) || clusterOf[id] != nil || groupOf[id] != nil }
            return there(l.from) && there(l.to)
        }
        var focusLinks = Set<String>()
        if case .link(let lid)? = map.selection { focusLinks.insert(lid) }
        if case .link(let lid)? = map.hovered { focusLinks.insert(lid) }
        for case .node(let id)? in [map.selection, map.hovered] { for l in projection.links(of: id) { focusLinks.insert(l.id) } }
        let scene = CaseMapScale.scene(links, detail: detail, clusterOf: clusterOf.merging(groupOf) { a, _ in a }, area: { id in
            if let lane = laneOf[id] { return lane }
            if map.isStoryView { return "item:" + id.key }
            return positions[id].map { CaseMapScale.gridArea($0.point) }
        }, focus: focusLinks, cap: Self.linkDrawCap)
        let lines = drawnLinks(vp: vp, links: scene.lines.filter { drawnSet.contains($0.from) && drawnSet.contains($0.to) })
        let bundles = drawnBundles(scene.bundles, vp: vp, drawn: cull.drawn, clusters: clustered.clusters, groups: groups)
        let index = CaseMapEdgeIndex(lines.map { (id: $0.link.id, curve: $0.curve) })
        return Frame(cull: cull, clusters: clustered.clusters, scene: scene, lines: lines, bundles: bundles, index: index)
    }

    /// In the Story, the lane each item is in (its area for bubbles and bundles).
    private var storyLaneOf: [CaseMapNodeID: String] {
        guard map.isStoryView, let story = map.story else { return [:] }
        var out: [CaseMapNodeID: String] = [:]
        for lane in story.lanes { for m in lane.members where out[m] == nil { out[m] = lane.id } }
        return out
    }

    /// The lines between drawn items, each a curve from card edge to card edge in screen points, bent apart from the lines
    /// it shares two cards with. Map story P8: each curve is kept in world units in the model's cache (panning reuses it).
    private func drawnLinks(vp: CaseMapViewport, links: [CaseMapLink]) -> [DrawnLink] {
        let offsets = CaseMapEdgeGeometry.parallelOffsets(links)
        let hw = cardSize.width / 2, hh = cardSize.height / 2
        let bend = max(0.5, min(1.5, vp.scale))
        return links.compactMap { l in
            guard let a = position(l.from), let b = position(l.to) else { return nil }
            let offset = (offsets[l.id] ?? 0) * bend / max(vp.scale, 0.01)
            let w = (l.from == dragNode || l.to == dragNode)
                ? CaseMapEdgeGeometry.curve(from: a, to: b, halfWidth: hw, halfHeight: hh, offset: offset)
                : map.edgeCache.curve(l, from: a, to: b, halfWidth: hw, halfHeight: hh, offset: offset)
            return DrawnLink(link: l, curve: CaseMapCurve(start: screen(w.start, vp), control: screen(w.control, vp), end: screen(w.end, vp)))
        }
    }

    /// Where each bundle runs: between the middles of its two areas (a lane, a bubble, a collapsed group's card, a stretch of
    /// the map, or one card), in screen points.
    private func drawnBundles(_ bundles: [CaseMapBundle], vp: CaseMapViewport, drawn: [CaseMapNodeID], clusters: [CaseMapClusterCard],
                              groups: [(CaseMapGroup, CaseMapPoint)]) -> [DrawnBundle] {
        guard !bundles.isEmpty else { return [] }
        var anchor: [String: CaseMapPoint] = [:]
        // A lane's bundle ends at the lane's own border, not a card's size from its middle (map weak spot 2026-12-12).
        var laneHalf: [String: (w: Double, h: Double)] = [:]
        for c in clusters { anchor[c.id] = c.at }
        for (g, p) in groups { anchor[g.id] = p }
        if let story = map.isStoryView ? map.story : nil {
            for lane in story.lanes {
                anchor[lane.id] = lane.rect.center
                laneHalf[lane.id] = (lane.rect.width / 2 * vp.scale, lane.rect.height / 2 * vp.scale)
            }
        }
        var near: [String: (x: Double, y: Double, n: Double)] = [:]
        for id in drawn {
            guard let p = position(id) else { continue }
            anchor["item:" + id.key] = p
            let k = CaseMapScale.gridArea(p)
            let e = near[k] ?? (0, 0, 0)
            near[k] = (e.x + p.x, e.y + p.y, e.n + 1)
        }
        for (k, e) in near where anchor[k] == nil && e.n > 0 { anchor[k] = CaseMapPoint(x: e.x / e.n, y: e.y / e.n) }
        let hw = cardSize.width / 2 * vp.scale, hh = cardSize.height / 2 * vp.scale
        return bundles.compactMap { b in
            guard let a = anchor[b.from], let z = anchor[b.to] else { return nil }
            return DrawnBundle(bundle: b, curve: CaseMapEdgeGeometry.curve(from: screen(a, vp), half: laneHalf[b.from] ?? (hw, hh),
                                                                           to: screen(z, vp), half: laneHalf[b.to] ?? (hw, hh)))
        }
    }

    /// What stays bright while something is hovered: the item and what it is linked to, or the line and its two ends.
    private func focusSet(_ target: CaseMapWorkspaceModel.Selection?) -> (nodes: Set<CaseMapNodeID>, links: Set<String>)? {
        switch target {
        case .node(let id)?:
            let ls = projection.links(of: id)
            return (Set([id] + ls.flatMap { [$0.from, $0.to] }), Set(ls.map(\.id)))
        case .link(let lid)?:
            guard let l = projection.link(lid) else { return nil }
            return ([l.from, l.to], [lid])
        case nil: return nil
        }
    }

    // MARK: Drawing

    private func draw(_ ctx: inout GraphicsContext, vp: CaseMapViewport, drawn: [CaseMapNodeID], lines: [DrawnLink],
                      groups: [(CaseMapGroup, CaseMapPoint)], focus: (nodes: Set<CaseMapNodeID>, links: Set<String>)?,
                      drawingIn: Set<String> = [], frame: Frame) {
        let selected = map.selection
        let detail = CaseMapZoomDetail.level(vp.scale)
        let largest = CaseMapStyle.largestAmounts(projection)
        let arrowScale = max(0.7, min(1.3, vp.scale))
        var labels: [(text: String, curve: CaseMapCurve, money: Bool, color: Color, dim: Bool, force: Bool)] = []
        // Map story P6 — the Story's lanes, slots and timeline, behind everything.
        if let story = map.isStoryView ? map.story : nil { drawStory(&ctx, story, vp: vp, drawn: drawn, focus: focus) }
        // Map story P8 — bundles (zoomed right out, or to a bubble): one line with "×n" for the lines it stands for.
        for b in frame.bundles {
            let c = b.curve
            var path = Path()
            path.move(to: CGPoint(x: c.start.x, y: c.start.y))
            path.addQuadCurve(to: CGPoint(x: c.end.x, y: c.end.y), control: CGPoint(x: c.control.x, y: c.control.y))
            let width = 1.25 + min(4, log2(Double(max(1, b.bundle.count))))
            ctx.stroke(path, with: .color(Color.secondary.opacity(focus == nil ? 0.7 : 0.35)), style: StrokeStyle(lineWidth: width, lineCap: .round))
            labels.append((b.bundle.label, c, false, .secondary, focus != nil, true))
        }
        // Lines first (under the cards); each ends ON its target card's edge, where its arrowhead is.
        for d in lines where !drawingIn.contains(d.link.id) {
            let l = d.link, c = d.curve
            let st = CaseMapStyle.link(l)
            let isSel = selected == .link(l.id)
            let touched = isSel || selected == .node(l.from) || selected == .node(l.to) || focus?.links.contains(l.id) == true
            let dim = focus.map { !$0.links.contains(l.id) } ?? false
            let base = CaseMapPalette.color(st.color)
            // Map story P5 — a suggestion is drawn over its type at 70 % (it is not settled).
            let opacity = (dim ? 0.35 : (st.quiet && !touched ? 0.55 : 1)) * (CaseMapStyle.isSuggestion(l) && !touched ? 0.7 : 1)
            let colour: Color = isSel ? .accentColor : base.opacity(opacity)
            var path = Path()
            path.move(to: CGPoint(x: c.start.x, y: c.start.y))
            path.addQuadCurve(to: CGPoint(x: c.end.x, y: c.end.y), control: CGPoint(x: c.control.x, y: c.control.y))
            let width = CaseMapStyle.width(l, in: projection, largest: largest, selected: isSel) + (focus?.links.contains(l.id) == true ? 0.75 : 0)
            ctx.stroke(path, with: .color(colour), style: StrokeStyle(lineWidth: width, lineCap: .round, dash: CaseMapStyle.dash(l).map { CGFloat($0) }))
            // Map story P8 — arrowheads from the standard zoom (money keeps its direction at the compact zoom too).
            if st.arrowhead != .none, detail >= .standard || (detail > .outline && CaseMapStyle.isMoney(l.type)) {
                let size = (st.arrowhead == .filled ? 11.0 : 8.0) * arrowScale + (CaseMapStyle.isMoney(l.type) ? width / 2 : 0)
                let pts = CaseMapEdgeGeometry.arrowhead(c, length: size, halfWidth: size * 0.5)
                var head = Path()
                head.move(to: CGPoint(x: pts[0].x, y: pts[0].y))
                head.addLine(to: CGPoint(x: pts[1].x, y: pts[1].y)); head.addLine(to: CGPoint(x: pts[2].x, y: pts[2].y)); head.closeSubpath()
                ctx.fill(head, with: .color(colour))
            }
            if st.marker != .none, detail > .outline {
                let m = c.point(0.5)
                let r = 7 * arrowScale
                let disc = Path(ellipseIn: CGRect(x: m.x - r, y: m.y - r, width: 2 * r, height: 2 * r))
                ctx.fill(disc, with: .color(Color(nsColor: .controlBackgroundColor)))
                ctx.stroke(disc, with: .color(colour), lineWidth: 1.5)
                var mark = Path()
                if st.marker == .sparkle {
                    // Map story P5 — a suggestion's sparkle (the words "suggested" are on the line and in its card).
                    var img = ctx.resolve(Image(systemName: "sparkles"))
                    img.shading = .color(colour)
                    ctx.draw(img, in: CGRect(x: m.x - r * 0.75, y: m.y - r * 0.75, width: r * 1.5, height: r * 1.5))
                } else if st.marker == .cross {
                    mark.move(to: CGPoint(x: m.x - r * 0.45, y: m.y - r * 0.45)); mark.addLine(to: CGPoint(x: m.x + r * 0.45, y: m.y + r * 0.45))
                    mark.move(to: CGPoint(x: m.x + r * 0.45, y: m.y - r * 0.45)); mark.addLine(to: CGPoint(x: m.x - r * 0.45, y: m.y + r * 0.45))
                } else {
                    mark.move(to: CGPoint(x: m.x - r * 0.5, y: m.y)); mark.addLine(to: CGPoint(x: m.x - r * 0.1, y: m.y + r * 0.4))
                    mark.addLine(to: CGPoint(x: m.x + r * 0.5, y: m.y - r * 0.4))
                }
                ctx.stroke(mark, with: .color(colour), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
            // Words on the line: always the amount on money; the verb at standard zoom; structure lines only when touched.
            // Map story P8: at the compact zoom a merged line says how many it stands for ("×3"; money "3 payments").
            let money = CaseMapStyle.isMoney(l.type)
            let mergedCount = frame.scene.merged[l.id]
            if let n = mergedCount, detail == .compact, !isSel {
                labels.append((money ? "\(n) payments" : "×\(n)", c, money, base, dim, focus?.links.contains(l.id) == true))
            } else if (detail.showsLinkLabels && (!st.quiet || touched)) || (money && detail > .outline) || isSel {
                var words = CaseMapHoverCard.worded(CaseMapStyle.label(l, in: projection), caseWord: caseWord)
                // In the Story the amount and its day stand on two short lines, so they fit between the money columns.
                if money, map.isStoryView { words = words.replacingOccurrences(of: " · ", with: "\n") }
                labels.append((words, c, money, base, dim, isSel || focus?.links.contains(l.id) == true))
            }
        }
        // Map history — under the cards: withdrawn lines as faded dashed ghosts, and a faint arrow from where a card was.
        if let d = map.diff { drawDiffUnder(&ctx, d, vp: vp, drawn: drawn, lines: lines) }
        // Cards: the kind's colour, shape and picture; the state symbol; the title.
        let w = cardSize.width * vp.scale, h = cardSize.height * vp.scale
        let lit = map.replay?.lit ?? []
        let lawyer = persona == .lawyer
        let emoji = pictureStyle == CaseMapPictureStyle.emoji.rawValue
        let cardBoxes: [CGRect] = drawn.compactMap { id in
            position(id).map { p in let c = vp.toScreen(p); return CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h) }
        }
        for id in drawn {
            guard let n = projection.node(id), let p = position(id) else { continue }
            let c = vp.toScreen(p)
            let box = CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
            let st = CaseMapStyle.node(n, lawyer: lawyer)
            let kindColour = CaseMapPalette.color(st.color)
            let isSel = selected == .node(id)
            let isHover = map.hovered == .node(id)
            let dim = focus.map { !$0.nodes.contains(id) } ?? false
            var ctx = ctx
            ctx.opacity = (dim ? 0.35 : 1) * (st.faded ? 0.6 : 1)
            let shape = Self.outline(st.shape, box, scale: vp.scale)
            ctx.fill(shape, with: .color(CaseMapPalette.cardFill(st.color)))
            if st.shape == .statusBar {
                let bar = Path(roundedRect: CGRect(x: box.minX, y: box.minY, width: 5 * vp.scale, height: box.height), cornerRadius: 2)
                ctx.fill(bar, with: .color(n.workBlocked ? CaseMapPalette.color(.red) : (n.workOpen == false ? CaseMapPalette.color(.green) : kindColour)))
            }
            if st.shape == .dateTab {
                ctx.fill(Path(roundedRect: CGRect(x: box.minX + 10 * vp.scale, y: box.minY - 5 * vp.scale, width: 34 * vp.scale, height: 7 * vp.scale), cornerRadius: 2),
                           with: .color(kindColour))
            }
            if st.shape == .foldedCorner {
                var fold = Path()
                let f = 12 * vp.scale
                fold.move(to: CGPoint(x: box.maxX - f, y: box.minY)); fold.addLine(to: CGPoint(x: box.maxX - f, y: box.minY + f))
                fold.addLine(to: CGPoint(x: box.maxX, y: box.minY + f))
                ctx.stroke(fold, with: .color(kindColour.opacity(0.6)), lineWidth: 1)
            }
            let border = isSel ? 3.0 : (isHover ? 2.0 : (st.shape == .titleCard ? 2.5 : 1.0))
            ctx.stroke(shape, with: .color(isSel ? .accentColor : kindColour.opacity(isHover || st.shape == .titleCard ? 1 : 0.6)),
                         style: StrokeStyle(lineWidth: border, dash: st.dashed ? [4, 3] : []))
            // MAP-07 — a record in the chosen date/amount range; MAP-09 — a record chosen with others.
            if map.isInSubset(id) {
                ctx.stroke(Path(roundedRect: box.insetBy(dx: -4, dy: -4), cornerRadius: 10 * vp.scale), with: .color(.accentColor), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
            }
            if map.multiSelection.contains(id) {
                ctx.draw(Image(systemName: "checkmark.circle.fill"), in: CGRect(x: box.minX - 6, y: box.minY - 6, width: 14, height: 14))
            }
            guard detail > .outline else { continue }
            let fs = max(8, 11 * vp.scale)
            let icon = CGRect(x: box.minX + 8 * vp.scale, y: box.minY + 6 * vp.scale, width: 14 * vp.scale, height: 14 * vp.scale)
            if emoji {
                ctx.draw(Text(st.emoji).font(.system(size: 12 * vp.scale)), at: CGPoint(x: icon.midX, y: icon.midY))
            } else {
                var img = ctx.resolve(Image(systemName: st.symbol))
                img.shading = .color(kindColour)
                ctx.draw(img, in: icon)
            }
            if st.shape == .notched {
                ctx.draw(Text("✕").font(.system(size: fs * 0.9, weight: .bold)).foregroundStyle(kindColour), at: CGPoint(x: box.maxX - 34 * vp.scale, y: box.minY + 12 * vp.scale))
            }
            ctx.draw(Image(systemName: n.status.kind.symbol), in: CGRect(x: box.maxX - 20 * vp.scale, y: box.minY + 6 * vp.scale, width: 13 * vp.scale, height: 13 * vp.scale))
            if map.displayPlacements[id]?.pinned == true {
                ctx.draw(Image(systemName: "pin.fill"), in: CGRect(x: box.maxX - 36 * vp.scale, y: box.minY + 6 * vp.scale, width: 11 * vp.scale, height: 11 * vp.scale))
            }
            // Map story P6 — a short kind word beside the picture ("Person", not "Person or…"); the full name is in the card.
            let kindWord = st.faded ? String(localized: "map.short.found", defaultValue: "Found in documents", table: "Shell", bundle: L10n.bundle, comment: "Case map: the kind word on a faded card of a name found in the documents.")
                : CaseMapStyle.cardWord(n, professionWord: CaseMapPersonaLabels.label(n.kind, persona: persona?.applicationID))
            ctx.draw(Text(kindWord).font(.system(size: fs * 0.8, weight: .medium)).foregroundStyle(kindColour),
                     in: CGRect(x: box.minX + 26 * vp.scale, y: box.minY + 5 * vp.scale, width: w - 64 * vp.scale, height: fs * 1.15))
            // MAP-02 — at close zoom the card shows more of the same record (state, date, amount, sources, first line).
            let extra = CaseMapZoomDetail.cardLines(n, at: detail)
            let fold = result.folds[id]
            let reserved = (extra.isEmpty ? 0 : 0.45) + (fold == nil ? 0 : 0.18)
            // The title on up to two lines (the Story's cards are tall enough for both).
            let titleHeight = min((h - 24 * vp.scale) * (1 - reserved), fs * 2.6)
            ctx.draw(Text(n.title).font(.system(size: fs, weight: st.shape == .titleCard ? .semibold : .medium)),
                       in: CGRect(x: box.minX + 8 * vp.scale, y: box.minY + 21 * vp.scale, width: w - 16 * vp.scale, height: titleHeight))
            // Map story P6 — a word the layout puts on the card ("One source"); P7 — a contradiction waiting for review says so
            // in words when nothing pulses (Reduce Motion).
            let badge = map.isStoryView ? map.story?.badges[id] : nil
            let needsReview = reduceMotion && CaseMapMotionPlan.awaitsReview(n) ? "Needs review" : nil
            if let word = needsReview ?? badge {
                let t = ctx.resolve(Text(word).font(.caption2.weight(.semibold)).foregroundStyle(needsReview != nil ? CaseMapPalette.color(.red) : .secondary))
                let sz = t.measure(in: CGSize(width: w, height: 30))
                let pill = CGRect(x: box.maxX - sz.width - 10 * vp.scale, y: box.maxY - sz.height - 3, width: sz.width + 6, height: sz.height + 2)
                ctx.fill(Path(roundedRect: pill, cornerRadius: pill.height / 2), with: .color(Color(nsColor: .windowBackgroundColor).opacity(0.9)))
                ctx.draw(t, at: CGPoint(x: pill.midX, y: pill.midY))
            }
            // Map story P7 — what this replay step brings lights up.
            if lit.contains(id) {
                ctx.stroke(Self.outline(st.shape, box.insetBy(dx: -3, dy: -3), scale: vp.scale), with: .color(.accentColor.opacity(0.85)), lineWidth: 3)
            }
            if !extra.isEmpty {
                ctx.draw(Text(extra.joined(separator: "\n")).font(.system(size: max(7, 7 * vp.scale))).foregroundStyle(.secondary),
                           in: CGRect(x: box.minX + 8 * vp.scale, y: box.minY + h * 0.5, width: w - 16 * vp.scale, height: h * 0.32))
            }
            // MAP-04 — a folded branch says what it holds, including what is new, blocked or waiting for review.
            if let fold {
                ctx.draw(Text("▸ " + fold.label).font(.system(size: max(7, 8 * vp.scale), weight: .semibold)),
                           in: CGRect(x: box.minX + 8 * vp.scale, y: box.maxY - 14 * vp.scale, width: w - 16 * vp.scale, height: 12 * vp.scale))
            }
        }
        // Map history — over the cards: added (green), changed (amber) and moved (a dashed outline), and withdrawn items as ghosts.
        if let d = map.diff { drawDiffOver(&ctx, d, vp: vp, drawn: drawn, lines: lines) }
        // Words on the lines, over everything, on a pill so they read over lines and cards. Map story P6: each goes where it
        // covers no card and no other words — the middle of its line, further along it, or just above or below it; a line
        // with nowhere free keeps its words for hover or selection (the card and the list say the same words). Money first.
        let cardRects = cardBoxes.map { CaseMapRect(minX: $0.minX, minY: $0.minY, maxX: $0.maxX, maxY: $0.maxY) }
        var placed: [CaseMapRect] = []
        for label in labels.sorted(by: { ($0.force ? 0 : $0.money ? 1 : 2) < ($1.force ? 0 : $1.money ? 1 : 2) }) {
            var t = ctx
            t.opacity = label.dim ? 0.35 : 1
            let text = Text(label.text).font(label.money ? .caption.weight(.semibold) : .caption2).foregroundStyle(label.money ? label.color : .primary)
            let resolved = t.resolve(text)
            let sz = resolved.measure(in: CGSize(width: 260, height: 60))
            let pw = sz.width + 8, ph = sz.height + 2
            let at: CaseMapPoint
            if let free = CaseMapEdgeGeometry.labelPlacement(label.curve, width: pw, height: ph, avoiding: cardRects, labels: placed) { at = free }
            else if label.force { at = label.curve.point(0.5) }
            else { continue }
            let pill = CGRect(x: at.x - pw / 2, y: at.y - ph / 2, width: pw, height: ph)
            placed.append(CaseMapRect(minX: pill.minX, minY: pill.minY, maxX: pill.maxX, maxY: pill.maxY))
            t.fill(Path(roundedRect: pill, cornerRadius: 4), with: .color(Color(nsColor: .windowBackgroundColor).opacity(0.9)))
            t.stroke(Path(roundedRect: pill, cornerRadius: 4), with: .color(label.color.opacity(0.4)), lineWidth: 0.5)
            t.draw(resolved, at: CGPoint(x: at.x, y: at.y))
        }
        // Map story P4 — the link handle on the hovered or selected card, and the line being drawn from it.
        if let from = linkDragFrom, let a = handleCentre(from, vp: vp) {
            var band = Path(); band.move(to: a); band.addLine(to: linkDragAt)
            ctx.stroke(band, with: .color(.accentColor), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [6, 4]))
        }
        for id in handleItems(drawn) {
            guard let c = handleCentre(id, vp: vp) else { continue }
            let r = Self.handleRadius
            let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
            ctx.fill(disc, with: .color(Color(nsColor: .controlBackgroundColor)))
            ctx.stroke(disc, with: .color(.accentColor), lineWidth: 1.5)
            var img = ctx.resolve(Image(systemName: "link"))
            img.shading = .color(.accentColor)
            ctx.draw(img, in: CGRect(x: c.x - r * 0.6, y: c.y - r * 0.6, width: r * 1.2, height: r * 1.2))
        }
        // Collapsed groups: one card each, at the centre of what they hold, with the count.
        for (g, p) in groups {
            let c = vp.toScreen(p)
            let box = CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
            let shape = Path(roundedRect: box, cornerRadius: 12 * vp.scale)
            ctx.fill(shape, with: .color(.secondary.opacity(0.12)))
            ctx.stroke(shape, with: .color(.secondary), style: StrokeStyle(lineWidth: 1, dash: [6, 3]))
            if vp.scale > 0.3 {
                ctx.draw(Image(systemName: "square.stack.3d.up"), in: CGRect(x: box.minX + 6 * vp.scale, y: box.minY + 6 * vp.scale, width: 14 * vp.scale, height: 14 * vp.scale))
                ctx.draw(Text("\(g.title) — \(g.members.count) (collapsed)").font(.system(size: max(8, 11 * vp.scale), weight: .medium)),
                         in: CGRect(x: box.minX + 24 * vp.scale, y: box.minY + 6 * vp.scale, width: w - 30 * vp.scale, height: h - 10 * vp.scale))
            }
        }
        // Map story P8 — bubbles: cards of one kind in one area, one card with the count; a click opens it.
        for cl in frame.clusters {
            let c = vp.toScreen(cl.at)
            let box = CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
            let kindColour = CaseMapPalette.color(cl.group.kind.map { CaseMapStyle.node(kind: $0).color } ?? .secondary)
            let shape = Path(roundedRect: box, cornerRadius: h / 2)
            ctx.fill(shape, with: .color(kindColour.opacity(0.16)))
            ctx.stroke(shape, with: .color(kindColour), style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
            let fs = max(8, 12 * vp.scale)
            if let k = cl.group.kind {
                var img = ctx.resolve(Image(systemName: k.symbol))
                img.shading = .color(kindColour)
                ctx.draw(img, in: CGRect(x: box.minX + 10 * vp.scale, y: c.y - 7 * vp.scale, width: 14 * vp.scale, height: 14 * vp.scale))
            }
            ctx.draw(Text(cl.group.title).font(.system(size: fs, weight: .semibold)), at: CGPoint(x: c.x + 8 * vp.scale, y: c.y), anchor: .center)
        }
    }

    // MARK: Map story P4: the link handle

    static let handleRadius: CGFloat = 8
    /// How far from the handle's centre a press still takes the handle.
    static let handleGrabRadius: CGFloat = 16

    /// The items that show the link handle: the hovered or selected item, when a line can be drawn from it by hand.
    private func handleItems(_ drawn: [CaseMapNodeID]) -> [CaseMapNodeID] {
        guard !map.isHistorical, map.replay == nil, !projection.isClosed else { return [] }
        var out: [CaseMapNodeID] = []
        for case .node(let id)? in [map.hovered, map.selection] where CaseMapRecordKind.linkable.contains(id.kind) && drawn.contains(id) && !out.contains(id) {
            out.append(id)
        }
        if let from = linkDragFrom, !out.contains(from) { out.append(from) }
        return out
    }

    /// The handle's centre: on the card's right edge, in screen points.
    private func handleCentre(_ id: CaseMapNodeID, vp: CaseMapViewport) -> CGPoint? {
        guard let p = position(id) else { return nil }
        let c = vp.toScreen(p)
        return CGPoint(x: c.x + cardSize.width / 2 * vp.scale, y: c.y)
    }

    /// The item whose handle is under the point (nil: none).
    private func handle(at location: CGPoint, vp: CaseMapViewport, drawn: [CaseMapNodeID]) -> CaseMapNodeID? {
        handleItems(drawn).first { id in
            guard let c = handleCentre(id, vp: vp) else { return false }
            // GUI walk 2026-12-10: a press a few points off the 16 pt circle moved the card instead of drawing a line. The
            // handle takes presses up to 16 pt from its centre (half of that zone lies on the card's own right edge).
            return hypot(c.x - location.x, c.y - location.y) <= Self.handleGrabRadius
        }
    }

    /// CS6 — "Not a name" on a found name, then the map is read again.
    private func markNotAName(_ id: CaseMapNodeID) {
        Task {
            await map.markNotAName(id, repository: repository, actor: actor)
            await reload?()
        }
    }

    /// L — the keyboard path: the link editor for the selected item, choosing the other item from a list.
    private func linkFromKeyboard(vp: CaseMapViewport) -> KeyPress.Result {
        guard case .node(let id)? = map.selection else { return .ignored }
        return map.startLinkFromCommand(id, anchor: handleCentre(id, vp: vp)) ? .handled : .ignored
    }

    // MARK: Map story P6: the Story's lanes, slots and timeline

    private func rect(_ r: CaseMapRect, _ vp: CaseMapViewport) -> CGRect {
        let a = vp.toScreen(CaseMapPoint(x: r.minX, y: r.minY)), b = vp.toScreen(CaseMapPoint(x: r.maxX, y: r.maxY))
        return CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y)
    }

    private func drawStory(_ ctx: inout GraphicsContext, _ story: CaseMapStoryLayout.Result, vp: CaseMapViewport, drawn: [CaseMapNodeID],
                           focus: (nodes: Set<CaseMapNodeID>, links: Set<String>)?) {
        let s = vp.scale
        let ink = Color.secondary
        // Lanes: a soft area with its name at the top left (a visual group — it states nothing).
        for lane in story.lanes {
            let r = rect(lane.rect, vp)
            let shape = Path(roundedRect: r, cornerRadius: 12 * s)
            switch lane.style {
            case .bone: ctx.fill(shape, with: .color(CaseMapPalette.color(.orange).opacity(0.05)))
            case .tray: ctx.fill(shape, with: .color(ink.opacity(0.03)))
            case .band, .events: ctx.fill(shape, with: .color(ink.opacity(0.06)))
            }
            ctx.stroke(shape, with: .color(ink.opacity(0.28)), style: StrokeStyle(lineWidth: 1, dash: lane.style == .tray ? [5, 4] : []))
            // GUI walk 2026-12-10: a narrow lane's long title ran over the next lane's ("Money — who paid… Documents and
            // evidence" printed over each other). The title is kept inside its own lane; the full title is read by VoiceOver.
            ctx.drawLayer { ctx in
                ctx.clip(to: Path(CGRect(x: r.minX, y: r.minY, width: max(0, r.width - 6 * s), height: 30 * s)))
                ctx.draw(Text(lane.title).font(.system(size: max(8, 12 * s), weight: .semibold)).foregroundStyle(ink), at: CGPoint(x: r.minX + 10 * s, y: r.minY + 15 * s), anchor: .leading)
            }
        }
        // Empty slots: nothing is recorded here yet.
        for slot in story.slots {
            let r = rect(slot.rect, vp)
            ctx.stroke(Path(roundedRect: r, cornerRadius: 8 * s), with: .color(ink.opacity(0.45)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            ctx.draw(Text(slot.text).font(.system(size: max(7, 10 * s))).foregroundStyle(ink), in: r.insetBy(dx: 8 * s, dy: 8 * s))
        }
        // Map story P8 — a red ✕ where the records name alternatives the app does not settle (a child with more than two parents).
        for cf in story.conflicts {
            let c = vp.toScreen(cf.at)
            let r = max(7, 10 * s)
            let disc = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
            ctx.fill(disc, with: .color(Color(nsColor: .controlBackgroundColor)))
            ctx.stroke(disc, with: .color(CaseMapPalette.color(.red)), lineWidth: 1.5)
            var mark = Path()
            mark.move(to: CGPoint(x: c.x - r * 0.45, y: c.y - r * 0.45)); mark.addLine(to: CGPoint(x: c.x + r * 0.45, y: c.y + r * 0.45))
            mark.move(to: CGPoint(x: c.x + r * 0.45, y: c.y - r * 0.45)); mark.addLine(to: CGPoint(x: c.x - r * 0.45, y: c.y + r * 0.45))
            ctx.stroke(mark, with: .color(CaseMapPalette.color(.red)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
        // The fishbone's spine, to the head.
        if let f = story.fishSpine {
            let a = vp.toScreen(f.from), b = vp.toScreen(f.to)
            var p = Path(); p.move(to: CGPoint(x: a.x, y: a.y)); p.addLine(to: CGPoint(x: b.x, y: b.y))
            ctx.stroke(p, with: .color(ink.opacity(0.6)), lineWidth: 3)
        }
        guard let spine = story.spine else { return }
        let y = vp.toScreen(CaseMapPoint(x: 0, y: spine.y)).y
        let x0 = vp.toScreen(CaseMapPoint(x: spine.minX, y: 0)).x, x1 = vp.toScreen(CaseMapPoint(x: spine.maxX, y: 0)).x
        // Drop lines: each dated card to its mark (faint; bright for what is hovered, selected or lit in a replay).
        let lit = map.replay?.lit ?? []
        let drawnSet = Set(drawn)
        for m in spine.marks where drawnSet.contains(m.id) {
            guard let c = map.displayPlacements[m.id]?.point else { continue }
            let top = vp.toScreen(CaseMapPoint(x: c.x, y: c.y + cardSize.height / 2))
            let mx = vp.toScreen(CaseMapPoint(x: m.x, y: 0)).x
            var p = Path(); p.move(to: CGPoint(x: top.x, y: top.y)); p.addLine(to: CGPoint(x: mx, y: y - 4))
            let bright = focus?.nodes.contains(m.id) == true || map.selection == .node(m.id) || lit.contains(m.id)
            ctx.stroke(p, with: .color(ink.opacity(bright ? 0.7 : 0.16)), style: StrokeStyle(lineWidth: bright ? 1.2 : 0.75, dash: [2, 3]))
        }
        var axis = Path(); axis.move(to: CGPoint(x: x0, y: y)); axis.addLine(to: CGPoint(x: x1, y: y))
        ctx.stroke(axis, with: .color(ink.opacity(0.7)), lineWidth: 2)
        ctx.draw(Text("Timeline").font(.system(size: max(8, 11 * s), weight: .semibold)).foregroundStyle(ink), at: CGPoint(x: x0, y: y - 12 * s), anchor: .leading)
        // Marks at their recorded precision: a day is a dot, a month, a year or a range a bar, an approximate date a soft bar.
        for m in spine.marks {
            let mx = vp.toScreen(CaseMapPoint(x: m.x, y: 0)).x, ex = vp.toScreen(CaseMapPoint(x: m.endX, y: 0)).x
            let colour = CaseMapPalette.color(projection.node(m.id).map { CaseMapStyle.node($0).color } ?? .secondary)
            let on = drawnSet.contains(m.id)
            switch m.shape {
            case .dot:
                ctx.fill(Path(ellipseIn: CGRect(x: mx - 4.5, y: y - 4.5, width: 9, height: 9)), with: .color(colour.opacity(on ? 1 : 0.35)))
            case .bar:
                ctx.fill(Path(roundedRect: CGRect(x: mx, y: y - 3.5, width: max(4, ex - mx), height: 7), cornerRadius: 3.5), with: .color(colour.opacity(on ? 0.85 : 0.3)))
            case .fuzzy:
                ctx.fill(Path(roundedRect: CGRect(x: mx, y: y - 3.5, width: max(10, ex - mx), height: 7), cornerRadius: 3.5),
                         with: .linearGradient(Gradient(colors: [colour.opacity(on ? 0.85 : 0.3), colour.opacity(0.05)]),
                                               startPoint: CGPoint(x: mx, y: y), endPoint: CGPoint(x: max(mx + 10, ex), y: y)))
            }
        }
        // Dates written under the spine, and the breaks where a long gap was shortened.
        for t in spine.ticks {
            let tx = vp.toScreen(CaseMapPoint(x: t.x, y: 0)).x
            var p = Path(); p.move(to: CGPoint(x: tx, y: y + 5)); p.addLine(to: CGPoint(x: tx, y: y + 9))
            ctx.stroke(p, with: .color(ink), lineWidth: 1)
            ctx.draw(Text(t.label).font(.system(size: max(7, 10 * s))).foregroundStyle(ink), at: CGPoint(x: tx, y: y + 17 * max(0.7, s)))
        }
        for b in spine.breaks {
            let bx = vp.toScreen(CaseMapPoint(x: b.x, y: 0)).x
            var p = Path()
            p.move(to: CGPoint(x: bx - 5, y: y + 6)); p.addLine(to: CGPoint(x: bx - 1, y: y - 6))
            p.move(to: CGPoint(x: bx + 1, y: y + 6)); p.addLine(to: CGPoint(x: bx + 5, y: y - 6))
            ctx.stroke(p, with: .color(ink), lineWidth: 1.5)
            ctx.draw(Text(b.label).font(.system(size: max(7, 9 * s))).foregroundStyle(ink), at: CGPoint(x: bx, y: y - 13 * max(0.7, s)))
        }
        // R10 — each person's thread: their dated items joined in date order, under the spine.
        for th in spine.threads {
            let ty = vp.toScreen(CaseMapPoint(x: 0, y: th.y)).y
            let xs = th.xs.map { vp.toScreen(CaseMapPoint(x: $0, y: 0)).x }
            guard let first = xs.first, let last = xs.last else { continue }
            let teal = CaseMapPalette.color(.teal)
            let bright = focus?.nodes.contains(th.person) == true || map.selection == .node(th.person)
            var p = Path(); p.move(to: CGPoint(x: first, y: ty)); p.addLine(to: CGPoint(x: last, y: ty))
            ctx.stroke(p, with: .color(teal.opacity(bright ? 0.9 : 0.45)), lineWidth: bright ? 2 : 1.2)
            for x in xs {
                var chevron = Path()
                chevron.move(to: CGPoint(x: x - 3, y: ty - 3)); chevron.addLine(to: CGPoint(x: x + 1, y: ty)); chevron.addLine(to: CGPoint(x: x - 3, y: ty + 3))
                ctx.stroke(chevron, with: .color(teal), lineWidth: 1.2)
            }
            ctx.draw(Text(th.title).font(.system(size: max(7, 9 * s))).foregroundStyle(teal), at: CGPoint(x: first - 6, y: ty), anchor: .trailing)
        }
        if !spine.undated.isEmpty {
            ctx.draw(Text("No date: \(spine.undated.count)").font(.system(size: max(7, 10 * s))).foregroundStyle(ink), at: CGPoint(x: x1 + 10, y: y), anchor: .leading)
        }
        // Map story P7 — the replay's playhead stands at the step's date.
        if let r = map.replay, let px = r.current?.x {
            let hx = vp.toScreen(CaseMapPoint(x: px, y: 0)).x
            var p = Path(); p.move(to: CGPoint(x: hx, y: y - 22)); p.addLine(to: CGPoint(x: hx, y: y + 10))
            ctx.stroke(p, with: .color(.accentColor), lineWidth: 2.5)
            ctx.fill(Path(ellipseIn: CGRect(x: hx - 5, y: y - 27, width: 10, height: 10)), with: .color(.accentColor))
        }
    }

    // MARK: Map story P7: what moves

    /// The motion plan for what is drawn: money on its lines, unreviewed contradictions, lines drawing in, suggestions.
    private func motionPlan(lines: [DrawnLink], drawn: [CaseMapNodeID], vp: CaseMapViewport, size: CGSize) -> CaseMapMotionPlan.Plan {
        let centre = vp.toWorld(x: size.width / 2, y: size.height / 2)
        var onlyMoney: Set<String>?
        if let r = map.replay {
            let lit = r.lit
            onlyMoney = Set(lines.filter { lit.contains($0.link.from) || lit.contains($0.link.to) }.map(\.link.id))
        }
        return CaseMapMotionPlan.plan(projection, links: lines.map(\.link.id), nodes: drawn, positions: map.displayPlacements, centre: centre,
                                      fresh: map.drawingIn, onlyMoney: onlyMoney, reduceMotion: reduceMotion)
    }

    /// Each drawn card's box in screen points (the motion layer pulses some of them).
    private func cardRects(_ drawn: [CaseMapNodeID], vp: CaseMapViewport) -> [CaseMapNodeID: CGRect] {
        let w = cardSize.width * vp.scale, h = cardSize.height * vp.scale
        var out: [CaseMapNodeID: CGRect] = [:]
        for id in drawn { if let p = map.displayPlacements[id]?.point { let c = vp.toScreen(p); out[id] = CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h) } }
        return out
    }

    /// While a replay plays: the playhead travels from this step's date towards the next one's (screen points, on the spine).
    private func playheadTrack(vp: CaseMapViewport) -> CaseMapMotionLayer.Playhead? {
        guard let r = map.replay, r.playing, map.isStoryView, let spine = map.story?.spine else { return nil }
        let steps = r.steps
        let from = r.current?.x ?? spine.minX
        let to = steps.indices.contains(r.index + 1) ? (steps[r.index + 1].x ?? from) : from
        let y = vp.toScreen(CaseMapPoint(x: 0, y: spine.y)).y
        return CaseMapMotionLayer.Playhead(fromX: vp.toScreen(CaseMapPoint(x: from, y: 0)).x, toX: vp.toScreen(CaseMapPoint(x: to, y: 0)).x, y: y,
                                           seconds: r.seconds(for: r.index), step: r.index)
    }

    /// The outline of a card of this shape.
    static func outline(_ shape: CaseMapNodeShape, _ box: CGRect, scale: Double) -> Path {
        switch shape {
        case .capsule: return Path(roundedRect: box, cornerRadius: box.height / 2)
        case .box: return Path(roundedRect: box, cornerRadius: 1)
        case .notched, .foldedCorner:
            let cut = 12 * scale
            var p = Path()
            if shape == .notched {
                p.move(to: CGPoint(x: box.minX + cut, y: box.minY)); p.addLine(to: CGPoint(x: box.maxX, y: box.minY))
                p.addLine(to: CGPoint(x: box.maxX, y: box.maxY)); p.addLine(to: CGPoint(x: box.minX, y: box.maxY))
                p.addLine(to: CGPoint(x: box.minX, y: box.minY + cut))
            } else {
                p.move(to: CGPoint(x: box.minX, y: box.minY)); p.addLine(to: CGPoint(x: box.maxX - cut, y: box.minY))
                p.addLine(to: CGPoint(x: box.maxX, y: box.minY + cut)); p.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
                p.addLine(to: CGPoint(x: box.minX, y: box.maxY))
            }
            p.closeSubpath()
            return p
        case .titleCard: return Path(roundedRect: box, cornerRadius: 10 * scale)
        case .card, .dateTab, .statusBar, .smallCard: return Path(roundedRect: box, cornerRadius: 8 * scale)
        }
    }

    /// Where each collapsed group's card sits: clear of every shown item and every earlier card
    /// (CaseMapLayout.groupCardPoint), so a card never covers an item; same result whatever is on screen.
    private var groupCards: [(CaseMapGroup, CaseMapPoint)] {
        var occupied = result.shown.compactMap { map.displayPlacements[$0]?.point }
        var out: [(CaseMapGroup, CaseMapPoint)] = []
        for g in result.collapsedGroups {
            guard let p = CaseMapLayout.groupCardPoint(g.members.compactMap { map.displayPlacements[$0]?.point }, avoiding: occupied) else { continue }
            out.append((g, p))
            occupied.append(p)
        }
        return out
    }

    // MARK: Hover, Quick look and the card

    /// The card under the point, else the nearest line within 6 points (map story P8: from the grid index of the drawn curves).
    private func target(at location: CGPoint, vp: CaseMapViewport, drawn: [CaseMapNodeID], index: CaseMapEdgeIndex) -> CaseMapWorkspaceModel.Selection? {
        let w = vp.toWorld(x: location.x, y: location.y)
        if let hit = CaseMapLayout.hit(w, ids: drawn, positions: map.displayPlacements, size: cardSize) { return .node(hit) }
        return index.nearest(CaseMapPoint(x: location.x, y: location.y), tolerance: 6).map { .link($0) }
    }

    private func hover(_ phase: HoverPhase, vp: CaseMapViewport, drawn: [CaseMapNodeID], index: CaseMapEdgeIndex) {
        switch phase {
        case .active(let location):
            guard dragNode == nil, panStart == nil, zoomStart == nil else { map.hovered = nil; return }
            let t = target(at: location, vp: vp, drawn: drawn, index: index)
            if t == map.hovered, t != nil { map.hoverPoint = location; return }
            guard t != pendingHover else { return }
            pendingHover = t
            dwell?.cancel()
            if t == nil { map.hovered = nil; return }
            dwell = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled, pendingHover == t else { return }
                map.hoverPoint = location
                map.hovered = t
            }
        case .ended:
            dwell?.cancel(); pendingHover = nil; map.hovered = nil
        }
    }

    private func quickLook() -> KeyPress.Result {
        guard map.selection != nil else { return .ignored }
        map.quickLook.toggle()
        return .handled
    }

    private func arrow(_ key: KeyEquivalent, drawn: [CaseMapNodeID]) -> KeyPress.Result {
        guard case .node(let id)? = map.selection else {
            if let first = drawn.sorted().first { map.select(.node(first)); return .handled }
            return .ignored
        }
        let dir: CaseMapLayout.Direction = key == .upArrow ? .up : key == .downArrow ? .down : key == .leftArrow ? .left : .right
        guard let next = CaseMapLayout.neighbour(of: id, direction: dir, ids: drawn, positions: map.displayPlacements) else { return .ignored }
        map.select(.node(next))
        return .handled
    }

    private func card(for target: CaseMapWorkspaceModel.Selection) -> CaseMapHoverCard? {
        switch target {
        case .node(let id):
            guard let n = projection.node(id) else { return nil }
            let card = CaseMapHoverCard.node(n, in: projection, places: map.sourcePlaces, caseWord: caseWord,
                                             kindLabel: CaseMapPersonaLabels.label(n.kind, persona: persona?.applicationID))
            // Map history — while changes are shown: what changed about it.
            guard let d = map.diff, let what = CaseMapVersionDiff.hoverWords(d, nodeKey: id.key) else { return card }
            return card.adding(CaseMapHoverCard.Line(title: "What changed", text: what))
        case .link(let lid):
            guard let l = projection.link(lid) else { return nil }
            let card = CaseMapHoverCard.link(l, in: projection, places: map.sourcePlaces, caseWord: caseWord)
            guard let d = map.diff, let what = CaseMapVersionDiff.hoverWords(d, linkID: lid) else { return card }
            return card.adding(CaseMapHoverCard.Line(title: "What changed", text: what))
        }
    }

    private func sources(of target: CaseMapWorkspaceModel.Selection) -> [CaseMapSourceRef] {
        switch target {
        case .node(let id): return projection.node(id)?.sources ?? []
        case .link(let lid): return projection.link(lid)?.sources ?? []
        }
    }

    /// 12 points from the pointer (or beside the selected item for Quick look), flipped at the right and bottom edges.
    private func cardOffset(_ target: CaseMapWorkspaceModel.Selection, vp: CaseMapViewport, size: CGSize) -> CGSize {
        var anchor = map.hoverPoint
        if map.quickLook || anchor == .zero {
            switch target {
            case .node(let id):
                if let p = map.displayPlacements[id]?.point {
                    let s = vp.toScreen(p)
                    anchor = CGPoint(x: s.x + cardSize.width / 2 * vp.scale, y: s.y)
                }
            case .link(let lid):
                if let l = projection.link(lid), let a = map.displayPlacements[l.from]?.point, let b = map.displayPlacements[l.to]?.point {
                    let s = vp.toScreen(CaseMapPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2))
                    anchor = CGPoint(x: s.x, y: s.y)
                }
            }
        }
        var x = anchor.x + 12, y = anchor.y + 12
        let h = cardHeight
        if x + 320 > size.width { x = max(4, anchor.x - 332) }
        if y + h > size.height { y = max(4, min(anchor.y - 12 - h, size.height - h - 4)) }
        return CGSize(width: x, height: y)
    }

    // MARK: VoiceOver

    /// Map story P9 — where a card is on screen, so each item's accessibility element has the card's own frame (VoiceOver's cursor
    /// sits on the card, and the GUI walk can rest the pointer on it or drag from its link handle).
    private func cardFrame(_ id: CaseMapNodeID, vp: CaseMapViewport) -> CGRect? {
        guard let p = map.displayPlacements[id]?.point else { return nil }
        let c = vp.toScreen(p)
        let w = cardSize.width * vp.scale, h = cardSize.height * vp.scale
        return CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
    }

    @ViewBuilder private func accessibilityItems(drawn: [CaseMapNodeID], groups: [(CaseMapGroup, CaseMapPoint)], clusters: [CaseMapClusterCard], vp: CaseMapViewport) -> some View {
        // M9 — items and links drawn on the canvas, each with its label and value (state, review, pinned, selected);
        // activating one selects it for the inspector. Map story P3: each carries its card's lines as custom content.
        ForEach(drawn, id: \.self) { id in
            if let n = projection.node(id) {
                let nodeCard = card(for: .node(id))
                // Map story P8 — the words the layout puts on a card ("Parents conflict — both shown") are read too.
                let badge = map.isStoryView ? map.story?.badges[id].map { ", " + $0 } ?? "" : ""
                let box = cardFrame(id, vp: vp) ?? .zero
                Rectangle().frame(width: max(1, box.width), height: max(1, box.height)).position(x: box.midX, y: box.midY)
                    .accessibilityLabel(CaseMapSpoken.nodeLabel(n))
                    .accessibilityValue(CaseMapSpoken.nodeValue(n, pinned: map.displayPlacements[id]?.pinned == true, selected: map.selection == .node(id)) + badge)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { map.select(.node(id)) }
                    .accessibilityAction(named: "Show links") { map.select(.node(id)); map.quickLook = true }
                    .modifier(CaseMapCardContent(card: nodeCard))
                    .modifier(CaseMapAddFoundAction(id: id, add: CaseMapStoryRules.isFoundName(id) ? addFoundName : nil,
                                                    notAName: CaseMapStoryRules.isFoundName(id) ? { id in markNotAName(id) } : nil))
            }
        }
        let drawnSet = Set(drawn)
        ForEach(result.links.filter { lid in projection.link(lid).map { drawnSet.contains($0.from) && drawnSet.contains($0.to) } ?? false }, id: \.self) { lid in
            if let l = projection.link(lid) {
                Rectangle().accessibilityLabel(CaseMapSpoken.linkLabel(l, in: projection))
                    .accessibilityValue(CaseMapSpoken.linkValue(l, selected: map.selection == .link(lid)))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { map.select(.link(lid)) }
                    .modifier(CaseMapCardContent(card: card(for: .link(lid))))
                    .modifier(CaseMapSuggestionAccessibility(map: map, link: l, actor: actor, reload: { await reload?() }))
            }
        }
        // Map story P6 — each lane of the Story is named, with how many items it holds; the timeline says its span.
        if map.isStoryView, let story = map.story {
            ForEach(story.lanes) { lane in
                Rectangle().accessibilityLabel(CaseMapStorySpoken.lane(lane))
            }
            if let spine = story.spine {
                Rectangle().accessibilityLabel(CaseMapStorySpoken.spine(spine))
            }
        }
        ForEach(groups, id: \.0.id) { g, _ in
            Rectangle().accessibilityLabel("\(g.members.count) items in \(g.title), collapsed")
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens the group.")
                .accessibilityAction { Task { await map.toggleCollapse(g.id, repository: repository, actor: actor) } }
        }
        // Map story P8 — a bubble of cards of one kind (more than 400 items in view); activating it opens it.
        ForEach(clusters) { cl in
            Rectangle().accessibilityLabel("\(cl.group.title): \(cl.group.members.count) items shown as one bubble")
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens the bubble and shows each card.")
                .accessibilityAction { Task { await map.toggleCollapse(cl.id, repository: repository, actor: actor) } }
        }
    }

    // MARK: Interaction

    private func dragGesture(vp: CaseMapViewport, drawn: [CaseMapNodeID]) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { v in
                if dragNode == nil && panStart == nil && linkDragFrom == nil {
                    // Map story P4 — a drag that starts on a card's link handle draws a line to another card.
                    if let from = handle(at: v.startLocation, vp: vp, drawn: drawn) {
                        linkDragFrom = from
                    } else {
                        map.hideCard()
                        let w = vp.toWorld(x: v.startLocation.x, y: v.startLocation.y)
                        if let hit = CaseMapLayout.hit(w, ids: drawn, positions: map.displayPlacements, size: cardSize) { dragNode = hit } else { panStart = vp }
                    }
                }
                if linkDragFrom != nil { linkDragAt = v.location; return }
                if dragNode != nil { dragOffset = v.translation }
                else if let start = panStart {
                    var n = start
                    n.originX = start.originX - v.translation.width / start.scale
                    n.originY = start.originY - v.translation.height / start.scale
                    map.setViewport(n)
                }
            }
            .onEnded { v in
                if let from = linkDragFrom {
                    linkDragFrom = nil
                    let w = vp.toWorld(x: v.location.x, y: v.location.y)
                    if let to = CaseMapLayout.hit(w, ids: drawn, positions: map.displayPlacements, size: cardSize), to != from {
                        // CS6 — the drag path and the explicit command open the same editor (CaseMapWorkspaceModel.startLink…).
                        map.startLinkFromDrag(from: from, to: to, anchor: v.location)
                    }
                    return
                }
                if let id = dragNode, let p = map.displayPlacements[id]?.point {
                    let target = CaseMapPoint(x: (p.x + v.translation.width / vp.scale).rounded(), y: (p.y + v.translation.height / vp.scale).rounded())
                    Task { await map.move(id, to: target, repository: repository) }
                }
                dragNode = nil; dragOffset = .zero; panStart = nil
            }
    }

    private func tap(_ location: CGPoint, vp: CaseMapViewport, drawn: [CaseMapNodeID], index: CaseMapEdgeIndex, groups: [(CaseMapGroup, CaseMapPoint)],
                     clusters: [CaseMapClusterCard]) {
        focused = true
        let w = vp.toWorld(x: location.x, y: location.y)
        if let hit = CaseMapLayout.hit(w, ids: drawn, positions: map.displayPlacements, size: cardSize) {
            // MAP-09 — ⌘-click chooses items together (for Arrange, Pin and Unpin); a plain click selects one.
            if PlatformInput.commandKeyHeld { map.toggleMulti(hit) } else { map.select(.node(hit)) }
            return
        }
        if let g = groups.first(where: { abs($0.1.x - w.x) <= cardSize.width / 2 && abs($0.1.y - w.y) <= cardSize.height / 2 }) {
            Task { await map.toggleCollapse(g.0.id, repository: repository, actor: actor) }
            return
        }
        // Map story P8 — a click on a bubble opens it.
        if let cl = clusters.first(where: { abs($0.at.x - w.x) <= cardSize.width / 2 && abs($0.at.y - w.y) <= cardSize.height / 2 }) {
            Task { await map.toggleCollapse(cl.id, repository: repository, actor: actor) }
            return
        }
        // A line: within a few points of its curve (map story P1 — the curve as drawn, not the straight centre line).
        if let t = target(at: location, vp: vp, drawn: drawn, index: index), case .link = t { map.select(t); return }
        map.select(nil)
    }

    static func distance(_ p: CaseMapPoint, _ a: CaseMapPoint, _ b: CaseMapPoint) -> Double {
        CaseMapEdgeGeometry.segmentDistance(p, a, b)
    }

    private func zoom(to scale: Double, around point: CGPoint, from start: CaseMapViewport) {
        let s = max(CaseMapViewport.minScale, min(CaseMapViewport.maxScale, scale))
        let anchor = start.toWorld(x: point.x, y: point.y)
        map.setViewport(CaseMapViewport(scale: s, originX: anchor.x - point.x / s, originY: anchor.y - point.y / s))
    }

    private func fitAll(_ size: CGSize) -> CaseMapViewport? {
        guard size.width > 0 else { return nil }
        return Self.fitAll(map, result: result, width: size.width, height: size.height)
    }

    /// Fit everything shown — in the Story, its lanes and timeline too.
    private func openingView(_ size: CGSize) -> CaseMapViewport? {
        guard let result = map.result else { return nil }
        return Self.openingView(map, result: result, width: size.width, height: size.height)
    }

    /// The smallest zoom the map opens at: cards show their titles and lines are drawn one by one (compact detail).
    static let openingMinScale = 0.45

    /// The view the map opens on when the person has not moved it: everything fitted, unless that would draw the cards too
    /// small to read. GUI walk 2026-12-10: in a 1,100 × 720 pt window the fitted Story opened at outline zoom — shapes and
    /// "×17" bundles, no titles and no single lines. Then it opens readable, centred across the top (the question first); the
    /// rest is reached by scrolling, and Fit all still shows everything.
    static func openingView(_ map: CaseMapWorkspaceModel, result: CaseMapViewResult, width: Double, height: Double) -> CaseMapViewport? {
        guard let fit = fitAll(map, result: result, width: width, height: height) else { return nil }
        guard fit.scale < openingMinScale,
              let b = CaseMapLayout.bounds(of: result.shown.compactMap { map.displayPlacements[$0]?.point }, size: map.cardSize) else { return fit }
        let scale = openingMinScale
        let visibleWidth = width / scale
        let originX = b.width <= visibleWidth ? b.minX + b.width / 2 - visibleWidth / 2 : b.minX - 24
        return CaseMapViewport(scale: scale, originX: originX, originY: b.minY - 90)
    }

    static func fitAll(_ map: CaseMapWorkspaceModel, result: CaseMapViewResult, width: Double, height: Double) -> CaseMapViewport? {
        guard var b = CaseMapLayout.bounds(of: result.shown.compactMap { map.displayPlacements[$0]?.point }, size: map.cardSize) else { return nil }
        if map.isStoryView, let s = map.story {
            for l in s.lanes { b = CaseMapRect(minX: min(b.minX, l.rect.minX), minY: min(b.minY, l.rect.minY), maxX: max(b.maxX, l.rect.maxX), maxY: max(b.maxY, l.rect.maxY)) }
            if let sp = s.spine {
                let bottom = sp.y + 30 + Double(sp.threads.count) * 16
                // The "No date: n" words at the spine's right end are part of the picture too.
                let right = sp.maxX + (sp.undated.isEmpty ? 0 : 90)
                b = CaseMapRect(minX: min(b.minX, sp.minX), minY: b.minY, maxX: max(b.maxX, right), maxY: max(b.maxY, bottom))
            }
            // Room above for the map's own buttons and notes, and below for Replay the story, so neither covers a card.
            b = CaseMapRect(minX: b.minX, minY: b.minY - 90, maxX: b.maxX, maxY: b.maxY + 70)
        }
        return CaseMapLayout.fit(b, width: width, height: height, margin: map.isStoryView ? 24 : 40)
    }

    @ViewBuilder private func controls(vp: CaseMapViewport, geo: CGSize, cull: (drawn: [CaseMapNodeID], offScreen: Int, overCap: Int), frame: Frame) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Button { zoom(to: vp.scale * 1.25, around: CGPoint(x: geo.width / 2, y: geo.height / 2), from: vp) } label: { Label("Zoom in", systemImage: "plus.magnifyingglass") }
                    .keyboardShortcut("=", modifiers: [.command, .control])
                Button { zoom(to: vp.scale / 1.25, around: CGPoint(x: geo.width / 2, y: geo.height / 2), from: vp) } label: { Label("Zoom out", systemImage: "minus.magnifyingglass") }
                    .keyboardShortcut("-", modifiers: [.command, .control])
                Button { if let f = fitAll(geo) { map.setViewport(f) } } label: { Label("Fit all", systemImage: "arrow.up.left.and.arrow.down.right") }
                    .help("Fit everything shown in this view")
                Button {
                    guard case .node(let id)? = map.selection else { return }
                    let pts = ([id] + projection.links(of: id).map { $0.from == id ? $0.to : $0.from }).compactMap { map.displayPlacements[$0]?.point }
                    if let b = CaseMapLayout.bounds(of: pts, size: cardSize) { map.setViewport(CaseMapLayout.fit(b, width: geo.width, height: geo.height)) }
                } label: { Label("Fit selection", systemImage: "scope") }
                    .help("Fit the selected item and what links to it")
                if case .node(let id)? = map.selection {
                    if !CaseMapFolds.descendants(of: id, in: projection).isEmpty, map.frame == nil {
                        Button { Task { await map.toggleFold(id, repository: repository, actor: actor) } } label: {
                            Label(map.isFolded(id) ? "Unfold branch" : "Fold branch", systemImage: map.isFolded(id) ? "chevron.down.square" : "chevron.right.square")
                        }
                        .help("Folds what hangs under this item (what was taken from it, its results and work, what was placed in it) into its card, which counts them and says how many are new, blocked or waiting for review.")
                    }
                    Button { Task { await map.togglePin(id, repository: repository) } } label: {
                        Label(map.displayPlacements[id]?.pinned == true ? "Unpin" : "Pin", systemImage: map.displayPlacements[id]?.pinned == true ? "pin.slash" : "pin")
                    }
                    Button { Task { await map.hide(id, repository: repository, actor: actor) } } label: { Label("Hide from this view", systemImage: "eye.slash") }
                    Button { map.quickLook.toggle() } label: { Label("Quick look", systemImage: "text.bubble") }
                        .help("Shows the selected item's card: its kind, sources with their pages, state, and who recorded it (Space does the same).")
                }
            }
            .labelStyle(.iconOnly).buttonStyle(.bordered).controlSize(.small)
            // Map story P2 — a name found in the documents joins the case with one click, never on its own.
            if case .node(let id)? = map.selection, CaseMapStoryRules.isFoundName(id), let addFoundName, let n = projection.node(id) {
                Button { addFoundName(id) } label: { Label(CaseNoun.from(conceptWord: caseWord).addFoundName(name: n.title), systemImage: "person.crop.circle.badge.plus") }
                    .buttonStyle(.borderedProminent).controlSize(.small)
                    .help(CaseNoun.from(conceptWord: caseWord).addFoundNameHelp())
                    .accessibilityIdentifier("case.map.addFoundName")
                // CS6 (Deep Engineering §8.5) — a candidate that is not a name at all ("Bank transfer"): recorded, not drawn.
                Button { markNotAName(id) } label: { Label(CaseMapFoundNameWords.notAName, systemImage: "person.crop.circle.badge.xmark") }
                    .buttonStyle(.bordered).controlSize(.small)
                    .help(CaseMapFoundNameWords.notANameHelp)
                    .accessibilityIdentifier("case.map.notAName")
            }
            // GUI walk 2026-12-10: up to six of these notes stacked down the map and covered its cards in a 720 pt window.
            // One note shows as it is; two or more fold into one line the person opens (the limits come first, the
            // display limits being the notes that matter most).
            let notes = Self.viewNotes(
                overCap: cull.overCap > 0 ? String(localized: "Showing \(cull.drawn.count) of the items in this area (display limit \(Self.drawCap)); \(cull.overCap) more are here — zoom in, or use the list.", bundle: L10n.bundle) : nil,
                heldBack: frame.scene.heldBack > 0 ? Self.heldBackLine(drawn: frame.scene.lines.count, heldBack: frame.scene.heldBack) : nil,
                clusters: frame.clusters.isEmpty ? nil : Self.clustersLine(frame.clusters),
                bundles: CaseMapZoomDetail.level(vp.scale) == .outline && !frame.bundles.isEmpty
                    ? String(localized: "Zoomed out: the lines between areas are drawn as one line each, with how many (×n). Zoom in to see each line.", bundle: L10n.bundle) : nil,
                offScreen: cull.offScreen > 0 ? String(localized: "\(cull.offScreen) shown items are outside this area — Fit all brings them in.", bundle: L10n.bundle) : nil,
                foundNames: projection.foundNamesTotal > 0 ? Self.foundNamesLine(total: projection.foundNamesTotal, drawn: projection.foundNamesDrawn, caseWord: caseWord) : nil,
                ledgerNotes: projection.ledgerNotes)
            if notes.count == 1 || (notesOpen && notes.count > 1) {
                ForEach(notes) { note in
                    Text(note.text).font(.caption2).foregroundStyle(note.isLimit ? .primary : .secondary)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 520, alignment: .leading)
                        .padding(4).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 4))
                        .accessibilityIdentifier("case.map.\(note.id)")
                }
            }
            if notes.count > 1 {
                Button { notesOpen.toggle() } label: {
                    Label(notesOpen ? "Hide the notes about this view" : "\(notes.count) notes about this view", systemImage: "info.circle")
                        .font(.caption2)
                }
                .buttonStyle(.plain).padding(4).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 4))
                .help(notes.map(\.text).joined(separator: "\n"))
                .accessibilityIdentifier("case.map.notes")
            }
            // CS6 — found names marked "Not a name": counted, each can be shown again (the marking stays in the record).
            if !projection.notANames.isEmpty {
                Menu {
                    ForEach(projection.notANames) { d in
                        Button(CaseMapFoundNameWords.showAgain(d.described)) { Task { await map.restoreName(d, repository: repository, actor: actor); await reload?() } }
                    }
                } label: {
                    Text(CaseMapFoundNameWords.marked(projection.notANames.count)).font(.caption2)
                }
                .menuStyle(.borderlessButton).fixedSize()
                .padding(4).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 4))
                .accessibilityIdentifier("case.map.notANames")
            }
            // Map story P4 — automatic lines the person dismissed: counted, each can be shown again (the record is unchanged).
            if !projection.dismissedLines.isEmpty {
                Menu {
                    ForEach(projection.dismissedLines) { d in
                        Button("Show again: \(d.described)") { Task { await map.restoreLine(d, repository: repository, actor: actor); await reload?() } }
                    }
                } label: {
                    Text(Self.dismissedLine(projection.dismissedLines.count)).font(.caption2)
                }
                .menuStyle(.borderlessButton).fixedSize()
                .padding(4).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 4))
                .caseMapControlHelp("Automatic lines you dismissed")
                .accessibilityIdentifier("case.map.dismissedLines")
            }
        }
        .padding(8)
    }

    /// Map story P8 — "Showing 1,500 of the lines in this area (display limit 1,500); 312 more are here — zoom in, or use the list."
    static func heldBackLine(drawn: Int, heldBack: Int) -> String {
        String(localized: "Showing \(drawn) of the lines in this area (display limit \(linkDrawCap)); \(heldBack) more are here — zoom in, or use the list.", bundle: L10n.bundle)
    }

    /// Map story P8 — "More than 400 items in view: 3 bubbles hold 912 cards of one kind each — click a bubble to open it."
    static func clustersLine(_ clusters: [CaseMapClusterCard]) -> String {
        let cards = clusters.reduce(0) { $0 + $1.group.members.count }
        return String(localized: "More than \(CaseMapScale.clusterThreshold) items in view, grouped into bubbles of one kind each (bubbles: \(clusters.count), cards: \(cards)) — click a bubble to open it.", bundle: L10n.bundle)
    }

    /// One note about what the map shows; `isLimit` for the display limits (more cards or lines are there than drawn).
    struct ViewNote: Identifiable, Equatable {
        let id: String
        let text: String
        let isLimit: Bool
    }

    /// The notes about this view, the display limits first.
    static func viewNotes(overCap: String?, heldBack: String?, clusters: String?, bundles: String?, offScreen: String?,
                          foundNames: String?, ledgerNotes: [String]) -> [ViewNote] {
        var notes: [ViewNote] = []
        if let overCap { notes.append(ViewNote(id: "itemsHeldBack", text: overCap, isLimit: true)) }
        if let heldBack { notes.append(ViewNote(id: "linesHeldBack", text: heldBack, isLimit: true)) }
        if let clusters { notes.append(ViewNote(id: "clusters", text: clusters, isLimit: false)) }
        if let bundles { notes.append(ViewNote(id: "bundles", text: bundles, isLimit: false)) }
        if let offScreen { notes.append(ViewNote(id: "offScreen", text: offScreen, isLimit: false)) }
        if let foundNames { notes.append(ViewNote(id: "foundNames", text: foundNames, isLimit: false)) }
        for (i, n) in ledgerNotes.enumerated() { notes.append(ViewNote(id: "ledgerNote\(i)", text: n, isLimit: false)) }
        return notes
    }

    /// "2 automatic lines you dismissed" (map story P4).
    static func dismissedLine(_ n: Int) -> String { String(localized: "\(n) automatic lines you dismissed") }

    /// "14 other names in the documents are not people of this case — 12 are drawn faded; select one to add it."
    static func foundNamesLine(total: Int, drawn: Int, caseWord: String) -> String {
        // One whole sentence per case noun (GUI walk 2026-12-12: the "this case" phrase pasted into one sentence did not
        // agree with it in German or Hindi).
        let noun = CaseNoun.from(conceptWord: caseWord)
        if drawn >= total { return noun.foundNames(total: total) }
        return noun.foundNamesCapped(total: total, drawn: drawn, counted: total - drawn)
    }
}

/// Map story P3 — the card beside the pointer (and the Quick look): the same lines VoiceOver reads.
struct CaseMapHoverCardView: View {
    let card: CaseMapHoverCard
    /// Reduce Transparency: an opaque background.
    var opaque = false
    /// CS6 (GUI walk 2026-12-10: the card ran over the map's footer) — the height the card may take (the map's own height);
    /// a longer card shows its first lines and says how many more there are. nil: no limit (the card's natural height).
    var maxHeight: CGFloat? = nil

    /// The line counts tried, longest first, when the card must fit a height.
    static let lineSteps: [Int] = [12, 8, 5, 3, 1, 0]

    /// "3 more — select the item to see them all in its details."
    static func moreLine(_ n: Int) -> String {
        CaseContextText.text("workspace.card.more", "%lld more — select the item to see them all in its details.").replacingOccurrences(of: "%lld", with: String(n))
    }

    /// The measured height of the card with each line count (-1: every line).
    @State private var heights: [Int: CGFloat] = [:]

    /// The line counts this card can be shown with, longest first (-1: every line).
    private var steps: [Int] { [-1] + Self.lineSteps.filter { $0 < card.lines.count } }

    /// The longest form whose measured height fits; a form not measured yet counts as fitting (the first pass shows the
    /// whole card, the next the form that fits).
    static func chosenStep(_ steps: [Int], heights: [Int: CGFloat], maxHeight: CGFloat?) -> Int {
        guard let maxHeight else { return -1 }
        return steps.first { (heights[$0] ?? 0) <= maxHeight } ?? (steps.last ?? -1)
    }

    var body: some View {
        let chosen = Self.chosenStep(steps, heights: heights, maxHeight: maxHeight)
        content(limit: chosen < 0 ? nil : chosen)
            .background(alignment: .topLeading) {
                if maxHeight != nil {
                    // Each form measured once, never drawn (hidden), at the card's own width.
                    ZStack(alignment: .topLeading) {
                        ForEach(steps, id: \.self) { n in
                            content(limit: n < 0 ? nil : n).hidden()
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[n] = $0 }
                        }
                    }
                    .accessibilityHidden(true)
                }
            }
            .onChange(of: card) { _, _ in heights = [:] }
        .frame(maxWidth: 320, alignment: .leading)
        .background(opaque ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.regularMaterial), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.3), lineWidth: 0.5))
        .shadow(radius: 4, y: 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("case.map.hoverCard")
    }

    /// The card with its first `limit` lines (nil: all), and how many more there are.
    private func content(limit: Int?) -> some View {
        let shown = limit.map { Array(card.lines.prefix($0)) } ?? card.lines
        let more = card.lines.count - shown.count
        return VStack(alignment: .leading, spacing: 5) {
            Label(card.heading, systemImage: card.symbol).font(.callout.weight(.semibold)).lineLimit(3)
            ForEach(shown, id: \.self) { line in
                VStack(alignment: .leading, spacing: 0) {
                    Text(line.title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    Text(line.text).font(.caption).fixedSize(horizontal: false, vertical: true)
                }
            }
            if more > 0 {
                Text(Self.moreLine(more)).font(.caption2.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("case.map.hoverCard.more")
            }
            Text(card.hint).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// VoiceOver: the card's lines as custom content (the same words as the hover card).
struct CaseMapCardContent: ViewModifier {
    let card: CaseMapHoverCard?
    func body(content: Content) -> some View {
        guard let card else { return AnyView(content) }
        return card.lines.reduce(AnyView(content)) { view, line in
            AnyView(view.accessibilityCustomContent(Text(line.title), Text(line.text)))
        }
    }
}

/// Map story P5 — VoiceOver: "Accept suggestion" and "Reject suggestion" on an AI suggestion (the same as its card's buttons).
struct CaseMapSuggestionAccessibility: ViewModifier {
    let map: CaseMapWorkspaceModel
    let link: CaseMapLink
    let actor: String
    let reload: () async -> Void
    func body(content: Content) -> some View {
        if CaseMapStyle.isSuggestion(link), !map.isHistorical {
            content
                .accessibilityAction(named: "Accept suggestion") { Task { await map.acceptSuggestion(link, actor: actor); await reload() } }
                .accessibilityAction(named: "Reject suggestion") { Task { await map.declineSuggestion(link, later: false, reason: "", actor: actor); await reload() } }
        } else {
            content
        }
    }
}

/// VoiceOver: "Add to the case" on a name found in the documents.
struct CaseMapAddFoundAction: ViewModifier {
    let id: CaseMapNodeID
    let add: ((CaseMapNodeID) -> Void)?
    /// CS6 — "Not a name" on the same candidate (nil: not offered).
    var notAName: ((CaseMapNodeID) -> Void)? = nil
    func body(content: Content) -> some View {
        if let add {
            if let notAName {
                content.accessibilityAction(named: "Add to the case") { add(id) }
                    .accessibilityAction(named: CaseMapFoundNameWords.notAName) { notAName(id) }
            } else {
                content.accessibilityAction(named: "Add to the case") { add(id) }
            }
        } else { content }
    }
}

/// CS6 — the words of the found-name review (catalogue: CaseContext, stable keys).
enum CaseMapFoundNameWords {
    static var notAName: String { CaseContextText.text("workspace.found.notAName", "Not a name") }
    static var notANameHelp: String {
        CaseContextText.text("workspace.found.notAName.help", "Records that these words are not a person's or organisation's name, with who and when. The card is no longer drawn; the documents and what was read from them are unchanged.")
    }
    static var candidate: String {
        CaseContextText.text("workspace.found.candidate", "A name read from the documents — a candidate, not a confirmed person or organisation. It joins the case only when you add it.")
    }
    static func marked(_ n: Int) -> String {
        CaseContextText.text("workspace.found.marked", "Words marked not a name: %lld").replacingOccurrences(of: "%lld", with: String(n))
    }
    static func showAgain(_ described: String) -> String {
        CaseContextText.text("workspace.found.showAgain", "Show again: %@").replacingOccurrences(of: "%@", with: described)
    }
}

/// The equivalent list: the same items, filters, selection and inspector; keyboard and VoiceOver.
struct CaseMapList: View {
    let map: CaseMapWorkspaceModel
    let projection: CaseMapProjection
    let result: CaseMapViewResult
    let repository: CaseMapRepository?
    let actor: String
    /// Smart-map M1 — open a row's record as a frame (the inspector's command, here for the keyboard path).
    var openFrame: (CaseMapNodeID) -> Void = { _ in }
    /// Map story P2 — "Add to the case" for a name found in the documents (nil: not offered).
    var addFoundName: ((CaseMapNodeID) -> Void)? = nil
    /// Map story P5 — read the case again after a suggestion is decided.
    var reload: () async -> Void = {}
    /// M9 — pages shown per section (and for the links); every row stays reachable through "Show more". Deep dive batch 5:
    /// kept in the model, so a reveal opens the page that holds its row.
    private var pages: [String: Int] { map.listPages }
    private var caseWord: String { WorkProfile.persona(forCase: map.caseID, AppDefaults.store)?.caseWord ?? "case" }

    var body: some View {
        List(selection: Binding<CaseMapWorkspaceModel.Selection?>(get: { map.selection }, set: { map.select($0) })) {
            ForEach(CaseMapListPaging.sections(projection, result: result), id: \.title) { section in
                let page = CaseMapListPaging.visible(section.ids, pages: pages[section.title] ?? 1)
                Section("\(section.title) (\(section.ids.count))") {
                    ForEach(Array(page.rows), id: \.self) { id in
                        if let n = projection.node(id) { row(n).tag(CaseMapWorkspaceModel.Selection.node(id)) }
                    }
                    if page.remaining > 0 { moreButton(section.title, remaining: page.remaining) }
                }
            }
            if !result.collapsedGroups.isEmpty {
                Section("Collapsed groups") {
                    ForEach(result.collapsedGroups) { g in
                        Button { Task { await map.toggleCollapse(g.id, repository: repository, actor: actor) } } label: {
                            Label("\(g.members.count) items in \(g.title), collapsed. Expand", systemImage: "square.stack.3d.up")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            if !result.links.isEmpty {
                let linkPage = CaseMapListPaging.visible(result.links, pages: pages["links"] ?? 1)
                Section("Links (\(result.links.count))") {
                    ForEach(Array(linkPage.rows), id: \.self) { lid in
                        if let l = projection.link(lid) {
                            // Map story P1: the line's own words (the amount on money) and, for a line drawn from the records,
                            // its state ("Belongs to this matter — from the case file") in the profession's word.
                            let words = CaseMapHoverCard.worded(CaseMapStyle.label(l, in: projection), caseWord: caseWord)
                            VStack(alignment: .leading, spacing: 1) {
                                Label("\(projection.node(l.from)?.title ?? "?") — \(words) → \(projection.node(l.to)?.title ?? "?")",
                                      systemImage: l.type.stroke == .solid ? "line.diagonal" : "line.diagonal.arrow")
                                    .lineLimit(2)
                                Text(CaseMapHoverCard.worded(CaseMapStoredText.display(l.status.text, caseWord: caseWord), caseWord: caseWord)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .font(.caption)
                            .tag(CaseMapWorkspaceModel.Selection.link(lid))
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel(CaseMapSpoken.linkLabel(l, in: projection))
                            .accessibilityValue(CaseMapSpoken.linkValue(l, selected: map.selection == .link(lid)))
                            .modifier(CaseMapCardContent(card: CaseMapHoverCard.link(l, in: projection, places: map.sourcePlaces, caseWord: caseWord)))
                            .modifier(CaseMapSuggestionAccessibility(map: map, link: l, actor: actor, reload: reload))
                            .contextMenu {
                                // Map story P5 — a suggestion's decisions from the list.
                                if CaseMapStyle.isSuggestion(l), !map.isHistorical {
                                    Button("Accept") { Task { await map.acceptSuggestion(l, actor: actor); await reload() } }
                                    Button("Correct…") { map.correctSuggestion(l) }
                                    Button("Reject") { Task { await map.declineSuggestion(l, later: false, reason: "", actor: actor); await reload() } }
                                    Button("Later") { Task { await map.declineSuggestion(l, later: true, reason: "", actor: actor); await reload() } }
                                }
                            }
                        }
                    }
                    if linkPage.remaining > 0 { moreButton("links", remaining: linkPage.remaining) }
                }
            }
        }
        .listStyle(.inset)
        .accessibilityIdentifier("case.map.list")
    }

    private func moreButton(_ key: String, remaining: Int) -> some View {
        Button("Show \(min(remaining, CaseMapListPaging.pageSize)) more (\(remaining) not shown yet)") { map.listPages[key] = (pages[key] ?? 1) + 1 }
            .buttonStyle(.borderless).font(.caption)
            .help("The list shows long sections a page at a time so it stays quick; every item is reachable.")
    }

    private func row(_ n: CaseMapNode) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: n.kind.symbol).frame(width: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(n.title).lineLimit(2)
                Label(n.status.text, systemImage: n.status.kind.symbol).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if let f = result.folds[n.id] { Text("▸ " + f.label).font(.caption2.weight(.semibold)).lineLimit(1) }
            if map.isInSubset(n.id) { Image(systemName: "largecircle.fill.circle").font(.caption).accessibilityLabel("In the chosen range") }
            if map.multiSelection.contains(n.id) { Image(systemName: "checkmark.circle.fill").font(.caption).accessibilityLabel("Chosen") }
            if map.displayPlacements[n.id]?.pinned == true { Image(systemName: "pin.fill").font(.caption).accessibilityLabel("Pinned") }
            Text(n.review.label).font(.caption2).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(CaseMapSpoken.nodeLabel(n))
        .accessibilityValue(CaseMapSpoken.nodeValue(n, pinned: map.displayPlacements[n.id]?.pinned == true, selected: map.selection == .node(n.id)))
        .accessibilityAction(named: "Open as frame") { openFrame(n.id) }
        .contextMenu {
            Button("Open as frame") { openFrame(n.id) }
            if CaseMapStoryRules.isFoundName(n.id), let addFoundName {
                Button("Add to the case") { addFoundName(n.id) }
                Button(CaseMapFoundNameWords.notAName) { Task { await map.markNotAName(n.id, repository: repository, actor: actor); await reload() } }
            }
            if !CaseMapFolds.descendants(of: n.id, in: projection).isEmpty, map.frame == nil {
                Button(map.isFolded(n.id) ? "Unfold branch" : "Fold branch") { Task { await map.toggleFold(n.id, repository: repository, actor: actor) } }
            }
            Button(map.multiSelection.contains(n.id) ? "Remove from the choice" : "Choose with others") { map.toggleMulti(n.id) }
            Button("Hide from this view") { Task { await map.hide(n.id, repository: repository, actor: actor) } }
            Button(map.displayPlacements[n.id]?.pinned == true ? "Unpin" : "Pin") { Task { await map.togglePin(n.id, repository: repository) } }
        }
    }
}

// MARK: - Map history: the changes drawn on the map (owner 2026-12-10)

extension CaseMapCanvas {
    /// The colour of each kind of change: added green, withdrawn red, changed amber, moved the secondary grey (the shape and the
    /// words in the legend and the hover card carry the same meaning — colour is never the only signal).
    static func diffColour(_ m: CaseMapVersionDiff.Mark) -> Color {
        switch m {
        case .added: return CaseMapPalette.color(.green)
        case .withdrawn: return CaseMapPalette.color(.red)
        case .changed: return CaseMapPalette.color(.orange)
        case .moved: return CaseMapPalette.color(.secondary)
        }
    }

    /// Where an item is drawn now, by identity key (nil: not drawn).
    private func drawnPoint(_ key: String, _ byKey: [String: CaseMapNodeID], _ vp: CaseMapViewport) -> CGPoint? {
        guard let id = byKey[key], let p = position(id) else { return nil }
        let s = vp.toScreen(p)
        return CGPoint(x: s.x, y: s.y)
    }

    /// Under the cards: withdrawn lines as faded red dashes between where their ends are (or were), a faint arrow from where a
    /// moved card was to where it is, and a soft band under each line added or changed.
    fileprivate func drawDiffUnder(_ ctx: inout GraphicsContext, _ d: CaseMapVersionDiff, vp: CaseMapViewport, drawn: [CaseMapNodeID], lines: [DrawnLink]) {
        let byKey = Dictionary(drawn.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        func earlier(_ key: String) -> CGPoint? { d.earlierPlaces[key].map { let s = vp.toScreen($0); return CGPoint(x: s.x, y: s.y) } }
        let red = Self.diffColour(.withdrawn)
        for g in d.withdrawnLinks {
            guard let a = drawnPoint(g.fromKey, byKey, vp) ?? earlier(g.fromKey), let b = drawnPoint(g.toKey, byKey, vp) ?? earlier(g.toKey) else { continue }
            var path = Path()
            path.move(to: a)
            path.addLine(to: b)
            ctx.stroke(path, with: .color(red.opacity(0.55)), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [6, 5]))
        }
        let grey = Self.diffColour(.moved)
        for (key, move) in d.moved {
            guard let to = drawnPoint(key, byKey, vp) else { continue }
            let s = vp.toScreen(move.from)
            let from = CGPoint(x: s.x, y: s.y)
            let dx = to.x - from.x, dy = to.y - from.y
            guard (dx * dx + dy * dy).squareRoot() > 12 else { continue }
            var path = Path()
            path.move(to: from)
            path.addLine(to: to)
            ctx.stroke(path, with: .color(grey.opacity(0.55)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 4]))
            ctx.fill(Path(ellipseIn: CGRect(x: from.x - 4, y: from.y - 4, width: 8, height: 8)), with: .color(grey.opacity(0.55)))
            let angle = atan2(dy, dx), len: CGFloat = 9
            var head = Path()
            head.move(to: to)
            head.addLine(to: CGPoint(x: to.x - len * cos(angle - 0.45), y: to.y - len * sin(angle - 0.45)))
            head.addLine(to: CGPoint(x: to.x - len * cos(angle + 0.45), y: to.y - len * sin(angle + 0.45)))
            head.closeSubpath()
            ctx.fill(head, with: .color(grey.opacity(0.6)))
        }
        for l in lines {
            guard let m = d.mark(link: l.link.id) else { continue }
            let c = l.curve
            var path = Path()
            path.move(to: CGPoint(x: c.start.x, y: c.start.y))
            path.addQuadCurve(to: CGPoint(x: c.end.x, y: c.end.y), control: CGPoint(x: c.control.x, y: c.control.y))
            ctx.stroke(path, with: .color(Self.diffColour(m).opacity(0.35)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
        }
    }

    /// Over the cards: an outline (and a word) for each added, changed or moved card, and each withdrawn item as a faded ghost
    /// card with a red dashed outline where it was.
    fileprivate func drawDiffOver(_ ctx: inout GraphicsContext, _ d: CaseMapVersionDiff, vp: CaseMapViewport, drawn: [CaseMapNodeID], lines: [DrawnLink]) {
        let w = cardSize.width * vp.scale, h = cardSize.height * vp.scale
        for id in drawn {
            guard let m = d.mark(id.key), let p = position(id) else { continue }
            let c = vp.toScreen(p)
            let box = CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h).insetBy(dx: -5, dy: -5)
            let moved = m == .moved
            ctx.stroke(Path(roundedRect: box, cornerRadius: 12 * vp.scale), with: .color(Self.diffColour(m)),
                       style: StrokeStyle(lineWidth: moved ? 1.5 : 3, dash: moved ? [4, 3] : []))
            guard !moved, vp.scale > 0.35 else { continue }
            let t = ctx.resolve(Text(m == .added ? "Added" : "Changed").font(.caption2.weight(.bold)).foregroundStyle(.white))
            let sz = t.measure(in: CGSize(width: 120, height: 30))
            let pill = CGRect(x: box.minX + 6, y: box.minY - sz.height / 2 - 1, width: sz.width + 8, height: sz.height + 2)
            ctx.fill(Path(roundedRect: pill, cornerRadius: pill.height / 2), with: .color(Self.diffColour(m)))
            ctx.draw(t, at: CGPoint(x: pill.midX, y: pill.midY))
        }
        let red = Self.diffColour(.withdrawn)
        for g in d.withdrawnNodes {
            guard let at = g.at else { continue }
            let c = vp.toScreen(at)
            let box = CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
            // Faded: the ghost's colours carry their own opacity (the card is not there any more).
            let shape = Path(roundedRect: box, cornerRadius: 10 * vp.scale)
            ctx.fill(shape, with: .color(red.opacity(0.05)))
            ctx.stroke(shape, with: .color(red.opacity(0.6)), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            guard vp.scale > 0.3 else { continue }
            ctx.draw(Text("Withdrawn").font(.system(size: max(7, 8 * vp.scale), weight: .bold)).foregroundStyle(red.opacity(0.7)),
                     in: CGRect(x: box.minX + 8 * vp.scale, y: box.minY + 5 * vp.scale, width: w - 16 * vp.scale, height: 12 * vp.scale))
            ctx.draw(Text(g.title).font(.system(size: max(8, 10 * vp.scale))).foregroundStyle(Color.secondary.opacity(0.7)).strikethrough(),
                     in: CGRect(x: box.minX + 8 * vp.scale, y: box.minY + 20 * vp.scale, width: w - 16 * vp.scale, height: h - 26 * vp.scale))
        }
    }
}

/// Map history — what the colours and marks on the map mean while changes are shown, how many of each, and "Hide changes".
struct CaseMapDiffLegend: View {
    let diff: CaseMapVersionDiff
    let hide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Changes from \(diff.fromLabel) to \(diff.toLabel)").font(.caption.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            ForEach(CaseMapVersionDiff.Mark.allCases, id: \.self) { m in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(CaseMapCanvas.diffColour(m), style: StrokeStyle(lineWidth: 2, dash: m == .withdrawn || m == .moved ? [3, 2] : []))
                        .frame(width: 16, height: 10)
                        .accessibilityHidden(true)
                    Text("\(m.label): \(diff.count(m))").font(.caption)
                }
            }
            if diff.isEmpty { Text("Nothing changed between them.").font(.caption).foregroundStyle(.secondary) }
            Button("Hide changes") { hide() }.controlSize(.small)
                .help("Stops showing the changes on the map. Nothing in the case changes.")
        }
        .padding(8)
        .frame(maxWidth: 260, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Changes shown on the map")
        .accessibilityIdentifier("case.map.diffLegend")
    }
}
