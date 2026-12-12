//
//  CaseMapHoverCardTests.swift
//  KalsmritikoshTests
//
//  Map story P3 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.5): the hover card's lines for every kind of item and line — the
//  kind in plain words, a summary, the sources with document name and page, state and review, who recorded it and when;
//  "Hint" on a rule line, "not a decision" on an AI line; no emoji in the words (they are VoiceOver's too); the canvas
//  wires hover, Escape, Space and the arrow keys, and gives VoiceOver the same lines.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Map story P3 — hover cards", .serialized)
struct CaseMapHoverCardTests {

    /// Any emoji the map can draw, or any character shown as an emoji by default.
    static func hasEmoji(_ s: String) -> Bool {
        let mapEmoji = CaseMapNodeKind.allCases.flatMap { k in [false, true].map { CaseMapStyle.node(kind: k, lawyer: $0).emoji } }
        return mapEmoji.contains { s.contains($0) } || s.unicodeScalars.contains { $0.properties.isEmojiPresentation }
    }

    @Test("Every item and line in a real case has a card: kind, state, review, sources, who and when; plain words, no emoji")
    func everyCard() async throws {
        let rig = try await CaseMapRig.make()
        let p = try #require(await caseMapLoad(rig.f).projection)
        #expect(!p.nodes.isEmpty && !p.links.isEmpty)
        for n in p.nodes {
            let card = CaseMapHoverCard.node(n, in: p)
            for title in ["Kind", "State", "Review", "Sources", "Recorded"] { #expect(card.line(title) != nil, "\(n.kind) \(title)") }
            #expect(card.heading.hasPrefix(n.kind.label + ": "))
            #expect(!Self.hasEmoji(card.text), "\(card.text)")
            #expect(LovableProgramTests.l8Matches(LovableProgramTests.l8Jargon, card.text, options: .caseInsensitive).isEmpty, "\(card.text)")
        }
        for l in p.links {
            let card = CaseMapHoverCard.link(l, in: p)
            for title in ["Kind", "Why", "Sources", "Comes from", "Asserted", "State", "Review", "Certainty"] { #expect(card.line(title) != nil, "\(l.type) \(title)") }
            #expect(!Self.hasEmoji(card.text))
            switch l.assertedBy {
            case .rule: #expect(card.line("Asserted")?.contains(AIFindingLabels.hint) == true && card.hint.contains("hint"))
            case .model: #expect(card.line("Asserted")?.contains("not a decision") == true)
            case .investigator: #expect(card.line("Asserted")?.hasPrefix("Recorded by") == true)
            }
        }
    }

    @Test("A source names its document and its page; a passage with no page says so; more than two sources say how many more")
    func sourcesWithPages() {
        let block = UUID(), other = UUID()
        let s = CaseMapSourceRef(sourceVersionID: UUID(), objectID: UUID(), blockID: block, documentName: "board-minutes.pdf", quote: "Vikram Rao approved the second payment")
        #expect(CaseMapHoverCard.sourceLine(s, places: [block: "p. 4"]) == "board-minutes.pdf, p. 4 — “Vikram Rao approved the second payment”")
        let unpaged = CaseMapSourceRef(sourceVersionID: nil, objectID: nil, blockID: other, documentName: nil, quote: nil)
        #expect(CaseMapHoverCard.sourceLine(unpaged, places: [:]) == "A document of this case, page not recorded")
        let many = CaseMapHoverCard.sourcesText([s, s, s, s], places: [block: "p. 4"])
        #expect(many.hasPrefix("4 — ") && many.hasSuffix("+2 more"))
        #expect(CaseMapHoverCard.sourcesText([], places: [:]) == "None recorded")
    }

    @Test("A name found in the documents says so and how to add it; the case word follows the profession")
    func foundNameCard() {
        let c = UUID()
        let n = CaseMapNode(id: CaseMapNodeID(caseID: c, kind: .ledgerEntity, id: UUID()), revision: nil, kind: .person, title: "Carla Ruiz",
                            wording: "Named in 2 document(s) of this case, 3 time(s).", status: CaseMapStatus(.unassessed, CaseMapStoryRules.foundText),
                            review: .pendingReview, sources: [], author: .rule("names read from the documents"), recordedAt: nil, eventDate: nil,
                            history: [], changedSourceWarning: nil, isDocumentary: false)
        let p = CaseMapProjection(caseID: c, title: "t", stage: .intake, isClosed: false, question: nil, nodes: [n], links: [], groups: [], parts: [:],
                                  danglingLinks: 0, withdrawnLinks: 0)
        let card = CaseMapHoverCard.node(n, in: p, caseWord: "matter")
        #expect(card.heading == "Name found in the documents: Carla Ruiz")
        #expect(card.hint.contains("add it to this matter") && card.hint.contains("never added on its own"))
        #expect(card.line("Marks")?.contains("needs review") == true)
    }

    @Test("The canvas wires the card: hover with a dwell, Escape, Space for Quick look, arrow keys, VoiceOver custom content, Reduce Transparency")
    func canvasWiring() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let canvas = try String(contentsOf: root.appendingPathComponent("Kalsmritikosh/UI/CaseMapCanvas.swift"), encoding: .utf8)
        for needle in [".onContinuousHover(coordinateSpace: .local)", "Task.sleep(for: .milliseconds(300))", ".onKeyPress(.escape)", ".onKeyPress(.space)",
                       ".onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow])", "CaseMapCardContent(card:", "accessibilityCustomContent(Text(line.title), Text(line.text))",
                       "opaque: reduceTransparency", "CaseMapMotion.animation(reduceMotion: reduceMotion)", "CaseMapEdgeGeometry.arrowhead(", "dim ? 0.35"] {
            #expect(canvas.contains(needle), "\(needle)")
        }
        // The old arrowhead (30 units from the centre, under the card) is gone.
        #expect(!canvas.contains("cos(angle) * 30 * vp.scale"))
    }

    @Test("The found-names note is one whole sentence per case noun, in every language — never “this case” pasted into another sentence")
    @MainActor func foundNamesSentencePerNoun() {
        // English: the profession's word, singular and plural, all drawn or some counted.
        #expect(L10n.withLanguage(.en) { CaseMapCanvas.foundNamesLine(total: 1, drawn: 1, caseWord: "matter") }
                == "1 name in the documents is not a person of this matter — drawn faded; select it to add it.")
        #expect(L10n.withLanguage(.en) { CaseMapCanvas.foundNamesLine(total: 14, drawn: 12, caseWord: "file") }
                == "14 names in the documents are not people of my file — the 12 named most often are drawn faded (select one to add it); the other 2 are counted, not drawn.")
        // GUI walk 2026-12-12: German read "keine Person von dieser Fall", Hindi "यह केस का".
        let de = L10n.withLanguage(.de) { CaseMapCanvas.foundNamesLine(total: 1, drawn: 1, caseWord: "case") }
        #expect(de.contains("keine Person dieses Falls") && !de.contains("von dieser"), "\(de)")
        let hi = L10n.withLanguage(.hi) { CaseMapCanvas.foundNamesLine(total: 3, drawn: 3, caseWord: "case") }
        #expect(hi.contains("इस केस के") && !hi.contains("यह केस"), "\(hi)")
        #expect(L10n.withLanguage(.de) { CaseMapCanvas.foundNamesLine(total: 14, drawn: 12, caseWord: "matter") }.contains("dieses Mandats"))
        // Every noun has its own sentence in every language: translated, with its numbers, never the English.
        for lang in AppLanguage.allCases where lang != .en {
            for noun in CaseNoun.allCases {
                let one = L10n.withLanguage(lang) { noun.foundNames(total: 5) }
                let capped = L10n.withLanguage(lang) { noun.foundNamesCapped(total: 14, drawn: 12, counted: 2) }
                let english = L10n.withLanguage(.en) { noun.foundNames(total: 5) }
                #expect(one != english && one.contains("5"), "\(lang.rawValue) \(noun.rawValue): \(one)")
                #expect(capped.contains("14") && capped.contains("12") && capped.contains("2") && !capped.contains("names in the documents"), "\(lang.rawValue) \(noun.rawValue)")
            }
        }
    }

    /// GUI walk 2026-12-12 remaining 1: the map story's recorded sentences that name the case. Recorded in English with
    /// "this case" (the record never changes); on screen one whole sentence per case noun in the interface language.
    static let namedRecords: [String] = [
        CaseMapStoryRules.belongsText,
        CaseMapStoryRules.foundText,
        "A1 — the invoices were altered is recorded in this case's file. Belonging to the case says nothing about whether it is true.",
        "Recorded in this case's file as a hypothesis. A working idea, not a finding.",
        "Recorded in this case's file as a lead. A working idea, not a finding.",
        "Work of this case; no question is named for it yet.",
        "An approval recorded in this case (payment: GBP 4,000 to Acme Ltd).",
        "An approval recorded in this case (decision: Close the Leeds office).",
        "Same name only — not evidence that the approver is this case person",
        "The approver is named “Vikram Rao”, the same name as this case person. A name alone does not make them the same person.",
        "The document names “Asha Rao”, “A. Rao” 3 time(s); this case person is linked to that name. Being named is not evidence of anything else.",
        "4 message(s) in this case from one to the other (From to To or Cc). Blind copies are never shown.",
        "Named in 2 document(s) of this case, 3 time(s). A person of this case has the same name; a name alone does not make them the same person.",
        "The document names “Carla Ruiz” 1 time(s). Not a person of this case.",
        "The document states that one paid the other (2 time(s)). What a document states is not checked here.",
    ]

    @Test("The map story's sentences that name the case: one whole sentence per case noun in German, Hindi and Chinese; the record keeps its English; names stay as recorded")
    func storySentencesPerCaseNoun() throws {
        // The rules still write these words (a drift here would leave a sentence unrecognised, so English on screen).
        let rules = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Kalsmritikosh/Investigate/CaseFile/CaseMapStoryRules.swift"), encoding: .utf8)
        for fragment in ["is recorded in this case's file. Belonging to the case says nothing about whether it is true.",
                         "Recorded in this case's file as a \\(", "Work of this case; no question is named for it yet.", "An approval recorded in this case (",
                         "Same name only — not evidence that the approver is this case person", "the same name as this case person. A name alone",
                         "time(s); this case person is linked to that name.", "message(s) in this case from one to the other (From to To or Cc).",
                         "Named in \\(docs) document(s) of this case, \\(ms.count) time(s).", "A person of this case has the same name;",
                         "time(s). Not a person of this case.", "The document states that one \\(g.verb) the other (\\(rows.count) time(s))."] {
            #expect(rules.contains(fragment), "\(fragment)")
        }
        // English: the record's words in the profession's word (as CaseMapHoverCard.worded gave), counts with real plurals.
        let en = L10n.withLanguage(.en) { CaseMapStoredText.display(CaseMapStoryRules.belongsText, caseWord: "matter") }
        #expect(en == "Belongs to this matter — from the case file")
        #expect(L10n.withLanguage(.en) { CaseMapStoredText.display(CaseMapStoryRules.belongsText) } == CaseMapStoryRules.belongsText)
        #expect(L10n.withLanguage(.en) { CaseMapStoredText.display(Self.namedRecords[12], caseWord: "file") }
                == "Named in 2 documents of my file. Named 3 times in all. A person of my file has the same name; a name alone does not make them the same person.")
        #expect(L10n.withLanguage(.en) { CaseMapStoredText.display(Self.namedRecords[13]) } == "Named 1 time in the document, as “Carla Ruiz”. Not a person of this case.")
        // German, Hindi, Chinese: every sentence for every noun is translated; names and quotations stay as recorded.
        for lang in [AppLanguage.de, .hi, .zhHans] {
            for noun in CaseNoun.allCases {
                for record in Self.namedRecords {
                    let shown = L10n.withLanguage(lang) { CaseMapStoredText.display(record, caseWord: noun.conceptWord) }
                    #expect(shown != record && !shown.contains("this case") && !shown.contains("time(s)") && !shown.contains("document"),
                            "\(lang.rawValue) \(noun.rawValue): \(shown)")
                    for kept in ["Vikram Rao", "Asha Rao", "Carla Ruiz", "GBP 4,000 to Acme Ltd", "A1 — the invoices were altered"] where record.contains(kept) {
                        #expect(shown.contains(kept), "\(lang.rawValue): \(shown)")
                    }
                }
            }
        }
        // One sentence per noun: the noun's own form in the language, never another noun's.
        let de = L10n.withLanguage(.de) { CaseMapStoredText.display(CaseMapStoryRules.belongsText, caseWord: "matter") }
        #expect(de.contains("Mandat") && !de.contains("Fall"), "\(de)")
        let hi = L10n.withLanguage(.hi) { CaseMapStoredText.display(CaseMapStoryRules.foundText, caseWord: "file") }
        #expect(hi.contains("मेरी फ़ाइल") && !hi.contains("केस का"), "\(hi)")
        let zh = L10n.withLanguage(.zhHans) { CaseMapStoredText.display(Self.namedRecords[12], caseWord: "case") }
        #expect(zh.contains("2") && zh.contains("3") && !zh.contains("。 "), "Chinese sentences follow one another without a space: \(zh)")
        // A hover card on a lawyer's line: the state in German, in the matter's word.
        let c = UUID()
        let caseNode = CaseMapNodeID(caseID: c, kind: .caseFile, id: c), task = CaseMapNodeID(caseID: c, kind: .task, id: UUID())
        let link = CaseMapLink(id: "l", caseID: c, from: caseNode, to: task, type: .partOfCase, origins: [CaseMapOrigin(.task, task.recordID)], sources: [],
                               assertedBy: .rule("the case file"), review: .notApplicable, status: .recorded(CaseMapStoryRules.belongsText),
                               basis: "Work of this case; no question is named for it yet.")
        #expect(link.status.text == CaseMapStoryRules.belongsText, "the record keeps its English")
        let p = CaseMapProjection(caseID: c, title: "t", stage: .intake, isClosed: false, question: nil, nodes: [], links: [link], groups: [], parts: [:],
                                  danglingLinks: 0, withdrawnLinks: 0)
        let card = L10n.withLanguage(.de) { CaseMapHoverCard.link(link, in: p, caseWord: "matter") }
        #expect(card.text.contains("Mandat") && !card.text.contains("this case") && !card.text.contains("this matter"), "\(card.text)")
    }
}
