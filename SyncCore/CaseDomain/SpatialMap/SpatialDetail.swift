//
//  SpatialDetail.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner 2026-12-17/18 (Kalsmritikosh_Adaptive_3D_Agent.md §2, §4, §5) — the pure rules of the high-detail 3D path:
//    • Which studio model a record may wear (typed, conservative): a confirmed INR debit wears the rupee coins; an
//      explicitly supported full reversal wears the return arrow; a typed statement page / statement set / invoice
//      reference / account their own; a record whose support is missing or changed carries the caution marker beside its
//      own glyph. Everything else keeps its existing glyph. Never derived from amount equality, colour or proximity.
//    • Which detail level each drawn record gets (projected diameter in native pixels, hysteresis 115 % / 85 %, ~150 ms
//      of stability while moving, Focus at once, a cap on full-detail records and a triangle budget reduced from the
//      least important first, ties by stable ID).
//    • When to lower or restore rendering cost (two-second windows, p95 against the frame budget, one step at a time,
//      four seconds between steps, recovery after ten calm seconds, immediate cuts on Low Power / heat).
//  No I/O, no Metal; every clock is injected.
//

import Foundation

/// A typed distinction a host knows about a record, used only to choose a model (never inferred by the map).
public nonisolated enum SpatialNodeDetail: String, Hashable, Sendable, Codable {
    /// A bank-statement page whose type is known.
    case statementPage
    /// A statement family (pages of one statement) — one glyph; pages never multiply corroboration.
    case statementSet
    /// A credit the shared settlement rule found to be an explicitly supported full reversal of a named debit.
    case supportedReversal
}

/// The seven studio models of the 2026-12-17 kit.
public nonisolated enum SpatialStudioAsset: String, CaseIterable, Sendable, Comparable, Hashable {
    case account = "Account"
    case debitINR = "Debit_INR"
    case invoiceReference = "Invoice_Reference"
    case reversal = "Reversal"
    case reviewRequired = "Review_Required"
    case statementPage = "Statement_Page"
    case statementSet = "Statement_Set"

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// The model a record wears, or nil to keep its existing glyph.
    public static func of(_ n: SpatialNode) -> SpatialStudioAsset? {
        switch n.kind {
        case .account: return .account
        case .debit: return n.currency?.uppercased() == "INR" && n.state == .established ? .debitINR : nil
        case .credit: return n.detail == .supportedReversal && n.state == .established ? .reversal : nil
        case .invoiceReference: return .invoiceReference
        case .evidencePart: return n.detail == .statementPage ? .statementPage : nil
        case .sourceSet: return n.detail == .statementSet ? .statementSet : nil
        default: return nil
        }
    }

    /// Whether the record carries the caution marker beside its glyph (missing, held or changed support, or disputed; the
    /// reason is in the text — the marker never replaces it).
    public static func needsCaution(_ n: SpatialNode) -> Bool { n.state == .missing || n.state == .held || n.disputed }
}

// MARK: - Level of detail

public nonisolated struct SpatialLODSelector: Sendable, Equatable {
    /// Lower bounds of LOD0, LOD1, LOD2 in native pixels (below the last: LOD3).
    public static let boundaries: [Double] = [160, 72, 28]
    public static let promote = 1.15
    public static let demote = 0.85
    /// Seconds a changed level must persist while the camera moves.
    public static let stability = 0.15

    /// At most this many records at full detail (the focused one first).
    public var heroCap: Int
    /// The total triangle budget across drawn studio records.
    public var triangleBudget: Int
    /// A multiplier on the boundaries (quality controller: > 1 lowers detail).
    public var bias: Double

    public private(set) var current: [SpatialID: Int] = [:]
    private var pending: [SpatialID: (level: Int, since: Double)] = [:]

    public init(heroCap: Int = 4, triangleBudget: Int = 600_000, bias: Double = 1) {
        self.heroCap = heroCap; self.triangleBudget = triangleBudget; self.bias = bias
    }

    /// A changed level is waiting for the camera to settle.
    public var hasPending: Bool { !pending.isEmpty }

    public static func == (a: Self, b: Self) -> Bool { a.current == b.current && a.heroCap == b.heroCap && a.bias == b.bias }

    /// The level a diameter asks for without history.
    public static func raw(_ d: Double, bias: Double = 1) -> Int {
        for (i, b) in boundaries.enumerated() where d >= b * bias { return i }
        return boundaries.count
    }

    /// The level after hysteresis from `previous`: promote (to a finer level) only beyond 115 % of its boundary, demote
    /// (coarser) only below 85 %.
    public static func hysteresis(_ d: Double, previous: Int, bias: Double = 1) -> Int {
        var level = previous
        while level > 0, d >= boundaries[level - 1] * bias * promote { level -= 1 }
        while level < boundaries.count, d < boundaries[level] * bias * demote { level += 1 }
        return level
    }

    /// One frame: `diameters` of the drawn records, `triangles(id, level)` their cost; `focus` goes first and changes at
    /// once; while `moving`, other changes wait `stability` seconds. Returns every record's level.
    public mutating func update(diameters: [SpatialID: Double], now: Double, moving: Bool, focus: SpatialID?,
                                triangles: (SpatialID, Int) -> Int) -> [SpatialID: Int] {
        var next: [SpatialID: Int] = [:]
        for (id, d) in diameters {
            let wanted = current[id].map { Self.hysteresis(d, previous: $0, bias: bias) } ?? Self.raw(d, bias: bias)
            let had = current[id]
            if had == nil || wanted == had || id == focus || !moving {
                next[id] = wanted; pending[id] = nil
            } else if let p = pending[id], p.level == wanted {
                if now - p.since >= Self.stability { next[id] = wanted; pending[id] = nil } else { next[id] = had }
            } else {
                pending[id] = (wanted, now); next[id] = had
            }
        }
        // Priority: focus, then larger on screen, then stable ID.
        let order = next.keys.sorted { a, b in
            if (a == focus) != (b == focus) { return a == focus }
            let da = diameters[a] ?? 0, db = diameters[b] ?? 0
            return da != db ? da > db : a < b
        }
        var heroes = 0
        for id in order where next[id] == 0 {
            heroes += 1
            if heroes > heroCap { next[id] = 1 }
        }
        // Over the triangle budget: the least important records are reduced first (a focused record keeps LOD ≤ 1).
        var total = order.reduce(0) { $0 + triangles($1, next[$1] ?? 3) }
        var cursor = order.count - 1
        while total > triangleBudget, cursor >= 0 {
            let id = order[cursor]
            if let l = next[id], l < Self.boundaries.count, !(id == focus && l >= 1) {
                total -= triangles(id, l) - triangles(id, l + 1)
                next[id] = l + 1
            } else { cursor -= 1 }
        }
        for id in current.keys where next[id] == nil { pending[id] = nil }
        current = next
        return next
    }

    /// Projected diameter in native pixels: 2 × world radius × focal length (native pixels) / view depth.
    public static func diameter(worldRadius r: Double, focalPoints f: Double, pixelScale: Double, depth z: Double) -> Double {
        guard z > OrbitCamera.near else { return .infinity }
        return 2 * r * f * pixelScale / z
    }
}

// MARK: - Adaptive quality

public nonisolated struct SpatialQualityController: Sendable, Equatable {
    /// The steps, cheapest last: 0 = full; 1 = one full-detail record; 2 = coarser detail bias; 3 = 85 % render scale;
    /// 4 = 70 % render scale.
    public static let maxLevel = 4
    public static let window = 2.0
    public static let settle = 4.0
    public static let recover = 10.0

    public private(set) var level = 0
    /// The frame budget in milliseconds (16.7 for 60 fps, 33.3 for the 30 fps floor / Low Power).
    public var budget: Double
    private var samples: [Double] = []
    private var windowStart: Double?
    private var overWindows = 0
    private var lastChange = -Double.infinity
    private var calmSince: Double?

    public init(budget: Double = 16.7) { self.budget = budget }

    public var renderScale: Double { level >= 4 ? 0.70 : level == 3 ? 0.85 : 1 }
    public var heroCap: Int { level >= 1 ? 1 : 4 }
    public var detailBias: Double { level >= 2 ? 1.6 : 1 }

    /// Forget what was measured (resume, resize, quality reset).
    public mutating func reset(now: Double) {
        samples = []; windowStart = nil; overWindows = 0; calmSince = nil; lastChange = now
    }

    /// Low Power Mode or heat: a 30 fps budget; serious heat drops to at least step 2 at once; critical to the last step.
    public mutating func conditions(lowPower: Bool, thermal: ProcessInfo.ThermalState, now: Double) {
        budget = lowPower || thermal == .serious || thermal == .critical ? 33.3 : 16.7
        let floor = thermal == .critical ? Self.maxLevel : thermal == .serious ? 2 : 0
        if level < floor { level = floor; reset(now: now) }
    }

    /// One frame's measured interval (ms) while moving. Returns true when the level changed.
    @discardableResult
    public mutating func frame(ms: Double, now: Double) -> Bool {
        guard ms.isFinite, ms > 0 else { return false }
        if windowStart == nil { windowStart = now }
        samples.append(ms)
        guard let start = windowStart, now - start >= Self.window else { return false }
        let sorted = samples.sorted()
        let p95 = sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * 0.95))]
        samples = []; windowStart = now
        if p95 > budget {
            overWindows += 1; calmSince = nil
        } else {
            overWindows = 0
            if p95 < budget * 0.8 { calmSince = calmSince ?? start } else { calmSince = nil }
        }
        if overWindows >= 2, level < Self.maxLevel, now - lastChange >= Self.settle {
            level += 1; overWindows = 0; lastChange = now; calmSince = nil
            return true
        }
        if let calm = calmSince, now - calm >= Self.recover, level > 0, now - lastChange >= Self.settle {
            level -= 1; lastChange = now; calmSince = now
            return true
        }
        return false
    }
}
