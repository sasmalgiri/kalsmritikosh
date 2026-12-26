//
//  CaseMapLedgerRepository.swift
//  Kalsmritikosh
//
//  Map story P2 (docs/MAP_STORY_DESIGN_2026-12-09.md §3.3 R5–R8, §3.7 "Ledger reads"): what the case's own documents say
//  about people, read for exactly those documents — the names they mention (with the words as written), the dated events
//  that name someone, the relationships they state, and the email header roles (From, Sender, To, Cc; never Bcc or
//  Reply-To). Reads only. Every read is bounded by the case's documents and paged; what a page limit leaves out is stated
//  in `notes`, never dropped silently.
//

import Foundation
import os

public actor CaseMapLedgerRepository {
    private let database: Database
    public init(database: Database) { self.database = database }

    /// Rows read per page, and the most pages read per kind of row.
    public static let pageSize = 5_000
    static let maxPages = 4
    /// Ids bound per IN (…) list.
    static let chunk = 400
    /// The entity kinds that name a person or an organisation.
    static let nameKinds = ["person", "organization", "vendor", "client"]

    /// The facts for the case's documents (`objectIDs`). `personEntities`: the entities the case's people are linked to —
    /// events, relationships and email roles are kept only where they name one of them.
    public func facts(objectIDs: Set<UUID>, personEntities: Set<UUID>) async throws -> CaseMapLedgerFacts {
        var f = CaseMapLedgerFacts()
        guard !objectIDs.isEmpty else { return f }
        let ids = objectIDs.sorted { $0.uuidString < $1.uuidString }
        let kinds = Self.nameKinds.map { "'\($0)'" }.joined(separator: ",")

        // Mentions of people and organisations (low-quality names are left out, as everywhere else in the app).
        var mentionRows = 0
        var mentionsCut = false
        try await each(ids) { list, binds in
            var page = 0
            while page < Self.maxPages {
                let rows = try await self.database.query("""
                    SELECT m.id, m.entity_id, m.source_object_id, m.surface, e.kind, e.value
                    FROM entity_mentions m JOIN entities e ON e.id = m.entity_id
                    WHERE m.source_object_id IN (\(list)) AND e.kind IN (\(kinds)) AND COALESCE(e.quality_tier, 'T2') <> 'T3'
                    ORDER BY m.id LIMIT \(Self.pageSize) OFFSET \(page * Self.pageSize);
                    """, binds)
                for r in rows {
                    guard let id = r.uuid(0), let entity = r.uuid(1), let object = r.uuid(2) else { continue }
                    let name = r.string(5) ?? r.string(3) ?? ""
                    if f.entities[entity] == nil { f.entities[entity] = CaseMapLedgerFacts.Entity(id: entity, name: name, kind: r.string(4) ?? "person") }
                    f.mentions.append(CaseMapLedgerFacts.Mention(id: id, entityID: entity, objectID: object, surface: r.string(3) ?? name))
                }
                mentionRows += rows.count
                if rows.count < Self.pageSize { break }
                page += 1
                if page == Self.maxPages { mentionsCut = true }
            }
        }
        if mentionsCut { f.notes.append("The first \(mentionRows) mentions of names were read; the documents hold more.") }

        guard !personEntities.isEmpty else { return f }
        let persons = Set(personEntities.map { $0.uuidString.uppercased() })
        func isPerson(_ id: UUID?) -> Bool { id.map { persons.contains($0.uuidString.uppercased()) } ?? false }

        // Dated events that name a case person.
        var events: [UUID: (title: String, date: Date, end: Date?, object: UUID, entities: [UUID])] = [:]
        var eventsCut = false
        try await each(ids) { list, binds in
            let rows = try await self.database.query("""
                SELECT ev.id, ev.title, ev.date, ev.end_date, ev.source_object_id, ee.entity_id
                FROM events ev JOIN event_entities ee ON ee.event_id = ev.id
                WHERE ev.source_object_id IN (\(list)) ORDER BY ev.date, ev.id LIMIT \(Self.pageSize * Self.maxPages + 1);
                """, binds)
            if rows.count > Self.pageSize * Self.maxPages { eventsCut = true }
            for r in rows.prefix(Self.pageSize * Self.maxPages) {
                guard let id = r.uuid(0), let date = r.double(2), let object = r.uuid(4), let entity = r.uuid(5), isPerson(entity) else { continue }
                var e = events[id] ?? (r.string(1) ?? "Event", Date(timeIntervalSince1970: date), r.double(3).map { Date(timeIntervalSince1970: $0) }, object, [])
                if !e.entities.contains(entity) { e.entities.append(entity) }
                events[id] = e
            }
        }
        if eventsCut { f.notes.append("The first \(Self.pageSize * Self.maxPages) event participants were read; the documents hold more.") }
        f.events = events.map { CaseMapLedgerFacts.Event(id: $0.key, title: $0.value.title, date: $0.value.date, endDate: $0.value.end,
                                                         objectID: $0.value.object, entityIDs: $0.value.entities) }
            .sorted { $0.date != $1.date ? $0.date < $1.date : $0.id.uuidString < $1.id.uuidString }

        // Relationships the documents state between two case people.
        try await each(ids) { list, binds in
            let rows = try await self.database.query("""
                SELECT id, kind, from_entity_id, to_entity_id, source_object_id FROM relationships
                WHERE source_object_id IN (\(list)) ORDER BY id LIMIT \(Self.pageSize * Self.maxPages);
                """, binds)
            for r in rows {
                guard let id = r.uuid(0), let from = r.uuid(2), let to = r.uuid(3), let object = r.uuid(4), isPerson(from), isPerson(to) else { continue }
                f.relationships.append(CaseMapLedgerFacts.Relationship(id: id, kind: r.string(1) ?? "other", from: from, to: to, objectID: object))
            }
        }

        // Email header roles of the case's messages (From, Sender, To, Cc — never Bcc).
        try await each(ids) { list, binds in
            let rows = try await self.database.query("""
                SELECT source_ko_id, entity_id, role FROM email_participant_occurrences
                WHERE source_ko_id IN (\(list)) AND role IN ('from','sender','to','cc') ORDER BY id LIMIT \(Self.pageSize * Self.maxPages);
                """, binds)
            for r in rows {
                guard let object = r.uuid(0), let entity = r.uuid(1), let role = r.string(2), isPerson(entity) else { continue }
                f.participants.append(CaseMapLedgerFacts.Participant(objectID: object, entityID: entity, role: role))
            }
        }
        return f
    }

    private func each(_ ids: [UUID], _ body: (String, [SQLValue]) async throws -> Void) async throws {
        var start = 0
        while start < ids.count {
            let slice = Array(ids[start..<min(ids.count, start + Self.chunk)])
            try await body(Array(repeating: "?", count: slice.count).joined(separator: ", "), slice.map { .uuid($0) })
            start += Self.chunk
        }
    }
}
