//
//  CaseMapHoverCard.swift
//  Kalsmritikosh
//
//  Map story P3 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.5): what the card beside the pointer says about an item or a line,
//  PURE, as plain lines. The same lines are the keyboard's Quick look (Space) and VoiceOver's custom content, so nothing is
//  only on hover. Every card names: the kind in plain words, a summary, the sources with the document name and page, the
//  recorded state and review state, and who recorded it and when. A rule line says it is a hint read from the records; an
//  AI line says it is not a decision. No emoji is ever in these words.
//

import Foundation

public nonisolated struct CaseMapHoverCard: Sendable, Equatable {
    public struct Line: Sendable, Equatable, Hashable {
        /// What the line is about ("Kind", "Sources", "State") — the VoiceOver custom content's label.
        public let title: String
        public let text: String
    }
    /// The SF Symbol shown beside the heading (never spoken).
    public let symbol: String
    /// "Person: Vikram Rao" / "Bank statement —approved→ Payment".
    public let heading: String
    public let lines: [Line]
    /// One line on how to act on it ("Click to open").
    public let hint: String

    /// Everything as one text (the Quick look's copy, and the tests).
    public var text: String { ([heading] + lines.map { "\($0.title): \($0.text)" } + [hint]).joined(separator: "\n") }
    public func line(_ title: String) -> String? { lines.first { $0.title == title }?.text }
}

public extension CaseMapHoverCard {
    /// The most sources listed by name (then "+n more").
    static let sourcesShown = 2

    /// "this matter", "my file", "this story" — the case in the profession's word.
    /// CS3: a complete phrase of the concept (`noun.<concept>.this`), in the interface language.
    static func thisCase(_ caseWord: String) -> String { CaseNoun.from(conceptWord: caseWord).this() }
    /// A text with "this case" in the profession's word. The text it rewrites is the map's English record text, so the
    /// replacement is the English phrase too (a translated text carries its own words).
    static func worded(_ s: String, caseWord: String) -> String {
        let noun = CaseNoun.from(conceptWord: caseWord)
        return noun == .case ? s : s.replacingOccurrences(of: "this case", with: noun.this(L10n.englishBundle))
    }

    /// One source in words: "statement.pdf, p. 4 — “the words…”" (the page only where the passage records one).
    static func sourceLine(_ s: CaseMapSourceRef, places: [UUID: String]) -> String {
        let name = s.documentName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var out = name.isEmpty ? String(localized: "map.card.aDocument", defaultValue: "A document of this case", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map.") : name
        if let b = s.blockID, let place = places[b], place != CaseCitationText.pageNotRecorded { out += ", \(place)" }
        else if s.blockID != nil { out += ", \(CaseCitationText.pageNotRecorded)" }
        if let q = s.quote?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty {
            out += " — “\(q.count > 120 ? String(q.prefix(119)) + "…" : q)”"
        }
        return out
    }

    static func sourcesText(_ sources: [CaseMapSourceRef], places: [UUID: String]) -> String {
        guard !sources.isEmpty else { return String(localized: "map.card.noneRecorded", defaultValue: "None recorded", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map.") }
        var parts = sources.prefix(sourcesShown).map { sourceLine($0, places: places) }
        if sources.count > sourcesShown {
            let more = sources.count - sourcesShown
            parts.append(String(localized: "map.card.more", defaultValue: "+\(more) more", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map."))
        }
        return "\(sources.count) — " + parts.joined(separator: "; ")
    }

    static func whenText(_ d: Date?) -> String? { d.map { ExportDateStyle.day($0) } }

    /// The card for an item.
    static func node(_ n: CaseMapNode, in p: CaseMapProjection, places: [UUID: String] = [:], caseWord: String = "case",
                     kindLabel: String? = nil) -> CaseMapHoverCard {
        let found = CaseMapStoryRules.isFoundName(n.id)
        let kind = found ? String(localized: "map.card.foundName", defaultValue: "Name found in the documents", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map.") : (kindLabel ?? n.kind.label)
        var lines: [Line] = [Line(title: String(localized: "map.card.kind", defaultValue: "Kind", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: kind)]
        if let w = n.wording?.trimmingCharacters(in: .whitespacesAndNewlines), !w.isEmpty, w != n.title {
            lines.append(Line(title: String(localized: "map.card.summary", defaultValue: "Summary", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: { let d = CaseMapStoredText.display(w, caseWord: caseWord); return d.count > 240 ? String(d.prefix(239)) + "…" : d }()))
        }
        lines.append(Line(title: String(localized: "map.card.state", defaultValue: "State", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: worded("\(n.status.kind.label) — \(CaseMapStoredText.display(n.status.text, caseWord: caseWord))", caseWord: caseWord)))
        lines.append(Line(title: String(localized: "map.card.review", defaultValue: "Review", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: n.review.label))
        if let d = n.dateLabel { lines.append(Line(title: String(localized: "map.card.date", defaultValue: "Date", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: CaseMapStoredText.display(d, caseWord: caseWord))) }
        if let m = n.money { lines.append(Line(title: String(localized: "map.card.amount", defaultValue: "Amount", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: m.display)) }
        lines.append(Line(title: String(localized: "map.card.sources", defaultValue: "Sources", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: sourcesText(n.sources, places: places)))
        let who = n.author?.label ?? String(localized: "map.card.notRecorded", defaultValue: "Not recorded", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map.")
        let recorded: String
        if let when = whenText(n.recordedAt) { recorded = String(localized: "map.card.whoOn", defaultValue: "\(who) on \(when)", table: "Shell", bundle: L10n.bundle, comment: "Hover card: who recorded an item and on which day.") } else { recorded = who }
        lines.append(Line(title: String(localized: "map.card.recorded", defaultValue: "Recorded", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: recorded))
        var badges: [String] = []
        if n.status.kind == .unassessed || n.status.kind == .unsupported { badges.append(String(localized: "map.card.mark.sourceNotChecked", defaultValue: "source not checked", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: a mark on an item.")) }
        if n.review.awaitingReview { badges.append(String(localized: "map.card.mark.needsReview", defaultValue: "needs review", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: a mark on an item.")) }
        if n.changedSourceWarning != nil || n.status.kind == .stale { badges.append(String(localized: "map.card.mark.changedSince", defaultValue: "changed since", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: a mark on an item.")) }
        if n.status.kind == .restricted { badges.append(String(localized: "map.card.mark.restricted", defaultValue: "restricted", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: a mark on an item.")) }
        if p.links(of: n.id).contains(where: { $0.type == .challenges || ($0.type == .derivedFrom && $0.from.kind == .contradiction) }) || n.kind == .contradiction {
            badges.append(String(localized: "map.card.mark.inContradiction", defaultValue: "in a contradiction", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: a mark on an item."))
        }
        if !badges.isEmpty { lines.append(Line(title: String(localized: "map.card.marks", defaultValue: "Marks", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: badges.joined(separator: " · "))) }
        let counts = Dictionary(grouping: p.links(of: n.id), by: { $0.type.family })
        if !counts.isEmpty {
            let order: [CaseMapLinkType.Family] = [.evidence, .financial, .people, .work, .event, .identity, .arrangement]
            let text = order.compactMap { f in counts[f].map { familyCount(f, $0.count) } }.joined(separator: " · ")
            lines.append(Line(title: String(localized: "map.card.lines", defaultValue: "Lines", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: text))
        }
        let hint: String
        if found {
            let target = thisCase(caseWord)
            hint = String(localized: "map.card.hint.foundName", defaultValue: "Select it to add it to \(target) as a person with one click. It is never added on its own.", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map.")
        } else {
            hint = String(localized: "map.card.hint.item", defaultValue: "Click to open it in the details · Space shows this card for the selected item", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map.")
        }
        return CaseMapHoverCard(symbol: n.kind.symbol, heading: "\(kind): \(CaseMapStoredText.display(n.title, caseWord: caseWord))", lines: lines, hint: hint)
    }

    static func familyWord(_ f: CaseMapLinkType.Family) -> String {
        switch f {
        case .evidence: return "evidence"
        case .identity: return "identity"
        case .event: return "events"
        case .work: return "work"
        case .financial: return "money"
        case .arrangement: return "structure"
        case .people: return "people"
        }
    }

    /// CS3c: how many lines of one family, as one phrase in the interface language ("2 evidence" in English).
    static func familyCount(_ f: CaseMapLinkType.Family, _ n: Int) -> String {
        switch f {
        case .evidence: return String(localized: "map.card.family.evidence", defaultValue: "\(n) evidence", table: "Shell", bundle: L10n.bundle, comment: "Hover card: how many lines of this family an item has.")
        case .identity: return String(localized: "map.card.family.identity", defaultValue: "\(n) identity", table: "Shell", bundle: L10n.bundle, comment: "Hover card: how many lines of this family an item has.")
        case .event: return String(localized: "map.card.family.events", defaultValue: "\(n) events", table: "Shell", bundle: L10n.bundle, comment: "Hover card: how many lines of this family an item has.")
        case .work: return String(localized: "map.card.family.work", defaultValue: "\(n) work", table: "Shell", bundle: L10n.bundle, comment: "Hover card: how many lines of this family an item has.")
        case .financial: return String(localized: "map.card.family.money", defaultValue: "\(n) money", table: "Shell", bundle: L10n.bundle, comment: "Hover card: how many lines of this family an item has.")
        case .arrangement: return String(localized: "map.card.family.structure", defaultValue: "\(n) structure", table: "Shell", bundle: L10n.bundle, comment: "Hover card: how many lines of this family an item has.")
        case .people: return String(localized: "map.card.family.people", defaultValue: "\(n) people", table: "Shell", bundle: L10n.bundle, comment: "Hover card: how many lines of this family an item has.")
        }
    }

    /// The card for a line.
    static func link(_ l: CaseMapLink, in p: CaseMapProjection, places: [UUID: String] = [:], caseWord: String = "case") -> CaseMapHoverCard {
        let anItem = String(localized: "map.card.anItem", defaultValue: "an item", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map.")
        let a = p.node(l.from)?.title ?? anItem, b = p.node(l.to)?.title ?? anItem
        let verb = CaseMapStyle.label(l, in: p)
        let heading = l.directed ? "\(a) —\(verb)→ \(b)" : "\(a) — \(verb) — \(b)"
        var lines: [Line] = [Line(title: String(localized: "map.card.kind", defaultValue: "Kind", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: worded(l.type.label, caseWord: caseWord))]
        lines.append(Line(title: String(localized: "map.card.why", defaultValue: "Why", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: worded(CaseMapStoredText.display(l.basis, caseWord: caseWord), caseWord: caseWord)))
        lines.append(Line(title: String(localized: "map.card.sources", defaultValue: "Sources", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: sourcesText(l.sources, places: places)))
        lines.append(Line(title: String(localized: "map.card.comesfrom", defaultValue: "Comes from", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: originsText(l)))
        lines.append(Line(title: String(localized: "map.card.asserted", defaultValue: "Asserted", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: worded(l.assertedBy.label, caseWord: caseWord)))
        lines.append(Line(title: String(localized: "map.card.state", defaultValue: "State", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: worded("\(l.status.kind.label) — \(CaseMapStoredText.display(l.status.text, caseWord: caseWord))", caseWord: caseWord)))
        lines.append(Line(title: String(localized: "map.card.review", defaultValue: "Review", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: l.review.label))
        lines.append(Line(title: String(localized: "map.card.certainty", defaultValue: "Certainty", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: l.certainty.label))
        if let v = l.validity { lines.append(Line(title: String(localized: "map.card.whenitholds", defaultValue: "When it holds", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: v.label)) }
        if let d = whenText(l.recordedAt) { lines.append(Line(title: String(localized: "map.card.recorded", defaultValue: "Recorded", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: d)) }
        // Map story P5 — a suggestion waits for a person's decision.
        if CaseMapStyle.isSuggestion(l) {
            lines.append(Line(title: String(localized: "map.card.decide", defaultValue: "Decide", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map: the name of one line."), text: l.suggestion?.cited == false ? String(localized: "map.card.decide.uncited", defaultValue: "Accept, Correct, Reject or Later — no passage was verified for it", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map.") : String(localized: "map.card.decide.text", defaultValue: "Accept, Correct, Reject or Later", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map.")))
        }
        let hint: String
        switch l.assertedBy {
        case .rule: hint = String(localized: "map.card.hint.rule", defaultValue: "A hint read from the records — change the record it comes from to change it", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map.")
        case .model: hint = String(localized: "map.card.hint.model", defaultValue: "Suggested by the AI — not a decision", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map.")
        case .investigator: hint = String(localized: "map.card.hint.investigator", defaultValue: "Click to open the line in the details", table: "Shell", bundle: L10n.bundle, comment: "Hover card of the case map.")
        }
        return CaseMapHoverCard(symbol: "line.diagonal.arrow", heading: heading, lines: lines, hint: hint)
    }

    /// What a line comes from: how many records, and their kinds.
    static func originsText(_ l: CaseMapLink) -> String {
        let kinds = Array(Set(l.origins.map { originWord($0.kind) })).sorted().joined(separator: ", ")
        let n = l.origins.count
        return String(localized: "map.card.origins", defaultValue: "\(n) records — \(kinds)", table: "Shell", bundle: L10n.bundle, comment: "Hover card: how many records a line comes from, and their kinds (plural forms).")
    }

    /// A record kind in words (what a line comes from).
    static func originWord(_ k: CaseMapRecordKind) -> String {
        switch k {
        case .caseFile: return String(localized: "map.origin.caseFile", defaultValue: "the case file", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .allegation: return String(localized: "map.origin.allegation", defaultValue: "a question", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .hypothesis: return String(localized: "map.origin.hypothesis", defaultValue: "a hypothesis", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .task: return String(localized: "map.origin.task", defaultValue: "a task", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .approval: return String(localized: "map.origin.approval", defaultValue: "an approval", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .personAttribute: return String(localized: "map.origin.personAttribute", defaultValue: "a profile line", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .ledgerEvent: return String(localized: "map.origin.ledgerEvent", defaultValue: "an event read from a document", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .entityMention: return String(localized: "map.origin.entityMention", defaultValue: "a name in a document", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .ledgerRelationship: return String(localized: "map.origin.ledgerRelationship", defaultValue: "a relationship stated in a document", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .emailMessage: return String(localized: "map.origin.emailMessage", defaultValue: "an email message", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .investigatorLink: return String(localized: "map.origin.investigatorLink", defaultValue: "your own link", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .rule: return String(localized: "map.origin.rule", defaultValue: "a rule", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .aiProposal: return String(localized: "map.origin.aiProposal", defaultValue: "an AI suggestion", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .moneyTransaction, .moneyRecord: return String(localized: "map.origin.moneyTransaction", defaultValue: "a money record", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .moneyAccount, .accountRelation: return String(localized: "map.origin.moneyAccount", defaultValue: "an account record", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .allegationEvidence: return String(localized: "map.origin.allegationEvidence", defaultValue: "an evidence-grid row", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .hypothesisEvidence: return String(localized: "map.origin.hypothesisEvidence", defaultValue: "a hypothesis citation", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .journal: return String(localized: "map.origin.journal", defaultValue: "a chronology entry", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .contradiction: return String(localized: "map.origin.contradiction", defaultValue: "a contradiction", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .interview: return String(localized: "map.origin.interview", defaultValue: "an interview", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .addendum: return String(localized: "map.origin.addendum", defaultValue: "a statement correction", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .request: return String(localized: "map.origin.request", defaultValue: "an evidence request", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .requestReceipt: return String(localized: "map.origin.requestReceipt", defaultValue: "a receipt for a request", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .exhibit: return String(localized: "map.origin.exhibit", defaultValue: "an exhibit", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .document: return String(localized: "map.origin.document", defaultValue: "a document", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .report, .reportPoint, .reportItem, .qualification: return String(localized: "map.origin.report", defaultValue: "a report record", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .workLink, .actionContract, .actionDependency: return String(localized: "map.origin.workLink", defaultValue: "a work record", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .frameMember: return String(localized: "map.origin.frameMember", defaultValue: "a placement", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .identityDecision, .reviewDecision: return String(localized: "map.origin.identityDecision", defaultValue: "a recorded decision", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        case .person, .ledgerEntity: return String(localized: "map.origin.person", defaultValue: "a person record", table: "Shell", bundle: L10n.bundle, comment: "Hover card: a kind of record a line comes from.")
        }
    }
}

// MARK: - The map story's recorded sentences, in the interface language (GUI walk 2026-12-12)

/// The sentences the map's rules write (CaseMapStoryRules) are recorded in English: they are part of every map version
/// (CaseHistoryService) and the rules compare them. Nothing recorded changes; on screen the English is recognised — a
/// fixed sentence by its words, a sentence with values by its fixed parts — and shown in the interface language. Anything
/// not recognised (other recorded text, the names and quotations inside these sentences) stays as recorded.
/// The sentences that name the case ("this case") are shown as one whole sentence per case noun, in the profession's
/// word (`caseWord`, the persona's concept word; CaseMapStoredNounText).
public nonisolated enum CaseMapStoredText {
    /// One recorded text (one or more lines) for the screen, the case named in the profession's word.
    public static func display(_ english: String, caseWord: String = "case") -> String {
        let noun = CaseNoun.from(conceptWord: caseWord)
        return english.split(separator: "\n", omittingEmptySubsequences: false).map { line(String($0), noun: noun) }.joined(separator: "\n")
    }

    static let approvalBasisTail = ". An approval is what the source records — not a finding that the payment was proper."
    static let asWrittenTail = "” (as written; not placed in order)"

    static func line(_ s: String, noun: CaseNoun = .case) -> String {
        if let fixed = fixed(s) { return fixed }
        if let named = CaseMapStoredNounText.line(s, noun) { return named }
        if s.hasPrefix("Approved by "), s.hasSuffix(approvalBasisTail) {
            let who = approvedBy(String(s.dropLast(approvalBasisTail.count)))
            return String(localized: "map.story.approvalBasis", defaultValue: "\(who). An approval is what the source records — not a finding that the payment was proper.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an approval's line exists. The argument is “Approved by …” (already in the interface language).")
        }
        if s.hasPrefix("Approved by ") { return approvedBy(s) }
        if s.hasPrefix("Where it is said: ") {
            let place = String(s.dropFirst("Where it is said: ".count))
            return String(localized: "map.story.whereSaid", defaultValue: "Where it is said: \(place)", table: "Shell", bundle: L10n.bundle, comment: "Case map: where an approval is said. The argument is a document's name and its words, as recorded (never translated).")
        }
        if s.hasPrefix("Payment: ") {
            let what = String(s.dropFirst("Payment: ".count))
            return String(localized: "map.story.subject.payment", defaultValue: "Payment: \(what)", table: "Shell", bundle: L10n.bundle, comment: "Case map: what was approved, a payment. The argument is as recorded.")
        }
        if s.hasPrefix("Decision: ") {
            let what = String(s.dropFirst("Decision: ".count))
            return String(localized: "map.story.subject.decision", defaultValue: "Decision: \(what)", table: "Shell", bundle: L10n.bundle, comment: "Case map: what was approved, a decision. The argument is as recorded.")
        }
        if s.hasPrefix("“"), s.hasSuffix(asWrittenTail) {
            let written = String(s.dropFirst().dropLast(asWrittenTail.count))
            return String(localized: "map.story.dateAsWritten", defaultValue: "“\(written)” (as written; not placed in order)", table: "Shell", bundle: L10n.bundle, comment: "Case map: a date kept exactly as the document writes it. The argument is the date as written (never translated).")
        }
        return s
    }

    /// "Approved by Vikram Rao (director), 9 March 2026" — the name, role and date as the source gives them.
    static func approvedBy(_ s: String) -> String {
        let rest = String(s.dropFirst("Approved by ".count))
        return String(localized: "map.story.approvedBy", defaultValue: "Approved by \(rest)", table: "Shell", bundle: L10n.bundle, comment: "Case map: who approved, as the source names them. The argument is the name, with the role and date as written (never translated).")
    }

    static func fixed(_ s: String) -> String? {
        switch s {
        case "As the source states it — not a finding that it was proper":
            return String(localized: "map.story.asTheSourceStates", defaultValue: "As the source states it — not a finding that it was proper", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of an approval read from a document.")
        case "Approval recorded from a document":
            return String(localized: "map.story.approvalRecorded", defaultValue: "Approval recorded from a document", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of an approval's line.")
        case "Read from the document — not checked":
            return String(localized: "map.story.readNotChecked", defaultValue: "Read from the document — not checked", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of something read from a document.")
        case "Read from the message headers — not checked":
            return String(localized: "map.story.headersNotChecked", defaultValue: "Read from the message headers — not checked", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a line read from an email's headers.")
        case "Named on a person's profile, from a source":
            return String(localized: "map.story.namedOnProfile", defaultValue: "Named on a person's profile, from a source", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a profile line.")
        case "As recorded on the profile, from a source":
            return String(localized: "map.story.asOnProfile", defaultValue: "As recorded on the profile, from a source", table: "Shell", bundle: L10n.bundle, comment: "Case map: the state of a line from a profile.")
        case "The event and its date were read from this document. Reading them is not checking them.":
            return String(localized: "map.story.eventRead", defaultValue: "The event and its date were read from this document. Reading them is not checking them.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why an event's line exists.")
        case "The document names this person in the event. Being named in an event is not taking part in it.":
            return String(localized: "map.story.namedInEvent", defaultValue: "The document names this person in the event. Being named in an event is not taking part in it.", table: "Shell", bundle: L10n.bundle, comment: "Case map: why a person's line to an event exists.")
        default:
            return nil
        }
    }
}
