//
//  CaseHistoryRepository.swift
//  Kalsmritikosh
//
//  Living case map, M7 (docs/IME_Living_Case_Map_Implementation_Plan_2026-11-06.md §6.4): recorded states of a
//  case map, and nothing invented.
//
//  • Baseline. Case history starts when this build was installed (v173 case_history_install) — or when the case
//    was created, if later. Before that, "full map state not recorded before <baseline>": existing action and
//    approval records stay, but no past map is reconstructed from them.
//  • Checkpoints. A checkpoint is the case map as the map service read it — every item and link with its
//    display text, review state and revision, the layout — with a manifest (the source versions, decisions and
//    record revisions it rests on), the scope fingerprint and a content digest. It is built from one load whose
//    revision fence was the same before and after, and written only if the fence inside the write is still that
//    fence (a validated revision fence): a checkpoint never mixes half of one state with half of the next. It is
//    never edited (the v173 trigger), lives in the encrypted ledger and goes with case erasure; a person erasure
//    clears the content of a checkpoint that names them and keeps a stub saying so.
//  • Reading history is read-only. A retained source version that is no longer in the ledger is shown as
//    unavailable — its quoted words are not shown and the current version is never substituted. A recorded state
//    whose content no longer matches its digest is refused.
//  • Event time and recorded time stay apart: an item carries when it was recorded and, separately, the date of
//    the event it describes. A past "what was known" view is the nearest recorded state at or before that time,
//    so evidence recorded later never appears in it, whatever date the event had.
//

import Foundation
import os

// MARK: - Recorded state

public nonisolated enum CaseCheckpointKind: String, Codable, Sendable, CaseIterable {
    /// Map history (owner 2026-12-10): recorded by itself after a burst of changes went quiet (or when the map closed, the
    /// app went to the background or another case was opened) — one version per burst, never once a day.
    case automatic
    /// Recorded on request.
    case manual
    /// A named milestone ("Interviews done", "Draft to legal").
    case milestone
    public var label: String {
        switch self {
        case .automatic: return "Recorded by itself"
        case .manual: return "Recorded on request"
        case .milestone: return "Milestone"
        }
    }
}

/// The case map as it was recorded: items, links, display text and layout. Codable, deterministic.
public nonisolated struct CaseCheckpointPayload: Codable, Equatable, Sendable {
    public static let format = 1

    public struct Source: Codable, Hashable, Sendable {
        public var sourceVersionID: UUID?, objectID: UUID?, blockID: UUID?, documentName: String?, quote: String?
    }
    public struct Assertion: Codable, Hashable, Sendable { public var kind: String, text: String }
    public struct Node: Codable, Hashable, Sendable {
        public var recordKind: String, recordID: String, revision: String?, kind: String, title: String, wording: String?
        public var statusKind: String, statusText: String, review: String, sources: [Source], author: Assertion?
        public var recordedAt: Date?, eventDate: Date?, history: [String], changedSourceWarning: String?, isDocumentary: Bool
        /// S15 (DATA-10) — the date's precision (DatePrecision raw value), wording, range end, qualifier and zone, and a money
        /// amount as exact decimal text with its currency. Absent (nil) means not recorded — never midnight, zero or "day";
        /// a checkpoint recorded before S15 has none of them and reads back as "not recorded".
        public var datePrecision: Int? = nil, dateText: String? = nil, dateEnd: Date? = nil, dateQualifier: String? = nil, dateTimeZone: String? = nil
        public var moneyAmount: String? = nil, moneyCurrency: String? = nil
        public var key: String { "\(recordKind):\(recordID)" }
    }
    public struct Origin: Codable, Hashable, Sendable { public var kind: String, recordID: String, revision: String? }
    public struct Link: Codable, Hashable, Sendable {
        public var id: String, fromKind: String, fromID: String, toKind: String, toID: String, type: String
        public var origins: [Origin], sources: [Source], assertedBy: Assertion, review: String, statusKind: String, statusText: String, basis: String
    }
    public struct Place: Codable, Hashable, Sendable { public var x: Double, y: Double, pinned: Bool }

    public var format: Int
    public var caseID: UUID
    public var title: String
    public var stage: String
    public var isClosed: Bool
    public var question: String?
    public var nodes: [Node]
    public var links: [Link]
    public var placements: [String: Place]
    public var danglingLinks: Int
    public var withdrawnLinks: Int

    static func assertion(_ a: CaseMapAssertion) -> Assertion {
        switch a {
        case .investigator(let t): return Assertion(kind: "investigator", text: t)
        case .rule(let t): return Assertion(kind: "rule", text: t)
        case .model(let t): return Assertion(kind: "model", text: t)
        }
    }
    static func assertion(_ a: Assertion) -> CaseMapAssertion {
        switch a.kind {
        case "rule": return .rule(a.text)
        case "model": return .model(a.text)
        default: return .investigator(a.text)
        }
    }
    static func source(_ s: CaseMapSourceRef) -> Source {
        Source(sourceVersionID: s.sourceVersionID, objectID: s.objectID, blockID: s.blockID, documentName: s.documentName, quote: s.quote)
    }

    /// The recorded form of a projection and its layout.
    public static func make(_ p: CaseMapProjection, placements: [CaseMapNodeID: CaseMapPlacement]) -> CaseCheckpointPayload {
        let nodes = p.nodes.map { n in
            var r = Node(recordKind: n.id.kind.rawValue, recordID: n.id.recordID, revision: n.revision, kind: n.kind.rawValue, title: n.title, wording: n.wording,
                         statusKind: n.status.kind.rawValue, statusText: n.status.text, review: n.review.rawValue, sources: n.sources.map(source),
                         author: n.author.map(assertion), recordedAt: n.recordedAt, eventDate: n.eventDate, history: n.history,
                         changedSourceWarning: n.changedSourceWarning, isDocumentary: n.isDocumentary)
            r.datePrecision = n.datePrecision?.rawValue
            r.dateText = n.dateText
            r.dateEnd = n.dateEnd
            r.dateQualifier = n.dateQualifier?.rawValue
            r.dateTimeZone = n.dateTimeZone
            r.moneyAmount = n.money.map { NSDecimalNumber(decimal: $0.amount).stringValue }
            r.moneyCurrency = n.money?.currency
            return r
        }
        let links = p.links.map { l in
            Link(id: l.id, fromKind: l.from.kind.rawValue, fromID: l.from.recordID, toKind: l.to.kind.rawValue, toID: l.to.recordID, type: l.type.rawValue,
                 origins: l.origins.map { Origin(kind: $0.kind.rawValue, recordID: $0.recordID, revision: $0.revision) }, sources: l.sources.map(source),
                 assertedBy: assertion(l.assertedBy), review: l.review.rawValue, statusKind: l.status.kind.rawValue, statusText: l.status.text, basis: l.basis)
        }
        var places: [String: Place] = [:]
        for n in p.nodes { if let pl = placements[n.id] { places[n.id.key] = Place(x: pl.point.x, y: pl.point.y, pinned: pl.pinned) } }
        return CaseCheckpointPayload(format: format, caseID: p.caseID, title: p.title, stage: p.stage.rawValue, isClosed: p.isClosed, question: p.question,
                                     nodes: nodes, links: links, placements: places, danglingLinks: p.danglingLinks, withdrawnLinks: p.withdrawnLinks)
    }

    /// Every source version the recorded state refers to.
    public var sourceVersions: Set<UUID> {
        Set(nodes.flatMap(\.sources).compactMap(\.sourceVersionID) + links.flatMap(\.sources).compactMap(\.sourceVersionID))
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; e.dateEncodingStrategy = .secondsSince1970; return e
    }()
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970; return d }()

    func encoded() throws -> String { String(decoding: try Self.encoder.encode(self), as: UTF8.self) }
    static func decode(_ json: String) throws -> CaseCheckpointPayload { try decoder.decode(CaseCheckpointPayload.self, from: Data(json.utf8)) }

    /// The recorded state as a read-only projection, with the layout. A source whose retained version is
    /// `unavailable` is shown as unavailable: no quoted words, no document to open, never the current version;
    /// an item resting only on such sources loses the document text it quoted.
    func rebuild(unavailable: Set<UUID>) -> (CaseMapProjection, [CaseMapNodeID: CaseMapPlacement]) {
        let c = caseID
        func id(_ kind: String, _ rid: String) -> CaseMapNodeID? {
            CaseMapRecordKind(rawValue: kind).map { CaseMapNodeID(caseID: c, kind: $0, recordID: rid) }
        }
        func src(_ s: Source) -> CaseMapSourceRef {
            if let v = s.sourceVersionID, unavailable.contains(v) {
                return CaseMapSourceRef(sourceVersionID: v, objectID: nil, blockID: nil, documentName: "Retained version no longer available", quote: nil)
            }
            return CaseMapSourceRef(sourceVersionID: s.sourceVersionID, objectID: s.objectID, blockID: s.blockID, documentName: s.documentName, quote: s.quote)
        }
        var nodes: [CaseMapNode] = []
        for n in self.nodes {
            guard let nid = id(n.recordKind, n.recordID) else { continue }
            let kind = CaseMapNodeKind(rawValue: n.kind) ?? .note
            let lost = n.sources.contains { $0.sourceVersionID.map(unavailable.contains) ?? false }
            let quotesDocument = [.contradiction, .evidence].contains(kind) && nid.kind != .exhibit
            var node = CaseMapNode(id: nid, revision: n.revision, kind: kind, title: n.title,
                                   wording: lost && quotesDocument ? "Not shown: the source version this quoted is no longer available." : n.wording,
                                   status: CaseMapStatus(CaseMapStatus.Kind(rawValue: n.statusKind) ?? .recorded, n.statusText),
                                   review: CaseMapReviewState(rawValue: n.review) ?? .notApplicable, sources: n.sources.map(src),
                                   author: n.author.map(Self.assertion), recordedAt: n.recordedAt, eventDate: n.eventDate, history: n.history,
                                   changedSourceWarning: n.changedSourceWarning, isDocumentary: n.isDocumentary)
            // S15 (DATA-10) — an unreadable precision or qualifier stays "not recorded" (nil), never a guessed value.
            node.datePrecision = n.datePrecision.flatMap(DatePrecision.init(rawValue:))
            node.dateText = n.dateText
            node.dateEnd = n.dateEnd
            node.dateQualifier = n.dateQualifier.flatMap(CaseTimeQualifier.init(rawValue:))
            node.dateTimeZone = n.dateTimeZone
            if let a = n.moneyAmount.flatMap({ Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) }), let cur = n.moneyCurrency {
                node.money = CaseMapMoney(amount: a, currency: cur)
            }
            nodes.append(node)
        }
        nodes.sort { $0.id < $1.id }
        var links: [CaseMapLink] = []
        for l in self.links {
            guard let from = id(l.fromKind, l.fromID), let to = id(l.toKind, l.toID), let type = CaseMapLinkType(rawValue: l.type) else { continue }
            links.append(CaseMapLink(id: l.id, caseID: c, from: from, to: to, type: type,
                                     origins: l.origins.compactMap { o in CaseMapRecordKind(rawValue: o.kind).map { CaseMapOrigin($0, o.recordID, revision: o.revision) } },
                                     sources: l.sources.map(src), assertedBy: Self.assertion(l.assertedBy),
                                     review: CaseMapReviewState(rawValue: l.review) ?? .notApplicable,
                                     status: CaseMapStatus(CaseMapStatus.Kind(rawValue: l.statusKind) ?? .recorded, l.statusText), basis: l.basis))
        }
        links.sort { $0.id < $1.id }
        var parts: [CaseMapPart: CaseMapPartState] = [:]
        for p in CaseMapPart.allCases { parts[p] = .loaded }
        let projection = CaseMapProjection(caseID: c, title: title, stage: CaseStage(rawValue: stage) ?? .open, isClosed: isClosed, question: question,
                                           nodes: nodes, links: links, groups: CaseMapProjector.groups(nodes, links), parts: parts,
                                           danglingLinks: danglingLinks, withdrawnLinks: withdrawnLinks)
        var places: [CaseMapNodeID: CaseMapPlacement] = [:]
        for n in nodes { if let p = placements[n.id.key] { places[n.id] = CaseMapPlacement(point: CaseMapPoint(x: p.x, y: p.y), pinned: p.pinned) } }
        return (projection, places)
    }
}

/// What a recorded state rests on (kept beside it; references, not copies).
public nonisolated struct CaseCheckpointManifest: Codable, Equatable, Sendable {
    public var format: Int
    public var caseID: UUID
    public var fence: String
    public var scopeFingerprint: String
    /// The retained source versions it cites.
    public var sourceVersions: [UUID]
    /// Items with a recorded decision, as "kind:id@revision".
    public var decisions: [String]
    /// Every item's record revision ("kind:id" → revision).
    public var revisions: [String: String]
    public var links: [String]
    public var layoutDigest: String
    public var nodeCount: Int
    public var linkCount: Int
    public var baseline: Date

    static func make(_ payload: CaseCheckpointPayload, fence: String, scope: String, baseline: Date) throws -> CaseCheckpointManifest {
        let decided: Set<String> = ["confirmed", "dismissed", "accepted", "rejected", "completed", "deferred", "withdrawn"]
        let layout = try CaseCheckpointPayload.encoder.encode(payload.placements)
        var revisions: [String: String] = [:]
        for n in payload.nodes { if let r = n.revision { revisions[n.key] = r } }
        return CaseCheckpointManifest(format: CaseCheckpointPayload.format, caseID: payload.caseID, fence: fence, scopeFingerprint: scope,
                                      sourceVersions: payload.sourceVersions.sorted { $0.uuidString < $1.uuidString },
                                      decisions: payload.nodes.filter { decided.contains($0.review) }.map { "\($0.key)@\($0.revision ?? "-")" }.sorted(),
                                      revisions: revisions, links: payload.links.map(\.id).sorted(), layoutDigest: StudioRecordRepository.sha256(layout),
                                      nodeCount: payload.nodes.count, linkCount: payload.links.count, baseline: baseline)
    }
}

public nonisolated struct CaseCheckpointSummary: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let caseID: UUID
    public let kind: CaseCheckpointKind
    public let name: String?
    public let recordedAt: Date
    public let recordedBy: String
    public let contentDigest: String
    public let scopeFingerprint: String
    public let fence: String
    public let nodeCount: Int
    public let linkCount: Int
    /// Set when a person erasure cleared its content.
    public let erasedAt: Date?
    public let erasedReason: String?
    /// Map history (v231) — the version before this one (nil: the first, or recorded before versions named their parent).
    public var parentID: UUID? = nil
    /// What made this version (nil: recorded before v231).
    public var trigger: CaseVersionTrigger? = nil
    /// The layout log's position when it was recorded.
    public var layoutMark: String? = nil
    /// The content digest it was recorded with (kept when a person erasure clears the content).
    public var versionDigest: String? = nil
    /// The order it was written in (the chain's order; a recorded time may be set earlier than a later version's).
    public var order: Int64 = 0

    public var title: String {
        (name.map { "“\($0)”" } ?? kind.label) + " — " + recordedAt.formatted(date: .abbreviated, time: .shortened)
    }
    /// How an export or a banner names the state it depicts.
    public var stateLabel: String {
        "Recorded state: \(name.map { "“\($0)”, " } ?? "")\(kind.label.lowercased()) recorded \(recordedAt.formatted(date: .long, time: .shortened)) by \(recordedBy)"
            + " (content digest \(contentDigest.prefix(12))…). This is not the case as it is now."
    }
}

/// A recorded state opened for reading.
public nonisolated struct CaseCheckpointView: Sendable {
    public let summary: CaseCheckpointSummary
    public let payload: CaseCheckpointPayload
    public let manifest: CaseCheckpointManifest
    public let projection: CaseMapProjection
    public let placements: [CaseMapNodeID: CaseMapPlacement]
    /// Retained source versions no longer in the ledger (shown as unavailable; never replaced by the current one).
    public let unavailableVersions: Set<UUID>
    /// S5 (TIME-10) — versions still in the ledger but no longer in the case's scope today: withheld from this view (shown
    /// as unavailable), so a recorded state is not a way round today's restrictions.
    public var restrictedVersions: Set<UUID> = []
    /// S7 (HISTORY-07) — versions labelled privileged today: withheld from this view (no cached quote or passage is shown).
    public var privilegedVersions: Set<UUID> = []
    public var accessNote: String? {
        var parts: [String] = []
        if !restrictedVersions.isEmpty {
            parts.append("\(restrictedVersions.count) source\(restrictedVersions.count == 1 ? " is" : "s are") no longer in this case's scope and \(restrictedVersions.count == 1 ? "is" : "are") withheld from this recorded state, as from the case now.")
        }
        if !privilegedVersions.isEmpty {
            parts.append("\(privilegedVersions.count) source\(privilegedVersions.count == 1 ? " is" : "s are") labelled privileged now and \(privilegedVersions.count == 1 ? "is" : "are") withheld from this recorded state.")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

public nonisolated struct CaseHistoryBaseline: Equatable, Sendable {
    public let installedAt: Date
    public let caseCreatedAt: Date?
    /// The earlier of nothing: map states are recorded from here on.
    public var effective: Date { max(installedAt, caseCreatedAt ?? installedAt) }
    public var label: String {
        "Full map state not recorded before \(effective.formatted(date: .long, time: .shortened)). Earlier actions and decisions are in the case log; no earlier map is reconstructed."
    }
}

/// "What was known" at a moment.
public nonisolated enum CaseKnownAt: Equatable, Sendable {
    /// Before the baseline: no map state was recorded.
    case notRecorded(baseline: Date)
    /// After the baseline but before the first recorded state.
    case noRecordedStateYet(baseline: Date)
    /// The nearest recorded state at or before the moment; `exact` when it was recorded at that moment.
    case recorded(CaseCheckpointSummary, exact: Bool)
}

public nonisolated enum CaseHistoryError: Error, Equatable, LocalizedError {
    case caseNotFound
    case blankActor
    case blankName
    case readFailed(String)
    case incompleteRead([String])
    case keptChanging
    case notFound
    case erased(String)
    case digestMismatch

    public var errorDescription: String? {
        switch self {
        case .caseNotFound: return "The case was not found (it may have been erased). Nothing was recorded."
        case .blankActor: return "Recording a state needs your name."
        case .blankName: return "A milestone needs a name."
        case .readFailed(let why): return "The case could not be read, so no state was recorded: \(why)"
        case .incompleteRead(let parts): return "Not recorded: \(parts.joined(separator: ", ")) could not be read, and a recorded state must be complete. Try again."
        case .keptChanging: return "Not recorded: the case kept changing while it was being read. Try again when the change has finished."
        case .notFound: return "That recorded state is not in this case."
        case .erased(let why): return "That recorded state's content was erased (\(why)); only the note that it existed is kept."
        case .digestMismatch: return "That recorded state does not match its content digest, so it is not shown."
        }
    }
}

// MARK: - Comparison

public nonisolated struct CaseHistoryComparison: Equatable, Sendable {
    public enum Change: String, Sendable, CaseIterable {
        case added, changed, withdrawn, needsReview
        /// Map history — a card that moved, was pinned or unpinned, or lost its place (the case's records are unchanged by it).
        case moved
        public var label: String {
            switch self {
            case .added: return "Added"
            case .changed: return "Changed"
            case .withdrawn: return "Withdrawn"
            case .needsReview: return "Needs review"
            case .moved: return "Moved on the map"
            }
        }
    }
    public struct Entry: Identifiable, Equatable, Sendable {
        public let id: String
        public let change: Change
        public let isLink: Bool
        public let title: String
        public let detail: String
    }
    public let entries: [Entry]
    public func count(_ c: Change) -> Int { entries.filter { $0.change == c }.count }

    /// Compare two recorded states by stable identity and revision (never by title).
    public static func compare(_ a: CaseCheckpointPayload, _ b: CaseCheckpointPayload) -> CaseHistoryComparison {
        var out: [Entry] = []
        func needsReview(_ statusKind: String, _ review: String) -> Bool { statusKind == CaseMapStatus.Kind.stale.rawValue || review == CaseMapReviewState.reopened.rawValue }
        let an = Dictionary(a.nodes.map { ($0.key, $0) }, uniquingKeysWith: { x, _ in x })
        let bn = Dictionary(b.nodes.map { ($0.key, $0) }, uniquingKeysWith: { x, _ in x })
        for key in Set(an.keys).union(bn.keys).sorted() {
            switch (an[key], bn[key]) {
            case (nil, let n?):
                out.append(Entry(id: "node:\(key)", change: needsReview(n.statusKind, n.review) ? .needsReview : .added, isLink: false, title: n.title,
                                 detail: "Not in the earlier state."))
            case (let o?, nil):
                out.append(Entry(id: "node:\(key)", change: .withdrawn, isLink: false, title: o.title,
                                 detail: "In the earlier state, not in the later one (removed, withdrawn, erased or out of the case's scope)."))
            case (let o?, let n?):
                if needsReview(n.statusKind, n.review), !needsReview(o.statusKind, o.review) {
                    out.append(Entry(id: "node:\(key)", change: .needsReview, isLink: false, title: n.title, detail: "\(n.statusText). The earlier decision stays recorded."))
                    continue
                }
                var what: [String] = []
                if o.revision != n.revision { what.append("revision \(o.revision?.prefix(10) ?? "—") → \(n.revision?.prefix(10) ?? "—")") }
                if o.statusText != n.statusText || o.statusKind != n.statusKind { what.append("state “\(o.statusText)” → “\(n.statusText)”") }
                if o.review != n.review { what.append("review \(o.review) → \(n.review)") }
                if o.wording != n.wording { what.append("wording changed") }
                if o.sources.count != n.sources.count { what.append("sources \(o.sources.count) → \(n.sources.count)") }
                if !what.isEmpty { out.append(Entry(id: "node:\(key)", change: .changed, isLink: false, title: n.title, detail: what.joined(separator: "; "))) }
            case (nil, nil): break
            }
        }
        let al = Dictionary(a.links.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
        let bl = Dictionary(b.links.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
        let names = Dictionary((a.nodes + b.nodes).map { ($0.key, $0.title) }, uniquingKeysWith: { _, y in y })
        func linkTitle(_ l: CaseCheckpointPayload.Link) -> String {
            "\(names["\(l.fromKind):\(l.fromID)"] ?? l.fromKind) — \(CaseMapLinkType(rawValue: l.type)?.label ?? l.type) — \(names["\(l.toKind):\(l.toID)"] ?? l.toKind)"
        }
        for key in Set(al.keys).union(bl.keys).sorted() {
            switch (al[key], bl[key]) {
            case (nil, let l?):
                out.append(Entry(id: "link:\(key)", change: needsReview(l.statusKind, l.review) ? .needsReview : .added, isLink: true, title: linkTitle(l), detail: l.basis))
            case (let o?, nil):
                out.append(Entry(id: "link:\(key)", change: .withdrawn, isLink: true, title: linkTitle(o), detail: "Not in the later state."))
            case (let o?, let l?):
                if needsReview(l.statusKind, l.review), !needsReview(o.statusKind, o.review) {
                    out.append(Entry(id: "link:\(key)", change: .needsReview, isLink: true, title: linkTitle(l), detail: l.statusText))
                } else if o.statusText != l.statusText || o.review != l.review || o.basis != l.basis {
                    out.append(Entry(id: "link:\(key)", change: .changed, isLink: true, title: linkTitle(l), detail: "“\(o.statusText)” → “\(l.statusText)”"))
                }
            case (nil, nil): break
            }
        }
        // Map history — where the cards are (only items in both states: an added or withdrawn item is listed above).
        for key in Set(an.keys).intersection(bn.keys).sorted() {
            guard let move = movement(a.placements[key], b.placements[key]), let n = bn[key] else { continue }
            out.append(Entry(id: "place:\(key)", change: .moved, isLink: false, title: n.title, detail: move))
        }
        return CaseHistoryComparison(entries: out)
    }

    /// How a card's place changed between two states, in words (nil: it did not). Less than one point is not a move.
    public static func movement(_ a: CaseCheckpointPayload.Place?, _ b: CaseCheckpointPayload.Place?) -> String? {
        switch (a, b) {
        case (nil, nil): return nil
        case (nil, _?): return "Given a place on the map."
        case (_?, nil): return "Its place was forgotten (Reset view); the app places it afresh."
        case let (x?, y?):
            var what: [String] = []
            let d = ((x.x - y.x) * (x.x - y.x) + (x.y - y.y) * (x.y - y.y)).squareRoot()
            if d >= 1 { what.append("moved about \(Int(d.rounded())) points") }
            if x.pinned != y.pinned { what.append(y.pinned ? "pinned" : "unpinned") }
            guard !what.isEmpty else { return nil }
            let s = what.joined(separator: " and ")
            return s.prefix(1).uppercased() + String(s.dropFirst()) + "."
        }
    }
}

// MARK: - Map history: what made a version

/// What happened between a version and the one before it, counted from the case log, the map's links and layout log, the
/// automatic lines dismissed, review decisions and Auto-fill runs. Counts and names of who did it only — never a record's
/// wording — so a person erasure has nothing to clear here.
public nonisolated struct CaseVersionTrigger: Codable, Equatable, Sendable {
    public var counts: [String: Int] = [:]
    /// Who made the changes (names as recorded), sorted.
    public var actors: [String] = []
    /// The moment counted from (the version before, or the start of the case's history).
    public var since: Date?
    /// "Put the cards back as they were": the version whose places were brought back.
    public var restoredFrom: UUID?
    public init(counts: [String: Int] = [:], actors: [String] = [], since: Date? = nil, restoredFrom: UUID? = nil) {
        self.counts = counts; self.actors = actors; self.since = since; self.restoredFrom = restoredFrom
    }

    /// The order and words of each count ("3 links drawn"), singular and plural.
    static let words: [(key: String, one: String, many: String)] = [
        ("documentsAdmitted", "document admitted", "documents admitted"), ("documentsExcluded", "document excluded", "documents excluded"),
        ("linksDrawn", "link drawn", "links drawn"), ("linksRevised", "link revised", "links revised"), ("linksWithdrawn", "link withdrawn", "links withdrawn"),
        ("decisions", "review decision", "review decisions"), ("questions", "question recorded or decided", "questions recorded or decided"),
        ("autofillAdded", "record added by Auto-fill", "records added by Auto-fill"), ("autofillUndone", "Auto-fill undone", "Auto-fills undone"),
        ("linesDismissed", "automatic line dismissed", "automatic lines dismissed"), ("linesShown", "automatic line shown again", "automatic lines shown again"),
        ("cardsMoved", "card moved", "cards moved"), ("cardsArranged", "card arranged", "cards arranged"), ("cardsPinned", "card pinned or unpinned", "cards pinned or unpinned"),
        ("cardsPlaced", "new card placed", "new cards placed"), ("cardsReset", "card's place forgotten (Reset view)", "cards' places forgotten (Reset view)"),
        ("cardsRestored", "card put back as it was", "cards put back as they were"), ("cardsUndone", "card put back by Undo", "cards put back by Undo"),
        ("caseLog", "other case log entry", "other case log entries"),
    ]

    /// Each count in plain words, in a fixed order; Auto-fill's records by kind come first among its lines.
    public var lines: [String] {
        var out: [String] = []
        for w in Self.words {
            if w.key == "autofillAdded" {
                for (k, n) in counts.filter({ $0.key.hasPrefix("autofill:") && $0.value > 0 }).sorted(by: { $0.key < $1.key }) {
                    let kind = CaseAutoFillKind(rawValue: String(k.dropFirst(9)))?.label ?? "record"
                    out.append("Auto-fill added \(n) \(n == 1 ? kind : Self.plural(kind))")
                }
                continue
            }
            guard let n = counts[w.key], n > 0 else { continue }
            out.append("\(n) \(n == 1 ? w.one : w.many)")
        }
        return out
    }

    static func plural(_ label: String) -> String {
        if label == "evidence link to an issue" { return "evidence links to issues" }
        if label.hasSuffix("y") { return String(label.dropLast()) + "ies" }
        return label + "s"
    }

    /// One line: what made the version ("3 links drawn, 1 link withdrawn, 12 cards moved").
    public var summary: String {
        let l = lines
        if l.isEmpty { return restoredFrom != nil ? "Cards put back as they were in an earlier version" : "No change counted (the first version, or a change outside the map)" }
        return l.joined(separator: ", ")
    }

    public var isEmpty: Bool { counts.values.allSatisfy { $0 == 0 } }

    func encoded() -> String? {
        guard let d = try? CaseCheckpointPayload.encoder.encode(self) else { return nil }
        return String(decoding: d, as: UTF8.self)
    }
    static func decode(_ raw: String?) -> CaseVersionTrigger? {
        guard let raw, let d = raw.data(using: .utf8) else { return nil }
        do { return try CaseCheckpointPayload.decoder.decode(CaseVersionTrigger.self, from: d) } catch {
            KalsmritikoshLog.app.error("Case version: its trigger could not be read: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Count what happened in the case between `since` (exclusive) and `until` (inclusive), inside the version's savepoint.
    static func count(_ db: isolated Database, caseID: UUID, since: Date?, until: Date) throws -> CaseVersionTrigger {
        var t = CaseVersionTrigger(since: since)
        let c = SQLValue.uuid(caseID)
        let from: SQLValue = since.map { .date($0) } ?? .real(-1), to = SQLValue.date(until)
        var actors = Set<String>()
        func exists(_ table: String) throws -> Bool { !(try db.query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?;", [.text(table)]).isEmpty) }
        func add(_ key: String, _ n: Int64?) { if let n, n > 0 { t.counts[key, default: 0] += Int(n) } }
        let questionActions: Set<String> = ["allegationAdded", "allegationDecided", "responseRecorded"]
        for r in try db.query("SELECT action, actor, COUNT(*) FROM case_actions WHERE case_id = ? AND at > ? AND at <= ? GROUP BY action, actor;", [c, from, to]) {
            guard let action = r.string(0) else { continue }
            if CaseRecordRevisions.displayActions.contains(action) { continue }
            if let a = r.string(1) { actors.insert(a) }
            add(questionActions.contains(action) ? "questions" : "caseLog", r.int(2))
        }
        for r in try db.query("""
            SELECT action, actor, COUNT(*) FROM investigation_case_events WHERE case_id = ? AND action IN ('sourceIncluded','sourceExcluded')
              AND occurred_at > ? AND occurred_at <= ? GROUP BY action, actor;
            """, [c, from, to]) {
            if let a = r.string(1) { actors.insert(a) }
            add(r.string(0) == "sourceIncluded" ? "documentsAdmitted" : "documentsExcluded", r.int(2))
        }
        for r in try db.query("""
            SELECT revises_link_id IS NULL, created_by, COUNT(*) FROM case_map_links WHERE case_id = ? AND created_at > ? AND created_at <= ? GROUP BY 1, 2;
            """, [c, from, to]) {
            if let a = r.string(1) { actors.insert(a) }
            add((r.int(0) ?? 1) == 1 ? "linksDrawn" : "linksRevised", r.int(2))
        }
        for r in try db.query("""
            SELECT withdrawn_by, COUNT(*) FROM case_map_links WHERE case_id = ? AND withdrawn_at > ? AND withdrawn_at <= ?
              AND coalesce(withdrawn_reason, '') NOT LIKE 'Revised:%' GROUP BY 1;
            """, [c, from, to]) {
            if let a = r.string(0) { actors.insert(a) }
            add("linksWithdrawn", r.int(1))
        }
        for r in try db.query("SELECT actor, COUNT(*) FROM investigation_review_decisions WHERE case_id = ? AND decided_at > ? AND decided_at <= ? GROUP BY 1;", [c, from, to]) {
            if let a = r.string(0) { actors.insert(a) }
            add("decisions", r.int(1))
        }
        if try exists("case_map_link_dismissals") {
            for r in try db.query("""
                SELECT action, recorded_by, COUNT(*) FROM case_map_link_dismissals WHERE case_id = ? AND recorded_at > ? AND recorded_at <= ? GROUP BY 1, 2;
                """, [c, from, to]) {
                if let a = r.string(1) { actors.insert(a) }
                add(r.string(0) == "restored" ? "linesShown" : "linesDismissed", r.int(2))
            }
        }
        if try exists("case_autofill_runs") {
            for r in try db.query("""
                SELECT i.kind, r.actor, COUNT(*) FROM case_autofill_items i JOIN case_autofill_runs r ON r.id = i.run_id
                WHERE upper(r.case_id) = upper(?) AND r.finished_at > ? AND r.finished_at <= ? GROUP BY 1, 2;
                """, [c, from, to]) {
                if let a = r.string(1) { actors.insert(a) }
                if let k = r.string(0) { add("autofill:" + k, r.int(2)) }
            }
            for r in try db.query("SELECT undone_by, COUNT(*) FROM case_autofill_runs WHERE upper(case_id) = upper(?) AND undone_at > ? AND undone_at <= ? GROUP BY 1;", [c, from, to]) {
                if let a = r.string(0) { actors.insert(a) }
                add("autofillUndone", r.int(1))
            }
        }
        if try CaseMapRepository.hasLayoutLog(db) {
            let keys: [CaseMapLayoutChange: String] = [.move: "cardsMoved", .arrange: "cardsArranged", .pin: "cardsPinned", .unpin: "cardsPinned",
                                                       .placed: "cardsPlaced", .reset: "cardsReset", .restore: "cardsRestored", .undo: "cardsUndone"]
            for r in try db.query("""
                SELECT kind, COUNT(DISTINCT frame_key || '|' || record_kind || ':' || record_id) FROM case_map_layout_events
                WHERE case_id = ? AND recorded_at > ? AND recorded_at <= ? GROUP BY 1;
                """, [c, from, to]) {
                guard let k = r.string(0).flatMap(CaseMapLayoutChange.init(rawValue:)), let key = keys[k] else { continue }
                add(key, r.int(1))
            }
            for r in try db.query("SELECT DISTINCT recorded_by FROM case_map_layout_events WHERE case_id = ? AND recorded_at > ? AND recorded_at <= ?;", [c, from, to]) {
                if let a = r.string(0), a != CaseMapRepository.appActor { actors.insert(a) }   // the app placing new cards is not a person
            }
        }
        t.actors = actors.sorted()
        return t
    }
}

// MARK: - The service

public actor CaseHistoryService {
    let database: Database
    private let map: CaseMapService
    /// Test hook: runs after the case was read and before the recorded state is written (attempt number).
    public struct Hooks: Sendable {
        public var beforeCommit: (@Sendable (Int) async -> Void)?
        public init(beforeCommit: (@Sendable (Int) async -> Void)? = nil) { self.beforeCommit = beforeCommit }
    }
    private var hooks = Hooks()

    public init(database: Database, map: CaseMapService) { self.database = database; self.map = map }
    public func setHooks(_ h: Hooks) { hooks = h }

    /// When this build started recording case history. A ledger emptied by a full erase starts a new baseline
    /// the first time it is asked (nothing earlier exists any more).
    public static func installBaseline(_ database: Database) async throws -> Date {
        try await database.withSavepoint("chbase_\(UUID().uuidString.prefix(8))") { db in
            if let d = try db.query("SELECT installed_at FROM case_history_install WHERE id = 1;", []).first?.date(0) { return d }
            let now = Date()
            try db.exec("INSERT OR IGNORE INTO case_history_install (id, installed_at) VALUES (1, ?);", [.date(now)])
            return try db.query("SELECT installed_at FROM case_history_install WHERE id = 1;", []).first?.date(0) ?? now
        }
    }

    public func baseline(caseID: UUID) async throws -> CaseHistoryBaseline {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let installed = try await Self.installBaseline(database)
        let created = try await database.query("SELECT created_at FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first?.date(0)
        return CaseHistoryBaseline(installedAt: installed, caseCreatedAt: created)
    }

    struct FenceMoved: Error {}

    /// Record the case map as it is now. Built from one consistent load and written only if the case's
    /// revision fence inside the write is the one the load saw; tried three times, then refused.
    /// Map history (v231): every version names the one before it (`parent_id`, the newest version written before it), what
    /// made it (`trigger_json`, counted since that version), the content digest it was recorded with and the layout log's
    /// position — all fixed once written. `restoredFrom` marks a version made by "Put the cards back as they were".
    @discardableResult
    public func record(caseID: UUID, kind: CaseCheckpointKind, name: String? = nil, actor: String, at date: Date = Date(),
                       restoredFrom: UUID? = nil) async throws -> CaseCheckpointSummary {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseHistoryError.blankActor }
        let label = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        if kind == .milestone, (label ?? "").isEmpty { throw CaseHistoryError.blankName }
        let baseline = try await self.baseline(caseID: caseID).effective
        for attempt in 1...3 {
            let markBefore = try await layoutMark(caseID)
            var load = await map.load(caseID: caseID, generation: UInt64(attempt))
            // A load that placed new cards moved the layout log: read once more (it places nothing now), so the version holds
            // the places it names. This is not a retry of the attempt.
            var mark = try await layoutMark(caseID)
            if mark != markBefore {
                load = await map.load(caseID: caseID, generation: UInt64(attempt) + 100)
                mark = try await layoutMark(caseID)
            }
            switch load.state {
            case .failed(let why):
                if load.projection == nil, why.contains("not in the ledger") { throw CaseHistoryError.caseNotFound }
                throw CaseHistoryError.readFailed(why)
            case .partial(let parts): throw CaseHistoryError.incompleteRead(parts.map(\.label))
            case .stale: continue
            case .empty, .complete: break
            }
            guard let p = load.projection, let fence = load.fence, let scope = load.scopeFingerprint else { continue }
            let payload = CaseCheckpointPayload.make(p, placements: load.placements)
            let json = try payload.encoded()
            let digest = StudioRecordRepository.sha256(Data(json.utf8))
            let manifest = try CaseCheckpointManifest.make(payload, fence: fence, scope: scope, baseline: baseline)
            let manifestJSON = String(decoding: try CaseCheckpointPayload.encoder.encode(manifest), as: UTF8.self)
            await hooks.beforeCommit?(attempt)
            let id = UUID()
            let written: (parent: UUID?, trigger: CaseVersionTrigger?)
            do {
                written = try await database.withSavepoint("chk_\(id.uuidString.prefix(8))") { db in
                    // Late work cannot recreate an erased case's history.
                    guard try db.query("SELECT 1 FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first != nil else { throw CaseHistoryError.caseNotFound }
                    // The validated revision fence: nothing changed between the read and this write (records, and the layout).
                    guard try CaseMapRepository.fence(db, caseID: caseID) == fence, try CaseMapRepository.layoutMark(db, caseID: caseID) == mark else { throw FenceMoved() }
                    let base: [SQLValue] = [.uuid(id), .uuid(caseID), .text(kind.rawValue), .optionalText(label?.isEmpty == false ? label : nil), .text(fence), .text(scope),
                                            .text(digest), .text(manifestJSON), .text(json), .integer(Int64(CaseCheckpointPayload.format)), .text(who), .date(date)]
                    guard try Self.hasVersionColumns(db) else {
                        try db.exec("""
                            INSERT INTO case_checkpoints (id, case_id, kind, name, fence, scope_fingerprint, content_digest, manifest_json, payload_json,
                                                          format_version, recorded_by, recorded_at)
                            VALUES (?,?,?,?,?,?,?,?,?,?,?,?);
                            """, base)
                        return (nil, nil)
                    }
                    // v231 — the chain: the version written before this one (insertion order), and what happened since it, written
                    // with the version (case_checkpoints_v231_fixed refuses any later change to them).
                    let parent = try db.query("SELECT id, recorded_at FROM case_checkpoints WHERE case_id = ? ORDER BY rowid DESC LIMIT 1;", [.uuid(caseID)]).first
                    var trigger = try CaseVersionTrigger.count(db, caseID: caseID, since: parent?.date(1) ?? baseline, until: date)
                    trigger.restoredFrom = restoredFrom
                    try db.exec("""
                        INSERT INTO case_checkpoints (id, case_id, kind, name, fence, scope_fingerprint, content_digest, manifest_json, payload_json,
                                                      format_version, recorded_by, recorded_at, parent_id, trigger_json, version_digest, layout_mark)
                        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                        """, base + [parent?.uuid(0).map { .uuid($0) } ?? .null, .optionalText(trigger.encoded()), .text(digest), .text(mark)])
                    return (parent?.uuid(0), trigger)
                }
            } catch is FenceMoved {
                KalsmritikoshLog.app.notice("Case checkpoint: the case changed between the read and the write (attempt \(attempt, privacy: .public)); reading again")
                continue
            }
            var summary = CaseCheckpointSummary(id: id, caseID: caseID, kind: kind, name: label?.isEmpty == false ? label : nil, recordedAt: Date(timeIntervalSince1970: date.timeIntervalSince1970), recordedBy: who,
                                                contentDigest: digest, scopeFingerprint: scope, fence: fence, nodeCount: payload.nodes.count,
                                                linkCount: payload.links.count, erasedAt: nil, erasedReason: nil)
            summary.parentID = written.parent
            summary.trigger = written.trigger
            summary.layoutMark = mark
            summary.versionDigest = digest
            return summary
        }
        throw CaseHistoryError.keptChanging
    }

    static func hasVersionColumns(_ db: isolated Database) throws -> Bool {
        !(try db.query("SELECT 1 FROM pragma_table_info('case_checkpoints') WHERE name = 'parent_id';", []).isEmpty)
    }

    /// The layout log's position for the case (map history, v231).
    private func layoutMark(_ caseID: UUID) async throws -> String {
        try await database.withSavepoint("chmark_\(UUID().uuidString.prefix(8))") { db in try CaseMapRepository.layoutMark(db, caseID: caseID) }
    }

    /// Map history (owner 2026-12-10): a version is recorded whenever the case changed since its newest version — its records
    /// (the revision fence) or the places of its cards (the layout log). No longer at most once a day: the caller coalesces a
    /// burst of changes into one call (CaseVersionScheduler: after the changes go quiet, when the map closes, the app goes to
    /// the background or another case opens). Never throws; nil when nothing changed or nothing could be recorded (logged).
    /// `calendar` is kept for older callers and no longer used.
    @discardableResult
    public func recordAutomaticIfChanged(caseID: UUID, actor: String, at date: Date = Date(), calendar: Calendar = .current) async -> CaseCheckpointSummary? {
        do {
            try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: nil, .read)
            guard try await changedSinceNewest(caseID: caseID) else { return nil }
            return try await record(caseID: caseID, kind: .automatic, actor: actor, at: date)
        } catch {
            KalsmritikoshLog.app.error("Case version not recorded: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Whether the case's records or the places of its cards changed since its newest version (true when it has none).
    public func changedSinceNewest(caseID: UUID) async throws -> Bool {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        guard let newest = try await checkpoints(caseID: caseID).max(by: { $0.order < $1.order }) else { return true }
        let fence = try await map.repository.revisionFence(caseID: caseID)
        if newest.fence != fence { return true }
        // A version recorded before v231 has no layout mark: only a record change makes the next one.
        guard let mark = newest.layoutMark else { return false }
        return try await layoutMark(caseID) != mark
    }

    /// The case's recorded states, oldest first (erased ones are listed as erased).
    public func checkpoints(caseID: UUID) async throws -> [CaseCheckpointSummary] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let v231 = try await database.withSavepoint("chcols_\(UUID().uuidString.prefix(8))") { db in try Self.hasVersionColumns(db) }
        return try await database.query("""
            SELECT id, case_id, kind, name, recorded_at, recorded_by, content_digest, scope_fingerprint, fence, manifest_json, erased_at, erased_reason,
                   \(Self.extraColumns(v231))
            FROM case_checkpoints WHERE case_id = ? ORDER BY recorded_at ASC, rowid ASC;
            """, [.uuid(caseID)]).compactMap { Self.summary($0, extra: 12) }
    }

    /// The columns read after a summary's twelve: its insertion order, then (v231) its parent, trigger, layout mark and digest.
    static func extraColumns(_ v231: Bool) -> String { "rowid" + (v231 ? ", parent_id, trigger_json, layout_mark, version_digest" : "") }

    static func summary(_ r: SQLRow, extra: Int? = nil) -> CaseCheckpointSummary? {
        guard let id = r.uuid(0), let c = r.uuid(1), let kind = r.string(2).flatMap(CaseCheckpointKind.init(rawValue:)), let at = r.date(4),
              let by = r.string(5), let digest = r.string(6), let scope = r.string(7), let fence = r.string(8) else { return nil }
        let manifest = r.string(9).flatMap { try? CaseCheckpointPayload.decoder.decode(CaseCheckpointManifest.self, from: Data($0.utf8)) }
        var s = CaseCheckpointSummary(id: id, caseID: c, kind: kind, name: r.string(3), recordedAt: at, recordedBy: by, contentDigest: digest,
                                      scopeFingerprint: scope, fence: fence, nodeCount: manifest?.nodeCount ?? 0, linkCount: manifest?.linkCount ?? 0,
                                      erasedAt: r.date(10), erasedReason: r.string(11))
        guard let e = extra else { return s }
        if r.values.count > e { s.order = r.int(e) ?? 0 }
        if r.values.count > e + 4 {
            s.parentID = r.uuid(e + 1)
            s.trigger = CaseVersionTrigger.decode(r.string(e + 2))
            s.layoutMark = r.string(e + 3)
            s.versionDigest = r.string(e + 4)
        }
        return s
    }

    /// Open a recorded state for reading. Its content must match its digest; retained versions no longer in the
    /// ledger are named and shown as unavailable.
    public func open(id: UUID, caseID: UUID) async throws -> CaseCheckpointView {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let v231 = try await database.withSavepoint("chcols_\(UUID().uuidString.prefix(8))") { db in try Self.hasVersionColumns(db) }
        guard let r = try await database.query("""
            SELECT id, case_id, kind, name, recorded_at, recorded_by, content_digest, scope_fingerprint, fence, manifest_json, erased_at, erased_reason, payload_json,
                   \(Self.extraColumns(v231))
            FROM case_checkpoints WHERE id = ? AND case_id = ?;
            """, [.uuid(id), .uuid(caseID)]).first, let summary = Self.summary(r, extra: 13) else { throw CaseHistoryError.notFound }
        if summary.erasedAt != nil { throw CaseHistoryError.erased(summary.erasedReason ?? "erasure") }
        guard let json = r.string(12), StudioRecordRepository.sha256(Data(json.utf8)) == summary.contentDigest else { throw CaseHistoryError.digestMismatch }
        let payload = try CaseCheckpointPayload.decode(json)
        guard payload.caseID == caseID else { throw CaseHistoryError.notFound }
        let manifest = try CaseCheckpointPayload.decoder.decode(CaseCheckpointManifest.self, from: Data((r.string(9) ?? "{}").utf8))
        let wanted = payload.sourceVersions.sorted { $0.uuidString < $1.uuidString }
        var present = Set<UUID>()
        for chunk in stride(from: 0, to: wanted.count, by: 400).map({ Array(wanted[$0..<min($0 + 400, wanted.count)]) }) {
            let marks = chunk.map { _ in "?" }.joined(separator: ",")
            for row in try await database.query("SELECT id FROM source_versions WHERE id IN (\(marks));", chunk.map { .uuid($0) }) {
                if let v = row.uuid(0) { present.insert(v) }
            }
        }
        let unavailable = Set(wanted).subtracting(present)
        // S5 (TIME-10) — today's scope applies to an older state: a source taken out of the case since is withheld.
        let authorized = try await currentScope(caseID)
        let restricted = present.subtracting(authorized)
        // S7 (HISTORY-07) — and today's privilege labels: a source labelled privileged since the state was recorded is withheld
        // from the recorded state (its cached quote and passage are not shown), as an export of the case would withhold it.
        let privileged = try await privilegedNow(present.intersection(authorized))
        let (projection, placements) = payload.rebuild(unavailable: unavailable.union(restricted).union(privileged))
        var view = CaseCheckpointView(summary: summary, payload: payload, manifest: manifest, projection: projection, placements: placements,
                                      unavailableVersions: unavailable)
        view.restrictedVersions = restricted
        view.privilegedVersions = privileged
        return view
    }

    /// The versions among `versions` that carry a privileged label today (an unresolvable label counts as privileged: withheld).
    func privilegedNow(_ versions: Set<UUID>) async throws -> Set<UUID> {
        let repo = SensitiveScopeRepository(database: database)
        var out = Set<UUID>()
        for v in versions {
            switch try await repo.effectiveLabel(for: SensitiveScopeTarget(kind: .sourceVersion, id: v)) {
            case .brokenLineage: out.insert(v)
            case .resolved(let label): if label.privileged { out.insert(v) }
            }
        }
        return out
    }

    /// The source versions the case authorizes now (its scope as it is today).
    func currentScope(_ caseID: UUID) async throws -> Set<UUID> {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        guard let record = try await InvestigationCaseRepository(database: database).fetch(caseID: caseID) else { throw CaseHistoryError.notFound }
        return Set(try await CaseRetrievalScopeResolver(evidence: EvidenceStore(database: database)).scope(for: record).authorizedSourceVersionIDs)
    }

    /// What was known at `moment`: the nearest recorded state at or before it — never a reconstruction.
    public func knownAt(caseID: UUID, _ moment: Date) async throws -> CaseKnownAt {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let base = try await baseline(caseID: caseID).effective
        if moment < base { return .notRecorded(baseline: base) }
        // Times are stored as seconds since 1970 in a REAL, so a time read back can differ from the one
        // written by a fraction of a microsecond: a state recorded at exactly this moment still counts.
        let list = try await checkpoints(caseID: caseID).filter { $0.erasedAt == nil && $0.recordedAt <= moment.addingTimeInterval(0.001) }
        guard let nearest = list.last else { return .noRecordedStateYet(baseline: base) }
        return .recorded(nearest, exact: abs(nearest.recordedAt.timeIntervalSince(moment)) < 0.001)
    }

    // MARK: Map history — versions, putting the cards back, a version as a saved view

    /// Every version of the case in the order it was written, each with its recorded content (nil when a person erasure cleared
    /// it, or when it no longer matches its digest — such a version is listed, never shown).
    public func versions(caseID: UUID) async throws -> [CaseMapVersion] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let list = try await checkpoints(caseID: caseID).sorted { $0.order < $1.order }
        var out: [CaseMapVersion] = []
        for s in list {
            var payload: CaseCheckpointPayload?
            var problem: String?
            if s.erasedAt != nil {
                problem = CaseHistoryError.erased(s.erasedReason ?? "erasure").localizedDescription
            } else if let json = try await database.query("SELECT payload_json FROM case_checkpoints WHERE id = ?;", [.uuid(s.id)]).first?.string(0),
                      StudioRecordRepository.sha256(Data(json.utf8)) == s.contentDigest {
                do { payload = try CaseCheckpointPayload.decode(json) } catch {
                    KalsmritikoshLog.app.error("Case version \(s.id.uuidString, privacy: .public) could not be read: \(error.localizedDescription, privacy: .public)")
                    problem = "This version could not be read."
                }
            } else {
                problem = CaseHistoryError.digestMismatch.localizedDescription
            }
            out.append(CaseMapVersion(summary: s, payload: payload, problem: problem))
        }
        return out
    }

    /// "Put the cards back as they were": every card of the case that the version placed goes back to that place (and pin), as
    /// one new layout batch ("restore") — then a new version is recorded at once, naming the version it came from. Nothing is
    /// rewritten: the earlier places stay in the layout log and Undo puts them back. Only the case's own map (not frames or the
    /// Story); cards no longer in the case are left out. Returns the places as they were before, the count, and the new version.
    public func restorePositions(caseID: UUID, versionID: UUID, actor: String, at date: Date = Date()) async throws -> CaseVersionRestore {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .read)
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseHistoryError.blankActor }
        let view = try await open(id: versionID, caseID: caseID)
        let live = await map.load(caseID: caseID, generation: 1)
        guard let p = live.projection else { throw CaseHistoryError.readFailed("the case map could not be read") }
        let now = try await map.repository.layout(caseID: caseID)
        var wanted: [CaseMapNodeID: CaseMapPlacement] = [:]
        var before: [CaseMapNodeID: CaseMapPlacement] = [:]
        for n in p.nodes {
            guard let place = view.payload.placements[n.id.key] else { continue }
            let target = CaseMapPlacement(point: CaseMapPoint(x: place.x, y: place.y), pinned: place.pinned)
            if now[n.id] != target { wanted[n.id] = target; before[n.id] = now[n.id] ?? live.placements[n.id] }
        }
        guard !wanted.isEmpty else { return CaseVersionRestore(moved: 0, before: [:], version: nil) }
        try await map.repository.savePlacements(caseID: caseID, wanted, kind: .restore, actor: who, at: date)
        let version = try await record(caseID: caseID, kind: .automatic, actor: who, at: date, restoredFrom: versionID)
        return CaseVersionRestore(moved: wanted.count, before: before, version: version)
    }

    /// "Save this version as a view": a saved view of the Overview that hides every item in the case now that was not in the
    /// version — so it shows what the case had then that is still in it. Positions are not part of a view.
    @discardableResult
    public func saveVersionAsView(caseID: UUID, versionID: UUID, name: String, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .read)
        let view = try await open(id: versionID, caseID: caseID)
        guard let p = await map.load(caseID: caseID, generation: 1).projection else { throw CaseHistoryError.readFailed("the case map could not be read") }
        let then = Set(view.payload.nodes.map(\.key))
        let hidden = p.nodes.map(\.id).filter { !then.contains($0.key) }.sorted()
        return try await map.repository.saveView(caseID: caseID, name: name, base: .overview, filter: CaseMapFilter(hidden: hidden), actor: actor, at: date)
    }
}

/// Map history — one version of the case map with its content (nil: erased or not readable, with the reason).
public nonisolated struct CaseMapVersion: Identifiable, Sendable {
    public let summary: CaseCheckpointSummary
    public let payload: CaseCheckpointPayload?
    public let problem: String?
    public var id: UUID { summary.id }
}

/// What "Put the cards back as they were" did: how many cards moved, where they were (for Undo), and the version it made.
public nonisolated struct CaseVersionRestore: Sendable {
    public let moved: Int
    public let before: [CaseMapNodeID: CaseMapPlacement]
    public let version: CaseCheckpointSummary?
}

// MARK: - Map history in the interface language (GUI walk 2026-12-12)
//
// The English above stays the record (exports, banners, tests, the version's own text). These are the same words for the
// screen, made at display time from the stored structured fields (the version's kind, its counts, the baseline date), so
// nothing stored changes and every version — old ones too — reads in the person's language.

public extension CaseCheckpointKind {
    var displayLabel: String {
        switch self {
        case .automatic: return String(localized: "history.kind.automatic", defaultValue: "Recorded by itself", table: "Shell", bundle: L10n.bundle, comment: "Map history: a version the app recorded by itself after a burst of work.")
        case .manual: return String(localized: "history.kind.manual", defaultValue: "Recorded on request", table: "Shell", bundle: L10n.bundle, comment: "Map history: a version the person asked to record.")
        case .milestone: return String(localized: "history.kind.milestone", defaultValue: "Milestone", table: "Shell", bundle: L10n.bundle, comment: "Map history: a named version.")
        }
    }
}

public extension CaseCheckpointSummary {
    /// `title` for the screen: the name or the kind in the interface language, and the date in its format.
    var displayTitle: String {
        (name.map { "“\($0)”" } ?? kind.displayLabel) + " — " + recordedAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(L10n.locale))
    }
}

public extension CaseHistoryBaseline {
    var displayLabel: String {
        let when = effective.formatted(Date.FormatStyle(date: .long, time: .shortened).locale(L10n.locale))
        return String(localized: "history.baseline", defaultValue: "Full map state not recorded before \(when). Earlier actions and decisions are in the case log; no earlier map is reconstructed.", table: "Shell", bundle: L10n.bundle, comment: "Map history: from when the map's versions are kept. The argument is a date and time.")
    }
}

public extension CaseVersionTrigger {
    /// One count in the interface language, with the language's plural forms.
    static func displayCount(_ key: String, _ n: Int) -> String? {
        switch key {
        case "documentsAdmitted": return String(localized: "history.count.documentsAdmitted", defaultValue: "\(n) documents admitted", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): documents admitted.")
        case "documentsExcluded": return String(localized: "history.count.documentsExcluded", defaultValue: "\(n) documents excluded", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): documents excluded.")
        case "linksDrawn": return String(localized: "history.count.linksDrawn", defaultValue: "\(n) links drawn", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): links drawn.")
        case "linksRevised": return String(localized: "history.count.linksRevised", defaultValue: "\(n) links revised", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): links revised.")
        case "linksWithdrawn": return String(localized: "history.count.linksWithdrawn", defaultValue: "\(n) links withdrawn", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): links withdrawn.")
        case "decisions": return String(localized: "history.count.decisions", defaultValue: "\(n) review decisions", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): review decisions.")
        case "questions": return String(localized: "history.count.questions", defaultValue: "\(n) questions recorded or decided", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): questions recorded or decided.")
        case "autofillUndone": return String(localized: "history.count.autofillUndone", defaultValue: "\(n) Auto-fills undone", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): Auto-fills undone.")
        case "linesDismissed": return String(localized: "history.count.linesDismissed", defaultValue: "\(n) automatic lines dismissed", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): automatic lines dismissed.")
        case "linesShown": return String(localized: "history.count.linesShown", defaultValue: "\(n) automatic lines shown again", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): automatic lines shown again.")
        case "cardsMoved": return String(localized: "history.count.cardsMoved", defaultValue: "\(n) cards moved", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): cards moved.")
        case "cardsArranged": return String(localized: "history.count.cardsArranged", defaultValue: "\(n) cards arranged", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): cards arranged.")
        case "cardsPinned": return String(localized: "history.count.cardsPinned", defaultValue: "\(n) cards pinned or unpinned", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): cards pinned or unpinned.")
        case "cardsPlaced": return String(localized: "history.count.cardsPlaced", defaultValue: "\(n) new cards placed", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): new cards placed.")
        case "cardsReset": return String(localized: "history.count.cardsReset", defaultValue: "\(n) cards' places forgotten (Reset view)", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): cards' places forgotten (Reset view).")
        case "cardsRestored": return String(localized: "history.count.cardsRestored", defaultValue: "\(n) cards put back as they were", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): cards put back as they were.")
        case "cardsUndone": return String(localized: "history.count.cardsUndone", defaultValue: "\(n) cards put back by Undo", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): cards put back by Undo.")
        case "caseLog": return String(localized: "history.count.caseLog", defaultValue: "\(n) other case log entries", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — a count (plural forms): other case log entries.")
        case "autofill:chronology": return String(localized: "history.count.autofill.chronology", defaultValue: "Auto-fill added \(n) chronology entries", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — records Auto-fill added (plural forms): chronology entries.")
        case "autofill:person": return String(localized: "history.count.autofill.person", defaultValue: "Auto-fill added \(n) people", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — records Auto-fill added (plural forms): people.")
        case "autofill:money": return String(localized: "history.count.autofill.money", defaultValue: "Auto-fill added \(n) money records", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — records Auto-fill added (plural forms): money records.")
        case "autofill:exhibit": return String(localized: "history.count.autofill.exhibit", defaultValue: "Auto-fill added \(n) exhibits", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — records Auto-fill added (plural forms): exhibits.")
        case "autofill:task": return String(localized: "history.count.autofill.task", defaultValue: "Auto-fill added \(n) tasks", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — records Auto-fill added (plural forms): tasks.")
        case "autofill:issueLink": return String(localized: "history.count.autofill.issueLink", defaultValue: "Auto-fill added \(n) evidence links to issues", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — records Auto-fill added (plural forms): evidence links to issues.")
        case "autofill:statement": return String(localized: "history.count.autofill.statement", defaultValue: "Auto-fill added \(n) bank statements", table: "Shell", bundle: L10n.bundle, locale: L10n.locale, comment: "Map history: what made a version — records Auto-fill added (plural forms): bank statements.")
        default: return nil
        }
    }

    /// `lines` for the screen, in the same order; a count the screen has no words for keeps its English line.
    var displayLines: [String] {
        var out: [String] = []
        for w in Self.words {
            if w.key == "autofillAdded" {
                for (k, n) in counts.filter({ $0.key.hasPrefix("autofill:") && $0.value > 0 }).sorted(by: { $0.key < $1.key }) {
                    let kind = CaseAutoFillKind(rawValue: String(k.dropFirst(9)))?.label ?? "record"
                    out.append(Self.displayCount(k, n) ?? "Auto-fill added \(n) \(n == 1 ? kind : Self.plural(kind))")
                }
                continue
            }
            guard let n = counts[w.key], n > 0 else { continue }
            out.append(Self.displayCount(w.key, n) ?? "\(n) \(n == 1 ? w.one : w.many)")
        }
        return out
    }

    /// `summary` for the screen.
    var displaySummary: String {
        let l = displayLines
        if l.isEmpty {
            return restoredFrom != nil
                ? String(localized: "history.summary.restored", defaultValue: "Cards put back as they were in an earlier version", table: "Shell", bundle: L10n.bundle, comment: "Map history: what made a version.")
                : String(localized: "history.summary.none", defaultValue: "No change counted (the first version, or a change outside the map)", table: "Shell", bundle: L10n.bundle, comment: "Map history: what made a version.")
        }
        return l.formatted(.list(type: .and, width: .narrow).locale(L10n.locale))
    }
}
