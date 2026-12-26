//
//  CaseMapStyle.swift
//  Kalsmritikosh
//
//  Map story P1 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.1): the map's visual grammar, PURE and testable. Each kind of item
//  has a colour, a shape, an SF Symbol and an emoji alternative; each kind of line has a colour, a width class, a dash, an
//  arrowhead, a marker and a plain verb. Colours are token names here; UI/CaseMapPalette.swift turns them into adaptive
//  colours. Colour is never the only signal: the shape, the icon and the words repeat the kind.
//
//  Line width (MAP-11, owner decision 2026-12-09): the width class comes from the link TYPE only — never from certainty,
//  review or guilt. The one exception the owner chose: a money line is thicker for a bigger payment (capped), within one
//  currency, and the exact amount is always written on the line too.
//

import Foundation

/// A colour by name (resolved to an adaptive system colour in the view).
public nonisolated enum CaseMapColorToken: String, Sendable, CaseIterable {
    case indigo, teal, orange, gray, cyan, yellow, red, blue, green, brown, mint, purple, secondary, violet
}

/// The outline a card is drawn with.
public nonisolated enum CaseMapNodeShape: String, Sendable, CaseIterable {
    /// The case's own question: a wide card with a heavier border (the story's title card).
    case titleCard
    case card
    /// A person: rounded ends (the "circle" of an association chart).
    case capsule
    /// An organisation: square corners (the "box" of an association chart).
    case box
    /// An event: a date tab on top.
    case dateTab
    /// Evidence: a folded corner.
    case foldedCorner
    /// A contradiction: a notched corner and a ✕ badge.
    case notched
    /// Work: a status bar on the left edge.
    case statusBar
    /// An approval: a small card.
    case smallCard
}

public nonisolated struct CaseMapNodeStyle: Sendable, Equatable {
    public let color: CaseMapColorToken
    public let shape: CaseMapNodeShape
    public let symbol: String
    public let emoji: String
    /// A dashed outline: a working idea (hypothesis), a note, a group, or a name only found in the documents.
    public let dashed: Bool
    /// Drawn faded: a name found in the documents that is not a person of this case.
    public let faded: Bool
}

public nonisolated enum CaseMapArrowhead: String, Sendable { case none, filled, open }
public nonisolated enum CaseMapMidMarker: String, Sendable { case none, cross, check, sparkle }

/// MAP-11: widths by link type only (hairline 0.75, regular 1.5, heavy 3.0 — money); the selection adds 1.5.
public nonisolated enum CaseMapWidthClass: String, Sendable, CaseIterable {
    case hairline, regular, heavy
    public var width: Double {
        switch self {
        case .hairline: return 0.75
        case .regular: return 1.5
        case .heavy: return 3.0
        }
    }
}

public nonisolated struct CaseMapLinkStyle: Sendable, Equatable {
    public let color: CaseMapColorToken
    public let width: CaseMapWidthClass
    public let stroke: CaseMapLinkType.Stroke
    public let arrowhead: CaseMapArrowhead
    public let marker: CaseMapMidMarker
    /// The plain verb written on the line ("supports", "paid", "approved").
    public let verb: String
    /// Drawn only while one of its ends is hovered or selected (structure, not story).
    public let quiet: Bool
}

/// Symbols or emoji on the map (Settings ▸ Your work ▸ Pictures on the map). VoiceOver always reads the kind's words.
public nonisolated enum CaseMapPictureStyle: String, Sendable, CaseIterable, Identifiable {
    case symbols, emoji
    public var id: String { rawValue }
    public var label: String { self == .symbols ? "Symbols" : "Emoji" }
    /// The preference key (owner decision 2026-12-09: Apple symbols by default).
    public static let key = "caseMap.pictureStyle"
    public static func stored(_ d: UserDefaults) -> CaseMapPictureStyle { d.string(forKey: key).flatMap(Self.init(rawValue:)) ?? .symbols }
}

public nonisolated enum CaseMapStyle {

    // MARK: Items

    /// The style of a map item (its record decides the case card, an account and a found name).
    public static func node(_ n: CaseMapNode, lawyer: Bool = false) -> CaseMapNodeStyle {
        let isCase = n.id.kind == .caseFile
        let found = CaseMapStoryRules.isFoundName(n.id)
        let base = node(kind: n.kind, isCase: isCase, lawyer: lawyer, account: n.id.kind == .moneyAccount, workOpen: n.workOpen, blocked: n.workBlocked)
        guard found else { return base }
        return CaseMapNodeStyle(color: base.color, shape: base.shape, symbol: base.symbol, emoji: base.emoji, dashed: true, faded: true)
    }

    public static func node(kind: CaseMapNodeKind, isCase: Bool = false, lawyer: Bool = false, account: Bool = false,
                            workOpen: Bool? = nil, blocked: Bool = false) -> CaseMapNodeStyle {
        func s(_ c: CaseMapColorToken, _ sh: CaseMapNodeShape, _ sym: String, _ e: String, dashed: Bool = false) -> CaseMapNodeStyle {
            CaseMapNodeStyle(color: c, shape: sh, symbol: sym, emoji: e, dashed: dashed, faded: false)
        }
        switch kind {
        case .question: return isCase ? s(.indigo, .titleCard, "questionmark.circle.fill", "❓") : s(.indigo, .card, kind.symbol, lawyer ? "⚖️" : "❓")
        case .person: return s(.teal, .capsule, kind.symbol, "👤")
        case .organisation: return s(.teal, .box, kind.symbol, "🏢")
        case .event: return s(.orange, .dateTab, kind.symbol, "📅")
        case .evidence: return s(.gray, .foldedCorner, kind.symbol, "📄")
        case .statement: return s(.cyan, .card, kind.symbol, "💬")
        case .hypothesis: return s(.yellow, .card, kind.symbol, "💡", dashed: true)
        case .contradiction: return s(.red, .notched, kind.symbol, "⚠️")
        case .action: return s(.blue, .statusBar, kind.symbol, blocked ? "⛔" : (workOpen == false ? "✅" : "🕒"))
        case .finding: return s(.green, .card, kind.symbol, "🏁")
        case .note: return s(.brown, .card, kind.symbol, "📝", dashed: true)
        case .money: return account ? s(.mint, .card, "building.columns", "🏦") : s(.mint, .card, kind.symbol, "💸")
        case .approval: return s(.purple, .smallCard, kind.symbol, "✍️")
        case .group: return s(.secondary, .card, kind.symbol, "🗂️", dashed: true)
        }
    }

    /// Map story P6 — the short word on a card beside its picture (the kind's full name is in the hover card, the list and
    /// VoiceOver): "Person", not "Person or organisation", so it is never cut short.
    public static func shortWord(_ k: CaseMapNodeKind, account: Bool = false) -> String {
        switch k {
        case .question: return String(localized: "map.short.question", defaultValue: "Question", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .person: return String(localized: "map.short.person", defaultValue: "Person", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .organisation: return String(localized: "map.short.organisation", defaultValue: "Organisation", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .event: return String(localized: "map.short.event", defaultValue: "Event", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .evidence: return String(localized: "map.short.evidence", defaultValue: "Document", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .statement: return String(localized: "map.short.statement", defaultValue: "Statement", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .hypothesis: return String(localized: "map.short.hypothesis", defaultValue: "Lead", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .contradiction: return String(localized: "map.short.contradiction", defaultValue: "Contradiction", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .action: return String(localized: "map.short.action", defaultValue: "Task", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .finding: return String(localized: "map.short.finding", defaultValue: "Finding", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .note: return String(localized: "map.short.note", defaultValue: "Note", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .group: return String(localized: "map.short.group", defaultValue: "Group", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .money: return account ? String(localized: "map.short.account", defaultValue: "Account", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.") : String(localized: "map.short.money", defaultValue: "Money", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        case .approval: return String(localized: "map.short.approval", defaultValue: "Approval", table: "Shell", bundle: L10n.bundle, comment: "Case map: the short kind word on a card.")
        }
    }

    /// The card's kind word: the profession's own word when it has one that fits ("Issue" for a lawyer), else the short word.
    public static func cardWord(_ n: CaseMapNode, professionWord: String) -> String {
        // CS3: the profession's own card words are English (CaseMapPersonaLabels); in another interface language the card
        // shows the translated short word of the kind (the profession's words there are CS3 part B).
        guard (L10n.overrideLanguage ?? InterfaceLanguage.running) == .en else { return shortWord(n.kind, account: n.id.kind == .moneyAccount) }
        let own = professionWord.replacingOccurrences(of: " or report item", with: "")
        if own != n.kind.label, !own.isEmpty, own.count <= 14 { return own }
        return shortWord(n.kind, account: n.id.kind == .moneyAccount)
    }

    // MARK: Lines

    /// Map story P4 — what a person's own link with no passage says about itself (drawn with the note's dotted line).
    public static let ownJudgementText = "Your link — no source cited"

    /// A person's own link with no passage cited ("None — my own judgement"): never documentary support, drawn dotted.
    public static func isOwnJudgement(_ l: CaseMapLink) -> Bool {
        guard case .investigator = l.assertedBy, l.origins.first?.kind == .investigatorLink else { return false }
        return l.sources.isEmpty
    }

    /// Map story P5 — an AI suggestion still waiting for the person (drawn violet and dashed, with a sparkle).
    public static func isSuggestion(_ l: CaseMapLink) -> Bool { CaseMapMotionPlan.isSuggestion(l) }

    /// The style of a line. A contradiction's sides (contradiction → document) are red and dotted with a ✕. A person's own link
    /// without a source is dotted (the note's line); an AI suggestion keeps its type's arrowhead, in violet and dashed.
    public static func link(_ l: CaseMapLink) -> CaseMapLinkStyle {
        if l.type == .derivedFrom, l.from.kind == .contradiction {
            return CaseMapLinkStyle(color: .red, width: .regular, stroke: .dotted, arrowhead: .none, marker: .cross, verb: "side of a contradiction", quiet: false)
        }
        var st = link(type: l.type)
        if let v = l.verb, !v.isEmpty {
            st = CaseMapLinkStyle(color: st.color, width: st.width, stroke: st.stroke, arrowhead: st.arrowhead, marker: st.marker, verb: v, quiet: st.quiet)
        }
        if isSuggestion(l) {
            st = CaseMapLinkStyle(color: .violet, width: st.width, stroke: .dashed, arrowhead: st.arrowhead, marker: .sparkle,
                                  verb: st.verb + " (suggested)", quiet: false)
        } else if isOwnJudgement(l) {
            st = CaseMapLinkStyle(color: st.color, width: st.width, stroke: .dotted, arrowhead: st.arrowhead, marker: st.marker, verb: st.verb, quiet: st.quiet)
        }
        return st
    }

    /// The dash a line is drawn with (its style's stroke: solid, dashed or dotted).
    public static func dash(_ l: CaseMapLink) -> [Double] {
        switch link(l).stroke {
        case .solid: return []
        case .dashed: return [8, 5]
        case .dotted: return [2, 4]
        }
    }

    public static func link(type t: CaseMapLinkType) -> CaseMapLinkStyle {
        func s(_ c: CaseMapColorToken, _ w: CaseMapWidthClass, _ a: CaseMapArrowhead, _ verb: String, marker: CaseMapMidMarker = .none, quiet: Bool = false) -> CaseMapLinkStyle {
            CaseMapLinkStyle(color: c, width: w, stroke: t.stroke, arrowhead: t.directed ? a : .none, marker: marker, verb: verb, quiet: quiet)
        }
        switch t {
        case .supports: return s(.green, .regular, .filled, "supports")
        case .challenges: return s(.red, .regular, .filled, "challenges", marker: .cross)
        case .qualifies: return s(.orange, .regular, .filled, "qualifies")
        case .relevanceUnassessed: return s(.gray, .hairline, .open, "linked, not assessed")
        case .mentions: return s(.gray, .hairline, .open, "mentions")
        case .attributedTo: return s(.cyan, .regular, .filled, "said by")
        case .derivedFrom: return s(.gray, .hairline, .open, "read from")
        case .supersedes: return s(.brown, .regular, .filled, "replaces")
        case .selectedForReport: return s(.green, .regular, .filled, "in the report for")
        case .occurredBefore: return s(.orange, .hairline, .open, "before")
        case .occurredAfter: return s(.orange, .hairline, .open, "after")
        case .possibleSamePerson: return s(.teal, .regular, .none, "same person?")
        case .samePersonDecided: return s(.teal, .regular, .none, "same person (decided)")
        case .dependsOn: return s(.blue, .hairline, .open, "waits for")
        case .requestsEvidenceFor: return s(.blue, .hairline, .open, "work for")
        case .receivedInResponseTo: return s(.blue, .regular, .filled, "received for")
        case .placedIn: return s(.secondary, .hairline, .none, "placed here", quiet: true)
        case .moneyFrom: return s(.mint, .heavy, .filled, "paid by")
        case .moneyTo: return s(.mint, .heavy, .filled, "paid to")
        case .accountRelation: return s(.mint, .regular, .filled, "held by")
        case .partOfCase: return s(.secondary, .hairline, .none, "belongs to", quiet: true)
        case .approved: return s(.purple, .regular, .filled, "approved", marker: .check)
        case .involvedIn: return s(.orange, .regular, .open, "named in")
        case .communicated: return s(.cyan, .regular, .open, "emailed")
        case .relatedAs: return s(.teal, .hairline, .filled, "related")
        case .memberOf: return s(.teal, .regular, .none, "works for (as recorded)")
        case .parentOf: return s(.indigo, .regular, .filled, "parent of")
        case .spouseOf: return s(.indigo, .regular, .none, "married to")
        }
    }

    /// Whether a line is a money line (its width shows the amount, its label the amount and day).
    public static func isMoney(_ t: CaseMapLinkType) -> Bool { t == .moneyFrom || t == .moneyTo }

    /// Owner decision 2026-12-09 — a money line's width: the type's heavy width for the smallest payment, growing with the
    /// square root of the amount relative to the largest payment IN THE SAME CURRENCY on the map, capped. Monotonic in the
    /// amount; never compared across currencies.
    public static let moneyMinWidth = 2.0
    public static let moneyMaxWidth = 9.0
    public static func moneyWidth(amount: Decimal, largest: Decimal) -> Double {
        let a = max(0, NSDecimalNumber(decimal: amount).doubleValue)
        let m = max(a, NSDecimalNumber(decimal: largest).doubleValue)
        guard m > 0 else { return moneyMinWidth }
        let w = moneyMinWidth + (moneyMaxWidth - moneyMinWidth) * (a / m).squareRoot()
        return min(moneyMaxWidth, max(moneyMinWidth, w))
    }

    /// The largest amount per currency among the money items of a projection (for `moneyWidth`).
    public static func largestAmounts(_ p: CaseMapProjection) -> [String: Decimal] {
        var out: [String: Decimal] = [:]
        for n in p.nodes { if let m = n.money { out[m.currency] = max(out[m.currency] ?? 0, m.amount) } }
        return out
    }

    /// The money item a money or approval line carries (its amount and day are written on the line).
    public static func moneyNode(of l: CaseMapLink, in p: CaseMapProjection) -> CaseMapNode? {
        guard isMoney(l.type) || l.type == .approved else { return nil }
        if let n = p.node(l.from), n.money != nil { return n }
        if let n = p.node(l.to), n.money != nil { return n }
        return nil
    }

    /// The words written on a line: the amount and day on money, "emailed · 3", "side A", or the verb.
    public static func label(_ l: CaseMapLink, in p: CaseMapProjection) -> String {
        if let n = moneyNode(of: l, in: p), let m = n.money, isMoney(l.type) {
            let day = n.dateLabel
            return [m.display, day].compactMap { $0 }.joined(separator: " · ")
        }
        if l.type == .derivedFrom, l.from.kind == .contradiction, l.status.kind == .recorded, l.status.text.hasPrefix("Side ") {
            return l.status.text.lowercased()
        }
        return link(l).verb
    }

    /// The width a line is drawn with: its type's class, money by amount (owner decision), wider when selected.
    public static func width(_ l: CaseMapLink, in p: CaseMapProjection, largest: [String: Decimal], selected: Bool) -> Double {
        var w = link(l).width.width
        if isMoney(l.type), let m = moneyNode(of: l, in: p)?.money { w = moneyWidth(amount: m.amount, largest: largest[m.currency] ?? m.amount) }
        return w + (selected ? 1.5 : 0)
    }
}
