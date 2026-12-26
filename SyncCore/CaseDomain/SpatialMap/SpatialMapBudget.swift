//
//  SpatialMapBudget.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner instructions 2026-12-15, 3D kit §7 stage 7 (performance) — "for larger cases show an explicit focused subset if
//  full detail fails the budget". The 3D surface draws at most `limit` records: the focus (the selected record, else the
//  host's focus) and its neighbourhood in breadth-first order over the shown links (ties by ID, so the same case always
//  gives the same subset), then further connected groups in ID order until the limit. Links are kept when both ends are.
//  The shell states the counts ("Showing 150 of 2,000 records and 290 of 4,000 connections"), offers Show more (the
//  next step) and the List, which always holds every record of the snapshot. Nothing is summarised, merged or invented:
//  the subset is a restriction of the authorised snapshot (SpatialSnapshot.restricted), never a new relation.
//  The limit comes from the measurements in docs/3d/PERFORMANCE.md (SpatialPerformanceTests).
//

import Foundation

public nonisolated enum SpatialMapBudget {

    /// Records the 3D surface draws before it shows a focused subset (measured: docs/3d/PERFORMANCE.md).
    public static let initialLimit = 150
    /// Each Show more adds this many records.
    public static let step = 150

    public struct Shown: Sendable, Equatable {
        public let snapshot: SpatialSnapshot
        public let totalNodes: Int
        public let totalLinks: Int
        public var isPartial: Bool { snapshot.nodes.count < totalNodes || snapshot.links.count < totalLinks }
    }

    /// The snapshot as the 3D surface shows it under `limit` records (the whole snapshot when it fits).
    public static func shown(_ s: SpatialSnapshot, focus: SpatialID?, limit: Int) -> Shown {
        guard s.nodes.count > limit else { return Shown(snapshot: s, totalNodes: s.nodes.count, totalLinks: s.links.count) }
        return Shown(snapshot: s.restricted(to: subset(s, focus: focus, limit: limit)), totalNodes: s.nodes.count, totalLinks: s.links.count)
    }

    /// The records kept: breadth-first from the focus over the links, then the remaining groups in ID order.
    static func subset(_ s: SpatialSnapshot, focus: SpatialID?, limit: Int) -> Set<SpatialID> {
        var neighbours: [SpatialID: [SpatialID]] = [:]
        for l in s.links {
            neighbours[l.from, default: []].append(l.to)
            neighbours[l.to, default: []].append(l.from)
        }
        for k in neighbours.keys { neighbours[k]?.sort() }
        let ordered = s.nodes.map(\.id).sorted()
        // The selected link's ends count as the focus too.
        var starts: [SpatialID] = []
        if let sel = s.selected {
            if let l = s.link(sel) { starts = [l.from, l.to] } else if s.node(sel) != nil { starts = [sel] }
        }
        if starts.isEmpty, let f = focus, s.node(f) != nil { starts = [f] }
        var kept = Set<SpatialID>()
        var queue: [SpatialID] = []
        var head = 0
        func visit(_ id: SpatialID) {
            guard kept.count < limit, kept.insert(id).inserted else { return }
            queue.append(id)
        }
        var next = 0
        for st in starts { visit(st) }
        while kept.count < limit {
            if head == queue.count {
                // Another connected group: the next record in ID order not yet kept.
                while next < ordered.count && kept.contains(ordered[next]) { next += 1 }
                guard next < ordered.count else { break }
                visit(ordered[next])
                continue
            }
            let id = queue[head]; head += 1
            for n in neighbours[id] ?? [] { visit(n) }
        }
        return kept
    }
}
