//
//  CaseMapStyleTests.swift
//  KalsmritikoshTests
//
//  Map story P1 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.1): every kind of item and line has a style, a symbol, a verb and an
//  emoji; colour is never the only difference; width comes from the type only (money: by amount, monotonic and capped —
//  owner decision 2026-12-09); every colour is at least 3:1 against its card in light and dark (CaseMapPalette).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Map story P1 — visual grammar and palette")
struct CaseMapStyleTests {

    @Test("Every item kind has a colour, shape, symbol and emoji; kinds differ by shape or symbol, never by colour alone")
    func nodeStyles() {
        var seen: [String: CaseMapNodeKind] = [:]
        for k in CaseMapNodeKind.allCases {
            let s = CaseMapStyle.node(kind: k)
            #expect(!s.symbol.isEmpty && !s.emoji.isEmpty, "\(k)")
            let key = "\(s.shape.rawValue)|\(s.symbol)"
            #expect(seen[key] == nil, "\(k) looks the same as \(String(describing: seen[key])) apart from colour")
            seen[key] = k
        }
        #expect(Set(CaseMapNodeKind.allCases.map(\.symbol)).count == CaseMapNodeKind.allCases.count, "every kind has its own icon")
        #expect(CaseMapStyle.node(kind: .question, isCase: true).shape == .titleCard)
        #expect(CaseMapStyle.node(kind: .person).shape == .capsule && CaseMapStyle.node(kind: .organisation).shape == .box)
        #expect(CaseMapStyle.node(kind: .question, lawyer: true).emoji == "⚖️")
        #expect(CaseMapStyle.node(kind: .money, account: true).symbol == "building.columns")
        #expect(CaseMapStyle.node(kind: .action, blocked: true).emoji == "⛔" && CaseMapStyle.node(kind: .action, workOpen: false).emoji == "✅")
        #expect(CaseMapPictureStyle.stored(UserDefaults(suiteName: "map-style-\(UUID().uuidString)") ?? .standard) == .symbols, "symbols by default")
    }

    @Test("Every line type has a colour, a width class, an arrowhead only when directed, and a plain verb; ✕ on challenges, ✓ on approvals")
    func linkStyles() {
        for t in CaseMapLinkType.allCases {
            let s = CaseMapStyle.link(type: t)
            #expect(!s.verb.isEmpty, "\(t)")
            #expect(s.stroke == t.stroke, "\(t): the dash comes from the type")
            if !t.directed { #expect(s.arrowhead == .none, "\(t)") }
            #expect(!HelpRegistry.caseMapLinkHelp(t).isEmpty)
        }
        #expect(CaseMapStyle.link(type: .challenges).marker == .cross && CaseMapStyle.link(type: .challenges).color == .red)
        #expect(CaseMapStyle.link(type: .approved).marker == .check && CaseMapStyle.link(type: .approved).color == .purple)
        #expect(CaseMapStyle.link(type: .supports).arrowhead == .filled && CaseMapStyle.link(type: .supports).color == .green)
        #expect(CaseMapStyle.link(type: .communicated).color == .cyan && CaseMapStyle.link(type: .communicated).stroke == .dotted)
        #expect(CaseMapStyle.link(type: .partOfCase).quiet && CaseMapStyle.link(type: .partOfCase).width == .hairline)
        #expect(!CaseMapLinkType.allCases.contains { $0.rawValue.lowercased().contains("cause") }, "no causation type")
        // Map story P4 (v229) widened the link table: approvals, emails, memberships, relationships and "named in" may be drawn by
        // hand; an item's place in the case stays the records' own structure.
        for t in [CaseMapLinkType.approved, .involvedIn, .communicated, .relatedAs, .memberOf] { #expect(t.drawable) }
        #expect(!CaseMapLinkType.partOfCase.drawable)
    }

    @Test("MAP-11: width by type only, never certainty; money by amount — monotonic, capped, per currency")
    func widths() {
        let c = UUID()
        let a = CaseMapNodeID(caseID: c, kind: .journal, recordID: "a"), b = CaseMapNodeID(caseID: c, kind: .journal, recordID: "b")
        func link(_ t: CaseMapLinkType, _ certainty: CaseMapCertainty) -> CaseMapLink {
            var l = CaseMapLink(id: CaseMapLink.makeID(type: t, from: a, to: b, origins: [CaseMapOrigin(.rule, "x")]), caseID: c, from: a, to: b, type: t,
                                origins: [CaseMapOrigin(.rule, "x")], sources: [], assertedBy: .rule("t"), review: .notApplicable, status: .recorded("r"), basis: "b")
            l.certainty = certainty
            return l
        }
        #expect(CaseMapVisual.lineWidth(link(.supports, .statedBySource), selected: false) == CaseMapVisual.lineWidth(link(.supports, .doubtful), selected: false))
        #expect(CaseMapVisual.lineWidth(link(.supports, .notStated), selected: true) > CaseMapVisual.lineWidth(link(.supports, .notStated), selected: false))
        var last = 0.0
        for amount in [0, 1, 1_000, 10_000, 100_000, 450_000, 1_000_000] as [Decimal] {
            let w = CaseMapStyle.moneyWidth(amount: amount, largest: 1_000_000)
            #expect(w >= last && w >= CaseMapStyle.moneyMinWidth && w <= CaseMapStyle.moneyMaxWidth, "\(amount): \(w)")
            last = w
        }
        #expect(CaseMapStyle.moneyWidth(amount: 1_000_000, largest: 1_000_000) == CaseMapStyle.moneyMaxWidth)
        #expect(CaseMapStyle.moneyWidth(amount: 9_000_000, largest: 1_000_000) == CaseMapStyle.moneyMaxWidth, "capped")
        #expect(CaseMapStyle.moneyWidth(amount: 5, largest: 0) == CaseMapStyle.moneyWidth(amount: 5, largest: 5))
    }

    @Test("Every colour is at least 3:1 against its own card in light and dark")
    func paletteContrast() {
        for t in CaseMapColorToken.allCases {
            for dark in [false, true] {
                let ratio = CaseMapPalette.contrast(CaseMapPalette.rgb(t, dark: dark), CaseMapPalette.fill(t, dark: dark))
                #expect(ratio >= 3, "\(t) \(dark ? "dark" : "light"): \(ratio)")
                // Lines are drawn over the window background too.
                #expect(CaseMapPalette.contrast(CaseMapPalette.rgb(t, dark: dark), dark ? CaseMapPalette.darkBackground : CaseMapPalette.lightBackground) >= 3)
            }
        }
    }
}
