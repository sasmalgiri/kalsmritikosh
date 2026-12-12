//
//  CaseMapVersionDiff.swift
//  Kalsmritikosh
//
//  Map history (owner 2026-12-10: "suppose a case as it progress the map update … if we dont presearve all the versions like
//  git we cant track what whappen, where we lost track"). Pure, over recorded versions only:
//  • CaseMapVersionDiff — what changed between two versions (or a version and now), by stable identity: items and lines
//    added, withdrawn (drawn as faded ghosts where they were), changed (with what changed, for the hover card) and cards moved
//    (with the old place, for a faint arrow). The text comparison (CaseHistoryComparison) is the list path of the same answer.
//  • CaseMapTrackLoss — "Where track was lost": patterns in the versions and their triggers worth a second look — a question
//    with no new evidence or decision for a long stretch while other work went on, a line or an item withdrawn with nothing in
//    its place, a document that changed or could not be read under items still resting on it, a decision reversed, a long
//    stretch with no version at all, and items hidden from a view. Each points at the version where it starts. Plain words, no
//    percentages, never a conclusion: they are places to look, not findings about the case.
//

import Foundation

// MARK: - The diff

public nonisolated struct CaseMapVersionDiff: Equatable, Sendable {
    public enum Mark: String, Sendable, CaseIterable {
        case added, withdrawn, changed, moved
        /// The legend's words.
        public var label: String {
            switch self {
            case .added: return "Added"
            case .withdrawn: return "Withdrawn (shown faded where it was)"
            case .changed: return "Changed (hover to see what)"
            case .moved: return "Moved (a faint arrow from where it was)"
            }
        }
    }
    public struct Move: Equatable, Sendable {
        public let from: CaseMapPoint
        public let to: CaseMapPoint
    }
    /// A withdrawn item, drawn as a ghost where it was.
    public struct Ghost: Equatable, Sendable, Identifiable {
        public let key: String
        public let title: String
        public let kind: String
        public let at: CaseMapPoint?
        public var id: String { key }
    }
    /// A withdrawn line between two items (its ends by identity key).
    public struct GhostLine: Equatable, Sendable, Identifiable {
        public let id: String
        public let fromKey: String
        public let toKey: String
        public let title: String
    }

    /// Which states are compared ("the version of 10 Dec, 14:02" → "now").
    public let fromLabel: String
    public let toLabel: String
    public var addedNodes: Set<String> = []
    /// Item key → what changed, in words.
    public var changedNodes: [String: String] = [:]
    public var moved: [String: Move] = [:]
    public var withdrawnNodes: [Ghost] = []
    public var addedLinks: Set<String> = []
    public var changedLinks: [String: String] = [:]
    public var withdrawnLinks: [GhostLine] = []
    /// Where each item was in the earlier state (ghost lines end there when an end is gone too).
    public var earlierPlaces: [String: CaseMapPoint] = [:]

    public var isEmpty: Bool {
        addedNodes.isEmpty && changedNodes.isEmpty && moved.isEmpty && withdrawnNodes.isEmpty && addedLinks.isEmpty && changedLinks.isEmpty && withdrawnLinks.isEmpty
    }

    public func mark(_ nodeKey: String) -> Mark? {
        if addedNodes.contains(nodeKey) { return .added }
        if changedNodes[nodeKey] != nil { return .changed }
        if moved[nodeKey] != nil { return .moved }
        return nil
    }

    public func mark(link id: String) -> Mark? {
        if addedLinks.contains(id) { return .added }
        if changedLinks[id] != nil { return .changed }
        return nil
    }

    /// How many of each, for the legend ("3 added · 1 withdrawn · 2 changed · 5 moved").
    public func count(_ m: Mark) -> Int {
        switch m {
        case .added: return addedNodes.count + addedLinks.count
        case .withdrawn: return withdrawnNodes.count + withdrawnLinks.count
        case .changed: return changedNodes.count + changedLinks.count
        case .moved: return moved.count
        }
    }

    public var summary: String {
        isEmpty ? "Nothing changed between \(fromLabel) and \(toLabel)."
            : Mark.allCases.map { "\(count($0)) \($0.rawValue)" }.joined(separator: " · ") + " — from \(fromLabel) to \(toLabel)"
    }

    /// The hover card's "What changed" line for an item (nil: nothing changed about it).
    public static func hoverWords(_ d: CaseMapVersionDiff, nodeKey: String) -> String? {
        var out: [String] = []
        if d.addedNodes.contains(nodeKey) { out.append("Added since \(d.fromLabel).") }
        if let c = d.changedNodes[nodeKey] { out.append("Changed since \(d.fromLabel): \(c)") }
        if d.moved[nodeKey] != nil { out.append("Moved on the map since \(d.fromLabel) (the faint arrow starts where it was).") }
        return out.isEmpty ? nil : out.joined(separator: " ")
    }

    /// The hover card's "What changed" line for a line (nil: nothing changed about it).
    public static func hoverWords(_ d: CaseMapVersionDiff, linkID: String) -> String? {
        if d.addedLinks.contains(linkID) { return "Drawn since \(d.fromLabel)." }
        if let c = d.changedLinks[linkID] { return "Changed since \(d.fromLabel): \(c)" }
        return nil
    }

    /// The differences from `a` (earlier) to `b` (later), by stable identity — the same classes the text comparison lists.
    public static func compute(from a: CaseCheckpointPayload, to b: CaseCheckpointPayload, fromLabel: String, toLabel: String) -> CaseMapVersionDiff {
        var d = CaseMapVersionDiff(fromLabel: fromLabel, toLabel: toLabel)
        for (k, p) in a.placements { d.earlierPlaces[k] = CaseMapPoint(x: p.x, y: p.y) }
        let earlier = Dictionary(a.nodes.map { ($0.key, $0) }, uniquingKeysWith: { x, _ in x })
        let titles = Dictionary((a.nodes + b.nodes).map { ($0.key, $0.title) }, uniquingKeysWith: { _, y in y })
        for e in CaseHistoryComparison.compare(a, b).entries {
            let parts = e.id.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            let key = parts[1]
            switch (parts[0], e.change) {
            case ("node", .added): d.addedNodes.insert(key)
            case ("node", .needsReview): if earlier[key] == nil { d.addedNodes.insert(key) } else { d.changedNodes[key] = "Needs review: " + e.detail }
            case ("node", .changed): d.changedNodes[key] = e.detail
            case ("node", .withdrawn):
                let n = earlier[key]
                d.withdrawnNodes.append(Ghost(key: key, title: n?.title ?? e.title, kind: n?.kind ?? "", at: d.earlierPlaces[key]))
            case ("place", .moved):
                if let x = a.placements[key], let y = b.placements[key] {
                    let from = CaseMapPoint(x: x.x, y: x.y), to = CaseMapPoint(x: y.x, y: y.y)
                    if from != to { d.moved[key] = Move(from: from, to: to) } else { d.changedNodes[key] = e.detail }
                }
            case ("link", .added): d.addedLinks.insert(key)
            case ("link", .needsReview): d.changedLinks[key] = "Needs review: " + e.detail
            case ("link", .changed): d.changedLinks[key] = e.detail
            case ("link", .withdrawn):
                if let l = a.links.first(where: { $0.id == key }) {
                    let from = "\(l.fromKind):\(l.fromID)", to = "\(l.toKind):\(l.toID)"
                    d.withdrawnLinks.append(GhostLine(id: key, fromKey: from, toKey: to, title: "\(titles[from] ?? "an item") — \(titles[to] ?? "an item")"))
                }
            default: break
            }
        }
        d.withdrawnNodes.sort { $0.key < $1.key }
        d.withdrawnLinks.sort { $0.id < $1.id }
        return d
    }
}

nonisolated extension CaseMapHoverCard {
    /// The same card with one more line (map history: "What changed").
    func adding(_ line: Line) -> CaseMapHoverCard { CaseMapHoverCard(symbol: symbol, heading: heading, lines: lines + [line], hint: hint) }
}

// MARK: - Where track was lost

public nonisolated struct CaseMapTrackLossFinding: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        case quietQuestion, withdrawnUnreplaced, documentTrouble, decisionReversed, gap, hidden
        public var label: String {
            switch self {
            case .quietQuestion: return "A question went quiet"
            case .withdrawnUnreplaced: return "Withdrawn, nothing in its place"
            case .documentTrouble: return "A document changed under the work"
            case .decisionReversed: return "A decision was reversed"
            case .gap: return "A long stretch with no change recorded"
            case .hidden: return "Hidden from a view"
            }
        }
        public var symbol: String {
            switch self {
            case .quietQuestion: return "questionmark.circle"
            case .withdrawnUnreplaced: return "link.badge.plus"
            case .documentTrouble: return "doc.badge.ellipsis"
            case .decisionReversed: return "arrow.uturn.backward.circle"
            case .gap: return "calendar.badge.exclamationmark"
            case .hidden: return "eye.slash"
            }
        }
    }
    public let id: String
    public let kind: Kind
    public let text: String
    /// The version where it starts (nil: not tied to one version — a view setting).
    public let versionID: UUID?
    public let date: Date?
    /// The item it is about, by identity key (shown on the map when the version opens).
    public let itemKey: String?
}

public nonisolated enum CaseMapTrackLoss {
    public struct Settings: Sendable {
        /// A question with no new evidence or decision for this many days, while other versions were recorded.
        public var quietDays: Double = 14
        /// …and at least this many other versions in that stretch.
        public var otherVersions: Int = 3
        /// Two versions (or the last version and now) further apart than this many days.
        public var gapDays: Double = 21
        public init(quietDays: Double = 14, otherVersions: Int = 3, gapDays: Double = 21) {
            self.quietDays = quietDays; self.otherVersions = otherVersions; self.gapDays = gapDays
        }
    }

    static let decided: Set<String> = ["confirmed", "dismissed", "accepted", "rejected", "completed"]

    static func day(_ d: Date) -> String { d.formatted(date: .abbreviated, time: .omitted) }
    static func days(_ a: Date, _ b: Date) -> Int { Int((b.timeIntervalSince(a) / 86_400).rounded(.down)) }

    /// The patterns, oldest first. `hidden`: per view, how many items are hidden in it now (a view setting, not versioned).
    public static func find(_ versions: [CaseMapVersion], hidden: [(view: String, count: Int)] = [], now: Date = Date(),
                            settings: Settings = Settings()) -> [CaseMapTrackLossFinding] {
        var out: [CaseMapTrackLossFinding] = []
        let ordered = versions.sorted { $0.summary.order < $1.summary.order }
        // Long stretches with no version at all.
        for (x, y) in zip(ordered, ordered.dropFirst()) {
            let n = days(x.summary.recordedAt, y.summary.recordedAt)
            if Double(n) > settings.gapDays {
                out.append(.init(id: "gap:\(x.id)", kind: .gap,
                                 text: "Nothing in this case changed between \(day(x.summary.recordedAt)) and \(day(y.summary.recordedAt)) (\(n) days). If work went on elsewhere, it was not recorded here.",
                                 versionID: x.id, date: x.summary.recordedAt, itemKey: nil))
            }
        }
        if let last = ordered.last, Double(days(last.summary.recordedAt, now)) > settings.gapDays {
            out.append(.init(id: "gap:last", kind: .gap,
                             text: "No change has been recorded since \(day(last.summary.recordedAt)) (\(days(last.summary.recordedAt, now)) days).",
                             versionID: last.id, date: last.summary.recordedAt, itemKey: nil))
        }
        let readable = ordered.filter { $0.payload != nil }
        guard let latest = readable.last?.payload else { return out + hiddenFindings(hidden) }
        let latestNodes = Dictionary(latest.nodes.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        func ends(_ l: CaseCheckpointPayload.Link) -> [String] { ["\(l.fromKind):\(l.fromID)", "\(l.toKind):\(l.toID)"] }

        for (i, (prev, next)) in zip(readable, readable.dropFirst()).enumerated() {
            guard let a = prev.payload, let b = next.payload else { continue }
            let an = Dictionary(a.nodes.map { ($0.key, $0) }, uniquingKeysWith: { x, _ in x })
            let bn = Dictionary(b.nodes.map { ($0.key, $0) }, uniquingKeysWith: { x, _ in x })
            let later = readable[(i + 1)...].compactMap(\.payload)
            // Lines withdrawn with nothing linking their two items again afterwards.
            let bLinks = Set(b.links.map(\.id)), aLinks = Set(a.links.map(\.id))
            for l in a.links where !bLinks.contains(l.id) {
                let pair = Set(ends(l))
                let replaced = later.contains { p in p.links.contains { !aLinks.contains($0.id) && !pair.isDisjoint(with: ends($0)) } }
                guard !replaced else { continue }
                let names = ends(l).map { bn[$0]?.title ?? an[$0]?.title ?? "an item" }
                out.append(.init(id: "line:\(l.id)", kind: .withdrawnUnreplaced,
                                 text: "The line between “\(names[0])” and “\(names[1])” was withdrawn by \(day(next.summary.recordedAt)), and nothing has linked them since. If it was wrong, nothing replaced it; if it was right, the case lost it.",
                                 versionID: next.id, date: next.summary.recordedAt, itemKey: ends(l)[0]))
            }
            // Items gone from the map and still gone now.
            for (key, n) in an where bn[key] == nil && latestNodes[key] == nil && n.kind != "group" {
                out.append(.init(id: "item:\(key):\(next.id)", kind: .withdrawnUnreplaced,
                                 text: "“\(n.title)” was on the map until \(day(prev.summary.recordedAt)) and is not on it now (withdrawn, erased or taken out of the case's scope). Nothing shows what took its place.",
                                 versionID: next.id, date: next.summary.recordedAt, itemKey: key))
            }
            for (key, n) in bn {
                guard let o = an[key] else { continue }
                // Decisions reversed.
                if decided.contains(o.review), decided.contains(n.review), o.review != n.review {
                    out.append(.init(id: "reversed:\(key):\(next.id)", kind: .decisionReversed,
                                     text: "The decision on “\(n.title)” changed from \(o.review) to \(n.review) by \(day(next.summary.recordedAt)). Both decisions stay recorded; check the reason for the change was written down.",
                                     versionID: next.id, date: next.summary.recordedAt, itemKey: key))
                }
                // A document changed or could no longer be read under an item, and the item still waits for a review now.
                let troubled = (n.statusKind == CaseMapStatus.Kind.stale.rawValue || n.changedSourceWarning != nil)
                let wasTroubled = (o.statusKind == CaseMapStatus.Kind.stale.rawValue || o.changedSourceWarning != nil)
                if troubled, !wasTroubled, let now = latestNodes[key], now.statusKind == CaseMapStatus.Kind.stale.rawValue || now.changedSourceWarning != nil {
                    out.append(.init(id: "doc:\(key):\(next.id)", kind: .documentTrouble,
                                     text: "“\(n.title)” rests on a document that changed or could no longer be read from \(day(next.summary.recordedAt)), and it still waits for a review in the latest version.",
                                     versionID: next.id, date: next.summary.recordedAt, itemKey: key))
                }
                if n.recordKind == CaseMapRecordKind.document.rawValue, o.sources.contains(where: { $0.objectID != nil }), !n.sources.isEmpty,
                   n.sources.allSatisfy({ $0.objectID == nil }) {
                    out.append(.init(id: "unreadable:\(key):\(next.id)", kind: .documentTrouble,
                                     text: "“\(n.title)” could be read before \(day(next.summary.recordedAt)) and not after. Items quoting it may rest on words you can no longer open.",
                                     versionID: next.id, date: next.summary.recordedAt, itemKey: key))
                }
            }
        }
        // Questions with no new evidence or decision for a long stretch while other work went on.
        for q in latest.nodes where q.recordKind == CaseMapRecordKind.allegation.rawValue && !decided.contains(q.review) {
            var lastMove: CaseMapVersion?
            var prevNode: CaseCheckpointPayload.Node?
            var prevLinks = Set<String>()
            for v in readable {
                guard let p = v.payload else { continue }
                let node = p.nodes.first { $0.key == q.key }
                let touching = Set(p.links.filter { ends($0).contains(q.key) }.map(\.id))
                if let node {
                    let moved = prevNode == nil || node.revision != prevNode?.revision || node.review != prevNode?.review
                        || node.statusText != prevNode?.statusText || node.sources.count != prevNode?.sources.count || !touching.subtracting(prevLinks).isEmpty
                    if moved { lastMove = v }
                }
                prevNode = node; prevLinks = touching
            }
            guard let start = lastMove, let end = readable.last else { continue }
            let span = days(start.summary.recordedAt, max(end.summary.recordedAt, now))
            let others = readable.filter { $0.summary.order > start.summary.order }.count
            if Double(span) >= settings.quietDays, others >= settings.otherVersions {
                out.append(.init(id: "quiet:\(q.key)", kind: .quietQuestion,
                                 text: "“\(q.title)” has had no new evidence, link or decision since \(day(start.summary.recordedAt)) (\(span) days), while \(others) other version\(others == 1 ? " was" : "s were") recorded. It may have been set aside without a decision.",
                                 versionID: start.id, date: start.summary.recordedAt, itemKey: q.key))
            }
        }
        return (out + hiddenFindings(hidden)).sorted { ($0.date ?? .distantFuture, $0.id) < ($1.date ?? .distantFuture, $1.id) }
    }

    static func hiddenFindings(_ hidden: [(view: String, count: Int)]) -> [CaseMapTrackLossFinding] {
        hidden.filter { $0.count > 0 }.map { h in
            .init(id: "hidden:\(h.view)", kind: .hidden,
                  text: "\(h.count) item\(h.count == 1 ? " is" : "s are") hidden in the view “\(h.view)”. Hiding is a setting of your view and is not kept in the versions, so when \(h.count == 1 ? "it was" : "they were") hidden is not known.",
                  versionID: nil, date: nil, itemKey: nil)
        }
    }
}
