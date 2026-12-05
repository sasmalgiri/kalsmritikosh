//
//  AIPageReadingRepository.swift
//  Kalsmritikosh
//
//  Owner decision 2026-11-30 — what the AI read from each page IMAGE of a document (v224 ai_page_readings). The newest
//  row of a page is its reading; earlier rows stay. A page already read is never sent again (the table is the resume
//  point of a stopped reading).
//

import Foundation

public struct AIPageReading: Sendable, Hashable {
    public let objectID: UUID
    public let sourceVersionID: UUID
    public let page: Int
    public let text: String
    public let model: String
    public let createdAt: Date
}

public final class AIPageReadingRepository: Sendable {
    private let database: Database
    public init(database: Database) { self.database = database }

    public func record(objectID: UUID, sourceVersionID: UUID, page: Int, text: String, model: String, imageSHA256: String,
                       level: PrecisionChecks.Level, at when: Date = Date()) async throws {
        try await database.exec("""
        INSERT INTO ai_page_readings (id, knowledge_object_id, source_version_id, page, text, model, image_sha256, level, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
        """, [.uuid(UUID()), .uuid(objectID), .uuid(sourceVersionID), .integer(Int64(page)), .text(text), .text(model),
              .text(imageSHA256), .text(level.rawValue), .real(when.timeIntervalSince1970)])
    }

    /// The newest reading of each page of one document version, by page.
    public func latest(sourceVersionID: UUID) async throws -> [Int: AIPageReading] {
        let rows = try await database.query("""
        SELECT knowledge_object_id, source_version_id, page, text, model, created_at FROM ai_page_readings
        WHERE source_version_id = ? ORDER BY page ASC, created_at ASC, rowid ASC;
        """, [.uuid(sourceVersionID)])
        var out: [Int: AIPageReading] = [:]
        for row in rows {
            guard let o = row.uuid(0), let v = row.uuid(1), let page = row.int(2), let text = row.string(3), let model = row.string(4) else { continue }
            out[Int(page)] = AIPageReading(objectID: o, sourceVersionID: v, page: Int(page), text: text, model: model,
                                           createdAt: Date(timeIntervalSince1970: row.double(5) ?? 0))
        }
        return out
    }
}
