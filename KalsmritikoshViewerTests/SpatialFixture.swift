//
//  SpatialFixture.swift
//  KalsmritikoshViewerTests (also compiled into KalsmritikoshTests, so these run on iOS and on the Mac)
//
//  3D kit (owner instructions 2026-12-15) — the shared fixture helper. Reads the synthetic INV-2041 reference from the
//  repository as a TEST resource only (it is in neither app bundle), maps it into the production SpatialSnapshot, and
//  runs the production projection and curve code for a pose's INPUTS (viewport, yaw, tilt, distance, target, spread).
//  The expected outputs in the JSON are decoded separately and never copied into a capture.
//

import Foundation
#if canImport(KalsmritikoshViewer)   // the Viewer's own tests; in KalsmritikoshTests (Mac and iOS) the app module
@testable import KalsmritikoshViewer
#else
@testable import Kalsmritikosh
#endif

nonisolated enum SpatialFixture {

    static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static let kitURL = repoRoot.appendingPathComponent("docs/owner-instructions-2026-12-15/3d-kit", isDirectory: true)
    static let jsonURL = kitURL.appendingPathComponent("INV-2041-reference.json")

    struct Node: Decodable { let id, name, role, color: String; let radius: Double; let desk, phone: [Double] }
    struct Link: Decodable { let id, from, to, name, color: String; let bend: Double }
    struct SourceLine: Decodable { let page: Int; let line, sha256: String }
    /// A pose's inputs. The expected fields (`projectedXY`, `edgeMidXY`) are decoded only for comparison.
    struct Pose: Decodable {
        let id: String
        let width, height, yaw, tilt, distance, spread: Double
        let target: [Double]
        let projectedXY: [String: [Double]]
        let edgeMidXY: [String: [Double]]
    }
    struct File: Decodable {
        let nodes: [Node]; let links: [Link]; let traceIDs: [String]; let sourceLines: [SourceLine]; let poses: [Pose]
    }

    /// The evidence states of the acceptance case (§6.1).
    enum CaseState { case missing, received, altered }

    static func load() throws -> File {
        try JSONDecoder().decode(File.self, from: Data(contentsOf: jsonURL))
    }

    static let caseID = "INV-2041"
    static func id(_ fixtureID: String) -> SpatialID { SpatialID(caseID: caseID, originType: "fixture", recordID: fixtureID) }
    static let scope = ScopeToken(caseID: caseID, revision: "reference-1", permissionEpoch: 1, filterGeneration: 1)

    static func kind(_ id: String, _ state: CaseState) -> SpatialKind {
        switch id {
        case "acct": return .account
        case "a", "b": return .debit
        case "inv": return .invoiceReference
        case "s1", "s2": return .evidencePart
        case "book": return .sourceSet
        case "s3": return state == .received ? .evidencePart : .gap
        case "r": return state == .received ? .credit : .question
        default: return .unknown
        }
    }

    /// The fixture as a production snapshot, placed for the given width class (fixture coordinates: tests only).
    /// `typed`: the host's typed distinctions of the high-detail path (owner 2026-12-17) — pages 1–3 are bank-statement
    /// pages, "book" the statement set, and R-19 (received) the settlement rule's supported full reversal of P-42.
    static func snapshot(_ file: File, compact: Bool, state: CaseState = .missing, selected: String? = "b",
                         typed: Bool = false) throws -> SpatialSnapshot {
        let unresolved: Set<String> = state == .received ? [] : ["e8", "e9", "e10"]
        let nodes = file.nodes.map { n -> SpatialNode in
            let t = compact ? n.phone : n.desk
            let held: SpatialNodeState = state == .missing ? .missing : .held
            let st: SpatialNodeState = (n.id == "s3" || n.id == "r") && state != .received ? (n.id == "r" ? .open : held) : .established
            // The reference's words per state (§6.1): the fixture's names are the received state's.
            let words: [CaseState: [String: (String, String)]] = [
                .missing: ["s3": ("Page 3 missing", "Request pending"), "r": ("Reversal?", "Open question")],
                .altered: ["s3": ("Page 3 on hold", "Check required"), "r": ("R-19 on hold", "Unverified copy")]]
            let w = words[state]?[n.id] ?? (n.name, n.role)
            return SpatialNode(id: id(n.id), kind: kind(n.id, state), title: w.0, subtitle: w.1, state: st,
                               origins: [OriginKey(type: "fixture", recordID: n.id)],
                               placement: SpatialLayout.reference(x: t[0], y: t[1], depth: t[2], compact: compact),
                               radius: n.radius, sourceGroup: ["s1", "s2", "s3", "book"].contains(n.id) ? "B-01" : nil,
                               currency: ["a", "b", "r"].contains(n.id) ? "INR" : nil,
                               detail: typed ? detail(n.id, state) : nil)
        }
        let verbs: [CaseState: [String: String]] = [.missing: ["e8": "Missing", "e9": "Check needed", "e10": "Unresolved"],
                                                    .altered: ["e8": "On hold", "e9": "Check failed", "e10": "Unresolved"]]
        let links = file.links.map { l in
            SpatialLink(id: id(l.id), from: id(l.from), to: id(l.to), relation: verbs[state]?[l.id] ?? l.name, directed: true,
                        state: unresolved.contains(l.id) ? .unresolved : .established,
                        basis: [OriginKey(type: "fixture", recordID: l.id)], featured: l.id == "e10", bend: l.bend)
        }
        return try SpatialSnapshot(scope: scope, nodes: nodes, links: links, selected: selected.map(id))
    }

    static func detail(_ id: String, _ state: CaseState) -> SpatialNodeDetail? {
        switch id {
        case "s1", "s2": return .statementPage
        case "s3": return state == .received ? .statementPage : nil
        case "book": return .statementSet
        case "r": return state == .received ? .supportedReversal : nil
        default: return nil
        }
    }

    static func camera(_ p: Pose) -> OrbitCamera {
        OrbitCamera(yaw: p.yaw, tilt: p.tilt, distance: p.distance,
                    target: SIMD3(p.target[0], p.target[1], p.target[2]), spread: p.spread)
    }

    /// The production curve for a link in a snapshot at a spread and mesh scale.
    static func curve(_ l: SpatialLink, in s: SpatialSnapshot, spread: Double, meshScale: Double) -> SpatialCurve? {
        guard let a = s.node(l.from), let b = s.node(l.to) else { return nil }
        return SpatialCurve.make(from: SpatialLayout.world(a.placement, spread: spread),
                                 to: SpatialLayout.world(b.placement, spread: spread),
                                 bend: l.bend ?? 0, lift: SpatialCurve.lift(featured: l.featured), spread: spread,
                                 fromMargin: SpatialCurve.margin(radius: a.radius, kind: a.kind, meshScale: meshScale),
                                 toMargin: SpatialCurve.margin(radius: b.radius, kind: b.kind, meshScale: meshScale))
    }

    /// One pose captured with production code, before label offsets, rounding, visibility filtering or pixel conversion.
    /// Keys are the fixture's own IDs. A point outside the camera range is reported as missing (the checker then fails).
    static func capture(_ pose: Pose, _ file: File) throws -> [String: Any] {
        let vp = SpatialViewport(width: pose.width, height: pose.height)
        let cam = camera(pose)
        let snap = try snapshot(file, compact: vp.isCompact)
        var nodesXY: [String: [Double]] = [:], edgesXY: [String: [Double]] = [:]
        for n in file.nodes {
            guard let node = snap.node(id(n.id)),
                  let p = cam.project(SpatialLayout.world(node.placement, spread: cam.spread), in: vp) else { continue }
            nodesXY[n.id] = [p.x, p.y]
        }
        for l in file.links {
            guard let link = snap.link(id(l.id)), let c = curve(link, in: snap, spread: cam.spread, meshScale: vp.meshScale),
                  let p = cam.project(c.midpoint, in: vp) else { continue }
            edgesXY[l.id] = [p.x, p.y]
        }
        return ["id": pose.id, "projectedXY": nodesXY, "edgeMidXY": edgesXY]
    }

    /// The combined capture file for all poses: {"poses": [...]}.
    static func captureJSON(_ file: File) throws -> Data {
        let poses = try file.poses.map { try capture($0, file) }
        return try JSONSerialization.data(withJSONObject: ["poses": poses], options: [.prettyPrinted, .sortedKeys])
    }
}
