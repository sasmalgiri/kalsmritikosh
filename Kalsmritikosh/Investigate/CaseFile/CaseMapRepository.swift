//
//  CaseMapRepository.swift
//  Kalsmritikosh
//
//  Living case map, M2/M3 (schema v171): the only map state with no other canonical home — saved views,
//  item positions and pins, and the typed links an investigator draws — in the encrypted ledger, keyed by
//  stable item identity. It holds no copy of any case record. Also the map's two read helpers over
//  existing tables: the case's documents (logical source, version, name) and the case's revision fence.
//
//  An investigator link is written in ONE savepoint that checks, inside the write, that the case exists and
//  is not closed and that both ends are records of THIS case (target existence + parent-case membership).
//  A link is withdrawn with a reason, never edited (the v171 trigger refuses edits).
//

import Foundation
import os

public nonisolated enum CaseMapError: Error, Equatable, LocalizedError {
    case blank(String)
    case caseNotFound
    case caseClosed
    case notLinkable(String)
    case notInCase(String)
    case sameItem
    case linkNotFound
    case alreadyWithdrawn
    case notDrawable(String)
    case badPeriod
    /// Map story P4 (v229).
    case labelTooLong(Int)
    case sourceNotInCase
    case notAutomatic
    case notDismissed

    public var errorDescription: String? {
        switch self {
        case .labelTooLong(let n): return "The words on the line can be at most \(n) characters."
        case .sourceNotInCase: return "That passage is not in one of this case's documents. Choose a passage of the case, or “None — my own judgement”."
        case .notAutomatic: return "Only a line the app draws from the records can be dismissed here; withdraw your own link with a reason, or change the record a line comes from."
        case .notDismissed: return "That line is not dismissed."
        case .blank(let what): return "\(what) can't be empty."
        case .caseNotFound: return "The case was not found."
        case .caseClosed: return "The case is closed. Reopen it to change its links."
        case .notLinkable(let what): return "A map link can't point at \(what); link its documents or the question instead."
        case .notInCase(let what): return "That \(what) is not part of this case."
        case .sameItem: return "A link needs two different items."
        case .linkNotFound: return "The link was not found."
        case .alreadyWithdrawn: return "The link is already withdrawn."
        case .badPeriod: return "The period ends before it starts. Check the two dates."
        case .notDrawable(let what): return "A “\(what)” link is not drawn by hand: use Place in frame for a branch, or the identity review for a possible same person."
        }
    }
}

/// A saved view of the case map: a name, the built-in view it starts from, its filters and its place.
public nonisolated struct CaseMapSavedView: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let caseID: UUID
    public var name: String
    public var base: CaseMapViewKind
    public var filter: CaseMapFilter
    public var ordinal: Int
    public let createdBy: String
    public let createdAt: Date
    public var updatedAt: Date
    /// DATA-07: set when the stored filters could not be read (a newer or damaged value). The view is then shown with
    /// this note and NO filter is silently assumed to be the person's choice.
    public var filterProblem: String? = nil
}

/// Where an item sits on the map (world coordinates) and whether the person pinned it.
public nonisolated struct CaseMapPlacement: Equatable, Sendable, Codable {
    public var point: CaseMapPoint
    public var pinned: Bool
    public init(point: CaseMapPoint, pinned: Bool = false) { self.point = point; self.pinned = pinned }
}

/// Map history (v231) — what one layout change did to a card.
public nonisolated enum CaseMapLayoutChange: String, Sendable, CaseIterable, Codable {
    /// The app gave a new card its first place.
    case placed
    case move, pin, unpin, arrange
    /// "Reset view" removed the card's place.
    case reset
    /// "Put the cards back as they were" (a version's places).
    case restore
    /// Undo put the card back.
    case undo
    public var label: String {
        switch self {
        case .placed: return "placed by the app"
        case .move: return "moved"
        case .pin: return "pinned"
        case .unpin: return "unpinned"
        case .arrange: return "arranged"
        case .reset: return "place forgotten by Reset view"
        case .restore: return "put back as it was"
        case .undo: return "put back by Undo"
        }
    }
}

/// Map history (v231) — one card's change in the layout log: where it went (nil: its place was forgotten) and where it was
/// (nil: it had no stored place).
public nonisolated struct CaseMapLayoutEvent: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let caseID: UUID
    public let batchID: UUID
    public let frame: String
    public let node: CaseMapNodeID
    public let kind: CaseMapLayoutChange
    public let after: CaseMapPlacement?
    public let before: CaseMapPlacement?
    public let recordedBy: String
    public let recordedAt: Date
}

public actor CaseMapRepository {
    let database: Database
    public init(database: Database) { self.database = database }

    // MARK: Saved views

    public func views(caseID: UUID) async throws -> [CaseMapSavedView] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await database.query("""
            SELECT id, case_id, name, base_view, filters_json, ordinal, created_by, created_at, updated_at
            FROM case_map_views WHERE case_id = ? ORDER BY ordinal ASC, created_at ASC, rowid ASC;
            """, [.uuid(caseID)]).compactMap { r in
            guard let id = r.uuid(0), let c = r.uuid(1), let name = r.string(2), let base = r.string(3).flatMap(CaseMapViewKind.init(rawValue:)),
                  let by = r.string(6), let at = r.date(7), let up = r.date(8) else { return nil }
            let (filter, problem) = CaseMapFilter.decodeChecked(r.string(4))
            if let problem {
                KalsmritikoshLog.app.error("Case map: saved view \(id.uuidString, privacy: .public) has unreadable filters: \(problem, privacy: .public)")
            }
            return CaseMapSavedView(id: id, caseID: c, name: name, base: base, filter: filter,
                                    ordinal: Int(r.int(5) ?? 0), createdBy: by, createdAt: at, updatedAt: up, filterProblem: problem)
        }
    }

    /// Save a new view or update one (name, base, filters, order). Views hold references and settings only.
    @discardableResult
    public func saveView(caseID: UUID, id: UUID? = nil, name: String, base: CaseMapViewKind, filter: CaseMapFilter,
                         ordinal: Int? = nil, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .read)
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw CaseMapError.blank("The view's name") }
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseMapError.blank("Who saved it") }
        let viewID = id ?? UUID()
        let json = filter.encoded()
        try await database.withSavepoint("cmview_\(viewID.uuidString.prefix(8))") { db in
            guard try db.query("SELECT 1 FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first != nil else { throw CaseMapError.caseNotFound }
            // S5 (TIME-04) — the view as it was, kept with the change (work history), in this savepoint.
            let capture = CaseRecordCapture.mapView(viewID)
            let before = try CaseRecordRevisions.rowJSON(db, capture)
            if let existing = try db.query("SELECT case_id FROM case_map_views WHERE id = ?;", [.uuid(viewID)]).first {
                guard existing.uuid(0) == caseID else { throw CaseMapError.notInCase("view") }
                try db.exec("UPDATE case_map_views SET name = ?, base_view = ?, filters_json = ?, ordinal = coalesce(?, ordinal), updated_at = ? WHERE id = ?;",
                            [.text(clean), .text(base.rawValue), .text(json), ordinal.map { .integer(Int64($0)) } ?? .null, .date(date), .uuid(viewID)])
            } else {
                let stored = Int(try db.query("SELECT coalesce(MAX(ordinal), -1) + 1 FROM case_map_views WHERE case_id = ?;", [.uuid(caseID)]).first?.int(0) ?? 0)
                let next = ordinal ?? stored
                try db.exec("""
                    INSERT INTO case_map_views (id, case_id, name, base_view, filters_json, ordinal, created_by, created_at, updated_at)
                    VALUES (?,?,?,?,?,?,?,?,?);
                    """, [.uuid(viewID), .uuid(caseID), .text(clean), .text(base.rawValue), .text(json), .integer(Int64(next)), .text(who), .date(date), .date(date)])
            }
            try CaseRecordRevisions.logDisplayChange(db, caseID: caseID, actor: who, action: before == nil ? "mapViewSaved" : "mapViewChanged",
                                                     detail: clean, capture: capture, before: before, at: date)
        }
        return viewID
    }

    /// Remove a saved view (display settings only; no case record is touched). S5 (TIME-04): the view as it was is kept in
    /// the case's work history; `actor` names who removed it.
    public func deleteView(caseID: UUID, id: UUID, actor: String = "the investigator", at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .read)
        try await database.withSavepoint("cmviewx_\(id.uuidString.prefix(8))") { db in
            let capture = CaseRecordCapture.mapView(id)
            let before = try db.query("SELECT 1 FROM case_map_views WHERE id = ? AND case_id = ?;", [.uuid(id), .uuid(caseID)]).isEmpty ? nil : try CaseRecordRevisions.rowJSON(db, capture)
            try db.exec("DELETE FROM case_map_views WHERE id = ? AND case_id = ?;", [.uuid(id), .uuid(caseID)])
            if before != nil {
                let who = actor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "the investigator" : actor
                try CaseRecordRevisions.logDisplayChange(db, caseID: caseID, actor: who, action: "mapViewRemoved", detail: nil, capture: capture, before: before, at: date)
            }
        }
    }

    // MARK: Layout
    //
    // v176 (GRAPH-03): positions are kept per frame — `frame` is the frame's key (its anchor's identity key), and the
    // case's own map is the root frame ''. One canonical record can therefore sit in several frames, each with its own
    // position; the record itself is stored once.

    /// The positions stored for one frame of the case (the root frame by default).
    public func layout(caseID: UUID, frame: String = "") async throws -> [CaseMapNodeID: CaseMapPlacement] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        var out: [CaseMapNodeID: CaseMapPlacement] = [:]
        for r in try await database.query("SELECT record_kind, record_id, x, y, pinned FROM case_map_layout WHERE case_id = ? AND frame_key = ?;",
                                          [.uuid(caseID), .text(frame)]) {
            guard let kind = r.string(0).flatMap(CaseMapRecordKind.init(rawValue:)), let rid = r.string(1),
                  let x = r.double(2), let y = r.double(3) else { continue }
            out[CaseMapNodeID(caseID: caseID, kind: kind, recordID: rid)] = CaseMapPlacement(point: CaseMapPoint(x: x, y: y), pinned: (r.int(4) ?? 0) == 1)
        }
        return out
    }

    /// Store positions (and pins) for the given items in one frame (the root frame by default), in one savepoint. Geometry only.
    /// Map history (v231): every card whose place or pin really changes is also written to the append-only layout log, with
    /// where it was before, as one batch (`kind` names the gesture; nil: a move, a pin or unpin, or "placed" for a card with no
    /// stored place yet). Returns the batch id (nil when nothing changed).
    @discardableResult
    public func savePlacements(caseID: UUID, frame: String = "", _ placements: [CaseMapNodeID: CaseMapPlacement], kind: CaseMapLayoutChange? = nil,
                               actor: String = CaseMapRepository.personActor, at date: Date = Date()) async throws -> UUID? {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: nil, .read)
        guard !placements.isEmpty else { return nil }
        let rows = placements.filter { $0.key.caseID == caseID }.sorted { $0.key < $1.key }
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Self.personActor : actor
        let batch = UUID()
        return try await database.withSavepoint("cmlayout_\(batch.uuidString.prefix(8))") { db in
            // Late work cannot recreate an erased case's map state.
            guard try db.query("SELECT 1 FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first != nil else { throw CaseMapError.caseNotFound }
            let logs = try Self.hasLayoutLog(db)
            var logged = 0
            for (id, p) in rows {
                let before = logs ? try Self.stored(db, caseID: caseID, frame: frame, id) : nil
                try db.exec("""
                    INSERT INTO case_map_layout (case_id, frame_key, record_kind, record_id, x, y, pinned, updated_at) VALUES (?,?,?,?,?,?,?,?)
                    ON CONFLICT(case_id, frame_key, record_kind, record_id) DO UPDATE SET x = excluded.x, y = excluded.y, pinned = excluded.pinned, updated_at = excluded.updated_at;
                    """, [.uuid(caseID), .text(frame), .text(id.kind.rawValue), .text(id.recordID), .real(p.point.x), .real(p.point.y), .bool(p.pinned), .date(date)])
                guard logs, before != p else { continue }
                let change = kind ?? (before == nil ? .placed : (before?.point == p.point && before?.pinned != p.pinned ? (p.pinned ? .pin : .unpin) : .move))
                try Self.logLayout(db, caseID: caseID, batch: batch, frame: frame, id, change, after: p, before: before, by: who, at: date)
                logged += 1
            }
            return logged > 0 ? batch : nil
        }
    }

    /// "Reset view": forget the case's positions and pins — every frame's, or one frame's (no case record is touched). Map
    /// history (v231): every place it removes is written to the layout log first ("reset", with where the card was), so a reset
    /// is a version like any other and "Put the cards back as they were" can bring the places back. Returns how many it removed.
    @discardableResult
    public func resetLayout(caseID: UUID, frame: String? = nil, actor: String = CaseMapRepository.personActor, at date: Date = Date()) async throws -> Int {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: nil, .read)
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Self.personActor : actor
        let batch = UUID()
        return try await database.withSavepoint("cmreset_\(batch.uuidString.prefix(8))") { db in
            let filter = frame == nil ? "case_id = ?" : "case_id = ? AND frame_key = ?"
            let binds: [SQLValue] = frame.map { [.uuid(caseID), .text($0)] } ?? [.uuid(caseID)]
            let removed = try db.query("SELECT frame_key, record_kind, record_id, x, y, pinned FROM case_map_layout WHERE \(filter) ORDER BY frame_key, record_kind, record_id;", binds)
            if try Self.hasLayoutLog(db), try db.query("SELECT 1 FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first != nil {
                for r in removed {
                    guard let f = r.string(0), let kind = r.string(1).flatMap(CaseMapRecordKind.init(rawValue:)), let rid = r.string(2),
                          let x = r.double(3), let y = r.double(4) else { continue }
                    try Self.logLayout(db, caseID: caseID, batch: batch, frame: f, CaseMapNodeID(caseID: caseID, kind: kind, recordID: rid), .reset,
                                       after: nil, before: CaseMapPlacement(point: CaseMapPoint(x: x, y: y), pinned: (r.int(5) ?? 0) == 1), by: who, at: date)
                }
            }
            try db.exec("DELETE FROM case_map_layout WHERE \(filter);", binds)
            return removed.count
        }
    }

    // MARK: Map history — the layout log (v231 case_map_layout_events)

    /// Who a layout change is written under when the person's name is not passed (the map's own gestures pass it).
    public nonisolated static let personActor = "the investigator"
    /// The app placing a new card for the first time (no person moved it).
    public nonisolated static let appActor = "the app (new cards placed)"

    static func hasLayoutLog(_ db: isolated Database) throws -> Bool {
        !(try db.query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'case_map_layout_events';", []).isEmpty)
    }

    static func stored(_ db: isolated Database, caseID: UUID, frame: String, _ id: CaseMapNodeID) throws -> CaseMapPlacement? {
        guard let r = try db.query("SELECT x, y, pinned FROM case_map_layout WHERE case_id = ? AND frame_key = ? AND record_kind = ? AND record_id = ?;",
                                   [.uuid(caseID), .text(frame), .text(id.kind.rawValue), .text(id.recordID)]).first,
              let x = r.double(0), let y = r.double(1) else { return nil }
        return CaseMapPlacement(point: CaseMapPoint(x: x, y: y), pinned: (r.int(2) ?? 0) == 1)
    }

    static func logLayout(_ db: isolated Database, caseID: UUID, batch: UUID, frame: String, _ id: CaseMapNodeID, _ kind: CaseMapLayoutChange,
                          after: CaseMapPlacement?, before: CaseMapPlacement?, by who: String, at date: Date) throws {
        try db.exec("""
            INSERT INTO case_map_layout_events (id, case_id, batch_id, frame_key, record_kind, record_id, kind, x, y, pinned, before_x, before_y, before_pinned,
                                                recorded_by, recorded_at)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
            """, [.uuid(UUID()), .uuid(caseID), .uuid(batch), .text(frame), .text(id.kind.rawValue), .text(id.recordID), .text(kind.rawValue),
                  after.map { .real($0.point.x) } ?? .null, after.map { .real($0.point.y) } ?? .null, after.map { .bool($0.pinned) } ?? .null,
                  before.map { .real($0.point.x) } ?? .null, before.map { .real($0.point.y) } ?? .null, before.map { .bool($0.pinned) } ?? .null,
                  .text(who), .date(date)])
    }

    /// The case's layout log, oldest first (`since`: only events after that moment).
    public func layoutEvents(caseID: UUID, since: Date? = nil) async throws -> [CaseMapLayoutEvent] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await database.withSavepoint("cmlayoutlog_\(UUID().uuidString.prefix(8))") { db in
            guard try Self.hasLayoutLog(db) else { return [] }
            return try db.query("""
                SELECT id, batch_id, frame_key, record_kind, record_id, kind, x, y, pinned, before_x, before_y, before_pinned, recorded_by, recorded_at
                FROM case_map_layout_events WHERE case_id = ? AND recorded_at > ? ORDER BY recorded_at ASC, rowid ASC;
                """, [.uuid(caseID), since.map { .date($0) } ?? .real(-1)]).compactMap { Self.layoutEvent($0, caseID: caseID) }
        }
    }

    nonisolated static func layoutEvent(_ r: SQLRow, caseID: UUID) -> CaseMapLayoutEvent? {
        guard let id = r.uuid(0), let batch = r.uuid(1), let frame = r.string(2), let kind = r.string(3).flatMap(CaseMapRecordKind.init(rawValue:)),
              let rid = r.string(4), let change = r.string(5).flatMap(CaseMapLayoutChange.init(rawValue:)), let by = r.string(12), let at = r.date(13) else { return nil }
        func place(_ x: Int) -> CaseMapPlacement? {
            guard let px = r.double(x), let py = r.double(x + 1) else { return nil }
            return CaseMapPlacement(point: CaseMapPoint(x: px, y: py), pinned: (r.int(x + 2) ?? 0) == 1)
        }
        return CaseMapLayoutEvent(id: id, caseID: caseID, batchID: batch, frame: frame, node: CaseMapNodeID(caseID: caseID, kind: kind, recordID: rid),
                                  kind: change, after: place(6), before: place(9), recordedBy: by, recordedAt: at)
    }

    /// Where the case's layout log stands (its row count and newest row): a version records it, so a version is due when it
    /// moved even if no case record changed. "-" on a ledger before v231.
    static func layoutMark(_ db: isolated Database, caseID: UUID) throws -> String {
        guard try hasLayoutLog(db) else { return "-" }
        let r = try db.query("SELECT COUNT(*), coalesce(MAX(rowid), 0) FROM case_map_layout_events WHERE case_id = ?;", [.uuid(caseID)]).first
        return "\(r?.int(0) ?? 0):\(r?.int(1) ?? 0)"
    }

    // MARK: Investigator links

    public func links(caseID: UUID) async throws -> [CaseMapInvestigatorLink] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await database.query("""
            SELECT id, case_id, link_type, from_kind, from_id, to_kind, to_id, rationale, created_by, created_at, withdrawn_by, withdrawn_at, withdrawn_reason,
                   certainty, valid_from, valid_to, valid_text, revises_link_id, source_version_id, object_id, block_id, quote, label
            FROM case_map_links WHERE case_id = ? ORDER BY created_at ASC, rowid ASC;
            """, [.uuid(caseID)]).compactMap { r in
            guard let id = r.uuid(0), let c = r.uuid(1), let type = r.string(2).flatMap(CaseMapLinkType.init(rawValue:)),
                  let fk = r.string(3).flatMap(CaseMapRecordKind.init(rawValue:)), let fid = r.string(4),
                  let tk = r.string(5).flatMap(CaseMapRecordKind.init(rawValue:)), let tid = r.string(6),
                  let why = r.string(7), let by = r.string(8), let at = r.date(9) else { return nil }
            var link = CaseMapInvestigatorLink(id: id, caseID: c, type: type, from: CaseMapNodeID(caseID: c, kind: fk, recordID: fid),
                                               to: CaseMapNodeID(caseID: c, kind: tk, recordID: tid), rationale: why, createdBy: by, createdAt: at,
                                               withdrawnBy: r.string(10), withdrawnAt: r.date(11), withdrawnReason: r.string(12))
            // v179 — certainty (an unreadable or missing value is "not stated", never upgraded), validity and revision.
            link.certainty = r.string(13).flatMap(CaseMapCertainty.init(rawValue:)) ?? .notStated
            let validity = CaseMapValidity(from: r.date(14), to: r.date(15), text: r.string(16))
            link.validity = validity.isRecorded ? validity : nil
            link.revisesLinkID = r.uuid(17)
            // v229 — the passage it rests on (none: the person's own judgement) and the person's own words on the line.
            if !r.isNull(18) || !r.isNull(19) || !r.isNull(20) || !r.isNull(21) {
                link.source = CaseMapSourceRef(sourceVersionID: r.uuid(18), objectID: r.uuid(19), blockID: r.uuid(20), documentName: nil, quote: r.string(21))
            }
            link.label = r.string(22)
            return link
        }
    }

    /// The most characters a link's label may hold (v229 CHECK).
    public nonisolated static let labelLimit = 80

    /// v229 — a source and a label checked before a write: the label is trimmed and at most 80 characters (nil when blank); a
    /// source names a version of this case's documents (checked inside the write) and some words or a passage.
    nonisolated static func cleaned(label: String?) throws -> String? {
        guard let t = label?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        guard t.count <= labelLimit else { throw CaseMapError.labelTooLong(labelLimit) }
        return t
    }

    static func checkSource(_ db: isolated Database, _ source: CaseMapSourceRef?, caseID: UUID) throws {
        guard let s = source else { return }
        guard let v = s.sourceVersionID else { throw CaseMapError.sourceNotInCase }
        guard try CaseFileRepository.versionInCase(db, v, caseID: caseID) else { throw CaseMapError.sourceNotInCase }
        guard s.positionAvailable else { throw CaseMapError.blank("The words where it is said") }
    }

    static func sourceBinds(_ source: CaseMapSourceRef?) -> [SQLValue] {
        guard let s = source else { return [.null, .null, .null, .null] }
        let quote = s.quote?.trimmingCharacters(in: .whitespacesAndNewlines)
        return [s.sourceVersionID.map { .uuid($0) } ?? .null, s.objectID.map { .uuid($0) } ?? .null, s.blockID.map { .uuid($0) } ?? .null,
                quote.flatMap { $0.isEmpty ? nil : SQLValue.text($0) } ?? .null]
    }

    /// Draw a typed link between two items of the case, with the reason. Checked inside the write: the case
    /// exists and is open, both ends are linkable records that belong to this case. Map story P4 (v229): `source` is where it
    /// is said — a passage of one of this case's documents ("None — my own judgement": nil); `label` the person's own words
    /// on the line (at most 80 characters).
    @discardableResult
    public func addLink(caseID: UUID, type: CaseMapLinkType, from: CaseMapNodeID, to: CaseMapNodeID, rationale: String,
                        certainty: CaseMapCertainty = .notStated, validity: CaseMapValidity? = nil,
                        source: CaseMapSourceRef? = nil, label: String? = nil,
                        actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let why = rationale.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !why.isEmpty else { throw CaseMapError.blank("The reason for the link") }
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseMapError.blank("Who drew the link") }
        guard from != to else { throw CaseMapError.sameItem }
        guard type.drawable else { throw CaseMapError.notDrawable(type.label) }
        for end in [from, to] {
            guard end.caseID == caseID else { throw CaseMapError.notInCase("item") }
            guard CaseMapRecordKind.linkable.contains(end.kind) else { throw CaseMapError.notLinkable(end.kind.rawValue) }
        }
        if let v = validity, let a = v.from, let b = v.to, b < a { throw CaseMapError.badPeriod }
        let label = try Self.cleaned(label: label)
        let id = UUID()
        let valid = validity?.isRecorded == true ? validity : nil
        try await database.withSavepoint("cmlink_\(id.uuidString.prefix(8))") { db in
            guard let status = try db.query("SELECT status FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first?.string(0) else {
                throw CaseMapError.caseNotFound
            }
            guard status != InvestigationCaseStatus.closed.rawValue else { throw CaseMapError.caseClosed }
            // S16 (ARCH-09) — an AI effect applying this link is checked again inside the link's own savepoint.
            try CaseApplyRecheck.run(db, caseID: caseID)
            for end in [from, to] { guard try Self.belongs(db, end, caseID: caseID) else { throw CaseMapError.notInCase(end.kind.rawValue) } }
            try Self.checkSource(db, source, caseID: caseID)
            if source != nil || label != nil {
                try db.exec("""
                    INSERT INTO case_map_links (id, case_id, link_type, from_kind, from_id, to_kind, to_id, rationale, created_by, created_at,
                                                certainty, valid_from, valid_to, valid_text, source_version_id, object_id, block_id, quote, label)
                    VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                    """, [.uuid(id), .uuid(caseID), .text(type.rawValue), .text(from.kind.rawValue), .text(from.recordID),
                          .text(to.kind.rawValue), .text(to.recordID), .text(why), .text(who), .date(date),
                          certainty == .notStated && valid == nil ? .null : .text(certainty.rawValue),
                          valid?.from.map { .date($0) } ?? .null, valid?.to.map { .date($0) } ?? .null,
                          valid?.text.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : SQLValue.text($0) } ?? .null]
                          + Self.sourceBinds(source) + [label.map { .text($0) } ?? .null])
                return
            }
            // A link with no stated certainty or period is the v171 row (its v179 columns stay NULL: "not stated").
            if certainty == .notStated && valid == nil {
                try db.exec("""
                    INSERT INTO case_map_links (id, case_id, link_type, from_kind, from_id, to_kind, to_id, rationale, created_by, created_at)
                    VALUES (?,?,?,?,?,?,?,?,?,?);
                    """, [.uuid(id), .uuid(caseID), .text(type.rawValue), .text(from.kind.rawValue), .text(from.recordID),
                          .text(to.kind.rawValue), .text(to.recordID), .text(why), .text(who), .date(date)])
                return
            }
            try db.exec("""
                INSERT INTO case_map_links (id, case_id, link_type, from_kind, from_id, to_kind, to_id, rationale, created_by, created_at,
                                            certainty, valid_from, valid_to, valid_text)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(caseID), .text(type.rawValue), .text(from.kind.rawValue), .text(from.recordID),
                      .text(to.kind.rawValue), .text(to.recordID), .text(why), .text(who), .date(date),
                      .text(certainty.rawValue), valid?.from.map { .date($0) } ?? .null, valid?.to.map { .date($0) } ?? .null,
                      valid?.text.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : SQLValue.text($0) } ?? .null])
        }
        return id
    }

    /// GRAPH-08 — revise an investigator link: a NEW link (its type, reason, certainty or period changed) that names the
    /// one it revises, and the earlier link withdrawn with the reason — in one savepoint, so both happen or neither. The
    /// earlier link stays in the ledger; the chain is the link's history. The ends stay the same records.
    /// Map story P4 — a revision keeps the passage and the label of the link it revises unless `keepsSourceAndLabel` is false,
    /// when `source` and `label` are the revision's own (nil: none).
    @discardableResult
    public func reviseLink(caseID: UUID, id old: UUID, type: CaseMapLinkType, rationale: String, certainty: CaseMapCertainty,
                           validity: CaseMapValidity?, reason: String, source: CaseMapSourceRef? = nil, label: String? = nil,
                           keepsSourceAndLabel: Bool = true, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let why = rationale.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !why.isEmpty else { throw CaseMapError.blank("The reason for the link") }
        let because = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !because.isEmpty else { throw CaseMapError.blank("Why it is revised") }
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseMapError.blank("Who revised it") }
        guard type.drawable else { throw CaseMapError.notDrawable(type.label) }
        if let v = validity, let a = v.from, let b = v.to, b < a { throw CaseMapError.badPeriod }
        let newLabel = keepsSourceAndLabel ? nil : try Self.cleaned(label: label)
        let valid = validity?.isRecorded == true ? validity : nil
        let id = UUID()
        try await database.withSavepoint("cmrev_\(id.uuidString.prefix(8))") { db in
            guard let status = try db.query("SELECT status FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first?.string(0) else { throw CaseMapError.caseNotFound }
            guard status != InvestigationCaseStatus.closed.rawValue else { throw CaseMapError.caseClosed }
            guard let r = try db.query("""
                SELECT from_kind, from_id, to_kind, to_id, withdrawn_at, source_version_id, object_id, block_id, quote, label
                FROM case_map_links WHERE id = ? AND case_id = ?;
                """, [.uuid(old), .uuid(caseID)]).first,
                  let fk = r.string(0).flatMap(CaseMapRecordKind.init(rawValue:)), let fid = r.string(1),
                  let tk = r.string(2).flatMap(CaseMapRecordKind.init(rawValue:)), let tid = r.string(3) else { throw CaseMapError.linkNotFound }
            guard r.isNull(4) else { throw CaseMapError.alreadyWithdrawn }
            let from = CaseMapNodeID(caseID: caseID, kind: fk, recordID: fid), to = CaseMapNodeID(caseID: caseID, kind: tk, recordID: tid)
            for end in [from, to] { guard try Self.belongs(db, end, caseID: caseID) else { throw CaseMapError.notInCase(end.kind.rawValue) } }
            let sourceBinds: [SQLValue]
            let labelBind: SQLValue
            if keepsSourceAndLabel {
                sourceBinds = [Self.col(r, 5), Self.col(r, 6), Self.col(r, 7), Self.col(r, 8)]
                labelBind = Self.col(r, 9)
            } else {
                try Self.checkSource(db, source, caseID: caseID)
                sourceBinds = Self.sourceBinds(source)
                labelBind = newLabel.map { .text($0) } ?? .null
            }
            try db.exec("UPDATE case_map_links SET withdrawn_by = ?, withdrawn_at = ?, withdrawn_reason = ? WHERE id = ?;",
                        [.text(who), .date(date), .text("Revised: " + because), .uuid(old)])
            try db.exec("""
                INSERT INTO case_map_links (id, case_id, link_type, from_kind, from_id, to_kind, to_id, rationale, created_by, created_at,
                                            certainty, valid_from, valid_to, valid_text, revises_link_id, source_version_id, object_id, block_id, quote, label)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(caseID), .text(type.rawValue), .text(from.kind.rawValue), .text(from.recordID), .text(to.kind.rawValue),
                      .text(to.recordID), .text(why), .text(who), .date(date), .text(certainty.rawValue),
                      valid?.from.map { .date($0) } ?? .null, valid?.to.map { .date($0) } ?? .null,
                      valid?.text.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : SQLValue.text($0) } ?? .null, .uuid(old)]
                      + sourceBinds + [labelBind])
        }
        return id
    }

    /// Map story P4 — Undo of a revision: the revision is withdrawn with the reason "Undone" and the link it revised is drawn
    /// again as a new link with exactly its type, reason, certainty, period, passage and label (it names the undone revision,
    /// so the chain stays readable). Nothing is edited or deleted. Returns the restored link's id.
    @discardableResult
    public func undoRevision(caseID: UUID, revision: UUID, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseMapError.blank("Who undid it") }
        let id = UUID()
        try await database.withSavepoint("cmundo_\(id.uuidString.prefix(8))") { db in
            guard let status = try db.query("SELECT status FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first?.string(0) else { throw CaseMapError.caseNotFound }
            guard status != InvestigationCaseStatus.closed.rawValue else { throw CaseMapError.caseClosed }
            guard let rev = try db.query("SELECT withdrawn_at, revises_link_id FROM case_map_links WHERE id = ? AND case_id = ?;", [.uuid(revision), .uuid(caseID)]).first
            else { throw CaseMapError.linkNotFound }
            guard rev.isNull(0) else { throw CaseMapError.alreadyWithdrawn }
            guard let prior = rev.uuid(1), let p = try db.query("""
                SELECT link_type, from_kind, from_id, to_kind, to_id, rationale, certainty, valid_from, valid_to, valid_text,
                       source_version_id, object_id, block_id, quote, label
                FROM case_map_links WHERE id = ? AND case_id = ?;
                """, [.uuid(prior), .uuid(caseID)]).first else { throw CaseMapError.linkNotFound }
            try db.exec("UPDATE case_map_links SET withdrawn_by = ?, withdrawn_at = ?, withdrawn_reason = ? WHERE id = ?;",
                        [.text(who), .date(date), .text(Self.undoneReason), .uuid(revision)])
            try db.exec("""
                INSERT INTO case_map_links (id, case_id, link_type, from_kind, from_id, to_kind, to_id, rationale, created_by, created_at,
                                            certainty, valid_from, valid_to, valid_text, revises_link_id, source_version_id, object_id, block_id, quote, label)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(caseID), Self.col(p, 0), Self.col(p, 1), Self.col(p, 2), Self.col(p, 3), Self.col(p, 4), Self.col(p, 5), .text(who), .date(date),
                      Self.col(p, 6), Self.col(p, 7), Self.col(p, 8), Self.col(p, 9), .uuid(revision), Self.col(p, 10), Self.col(p, 11), Self.col(p, 12), Self.col(p, 13), Self.col(p, 14)])
        }
        return id
    }

    /// A column's stored value as it is (NULL past the row's end), to copy a row's values unchanged.
    nonisolated static func col(_ r: SQLRow, _ i: Int) -> SQLValue { i < r.values.count ? r.values[i] : .null }

    /// The reason Undo writes on what it withdraws.
    public nonisolated static let undoneReason = "Undone"

    /// GRAPH-08 — a link's revision chain, newest first (the link itself, then each link it revised), from the ledger.
    public func linkHistory(caseID: UUID, id: UUID) async throws -> [CaseMapInvestigatorLink] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        let all = Dictionary(try await links(caseID: caseID).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var out: [CaseMapInvestigatorLink] = []
        var seen = Set<UUID>()
        var next: UUID? = id
        while let n = next, seen.insert(n).inserted, let l = all[n] { out.append(l); next = l.revisesLinkID }
        return out
    }

    /// Withdraw a link with the reason; it stays in the ledger, marked withdrawn.
    public func withdrawLink(caseID: UUID, id: UUID, reason: String, actor: String, at date: Date = Date()) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !why.isEmpty else { throw CaseMapError.blank("The reason for withdrawing it") }
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseMapError.blank("Who withdrew it") }
        try await database.withSavepoint("cmwd_\(id.uuidString.prefix(8))") { db in
            guard let row = try db.query("SELECT withdrawn_at FROM case_map_links WHERE id = ? AND case_id = ?;", [.uuid(id), .uuid(caseID)]).first else {
                throw CaseMapError.linkNotFound
            }
            guard row.isNull(0) else { throw CaseMapError.alreadyWithdrawn }
            if try db.query("SELECT status FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first?.string(0) == InvestigationCaseStatus.closed.rawValue {
                throw CaseMapError.caseClosed
            }
            try db.exec("UPDATE case_map_links SET withdrawn_by = ?, withdrawn_at = ?, withdrawn_reason = ? WHERE id = ?;",
                        [.text(who), .date(date), .text(why), .uuid(id)])
        }
    }

    // MARK: Map story P4 — automatic lines dismissed (v229 case_map_link_dismissals)

    /// Every dismissal and restoring of the case's automatic lines, oldest first (the latest per line holds).
    public func dismissals(caseID: UUID) async throws -> [CaseMapLinkDismissal] {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await database.query("""
            SELECT id, case_id, link_id, action, link_type, from_key, to_key, described, reason, recorded_by, recorded_at
            FROM case_map_link_dismissals WHERE case_id = ? ORDER BY recorded_at ASC, rowid ASC;
            """, [.uuid(caseID)]).compactMap { r in
            guard let id = r.uuid(0), let c = r.uuid(1), let lid = r.string(2), let a = r.string(3).flatMap(CaseMapLinkDismissal.Action.init(rawValue:)),
                  let from = r.string(5), let to = r.string(6), let described = r.string(7), let why = r.string(8), let by = r.string(9), let at = r.date(10)
            else { return nil }
            return CaseMapLinkDismissal(id: id, caseID: c, linkID: lid, action: a, type: r.string(4).flatMap(CaseMapLinkType.init(rawValue:)),
                                        fromKey: from, toKey: to, described: described, reason: why, recordedBy: by, recordedAt: at)
        }
    }

    /// "This automatic line is wrong…" — hide a line the app draws from the records, with the reason. Only a rule line can be
    /// dismissed (`link.assertedBy` is a rule); the record it comes from is not changed. Kept for ever (append-only).
    @discardableResult
    public func dismissLine(caseID: UUID, _ link: CaseMapLink, described: String, reason: String, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        guard case .rule = link.assertedBy else { throw CaseMapError.notAutomatic }
        return try await writeDismissal(caseID: caseID, link: link, action: .dismissed, described: described, reason: reason, actor: actor, at: date)
    }

    /// Show a dismissed automatic line again, with the reason (the dismissal stays in the record).
    @discardableResult
    public func restoreLine(caseID: UUID, _ d: CaseMapLinkDismissal, reason: String, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        guard CaseMapLinkDismissal.active(try await dismissals(caseID: caseID)).contains(where: { $0.linkID == d.linkID }) else { throw CaseMapError.notDismissed }
        let id = UUID()
        try await insertDismissal(id: id, caseID: caseID, linkID: d.linkID, action: .restored, type: d.type?.rawValue ?? "", from: d.fromKey, to: d.toKey,
                                  described: d.described, reason: reason, actor: actor, at: date)
        return id
    }

    /// CS6 (Deep Engineering §8.5) — "Not a name": a name found in the case's documents is marked as not a name, with the
    /// reason, who and when (append-only; the latest row per name holds). The ledger's entity and its mentions are unchanged.
    @discardableResult
    public func markNotAName(caseID: UUID, entity: CaseMapNodeID, name: String, reason: String, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        guard CaseMapStoryRules.isFoundName(entity), entity.caseID == caseID else { throw CaseMapError.notInCase("name") }
        let id = UUID()
        let caseKey = CaseMapNodeID(caseID: caseID, kind: .caseFile, recordID: caseID.uuidString.lowercased()).key
        try await insertDismissal(id: id, caseID: caseID, linkID: CaseMapFoundNameReview.dismissalID(entity: entity.recordID), action: .dismissed,
                                  type: CaseMapFoundNameReview.typeWord, from: entity.key, to: caseKey, described: "Not a name: \(name)",
                                  reason: reason, actor: actor, at: date)
        return id
    }

    /// Show a name marked "Not a name" again (the marking stays in the record, with this restoring after it).
    @discardableResult
    public func restoreName(caseID: UUID, _ d: CaseMapLinkDismissal, reason: String, actor: String, at date: Date = Date()) async throws -> UUID {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        guard d.linkID.hasPrefix(CaseMapFoundNameReview.linkPrefix),
              CaseMapFoundNameReview.activeRows(try await dismissals(caseID: caseID)).contains(where: { $0.linkID == d.linkID }) else { throw CaseMapError.notDismissed }
        let id = UUID()
        try await insertDismissal(id: id, caseID: caseID, linkID: d.linkID, action: .restored, type: CaseMapFoundNameReview.typeWord, from: d.fromKey, to: d.toKey,
                                  described: d.described, reason: reason, actor: actor, at: date)
        return id
    }

    private func writeDismissal(caseID: UUID, link: CaseMapLink, action: CaseMapLinkDismissal.Action, described: String, reason: String,
                                actor: String, at date: Date) async throws -> UUID {
        guard link.caseID == caseID else { throw CaseMapError.notInCase("line") }
        let id = UUID()
        try await insertDismissal(id: id, caseID: caseID, linkID: link.id, action: action, type: link.type.rawValue, from: link.from.key, to: link.to.key,
                                  described: described, reason: reason, actor: actor, at: date)
        return id
    }

    private func insertDismissal(id: UUID, caseID: UUID, linkID: String, action: CaseMapLinkDismissal.Action, type: String, from: String, to: String,
                                 described: String, reason: String, actor: String, at date: Date) async throws {
        try await CaseAccessPolicy.requireChange(database, caseID: caseID, actor: actor, .work)
        let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !why.isEmpty else { throw CaseMapError.blank("The reason") }
        let who = actor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !who.isEmpty else { throw CaseMapError.blank("Who did it") }
        try await database.withSavepoint("cmdis_\(id.uuidString.prefix(8))") { db in
            guard let status = try db.query("SELECT status FROM investigation_cases WHERE id = ?;", [.uuid(caseID)]).first?.string(0) else { throw CaseMapError.caseNotFound }
            guard status != InvestigationCaseStatus.closed.rawValue else { throw CaseMapError.caseClosed }
            try db.exec("""
                INSERT INTO case_map_link_dismissals (id, case_id, link_id, action, link_type, from_key, to_key, described, reason, recorded_by, recorded_at)
                VALUES (?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(caseID), .text(linkID), .text(action.rawValue), .text(type), .text(from), .text(to),
                      .text(String(described.prefix(300))), .text(why), .text(who), .date(date)])
        }
    }

    /// Target existence + parent-case membership for one link end (inside the write).
    static func belongs(_ db: isolated Database, _ end: CaseMapNodeID, caseID: UUID) throws -> Bool {
        let c = SQLValue.uuid(caseID)
        let r = SQLValue.text(end.recordID)
        // Stored ids are upper-case UUID strings; identity keeps them lower-case.
        let upper = SQLValue.text(end.recordID.uppercased())
        func exists(_ sql: String, _ binds: [SQLValue]) throws -> Bool { try db.query(sql, binds).first != nil }
        switch end.kind {
        case .caseFile: return end.recordID == caseID.uuidString.lowercased()
        case .allegation: return try exists("SELECT 1 FROM case_allegations WHERE case_id = ? AND id IN (?, ?);", [c, r, upper])
        case .person: return try exists("SELECT 1 FROM case_people WHERE case_id = ? AND removed_at IS NULL AND id IN (?, ?);", [c, r, upper])
        case .exhibit: return try exists("SELECT 1 FROM case_exhibits WHERE case_id = ? AND id IN (?, ?);", [c, r, upper])
        case .interview: return try exists("SELECT 1 FROM case_interviews WHERE case_id = ? AND id IN (?, ?);", [c, r, upper])
        case .addendum: return try exists("SELECT 1 FROM case_statement_addenda WHERE case_id = ? AND id IN (?, ?);", [c, r, upper])
        case .journal: return try exists("SELECT 1 FROM case_journal WHERE case_id = ? AND removed_at IS NULL AND id IN (?, ?);", [c, r, upper])
        case .hypothesis: return try exists("SELECT 1 FROM investigation_hypotheses WHERE case_id = ? AND id IN (?, ?);", [c, r, upper])
        case .request: return try exists("SELECT 1 FROM investigation_evidence_requests WHERE case_id = ? AND id IN (?, ?);", [c, r, upper])
        case .reportItem: return try exists("SELECT 1 FROM case_report_items WHERE case_id = ? AND id IN (?, ?);", [c, r, upper])
        case .task: return try exists("SELECT 1 FROM case_task_links WHERE case_id = ? AND task_id IN (?, ?);", [c, r, upper])
        case .report: return try exists("SELECT 1 FROM case_reports WHERE case_id = ? AND withdrawn_at IS NULL AND id IN (?, ?);", [c, r, upper])
        case .reportPoint: return try exists("SELECT 1 FROM case_report_points WHERE case_id = ? AND withdrawn_at IS NULL AND id IN (?, ?);", [c, r, upper])
        case .document:
            // A logical source in the case's scope (by the logical source or one of its versions).
            return try exists("""
                SELECT 1 FROM investigation_case_sources s WHERE s.case_id = ? AND s.in_scope = 1
                  AND (s.source_ref IN (?, ?) OR s.source_ref IN (SELECT id FROM source_versions WHERE logical_source_id IN (?, ?))) LIMIT 1;
                """, [c, r, upper, r, upper])
        case .moneyAccount: return try exists("SELECT 1 FROM case_money_accounts WHERE case_id = ? AND withdrawn_at IS NULL AND id IN (?, ?);", [c, r, upper])
        case .moneyRecord: return try exists("SELECT 1 FROM case_money_records WHERE case_id = ? AND withdrawn_at IS NULL AND id IN (?, ?);", [c, r, upper])
        case .contradiction, .allegationEvidence, .hypothesisEvidence, .requestReceipt, .reviewDecision, .investigatorLink, .rule,
             .workLink, .qualification, .actionContract, .frameMember, .actionDependency, .moneyTransaction, .identityDecision, .accountRelation,
             .approval, .personAttribute, .ledgerEvent, .ledgerEntity, .entityMention, .ledgerRelationship, .emailMessage, .aiProposal:
            return false
        }
    }

    // MARK: S3 read helpers (CaseMapAdapters: coverage and omitted stores, read on demand)

    func tableNames() async throws -> [String] {
        try await database.query("SELECT name FROM sqlite_master WHERE type = 'table';", []).compactMap { $0.string(0) }
    }
    func countRows(_ sql: String, _ binds: [SQLValue]) async throws -> Int64? {
        try await database.query(sql, binds).first?.int(0)
    }
    func readRows(_ sql: String, _ binds: [SQLValue]) async throws -> [SQLRow] {
        try await database.query(sql, binds)
    }

    // MARK: Reads over existing tables

    /// The case's documents: for each source version in the case, its logical source, file name, whether it
    /// is the current version, and the document it was read into (from the existing object map).
    public func documents(versionIDs: Set<UUID>, objectsByVersion: [UUID: UUID]) async throws -> [CaseMapDocument] {
        guard !versionIDs.isEmpty else { return [] }
        let ids = versionIDs.sorted { $0.uuidString < $1.uuidString }
        // SRC-10 — the independence identity of each version's document (the law retrieval uses): an e-mail's thread
        // subject, else the version's content hash. A failed identity read leaves every document its own origin.
        var identities: [UUID: (emailSubject: String?, contentHash: String?)] = [:]
        do { identities = try await KnowledgeObjectRepository(database: database).independenceIdentities(for: Set(objectsByVersion.values)) } catch {
            KalsmritikoshLog.app.error("Case map: document identities not read, copies are not grouped: \(error.localizedDescription, privacy: .public)")
        }
        // S14 (QA-15) — a version in the case with no readable document: why it was not read (from its reading record).
        let unread = await UnreadSourceReason.reasons(for: Set(ids.filter { objectsByVersion[$0] == nil }), database: database)
        var out: [CaseMapDocument] = []
        for chunk in stride(from: 0, to: ids.count, by: 400).map({ Array(ids[$0..<min($0 + 400, ids.count)]) }) {
            let marks = chunk.map { _ in "?" }.joined(separator: ",")
            for r in try await database.query("SELECT id, logical_source_id, filename, is_current, content_hash FROM source_versions WHERE id IN (\(marks));", chunk.map { .uuid($0) }) {
                guard let v = r.uuid(0) else { continue }
                // A version with no logical source is its own document.
                let logical = r.uuid(1) ?? v
                let object = objectsByVersion[v]
                out.append(CaseMapDocument(sourceVersionID: v, logicalSourceID: logical, name: r.string(2), objectID: object,
                                           isCurrent: (r.int(3) ?? 1) == 1,
                                           independenceKey: Self.independenceKey(subject: object.flatMap { identities[$0]?.emailSubject }, contentHash: r.string(4)),
                                           notReadReason: object == nil ? unread[v] : nil))
            }
        }
        return out
    }

    /// SRC-10 — "thread:" + the normalised subject for a message, else "content:" + the content hash; nil when neither.
    nonisolated static func independenceKey(subject: String?, contentHash: String?) -> String? {
        if let subject {
            let thread = LedgerSourceIndependenceKeyProvider.threadKey(subject: subject)
            if !thread.isEmpty { return "thread:" + thread }
        }
        if let h = contentHash?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !h.isEmpty { return "content:" + h }
        return nil
    }

    /// The case's revision fence: a digest of what changes when the case changes (its header revision, its
    /// action log, decisions, requests and their history, hypotheses, journal, report items, grid rows, map
    /// links, people, interviews, exhibits, kept record revisions, the versions of its documents and the
    /// contradictions detected). A load that reads the same fence before and after saw one consistent state.
    /// Read in one savepoint, so the fence itself is one consistent reading.
    public func revisionFence(caseID: UUID) async throws -> String {
        try await CaseAccessPolicy.requireRead(database, caseID: caseID)
        return try await database.withSavepoint("cmfence_\(UUID().uuidString.prefix(8))") { db in try Self.fence(db, caseID: caseID) }
    }

    /// The same fence inside a caller's savepoint (M7: a checkpoint is written only if the fence it was built
    /// under is still the fence inside the write — a validated revision fence).
    /// `ignoringActions`: action-log kinds left out (S3: a brief's own writes do not make that brief stale).
    /// `verificationTimes: false` (S11, OUTPUT-02/08) leaves out WHEN links and entries were last re-verified (every export
    /// re-verifies them), so an output's fence changes only when the case or a verification STATE changes (the caller adds the
    /// states); the map's own fence keeps the times.
    static func fence(_ db: isolated Database, caseID: UUID, ignoringActions: [String] = [], ignoringRevisionKinds: [String] = [],
                      verificationTimes: Bool = true) throws -> String {
        let vt = verificationTimes ? "coalesce(MAX(verified_at), 0)" : "0"
        // S5 — saved-view history is work history of the display, not a change to what the map projects.
        let ignoringActions = ignoringActions + CaseRecordRevisions.displayActions
        let ignoringRevisionKinds = ignoringRevisionKinds + CaseRecordRevisions.displayKinds
        let c = SQLValue.uuid(caseID)
        let ignored = ignoringActions.isEmpty ? "" : " AND action NOT IN (\(ignoringActions.map { _ in "?" }.joined(separator: ",")))"
        let ignoredKinds = ignoringRevisionKinds.isEmpty ? "" : " AND record_kind NOT IN (\(ignoringRevisionKinds.map { _ in "?" }.joined(separator: ",")))"
        let parts: [(String, [SQLValue])] = [
            ("SELECT revision, status FROM investigation_cases WHERE id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(sequence), 0) FROM case_actions WHERE case_id = ?\(ignored);", [c] + ignoringActions.map { .text($0) }),
            ("SELECT COUNT(*), coalesce(MAX(decided_at), 0) FROM investigation_review_decisions WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(SUM(revision), 0), coalesce(MAX(updated_at), 0) FROM investigation_evidence_requests WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(linked_at), 0), coalesce(MAX(withdrawn_at), 0) FROM investigation_evidence_request_receipts WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(SUM(revision), 0), coalesce(MAX(updated_at), 0) FROM investigation_hypotheses WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*) FROM investigation_hypothesis_evidence WHERE hypothesis_id IN (SELECT id FROM investigation_hypotheses WHERE case_id = ?);", [c]),
            ("SELECT COUNT(*), coalesce(MAX(created_at), 0), coalesce(MAX(removed_at), 0), \(vt) FROM case_journal WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(created_at), 0), coalesce(MAX(decided_at), 0), \(vt) FROM case_report_items WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(removed_at), 0), \(vt) FROM case_allegation_evidence WHERE allegation_id IN (SELECT id FROM case_allegations WHERE case_id = ?);", [c]),
            ("SELECT COUNT(*), coalesce(MAX(created_at), 0), coalesce(MAX(withdrawn_at), 0) FROM case_map_links WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(created_at), 0), coalesce(SUM(in_scope), 0) FROM investigation_case_sources WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(recorded_at), 0) FROM case_record_revisions WHERE case_id = ?\(ignoredKinds);", [c] + ignoringRevisionKinds.map { .text($0) }),
            ("SELECT COUNT(*), coalesce(MAX(created_at), 0), coalesce(MAX(removed_at), 0) FROM case_people WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(updated_at), 0) FROM case_interviews WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(created_at), 0), coalesce(MAX(withdrawn_at), 0) FROM case_exhibits WHERE case_id = ?;", [c]),
            // The versions of the case's documents (a revision arriving changes what the map shows as reopened).
            // Driven from the case's sources into source_versions by its primary key (the same pairs as matching
            // v.id against each source_ref in any case): the earlier form scanned every version for each source,
            // quadratic in the case size (4–5 s per fence at 5,000 documents; the fence is read twice per load).
            ("""
             SELECT COUNT(*), coalesce(MAX(sv.created_at), 0), coalesce(SUM(sv.is_current), 0) FROM source_versions sv
             WHERE sv.logical_source_id IN (SELECT v.logical_source_id FROM investigation_case_sources s CROSS JOIN source_versions v
                                            ON v.id IN (s.source_ref, upper(s.source_ref), lower(s.source_ref)) WHERE s.case_id = ? AND s.in_scope = 1);
             """, [c]),
            ("SELECT COUNT(*), coalesce(MAX(detected_at), 0) FROM contradictions;", []),
            // v176 — reports, points, qualifications, work links and action contracts.
            ("SELECT COUNT(*), coalesce(MAX(recorded_at), 0), coalesce(MAX(withdrawn_at), 0) FROM case_reports WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(recorded_at), 0), coalesce(MAX(reviewed_at), 0), coalesce(MAX(withdrawn_at), 0) FROM case_report_points WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(recorded_at), 0) FROM case_report_qualifications WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(created_at), 0), coalesce(MAX(withdrawn_at), 0) FROM case_work_links WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(updated_at), 0) FROM case_action_contracts WHERE case_id = ?;", [c]),
            // v177 — frame memberships and action dependencies.
            ("SELECT COUNT(*), coalesce(MAX(added_at), 0), coalesce(MAX(withdrawn_at), 0) FROM case_frame_members WHERE case_id = ?;", [c]),
            ("SELECT COUNT(*), coalesce(MAX(d.created_at), 0) FROM professional_task_dependencies d WHERE d.task_id IN (SELECT task_id FROM case_task_links WHERE case_id = ?);", [c]),
            // v179 — identity decisions (they change the map's links). Briefs and briefings are not in the fence: they
            // read the case, they are not part of what the map projects, and writing one must not make a brief stale.
            ("SELECT COUNT(*), coalesce(MAX(decided_at), 0), coalesce(MAX(withdrawn_at), 0) FROM case_person_identity_decisions WHERE case_id = ?;", [c]),
            // v182 — person roles (they change what a person's item says on the map).
            ("SELECT COUNT(*), coalesce(MAX(recorded_at), 0), coalesce(MAX(ended_at), 0) FROM case_person_roles WHERE case_id = ?;", [c]),
        ]
        var text = ""
        for (sql, binds) in parts {
            let row = try db.query(sql, binds).first
            text += (row?.values.map { "\($0)" }.joined(separator: ",") ?? "-") + ";"
        }
        // v229 (map story P4) — automatic lines dismissed or restored change what the map draws. Added only once a case has
        // any, so the fence of every case without one (and every output approved at it) is exactly what it was.
        if let r = try db.query("SELECT COUNT(*), coalesce(MAX(recorded_at), 0) FROM case_map_link_dismissals WHERE case_id = ?;", [c]).first,
           (r.int(0) ?? 0) > 0 {
            text += "dismissals:" + r.values.map { "\($0)" }.joined(separator: ",") + ";"
        }
        return CaseFileHash.sha256(text)
    }
}
