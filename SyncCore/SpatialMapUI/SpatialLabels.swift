//
//  SpatialLabels.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §4.1 item 4 — screen-facing labels, selection brackets, the selected link's verb
//  and the compass, drawn as an overlay with EXACTLY the same camera and viewport as the meshes (OrbitCamera.project).
//  A label is hidden behind a nearer glyph except the selected item's callout. Priority: selection, warnings, direct
//  neighbours, then the rest (nearest first). Rectangles are placed deterministically (the reference's candidate
//  positions and costs); a label that would still overlap a placed one is dropped rather than drawn over it. Short
//  leader lines join a label that had to move away from its glyph.
//

import Foundation
import SwiftUI
import simd

public nonisolated struct SpatialLabel: Equatable, Sendable {
    public let id: SpatialID
    public let title: String
    public let subtitle: String
    public let rect: CGRect
    public let anchor: CGPoint
    /// Start and end of a leader line, when the label sits away from its glyph.
    public let leader: [CGPoint]
    public let highlighted: Bool
    public let color: SpatialColor
    /// The glyph's projected radius in points (selection brackets).
    public let radius: Double
}

public nonisolated enum SpatialLabelLayout {

    public struct Metrics: Sendable {
        public let titleSize: Double
        public let height: Double
        public let showsSubtitle: Bool
        /// `textScale` follows Dynamic Type (1 at the default size).
        public static func `for`(_ vp: SpatialViewport, textScale: Double = 1) -> Metrics {
            let k = min(1.6, max(0.85, textScale))
            return vp.isCompact ? Metrics(titleSize: 11 * k, height: 23 * k, showsSubtitle: false)
                : Metrics(titleSize: (vp.width < 820 ? 12 : 14) * k, height: 41 * k, showsSubtitle: true)
        }
    }

    /// Projected radius of a node's glyph in points.
    static func projectedRadius(_ n: SpatialNode, depth: Double, camera: OrbitCamera, vp: SpatialViewport) -> Double {
        n.radius * vp.meshScale * camera.focal(vp) / max(depth, 10)
    }

    /// Lay out the labels. `measure(text, isTitle)` returns the text width in points.
    public static func layout(scene: SpatialScene, camera: OrbitCamera, viewport vp: SpatialViewport, selected: SpatialID?,
                              showAll: Bool, textScale: Double = 1, reserved: [CGRect] = [],
                              measure: (String, Bool) -> Double) -> [SpatialLabel] {
        guard vp.isUsable else { return [] }
        let snap = scene.snapshot
        struct Seen { let node: SpatialNode; let p: SpatialProjection; let r: Double }
        var seen: [Seen] = []
        for n in snap.nodes {
            guard let c = scene.centres[n.id], let p = camera.project(c, in: vp) else { continue }
            guard p.x >= -10, p.x < vp.width + 10, p.y >= -10, p.y < vp.height + 10 else { continue }
            seen.append(Seen(node: n, p: p, r: projectedRadius(n, depth: p.depth, camera: camera, vp: vp)))
        }
        // Hidden behind a nearer glyph: its centre falls inside a nearer glyph's disc (the selected callout excepted).
        // Only glyphs whose disc can reach the centre are tested (a grid of the projected centres; same answer).
        let reach = (seen.map(\.r).max() ?? 0) * 0.8
        let gridBounds = CGRect(x: -64, y: -64, width: vp.width + 128, height: vp.height + 128)
        let centres = RectGrid(seen.map { CGRect(x: $0.p.x, y: $0.p.y, width: 0, height: 0) }, bounds: gridBounds)
        let visible = seen.filter { s in
            s.node.id == selected || !centres.indices(near: CGRect(x: s.p.x - reach, y: s.p.y - reach, width: 2 * reach, height: 2 * reach)).contains { i in
                let o = seen[i]
                return o.node.id != s.node.id && o.p.depth < s.p.depth - 1 && hypot(o.p.x - s.p.x, o.p.y - s.p.y) < o.r * 0.8
            }
        }
        let neighbours: Set<SpatialID> = {
            guard let s = selected else { return [] }
            var out = Set<SpatialID>()
            for l in snap.links where l.from == s || l.to == s { out.insert(l.from); out.insert(l.to) }
            if let l = snap.link(s) { out.insert(l.from); out.insert(l.to) }
            return out
        }()
        func rank(_ s: Seen) -> Int {
            if s.node.id == selected { return 0 }
            if s.node.state != .established { return 1 }
            return neighbours.contains(s.node.id) ? 2 : 3
        }
        let ordered = visible.sorted { a, b in
            let ra = rank(a), rb = rank(b)
            if ra != rb { return ra < rb }
            if a.p.depth != b.p.depth { return a.p.depth < b.p.depth }
            return a.node.id < b.node.id
        }
        let m = Metrics.for(vp, textScale: textScale)
        var occupied: [CGRect] = visible.map { s in
            let r = s.r * 0.88
            return CGRect(x: s.p.x - r, y: s.p.y - r, width: 2 * r, height: 2 * r)
        }
        occupied.append(vp.isCompact ? CGRect(x: 0, y: vp.height - 43, width: 250, height: 43)
                                     : CGRect(x: 0, y: vp.height / 2 - 123, width: 58, height: 246))
        // Case map UI 2026-12-20: the host's own controls (the compass, the touch buttons) are scored as occupied, so a
        // label prefers a free place over sitting under them (fewer conflicts; not a guaranteed fit on a dense graph).
        occupied.append(contentsOf: reserved)
        let curvePoints: [CGPoint] = snap.links.flatMap { l -> [CGPoint] in
            guard let c = scene.curves[l.id] else { return [] }
            return stride(from: 1, to: 32, by: 2).compactMap { k in
                camera.project(c.point(at: Double(k) / 32), in: vp).map { CGPoint(x: $0.x, y: $0.y) }
            }
        }
        // Stage 7 (performance): the same costs as before, computed without per-candidate copies — curve points counted
        // through a coarse grid, and only rectangles that touch the candidate summed (in the same order, so every cost and
        // therefore every placement is unchanged).
        let crowding = CurvePointGrid(curvePoints)
        let occupiedGrid = RectGrid(occupied, bounds: gridBounds)
        var placed: [CGRect] = []
        var placedGrid = RectGrid([], bounds: gridBounds)
        var out: [SpatialLabel] = []
        let directions: [(Double, Double)] = [(0, 1), (0, -1), (1, 0), (-1, 0), (0.66, 1), (-0.66, 1), (0.66, -1), (-0.66, -1)]
        func overlap(_ box: CGRect) -> Double {
            var sum = 0.0
            for i in occupiedGrid.indices(near: box) where occupied[i].intersects(box) { sum += area(occupied[i].intersection(box)) }
            for i in placedGrid.indices(near: box) where placed[i].intersects(box) { sum += area(placed[i].intersection(box)) }
            return sum
        }
        var attempts = 0
        for s in ordered {
            let hi = s.node.id == selected
            if !showAll && !hi { continue }
            // Level of detail (stage 7): only the first `maxLabelAttempts` in priority order are tried — selection,
            // warnings, neighbours, then nearest. A view this full could not show more without overlap anyway.
            if !hi && attempts >= Self.maxLabelAttempts { continue }
            attempts += 1
            // iPhone check 2026-12-18: long titles ran off both screen edges on one line. A label is at most
            // `maxTextWidth` wide (the selected callout may use the whole width) and is shortened with "…"; the full
            // title is in the selection card, the inspector and the List.
            let limit = Self.maxTextWidth(vp, selected: hi)
            let title = Self.fit(s.node.title, limit: limit) { measure($0, true) }
            let subtitle = m.showsSubtitle ? Self.fit(s.node.subtitle, limit: limit) { measure($0, false) } : s.node.subtitle
            var w = measure(title, true) + (vp.isCompact ? 14 : 21)
            if m.showsSubtitle { w = max(w, measure(subtitle, false) + 18) }
            let h = m.height
            var best = CGRect.zero, price = Double.infinity
            for rad in [0.0, 25, 50, 90, 130] {
                for (dx, dy) in directions {
                    let r = s.r + (hi ? 13 : 6) + rad
                    let x = min(max(s.p.x + dx * (r + w / 2) - w / 2, Self.edgeInset), vp.width - w - Self.edgeInset)
                    let y = min(max(s.p.y + dy * (r + h / 2) - h / 2, Self.edgeInset), vp.height - h - Self.edgeInset)
                    let box = CGRect(x: x, y: y, width: w, height: h)
                    // Crowding and overlap are never negative: a candidate whose fixed part already costs as much as
                    // the best so far cannot win, so its counts are not taken (same choice, less work).
                    let fixed = rad + abs(dx) * 4 + (dy < 0 ? 2 : 0)
                    if fixed >= price { continue }
                    let crowd = Double(crowding.count(in: box)) * 5
                    let cost = crowd + overlap(box) * 50 + fixed
                    if cost < price { price = cost; best = box }
                }
            }
            // Never draw a label over another label (the selected callout always shows).
            if !hi && placedGrid.indices(near: best).contains(where: { area(placed[$0].intersection(best)) > 0 }) { continue }
            placed.append(best.insetBy(dx: -3, dy: -3))
            placedGrid.insert(placed[placed.count - 1], index: placed.count - 1)
            let end = CGPoint(x: min(max(s.p.x, best.minX + 5), best.maxX - 5), y: min(max(s.p.y, best.minY + 5), best.maxY - 5))
            let len = hypot(end.x - s.p.x, end.y - s.p.y)
            var leader: [CGPoint] = []
            if len > s.r + 20 {
                leader = [CGPoint(x: s.p.x + (end.x - s.p.x) * s.r / len, y: s.p.y + (end.y - s.p.y) * s.r / len), end]
            }
            out.append(SpatialLabel(id: s.node.id, title: title, subtitle: subtitle, rect: best,
                                    anchor: CGPoint(x: s.p.x, y: s.p.y), leader: leader, highlighted: hi,
                                    color: SpatialPalette.node(s.node), radius: s.r))
        }
        return out
    }

    /// How far a label stays inside the view's edges (case map UI 2026-12-20: was 5 / 4 points).
    public static let edgeInset = 10.0

    /// Labels tried per frame, in priority order (the selected record's callout always is).
    public static let maxLabelAttempts = 120

    /// The widest a label's text may be: a third of a wide view (at most 280 pt), a little over half a phone's; the
    /// selected callout may use the view's width less its margins.
    static func maxTextWidth(_ vp: SpatialViewport, selected: Bool) -> Double {
        if selected { return max(80, vp.width - 40) }
        return vp.isCompact ? max(80, min(200, vp.width * 0.55)) : max(120, min(280, vp.width / 3))
    }

    /// `text` shortened with a trailing "…" until `measure` says it fits `limit` (unchanged when it already fits).
    static func fit(_ text: String, limit: Double, measure: (String) -> Double) -> String {
        guard measure(text) > limit, text.count > 1 else { return text }
        var lo = 0, hi = text.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            let candidate = String(text.prefix(mid)).trimmingCharacters(in: .whitespaces) + "…"
            if measure(candidate) <= limit { lo = mid } else { hi = mid - 1 }
        }
        return String(text.prefix(max(lo, 1))).trimmingCharacters(in: .whitespaces) + "…"
    }

    static func area(_ r: CGRect) -> Double { r.isNull || r.isEmpty ? 0 : Double(r.width * r.height) }

    /// Rectangles (or points, as empty rectangles) bucketed by a coarse screen grid: `indices(near:)` gives, in ascending
    /// order, every rectangle that can touch the box — so sums over them are taken in the original order.
    /// Everything is clipped to `bounds` (the viewport with a margin: no label, centre or candidate lies outside it).
    struct RectGrid {
        private var cells: [Int64: [Int]] = [:]
        let bounds: CGRect
        init(_ rects: [CGRect], bounds: CGRect) {
            self.bounds = bounds
            for (i, r) in rects.enumerated() { insert(r, index: i) }
        }
        mutating func insert(_ rect: CGRect, index: Int) {
            let r = rect.width == 0 && rect.height == 0 ? rect : rect.intersection(bounds)
            guard !r.isNull, r.minX.isFinite, r.maxX.isFinite, r.minY.isFinite, r.maxY.isFinite else { return }
            for i in CurvePointGrid.index(r.minX)...CurvePointGrid.index(r.maxX) {
                for j in CurvePointGrid.index(r.minY)...CurvePointGrid.index(r.maxY) { cells[CurvePointGrid.key(i, j), default: []].append(index) }
            }
        }
        func indices(near query: CGRect) -> [Int] {
            let box = query.intersection(bounds)
            guard !cells.isEmpty, !box.isNull, box.minX.isFinite, box.maxX.isFinite, box.minY.isFinite, box.maxY.isFinite else { return [] }
            let i0 = CurvePointGrid.index(box.minX), i1 = CurvePointGrid.index(box.maxX)
            let j0 = CurvePointGrid.index(box.minY), j1 = CurvePointGrid.index(box.maxY)
            if i0 == i1 && j0 == j1 { return cells[CurvePointGrid.key(i0, j0)] ?? [] }
            var found: [Int] = []
            for i in i0...i1 {
                for j in j0...j1 { found.append(contentsOf: cells[CurvePointGrid.key(i, j)] ?? []) }
            }
            found.sort()
            var out: [Int] = []
            out.reserveCapacity(found.count)
            for v in found where out.last != v { out.append(v) }
            return out
        }
    }

    /// Projected curve points bucketed by a coarse screen grid, so a candidate rectangle counts only the points of the
    /// cells it touches (the same count as testing every point).
    struct CurvePointGrid {
        static let cell = 48.0
        private var cells: [Int64: [CGPoint]] = [:]
        init(_ points: [CGPoint]) {
            for p in points where p.x.isFinite && p.y.isFinite { cells[Self.key(Self.index(p.x), Self.index(p.y)), default: []].append(p) }
        }
        static func index(_ v: Double) -> Int { Int(min(max((v / cell).rounded(.down), -1_000_000), 1_000_000)) }
        static func key(_ i: Int, _ j: Int) -> Int64 { Int64(i) << 32 | Int64(UInt32(bitPattern: Int32(j))) }
        func count(in box: CGRect) -> Int {
            guard !cells.isEmpty, box.minX.isFinite, box.maxX.isFinite, box.minY.isFinite, box.maxY.isFinite else { return 0 }
            var n = 0
            for i in Self.index(box.minX)...Self.index(box.maxX) {
                for j in Self.index(box.minY)...Self.index(box.maxY) {
                    guard let ps = cells[Self.key(i, j)] else { continue }
                    for p in ps where box.contains(p) { n += 1 }
                }
            }
            return n
        }
    }

    public struct CompassAxis: Sendable {
        public let label: String
        public let dx: Double
        public let dy: Double
        public let towardViewer: Double
        public let color: SpatialColor
    }

    /// The compass: the X, Y and Z axes as seen by the camera, far axis first.
    public static func compass(_ camera: OrbitCamera) -> [CompassAxis] {
        let axes: [(String, SIMD3<Double>, SpatialColor)] = [("X", SIMD3(1, 0, 0), SpatialPalette.coral),
                                                             ("Y", SIMD3(0, 1, 0), SpatialPalette.mint),
                                                             ("Z", SIMD3(0, 0, 1), SpatialPalette.blue)]
        var out: [CompassAxis] = []
        for (name, a, col) in axes {
            out.append(CompassAxis(label: name, dx: simd_dot(a, camera.right), dy: simd_dot(a, camera.up),
                                   towardViewer: simd_dot(a, camera.back), color: col))
        }
        return out.sorted { $0.towardViewer < $1.towardViewer }
    }
}

extension SpatialColor {
    nonisolated var swiftUI: Color { Color(.sRGB, red: srgb.x, green: srgb.y, blue: srgb.z, opacity: 1) }
}

/// The labels last drawn (their rectangles, for label taps), with the scene identity and camera they were laid out for —
/// a tap uses them only while both still match what is on screen (identity, not generation: never reused).
/// Measured label widths by text, role and point size (stage 7: a frame re-measured every label's text before). Bounded:
/// cleared when it grows past `limit` entries. Widths only — never case data beyond the titles already on screen, and
/// nothing is kept on disk.
final nonisolated class SpatialTextWidths: @unchecked Sendable {
    static let shared = SpatialTextWidths()
    static let limit = 20_000
    private let lock = NSLock()
    private var widths: [String: Double] = [:]
    func width(_ text: String, title: Bool, size: Double, measure: () -> Double) -> Double {
        let key = (title ? "t" : "s") + String(size) + "|" + text
        lock.lock()
        if let w = widths[key] { lock.unlock(); return w }
        lock.unlock()
        let w = measure()
        lock.lock()
        if widths.count >= Self.limit { widths.removeAll(keepingCapacity: true) }
        widths[key] = w
        lock.unlock()
        return w
    }
    func clear() { lock.lock(); widths.removeAll(); lock.unlock() }
}

public final nonisolated class SpatialLabelCache: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: (identity: UInt64, camera: OrbitCamera, hits: [SpatialLabelHit])?
    public init() {}

    func store(identity: UInt64, camera: OrbitCamera, hits: [SpatialLabelHit]) {
        lock.lock(); stored = (identity, camera, hits); lock.unlock()
    }
    public func hits(identity: UInt64, camera: OrbitCamera) -> [SpatialLabelHit] {
        lock.lock(); defer { lock.unlock() }
        guard let s = stored, s.identity == identity, s.camera == camera else { return [] }
        return s.hits
    }
    public func clear() { lock.lock(); stored = nil; lock.unlock() }
}

/// The overlay: labels, selection brackets, the selected link's verb and (regular width) the compass.
struct SpatialOverlay: View {
    let scene: SpatialScene?
    let camera: OrbitCamera
    let selected: SpatialID?
    let showLabels: Bool
    var cache: SpatialLabelCache? = nil
    /// Points the compass moves down (the touch chrome's Back / Fit / View buttons own the top-right corner; iPad walk
    /// 2026-12-17: the badge sat partly under them).
    var compassDrop: Double = 0
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let style = Style(highContrast: contrast == .increased, textScale: Self.textScale(typeSize))
        Canvas { ctx, size in
            let vp = SpatialViewport(width: Double(size.width), height: Double(size.height))
            if let scene {
                let labels = Self.draw(&ctx, scene: scene, camera: camera, vp: vp, selected: selected, showLabels: showLabels, style: style,
                                       compassDrop: compassDrop)
                cache?.store(identity: scene.identity, camera: camera, hits: labels.map {
                    SpatialLabelHit(id: $0.id, x: Double($0.rect.minX), y: Double($0.rect.minY), width: Double($0.rect.width),
                                    height: Double($0.rect.height), highlighted: $0.highlighted)
                })
            }
            if !vp.isCompact && vp.isUsable {
                Self.drawCompass(&ctx, camera: camera, vp: vp, drop: compassDrop, appearance: scene?.appearance ?? .dark)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Increase Contrast: opaque label backs, light edges and heavier strokes. Dynamic Type: larger label text.
    struct Style {
        var highContrast = false
        var textScale = 1.0
    }

    static func textScale(_ t: DynamicTypeSize) -> Double {
        switch t {
        case .xSmall: return 0.85
        case .small: return 0.9
        case .medium: return 0.95
        case .large: return 1
        case .xLarge: return 1.1
        case .xxLarge: return 1.2
        case .xxxLarge: return 1.3
        default: return 1.5
        }
    }

    /// Label colours per appearance (owner 2026-12-18: the map follows the app's Light/Dark). Dark: the reference's
    /// navy capsules with pale ink; Light: white capsules with the app's deep ink and violet edges.
    struct Ink {
        let calloutFill, labelFill, labelEdge, labelInk: Color
        /// A record's tint as text on these capsules (darkened in Light mode so it stays readable).
        let tint: (SpatialColor) -> Color
        static func of(_ a: SpatialAppearance) -> Ink {
            switch a {
            case .dark:
                return Ink(calloutFill: Color(.sRGB, red: 0.11, green: 0.18, blue: 0.26),
                           labelFill: Color(.sRGB, red: 0.035, green: 0.078, blue: 0.14, opacity: 0.92),
                           labelEdge: Color(.sRGB, red: 0.17, green: 0.25, blue: 0.35),
                           labelInk: Color(.sRGB, red: 0.88, green: 0.94, blue: 1),
                           tint: { $0.swiftUI })
            case .light:
                return Ink(calloutFill: Color(.sRGB, red: 0.95, green: 0.93, blue: 1),
                           labelFill: Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 0.94),
                           labelEdge: Color(.sRGB, red: 0.80, green: 0.77, blue: 0.95),
                           labelInk: Color(.sRGB, red: 0.13, green: 0.11, blue: 0.24),
                           tint: { c in
                               var h = SpatialBrand.hsl(c.srgb); h.z = min(h.z, 0.42)
                               return SpatialColor(srgb: SpatialBrand.rgb(h)).swiftUI
                           })
            }
        }
    }

    static func titleFont(_ vp: SpatialViewport, textScale: Double = 1) -> Font {
        .system(size: SpatialLabelLayout.Metrics.for(vp, textScale: textScale).titleSize, weight: .semibold)
    }

    @discardableResult
    static func draw(_ ctx: inout GraphicsContext, scene: SpatialScene, camera: OrbitCamera, vp: SpatialViewport,
                     selected: SpatialID?, showLabels: Bool, style: Style = Style(), compassDrop: Double = 0) -> [SpatialLabel] {
        let metrics = SpatialLabelLayout.Metrics.for(vp, textScale: style.textScale)
        let titleFont = Self.titleFont(vp, textScale: style.textScale), subFont = Font.system(size: 11 * min(1.6, style.textScale))
        let resolvedContext = ctx
        let ink = Ink.of(scene.appearance)
        let edgeWidth: CGFloat = style.highContrast ? 2 : 1
        let labels = SpatialLabelLayout.layout(scene: scene, camera: camera, viewport: vp, selected: selected,
                                               showAll: showLabels, textScale: style.textScale,
                                               reserved: Self.reserved(vp, compassDrop: compassDrop)) { text, title in
            let size = title ? metrics.titleSize : 11 * min(1.6, style.textScale)
            return SpatialTextWidths.shared.width(text, title: title, size: size) {
                Double(resolvedContext.resolve(Text(text).font(title ? titleFont : subFont)).measure(in: CGSize(width: 2000, height: 100)).width)
            }
        }
        for l in labels {
            let tint = ink.tint(l.color)
            if l.leader.count == 2 {
                var p = Path(); p.move(to: l.leader[0]); p.addLine(to: l.leader[1])
                ctx.stroke(p, with: .color(tint.opacity(0.52)), lineWidth: 1)
            }
            if l.highlighted {
                let r = l.radius + 8
                let ring = Path(ellipseIn: CGRect(x: l.anchor.x - r, y: l.anchor.y - r, width: 2 * r, height: 2 * r))
                ctx.stroke(ring, with: .color(tint), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            let capsule = Path(roundedRect: l.rect, cornerRadius: 10)
            let fill: Color = l.highlighted ? ink.calloutFill : (style.highContrast ? ink.calloutFill.opacity(1) : ink.labelFill)
            let edge: Color = l.highlighted ? tint : (style.highContrast ? ink.labelInk : ink.labelEdge)
            // Case map UI 2026-12-20: titles in the appearance's high-contrast ink (the tint stays on the edge, ring and
            // subtitle), so a selected title is as readable as any other.
            let textInk: Color = ink.labelInk
            ctx.fill(capsule, with: .color(fill))
            ctx.stroke(capsule, with: .color(edge), lineWidth: l.highlighted ? edgeWidth + 0.5 : edgeWidth)
            let titleY = metrics.showsSubtitle ? l.rect.minY + l.rect.height * 0.32 : l.rect.midY
            ctx.draw(Text(l.title).font(titleFont).foregroundColor(textInk), at: CGPoint(x: l.rect.midX, y: titleY))
            if metrics.showsSubtitle {
                ctx.draw(Text(l.subtitle).font(subFont).foregroundColor(style.highContrast ? ink.labelInk : tint),
                         at: CGPoint(x: l.rect.midX, y: l.rect.minY + l.rect.height * 0.73))
            }
        }
        // The selected link's verb at its curve's midpoint.
        if let s = selected, let link = scene.snapshot.link(s), let c = scene.curves[s], let p = camera.project(c.midpoint, in: vp) {
            let a = scene.snapshot.node(link.from)?.kind ?? .unknown, b = scene.snapshot.node(link.to)?.kind ?? .unknown
            let tint = ink.tint(SpatialPalette.link(link, from: a, to: b))
            let text = ctx.resolve(Text(link.relation).font(.system(size: 12, weight: .bold)).foregroundColor(tint))
            let w = text.measure(in: CGSize(width: 1000, height: 100)).width + 16
            let box = Path(roundedRect: CGRect(x: p.x - w / 2, y: p.y - 12, width: w, height: 24), cornerRadius: 7)
            ctx.fill(box, with: .color(scene.appearance == .dark ? Color(.sRGB, red: 0.05, green: 0.086, blue: 0.15) : ink.labelFill))
            ctx.stroke(box, with: .color(tint), lineWidth: edgeWidth)
            ctx.draw(text, at: CGPoint(x: p.x, y: p.y))
        }
        return labels
    }

    /// The overlay's own controls, kept free of labels: the compass (regular width, where `drawCompass` puts it) and, when
    /// the compass is dropped below the touch chrome, the touch buttons above it (Back, Fit, View: 3 × 44 + padding).
    static func reserved(_ vp: SpatialViewport, compassDrop: Double) -> [CGRect] {
        var out: [CGRect] = []
        if !vp.isCompact { out.append(CGRect(x: vp.width - 88, y: compassDrop, width: 88, height: 88)) }
        if compassDrop > 0 { out.append(CGRect(x: vp.width - 156, y: 0, width: 156, height: compassDrop)) }
        return out
    }

    static func drawCompass(_ ctx: inout GraphicsContext, camera: OrbitCamera, vp: SpatialViewport, drop: Double = 0,
                            appearance: SpatialAppearance = .dark) {
        let centre = CGPoint(x: vp.width - 43, y: 44 + drop)
        let disc = Path(ellipseIn: CGRect(x: centre.x - 39, y: centre.y - 39, width: 78, height: 78))
        let ink = Ink.of(appearance)
        ctx.fill(disc, with: .color(appearance == .dark ? Color(.sRGB, red: 0.03, green: 0.075, blue: 0.13, opacity: 0.6) : ink.labelFill))
        ctx.stroke(disc, with: .color(ink.labelEdge), lineWidth: 1)
        for axis in SpatialLabelLayout.compass(camera) {
            let tip = CGPoint(x: centre.x + axis.dx * 27, y: centre.y - axis.dy * 27)
            var line = Path(); line.move(to: centre); line.addLine(to: tip)
            ctx.stroke(line, with: .color(axis.color.swiftUI), lineWidth: 1.7)
            ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 7, y: tip.y - 7, width: 14, height: 14)), with: .color(axis.color.swiftUI))
            ctx.draw(Text(verbatim: axis.label).font(.system(size: 9, weight: .bold)).foregroundColor(Color(.sRGB, red: 0.02, green: 0.08, blue: 0.15)), at: tip)
        }
    }
}
