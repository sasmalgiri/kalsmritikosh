//
//  SpatialMeshes.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §4.2 — physical glyphs with real front, side and back faces, built from cached
//  canonical geometry and drawn instanced (never a rotating stack of flat icons). The recipes follow the reference's
//  makeNode (HTML lines 117–149): the account globe with latitude/meridian rings, tilted belt and satellite; the debit
//  coin stack with rims and the currency mark; the violet invoice sheets and mint statement pages with thickness, offset
//  edges and raised text bars; the teal statement-set drums; the coral wire box (gap) and wire octahedron (question);
//  the mint open torus with its cone (a credit explicitly linked to its debit). Other domain kinds get their own glyphs
//  (person bust, organisation building, event marker, location pin, document stack) and unknown kinds a neutral solid.
//  Links: a 32-segment 7-sided tube with a cone at 61 % (directed, established) or 18 dashes (unresolved).
//  This file is pure CPU geometry (no Metal), so the scene is testable without a GPU.
//

import Foundation
import simd

// MARK: GPU layouts (must match SpatialShaders.metal)

/// 28 bytes: packed position, packed normal, part (offset added to the instance index; 0 for canonical meshes).
public nonisolated struct SpatialVertex: Equatable, Sendable {
    public var px, py, pz, nx, ny, nz: Float
    public var part: UInt32
    init(_ p: SIMD3<Double>, _ n: SIMD3<Double>, part: UInt32 = 0) {
        px = Float(p.x); py = Float(p.y); pz = Float(p.z); nx = Float(n.x); ny = Float(n.y); nz = Float(n.z)
        self.part = part
    }
    var position: SIMD3<Double> { SIMD3(Double(px), Double(py), Double(pz)) }
}

/// 144 bytes: model matrix, normal matrix columns, linear colour, flags (bit 0 unlit), pick number.
public nonisolated struct SpatialInstance: Equatable, Sendable {
    public var model: simd_float4x4
    public var normal0: SIMD4<Float>
    public var normal1: SIMD4<Float>
    public var normal2: SIMD4<Float>
    public var color: SIMD4<Float>
    public var flags: UInt32
    public var pick: UInt32
    var pad0: UInt32 = 0
    var pad1: UInt32 = 0

    init(model m: simd_double4x4, color: SpatialColor, unlit: Bool, pick: UInt32) {
        model = simd_float4x4(SIMD4<Float>(m.columns.0), SIMD4<Float>(m.columns.1),
                              SIMD4<Float>(m.columns.2), SIMD4<Float>(m.columns.3))
        let upper = simd_double3x3(SIMD3(m.columns.0.x, m.columns.0.y, m.columns.0.z),
                                   SIMD3(m.columns.1.x, m.columns.1.y, m.columns.1.z),
                                   SIMD3(m.columns.2.x, m.columns.2.y, m.columns.2.z))
        let det = simd_determinant(upper)
        let n = abs(det) > 1e-18 ? upper.inverse.transpose : upper
        normal0 = SIMD4(Float(n.columns.0.x), Float(n.columns.0.y), Float(n.columns.0.z), 0)
        normal1 = SIMD4(Float(n.columns.1.x), Float(n.columns.1.y), Float(n.columns.1.z), 0)
        normal2 = SIMD4(Float(n.columns.2.x), Float(n.columns.2.y), Float(n.columns.2.z), 0)
        let l = color.linear
        self.color = SIMD4(Float(l.x), Float(l.y), Float(l.z), 1)
        flags = unlit ? 1 : 0
        self.pick = pick
    }

    /// A studio material part (owner 2026-12-17, the high-detail path): flags bit 1; the linear colour as given by the
    /// model's manifest; metallic and roughness carried in the two spare words (Float bit patterns).
    init(model m: simd_double4x4, linear: SIMD3<Double>, metallic: Double, roughness: Double, pick: UInt32) {
        self.init(model: m, color: SpatialColor(hex: 0), unlit: false, pick: pick)
        color = SIMD4(Float(linear.x), Float(linear.y), Float(linear.z), 1)
        flags = 2
        pad0 = Float(metallic).bitPattern
        pad1 = Float(roughness).bitPattern
    }
}

/// A colour given as sRGB hex, used linear on the GPU.
public nonisolated struct SpatialColor: Hashable, Sendable {
    public let srgb: SIMD3<Double>
    public init(hex: UInt32) {
        srgb = SIMD3(Double((hex >> 16) & 0xff), Double((hex >> 8) & 0xff), Double(hex & 0xff)) / 255
    }
    public init(srgb: SIMD3<Double>) { self.srgb = simd_clamp(srgb, SIMD3(repeating: 0), SIMD3(repeating: 1)) }
    public var linear: SIMD3<Double> {
        func f(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return SIMD3(f(srgb.x), f(srgb.y), f(srgb.z))
    }
}

// MARK: Canonical geometry

public nonisolated struct SpatialMeshData: Sendable {
    public var vertices: [SpatialVertex] = []
    public var indices: [UInt32] = []

    mutating func add(_ p: SIMD3<Double>, _ n: SIMD3<Double>, part: UInt32 = 0) -> UInt32 {
        vertices.append(SpatialVertex(p, n, part: part))
        return UInt32(vertices.count - 1)
    }
    mutating func quad(_ a: UInt32, _ b: UInt32, _ c: UInt32, _ d: UInt32) {
        indices += [a, b, d, b, c, d]
    }
}

/// Cached canonical meshes. Sizes are applied by the instance transform (unit cylinder/box/cone; tori are cached per
/// radius pair because a ring cannot be scaled without flattening its tube).
public nonisolated enum SpatialMeshKey: Hashable, Comparable, Sendable {
    case sphere
    case cylinder(segments: Int)
    case cone(segments: Int)
    case box
    case torus(major: Double, tube: Double, radialSegments: Int, tubularSegments: Int, arc: Double)

    var order: String {
        switch self {
        case .sphere: return "a"
        case .cylinder(let s): return "b\(s)"
        case .cone(let s): return "c\(s)"
        case .box: return "d"
        case .torus(let m, let t, let r, let s, let a): return "e\(m)-\(t)-\(r)-\(s)-\(a)"
        }
    }
    public static func < (a: SpatialMeshKey, b: SpatialMeshKey) -> Bool { a.order < b.order }
}

public nonisolated enum SpatialMeshes {

    public static func data(_ key: SpatialMeshKey) -> SpatialMeshData {
        switch key {
        case .sphere: return sphere(widthSegments: 28, heightSegments: 20)
        case .cylinder(let s): return cylinder(top: 1, segments: s)
        case .cone(let s): return cylinder(top: 0, segments: s)
        case .box: return box()
        case .torus(let m, let t, let r, let s, let a): return torus(major: m, tube: t, radial: r, tubular: s, arc: a)
        }
    }

    /// Unit sphere.
    static func sphere(widthSegments w: Int, heightSegments h: Int) -> SpatialMeshData {
        var m = SpatialMeshData()
        for y in 0...h {
            let v = Double(y) / Double(h), theta = v * .pi
            for x in 0...w {
                let u = Double(x) / Double(w), phi = u * 2 * .pi
                let p = SIMD3(-cos(phi) * sin(theta), cos(theta), sin(phi) * sin(theta))
                _ = m.add(p, p)
            }
        }
        for y in 0..<h {
            for x in 0..<w {
                let a = UInt32(y * (w + 1) + x), b = a + 1, c = a + UInt32(w + 1), d = c + 1
                if y != 0 { m.indices += [a, c, b] }
                if y != h - 1 { m.indices += [b, c, d] }
            }
        }
        return m
    }

    /// Unit-height cylinder along Y (centred), bottom radius 1, top radius `top` (0 = cone, apex at +0.5), with caps.
    static func cylinder(top: Double, segments n: Int) -> SpatialMeshData {
        var m = SpatialMeshData()
        let slope = (1 - top)   // radius change over height 1
        for i in 0...n {
            let a = Double(i) / Double(n) * 2 * .pi
            let dir = SIMD3(sin(a), 0, cos(a))
            let normal = simd_normalize(SIMD3(dir.x, slope, dir.z))
            _ = m.add(SIMD3(dir.x * top, 0.5, dir.z * top), normal)
            _ = m.add(SIMD3(dir.x, -0.5, dir.z), normal)
        }
        for i in 0..<n {
            let a = UInt32(2 * i), b = a + 1, c = a + 2, d = a + 3
            m.indices += [a, b, c, b, d, c]
        }
        for (y, r, ny) in [(0.5, top, 1.0), (-0.5, 1.0, -1.0)] where r > 0 {
            let centre = m.add(SIMD3(0, y, 0), SIMD3(0, ny, 0))
            let first = UInt32(m.vertices.count)
            for i in 0...n {
                let a = Double(i) / Double(n) * 2 * .pi
                _ = m.add(SIMD3(sin(a) * r, y, cos(a) * r), SIMD3(0, ny, 0))
            }
            for i in 0..<UInt32(n) {
                if ny > 0 { m.indices += [centre, first + i, first + i + 1] } else { m.indices += [centre, first + i + 1, first + i] }
            }
        }
        return m
    }

    /// Unit box (centred), flat-shaded faces.
    static func box() -> SpatialMeshData {
        var m = SpatialMeshData()
        let faces: [(SIMD3<Double>, SIMD3<Double>, SIMD3<Double>)] = [
            (SIMD3(1, 0, 0), SIMD3(0, 0, -1), SIMD3(0, 1, 0)), (SIMD3(-1, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 0)),
            (SIMD3(0, 1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, -1)), (SIMD3(0, -1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, 1)),
            (SIMD3(0, 0, 1), SIMD3(1, 0, 0), SIMD3(0, 1, 0)), (SIMD3(0, 0, -1), SIMD3(-1, 0, 0), SIMD3(0, 1, 0))]
        for (n, u, v) in faces {
            let c = n * 0.5
            let a = m.add(c - u * 0.5 - v * 0.5, n), b = m.add(c + u * 0.5 - v * 0.5, n)
            let d = m.add(c + u * 0.5 + v * 0.5, n), e = m.add(c - u * 0.5 + v * 0.5, n)
            m.indices += [a, b, d, a, d, e]
        }
        return m
    }

    /// A torus in the XY plane around Z (three.js TorusGeometry), open when arc < 2π.
    static func torus(major R: Double, tube r: Double, radial: Int, tubular: Int, arc: Double) -> SpatialMeshData {
        var m = SpatialMeshData()
        for j in 0...radial {
            for i in 0...tubular {
                let u = Double(i) / Double(tubular) * arc, v = Double(j) / Double(radial) * 2 * .pi
                let p = SIMD3((R + r * cos(v)) * cos(u), (R + r * cos(v)) * sin(u), r * sin(v))
                let centre = SIMD3(R * cos(u), R * sin(u), 0)
                _ = m.add(p, simd_normalize(p - centre))
            }
        }
        for j in 1...radial {
            for i in 1...tubular {
                let a = UInt32((tubular + 1) * j + i - 1), b = UInt32((tubular + 1) * (j - 1) + i - 1)
                let c = UInt32((tubular + 1) * (j - 1) + i), d = UInt32((tubular + 1) * j + i)
                m.indices += [a, b, d, b, c, d]
            }
        }
        return m
    }

    // MARK: Link tube (one combined mesh per scene; `part` selects the link's instance)

    static func appendTube(_ curve: SpatialCurve, radius: Double, part: UInt32, to m: inout SpatialMeshData) {
        let sides = SpatialCurve.tubeSides
        let frames = curve.frames()
        let first = UInt32(m.vertices.count)
        for f in frames {
            let b = simd_normalize(simd_cross(f.t, f.n))
            for s in 0..<sides {
                let a = Double(s) / Double(sides) * 2 * .pi
                let dir = cos(a) * f.n + sin(a) * b
                _ = m.add(f.p + dir * radius, dir, part: part)
            }
        }
        let stride = UInt32(sides)
        for i in 0..<UInt32(frames.count - 1) {
            for s in 0..<stride {
                let a = first + i * stride + s, b = first + i * stride + (s + 1) % stride
                m.quad(a, b, b + stride, a + stride)
            }
        }
    }
}

// MARK: Transforms (three.js conventions: Euler order XYZ, cylinders and cones along +Y)

nonisolated enum SpatialTransform {
    static func translate(_ t: SIMD3<Double>) -> simd_double4x4 {
        var m = matrix_identity_double4x4
        m.columns.3 = SIMD4(t.x, t.y, t.z, 1)
        return m
    }
    static func scale(_ s: SIMD3<Double>) -> simd_double4x4 {
        simd_double4x4(diagonal: SIMD4(s.x, s.y, s.z, 1))
    }
    static func euler(_ x: Double, _ y: Double, _ z: Double) -> simd_double4x4 {
        let rx = simd_double4x4(simd_quatd(angle: x, axis: SIMD3(1, 0, 0)))
        let ry = simd_double4x4(simd_quatd(angle: y, axis: SIMD3(0, 1, 0)))
        let rz = simd_double4x4(simd_quatd(angle: z, axis: SIMD3(0, 0, 1)))
        return rx * ry * rz
    }
    /// Rotate +Y onto `dir`.
    static func align(_ dir: SIMD3<Double>) -> simd_double4x4 {
        let d = simd_normalize(dir)
        if simd_dot(d, SIMD3(0, 1, 0)) < -0.999_999 { return euler(.pi, 0, 0) }
        return simd_double4x4(simd_quatd(from: SIMD3(0, 1, 0), to: d))
    }
    /// A rod (8-sided cylinder) of radius r from a to b.
    static func rod(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ r: Double) -> simd_double4x4 {
        let len = max(simd_distance(a, b), 1e-6)
        return translate((a + b) / 2) * align(b - a) * scale(SIMD3(r, len, r))
    }
}

// MARK: Glyph recipes

/// One canonical mesh placed in a glyph's local frame.
public nonisolated struct SpatialGlyphPart: Sendable {
    public let mesh: SpatialMeshKey
    public let transform: simd_double4x4
    public let color: SpatialColor
    public let unlit: Bool
}

/// Owner 2026-12-18: the app's colour family (SpatialBrand; blue/ocean since the app theme of 2026-12-20); the names keep their roles (account, money, reference,
/// evidence, attention …), not their former hues.
public nonisolated enum SpatialPalette {
    public static let blue = SpatialBrand.accountBlue
    public static let violet = SpatialBrand.referenceLilac
    public static let gold = SpatialBrand.moneyViolet
    public static let mint = SpatialBrand.evidencePeriwinkle
    public static let coral = SpatialBrand.attentionPink
    public static let pale = SpatialBrand.neutralLilac
    public static let rose = SpatialBrand.personIris
    public static let amber = SpatialBrand.eventViolet

    /// The kind's identifying colour (labels, glows, legend). Shape and text always carry the kind too.
    public static func node(_ n: SpatialNode) -> SpatialColor {
        if n.state != .established && n.state != .restricted { return coral }
        switch n.kind {
        case .account: return blue
        case .debit: return gold
        case .invoiceReference: return violet
        case .evidencePart, .sourceSet, .credit, .document: return mint
        case .gap, .question: return coral
        case .person: return rose
        case .organisation: return SpatialBrand.organisationIndigo
        case .event: return amber
        case .location: return SpatialBrand.placeBlue
        case .unknown: return pale
        }
    }

    /// A link's colour: coral while unresolved; otherwise by what it joins (account blue, invoice violet, evidence mint).
    public static func link(_ l: SpatialLink, from a: SpatialKind, to b: SpatialKind) -> SpatialColor {
        if l.state != .established { return coral }
        if a == .account || b == .account { return blue }
        if a == .invoiceReference || b == .invoiceReference { return violet }
        let evidence: Set<SpatialKind> = [.evidencePart, .sourceSet, .credit, .debit, .document]
        return evidence.contains(a) || evidence.contains(b) ? mint : pale
    }
}

public nonisolated enum SpatialGlyphs {

    /// The glyph's bounding radius for live data (the fixture supplies its own).
    public static func radius(_ kind: SpatialKind) -> Double {
        switch kind {
        case .account: return 46
        case .invoiceReference: return 43
        case .evidencePart: return 32
        case .gap: return 34
        case .question, .credit: return 37
        default: return 36
        }
    }

    /// The whole glyph's tilt (the reference's group rotations), so side and back faces show while orbiting.
    static func groupRotation(_ n: SpatialNode) -> simd_double4x4 {
        switch shape(n) {
        case .account: return SpatialTransform.euler(0.12, 0, -0.34)
        case .coins: return SpatialTransform.euler(0.47, -0.34, -0.10)
        case .sheets: return SpatialTransform.euler(-0.49, 0.43, 0.06)
        case .drums: return SpatialTransform.euler(-0.08, -0.53, 0.08)
        case .torus: return SpatialTransform.euler(-0.23, -0.24, 0.22)
        case .wireBox, .wireOctahedron: return SpatialTransform.euler(-0.27, 0.54, -0.11)
        default: return SpatialTransform.euler(-0.12, 0.42, 0)
        }
    }

    enum Shape { case account, coins, sheets, drums, torus, wireBox, wireOctahedron, bust, building, marker, pin, neutral }

    static func shape(_ n: SpatialNode) -> Shape {
        switch n.kind {
        case .account: return .account
        case .debit: return .coins
        case .invoiceReference, .evidencePart, .document: return .sheets
        case .sourceSet: return .drums
        case .credit: return n.state == .established ? .torus : .wireOctahedron
        case .gap: return .wireBox
        case .question: return .wireOctahedron
        case .person: return .bust
        case .organisation: return .building
        case .event: return .marker
        case .location: return .pin
        case .unknown: return .neutral
        }
    }

    static func c(_ hex: UInt32) -> SpatialColor { SpatialColor(hex: hex) }

    /// The parts of a node's glyph in its local frame (before the group rotation and mesh scale).
    public static func parts(_ n: SpatialNode) -> [SpatialGlyphPart] {
        var out: [SpatialGlyphPart] = []
        func mesh(_ k: SpatialMeshKey, _ t: simd_double4x4, _ col: SpatialColor, glow: Bool = false) {
            out.append(SpatialGlyphPart(mesh: k, transform: t, color: col, unlit: glow))
        }
        func at(_ x: Double, _ y: Double, _ z: Double) -> simd_double4x4 { SpatialTransform.translate(SIMD3(x, y, z)) }
        func sphere(_ r: Double, _ x: Double, _ y: Double, _ z: Double, _ col: SpatialColor, glow: Bool = false) {
            mesh(.sphere, at(x, y, z) * SpatialTransform.scale(SIMD3(repeating: r)), col, glow: glow)
        }
        /// A ring (torus of 7 × 52) lying flat at height y; `rotation` replaces the flat orientation when given.
        func ring(_ r: Double, _ t: Double, _ y: Double, _ col: SpatialColor, rotation: simd_double4x4? = nil) {
            let key = SpatialMeshKey.torus(major: r, tube: t, radialSegments: 7, tubularSegments: 52, arc: 2 * .pi)
            mesh(key, at(0, y, 0) * (rotation ?? SpatialTransform.euler(.pi / 2, 0, 0)), col, glow: true)
        }
        func cyl(_ r: Double, _ h: Double, _ y: Double, _ col: SpatialColor) {
            mesh(.cylinder(segments: 48), at(0, y, 0) * SpatialTransform.scale(SIMD3(r, h, r)), col)
        }
        func block(_ w: Double, _ h: Double, _ d: Double, _ x: Double, _ y: Double, _ z: Double, _ col: SpatialColor) {
            mesh(.box, at(x, y, z) * SpatialTransform.scale(SIMD3(w, h, d)), col)
        }
        func rod(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ r: Double, _ col: SpatialColor, glow: Bool = true) {
            mesh(.cylinder(segments: 8), SpatialTransform.rod(a, b, r), col, glow: glow)
        }
        let tint = SpatialPalette.node(n)
        switch shape(n) {
        case .account:
            sphere(36, 0, 0, 0, c(0x206cc4))
            for i in -1...1 { ring(i == 0 ? 36.5 : 31.6, 1.15, Double(i) * 18, c(0x9ae7ff)) }
            for j in 0..<3 { ring(36.35, 0.85, 0, c(0x79d3ff), rotation: SpatialTransform.euler(0, .pi * Double(j) / 3, 0)) }
            ring(48, 1.8, 0, c(0x42acfe), rotation: SpatialTransform.euler(1.07, -0.24, 0.2))
            sphere(5, 46, 0, 0, c(0xb8e8ff), glow: true)
        case .coins:
            for j in 0..<3 {
                let y = -11 + Double(j) * 11
                cyl(34, 9, y, c(j == 1 ? 0xc26a1e : 0xe9942c))
                ring(33.4, 1.45, y + 4.3, c(0xffde85))
                ring(33.5, 0.7, y - 4, c(0xffd276))
            }
            cyl(30, 1.6, 16, c(0xffbf48))
            ring(27, 1.05, 17, c(0xfff0aa))
            currencyMark(n.currency, y: 18, r: 28, color: c(0x804216), rod: rod)
        case .sheets:
            let invoice = n.kind == .invoiceReference
            let w = invoice ? 58.0 : 43.0, h = invoice ? 70.0 : 57.0
            let tones: [UInt32] = invoice ? [0x6944c5, 0xa380fa, 0xcab6ff] : [0x106668, 0x42bbae, 0x9cf3dc]
            for j in 0..<3 {
                let off = Double(2 - j)
                block(w, h, 3, -off * 3, -off * 2, -off * 6, c(tones[j]))
            }
            let ink = c(invoice ? 0x5937a5 : 0x106366)
            block(w * 0.36, 6, 1, -w * 0.17, h * 0.3, 2.2, ink)
            for j in 0..<4 {
                block(w * (j == 3 ? 0.40 : 0.68), 2, 1, j == 3 ? -w * 0.14 : 0, h * (0.09 - Double(j) * 0.12), 2.1, ink)
            }
            if invoice { block(10, 12, 2, 16, 22, 3, c(0x8159d0)) }
        case .drums:
            for j in 0..<3 {
                let y = Double(j - 1) * 19
                cyl(31, 15, y, c(0x147776))
                ring(30.5, 1.6, y + 7, c(0x79f4e5))
            }
            cyl(25, 2, 27, c(0x3ab6ad))
            ring(18, 1.1, 28.6, c(0xa1fff0))
        case .torus:
            mesh(.torus(major: 26, tube: 6, radialSegments: 10, tubularSegments: 40, arc: 5.03), matrix_identity_double4x4, c(0x27e1b5))
            mesh(.cone(segments: 12), at(26, -7, 0) * SpatialTransform.euler(0, 0, .pi) * SpatialTransform.scale(SIMD3(12, 19, 12)), c(0xacffe1))
            sphere(8, 0, 0, 0, c(0xb1ffec), glow: true)
        case .wireBox:
            let hx = 22.0, hy = 25.5, hz = 19.5
            for e in boxEdges(hx, hy, hz) { rod(e.0, e.1, 1.25, tint) }
            sphere(9, 0, 0, 0, tint, glow: true)
        case .wireOctahedron:
            let r = 37.0
            let v: [SIMD3<Double>] = [SIMD3(r, 0, 0), SIMD3(-r, 0, 0), SIMD3(0, r, 0), SIMD3(0, -r, 0), SIMD3(0, 0, r), SIMD3(0, 0, -r)]
            for i in 0..<6 { for j in (i + 1)..<6 where simd_distance(v[i], v[j]) < 2 * r - 1e-6 { rod(v[i], v[j], 1.25, tint) } }
            sphere(9, 0, 0, 0, tint, glow: true)
        case .bust:
            sphere(13, 0, 17, 0, tint)
            mesh(.cylinder(segments: 48), at(0, -12, 0) * SpatialTransform.scale(SIMD3(24, 22, 15)), tint)
            ring(16, 1.1, -0.5, c(0xffe3f1))
        case .building:
            block(40, 56, 28, 0, 0, 0, tint)
            block(46, 4, 32, 0, 30, 0, c(0xd6deff))
            for row in 0..<4 { for col in 0..<3 {
                block(7, 6, 1, Double(col - 1) * 12, 18 - Double(row) * 12, 14.4, c(0x3b4a8f))
            } }
        case .marker:
            cyl(26, 5, -18, tint)
            rod(SIMD3(0, -16, 0), SIMD3(0, 28, 0), 2, c(0xfff1c2), glow: false)
            block(22, 13, 2, 11, 22, 0, tint)
            ring(26.5, 1.1, -15.4, c(0xfff1c2))
        case .pin:
            sphere(17, 0, 12, 0, tint)
            mesh(.cone(segments: 24), at(0, -14, 0) * SpatialTransform.euler(0, 0, .pi) * SpatialTransform.scale(SIMD3(13, 30, 13)), tint)
            sphere(6, 0, 12, 14, c(0xffffff), glow: true)
        case .neutral:
            block(42, 42, 42, 0, 0, 0, tint)
            ring(24, 1.1, 21.6, c(0xe4edf8))
        }
        return out
    }

    /// The 12 edges of a box with half-extents (hx, hy, hz).
    static func boxEdges(_ hx: Double, _ hy: Double, _ hz: Double) -> [(SIMD3<Double>, SIMD3<Double>)] {
        var corners: [SIMD3<Double>] = []
        for x in [-hx, hx] { for y in [-hy, hy] { for z in [-hz, hz] { corners.append(SIMD3(x, y, z)) } } }
        var out: [(SIMD3<Double>, SIMD3<Double>)] = []
        for i in 0..<8 { for j in (i + 1)..<8 {
            let d = corners[j] - corners[i]
            if [d.x, d.y, d.z].filter({ abs($0) > 1e-9 }).count == 1 { out.append((corners[i], corners[j])) }
        } }
        return out
    }

    /// The transaction currency's mark on the top coin: the rupee for INR; otherwise no symbol is invented (the label
    /// carries the ISO code).
    static func currencyMark(_ currency: String?, y: Double, r: Double, color: SpatialColor,
                             rod: (SIMD3<Double>, SIMD3<Double>, Double, SpatialColor, Bool) -> Void) {
        guard currency?.uppercased() == "INR" else { return }
        let paths: [[(Double, Double)]] = [[(-0.48, -0.57), (0.52, -0.57)], [(-0.48, -0.25), (0.52, -0.25)],
                                           [(-0.2, -0.57), (0.07, -0.52), (0.18, -0.31), (0.14, -0.08), (0.01, 0.01), (-0.38, 0.05), (0.22, 0.68)]]
        for p in paths {
            for i in 1..<p.count {
                rod(SIMD3(p[i - 1].0 * r, y, p[i - 1].1 * r), SIMD3(p[i].0 * r, y, p[i].1 * r), r * 0.056, color, true)
            }
        }
    }
}
