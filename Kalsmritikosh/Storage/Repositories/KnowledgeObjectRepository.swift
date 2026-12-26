//
//  KnowledgeObjectRepository.swift
//  Kalsmritikosh
//
//  Persists the normalized KnowledgeObject. Metadata is JSON-encoded
//  into a single TEXT column; relationships to entities/events/summaries
//  live in their respective tables.
//

import Foundation
import os

public actor KnowledgeObjectRepository {
    let database: Database  // Speed PERF-29 (owner 2026-11-23): read by the +Batch extension — not tested yet.
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(database: Database) {
        self.database = database
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    public func insert(_ object: KnowledgeObject, fileID: UUID) async throws {
        let metadataJSON = try encoder.encode(object.metadata)
        try await database.exec("""
        INSERT INTO knowledge_objects (id, file_id, source_type, content, metadata_json, confidence, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?);
        """, [
            .uuid(object.id),
            .uuid(fileID),
            .text(object.sourceType.rawValue),
            .text(object.content),
            .text(String(data: metadataJSON, encoding: .utf8) ?? "{}"),
            .real(object.confidence.value),
            .date(object.createdAt),
            .date(object.updatedAt)
        ])
    }

    /// V4 (D-17 Part A, v123) — stamp the classified document kind. Fresh
    /// ingests call this right after insert; existing rows stay NULL until the
    /// V5 drain backfills them (backfill rides the drain, never standalone).
    public func setDocumentClass(_ documentClass: DocumentClass, forID id: KnowledgeObject.ID) async throws {
        try await database.exec(
            "UPDATE knowledge_objects SET document_class = ? WHERE id = ?;",
            [.text(documentClass.rawValue), .uuid(id)])
    }

    /// V4 — the stamped class for one object (nil = pre-V4 row, awaiting drain).
    public func documentClass(forID id: KnowledgeObject.ID) async throws -> DocumentClass? {
        let rows = try await database.query(
            "SELECT document_class FROM knowledge_objects WHERE id = ?;", [.uuid(id)])
        return rows.first?.string(0).flatMap(DocumentClass.init(rawValue:))
    }

    // MARK: - P1.3 · derivation completeness

    /// Mark this KO's derivation COMPLETE. Called once, after the last
    /// derivation stage returns.
    ///
    /// Until this is set the KO is a resumable partial: it may have chunks and
    /// no entities because the process was killed mid-sequence. That state was
    /// previously indistinguishable from "derived, and there was nothing to
    /// find" — so a partial KO looked finished, was counted as finished, and
    /// was silently missing its ledger.
    public func markDerivationComplete(id: KnowledgeObject.ID) async throws {
        try await database.exec(
            "UPDATE knowledge_objects SET derivation_complete = 1 WHERE id = ?;",
            [.uuid(id)])
    }

    /// KOs whose derivation did not finish — `derivation_complete` is NULL or 0.
    ///
    /// NULL covers two different things and the caller must not conflate them:
    /// a KO interrupted since v131, and every KO derived BEFORE v131 existed,
    /// whose completeness is genuinely unknown rather than known-bad. Deciding
    /// between them needs the producer-version era, not this flag; this returns
    /// candidates in a deterministic order and lets the caller choose.
    public func incompleteDerivations(limit: Int = 500) async throws -> [KnowledgeObject.ID] {
        let rows = try await database.query("""
        SELECT id FROM knowledge_objects
        WHERE derivation_complete IS NULL OR derivation_complete = 0
        ORDER BY id ASC LIMIT ?;
        """, [.integer(Int64(limit))])
        return rows.compactMap { $0.uuid(0) }
    }

    /// (complete, incomplete) counts — the Ingestion Report needs BOTH so a
    /// coverage figure always carries its denominator, and so "derived and
    /// empty" never reads the same as "never finished deriving".
    public func derivationCompleteness() async throws -> (complete: Int, incomplete: Int) {
        let rows = try await database.query("""
        SELECT COALESCE(SUM(CASE WHEN derivation_complete = 1 THEN 1 ELSE 0 END), 0),
               COALESCE(SUM(CASE WHEN derivation_complete IS NULL OR derivation_complete = 0 THEN 1 ELSE 0 END), 0)
        FROM knowledge_objects;
        """, [])
        guard let r = rows.first else { return (0, 0) }
        return (complete: Int(r.int(0) ?? 0), incomplete: Int(r.int(1) ?? 0))
    }

    public func count() async throws -> Int {
        let rows = try await database.query("SELECT COUNT(*) FROM knowledge_objects;")
        return Int(rows.first?.int(0) ?? 0)
    }

    /// P1 citation-integrity probe — the subset of `ids` that exist as real
    /// knowledge_objects rows. CitationResolver uses this as the
    /// deleted/broken-target guard; citation lists are small (intent caps
    /// keep them ≤ 8 after capping, ≤ ~24 raw), so per-id EXISTS probes are
    /// simpler than a dynamic IN clause.
    public func existingIDs(_ ids: Set<KnowledgeObject.ID>) async throws -> Set<KnowledgeObject.ID> {
        var out = Set<KnowledgeObject.ID>()
        out.reserveCapacity(ids.count)
        for id in ids {
            let rows = try await database.query(
                "SELECT 1 FROM knowledge_objects WHERE id = ? LIMIT 1;", [.uuid(id)]
            )
            if !rows.isEmpty { out.insert(id) }
        }
        return out
    }

    /// v54 per-document atomicity — remove a KO and everything derived from it.
    /// Every derived table (chunks, chunk_embeddings, entity_mentions, events,
    /// qa_pairs, …) declares `ON DELETE CASCADE` on its knowledge_objects FK and
    /// the connection runs with `PRAGMA foreign_keys=ON`, so this one delete is a
    /// clean, concurrency-safe compensating rollback of a failed document commit.
    public func deleteByID(_ id: KnowledgeObject.ID) async throws {
        try await database.exec("DELETE FROM knowledge_objects WHERE id = ?;", [.uuid(id)])
    }

    // MARK: - T18 privilege (§21)

    /// Mark / unmark a KnowledgeObject as privileged. Privileged material is
    /// withheld from answer/evidence surfaces (enforced at the presentation
    /// boundary; full retrieval-layer enforcement is a follow-up).
    public func setPrivileged(_ privileged: Bool, forID id: KnowledgeObject.ID) async throws {
        try await database.exec(
            "UPDATE knowledge_objects SET privileged = ? WHERE id = ?;",
            [.integer(privileged ? 1 : 0), .uuid(id)]
        )
    }

    /// Whether a KnowledgeObject is flagged privileged. Missing row → false.
    public func isPrivileged(_ id: KnowledgeObject.ID) async throws -> Bool {
        let rows = try await database.query(
            "SELECT privileged FROM knowledge_objects WHERE id = ? LIMIT 1;",
            [.uuid(id)]
        )
        return (rows.first?.int(0) ?? 0) != 0
    }

    /// Count of privileged objects — a UI signal that material is withheld.
    public func privilegedCount() async throws -> Int {
        let rows = try await database.query(
            "SELECT COUNT(*) FROM knowledge_objects WHERE privileged = 1;")
        return Int(rows.first?.int(0) ?? 0)
    }

    /// The set of privileged object ids — used by the retriever to withhold
    /// their chunks from answers (§21).
    public func privilegedObjectIDs() async throws -> Set<UUID> {
        let rows = try await database.query(
            "SELECT id FROM knowledge_objects WHERE privileged = 1;")
        return Set(rows.compactMap { $0.uuid(0) })
    }

    /// P2.9 — documents of the given classes whose text names EVERY token
    /// (case-insensitive), plus how many documents those classes hold.
    public func objects(ofClasses classes: [DocumentClass], mentioningAll tokens: [String],
                        limit: Int = 200) async throws -> (matches: [KnowledgeObject.ID], searched: Int) {
        guard !classes.isEmpty else { return ([], 0) }
        let marks = classes.map { _ in "?" }.joined(separator: ",")
        let classBinds = classes.map { SQLValue.text($0.rawValue) }
        let searched = Int(try await database.query(
            "SELECT COUNT(*) FROM knowledge_objects WHERE document_class IN (\(marks));", classBinds).first?.int(0) ?? 0)
        guard !tokens.isEmpty else { return ([], searched) }
        let likes = tokens.map { _ in "lower(content) LIKE ?" }.joined(separator: " AND ")
        let rows = try await database.query("""
        SELECT id FROM knowledge_objects WHERE document_class IN (\(marks)) AND \(likes)
        ORDER BY id LIMIT ?;
        """, classBinds + tokens.map { .text("%\($0.lowercased())%") } + [.integer(Int64(limit))])
        return (rows.compactMap { $0.uuid(0) }, searched)
    }

    /// Gap review E08 — a bounded sample of each object's text (start and middle), for telling its language. Chunked ≤500 ids.
    public func languageSamples(ids: Set<KnowledgeObject.ID>, length: Int = 3000) async throws -> [KnowledgeObject.ID: String] {
        let unique = Array(ids)
        var out: [KnowledgeObject.ID: String] = [:]
        for chunk in stride(from: 0, to: unique.count, by: 500).map({ Array(unique[$0..<min($0 + 500, unique.count)]) }) {
            let placeholders = chunk.map { _ in "?" }.joined(separator: ",")
            let rows = try await database.query("""
                SELECT id, substr(content, 1, ?) || ' ' || substr(content, max(1, length(content) / 2), ?)
                FROM knowledge_objects WHERE id IN (\(placeholders));
                """, [.integer(Int64(length)), .integer(Int64(length))] + chunk.map { SQLValue.uuid($0) })
            for r in rows { if let id = r.uuid(0) { out[id] = r.string(1) ?? "" } }
        }
        return out
    }

    public func fetchContent(id: KnowledgeObject.ID) async throws -> String? {
        let rows = try await database.query("""
        SELECT content FROM knowledge_objects WHERE id = ? LIMIT 1;
        """, [.uuid(id)])
        return rows.first?.string(0)
    }

    /// AI-19 (v199) — the reader's cleaned text and the original, for one object. `clean` is nil until
    /// the ingest or the maintenance pass wrote it.
    public func fetchReaderText(id: KnowledgeObject.ID) async throws -> (content: String, clean: String?)? {
        let rows = try await database.query("""
        SELECT content, clean_content FROM knowledge_objects WHERE id = ? LIMIT 1;
        """, [.uuid(id)])
        guard let row = rows.first, let content = row.string(0) else { return nil }
        return (content, row.string(1))
    }

    /// AI-19 (v199) — store the reader's cleaned text. `content` is never changed.
    /// ALCOA ALC-17 (v219) — with the cleaner version and the text's SHA-256; a changed text keeps the earlier one
    /// (clean_content_versions, by trigger). The same text again is not a new version.
    public func setCleanContent(_ clean: String, forID id: KnowledgeObject.ID, cleanerVersion: String = ReaderTextCleaner.version) async throws {
        try await database.exec("""
            UPDATE knowledge_objects SET clean_content = ?, clean_cleaner_version = ?, clean_sha256 = ?
            WHERE id = ? AND (clean_content IS NOT ? OR clean_cleaner_version IS NOT ? OR clean_sha256 IS NULL);
            """, [.text(clean), .text(cleanerVersion), .text(StudioRecordRepository.sha256(Data(clean.utf8))), .uuid(id), .text(clean), .text(cleanerVersion)])
    }

    /// ALCOA ALC-17 — the reader's cleaned text now (with its cleaner version and SHA-256) and every earlier one, newest first.
    public struct CleanTextVersion: Sendable, Equatable {
        public let cleanerVersion: String?
        public let sha256: String?
        public let body: String
        /// nil for the current text; when an earlier text was replaced.
        public let replacedAt: Date?
    }
    public func cleanTextVersions(id: KnowledgeObject.ID) async throws -> [CleanTextVersion] {
        var out: [CleanTextVersion] = []
        if let row = try await database.query("SELECT clean_content, clean_cleaner_version, clean_sha256 FROM knowledge_objects WHERE id = ?;", [.uuid(id)]).first,
           let body = row.string(0) {
            out.append(.init(cleanerVersion: row.string(1), sha256: row.string(2), body: body, replacedAt: nil))
        }
        let rows = try await database.query("""
            SELECT body, cleaner_version, clean_sha256, replaced_at FROM clean_content_versions WHERE object_id = ? ORDER BY id DESC;
            """, [.text(id.uuidString)])
        out += rows.compactMap { r in r.string(0).map { .init(cleanerVersion: r.string(1), sha256: r.string(2), body: $0, replacedAt: r.date(3)) } }
        return out
    }

    /// AI-19 — objects without a cleaned text yet (the maintenance pass fills them in batches).
    public func idsMissingCleanContent(limit: Int) async throws -> [KnowledgeObject.ID] {
        try await database.query("SELECT id FROM knowledge_objects WHERE clean_content IS NULL LIMIT ?;", [.integer(Int64(limit))])
            .compactMap { $0.uuid(0) }
    }

    /// HISTORY backfill helper — hydrate a full KnowledgeObject by
    /// id. Joined with the files table so `sourceFile` is real
    /// (NarrativeSlotExtractor relies on it for non-email channel
    /// classification). Returns nil when the row is missing.
    public func load(id: KnowledgeObject.ID) async throws -> KnowledgeObject? {
        let rows = try await database.query("""
        SELECT k.id, k.source_type, k.content, k.metadata_json, k.confidence,
               k.created_at, k.updated_at, f.url
        FROM knowledge_objects k
        JOIN files f ON f.id = k.file_id
        WHERE k.id = ? LIMIT 1;
        """, [.uuid(id)])
        guard let row = rows.first,
              let objID = row.uuid(0),
              let typeRaw = row.string(1),
              let type = SourceType(rawValue: typeRaw),
              let content = row.string(2),
              let conf = row.double(4),
              let createdAt = row.date(5),
              let updatedAt = row.date(6),
              let urlString = row.string(7)
        else { return nil }
        let url = URL(string: urlString) ?? URL(fileURLWithPath: urlString)
        var metadata: [String: AnyCodable] = [:]
        if let metaJSON = row.string(3),
           let data = metaJSON.data(using: .utf8),
           let decoded = try? decoder.decode([String: AnyCodable].self, from: data) {
            metadata = decoded
        }
        return KnowledgeObject(
            id: objID,
            sourceFile: url,
            sourceType: type,
            content: content,
            metadata: metadata,
            confidence: Confidence(conf),
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    /// SEARCH-13 — documents whose full text matches the question's informative words, best match first (the full-text
    /// index's own rank, no model). Ids not in the index are simply absent; the caller orders the rest.
    /// Release list A7 (2026-12-22): a Chinese, Japanese, Korean or Thai word inside a sentence is not a token of the
    /// whole-document index, so the documents whose passages the CJK index (v239) matches follow, best passage first.
    public func objectIDsRanked(matching question: String, limit: Int = 20_000) async throws -> [UUID] {
        let match = FTSQuerySanitizer.sanitize(question)
        var ids: [UUID] = []
        if !match.isEmpty {
            ids = try await database.query("""
            SELECT k.id FROM knowledge_objects k
            JOIN knowledge_objects_fts ON knowledge_objects_fts.rowid = k.rowid
            WHERE knowledge_objects_fts.content MATCH ?
            ORDER BY rank, k.id
            LIMIT ?;
            """, [.text(match), .integer(Int64(limit))]).compactMap { $0.uuid(0) }
        }
        let cjk = FTSQuerySanitizer.cjkAny(question)
        guard !cjk.isEmpty, ids.count < limit else { return ids }
        do {
            var seen = Set(ids)
            let rows = try await database.query("""
            SELECT c.object_id, MIN(chunks_cjk_fts.rank) AS best FROM chunks c
            JOIN chunks_cjk_fts ON chunks_cjk_fts.rowid = c.rowid
            WHERE chunks_cjk_fts.grams MATCH ? AND c.review_status IS NULL AND c.superseded_by_run IS NULL
            GROUP BY c.object_id ORDER BY best, c.object_id LIMIT ?;
            """, [.text(cjk), .integer(Int64(limit))])
            for id in rows.compactMap({ $0.uuid(0) }) where seen.insert(id).inserted && ids.count < limit { ids.append(id) }
        } catch {
            KalsmritikoshLog.storage.error("CJK document ranking failed; the full-text ranking stands: \(error.localizedDescription, privacy: .public)")
        }
        return ids
    }

    /// Resolve a batch of object IDs to their source file's last-path
    /// component (e.g. "contract.md", "invoice-401.eml"). The eval scorer
    /// uses this so it compares citations against the STABLE filename
    /// contract in questions.json — not the volatile per-ingest UUIDs.
    /// IDs that have no row map to nothing.
    public func sourceFilenames(
        for ids: Set<KnowledgeObject.ID>
    ) async throws -> [KnowledgeObject.ID: String] {
        guard !ids.isEmpty else { return [:] }
        let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ", ")
        let bindings: [SQLValue] = ids.map { .uuid($0) }
        let rows = try await database.query("""
        SELECT k.id, f.url
        FROM knowledge_objects k
        JOIN files f ON f.id = k.file_id
        WHERE k.id IN (\(placeholders));
        """, bindings)
        var out: [KnowledgeObject.ID: String] = [:]
        for row in rows {
            guard let id = row.uuid(0), let urlString = row.string(1) else { continue }
            // A stored file URL ("file:///…/my%20scan.png") is read as a URL, so the name is "my scan.png", not the
            // percent-encoded form (format coverage D11: shown in "Scan readings to check").
            let filename = urlString.hasPrefix("file:")
                ? (URL(string: urlString)?.lastPathComponent ?? "")
                : URL(fileURLWithPath: urlString).lastPathComponent
            let resolved = filename.isEmpty
                ? URL(string: urlString)?.lastPathComponent ?? urlString
                : filename
            out[id] = resolved
        }
        return out
    }

    /// The identifying head of one object — what named-document focus reads to decide whether the
    /// question names this document: the file name, a recorded title/subject, the opening text,
    /// and the file/attachment family it belongs to.
    public struct DocumentHeadRow: Sendable, Hashable {
        public let objectID: KnowledgeObject.ID
        public let fileID: UUID?
        public let fileName: String?
        public let title: String?
        public let head: String
        /// Objects stored for the same file (1 for an ordinary document; many for a mailbox).
        public let fileObjectCount: Int
        /// The file this one was attached to / embedded in / converted from, when recorded.
        public let parentFileID: UUID?
        public let parentFileObjectCount: Int
    }

    /// Batch-read the heads (first `headCharacters` characters of content) of `ids`, chunked ≤500
    /// so a large candidate set never exceeds SQLite's bind limit. Missing ids map to nothing.
    public func documentHeads(
        for ids: Set<KnowledgeObject.ID>, headCharacters: Int = 800
    ) async throws -> [DocumentHeadRow] {
        let unique = Array(ids)
        guard !unique.isEmpty else { return [] }
        var out: [DocumentHeadRow] = []
        for batch in stride(from: 0, to: unique.count, by: 500).map({ Array(unique[$0..<min($0 + 500, unique.count)]) }) {
            let placeholders = batch.map { _ in "?" }.joined(separator: ",")
            let rows = try await database.query("""
            SELECT k.id, k.file_id, f.url, substr(k.content, 1, ?), k.metadata_json,
                   (SELECT COUNT(*) FROM knowledge_objects k2 WHERE k2.file_id = k.file_id),
                   p.parent_id,
                   (SELECT COUNT(*) FROM knowledge_objects k3 WHERE k3.file_id = p.parent_id)
            FROM knowledge_objects k
            LEFT JOIN files f ON f.id = k.file_id
            LEFT JOIN (SELECT child_file_id, MIN(parent_file_id) AS parent_id FROM source_relations
                       WHERE relation IN ('attachment', 'embedded', 'derivedConversion')
                       GROUP BY child_file_id) p ON p.child_file_id = k.file_id
            WHERE k.id IN (\(placeholders));
            """, [.integer(Int64(max(1, headCharacters)))] + batch.map { SQLValue.uuid($0) })
            for row in rows {
                guard let id = row.uuid(0) else { continue }
                let fileName = row.string(2).map { url -> String in
                    let name = URL(fileURLWithPath: url).lastPathComponent
                    return name.isEmpty ? (URL(string: url)?.lastPathComponent ?? url) : name
                }
                let meta = row.string(4).map(parseMetadataBag) ?? [:]
                let title = [meta["title"], meta["subject"]].compactMap { $0 }
                    .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                out.append(DocumentHeadRow(
                    objectID: id, fileID: row.uuid(1), fileName: fileName, title: title,
                    head: row.string(3) ?? "",
                    fileObjectCount: Int(row.int(5) ?? 0),
                    parentFileID: row.uuid(6),
                    parentFileObjectCount: Int(row.int(7) ?? 0)))
            }
        }
        return out
    }

    /// Map each object id to its source file's custody content hash
    /// (files.content_hash). Used by verifiable receipts to pin a claim to the
    /// immutable source-file hash, not just the quoted passage — the difference
    /// between a nice citation and a court-grade one. IDs with no hash are omitted.
    public func sourceHashes(
        for ids: Set<KnowledgeObject.ID>
    ) async throws -> [KnowledgeObject.ID: String] {
        guard !ids.isEmpty else { return [:] }
        let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ", ")
        let bindings: [SQLValue] = ids.map { .uuid($0) }
        let rows = try await database.query("""
        SELECT k.id, f.content_hash
        FROM knowledge_objects k
        JOIN files f ON f.id = k.file_id
        WHERE k.id IN (\(placeholders));
        """, bindings)
        var out: [KnowledgeObject.ID: String] = [:]
        for row in rows {
            guard let id = row.uuid(0), let hash = row.string(1), !hash.isEmpty else { continue }
            out[id] = hash
        }
        return out
    }

    /// PA-PROD B4 — the KnowledgeObject ids whose source file is one of `fileIDs`. This is a
    /// workspace's evidence-SOURCE boundary set, resolved from the same identity chain membership
    /// uses:  workspace_sources.file_id → knowledge_objects.file_id → knowledge_objects.id.
    /// Chunked ≤500 ids so a large workspace never exceeds SQLite's bind-variable limit; deduped.
    /// The KnowledgeObject ids of the files the given source versions belong to (a version's
    /// logical source is its file). Chunked like `objectIDs(inFileIDs:)`.
    public func objectIDs(inSourceVersionIDs versionIDs: Set<UUID>) async throws -> Set<KnowledgeObject.ID> {
        let unique = Array(versionIDs)
        guard !unique.isEmpty else { return [] }
        var out: Set<KnowledgeObject.ID> = []
        for chunk in stride(from: 0, to: unique.count, by: 500).map({ Array(unique[$0..<min($0 + 500, unique.count)]) }) {
            let placeholders = chunk.map { _ in "?" }.joined(separator: ",")
            let rows = try await database.query(
                "SELECT ko.id FROM knowledge_objects ko JOIN source_versions sv ON sv.logical_source_id = ko.file_id WHERE sv.id IN (\(placeholders));",
                chunk.map { SQLValue.uuid($0) })
            for r in rows { if let id = r.uuid(0) { out.insert(id) } }
        }
        return out
    }

    /// The KnowledgeObject ids whose file's CURRENT version is one of `versionIDs` — the object's content is
    /// then exactly an authorized version's (real-case v2, 2026-11-04: a case export's conflict sides).
    public func currentVersionObjectIDs(inSourceVersionIDs versionIDs: Set<UUID>) async throws -> Set<KnowledgeObject.ID> {
        let unique = Array(versionIDs)
        guard !unique.isEmpty else { return [] }
        var out: Set<KnowledgeObject.ID> = []
        for chunk in stride(from: 0, to: unique.count, by: 500).map({ Array(unique[$0..<min($0 + 500, unique.count)]) }) {
            let placeholders = chunk.map { _ in "?" }.joined(separator: ",")
            let rows = try await database.query(
                "SELECT ko.id FROM knowledge_objects ko JOIN source_versions sv ON sv.logical_source_id = ko.file_id WHERE sv.is_current = 1 AND sv.id IN (\(placeholders));",
                chunk.map { SQLValue.uuid($0) })
            for r in rows { if let id = r.uuid(0) { out.insert(id) } }
        }
        return out
    }

    /// Each object in the given versions → the versions (among those given) it belongs to. Lets a
    /// citation be checked against the EXACT source version it names (ship-readiness review R1).
    public func sourceVersionsByObject(inSourceVersionIDs versionIDs: Set<UUID>) async throws -> [KnowledgeObject.ID: Set<UUID>] {
        let unique = Array(versionIDs)
        guard !unique.isEmpty else { return [:] }
        var out: [KnowledgeObject.ID: Set<UUID>] = [:]
        for chunk in stride(from: 0, to: unique.count, by: 500).map({ Array(unique[$0..<min($0 + 500, unique.count)]) }) {
            let placeholders = chunk.map { _ in "?" }.joined(separator: ",")
            let rows = try await database.query(
                "SELECT ko.id, sv.id FROM knowledge_objects ko JOIN source_versions sv ON sv.logical_source_id = ko.file_id WHERE sv.id IN (\(placeholders));",
                chunk.map { SQLValue.uuid($0) })
            for r in rows { if let o = r.uuid(0), let v = r.uuid(1) { out[o, default: []].insert(v) } }
        }
        return out
    }

    public func objectIDs(inFileIDs fileIDs: [UUID]) async throws -> Set<KnowledgeObject.ID> {
        let unique = Array(Set(fileIDs))
        guard !unique.isEmpty else { return [] }
        var out: Set<KnowledgeObject.ID> = []
        for chunk in stride(from: 0, to: unique.count, by: 500).map({ Array(unique[$0..<min($0 + 500, unique.count)]) }) {
            let placeholders = chunk.map { _ in "?" }.joined(separator: ",")
            let rows = try await database.query(
                "SELECT id FROM knowledge_objects WHERE file_id IN (\(placeholders));",
                chunk.map { SQLValue.uuid($0) })
            for r in rows { if let id = r.uuid(0) { out.insert(id) } }
        }
        return out
    }

    /// PA-UI-001 — the set of file ids that own at least one KnowledgeObject, i.e. files whose
    /// ingestion produced content. Used by the workspace source picker to offer only genuinely
    /// ingested (queryable) files, never a bare/failed file row.
    public func fileIDsWithObjects() async throws -> Set<UUID> {
        let rows = try await database.query("SELECT DISTINCT file_id FROM knowledge_objects;")
        return Set(rows.compactMap { $0.uuid(0) })
    }

    /// G3 BondBackfill — enumerate all KO ids in the ledger, paged so
    /// a million-KO archive doesn't blow up memory. Caller iterates
    /// (offset += pageSize) until the returned array is shorter than
    /// `pageSize`. Used to rebuild fact_bonds against an already-
    /// ingested corpus.
    public func allIDs(pageSize: Int = 500) async throws -> [KnowledgeObject.ID] {
        try await allIDsPage(after: nil, pageSize: pageSize).rows
    }

    /// Speed PERF-23 (owner 2026-11-23) — not tested yet: keyset on (created_at, id) — the same oldest-first order as
    /// the old OFFSET pages, ties by id — so page N costs what page 1 costs.
    public func allIDsPage(after cursor: KeysetCursor?, pageSize: Int = 500) async throws -> KeysetPage<KnowledgeObject.ID> {
        let rows = try await database.query("""
        SELECT id, created_at FROM knowledge_objects
        \(cursor == nil ? "" : "WHERE (created_at, id) > (?, ?)")
        ORDER BY created_at ASC, id ASC
        LIMIT ?;
        """, (cursor?.binds ?? []) + [.integer(Int64(pageSize))])
        return KeysetPage(rows: rows.compactMap { $0.uuid(0) }, next: KeysetCursor.after(rows.last, sortColumn: 1, idColumn: 0),
                          rawCount: rows.count)
    }

    /// Speed PERF-23 (owner 2026-11-23) — not tested yet: every KO id, oldest first, by keyset pages.
    public func everyID(pageSize: Int = 1_000) async throws -> [KnowledgeObject.ID] {
        var out: [KnowledgeObject.ID] = []
        var cursor: KeysetCursor? = nil
        while true {
            let page = try await allIDsPage(after: cursor, pageSize: pageSize)
            out.append(contentsOf: page.rows)
            guard page.isFull(pageSize) else { break }
            cursor = page.next
        }
        return out
    }

    /// G3 Phase 5 UI — resolve a KO id to the underlying file's URL.
    /// Used by the walk-step clickthrough so tapping a row in the
    /// "Why this answer?" panel reveals the source in Finder.
    /// Returns nil when the KO has no file row or the URL doesn't parse.
    public func fetchSourceURL(id: KnowledgeObject.ID) async throws -> URL? {
        let rows = try await database.query("""
        SELECT f.url FROM knowledge_objects k
        JOIN files f ON f.id = k.file_id
        WHERE k.id = ? LIMIT 1;
        """, [.uuid(id)])
        guard let urlString = rows.first?.string(0) else { return nil }
        return URL(string: urlString) ?? URL(fileURLWithPath: urlString)
    }

    public func recentContents(limit: Int = 30) async throws -> [String] {
        let rows = try await database.query("""
        SELECT content FROM knowledge_objects ORDER BY created_at DESC LIMIT ?;
        """, [.integer(Int64(limit))])
        return rows.compactMap { $0.string(0) }
    }

    public func findMentioning(_ needle: String, limit: Int = 30) async throws -> [(id: UUID, content: String)] {
        let pattern = "%\(needle)%"
        let rows = try await database.query("""
        SELECT id, content FROM knowledge_objects
        WHERE content LIKE ?
        ORDER BY created_at DESC, id
        LIMIT ?;
        """, [.text(pattern), .integer(Int64(limit))])
        return rows.compactMap { row in
            guard let id = row.uuid(0), let content = row.string(1) else { return nil }
            return (id, content)
        }
    }

    public func recent(limit: Int = 50) async throws -> [KnowledgeObjectSummaryRow] {
        let rows = try await database.query("""
        SELECT k.id, k.source_type, k.content, k.confidence, k.created_at, f.url
        FROM knowledge_objects k
        JOIN files f ON f.id = k.file_id
        ORDER BY k.created_at DESC
        LIMIT ?;
        """, [.integer(Int64(limit))])

        return rows.compactMap { row in
            guard
                let id = row.uuid(0),
                let typeRaw = row.string(1),
                let type = SourceType(rawValue: typeRaw),
                let content = row.string(2),
                let conf = row.double(3),
                let created = row.date(4),
                let urlString = row.string(5),
                let url = URL(string: urlString)
            else { return nil }
            return KnowledgeObjectSummaryRow(
                id: id,
                sourceFile: url,
                sourceType: type,
                preview: String(content.prefix(180)),
                confidence: Confidence(conf),
                createdAt: created
            )
        }
    }
}

/// Lightweight projection used by UI lists so we never load full content.
public struct KnowledgeObjectSummaryRow: Identifiable, Sendable, Hashable {
    public let id: KnowledgeObject.ID
    public let sourceFile: URL
    public let sourceType: SourceType
    public let preview: String
    public let confidence: Confidence
    public let createdAt: Date
}

/// One email message's header digest, for dedup + threading.
public struct EmailDigestRow: Identifiable, Sendable, Hashable {
    public let id: KnowledgeObject.ID
    public let sourceFile: URL
    public let subject: String
    public let from: String
    public let date: Date?
    public let contentHash: String
    public let preview: String
    public let createdAt: Date
}

/// Per-file ingest health row used by the Completeness panel. All
/// fields come from KO metadata stamped by the loaders.
public struct CompletenessRow: Identifiable, Sendable, Hashable {
    public let id: KnowledgeObject.ID
    public let sourceFile: URL
    public let sourceType: SourceType
    public let loader: String?
    public let confidence: Confidence
    public let createdAt: Date
    public let contentBytes: Int
    public let pageCount: Int?
    public let ocrPagesUsed: Int?
    public let quotedBytesRemoved: Int?
    public let streamsScanned: Int?
    public let messageCount: Int?
    public let isStub: Bool
}

extension KnowledgeObjectRepository {
    /// Walk every KO and pull the ingest-health fields out of its
    /// JSON metadata blob. Heavy-ish (full-table scan + per-row JSON
    /// parse) so the caller paginates or restricts.
    public func completenessRows(limit: Int = 1000) async throws -> [CompletenessRow] {
        let rows = try await database.query("""
        SELECT k.id, k.source_type, k.content, k.metadata_json, k.confidence, k.created_at, f.url
        FROM knowledge_objects k
        JOIN files f ON f.id = k.file_id
        ORDER BY k.created_at DESC
        LIMIT ?;
        """, [.integer(Int64(limit))])

        var out: [CompletenessRow] = []
        out.reserveCapacity(rows.count)
        for row in rows {
            guard
                let id = row.uuid(0),
                let typeRaw = row.string(1),
                let type = SourceType(rawValue: typeRaw),
                let content = row.string(2),
                let metaJSON = row.string(3),
                let conf = row.double(4),
                let created = row.date(5),
                let urlString = row.string(6),
                let url = URL(string: urlString)
            else { continue }

            let meta = parseMetadataBag(metaJSON)
            out.append(CompletenessRow(
                id: id,
                sourceFile: url,
                sourceType: type,
                loader: meta["loader"] ?? meta["loaderStub"],
                confidence: Confidence(conf),
                createdAt: created,
                contentBytes: content.utf8.count,
                pageCount: meta["pageCount"].flatMap(Int.init),
                ocrPagesUsed: meta["ocrPagesUsed"].flatMap(Int.init),
                quotedBytesRemoved: meta["quotedBytesRemoved"].flatMap(Int.init),
                streamsScanned: meta["streamsScanned"].flatMap(Int.init),
                messageCount: meta["messageCount"].flatMap(Int.init),
                isStub: meta["loaderStub"] != nil
            ))
        }
        return out
    }

    /// P4-U2 — the story's per-source facts: each object's email-thread
    /// episode key (normalized subject, the same law the threading view uses)
    /// and its document class (v123). Scoped to the story's own evidence
    /// objects; sources without a subject or class simply stay absent, which
    /// sends their items down the original year-bucket path.
    public func storySourceContext(for objectIDs: [KnowledgeObject.ID]) async throws -> StorySourceContext {
        guard !objectIDs.isEmpty else { return .empty }
        var episodeKey: [KnowledgeObject.ID: String] = [:]
        var episodeDisplay: [String: String] = [:]
        var documentClass: [KnowledgeObject.ID: String] = [:]
        // Chunked IN-clause (stories touch tens of objects, not thousands).
        for slice in stride(from: 0, to: objectIDs.count, by: 200).map({ Array(objectIDs[$0..<min($0 + 200, objectIDs.count)]) }) {
            let marks = Array(repeating: "?", count: slice.count).joined(separator: ",")
            let rows = try await database.query("""
            SELECT id, document_class, metadata_json FROM knowledge_objects
            WHERE id IN (\(marks)) ORDER BY id;
            """, slice.map { SQLValue.uuid($0) })
            for row in rows {
                guard let id = row.uuid(0) else { continue }
                if let cls = row.string(1), !cls.isEmpty { documentClass[id] = cls }
                if let metaJSON = row.string(2) {
                    let meta = parseMetadataBag(metaJSON)
                    if let subject = meta.first(where: { $0.key.lowercased() == "subject" })?.value,
                       !subject.isEmpty {
                        let key = EmailThreadingService.normalizeSubject(subject)
                        episodeKey[id] = key
                        // First display subject wins, deterministically by object id order.
                        if episodeDisplay[key] == nil { episodeDisplay[key] = subject }
                    }
                }
            }
        }
        return StorySourceContext(episodeKeyByObject: episodeKey,
                                  episodeDisplayByKey: episodeDisplay,
                                  documentClassByObject: documentClass)
    }

    /// Email messages with their header digest (subject / from / date) pulled
    /// from KO metadata, plus the source file's content hash for exact-duplicate
    /// detection. Used by the email dedup + threading view. Filtered to objects
    /// whose metadata carries a Subject/From header, newest first.
    public func emailDigests(limit: Int = 3000) async throws -> [EmailDigestRow] {
        let rows = try await database.query("""
        SELECT k.id, k.content, k.metadata_json, k.created_at, f.url, f.content_hash
        FROM knowledge_objects k
        JOIN files f ON f.id = k.file_id
        WHERE k.metadata_json LIKE '%ubject%' OR k.metadata_json LIKE '%"from"%' OR k.metadata_json LIKE '%"From"%'
        ORDER BY k.created_at DESC
        LIMIT ?;
        """, [.integer(Int64(limit))])

        var out: [EmailDigestRow] = []
        out.reserveCapacity(rows.count)
        for row in rows {
            guard
                let id = row.uuid(0),
                let content = row.string(1),
                let metaJSON = row.string(2),
                let created = row.date(3),
                let urlString = row.string(4),
                let url = URL(string: urlString) ?? URL(string: urlString.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "")
            else { continue }
            let meta = parseMetadataBag(metaJSON)
            let subject = meta.first(where: { $0.key.lowercased() == "subject" })?.value ?? ""
            let from = meta.first(where: { $0.key.lowercased() == "from" })?.value ?? ""
            let dateRaw = meta.first(where: { $0.key.lowercased() == "date" })?.value
            // Only keep rows that actually look like email (have a subject or from).
            guard !subject.isEmpty || !from.isEmpty else { continue }
            out.append(EmailDigestRow(
                id: id,
                sourceFile: url,
                subject: subject,
                from: from,
                date: Self.parseEmailDate(dateRaw),
                contentHash: row.string(5) ?? "",
                preview: String(content.prefix(160)),
                createdAt: created))
        }
        return out
    }

    /// W-5.4 — the identity fields the source-independence key provider
    /// needs, one batch: the email Subject (when the KO is a message) and
    /// the source file's content hash. Object id / filename / rank are
    /// NEVER independence keys (C2.1); this returns only reliable identity.
    public func independenceIdentities(
        for ids: Set<KnowledgeObject.ID>
    ) async throws -> [KnowledgeObject.ID: (emailSubject: String?, contentHash: String?)] {
        guard !ids.isEmpty else { return [:] }
        var out: [KnowledgeObject.ID: (String?, String?)] = [:]
        let all = Array(ids)
        var start = 0
        while start < all.count {
            let batch = Array(all[start..<min(start + 200, all.count)])
            start += batch.count
            let placeholders = Array(repeating: "?", count: batch.count).joined(separator: ",")
            let rows = try await database.query("""
            SELECT k.id, k.metadata_json, f.content_hash
            FROM knowledge_objects k
            LEFT JOIN files f ON f.id = k.file_id
            WHERE k.id IN (\(placeholders));
            """, batch.map { .uuid($0) })
            for row in rows {
                guard let id = row.uuid(0) else { continue }
                var subject: String?
                if let metaJSON = row.string(1) {
                    let meta = parseMetadataBag(metaJSON)
                    let s = meta.first(where: { $0.key.lowercased() == "subject" })?.value
                    if let s, !s.isEmpty { subject = s }
                }
                out[id] = (subject, row.string(2))
            }
        }
        return out
    }

    /// Best-effort parse of an email Date header across common formats.
    nonisolated static func parseEmailDate(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: raw) { return d }
        let formats = [
            "EEE, d MMM yyyy HH:mm:ss Z",
            "EEE, d MMM yyyy HH:mm:ss",
            "d MMM yyyy HH:mm:ss Z",
            "yyyy-MM-dd HH:mm:ss Z",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd"
        ]
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        for fmt in formats {
            df.dateFormat = fmt
            if let d = df.date(from: raw) { return d }
        }
        return nil
    }

    /// Flatten the JSON metadata blob to a plain [String: String] —
    /// every value lands as its string form, integer/double/bool are
    /// coerced. We can re-parse on the consumer side when needed.
    private nonisolated func parseMetadataBag(_ json: String) -> [String: String] {
        guard let data = json.data(using: .utf8) else { return [:] }
        guard let parsed = try? JSONDecoder().decode([String: AnyCodable].self, from: data) else {
            return [:]
        }
        var out: [String: String] = [:]
        for (k, v) in parsed {
            switch v.value {
            case .string(let s): out[k] = s
            case .int(let i): out[k] = String(i)
            case .double(let d): out[k] = String(d)
            case .bool(let b): out[k] = String(b)
            default: continue
            }
        }
        return out
    }
}
