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
        public static func `for`(_ vp: SpatialViewport) -> Metrics {
            vp.isCompact ? Metrics(titleSize: 11, height: 23, showsSubtitle: false)
                : Metrics(titleSize: vp.width < 820 ? 12 : 14, height: 41, showsSubtitle: true)
        }
    }

    /// Projected radius of a node's glyph in points.
    static func projectedRadius(_ n: SpatialNode, depth: Double, camera: OrbitCamera, vp: SpatialViewport) -> Double {
        n.radius * vp.meshScale * camera.focal(vp) / max(depth, 10)
    }

    /// Lay out the labels. `measure(text, isTitle)` returns the text width in points.
    public static func layout(scene: SpatialScene, camera: OrbitCamera, viewport vp: SpatialViewport, selected: SpatialID?,
                              showAll: Bool, measure: (String, Bool) -> Double) -> [SpatialLabel] {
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
        let visible = seen.filter { s in
            s.node.id == selected || !seen.contains { o in
                o.node.id != s.node.id && o.p.depth < s.p.depth - 1 && hypot(o.p.x - s.p.x, o.p.y - s.p.y) < o.r * 0.8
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
        let m = Metrics.for(vp)
        var occupied: [CGRect] = visible.map { s in
            let r = s.r * 0.88
            return CGRect(x: s.p.x - r, y: s.p.y - r, width: 2 * r, height: 2 * r)
        }
        occupied.append(vp.isCompact ? CGRect(x: 0, y: vp.height - 43, width: 250, height: 43)
                                     : CGRect(x: 0, y: vp.height / 2 - 123, width: 58, height: 246))
        let curvePoints: [CGPoint] = snap.links.flatMap { l -> [CGPoint] in
            guard let c = scene.curves[l.id] else { return [] }
            return stride(from: 1, to: 32, by: 2).compactMap { k in
                camera.project(c.point(at: Double(k) / 32), in: vp).map { CGPoint(x: $0.x, y: $0.y) }
            }
        }
        var placed: [CGRect] = []
        var out: [SpatialLabel] = []
        let directions: [(Double, Double)] = [(0, 1), (0, -1), (1, 0), (-1, 0), (0.66, 1), (-0.66, 1), (0.66, -1), (-0.66, -1)]
        for s in ordered {
            let hi = s.node.id == selected
            if !showAll && !hi { continue }
            var w = measure(s.node.title, true) + (vp.isCompact ? 14 : 21)
            if m.showsSubtitle { w = max(w, measure(s.node.subtitle, false) + 18) }
            let h = m.height
            var best = CGRect.zero, price = Double.infinity
            for rad in [0.0, 25, 50, 90, 130] {
                for (dx, dy) in directions {
                    let r = s.r + (hi ? 13 : 6) + rad
                    let x = min(max(s.p.x + dx * (r + w / 2) - w / 2, 5), vp.width - w - 5)
                    let y = min(max(s.p.y + dy * (r + h / 2) - h / 2, 4), vp.height - h - 4)
                    let box = CGRect(x: x, y: y, width: w, height: h)
                    let crowd = Double(curvePoints.filter { box.contains($0) }.count) * 5
                    let overlap = (occupied + placed).reduce(0.0) { $0 + area($1.intersection(box)) }
                    let cost = crowd + overlap * 50 + rad + abs(dx) * 4 + (dy < 0 ? 2 : 0)
                    if cost < price { price = cost; best = box }
                }
            }
            // Never draw a label over another label (the selected callout always shows).
            if !hi && placed.contains(where: { area($0.intersection(best)) > 0 }) { continue }
            placed.append(best.insetBy(dx: -3, dy: -3))
            let end = CGPoint(x: min(max(s.p.x, best.minX + 5), best.maxX - 5), y: min(max(s.p.y, best.minY + 5), best.maxY - 5))
            let len = hypot(end.x - s.p.x, end.y - s.p.y)
            var leader: [CGPoint] = []
            if len > s.r + 20 {
                leader = [CGPoint(x: s.p.x + (end.x - s.p.x) * s.r / len, y: s.p.y + (end.y - s.p.y) * s.r / len), end]
            }
            out.append(SpatialLabel(id: s.node.id, title: s.node.title, subtitle: s.node.subtitle, rect: best,
                                    anchor: CGPoint(x: s.p.x, y: s.p.y), leader: leader, highlighted: hi,
                                    color: SpatialPalette.node(s.node), radius: s.r))
        }
        return out
    }

    static func area(_ r: CGRect) -> Double { r.isNull || r.isEmpty ? 0 : Double(r.width * r.height) }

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

/// The overlay: labels, selection brackets, the selected link's verb and (regular width) the compass.
struct SpatialOverlay: View {
    let scene: SpatialScene?
    let camera: OrbitCamera
    let selected: SpatialID?
    let showLabels: Bool

    var body: some View {
        Canvas { ctx, size in
            let vp = SpatialViewport(width: Double(size.width), height: Double(size.height))
            if let scene { Self.draw(&ctx, scene: scene, camera: camera, vp: vp, selected: selected, showLabels: showLabels) }
            if !vp.isCompact && vp.isUsable { Self.drawCompass(&ctx, camera: camera, vp: vp) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static let calloutFill = Color(.sRGB, red: 0.11, green: 0.18, blue: 0.26)
    static let labelFill = Color(.sRGB, red: 0.035, green: 0.078, blue: 0.14, opacity: 0.92)
    static let labelEdge = Color(.sRGB, red: 0.17, green: 0.25, blue: 0.35)
    static let labelInk = Color(.sRGB, red: 0.88, green: 0.94, blue: 1)

    static func titleFont(_ vp: SpatialViewport) -> Font {
        .system(size: SpatialLabelLayout.Metrics.for(vp).titleSize, weight: .semibold)
    }

    static func draw(_ ctx: inout GraphicsContext, scene: SpatialScene, camera: OrbitCamera, vp: SpatialViewport,
                     selected: SpatialID?, showLabels: Bool) {
        let metrics = SpatialLabelLayout.Metrics.for(vp)
        let titleFont = Self.titleFont(vp), subFont = Font.system(size: 11)
        let resolvedContext = ctx
        let labels = SpatialLabelLayout.layout(scene: scene, camera: camera, viewport: vp, selected: selected,
                                               showAll: showLabels) { text, title in
            Double(resolvedContext.resolve(Text(text).font(title ? titleFont : subFont)).measure(in: CGSize(width: 2000, height: 100)).width)
        }
        for l in labels {
            let tint = l.color.swiftUI
            if l.leader.count == 2 {
                var p = Path(); p.move(to: l.leader[0]); p.addLine(to: l.leader[1])
                ctx.stroke(p, with: .color(tint.opacity(0.52)), lineWidth: 1)
            }
            if l.highlighted {
                let r = l.radius + 8
                let ring = Path(ellipseIn: CGRect(x: l.anchor.x - r, y: l.anchor.y - r, width: 2 * r, height: 2 * r))
                ctx.stroke(ring, with: .color(tint), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            let capsule = Path(roundedRect: l.rect, cornerRadius: 6)
            let fill: Color = l.highlighted ? Self.calloutFill : Self.labelFill
            let edge: Color = l.highlighted ? tint : Self.labelEdge
            let ink: Color = l.highlighted ? tint : Self.labelInk
            ctx.fill(capsule, with: .color(fill))
            ctx.stroke(capsule, with: .color(edge), lineWidth: 1)
            let titleY = metrics.showsSubtitle ? l.rect.minY + 13 : l.rect.midY
            ctx.draw(Text(l.title).font(titleFont).foregroundColor(ink), at: CGPoint(x: l.rect.midX, y: titleY))
            if metrics.showsSubtitle {
                ctx.draw(Text(l.subtitle).font(.system(size: 11)).foregroundColor(tint), at: CGPoint(x: l.rect.midX, y: l.rect.minY + 30))
            }
        }
        // The selected link's verb at its curve's midpoint.
        if let s = selected, let link = scene.snapshot.link(s), let c = scene.curves[s], let p = camera.project(c.midpoint, in: vp) {
            let a = scene.snapshot.node(link.from)?.kind ?? .unknown, b = scene.snapshot.node(link.to)?.kind ?? .unknown
            let tint = SpatialPalette.link(link, from: a, to: b).swiftUI
            let text = ctx.resolve(Text(link.relation).font(.system(size: 12, weight: .bold)).foregroundColor(tint))
            let w = text.measure(in: CGSize(width: 1000, height: 100)).width + 16
            let box = Path(roundedRect: CGRect(x: p.x - w / 2, y: p.y - 12, width: w, height: 24), cornerRadius: 7)
            ctx.fill(box, with: .color(Color(.sRGB, red: 0.05, green: 0.086, blue: 0.15)))
            ctx.stroke(box, with: .color(tint), lineWidth: 1)
            ctx.draw(text, at: CGPoint(x: p.x, y: p.y))
        }
    }

    static func drawCompass(_ ctx: inout GraphicsContext, camera: OrbitCamera, vp: SpatialViewport) {
        let centre = CGPoint(x: vp.width - 43, y: 44)
        let disc = Path(ellipseIn: CGRect(x: centre.x - 39, y: centre.y - 39, width: 78, height: 78))
        ctx.fill(disc, with: .color(Color(.sRGB, red: 0.03, green: 0.075, blue: 0.13, opacity: 0.6)))
        ctx.stroke(disc, with: .color(Color(.sRGB, red: 0.145, green: 0.216, blue: 0.30)), lineWidth: 1)
        for axis in SpatialLabelLayout.compass(camera) {
            let tip = CGPoint(x: centre.x + axis.dx * 27, y: centre.y - axis.dy * 27)
            var line = Path(); line.move(to: centre); line.addLine(to: tip)
            ctx.stroke(line, with: .color(axis.color.swiftUI), lineWidth: 1.7)
            ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 7, y: tip.y - 7, width: 14, height: 14)), with: .color(axis.color.swiftUI))
            ctx.draw(Text(verbatim: axis.label).font(.system(size: 9, weight: .bold)).foregroundColor(Color(.sRGB, red: 0.02, green: 0.08, blue: 0.15)), at: tip)
        }
    }
}
