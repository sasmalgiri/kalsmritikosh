//
//  SpatialStudio.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner 2026-12-17/18 (Kalsmritikosh_Adaptive_3D_Agent.md §4) — the high-detail studio meshes, loaded ONCE per process
//  from the bundled StudioMeshes/ resource set (made offline by scripts/3d/build_studio_lods.py from the kit's Packed/
//  LOD0) and checked before any byte reaches the GPU:
//    schema 1, little-endian, 28-byte vertices, 4-byte indices; only the seven permitted asset names; LOD 0…3 each
//    exactly once; file lengths equal to the declared counts; SHA-256 of every file equal to the manifest; finite
//    positions and normals; `part` always 0 (the shader reads instances[iid + part] — anything else would draw and pick
//    another record); every index inside its vertex range; material groups whole triangles, inside the index range, not
//    overlapping, with finite colours and metallic/roughness in 0…1.
//  An asset that fails any check is not used (its records keep the existing glyph) and the reason is logged; the others
//  still load. The kit's HTML, GLB and test JSON are never bundled — only these generated files.
//  Also here: the preview rotations of the kit README (Three.js Euler orders), and the normalisation of each model to
//  the glyph radius of the record it stands for.
//

import CryptoKit
import Foundation
import os
import simd

/// One material group of a studio mesh (a contiguous index range drawn in one material).
public nonisolated struct SpatialStudioGroup: Sendable, Equatable {
    public let group: Int
    public let material: String
    /// Linear RGB (alpha 1).
    public let color: SIMD3<Double>
    public let metallic: Double
    public let roughness: Double
    public let firstIndex: Int
    public let indexCount: Int
}

/// One detail level of one studio model.
public nonisolated struct SpatialStudioLevel: Sendable {
    public let asset: SpatialStudioAsset
    public let lod: Int
    public let mesh: SpatialMeshData
    public let groups: [SpatialStudioGroup]
    public let boundingRadius: Double
    public var triangles: Int { mesh.indices.count / 3 }
}

public nonisolated enum SpatialStudioLoadError: Error, Equatable, Sendable {
    case missingFile(String)
    case manifest(String)
    case asset(SpatialStudioAsset, String)
}

/// The checked set of studio meshes. `levels[asset]` holds LOD0…LOD3 for every asset that passed every check.
public nonisolated struct SpatialStudioLibrary: Sendable {
    public static let resourceFolder = "StudioMeshes"
    public static let manifestName = "spatial-studio-manifest.json"

    public let levels: [SpatialStudioAsset: [SpatialStudioLevel]]
    /// Assets that were rejected, with the reason (logged; their records keep the existing glyph).
    public let rejected: [SpatialStudioAsset: String]

    public func level(_ asset: SpatialStudioAsset, _ lod: Int) -> SpatialStudioLevel? {
        guard let l = levels[asset], lod >= 0, lod < l.count else { return nil }
        return l[lod]
    }

    public func has(_ asset: SpatialStudioAsset) -> Bool { levels[asset] != nil }

    // MARK: Loading

    private static let cache = OSAllocatedUnfairLock<SpatialStudioLibrary?>(initialState: nil)

    /// The app's bundled library, loaded and checked once per process; nil when the manifest itself cannot be used.
    public static func bundled() -> SpatialStudioLibrary? {
        if let l = cache.withLock({ $0 }) { return l }
        let read: (String) -> Data? = { name in
            let url = Bundle.main.url(forResource: name, withExtension: nil, subdirectory: resourceFolder)
                ?? Bundle.main.url(forResource: name, withExtension: nil)
            return url.flatMap { try? Data(contentsOf: $0, options: .mappedIfSafe) }
        }
        switch load(read: read) {
        case .success(let l):
            cache.withLock { $0 = l }
            return l
        case .failure(let e):
            CaseDomainLog.error("3D studio meshes not used: \(e)")
            return nil
        }
    }

    private struct Manifest: Decodable {
        let schema: Int
        let byteOrder: String
        let vertexStride: Int
        let indexStride: Int
        let levels: [Entry]
    }
    private struct Entry: Decodable {
        let id: String
        let lod: Int
        let vertices: Int
        let indices: Int
        let triangles: Int
        let boundingRadius: Double
        let vertexSHA256: String
        let indexSHA256: String
        let groups: [Group]
    }
    private struct Group: Decodable {
        let group: Int
        let material: String
        let linearRGBA: [Double]
        let metallic: Double
        let roughness: Double
        let firstIndex: Int
        let indexCount: Int
    }

    /// Load from any reader of file names (the bundle, or a test's directory with corrupted copies).
    public static func load(read: (String) -> Data?) -> Result<SpatialStudioLibrary, SpatialStudioLoadError> {
        guard let data = read(manifestName) else { return .failure(.missingFile(manifestName)) }
        let m: Manifest
        do { m = try JSONDecoder().decode(Manifest.self, from: data) } catch { return .failure(.manifest("unreadable: \(error)")) }
        guard m.schema == 1 else { return .failure(.manifest("schema \(m.schema)")) }
        guard m.byteOrder == "little", m.vertexStride == 28, m.indexStride == 4 else { return .failure(.manifest("layout")) }
        guard MemoryLayout<SpatialVertex>.stride == 28 else { return .failure(.manifest("vertex layout of this build")) }
        for e in m.levels where SpatialStudioAsset(rawValue: e.id) == nil {
            return .failure(.manifest("asset not permitted: \(e.id)"))
        }
        var levels: [SpatialStudioAsset: [SpatialStudioLevel]] = [:]
        var rejected: [SpatialStudioAsset: String] = [:]
        for asset in SpatialStudioAsset.allCases {
            let entries = m.levels.filter { $0.id == asset.rawValue }.sorted { $0.lod < $1.lod }
            do {
                guard entries.map(\.lod) == [0, 1, 2, 3] else { throw SpatialStudioLoadError.asset(asset, "levels \(entries.map(\.lod))") }
                levels[asset] = try entries.map { try level(asset, $0, read: read) }
            } catch let SpatialStudioLoadError.asset(_, why) {
                rejected[asset] = why
                CaseDomainLog.error("3D studio model \(asset.rawValue) not used: \(why)")
            } catch {
                rejected[asset] = "\(error)"
                CaseDomainLog.error("3D studio model \(asset.rawValue) not used: \(error)")
            }
        }
        return .success(SpatialStudioLibrary(levels: levels, rejected: rejected))
    }

    private static func hex(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }

    private static func level(_ asset: SpatialStudioAsset, _ e: Entry, read: (String) -> Data?) throws -> SpatialStudioLevel {
        func fail(_ why: String) -> SpatialStudioLoadError { .asset(asset, "LOD\(e.lod): " + why) }
        let base = "\(asset.rawValue).lod\(e.lod)"
        guard let vb = read(base + ".vertices") else { throw fail("missing vertices") }
        guard let ib = read(base + ".indices") else { throw fail("missing indices") }
        guard e.vertices > 0, e.indices > 0, e.indices % 3 == 0, e.triangles * 3 == e.indices else { throw fail("counts") }
        guard vb.count == e.vertices * 28 else { throw fail("vertex file length \(vb.count) ≠ \(e.vertices * 28)") }
        guard ib.count == e.indices * 4 else { throw fail("index file length \(ib.count) ≠ \(e.indices * 4)") }
        guard hex(vb) == e.vertexSHA256.lowercased() else { throw fail("vertex digest") }
        guard hex(ib) == e.indexSHA256.lowercased() else { throw fail("index digest") }
        guard e.boundingRadius.isFinite, e.boundingRadius > 0 else { throw fail("bounding radius") }

        var mesh = SpatialMeshData()
        mesh.vertices.reserveCapacity(e.vertices)
        mesh.indices.reserveCapacity(e.indices)
        var bad: String?
        vb.withUnsafeBytes { raw in
            for i in 0..<e.vertices {
                let o = i * 28
                func f(_ k: Int) -> Float { Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: o + k * 4, as: UInt32.self))) }
                let part = UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: o + 24, as: UInt32.self))
                let p = SIMD3(Double(f(0)), Double(f(1)), Double(f(2))), n = SIMD3(Double(f(3)), Double(f(4)), Double(f(5)))
                guard p.x.isFinite, p.y.isFinite, p.z.isFinite, n.x.isFinite, n.y.isFinite, n.z.isFinite else { bad = "non-finite vertex \(i)"; return }
                guard part == 0 else { bad = "vertex \(i) part \(part) (must be 0)"; return }
                mesh.vertices.append(SpatialVertex(p, n))
            }
        }
        if let bad { throw fail(bad) }
        ib.withUnsafeBytes { raw in
            for i in 0..<e.indices {
                let v = UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: i * 4, as: UInt32.self))
                guard Int(v) < e.vertices else { bad = "index \(i) = \(v) outside \(e.vertices) vertices"; return }
                mesh.indices.append(v)
            }
        }
        if let bad { throw fail(bad) }

        var groups: [SpatialStudioGroup] = []
        var end = 0
        for g in e.groups.sorted(by: { $0.firstIndex < $1.firstIndex }) {
            guard g.firstIndex >= end, g.indexCount > 0, g.firstIndex % 3 == 0, g.indexCount % 3 == 0,
                  g.firstIndex + g.indexCount <= e.indices else { throw fail("group \(g.group) range") }
            guard g.linearRGBA.count == 4, g.linearRGBA.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1 }),
                  g.metallic.isFinite, g.roughness.isFinite, (0...1).contains(g.metallic), (0...1).contains(g.roughness)
            else { throw fail("group \(g.group) material") }
            end = g.firstIndex + g.indexCount
            groups.append(SpatialStudioGroup(group: g.group, material: g.material,
                                             color: SIMD3(g.linearRGBA[0], g.linearRGBA[1], g.linearRGBA[2]),
                                             metallic: g.metallic, roughness: g.roughness,
                                             firstIndex: g.firstIndex, indexCount: g.indexCount))
        }
        guard !groups.isEmpty, Set(groups.map(\.group)).count == groups.count else { throw fail("groups") }
        return SpatialStudioLevel(asset: asset, lod: e.lod, mesh: mesh, groups: groups, boundingRadius: e.boundingRadius)
    }
}

// MARK: - Placement of a studio model

public nonisolated enum SpatialStudioPose {

    /// Three.js Euler rotation: intrinsic order "XYZ" = Rx·Ry·Rz, "YXZ" = Ry·Rx·Rz.
    static func euler(_ x: Double, _ y: Double, _ z: Double, yxz: Bool) -> simd_double4x4 {
        let rx = simd_double4x4(simd_quatd(angle: x, axis: SIMD3(1, 0, 0)))
        let ry = simd_double4x4(simd_quatd(angle: y, axis: SIMD3(0, 1, 0)))
        let rz = simd_double4x4(simd_quatd(angle: z, axis: SIMD3(0, 0, 1)))
        return yxz ? ry * rx * rz : rx * ry * rz
    }

    /// The kit README's preview rotation of each model.
    public static func rotation(_ asset: SpatialStudioAsset) -> simd_double4x4 {
        switch asset {
        case .debitINR: return euler(-1.08, 0.14, -0.10, yxz: true)
        case .statementPage, .invoiceReference: return euler(-0.24, 0.29, -0.09, yxz: true)
        case .reversal: return euler(-0.71, -0.31, 0.10, yxz: true)
        case .account: return euler(0, 0, -0.32, yxz: false)
        case .statementSet: return euler(-0.85, -0.12, 0.12, yxz: false)
        case .reviewRequired: return euler(-0.43, 0.35, -0.7854, yxz: false)
        }
    }

    /// The caution marker's size relative to the record's glyph radius, and where it sits (up and to the right of it,
    /// in the record's own frame before the compact mesh scale).
    public static let cautionScale = 0.42
    public static func cautionOffset(radius r: Double) -> SIMD3<Double> { SIMD3(r * 0.95, r * 0.95, r * 0.25) }

    /// The model matrix of a studio model standing for a record of glyph radius `radius` at `centre`: the README's
    /// rotation, then one uniform scale from the model's bounding radius to the glyph radius × the mesh scale.
    public static func model(_ asset: SpatialStudioAsset, centre: SIMD3<Double>, radius: Double, boundingRadius: Double,
                             meshScale: Double) -> simd_double4x4 {
        let s = radius / boundingRadius * meshScale
        return SpatialTransform.translate(centre) * rotation(asset) * SpatialTransform.scale(SIMD3(repeating: s))
    }

    /// The caution marker beside a record (its own model, never replacing the record's glyph or its words).
    public static func caution(centre: SIMD3<Double>, radius: Double, boundingRadius: Double, meshScale: Double) -> simd_double4x4 {
        let r = radius * meshScale
        let s = radius * cautionScale / boundingRadius * meshScale
        return SpatialTransform.translate(centre + cautionOffset(radius: r)) * rotation(.reviewRequired)
            * SpatialTransform.scale(SIMD3(repeating: s))
    }
}
