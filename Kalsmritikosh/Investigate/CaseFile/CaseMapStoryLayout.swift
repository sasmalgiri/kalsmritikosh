//
//  CaseMapStoryLayout.swift
//  Kalsmritikosh
//
//  Map story P6 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.2, owner decision 3 of 2026-12-09): the layouts that tell the case
//  at a glance, PURE and testable. A story layout is a VIEW-level arrangement: it never moves the hand layout. Its positions
//  are computed from the records (the same records give the same positions — every order comes from the records' own
//  identities, kinds, dates and titles, never from row order), and the person's own moves and pins in a story layout are
//  kept under its own frame key ("story:<layout>") and always win; no computed card is put on top of one of them.
//
//  • Story (storyAtAGlance): the question on top with its issues beneath it; people on the left, money in the middle
//    flowing left → right (who paid, the payment, who received it), documents and work on the right; dated events above a
//    timeline spine along the bottom, in date order.
//  • Money trail: columns by hop — payers that receive nothing on the left, final payees on the right; approvals above the
//    payment they approve; an account's holder beside the account.
//  • Issues and proof (the Wigmore idea): the question at the root, each issue with what supports it on the left and what
//    challenges it on the right, and an empty dashed slot where nothing is recorded yet.
//  • Claims and sources: claims in a left column, the documents they rest on in a right column; a claim with one source
//    says so.
//  • Timeline: one lane per person (their dated items along it), the spine at the bottom.
//  • Why it happened (fishbone): four labelled bones and a tray. The app places nothing on a bone — a cause is a finding,
//    so only the person drags items there; an item the person put on a bone is that bone's (map story P8).
//  • Family tree (map story P8, the genealogist): generations as rows from the parent and spouse lines the person drew with
//    their sources — parents above their children, spouses side by side. Every relationship cites its source (GPS); where the
//    records name more than two parents for a child both are shown, with a red ✕, never settled by the app.
//  The spine is precision-aware (a day is a dot; a month, a year or a range is a bar; an approximate date is a fuzzy bar),
//  compresses a gap more than ten times the median gap into a "≈ 2 years" break, and puts each day in the zone it was
//  recorded in (a money day is that day's UTC midnight — the batch 3 rule). Undated items are counted at its right end.
//

import Foundation

/// The size of one card in world units: the hand layout's cards, and the story layouts' wider ones (wide enough for a short
/// kind word and a title on two lines).
public nonisolated struct CaseMapCardSize: Equatable, Sendable {
    public let width: Double
    public let height: Double
    public init(width: Double, height: Double) { self.width = width; self.height = height }
    public static let standard = CaseMapCardSize(width: CaseMapLayout.nodeWidth, height: CaseMapLayout.nodeHeight)
    public static let story = CaseMapCardSize(width: 220, height: 76)
}

public nonisolated enum CaseMapStoryLayout {

    // MARK: Kinds and defaults

    public enum Kind: String, Codable, Sendable, CaseIterable, Identifiable {
        case storyAtAGlance, moneyFlow, issueTree, claimToSource, chronology, fishbone
        /// Map story P8 — generations as rows from the parent and spouse lines (needs the v230 link types).
        case familyTree
        public var id: String { rawValue }
        /// The picker's words (the professions' own shapes).
        public var title: String {
            switch self {
            case .storyAtAGlance: return String(localized: "map.Kind.storyAtAGlance.title", defaultValue: "Story", table: "Shell", bundle: L10n.bundle, comment: "Case map: Kind title (storyAtAGlance).")
            case .moneyFlow: return String(localized: "map.Kind.moneyFlow.title", defaultValue: "Money trail", table: "Shell", bundle: L10n.bundle, comment: "Case map: Kind title (moneyFlow).")
            case .issueTree: return String(localized: "map.Kind.issueTree.title", defaultValue: "Issues and proof", table: "Shell", bundle: L10n.bundle, comment: "Case map: Kind title (issueTree).")
            case .claimToSource: return String(localized: "map.Kind.claimToSource.title", defaultValue: "Claims and sources", table: "Shell", bundle: L10n.bundle, comment: "Case map: Kind title (claimToSource).")
            case .chronology: return String(localized: "map.Kind.chronology.title", defaultValue: "Timeline", table: "Shell", bundle: L10n.bundle, comment: "Case map: Kind title (chronology).")
            case .fishbone: return String(localized: "map.Kind.fishbone.title", defaultValue: "Why it happened", table: "Shell", bundle: L10n.bundle, comment: "Case map: Kind title (fishbone).")
            case .familyTree: return String(localized: "map.Kind.familyTree.title", defaultValue: "Family tree", table: "Shell", bundle: L10n.bundle, comment: "Case map: Kind title (familyTree).")
            }
        }
        public var symbol: String {
            switch self {
            case .storyAtAGlance: return "book.pages"
            case .moneyFlow: return "arrow.right.circle"
            case .issueTree: return "scale.3d"
            case .claimToSource: return "text.quote"
            case .chronology: return "calendar.day.timeline.left"
            case .fishbone: return "arrow.left.and.right.square"
            case .familyTree: return "person.3"
            }
        }
        /// One line under the strip: what this layout shows and where.
        public var explanation: String {
            switch self {
            case .storyAtAGlance:
                return String(localized: "map.Kind.storyAtAGlance.explanation", defaultValue: "The question on top; people on the left; money in the middle, from who paid to who received it; documents and work on the right; dated events above the timeline at the bottom.", table: "Shell", bundle: L10n.bundle, comment: "Case map: the line under the strip explaining a story layout (storyAtAGlance).")
            case .moneyFlow:
                return String(localized: "map.Kind.moneyFlow.explanation", defaultValue: "Money from left to right: who paid first on the left, who received it last on the right; approvals above the payment they approve; each account with its holder.", table: "Shell", bundle: L10n.bundle, comment: "Case map: the line under the strip explaining a story layout (moneyFlow).")
            case .issueTree:
                return String(localized: "map.Kind.issueTree.explanation", defaultValue: "The question, each issue, and what supports it (left) or challenges it (right). An empty dashed slot means nothing is recorded there yet.", table: "Shell", bundle: L10n.bundle, comment: "Case map: the line under the strip explaining a story layout (issueTree).")
            case .claimToSource:
                return String(localized: "map.Kind.claimToSource.explanation", defaultValue: "Each claim on the left with an arrow to the documents it rests on, on the right. A claim with only one source says so.", table: "Shell", bundle: L10n.bundle, comment: "Case map: the line under the strip explaining a story layout (claimToSource).")
            case .chronology:
                return String(localized: "map.Kind.chronology.explanation", defaultValue: "One lane per person with their dated items along it, and the timeline at the bottom. Items with no date wait at the right end.", table: "Shell", bundle: L10n.bundle, comment: "Case map: the line under the strip explaining a story layout (chronology).")
            case .fishbone:
                return String(localized: "map.Kind.fishbone.explanation", defaultValue: "The question at the head and four bones — People, Process, Policy, Place and systems. The app puts nothing on a bone: drag an item there when you have found it is a cause.", table: "Shell", bundle: L10n.bundle, comment: "Case map: the line under the strip explaining a story layout (fishbone).")
            case .familyTree:
                return CaseMapStoryLayout.familyRule + " Parents sit above their children and spouses side by side, from the parent and spouse lines you draw with their source."
            }
        }
        /// Where the person's own moves and pins in this layout are kept (never the hand layout's key).
        public var frameKey: String { "story:" + rawValue }
    }

    /// Owner decision 3 (2026-12-09): each profession opens on its own best layout. Map story P8: the genealogist opens on
    /// the Family tree (their profession's own shape, now that parent and spouse lines can be drawn); a research case with no
    /// family lines yet shows its people waiting under the tree with how to draw one, and the Timeline is one click away.
    public static func defaultKind(for persona: WorkPersona?) -> Kind {
        switch persona {
        case .forensicAccountant?: return .moneyFlow
        case .lawyer?: return .issueTree
        case .journalist?, .researcher?, .contentCreator?: return .claimToSource
        case .genealogist?: return .familyTree
        case .investigator?, .siu?, .compliance?, .individual?, nil: return .storyAtAGlance
        }
    }

    // MARK: Result

    public enum LaneStyle: String, Sendable { case band, bone, tray, events }

    /// The Genealogical Proof Standard as the family tree states it (map story P8).
    public static let familyRule = "Every relationship cites its source; conflicts are shown, not resolved by the app."

    /// A labelled area behind cards. It is a visual group; it states nothing.
    public struct Lane: Identifiable, Equatable, Sendable {
        public let id: String
        public let title: String
        public var rect: CaseMapRect
        public let members: [CaseMapNodeID]
        public let style: LaneStyle
    }

    /// An empty dashed slot: nothing is recorded here yet (an issue with no supporting evidence, an empty bone).
    public struct Slot: Equatable, Sendable {
        public let rect: CaseMapRect
        public let text: String
    }

    public enum MarkShape: String, Sendable { case dot, bar, fuzzy }

    /// One dated item on the spine, at its recorded precision.
    public struct Mark: Equatable, Sendable {
        public let id: CaseMapNodeID
        public let x: Double
        public let endX: Double
        public let shape: MarkShape
        public let date: Date
        /// The day it falls on in its own zone (days since 1970), for ordering.
        public let day: Int
        public let label: String
    }

    public struct Tick: Equatable, Sendable { public let x: Double; public let label: String }
    public struct Break: Equatable, Sendable { public let x: Double; public let label: String }

    /// A person's thread along the spine (R10): their dated items, in date order. Not a link.
    public struct Thread: Equatable, Sendable {
        public let person: CaseMapNodeID
        public let title: String
        public let xs: [Double]
        public let y: Double
    }

    public struct Spine: Equatable, Sendable {
        public let y: Double
        public let minX: Double
        public let maxX: Double
        public let marks: [Mark]
        public let ticks: [Tick]
        public let breaks: [Break]
        public let threads: [Thread]
        /// Items of a dated kind with no date to place (counted at the right end; "as written" dates are listed there).
        public let undated: [CaseMapNodeID]
        public func mark(_ id: CaseMapNodeID) -> Mark? { marks.first { $0.id == id } }
    }

    public struct Result: Equatable, Sendable {
        public let kind: Kind
        public let placements: [CaseMapNodeID: CaseMapPlacement]
        public let lanes: [Lane]
        public let slots: [Slot]
        public let spine: Spine?
        /// Short words on a card (claims and sources: "One source").
        public let badges: [CaseMapNodeID: String]
        /// The fishbone's spine, from the bones to the head.
        public let fishSpine: (from: CaseMapPoint, to: CaseMapPoint)?
        /// Map story P8 — where a red ✕ marks recorded alternatives the app does not settle (the family tree: a child with more
        /// than two parents recorded), each with the item it concerns.
        public var conflicts: [(at: CaseMapPoint, item: CaseMapNodeID)] = []
        public static func == (a: Result, b: Result) -> Bool {
            a.kind == b.kind && a.placements == b.placements && a.lanes == b.lanes && a.slots == b.slots && a.spine == b.spine
                && a.badges == b.badges && a.fishSpine?.from == b.fishSpine?.from && a.fishSpine?.to == b.fishSpine?.to
                && a.conflicts.map(\.at) == b.conflicts.map(\.at) && a.conflicts.map(\.item) == b.conflicts.map(\.item)
        }
    }

    // MARK: Geometry constants (world units)

    static let card = CaseMapCardSize.story
    static let gapX = 28.0
    static let gapY = 20.0
    static let pad = 16.0
    static let titleH = 30.0
    static let laneGap = 48.0
    /// Room between money columns for the amount written on the line.
    static let moneyGap = 240.0
    static let moneyRowGap = 34.0
    /// Room between claims and their sources for the arrow's words.
    static let claimGap = 150.0

    // MARK: Layout

    /// The story layout of a case. `ids`: the items to place (nil: every item except group cards). `stored`: the person's
    /// own moves and pins in this layout — they win, and computed cards never land on them.
    public static func layout(_ p: CaseMapProjection, kind: Kind, ids: [CaseMapNodeID]? = nil,
                              stored: [CaseMapNodeID: CaseMapPlacement] = [:], timeZone: TimeZone = .current) -> Result {
        let all = (ids ?? p.nodes.map(\.id)).filter { p.node($0).map { $0.kind != .group } ?? false }.sorted()
        var b = Builder(p: p, ids: all, timeZone: timeZone)
        b.stored = stored
        switch kind {
        case .storyAtAGlance: b.storyAtAGlance()
        case .moneyFlow: b.moneyFlow()
        case .issueTree: b.issueTree()
        case .claimToSource: b.claimToSource()
        case .chronology: b.chronology()
        case .fishbone: b.fishbone()
        case .familyTree: b.familyTree()
        }
        let placements = resolve(computed: b.points, order: b.order, stored: stored)
        var r = Result(kind: kind, placements: placements, lanes: b.lanes, slots: b.slots, spine: b.spine, badges: b.badges, fishSpine: b.fishSpine)
        r.conflicts = b.conflicts
        return r
    }

    /// Stored positions win; a computed card that would overlap a stored one (or an earlier moved card) steps down its column
    /// until it is free. Deterministic: computed cards are taken in layout order.
    static func resolve(computed: [CaseMapNodeID: CaseMapPoint], order: [CaseMapNodeID],
                        stored: [CaseMapNodeID: CaseMapPlacement]) -> [CaseMapNodeID: CaseMapPlacement] {
        var out: [CaseMapNodeID: CaseMapPlacement] = [:]
        for (id, s) in stored where computed[id] != nil { out[id] = s }
        guard !out.isEmpty else { return computed.mapValues { CaseMapPlacement(point: $0) } }
        var grid = RectGrid()
        for s in out.values { grid.insert(s.point) }
        var bumped: [CaseMapNodeID: CaseMapPoint] = [:]
        // First the computed cards no stored card disturbs (they keep their slots), then the disturbed ones step aside.
        var disturbed: [CaseMapNodeID] = []
        for id in order where out[id] == nil {
            guard let c = computed[id] else { continue }
            if grid.overlaps(c) { disturbed.append(id) } else { bumped[id] = c }
        }
        for c in bumped.values { grid.insert(c) }
        for id in disturbed {
            guard var c = computed[id] else { continue }
            var tries = 0
            while grid.overlaps(c), tries < 2_000 { c.y += card.height + gapY; tries += 1 }
            bumped[id] = c
            grid.insert(c)
        }
        for (id, c) in bumped { out[id] = CaseMapPlacement(point: c) }
        return out
    }

    /// Two cards overlap when their rectangles (with a small margin) intersect.
    public static func overlaps(_ a: CaseMapPoint, _ b: CaseMapPoint, size: CaseMapCardSize = .story, margin: Double = 4) -> Bool {
        abs(a.x - b.x) < size.width + margin && abs(a.y - b.y) < size.height + margin
    }

    /// Card centres bucketed by card size, so an overlap check looks at the nine cells around a point.
    struct RectGrid {
        private var cells: [Cell: [CaseMapPoint]] = [:]
        private struct Cell: Hashable { let x: Int; let y: Int }
        private static func cell(_ p: CaseMapPoint) -> Cell {
            Cell(x: Int((p.x / (card.width + 8)).rounded(.down)), y: Int((p.y / (card.height + 8)).rounded(.down)))
        }
        mutating func insert(_ p: CaseMapPoint) { cells[Self.cell(p), default: []].append(p) }
        func overlaps(_ p: CaseMapPoint) -> Bool {
            let k = Self.cell(p)
            for dx in -1...1 {
                for dy in -1...1 {
                    for q in cells[Cell(x: k.x + dx, y: k.y + dy)] ?? [] where CaseMapStoryLayout.overlaps(p, q) { return true }
                }
            }
            return false
        }
    }

    // MARK: Ordering helpers (from the records only)

    static func titleKey(_ n: CaseMapNode) -> String { n.title.lowercased() }

    /// Items in a stable reading order: dated first by date, then by title, then by identity.
    static func byDateTitle(_ ids: [CaseMapNodeID], _ p: CaseMapProjection) -> [CaseMapNodeID] {
        ids.sorted { a, b in
            let na = p.node(a), nb = p.node(b)
            let da = na?.eventDate, db = nb?.eventDate
            if da != db {
                switch (da, db) {
                case let (x?, y?): return x < y
                case (.some, nil): return true
                case (nil, .some): return false
                default: break
                }
            }
            let ta = na.map(titleKey) ?? "", tb = nb.map(titleKey) ?? ""
            if ta != tb { return ta < tb }
            return a < b
        }
    }

    static func byTitle(_ ids: [CaseMapNodeID], _ p: CaseMapProjection) -> [CaseMapNodeID] {
        ids.sorted { a, b in
            let ta = p.node(a).map(titleKey) ?? "", tb = p.node(b).map(titleKey) ?? ""
            return ta != tb ? ta < tb : a < b
        }
    }

    /// The flow of money between the given items: payer → payment and payment → payee edges (a money line's `from` is the
    /// payment; `moneyFrom` points at its payer, `moneyTo` at its payee).
    static func moneyEdges(_ p: CaseMapProjection, among set: Set<CaseMapNodeID>) -> [(from: CaseMapNodeID, to: CaseMapNodeID)] {
        var out: [(CaseMapNodeID, CaseMapNodeID)] = []
        for l in p.links where set.contains(l.from) && set.contains(l.to) {
            switch l.type {
            case .moneyFrom: out.append((l.to, l.from))
            case .moneyTo: out.append((l.from, l.to))
            default: break
            }
        }
        return out.sorted { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
    }

    /// Columns by hop: the longest path from where money starts, so money reads left → right. Where money goes round in a
    /// circle (a refund back to the payer), the walk starts at the items that only pay (else the one that pays most net) and
    /// the one line that closes the circle is the only one drawn right to left. Deterministic: ties by identity.
    static func hops(_ nodes: [CaseMapNodeID], edges: [(from: CaseMapNodeID, to: CaseMapNodeID)]) -> [CaseMapNodeID: Int] {
        let set = Set(nodes)
        var succ: [CaseMapNodeID: [CaseMapNodeID]] = [:], indeg: [CaseMapNodeID: Int] = [:], outdeg: [CaseMapNodeID: Int] = [:]
        for e in edges where e.from != e.to && set.contains(e.from) && set.contains(e.to) {
            succ[e.from, default: []].append(e.to); indeg[e.to, default: 0] += 1; outdeg[e.from, default: 0] += 1
        }
        for k in succ.keys { succ[k]?.sort() }
        // Find the lines that close a circle (back edges of a walk from the starts).
        var state: [CaseMapNodeID: Int] = [:]   // 1 visiting, 2 done
        var back = Set<String>()
        func walk(_ start: CaseMapNodeID) {
            var stack: [(CaseMapNodeID, Int)] = [(start, 0)]
            state[start] = 1
            while let (n, i) = stack.last {
                let next = succ[n] ?? []
                if i < next.count {
                    stack[stack.count - 1].1 = i + 1
                    let s = next[i]
                    switch state[s] {
                    case 1?: back.insert(n.key + ">" + s.key)
                    case 2?: break
                    default: state[s] = 1; stack.append((s, 0))
                    }
                } else {
                    state[n] = 2
                    stack.removeLast()
                }
            }
        }
        let sorted = nodes.sorted()
        for n in sorted where (indeg[n] ?? 0) == 0 && state[n] == nil { walk(n) }
        while true {
            let left = sorted.filter { state[$0] == nil }
            guard let start = left.max(by: { a, b in
                let na = (outdeg[a] ?? 0) - (indeg[a] ?? 0), nb = (outdeg[b] ?? 0) - (indeg[b] ?? 0)
                return na != nb ? na < nb : b < a
            }) else { break }
            walk(start)
        }
        // The longest path over the lines that remain (they form no circle).
        var preds: [CaseMapNodeID: [CaseMapNodeID]] = [:]
        for (from, list) in succ { for to in list where !back.contains(from.key + ">" + to.key) { preds[to, default: []].append(from) } }
        var memo: [CaseMapNodeID: Int] = [:]
        // Kahn's order over the remaining lines, so no recursion is needed.
        var remaining: [CaseMapNodeID: Int] = [:]
        for n in sorted { remaining[n] = preds[n]?.count ?? 0 }
        var queue = sorted.filter { remaining[$0] == 0 }
        var head = 0
        while head < queue.count {
            let n = queue[head]; head += 1
            memo[n] = (preds[n] ?? []).map { (memo[$0] ?? 0) + 1 }.max() ?? 0
            for s in succ[n] ?? [] where !back.contains(n.key + ">" + s.key) {
                remaining[s, default: 0] -= 1
                if remaining[s] == 0 { queue.append(s) }
            }
        }
        for n in sorted where memo[n] == nil { memo[n] = 0 }
        return memo
    }

    // MARK: The builder

    struct Builder {
        let p: CaseMapProjection
        let ids: [CaseMapNodeID]
        let timeZone: TimeZone
        var points: [CaseMapNodeID: CaseMapPoint] = [:]
        var order: [CaseMapNodeID] = []
        var lanes: [Lane] = []
        var slots: [Slot] = []
        var spine: Spine?
        var badges: [CaseMapNodeID: String] = [:]
        var fishSpine: (from: CaseMapPoint, to: CaseMapPoint)?
        var conflicts: [(at: CaseMapPoint, item: CaseMapNodeID)] = []
        /// The person's own positions in this layout (the fishbone reads which bone an item was put on).
        var stored: [CaseMapNodeID: CaseMapPlacement] = [:]

        init(p: CaseMapProjection, ids: [CaseMapNodeID], timeZone: TimeZone) { self.p = p; self.ids = ids; self.timeZone = timeZone }

        var W: Double { card.width }
        var H: Double { card.height }

        func kind(_ id: CaseMapNodeID) -> CaseMapNodeKind? { p.node(id)?.kind }
        var caseCard: CaseMapNodeID? { ids.first { $0.kind == .caseFile } }
        var issues: [CaseMapNodeID] {
            let q = ids.filter { kind($0) == .question && $0.kind != .caseFile }
            let h = ids.filter { kind($0) == .hypothesis }
            return byTitle(q, p) + byTitle(h, p)
        }

        mutating func put(_ id: CaseMapNodeID, _ c: CaseMapPoint) {
            guard points[id] == nil else { return }
            points[id] = CaseMapPoint(x: c.x.rounded(), y: c.y.rounded())
            order.append(id)
        }

        /// Cards in `cols` columns, filled top to bottom then left to right; returns the content size.
        mutating func grid(_ list: [CaseMapNodeID], cols: Int, x0: Double, y0: Double, colGap: Double = gapX, rowGap: Double = gapY) -> (w: Double, h: Double) {
            guard !list.isEmpty else { return (0, 0) }
            let c = max(1, min(cols, list.count))
            let rows = (list.count + c - 1) / c
            for (i, id) in list.enumerated() {
                let col = i / rows, row = i % rows
                put(id, CaseMapPoint(x: x0 + W / 2 + Double(col) * (W + colGap), y: y0 + H / 2 + Double(row) * (H + rowGap)))
            }
            return (Double(c) * W + Double(c - 1) * colGap, Double(rows) * H + Double(rows - 1) * rowGap)
        }

        static func columns(_ n: Int, max m: Int = 4) -> Int { n <= 4 ? 1 : n <= 12 ? 2 : n <= 40 ? 3 : m }

        /// A lane around content laid at (x0, y0) of the given size (title above the content).
        mutating func lane(_ id: String, _ title: String, x0: Double, y0: Double, w: Double, h: Double, members: [CaseMapNodeID], style: LaneStyle = .band) {
            lanes.append(Lane(id: id, title: title, rect: CaseMapRect(minX: x0 - pad, minY: y0 - titleH, maxX: x0 + w + pad, maxY: y0 + h + pad),
                              members: members, style: style))
        }

        /// The question card centred above [minX, maxX] at `y`, its issues in rows beneath. Returns the band's bottom.
        mutating func topBand(minX: Double, maxX: Double, y: Double, issuesToo: Bool = true) -> Double {
            var bottom = y
            if let q = caseCard {
                put(q, CaseMapPoint(x: (minX + maxX) / 2, y: y + H / 2))
                bottom = y + H
            }
            guard issuesToo else { return bottom }
            let list = issues
            guard !list.isEmpty else { return bottom }
            let perRow = max(1, Int(((maxX - minX) + gapX) / (W + gapX)))
            let rowsY = bottom + 46
            for (i, id) in list.enumerated() {
                let row = i / perRow, inRow = min(perRow, list.count - row * perRow)
                let rowWidth = Double(inRow) * W + Double(inRow - 1) * gapX
                let x0 = (minX + maxX) / 2 - rowWidth / 2
                put(id, CaseMapPoint(x: x0 + W / 2 + Double(i % perRow) * (W + gapX), y: rowsY + H / 2 + Double(row) * (H + gapY)))
            }
            let rows = (list.count + perRow - 1) / perRow
            return rowsY + Double(rows) * H + Double(rows - 1) * gapY
        }

        // MARK: Story at a glance

        mutating func storyAtAGlance() {
            let set = Set(ids)
            let edges = moneyEdges(p, among: set)
            let payers = Set(edges.map(\.from)), payees = Set(edges.map(\.to))
            let peopleKinds: Set<CaseMapNodeKind> = [.person, .organisation]
            // A person or organisation who only receives money sits at the money's right end, so money always reads left → right.
            let receivers = ids.filter { peopleKinds.contains(kind($0) ?? .note) && payees.contains($0) && !payers.contains($0) }
            let receiverSet = Set(receivers)
            let people = peopleOrder(ids.filter { peopleKinds.contains(kind($0) ?? .note) && !receiverSet.contains($0) })
            let moneyItems = ids.filter { [.money, .approval].contains(kind($0) ?? .note) }
            let docs = docsOrder(ids.filter { [.evidence, .statement, .contradiction, .finding, .note].contains(kind($0) ?? .group) })
            let work = byTitle(ids.filter { kind($0) == .action }, p)
            let events = ids.filter { kind($0) == .event }

            // The middle row, left to right, starting at x = 0 below a top band placed afterwards (shifted to fit).
            let y0 = 0.0
            var x = 0.0
            var middleBottom = y0
            if !people.isEmpty {
                let sz = grid(people, cols: Self.columns(people.count, max: 3), x0: x, y0: y0)
                lane("lane:people", String(localized: "map.lane.people", defaultValue: "People and organisations", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: x, y0: y0, w: sz.w, h: sz.h, members: people)
                x += sz.w + laneGap + 2 * pad; middleBottom = max(middleBottom, y0 + sz.h)
            }
            if !moneyItems.isEmpty || !receivers.isEmpty {
                let sz = moneyColumns(moneyItems + receivers, edges: edges, x0: x, y0: y0)
                lane("lane:money", String(localized: "map.lane.money", defaultValue: "Money — who paid, the payment, who received it (left to right)", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: x, y0: y0, w: sz.w, h: sz.h,
                     members: moneyItems + receivers)
                x += sz.w + laneGap + 2 * pad; middleBottom = max(middleBottom, y0 + sz.h)
            }
            // Documents, and the work under them, share the right-hand column (the story stays narrow, its cards large).
            if !docs.isEmpty || !work.isEmpty {
                var colW = 0.0, yy = y0
                if !docs.isEmpty {
                    let sz = grid(docs, cols: Self.columns(docs.count), x0: x, y0: yy)
                    lane("lane:documents", String(localized: "map.lane.documents", defaultValue: "Documents and evidence", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: x, y0: yy, w: sz.w, h: sz.h, members: docs)
                    colW = sz.w; yy += sz.h + pad + laneGap / 2 + titleH; middleBottom = max(middleBottom, yy - laneGap / 2 - titleH - pad)
                }
                if !work.isEmpty {
                    let sz = grid(work, cols: Self.columns(work.count, max: 2), x0: x, y0: yy)
                    lane("lane:work", String(localized: "map.lane.work", defaultValue: "Work", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: x, y0: yy, w: sz.w, h: sz.h, members: work)
                    colW = max(colW, sz.w); middleBottom = max(middleBottom, yy + sz.h)
                }
                x += colW + laneGap + 2 * pad
            }
            let minX = 0.0, maxX = max(W, x - laneGap - 2 * pad)
            // The top band, above the middle row: computed below y = 0, then everything is moved down under it.
            var top = Builder(p: p, ids: ids, timeZone: timeZone)
            let bandBottom = top.topBand(minX: minX, maxX: maxX, y: 0)
            let shift = (top.points.isEmpty ? 0 : bandBottom + laneGap + titleH)
            if shift > 0 { move(by: shift) }
            for id in top.order { if let c = top.points[id] { put(id, c) } }
            middleBottom += shift
            // Events above the spine, each at its date.
            spineAndEvents(events: events, minX: minX, maxX: maxX, top: (points.isEmpty ? 0 : middleBottom) + laneGap + titleH)
        }

        mutating func move(by dy: Double) {
            for (k, c) in points { points[k] = CaseMapPoint(x: c.x, y: c.y + dy) }
            lanes = lanes.map { var l = $0; l.rect = CaseMapRect(minX: l.rect.minX, minY: l.rect.minY + dy, maxX: l.rect.maxX, maxY: l.rect.maxY + dy); return l }
            slots = slots.map { Slot(rect: CaseMapRect(minX: $0.rect.minX, minY: $0.rect.minY + dy, maxX: $0.rect.maxX, maxY: $0.rect.maxY + dy), text: $0.text) }
        }

        func peopleOrder(_ list: [CaseMapNodeID]) -> [CaseMapNodeID] {
            // The case's people, then organisations, then names only found in the documents.
            func rank(_ id: CaseMapNodeID) -> Int { CaseMapStoryRules.isFoundName(id) ? 2 : (kind(id) == .organisation ? 1 : 0) }
            return list.sorted { a, b in
                let ra = rank(a), rb = rank(b)
                if ra != rb { return ra < rb }
                let ta = p.node(a).map(titleKey) ?? "", tb = p.node(b).map(titleKey) ?? ""
                return ta != tb ? ta < tb : a < b
            }
        }

        func docsOrder(_ list: [CaseMapNodeID]) -> [CaseMapNodeID] {
            let rank: [CaseMapNodeKind: Int] = [.contradiction: 0, .finding: 1, .statement: 2, .evidence: 3, .note: 4]
            let grouped = Dictionary(grouping: list) { rank[kind($0) ?? .note] ?? 5 }
            return grouped.keys.sorted().flatMap { byDateTitle(grouped[$0] ?? [], p) }
        }

        /// Money in columns by hop; approvals just above the payment they approve. Returns the content size.
        mutating func moneyColumns(_ list: [CaseMapNodeID], edges: [(from: CaseMapNodeID, to: CaseMapNodeID)], x0: Double, y0: Double,
                                   holders: [CaseMapNodeID: [CaseMapNodeID]] = [:]) -> (w: Double, h: Double) {
            let set = Set(list)
            let inner = edges.filter { set.contains($0.from) && set.contains($0.to) }
            let depth = hops(list, edges: inner)
            var approvalsOf: [CaseMapNodeID: [CaseMapNodeID]] = [:]
            var attached = Set<CaseMapNodeID>()
            for l in p.links where l.type == .approved && set.contains(l.from) && set.contains(l.to) {
                approvalsOf[l.to, default: []].append(l.from); attached.insert(l.from)
            }
            let held = Set(holders.values.flatMap { $0 })
            var columns: [Int: [CaseMapNodeID]] = [:]
            for id in list where !attached.contains(id) && !held.contains(id) { columns[depth[id] ?? 0, default: []].append(id) }
            var maxRows = 0
            let keys = columns.keys.sorted()
            for (ci, k) in keys.enumerated() {
                var stack: [CaseMapNodeID] = []
                for id in byDateTitle(columns[k] ?? [], p) {
                    stack += byTitle(Array(Set(approvalsOf[id] ?? [])), p)
                    stack.append(id)
                    stack += byTitle(holders[id] ?? [], p)
                }
                for (row, id) in stack.enumerated() {
                    put(id, CaseMapPoint(x: x0 + W / 2 + Double(ci) * (W + moneyGap), y: y0 + H / 2 + Double(row) * (H + moneyRowGap)))
                }
                maxRows = max(maxRows, stack.count)
            }
            let c = max(1, keys.count)
            return (Double(c) * W + Double(c - 1) * moneyGap, Double(maxRows) * H + Double(max(0, maxRows - 1)) * moneyRowGap)
        }

        // MARK: Spine

        /// The day a node falls on, in its own zone (else `timeZone`), as days since 1970 (the replay's own rule).
        func dayNumber(_ d: Date, zone: String?) -> Int { CaseMapReplay.day(d, zone: zone, timeZone: timeZone) }

        /// The first and last day a node's date covers, at its precision, and its mark's shape.
        func span(_ n: CaseMapNode) -> (start: Int, end: Int, shape: MarkShape)? {
            guard let d = n.eventDate else { return nil }
            let start = dayNumber(d, zone: n.dateTimeZone)
            var end = start
            if let e = n.dateEnd { end = max(start, dayNumber(e, zone: n.dateTimeZone)) } else {
                switch n.datePrecision ?? .unknown {
                case .month: end = start + 29
                case .quarter: end = start + 90
                case .year: end = start + 364
                case .decade: end = start + 3_652
                case .day, .minute, .instant, .unknown: end = start
                }
            }
            let fuzzy = [CaseTimeQualifier.approximate, .notBefore, .notAfter].contains(n.dateQualifier ?? .stated)
            return (start, end, fuzzy ? .fuzzy : (end > start ? .bar : .dot))
        }

        static func gapWords(_ days: Int) -> String {
            if days >= 730 { return "≈ \(Int((Double(days) / 365).rounded())) years" }
            if days >= 365 { return "≈ 1 year" }
            if days >= 60 { return "≈ \(Int((Double(days) / 30).rounded())) months" }
            return "≈ \(days) days"
        }

        func shortDate(_ n: CaseMapNode) -> String {
            guard let d = n.eventDate else { return "" }
            var style: Date.FormatStyle
            switch n.datePrecision ?? .unknown {
            case .year, .decade: style = Date.FormatStyle().year()
            case .month, .quarter: style = Date.FormatStyle().year().month(.abbreviated)
            default: style = Date.FormatStyle().year().month(.abbreviated).day()
            }
            style.timeZone = n.dateTimeZone.flatMap(TimeZone.init(identifier:)) ?? timeZone
            return d.formatted(style)
        }

        /// Marks for every dated item, on [minX, maxX] at `y`. Gaps over ten times the median are drawn as breaks.
        mutating func makeSpine(minX: Double, maxX: Double, y: Double) -> Spine? {
            var spans: [(id: CaseMapNodeID, s: Int, e: Int, shape: MarkShape, n: CaseMapNode)] = []
            var undated: [CaseMapNodeID] = []
            let datedKinds: Set<CaseMapNodeKind> = [.event, .money, .statement, .approval]
            for id in ids {
                guard let n = p.node(id) else { continue }
                if let s = span(n) { spans.append((id, s.start, s.end, s.shape, n)) }
                else if datedKinds.contains(n.kind), n.id.kind != .moneyAccount { undated.append(id) }
            }
            guard !spans.isEmpty else { return nil }
            let anchors = Array(Set(spans.flatMap { [$0.s, $0.e] })).sorted()
            let gaps = zip(anchors, anchors.dropFirst()).map { $1 - $0 }
            let positive = gaps.filter { $0 > 0 }.sorted()
            let median = positive.isEmpty ? 1 : positive[positive.count / 2]
            let cap = Double(max(1, median) * 10)
            var cumulative: [Int: Double] = [anchors[0]: 0]
            var total = 0.0
            var breaks: [(at: Double, words: String)] = []
            for (i, g) in gaps.enumerated() {
                let e = min(Double(g), cap)
                if Double(g) > cap { breaks.append((total + e / 2, Self.gapWords(g))) }
                total += e
                cumulative[anchors[i + 1]] = total
            }
            let margin = W / 2
            let usable = max(1, maxX - minX - 2 * margin)
            func x(_ day: Int) -> Double {
                guard total > 0 else { return (minX + maxX) / 2 }
                return minX + margin + (cumulative[day] ?? 0) / total * usable
            }
            let ordered = spans.sorted { $0.s != $1.s ? $0.s < $1.s : $0.id < $1.id }
            let marks = ordered.map { Mark(id: $0.id, x: x($0.s).rounded(), endX: x($0.e).rounded(), shape: $0.shape, date: $0.n.eventDate ?? Date(timeIntervalSince1970: 0),
                                           day: $0.s, label: shortDate($0.n)) }
            // Dates written under the spine: the first, then each one at least 150 apart, and the last.
            var ticks: [Tick] = []
            for m in marks where ticks.last.map({ m.x - $0.x >= 150 }) ?? true { ticks.append(Tick(x: m.x, label: m.label)) }
            if let last = marks.last, let t = ticks.last, t.x != last.x {
                if last.x - t.x >= 150 { ticks.append(Tick(x: last.x, label: last.label)) }
                else if ticks.count > 1, last.x - ticks[ticks.count - 2].x >= 150 { ticks[ticks.count - 1] = Tick(x: last.x, label: last.label) }
            }
            // R10 — each person's dated items, as a thread under the spine (at most eight, the busiest first).
            var threads: [Thread] = []
            let dated = Dictionary(uniqueKeysWithValues: marks.map { ($0.id, $0.x) })
            var perPerson: [(CaseMapNodeID, [Double])] = []
            for id in ids where [.person, .organisation].contains(kind(id) ?? .note) {
                let xs = p.links(of: id).compactMap { l -> Double? in dated[l.from == id ? l.to : l.from] }
                if xs.count >= 2 { perPerson.append((id, Array(Set(xs)).sorted())) }
            }
            perPerson.sort { $0.1.count != $1.1.count ? $0.1.count > $1.1.count : $0.0 < $1.0 }
            for (k, pp) in perPerson.prefix(8).enumerated() {
                threads.append(Thread(person: pp.0, title: p.node(pp.0)?.title ?? "", xs: pp.1, y: y + 30 + Double(k) * 16))
            }
            return Spine(y: y, minX: minX, maxX: maxX, marks: marks, ticks: ticks, breaks: breaks.map { Break(x: (x(anchors[0]) + $0.at / max(total, 1) * usable).rounded(), label: $0.words) },
                         threads: threads, undated: undated)
        }

        /// Events placed above the spine at their dates (rows where they would overlap), undated events in a tray at the
        /// right end, then the spine itself.
        mutating func spineAndEvents(events: [CaseMapNodeID], minX: Double, maxX: Double, top: Double) {
            let dated = events.filter { p.node($0)?.eventDate != nil }
            let undated = byTitle(events.filter { p.node($0)?.eventDate == nil }, p)
            // A first spine (without the events' own rows) fixes each date's x.
            var probe = Builder(p: p, ids: ids, timeZone: timeZone)
            let firstX = Dictionary((probe.makeSpine(minX: minX, maxX: maxX, y: 0)?.marks ?? []).map { ($0.id, $0.x) }, uniquingKeysWith: { a, _ in a })
            var rowsRight: [Double] = []
            var placed: [(CaseMapNodeID, CaseMapPoint)] = []
            for id in byDateTitle(dated, p) {
                let mx = firstX[id] ?? (minX + maxX) / 2
                let cx = min(max(mx, minX + W / 2), max(minX + W / 2, maxX - W / 2))
                var row = 0
                while row < rowsRight.count, rowsRight[row] + gapX > cx - W / 2 { row += 1 }
                if row == rowsRight.count { rowsRight.append(-.infinity) }
                rowsRight[row] = cx + W / 2
                placed.append((id, CaseMapPoint(x: cx, y: top + H / 2 + Double(row) * (H + gapY))))
            }
            var bottom = top - titleH
            if !placed.isEmpty {
                for (id, c) in placed { put(id, c) }
                let h = Double(rowsRight.count) * H + Double(rowsRight.count - 1) * gapY
                lane("lane:events", String(localized: "map.lane.events", defaultValue: "Events, in date order", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: minX, y0: top, w: maxX - minX, h: h, members: placed.map(\.0), style: .events)
                bottom = top + h + pad
            }
            if !undated.isEmpty {
                let x0 = maxX + laneGap + 2 * pad
                let sz = grid(undated, cols: 1, x0: x0, y0: top)
                lane("lane:undated", String(localized: "map.lane.undated", defaultValue: "No date to place", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: x0, y0: top, w: sz.w, h: sz.h, members: undated, style: .tray)
                bottom = max(bottom, top + sz.h + pad)
            }
            spine = makeSpine(minX: minX, maxX: maxX, y: bottom + 40)
        }

        // MARK: Money trail

        mutating func moneyFlow() {
            let set = Set(ids)
            let edges = moneyEdges(p, among: set)
            let inFlow = Set(edges.flatMap { [$0.from, $0.to] })
            var flow = ids.filter { [.money, .approval].contains(kind($0) ?? .note) || inFlow.contains($0) }
            // An account's holder sits under the account, unless the holder pays or receives in the flow themselves.
            var holders: [CaseMapNodeID: [CaseMapNodeID]] = [:]
            var holderSet = Set<CaseMapNodeID>()
            let relations = p.links.filter { $0.type == .accountRelation && set.contains($0.from) && set.contains($0.to) && !inFlow.contains($0.to) }
                .sorted { $0.from != $1.from ? $0.from < $1.from : $0.to < $1.to }
            for l in relations {
                guard !holderSet.contains(l.to) else { continue }
                holders[l.from, default: []].append(l.to); holderSet.insert(l.to)
            }
            flow += holderSet.sorted()
            let flowSet = Set(flow)
            let rest = ids.filter { !flowSet.contains($0) && $0.kind != .caseFile }
            var x = 0.0
            var bottom = 0.0
            if !flow.isEmpty {
                let sz = moneyColumns(flow, edges: edges, x0: 0, y0: 0, holders: holders)
                lane("lane:money", String(localized: "map.lane.money2", defaultValue: "Money trail — who paid first on the left, who received it last on the right", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: 0, y0: 0, w: sz.w, h: sz.h, members: flow)
                x = sz.w + laneGap + 2 * pad; bottom = sz.h
            }
            if !rest.isEmpty {
                let ordered = issues + docsOrder(rest.filter { !Set(issues).contains($0) && ![.person, .organisation, .action, .event].contains(kind($0) ?? .note) })
                    + peopleOrder(rest.filter { [.person, .organisation].contains(kind($0) ?? .note) })
                    + byDateTitle(rest.filter { [.action, .event].contains(kind($0) ?? .note) }, p)
                let sz = grid(ordered, cols: Self.columns(ordered.count, max: 4), x0: x, y0: 0)
                lane("lane:also", String(localized: "map.lane.also", defaultValue: "Also in this case", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: x, y0: 0, w: sz.w, h: sz.h, members: ordered)
                x += sz.w; bottom = max(bottom, sz.h)
            }
            let maxX = max(W, x)
            var top = Builder(p: p, ids: ids, timeZone: timeZone)
            let band = top.topBand(minX: 0, maxX: maxX, y: 0, issuesToo: false)
            let shift = top.points.isEmpty ? 0 : band + laneGap + titleH
            if shift > 0 { move(by: shift) }
            for id in top.order { if let c = top.points[id] { put(id, c) } }
            spine = makeSpine(minX: 0, maxX: maxX, y: bottom + shift + laneGap + 20)
        }

        // MARK: Issues and proof

        mutating func issueTree() {
            let issueList = issues
            let issueSet = Set(issueList)
            let idSet = Set(ids)
            var supports: [CaseMapNodeID: [CaseMapNodeID]] = [:], challenges: [CaseMapNodeID: [CaseMapNodeID]] = [:], neutral: [CaseMapNodeID: [CaseMapNodeID]] = [:]
            var owned = Set<CaseMapNodeID>()
            let rank = Dictionary(uniqueKeysWithValues: issueList.enumerated().map { ($1, $0) })
            // Each item goes under the first issue it is linked to; its other lines are drawn as they are.
            var best: [CaseMapNodeID: (issue: CaseMapNodeID, type: CaseMapLinkType)] = [:]
            for l in p.links where l.type != .partOfCase {
                let (issue, other): (CaseMapNodeID, CaseMapNodeID)
                if issueSet.contains(l.to), !issueSet.contains(l.from) { (issue, other) = (l.to, l.from) }
                else if issueSet.contains(l.from), !issueSet.contains(l.to) { (issue, other) = (l.from, l.to) }
                else { continue }
                guard other.kind != .caseFile, idSet.contains(other) else { continue }
                if let b = best[other] {
                    let better = (rank[issue] ?? .max) < (rank[b.issue] ?? .max)
                        || ((rank[issue] ?? .max) == (rank[b.issue] ?? .max) && l.type.rawValue < b.type.rawValue)
                    if !better { continue }
                }
                best[other] = (issue, l.type)
            }
            for (other, b) in best {
                switch b.type {
                case .supports: supports[b.issue, default: []].append(other)
                case .challenges: challenges[b.issue, default: []].append(other)
                default: neutral[b.issue, default: []].append(other)
                }
                owned.insert(other)
            }
            let blockW = 2 * W + gapX
            let perRow = 4
            var y = 0.0
            var maxX = blockW
            var rowBottom = 0.0
            for (i, issue) in issueList.enumerated() {
                if i > 0, i % perRow == 0 { y = rowBottom + laneGap + titleH }
                let x0 = Double(i % perRow) * (blockW + laneGap + 2 * pad)
                put(issue, CaseMapPoint(x: x0 + blockW / 2, y: y + H / 2))
                let left = byDateTitle(supports[issue] ?? [], p), right = byDateTitle(challenges[issue] ?? [], p)
                let mid = byDateTitle(neutral[issue] ?? [], p)
                var l = left, r = right
                for (k, id) in mid.enumerated() { if (l.count + (k % 2 == 0 ? 0 : 1)) <= r.count { l.append(id) } else { r.append(id) } }
                let y1 = y + H + 40
                let rows = max(1, max(l.count, r.count))
                for (row, id) in l.enumerated() { put(id, CaseMapPoint(x: x0 + W / 2, y: y1 + H / 2 + Double(row) * (H + gapY))) }
                for (row, id) in r.enumerated() { put(id, CaseMapPoint(x: x0 + W + gapX + W / 2, y: y1 + H / 2 + Double(row) * (H + gapY))) }
                if left.isEmpty, l.isEmpty {
                    slots.append(Slot(rect: CaseMapRect(minX: x0, minY: y1, maxX: x0 + W, maxY: y1 + H), text: String(localized: "map.slot.support", defaultValue: "Nothing recorded in support yet", table: "Shell", bundle: L10n.bundle, comment: "Case map: an empty slot of the issue layout.")))
                }
                if right.isEmpty, r.isEmpty {
                    slots.append(Slot(rect: CaseMapRect(minX: x0 + W + gapX, minY: y1, maxX: x0 + blockW, maxY: y1 + H), text: String(localized: "map.slot.against", defaultValue: "Nothing recorded against it yet", table: "Shell", bundle: L10n.bundle, comment: "Case map: an empty slot of the issue layout.")))
                }
                let h = (y1 - y) + Double(rows) * H + Double(rows - 1) * gapY
                lane("lane:issue:\(issue.key)", String(localized: "map.lane.Supports_left_and_challenges_r", defaultValue: "Supports (left) and challenges (right)", table: "Shell", bundle: L10n.bundle, comment: "Case map: title of a lane of the story layout."), x0: x0, y0: y, w: blockW, h: h, members: [issue] + l + r)
                rowBottom = max(rowBottom, y + h)
                maxX = max(maxX, x0 + blockW)
            }
            let rest = ids.filter { !owned.contains($0) && !issueSet.contains($0) && $0.kind != .caseFile }
            var bottom = issueList.isEmpty ? -laneGap - titleH : rowBottom
            if !rest.isEmpty {
                let ordered = docsOrder(rest.filter { ![.person, .organisation, .money, .approval, .action, .event].contains(kind($0) ?? .note) })
                    + peopleOrder(rest.filter { [.person, .organisation].contains(kind($0) ?? .note) })
                    + byDateTitle(rest.filter { [.money, .approval, .event].contains(kind($0) ?? .note) }, p)
                    + byTitle(rest.filter { kind($0) == .action }, p)
                let y0 = bottom + laneGap + titleH
                let cols = max(1, min(Int((maxX + gapX) / (W + gapX)), max(Self.columns(ordered.count), 3)))
                let sz = grid(ordered, cols: cols, x0: 0, y0: y0)
                lane("lane:unlinked", String(localized: "map.lane.Not_tied_to_an_issue_yet", defaultValue: "Not tied to an issue yet", table: "Shell", bundle: L10n.bundle, comment: "Case map: title of a lane of the story layout."), x0: 0, y0: y0, w: sz.w, h: sz.h, members: ordered)
                bottom = y0 + sz.h
                maxX = max(maxX, sz.w)
            }
            var top = Builder(p: p, ids: ids, timeZone: timeZone)
            let band = top.topBand(minX: 0, maxX: maxX, y: 0, issuesToo: false)
            let shift = top.points.isEmpty ? 0 : band + laneGap + titleH
            if shift > 0 { move(by: shift) }
            for id in top.order { if let c = top.points[id] { put(id, c) } }
            spine = makeSpine(minX: 0, maxX: maxX, y: bottom + shift + laneGap + 20)
        }

        // MARK: Claims and sources

        mutating func claimToSource() {
            let claims = docsOrder(ids.filter { [.finding, .statement, .note].contains(kind($0) ?? .group) })
            let claimList = issues + claims
            let sourcesAll = ids.filter { kind($0) == .evidence }
            let sourceSet = Set(sourcesAll)
            let claimRank = Dictionary(uniqueKeysWithValues: claimList.enumerated().map { ($1, $0) })
            var firstClaim: [CaseMapNodeID: Int] = [:]
            var sourcesOf: [CaseMapNodeID: Set<CaseMapNodeID>] = [:]
            for l in p.links {
                for (c, s) in [(l.from, l.to), (l.to, l.from)] where claimRank[c] != nil && sourceSet.contains(s) {
                    firstClaim[s] = min(firstClaim[s] ?? .max, claimRank[c] ?? .max)
                    sourcesOf[c, default: []].insert(s)
                }
            }
            let sources = sourcesAll.sorted { a, b in
                let fa = firstClaim[a] ?? .max, fb = firstClaim[b] ?? .max
                if fa != fb { return fa < fb }
                return byDateTitle([a, b], p).first == a
            }
            for c in claimList where [.finding, .statement].contains(kind(c) ?? .note) {
                let n = sourcesOf[c]?.count ?? 0
                if n == 1 { badges[c] = "One source" } else if n == 0 { badges[c] = "No source linked" }
                if kind(c) == .statement, let st = p.node(c)?.status.kind, [.unsupported, .unassessed].contains(st) { badges[c] = "Quote not verified" }
            }
            var x = 0.0, bottom = 0.0
            if !claimList.isEmpty {
                let sz = grid(claimList, cols: claimList.count > 14 ? 2 : 1, x0: 0, y0: 0)
                lane("lane:claims", String(localized: "map.lane.claims", defaultValue: "Claims", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: 0, y0: 0, w: sz.w, h: sz.h, members: claimList)
                x = sz.w + claimGap; bottom = sz.h
            }
            if !sources.isEmpty {
                let sz = grid(sources, cols: sources.count > 14 ? 2 : 1, x0: x, y0: 0)
                lane("lane:sources", String(localized: "map.lane.sources", defaultValue: "Sources the claims rest on", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: x, y0: 0, w: sz.w, h: sz.h, members: sources)
                x += sz.w + laneGap + 2 * pad; bottom = max(bottom, sz.h)
            }
            let placed = Set(claimList + sources)
            let rest = ids.filter { !placed.contains($0) && $0.kind != .caseFile }
            if !rest.isEmpty {
                let ordered = docsOrder(rest.filter { kind($0) == .contradiction }) + peopleOrder(rest.filter { [.person, .organisation].contains(kind($0) ?? .note) })
                    + byDateTitle(rest.filter { ![.contradiction, .person, .organisation].contains(kind($0) ?? .note) }, p)
                let sz = grid(ordered, cols: Self.columns(ordered.count, max: 3), x0: x, y0: 0)
                lane("lane:also", String(localized: "map.lane.also2", defaultValue: "Also in this story", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: x, y0: 0, w: sz.w, h: sz.h, members: ordered)
                x += sz.w; bottom = max(bottom, sz.h)
            }
            let maxX = max(W, x)
            var top = Builder(p: p, ids: ids, timeZone: timeZone)
            let band = top.topBand(minX: 0, maxX: maxX, y: 0, issuesToo: false)
            let shift = top.points.isEmpty ? 0 : band + laneGap + titleH
            if shift > 0 { move(by: shift) }
            for id in top.order { if let c = top.points[id] { put(id, c) } }
            spine = makeSpine(minX: 0, maxX: maxX, y: bottom + shift + laneGap + 20)
        }

        // MARK: Timeline (one lane per person)

        mutating func chronology() {
            let people = peopleOrder(ids.filter { [.person, .organisation].contains(kind($0) ?? .note) })
            let dated = ids.filter { p.node($0)?.eventDate != nil && $0.kind != .caseFile && ![.person, .organisation].contains(kind($0) ?? .note) }
            let restAll = ids.filter { p.node($0)?.eventDate == nil && ![.person, .organisation].contains(kind($0) ?? .note) && $0.kind != .caseFile }
            let width = max(3 * (W + gapX), min(Double(max(dated.count, 1)), 6) * (W + gapX))
            let x0 = W + 60
            var probe = Builder(p: p, ids: ids, timeZone: timeZone)
            let firstX = Dictionary((probe.makeSpine(minX: x0, maxX: x0 + width, y: 0)?.marks ?? []).map { ($0.id, $0.x) }, uniquingKeysWith: { a, _ in a })
            let rankOf = Dictionary(uniqueKeysWithValues: people.enumerated().map { ($1, $0) })
            var owner: [CaseMapNodeID: CaseMapNodeID] = [:]
            for id in dated {
                let linked = p.links(of: id).map { $0.from == id ? $0.to : $0.from }.filter { rankOf[$0] != nil }
                if let o = linked.min(by: { (rankOf[$0] ?? .max) < (rankOf[$1] ?? .max) }) { owner[id] = o }
            }
            var y = 0.0
            // Map story P8 (the P6–P7 weak point): an account with no date whose payments are not tied to a person heads the
            // "Not tied to a person" lane, beside its payments, instead of waiting in the tray below the timeline (its money lines
            // no longer cross the lane and the timeline to reach it).
            let looseSet = Set(dated.filter { owner[$0] == nil })
            let looseHeads = byTitle(restAll.filter { id in
                id.kind == .moneyAccount && p.links(of: id).contains { l in looseSet.contains(l.from == id ? l.to : l.from) }
            }, p)
            func row(_ title: String, laneID: String, head: CaseMapNodeID?, items: [CaseMapNodeID], heads: [CaseMapNodeID] = []) {
                var rowsRight: [Double] = []
                var placed: [(CaseMapNodeID, CaseMapPoint)] = []
                for id in byDateTitle(items, p) {
                    let cx = max(firstX[id] ?? x0 + W / 2, x0 + W / 2)
                    var r = 0
                    while r < rowsRight.count, rowsRight[r] + gapX > cx - W / 2 { r += 1 }
                    if r == rowsRight.count { rowsRight.append(-.infinity) }
                    rowsRight[r] = cx + W / 2
                    placed.append((id, CaseMapPoint(x: cx, y: y + H / 2 + Double(r) * (H + gapY))))
                }
                if let head { put(head, CaseMapPoint(x: W / 2, y: y + H / 2)) }
                for (k, h) in heads.enumerated() { put(h, CaseMapPoint(x: W / 2, y: y + H / 2 + Double(k) * (H + gapY))) }
                for (id, c) in placed { put(id, c) }
                let rows = max(1, rowsRight.count, heads.count)
                let h = Double(rows) * H + Double(rows - 1) * gapY
                lane(laneID, title, x0: 0, y0: y, w: x0 + width, h: h, members: (head.map { [$0] } ?? []) + heads + placed.map(\.0))
                y += h + pad + titleH + 14
            }
            if let q = caseCard { put(q, CaseMapPoint(x: W / 2, y: y + H / 2)); y += H + laneGap + titleH }
            for person in people {
                row(p.node(person)?.title ?? "Person", laneID: "lane:person:\(person.key)", head: person, items: dated.filter { owner[$0] == person })
            }
            let loose = dated.filter { owner[$0] == nil }
            if !loose.isEmpty { row("Not tied to a person", laneID: "lane:loose", head: nil, items: loose, heads: looseHeads) }
            let spineY = y + 10
            spine = makeSpine(minX: x0, maxX: x0 + width, y: spineY)
            // Items with no date wait in a tray under the timeline (its threads first), as wide as the lanes.
            let headSet = loose.isEmpty ? [] : Set(looseHeads)
            let rest = restAll.filter { !headSet.contains($0) }
            if !rest.isEmpty {
                let ty = spineY + 50 + Double(spine?.threads.count ?? 0) * 16 + titleH
                let restSet = Set(rest), issueSet = Set(issues)
                let ordered = issues.filter { restSet.contains($0) } + docsOrder(rest.filter { !issueSet.contains($0) && kind($0) != .action && kind($0) != .money })
                    + byTitle(rest.filter { kind($0) == .money }, p) + byTitle(rest.filter { kind($0) == .action }, p)
                let cols = max(1, Int((x0 + width + gapX) / (W + gapX)))
                let sz = grid(ordered, cols: cols, x0: 0, y0: ty)
                lane("lane:undated", String(localized: "map.lane.undated", defaultValue: "No date to place", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: 0, y0: ty, w: sz.w, h: sz.h, members: ordered, style: .tray)
            }
        }

        // MARK: Why it happened (fishbone)

        mutating func fishbone() {
            let boneW = 2 * W + gapX, boneH = 2 * H + gapY
            let bones = [("People", 0), ("Process", 1), ("Policy", 2), ("Place and systems", 3)]
            // Map story P8 — an item the person dragged onto a bone (their own position, kept under "story:fishbone") is that
            // bone's: it is named with the bone, and leaves the tray. The app still places nothing on a bone itself.
            var onBones = Set<CaseMapNodeID>()
            for (title, i) in bones {
                let x0 = Double(i % 2) * (boneW + laneGap + 2 * pad)
                let y0 = i < 2 ? 0.0 : boneH + 2 * laneGap + 2 * titleH
                let area = CaseMapRect(minX: x0 - pad, minY: y0 - titleH, maxX: x0 + boneW + pad, maxY: y0 + boneH + pad)
                let mine = ids.filter { $0.kind != .caseFile && !onBones.contains($0) && (stored[$0].map { area.contains($0.point) } ?? false) }
                onBones.formUnion(mine)
                // Its place is the person's own (kept under the layout's frame key, which wins over any computed place).
                for m in mine { if let at = stored[m]?.point { put(m, at) } }
                lane("bone:\(title.lowercased())", title, x0: x0, y0: y0, w: boneW, h: boneH, members: byTitle(mine, p), style: .bone)
                if mine.isEmpty {
                    slots.append(Slot(rect: CaseMapRect(minX: x0, minY: y0, maxX: x0 + boneW, maxY: y0 + boneH),
                                      text: "Drag an item here when you have found it is a cause"))
                }
            }
            let spineY = boneH + laneGap + titleH / 2
            let headX = 2 * (boneW + laneGap + 2 * pad) + W / 2
            if let q = caseCard { put(q, CaseMapPoint(x: headX, y: spineY)) }
            fishSpine = (CaseMapPoint(x: -pad, y: spineY), CaseMapPoint(x: headX - W / 2, y: spineY))
            let trayTop = 2 * boneH + 3 * laneGap + 3 * titleH
            let rest = ids.filter { $0.kind != .caseFile && !onBones.contains($0) }
            let ordered = issues + docsOrder(rest.filter { [.finding, .contradiction, .statement, .evidence, .note].contains(kind($0) ?? .group) })
                + peopleOrder(rest.filter { [.person, .organisation].contains(kind($0) ?? .note) })
                + byDateTitle(rest.filter { [.money, .approval, .event, .action].contains(kind($0) ?? .note) }, p)
            if !ordered.isEmpty {
                let sz = grid(ordered, cols: 4, x0: 0, y0: trayTop)
                lane("lane:tray", String(localized: "map.lane.tray", defaultValue: "Not placed on a bone yet", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: 0, y0: trayTop, w: sz.w, h: sz.h, members: ordered, style: .tray)
            }
        }

        // MARK: Family tree (map story P8)

        /// Generations as rows from the parent and spouse lines (suggestions are drawn but never shape the tree): parents above
        /// their children, spouses side by side, each row ordered under its parents. A child with more than two parents
        /// recorded gets a red ✕ above it and the words "Parents conflict — both shown": the app does not choose between sources.
        mutating func familyTree() {
            let set = Set(ids)
            let persons = Set(ids.filter { kind($0) == .person })
            var parentEdges: [(from: CaseMapNodeID, to: CaseMapNodeID)] = []
            var spouses: [(CaseMapNodeID, CaseMapNodeID)] = []
            var unsourced = Set<CaseMapNodeID>()
            for l in p.links where l.suggestion == nil && set.contains(l.from) && set.contains(l.to) && persons.contains(l.from) && persons.contains(l.to) {
                switch l.type {
                case .parentOf:
                    parentEdges.append((l.from, l.to))
                    if l.sources.isEmpty { unsourced.insert(l.to) }
                case .spouseOf:
                    spouses.append(l.from < l.to ? (l.from, l.to) : (l.to, l.from))
                    if l.sources.isEmpty { unsourced.insert(l.from); unsourced.insert(l.to) }
                default: break
                }
            }
            parentEdges.sort { $0.from != $1.from ? $0.from < $1.from : $0.to < $1.to }
            spouses.sort { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
            let tree = Array(Set(parentEdges.flatMap { [$0.from, $0.to] } + spouses.flatMap { [$0.0, $0.1] })).sorted()
            let treeSet = Set(tree)
            // Generations: the longest line of parents above (a circle in the records is broken where the walk closes it); then
            // spouses share the lower of their two rows and children always sit below their parents (bounded passes).
            var gen = hops(tree, edges: parentEdges)
            for _ in 0...max(1, tree.count) {
                var changed = false
                for (a, b) in spouses {
                    let g = max(gen[a] ?? 0, gen[b] ?? 0)
                    if gen[a] != g || gen[b] != g { gen[a] = g; gen[b] = g; changed = true }
                }
                for e in parentEdges where (gen[e.to] ?? 0) <= (gen[e.from] ?? 0) && (gen[e.from] ?? 0) < tree.count {
                    gen[e.to] = (gen[e.from] ?? 0) + 1
                    changed = true
                }
                if !changed { break }
            }
            var parentsOf: [CaseMapNodeID: [CaseMapNodeID]] = [:]
            for e in parentEdges where !(parentsOf[e.to] ?? []).contains(e.from) { parentsOf[e.to, default: []].append(e.from) }
            // A parent with no parents recorded sits one row above their nearest child (not up with the oldest generation),
            // unless a spouse holds them lower. Deterministic: the persons in identity order.
            func nearestChild(_ id: CaseMapNodeID) -> Int? { parentEdges.filter { $0.from == id }.compactMap { gen[$0.to] }.min() }
            for id in tree where (parentsOf[id] ?? []).isEmpty {
                guard let nearest = nearestChild(id), nearest - 1 > (gen[id] ?? 0) else { continue }
                let target = nearest - 1
                // Spouses move with them only when they too have no parents and every child of theirs stays below.
                let partners = spouses.filter { $0.0 == id || $0.1 == id }.map { $0.0 == id ? $0.1 : $0.0 }
                let movable = partners.allSatisfy { o in
                    gen[o] == target || ((parentsOf[o] ?? []).isEmpty && (nearestChild(o) ?? .max) > target)
                }
                guard movable else { continue }
                gen[id] = target
                for o in partners { gen[o] = target }
            }
            var spouseOf: [CaseMapNodeID: [CaseMapNodeID]] = [:]
            for (a, b) in spouses { spouseOf[a, default: []].append(b); spouseOf[b, default: []].append(a) }
            let rowGap = 70.0
            var rows: [Int: [CaseMapNodeID]] = [:]
            for id in tree { rows[gen[id] ?? 0, default: []].append(id) }
            var xOf: [CaseMapNodeID: Double] = [:]
            var rowWidths: [Int: Double] = [:]
            var ordered: [Int: [CaseMapNodeID]] = [:]
            for g in rows.keys.sorted() {
                // Under their parents (the mean of the parents' places in the rows above), then by name.
                func key(_ id: CaseMapNodeID) -> Double {
                    let xs = (parentsOf[id] ?? []).compactMap { xOf[$0] }
                    return xs.isEmpty ? .infinity : xs.reduce(0, +) / Double(xs.count)
                }
                func titleOrder(_ a: CaseMapNodeID, _ b: CaseMapNodeID) -> Bool {
                    let ta = p.node(a).map(titleKey) ?? "", tb = p.node(b).map(titleKey) ?? ""
                    return ta != tb ? ta < tb : a < b
                }
                func byKey(_ a: CaseMapNodeID, _ b: CaseMapNodeID) -> Bool {
                    let ka = key(a), kb = key(b)
                    return ka != kb ? ka < kb : titleOrder(a, b)
                }
                // Spouses side by side, without lines crossing (map weak spot 2026-12-12): a married couple used to be placed
                // where the first of them fell, pulling the other spouse across the first one's brothers and sisters, so the
                // spouse's own parent lines crossed theirs. Now each couple (the people of this row joined by marriage) is
                // one unit, placed at the mean of its members' parents; inside it each person sits towards their own parents.
                let inRow = Set(rows[g] ?? [])
                var unitOf: [CaseMapNodeID: Int] = [:]
                var units: [[CaseMapNodeID]] = []
                for id in (rows[g] ?? []).sorted(by: byKey) where unitOf[id] == nil {
                    var members: [CaseMapNodeID] = [], stack = [id]
                    unitOf[id] = units.count
                    while let m = stack.popLast() {
                        members.append(m)
                        for s in spouseOf[m] ?? [] where inRow.contains(s) && unitOf[s] == nil { unitOf[s] = units.count; stack.append(s) }
                    }
                    units.append(members.sorted(by: byKey))
                }
                func unitKey(_ u: [CaseMapNodeID]) -> Double {
                    let ks = u.map(key).filter(\.isFinite)
                    return ks.isEmpty ? .infinity : ks.reduce(0, +) / Double(ks.count)
                }
                let line = units.sorted { a, b in
                    let ka = unitKey(a), kb = unitKey(b)
                    return ka != kb ? ka < kb : byKey(a[0], b[0])
                }.flatMap { $0 }
                ordered[g] = line
                // Places measured from the row's middle, as the rows are drawn (each row is centred), so a child's place under
                // its parents compares like with like across rows of different widths.
                let width = Double(line.count) * W + Double(max(0, line.count - 1)) * gapX
                for (i, id) in line.enumerated() { xOf[id] = Double(i) * (W + gapX) + W / 2 - width / 2 }
                rowWidths[g] = Double(line.count) * W + Double(max(0, line.count - 1)) * gapX
            }
            // At least three cards wide, so the lane's title (with the GPS rule) is never cut by the lane beside it.
            let minW = 3 * W + 2 * gapX
            let treeW = max(minW, rowWidths.values.max() ?? 0)
            var bottom = 0.0
            if !tree.isEmpty {
                let gens = ordered.keys.sorted()
                for (r, g) in gens.enumerated() {
                    let line = ordered[g] ?? []
                    let x0 = (treeW - (rowWidths[g] ?? 0)) / 2
                    for (i, id) in line.enumerated() {
                        put(id, CaseMapPoint(x: x0 + W / 2 + Double(i) * (W + gapX), y: H / 2 + Double(r) * (H + rowGap)))
                    }
                }
                let treeBottom = Double(gens.count) * H + Double(max(0, gens.count - 1)) * rowGap
                lane("lane:family", String(localized: "map.lane.family", defaultValue: "Family tree — ", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout.") + familyRule, x0: 0, y0: 0, w: treeW, h: treeBottom, members: gens.flatMap { ordered[$0] ?? [] })
                bottom = treeBottom
                // Recorded alternatives: more than two parents for one child — a red ✕ above the child, never a choice.
                for child in tree where (parentsOf[child]?.count ?? 0) > 2 {
                    badges[child] = "Parents conflict — both shown"
                    if let c = points[child] { conflicts.append((CaseMapPoint(x: c.x, y: c.y - H / 2 - 24), child)) }
                }
                for id in tree where badges[id] == nil && unsourced.contains(id) { badges[id] = "No source cited" }
            } else {
                slots.append(Slot(rect: CaseMapRect(minX: 0, minY: 0, maxX: minW, maxY: H),
                                  text: "No family lines yet — drag from a person’s ○ to another person and choose “parent of” or “married to”, with the record that says so."))
                lane("lane:family", String(localized: "map.lane.family", defaultValue: "Family tree — ", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout.") + familyRule, x0: 0, y0: 0, w: minW, h: H, members: [])
                bottom = H
            }
            var width = treeW
            // People of the case not in the tree yet, under it.
            let waiting = peopleOrder(ids.filter { [.person, .organisation].contains(kind($0) ?? .note) && !treeSet.contains($0) })
            let waitingSet = Set(waiting)
            if !waiting.isEmpty {
                let y0 = bottom + laneGap + titleH
                let fit = max(1, Int((width + gapX) / (W + gapX)))
                let sz = grid(waiting, cols: max(min(fit, waiting.count), Self.columns(waiting.count)), x0: 0, y0: y0)
                lane("lane:notInTree", String(localized: "map.lane.notInTree", defaultValue: "People not in the tree yet", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: 0, y0: y0, w: sz.w, h: sz.h, members: waiting)
                bottom = y0 + sz.h
                width = max(width, sz.w)
            }
            // The records the relationships rest on (certificates, registers, censuses), and everything else, on the right.
            let others = ids.filter { $0.kind != .caseFile && !treeSet.contains($0) && !waitingSet.contains($0) }
            if !others.isEmpty {
                let issueSet = Set(issues)
                let docKinds: Set<CaseMapNodeKind> = [.evidence, .statement, .finding, .contradiction, .note]
                let datedKinds: Set<CaseMapNodeKind> = [.event, .money, .approval]
                let list = issues.filter { others.contains($0) }
                    + docsOrder(others.filter { !issueSet.contains($0) && docKinds.contains(kind($0) ?? .group) })
                    + byDateTitle(others.filter { datedKinds.contains(kind($0) ?? .group) }, p)
                    + byTitle(others.filter { !issueSet.contains($0) && !docKinds.contains(kind($0) ?? .group) && !datedKinds.contains(kind($0) ?? .group) }, p)
                let x0 = width + laneGap + 2 * pad
                let sz = grid(list, cols: Self.columns(list.count, max: 2), x0: x0, y0: 0)
                lane("lane:records", String(localized: "map.lane.records", defaultValue: "Records and sources", table: "Shell", bundle: L10n.bundle, comment: "Case map: the title of a lane in a story layout."), x0: x0, y0: 0, w: sz.w, h: sz.h, members: list)
                width = x0 + sz.w
                bottom = max(bottom, sz.h)
            }
            var top = Builder(p: p, ids: ids, timeZone: timeZone)
            let band = top.topBand(minX: 0, maxX: max(W, width), y: 0, issuesToo: false)
            let shift = top.points.isEmpty ? 0 : band + laneGap + titleH
            if shift > 0 {
                move(by: shift)
                conflicts = conflicts.map { (CaseMapPoint(x: $0.at.x, y: $0.at.y + shift), $0.item) }
            }
            for id in top.order { if let c = top.points[id] { put(id, c) } }
            spine = makeSpine(minX: 0, maxX: max(W, width), y: bottom + shift + laneGap + 20)
        }
    }
}
