//
//  ChunksRepository.swift
//  Kalsmritikosh
//

import Foundation
import os

public actor ChunksRepository {
    private let database: Database

    public init(database: Database) {
        self.database = database
    }

    public func insertBatch(_ chunks: [Chunk]) async throws {
        try await insertBatch(chunks, lineage: [:])
    }

    /// L1 — insert chunks and record every block each was assembled from
    /// (`chunk_blocks`). A chunk with no lineage entry records its own
    /// `evidenceBlockID`, so single-block chunks are covered too.
    public func insertBatch(_ chunks: [Chunk], lineage: [Chunk.ID: [UUID]], blocks: [EvidenceBlock] = []) async throws {
        // P3 (owner 2026-12-06): one savepoint for the whole batch — one commit instead of one per row, all or nothing.
        let statements = Self.insertStatements(chunks, lineage: lineage, blocks: blocks)
        guard !statements.isEmpty else { return }
        try await database.withSavepoint("chunks_batch") { db in
            for statement in statements { try db.exec(statement.sql, statement.binds) }
        }
    }

    /// The exact statements `insertBatch` runs, so a caller can compose them into its own isolated
    /// savepoint (F28) instead of awaiting this actor across a transaction.
    /// F15/F25 — `blocks` are the evidence blocks the chunks were derived from (their content binds each
    /// chunk's `derivation_digest`); a chunk whose lineage names a block not given here gets no digest
    /// (a later reconciliation records its baseline).
    /// `certify: false` writes NO digest — for chunks whose text is not (yet) proven to follow from the
    /// evidence (e.g. pieces of an unproven parent): reconciliation must prove or rebuild them.
    nonisolated static func insertStatements(_ chunks: [Chunk], lineage: [Chunk.ID: [UUID]] = [:],
                                             blocks: [EvidenceBlock] = [],
                                             content extra: [UUID: ChunkDerivation.BlockContent] = [:],
                                             certify: Bool = true) -> [(sql: String, binds: [SQLValue])] {
        var out: [(sql: String, binds: [SQLValue])] = []
        let content = extra.merging(blocks.map { ($0.id, ChunkDerivation.content(of: $0)) }, uniquingKeysWith: { _, b in b })
        for chunk in chunks {
            let chunkLineage = lineage[chunk.id] ?? (chunk.evidenceBlockIDs.isEmpty ? chunk.allBlockIDs : chunk.evidenceBlockIDs)
            let digest = certify ? ChunkDerivation.digest(text: chunk.text, lineage: chunkLineage, content: content) : nil
            out.append(("""
            INSERT INTO chunks (id, object_id, ordinal, text, char_start, char_end, page_number, created_at, context_prefix, context_prefix_source, admit_embedding, evidence_block_id, block_kind, source_version_id, salience, context_template_version, derivation_digest)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
            """, [
                .uuid(chunk.id),
                .uuid(chunk.objectID),
                .integer(Int64(chunk.ordinal)),
                .text(chunk.text),
                .integer(Int64(chunk.characterRange.lowerBound)),
                .integer(Int64(chunk.characterRange.upperBound)),
                chunk.pageNumber.map { .integer(Int64($0)) } ?? .null,
                .date(chunk.createdAt),
                chunk.contextPrefix.map { .text($0) } ?? .null,
                chunk.contextPrefixSource.map { .text($0) } ?? .null,
                .integer(chunk.admitEmbedding ? 1 : 0),
                chunk.evidenceBlockID.map { .uuid($0) } ?? .null,
                chunk.blockKind.map { .text($0) } ?? .null,
                chunk.sourceVersionID.map { .uuid($0) } ?? .null,
                .real(chunk.salience),
                chunk.contextTemplateVersion.map { .integer(Int64($0)) } ?? .null,
                digest.map { .text($0) } ?? .null
            ]))
            for (i, blockID) in chunkLineage.enumerated() {
                out.append(("INSERT OR IGNORE INTO chunk_blocks (chunk_id, evidence_block_id, ordinal) VALUES (?, ?, ?);",
                            [.uuid(chunk.id), .uuid(blockID), .integer(Int64(i))]))
            }
        }
        return out
    }

    /// L1 — every block a chunk was assembled from, in reading order; falls
    /// back to the chunk's primary block for rows written before v133.
    public func blockIDs(forChunk chunkID: Chunk.ID) async throws -> [UUID] {
        let rows = try await database.query(
            "SELECT evidence_block_id FROM chunk_blocks WHERE chunk_id = ? ORDER BY ordinal;", [.uuid(chunkID)])
        let ids = rows.compactMap { $0.uuid(0) }
        if !ids.isEmpty { return ids }
        let primary = try await database.query(
            "SELECT evidence_block_id FROM chunks WHERE id = ?;", [.uuid(chunkID)])
        return primary.first?.uuid(0).map { [$0] } ?? []
    }

    /// G2-3 backfill — return chunks whose `context_prefix` is NULL
    /// AND that belong to a multi-chunk KO (single-chunk KOs are
    /// their own context — no prefix needed). Used by
    /// `ContextPrefixBackfiller` to fill in rows that timed out on
    /// the LLM during ingest.
    public func findChunksMissingContextPrefix(limit: Int = 100) async throws -> [Chunk] {
        let rows = try await database.query("""
        SELECT id, object_id, ordinal, text, char_start, char_end, page_number, created_at, context_prefix, context_prefix_source, evidence_block_id, block_kind, salience, context_template_version
        FROM chunks
        WHERE context_prefix IS NULL
          AND object_id IN (
            SELECT object_id FROM chunks GROUP BY object_id HAVING COUNT(*) >= 2
          )
        ORDER BY object_id ASC, ordinal ASC
        LIMIT ?;
        """, [.integer(Int64(limit))])
        return try await hydrateLineage(rows.compactMap(decode))
    }

    /// PERF.1 — chunks that have no vector yet (the embedding-pending set).
    /// A LEFT JOIN against `vectors` makes this the resumable work queue for the
    /// background embedding backfill: it survives restarts (a chunk with no
    /// vector is always re-found), so deferred embeddings can never be
    /// permanently lost — only delayed.
    /// v54 — model-aware: a chunk is "missing a vector" when it has no row in
    /// `chunk_embeddings` for the ACTIVE model. So when a second (quality) model
    /// is wired, its index backfills independently without disturbing the Apple
    /// index. `modelID` must match the active vector store's `embeddingModelID`.
    public func findChunksMissingVector(limit: Int = 128, modelID: String = "apple.nl.v1") async throws -> [Chunk] {
        let rows = try await database.query("""
        SELECT c.id, c.object_id, c.ordinal, c.text, c.char_start, c.char_end, c.page_number, c.created_at, c.context_prefix, c.context_prefix_source, c.evidence_block_id, c.block_kind
        FROM chunks c
        LEFT JOIN chunk_embeddings ce ON ce.chunk_id = c.id AND ce.model_id = ?
        WHERE ce.chunk_id IS NULL
          AND c.admit_embedding = 1 AND c.superseded_by_run IS NULL
        ORDER BY c.created_at DESC
        LIMIT ?;
        """, [.text(modelID), .integer(Int64(limit))])
        return try await hydrateLineage(rows.compactMap(decode))
    }

    /// F10 — one KEYSET page of chunks awaiting a vector for `modelID`, newest first by rowid,
    /// strictly older than `beforeRowID` (nil = from the newest). `lastRowID` is the cursor for the
    /// next page (nil when the page is empty). Paging past a page lets the drain move beyond chunks
    /// the embedder cannot vectorize instead of re-reading the same front page forever.
    public func findChunksMissingVectorPage(limit: Int, modelID: String,
                                            beforeRowID: Int64?) async throws -> (chunks: [Chunk], lastRowID: Int64?) {
        let rows = try await database.query("""
        SELECT c.id, c.object_id, c.ordinal, c.text, c.char_start, c.char_end, c.page_number, c.created_at, c.context_prefix, c.context_prefix_source, c.evidence_block_id, c.block_kind, c.rowid
        FROM chunks c
        LEFT JOIN chunk_embeddings ce ON ce.chunk_id = c.id AND ce.model_id = ?
        WHERE ce.chunk_id IS NULL
          AND c.admit_embedding = 1 AND c.superseded_by_run IS NULL
          AND (? IS NULL OR c.rowid < ?)
        ORDER BY c.rowid DESC
        LIMIT ?;
        """, [.text(modelID),
              beforeRowID.map { .integer($0) } ?? .null, beforeRowID.map { .integer($0) } ?? .null,
              .integer(Int64(limit))])
        let last = rows.last?.int(12)
        return (try await hydrateLineage(rows.compactMap(decode)), last)
    }

    /// Speed PERF-36 torrent (owner 2026-11-23) — not tested yet. Chunks of `objects` (the open case's / current question's
    /// documents) still awaiting a vector for `modelID`: the embedding drain takes these before the general pass.
    public func findChunksMissingVector(inObjects objects: Set<UUID>, limit: Int, modelID: String,
                                        excluding skip: Set<Chunk.ID> = []) async throws -> [Chunk] {
        guard !objects.isEmpty else { return [] }
        let json = String(data: try JSONSerialization.data(withJSONObject: objects.map(\.uuidString)), encoding: .utf8) ?? "[]"
        let skipJSON = String(data: try JSONSerialization.data(withJSONObject: skip.map(\.uuidString)), encoding: .utf8) ?? "[]"
        let rows = try await database.query("""
        SELECT c.id, c.object_id, c.ordinal, c.text, c.char_start, c.char_end, c.page_number, c.created_at, c.context_prefix, c.context_prefix_source, c.evidence_block_id, c.block_kind, c.rowid
        FROM chunks c
        LEFT JOIN chunk_embeddings ce ON ce.chunk_id = c.id AND ce.model_id = ?
        WHERE ce.chunk_id IS NULL
          AND c.admit_embedding = 1 AND c.superseded_by_run IS NULL
          AND upper(c.object_id) IN (SELECT upper(value) FROM json_each(?))
          AND upper(c.id) NOT IN (SELECT upper(value) FROM json_each(?))
        ORDER BY c.rowid DESC
        LIMIT ?;
        """, [.text(modelID), .text(json), .text(skipJSON), .integer(Int64(limit))])
        return try await hydrateLineage(rows.compactMap(decode))
    }

    /// PERF.1 — count of chunks awaiting embedding for the active model.
    public func countChunksMissingVector(modelID: String = "apple.nl.v1") async throws -> Int {
        let rows = try await database.query("""
        SELECT COUNT(*) FROM chunks c
        LEFT JOIN chunk_embeddings ce ON ce.chunk_id = c.id AND ce.model_id = ?
        WHERE ce.chunk_id IS NULL
          AND c.admit_embedding = 1 AND c.superseded_by_run IS NULL;
        """, [.text(modelID)])
        return Int(rows.first?.int(0) ?? 0)
    }

    /// G2-3 backfill counter — fast count for the Settings panel to
    /// surface "N chunks awaiting context backfill".
    public func countChunksMissingContextPrefix() async throws -> Int {
        let rows = try await database.query("""
        SELECT COUNT(*) FROM chunks
        WHERE context_prefix IS NULL
          AND object_id IN (
            SELECT object_id FROM chunks GROUP BY object_id HAVING COUNT(*) >= 2
          );
        """, [])
        return Int(rows.first?.int(0) ?? 0)
    }

    /// G2-3 — update only the context_prefix + source for one chunk.
    /// Used when the per-chunk context generator runs AFTER insertBatch
    /// (e.g. async backfill) or to overwrite a generator's prior output.
    public func updateContextPrefix(_ chunkID: Chunk.ID, prefix: String?, source: String?) async throws {
        try await database.exec(
            "UPDATE chunks SET context_prefix = ?, context_prefix_source = ? WHERE id = ?;",
            [
                prefix.map { .text($0) } ?? .null,
                source.map { .text($0) } ?? .null,
                .uuid(chunkID)
            ]
        )
    }

    public func count(forObject id: KnowledgeObject.ID) async throws -> Int {
        let rows = try await database.query(
            "SELECT COUNT(*) FROM chunks WHERE object_id = ? AND superseded_by_run IS NULL;",
            [.uuid(id)]
        )
        return Int(rows.first?.int(0) ?? 0)
    }

    /// All chunks for a KO, in ordinal order. Used by the
    /// SyntheticQuestionsBackfill to re-run the heuristic generator
    /// over chunks ingested before G2 wired the synthetic-question
    /// writer.
    public func findByObjectID(_ id: KnowledgeObject.ID) async throws -> [Chunk] {
        let rows = try await database.query("""
        SELECT id, object_id, ordinal, text, char_start, char_end, page_number, created_at, context_prefix, context_prefix_source, evidence_block_id, block_kind, salience, context_template_version
        FROM chunks WHERE object_id = ? AND superseded_by_run IS NULL ORDER BY ordinal ASC;
        """, [.uuid(id)])
        return try await hydrateLineage(rows.compactMap(decode))
    }

    /// G2-QA-PAIRS retrieval helper. Returns the ordinal-0 chunk for
    /// an objectID — used by HybridRetriever when a qa_pair match
    /// hydrates the answer-side KO into a `RetrievedChunk`.
    public func firstChunk(forObjectID id: KnowledgeObject.ID) async throws -> Chunk? {
        let rows = try await database.query("""
        SELECT id, object_id, ordinal, text, char_start, char_end, page_number, created_at, context_prefix, context_prefix_source, evidence_block_id, block_kind, salience, context_template_version
        FROM chunks WHERE object_id = ? AND review_status IS NULL AND superseded_by_run IS NULL ORDER BY ordinal ASC LIMIT 1;
        """, [.uuid(id)])
        return try await hydrateLineage(rows.compactMap(decode)).first
    }

    /// F08 — ids of the chunks belonging to `sourceVersionIDs`: the candidate set that restricts a
    /// vector scan to a case BEFORE its top-k cut. Capped; the cap is the caller's recall budget.
    public func chunkIDs(sourceVersionIDs: Set<UUID>, limit: Int) async throws -> [Chunk.ID] {
        guard !sourceVersionIDs.isEmpty else { return [] }
        let ids = sourceVersionIDs.sorted { $0.uuidString < $1.uuidString }
        return try await database.query("""
            SELECT id FROM chunks WHERE source_version_id IN (\(ids.map { _ in "?" }.joined(separator: ",")))
               AND review_status IS NULL AND superseded_by_run IS NULL ORDER BY rowid LIMIT ?;
            """, ids.map { .uuid($0) } + [.integer(Int64(limit))]).compactMap { $0.uuid(0) }
    }

    /// F08 — chunks by id, restricted to `sourceVersionIDs` in the query, each carrying its version.
    public func findByIDs(_ ids: [Chunk.ID], sourceVersionIDs: Set<UUID>) async throws -> [Chunk] {
        guard !ids.isEmpty, !sourceVersionIDs.isEmpty else { return [] }
        let vs = sourceVersionIDs.sorted { $0.uuidString < $1.uuidString }
        var out: [Chunk] = []
        for id in ids {
            let rows = try await database.query("""
                SELECT id, object_id, ordinal, text, char_start, char_end, page_number, created_at, context_prefix, context_prefix_source, evidence_block_id, block_kind, salience, context_template_version, source_version_id
                FROM chunks WHERE id = ? AND review_status IS NULL
                  AND source_version_id IN (\(vs.map { _ in "?" }.joined(separator: ","))) LIMIT 1;
                """, [.uuid(id)] + vs.map { .uuid($0) })
            if let row = rows.first, let chunk = decode(row) { out.append(chunk) }
        }
        // Case bench 2026-10-24: without the lineage a packed chunk exposed only its first block,
        // so the facts stated in its later blocks ("Location: Center Island, WA") never rode the
        // retrieval and "Where did the accident happen?" was answered with passages.
        return try await hydrateLineage(out)
    }

    public func findByIDs(_ ids: [Chunk.ID]) async throws -> [Chunk] {
        guard !ids.isEmpty else { return [] }
        var chunks: [Chunk] = []
        for id in ids {
            // Rejected chunks are excluded here too, so a passage a user
            // soft-excluded stops surfacing via vector-hit / synth hydration.
            let rows = try await database.query("""
            SELECT id, object_id, ordinal, text, char_start, char_end, page_number, created_at, context_prefix, context_prefix_source, evidence_block_id, block_kind, salience, context_template_version
            FROM chunks WHERE id = ? AND review_status IS NULL LIMIT 1;
            """, [.uuid(id)])
            if let row = rows.first, let chunk = decode(row) {
                chunks.append(chunk)
            }
        }
        return try await hydrateLineage(chunks)
    }

    /// F08 — keyword search restricted to `sourceVersionIDs` INSIDE the query (before ranking/LIMIT),
    /// so a small authorized scope is not crowded out by higher-ranked chunks from elsewhere. Chunks
    /// come back stamped with their source version. Large scopes are queried in bounded batches.
    public func searchFTS(_ query: String, limit: Int, sourceVersionIDs: Set<UUID>) async throws -> [Chunk] {
        let match = FTSQuerySanitizer.sanitize(query)
        guard !match.isEmpty, !sourceVersionIDs.isEmpty else { return [] }
        let ids = sourceVersionIDs.sorted { $0.uuidString < $1.uuidString }
        var out: [Chunk] = []
        for start in stride(from: 0, to: ids.count, by: 400) {
            let slice = ids[start..<min(start + 400, ids.count)]
            let qs = slice.map { _ in "?" }.joined(separator: ",")
            let rows = try await database.query("""
            SELECT c.id, c.object_id, c.ordinal, c.text, c.char_start, c.char_end, c.page_number, c.created_at, c.context_prefix, c.context_prefix_source, c.evidence_block_id, c.block_kind, c.source_version_id
            FROM chunks c
            JOIN chunks_fts ON chunks_fts.rowid = c.rowid
            WHERE chunks_fts.text MATCH ? AND c.review_status IS NULL AND c.superseded_by_run IS NULL AND c.source_version_id IN (\(qs))
            ORDER BY rank
            LIMIT ?;
            """, [.text(match)] + slice.map { .uuid($0) } + [.integer(Int64(limit))])
            for r in rows {
                guard let c = decode(r) else { continue }
                out.append(r.uuid(12).map { c.withSourceVersion($0) } ?? c)
            }
            if out.count >= limit { break }
        }
        // D4 — Chinese, Japanese, Korean or Thai words inside a sentence, through the CJK index (same scope, inside the query).
        let cjk = FTSQuerySanitizer.cjkAny(query)
        if !cjk.isEmpty {
            var extra: [Chunk] = []
            for start in stride(from: 0, to: ids.count, by: 400) {
                let slice = Array(ids[start..<min(start + 400, ids.count)])
                for r in await cjkRows(cjk, limit: limit, versions: slice) {
                    guard let c = decode(r) else { continue }
                    extra.append(r.uuid(12).map { c.withSourceVersion($0) } ?? c)
                }
                if extra.count >= limit { break }
            }
            out = Self.interleaved(out, extra, limit: limit)
        }
        return try await hydrateLineage(Array(out.prefix(limit)))
    }

    /// D4 — the live, unrejected passages the CJK index (`chunks_cjk_fts`, v239) matches for `match` (an expression from
    /// `FTSQuerySanitizer.cjkAny` / `cjkPhrase`), best first, optionally only of `versions`. Columns as the FTS searches
    /// select them (the source version at 12). A ledger without the index (or a failed read) gives none, logged — the
    /// ordinary keyword lane still answers.
    private func cjkRows(_ match: String, limit: Int, versions: [UUID]?) async -> [SQLRow] {
        var sql = """
        SELECT c.id, c.object_id, c.ordinal, c.text, c.char_start, c.char_end, c.page_number, c.created_at, c.context_prefix, c.context_prefix_source, c.evidence_block_id, c.block_kind, c.source_version_id
        FROM chunks c
        JOIN chunks_cjk_fts ON chunks_cjk_fts.rowid = c.rowid
        WHERE chunks_cjk_fts.grams MATCH ? AND c.review_status IS NULL AND c.superseded_by_run IS NULL
        """
        var binds: [SQLValue] = [.text(match)]
        if let versions {
            guard !versions.isEmpty else { return [] }
            sql += " AND c.source_version_id IN (\(versions.map { _ in "?" }.joined(separator: ",")))"
            binds += versions.map { .uuid($0) }
        }
        sql += "\nORDER BY rank\nLIMIT ?;"
        binds.append(.integer(Int64(limit)))
        do {
            return try await database.query(sql, binds)
        } catch {
            KalsmritikoshLog.storage.error("CJK keyword search failed; the ordinary keyword search stands: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// D4 — two ranked lists taken in turn (first, second, first, …), each passage once, at most `limit`: neither the
    /// ordinary keyword hits nor the CJK hits crowd the other out of a mixed query.
    nonisolated static func interleaved(_ a: [Chunk], _ b: [Chunk], limit: Int) -> [Chunk] {
        var out: [Chunk] = []
        var seen = Set<Chunk.ID>()
        var i = 0, j = 0
        while out.count < limit && (i < a.count || j < b.count) {
            if i < a.count {
                if seen.insert(a[i].id).inserted { out.append(a[i]) }
                i += 1
            }
            if out.count < limit, j < b.count {
                if seen.insert(b[j].id).inserted { out.append(b[j]) }
                j += 1
            }
        }
        return out
    }

    /// N2 — passages containing `text` as a phrase (words adjacent, in order), through
    /// `FTSQuerySanitizer.phrase` — never raw text into MATCH. With `sourceVersionIDs` the
    /// restriction is inside the query (before LIMIT), as in the scoped `searchFTS`; an empty set
    /// returns nothing. Chunks come back stamped with their source version.
    public func searchFTSPhrase(_ text: String, limit: Int, sourceVersionIDs: Set<UUID>? = nil) async throws -> [Chunk] {
        let match = FTSQuerySanitizer.phrase(text)
        guard !match.isEmpty else { return [] }
        let select = """
        SELECT c.id, c.object_id, c.ordinal, c.text, c.char_start, c.char_end, c.page_number, c.created_at, c.context_prefix, c.context_prefix_source, c.evidence_block_id, c.block_kind, c.source_version_id
        FROM chunks c
        JOIN chunks_fts ON chunks_fts.rowid = c.rowid
        WHERE chunks_fts.text MATCH ? AND c.review_status IS NULL AND c.superseded_by_run IS NULL
        """
        var out: [Chunk] = []
        func collect(_ rows: [SQLRow]) {
            for r in rows {
                guard let c = decode(r) else { continue }
                out.append(r.uuid(12).map { c.withSourceVersion($0) } ?? c)
            }
        }
        if let sourceVersionIDs {
            guard !sourceVersionIDs.isEmpty else { return [] }
            let ids = sourceVersionIDs.sorted { $0.uuidString < $1.uuidString }
            for start in stride(from: 0, to: ids.count, by: 400) {
                let slice = ids[start..<min(start + 400, ids.count)]
                let qs = slice.map { _ in "?" }.joined(separator: ",")
                collect(try await database.query(select + " AND c.source_version_id IN (\(qs))\nORDER BY rank\nLIMIT ?;",
                                                 [.text(match)] + slice.map { .uuid($0) } + [.integer(Int64(limit))]))
                if out.count >= limit { break }
            }
        } else {
            collect(try await database.query(select + "\nORDER BY rank\nLIMIT ?;", [.text(match), .integer(Int64(limit))]))
        }
        // D4 — a phrase with Chinese, Japanese, Korean or Thai characters: each run found inside a sentence too.
        let cjk = FTSQuerySanitizer.cjkPhrase(text)
        if !cjk.isEmpty {
            var extra: [Chunk] = []
            if let sourceVersionIDs {
                let ids = sourceVersionIDs.sorted { $0.uuidString < $1.uuidString }
                for start in stride(from: 0, to: ids.count, by: 400) {
                    for r in await cjkRows(cjk, limit: limit, versions: Array(ids[start..<min(start + 400, ids.count)])) {
                        guard let c = decode(r) else { continue }
                        extra.append(r.uuid(12).map { c.withSourceVersion($0) } ?? c)
                    }
                    if extra.count >= limit { break }
                }
            } else {
                for r in await cjkRows(cjk, limit: limit, versions: nil) {
                    guard let c = decode(r) else { continue }
                    extra.append(r.uuid(12).map { c.withSourceVersion($0) } ?? c)
                }
            }
            out = Self.interleaved(out, extra, limit: limit)
        }
        return try await hydrateLineage(Array(out.prefix(limit)))
    }

    public func searchFTS(_ query: String, limit: Int = 50) async throws -> [Chunk] {
        // V1.1 U2.5 — NEVER pass raw query text to FTS5 (task #40: it raised a
        // logic error on ordinary punctuation and the keyword layer went silently
        // dead). Sanitize to a quoted-term OR expression of INFORMATIVE tokens.
        let match = FTSQuerySanitizer.sanitize(query)
        guard !match.isEmpty else {
            // F4.1 — GRACEFUL, COUNTED abstention: no informative token remains
            // (all stopwords/noise). The keyword layer abstains and other layers
            // carry — same behavior as pre-F4 for this class, now VISIBLE.
            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                KalsmritikoshLog.storage.info("FTS abstained (no informative token): \(String(query.prefix(60)), privacy: .private)")
            }
            return []
        }
        let rows = try await database.query("""
        SELECT c.id, c.object_id, c.ordinal, c.text, c.char_start, c.char_end, c.page_number, c.created_at, c.context_prefix, c.context_prefix_source, c.evidence_block_id, c.block_kind
        FROM chunks c
        JOIN chunks_fts ON chunks_fts.rowid = c.rowid
        WHERE chunks_fts.text MATCH ? AND c.review_status IS NULL AND c.superseded_by_run IS NULL
        ORDER BY rank
        LIMIT ?;
        """, [.text(match), .integer(Int64(limit))])
        // D4 — Chinese, Japanese, Korean or Thai words inside a sentence, through the CJK index.
        let cjk = FTSQuerySanitizer.cjkAny(query)
        guard !cjk.isEmpty else { return try await hydrateLineage(rows.compactMap(decode)) }
        let extra = await cjkRows(cjk, limit: limit, versions: nil).compactMap(decode)
        return try await hydrateLineage(Self.interleaved(rows.compactMap(decode), extra, limit: limit))
    }

    /// W1-1 — run a search compiled by `AdvancedSearchCompiler`. The FTS
    /// expression is used AS GIVEN: it is safe only because the compiler quotes
    /// every user term and writes every operator itself — never pass user text
    /// here directly. Filters are bound parameters. With no expression, the
    /// filters alone select passages (newest file first).
    public func searchAdvanced(_ compiled: CompiledSearch, limit: Int = 50) async throws -> [Chunk] {
        guard !compiled.isEmpty else { return [] }
        let (fragment, filterBinds) = Self.advancedFragment(compiled)
        var sql = """
        SELECT c.id, c.object_id, c.ordinal, c.text, c.char_start, c.char_end, c.page_number, c.created_at, c.context_prefix, c.context_prefix_source, c.evidence_block_id, c.block_kind
        FROM chunks c
        """ + fragment
        var binds = filterBinds
        sql += compiled.ftsExpression != nil && compiled.booleanPieces == nil ? "\nORDER BY rank" : "\nORDER BY f.modified_at DESC"
        sql += "\nLIMIT ?;"
        binds.append(.integer(Int64(limit)))
        let rows = try await database.query(sql, binds)
        return try await hydrateLineage(rows.compactMap(decode))
    }

    /// W3-5 — distinct documents matching advanced syntax, optionally only those created since `since`
    /// (rules on ingest) — the same joins and filters as `searchAdvanced`.
    public func objectsMatchingAdvanced(_ compiled: CompiledSearch, since: Date? = nil, limit: Int = 100_000) async throws -> [UUID] {
        guard !compiled.isEmpty else { return [] }
        let (fragment, filterBinds) = Self.advancedFragment(compiled)
        var sql = "SELECT DISTINCT c.object_id FROM chunks c" + fragment
        var binds = filterBinds
        if let since { sql += " AND ko.created_at >= ?"; binds.append(.date(since)) }
        sql += "\nLIMIT ?;"
        binds.append(.integer(Int64(limit)))
        return try await database.query(sql, binds).compactMap { $0.uuid(0) }
    }

    /// Joins + WHERE clause (starting with a newline) and binds for compiled advanced syntax.
    nonisolated static func advancedFragment(_ compiled: CompiledSearch) -> (String, [SQLValue]) {
        var sql = ""
        var binds: [SQLValue] = []
        let pieces = compiled.booleanPieces
        if compiled.ftsExpression != nil, pieces == nil { sql += "\nJOIN chunks_fts ON chunks_fts.rowid = c.rowid" }
        sql += "\nJOIN knowledge_objects ko ON ko.id = c.object_id\nJOIN files f ON f.id = ko.file_id"
        sql += "\nWHERE c.review_status IS NULL AND c.superseded_by_run IS NULL"
        if let pieces {
            // A7 — Chinese, Japanese, Korean or Thai terms: each operand in its own index, the operators in SQL (FTS5's
            // binary NOT is "and not"). Every expression is a bound value; the pieces' operators are the compiler's own.
            let fts = "c.rowid IN (SELECT rowid FROM chunks_fts WHERE chunks_fts.text MATCH ?)"
            let cjk = "c.rowid IN (SELECT rowid FROM chunks_cjk_fts WHERE chunks_cjk_fts.grams MATCH ?)"
            var parts: [String] = []
            for piece in pieces {
                let fields = piece.split(separator: AdvancedSearchCompiler.pieceSeparator, omittingEmptySubsequences: false).map(String.init)
                switch fields[0] {
                case "AND", "OR", "(", ")": parts.append(fields[0])
                case "NOT": parts.append("AND NOT")
                case "fts" where fields.count == 2: parts.append(fts); binds.append(.text(fields[1]))
                case "cjk" where fields.count == 2: parts.append(cjk); binds.append(.text(fields[1]))
                case "both" where fields.count == 3:
                    parts.append("(\(cjk) AND \(fts))"); binds.append(.text(fields[1])); binds.append(.text(fields[2]))
                default: continue
                }
            }
            if !parts.isEmpty { sql += " AND (" + parts.joined(separator: " ") + ")" }
        } else if let fts = compiled.ftsExpression {
            sql += " AND chunks_fts.text MATCH ?"
            binds.append(.text(fts))
        }
        for f in compiled.filters {
            let clause: String
            switch f.field {
            case .type:
                clause = "ko.source_type = ? COLLATE NOCASE"
                binds.append(.text(f.value))
            case .file:
                clause = "f.url LIKE ? ESCAPE '\\'"
                binds.append(.text("%" + Self.likeEscaped(f.value) + "%"))
            case .before:
                clause = "f.modified_at < ?"
                binds.append(.real(f.epoch ?? 0))
            case .after:
                clause = "f.modified_at > ?"
                binds.append(.real(f.epoch ?? 0))
            case .entity:
                clause = "EXISTS (SELECT 1 FROM entity_mentions m WHERE m.source_object_id = c.object_id AND (m.normalized LIKE ? ESCAPE '\\' OR m.surface LIKE ? ESCAPE '\\'))"
                let pattern = "%" + Self.likeEscaped(f.value.lowercased()) + "%"
                binds.append(.text(pattern)); binds.append(.text(pattern))
            case .tag:
                clause = """
                EXISTS (SELECT 1 FROM user_tag_links l JOIN user_tags t ON t.id = l.tag_id
                        WHERE t.name = ? COLLATE NOCASE AND t.retired_at IS NULL AND l.removed_at IS NULL
                          AND ((l.subject_kind = 'object' AND l.subject_id = c.object_id)
                            OR (l.subject_kind = 'chunk' AND l.subject_id = c.id)))
                """
                binds.append(.text(f.value))
            case .group:
                // X-2 — members of every live group with this name and of every live group beneath it.
                clause = """
                EXISTS (WITH RECURSIVE b(id) AS (
                            SELECT id FROM user_groups WHERE name = ? COLLATE NOCASE AND retired_at IS NULL
                            UNION SELECT g.id FROM user_groups g JOIN b ON g.parent_id = b.id WHERE g.retired_at IS NULL)
                        SELECT 1 FROM user_group_members m
                        WHERE m.group_id IN (SELECT id FROM b) AND m.object_id = c.object_id AND m.removed_at IS NULL)
                """
                binds.append(.text(f.value))
            }
            sql += f.negated ? " AND NOT (\(clause))" : " AND (\(clause))"
        }
        return (sql, binds)
    }

    private nonisolated static func likeEscaped(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }

    // MARK: - P2.2 · document-level FTS, so `knowledge_objects_fts` is READ
    //
    // `knowledge_objects_fts` has been trigger-maintained on EVERY
    // knowledge_objects write since v14 and queried by NOTHING. The obvious
    // conclusion — that it is redundant against `chunks_fts` — is wrong, and
    // the difference is structural rather than a matter of degree:
    //
    //   chunks_fts indexes each chunk SEPARATELY. A multi-word phrase whose
    //   words fall either side of a chunk boundary can never match it, because
    //   no single indexed row contains the whole phrase.
    //   knowledge_objects_fts indexes the WHOLE document, so the same phrase
    //   matches.
    //
    // That is exactly the class of query a chunked index is blind to, and it is
    // not a rare one: a name, a clause, or an address split across a boundary
    // is common. So the write was never waste — the READ was missing.
    //
    // Used as a FALLBACK, not a replacement: chunk-level hits are more precise
    // (they carry the passage) and stay the primary lane. This runs only when
    // the chunk lane found nothing, and hydrates the matched documents' chunks
    // so downstream code receives the same shape either way.

    /// Chunks belonging to documents whose FULL TEXT matches — the cross-chunk
    /// phrase lane. Deterministic order; bounded per document so one long
    /// document cannot crowd out the rest.
    public func searchDocumentFTS(_ query: String, documentLimit: Int = 8,
                                  chunksPerDocument: Int = 4) async throws -> [Chunk] {
        let match = FTSQuerySanitizer.sanitize(query)
        var ids: [UUID] = []
        if !match.isEmpty {
            ids = try await database.query("""
            SELECT k.id
            FROM knowledge_objects k
            JOIN knowledge_objects_fts ON knowledge_objects_fts.rowid = k.rowid
            WHERE knowledge_objects_fts.content MATCH ?
            ORDER BY rank
            LIMIT ?;
            """, [.text(match), .integer(Int64(documentLimit))]).compactMap { $0.uuid(0) }
        }
        // Release list A7 (2026-12-22): a Chinese, Japanese, Korean or Thai word inside a sentence is not a token of the
        // whole-document index; the documents the CJK index (v239) finds it in follow.
        let cjk = FTSQuerySanitizer.cjkAny(query)
        if !cjk.isEmpty, ids.count < documentLimit {
            var seen = Set(ids)
            for r in await cjkRows(cjk, limit: documentLimit * 8, versions: nil) {
                guard let id = r.uuid(1), seen.insert(id).inserted else { continue }
                ids.append(id)
                if ids.count == documentLimit { break }
            }
        }
        guard !ids.isEmpty else { return [] }

        var out: [Chunk] = []
        for id in ids {
            // Leading chunks of the document: without a per-chunk score there
            // is no honest ranking WITHIN the document, and pretending
            // otherwise would invent precision. Ordinal order is at least
            // truthful and stable.
            let rows = try await database.query("""
            SELECT id, object_id, ordinal, text, char_start, char_end, page_number, created_at, context_prefix, context_prefix_source, evidence_block_id, block_kind
            FROM chunks
            WHERE object_id = ? AND review_status IS NULL AND superseded_by_run IS NULL
            ORDER BY ordinal ASC LIMIT ?;
            """, [.uuid(id), .integer(Int64(chunksPerDocument))])
            out.append(contentsOf: try await hydrateLineage(rows.compactMap(decode)))
        }
        return out
    }

    /// A deterministic sample of embeddable, non-rejected chunks (ordered by
    /// rowid, so the same DB yields the same sample). Used by the retrieval
    /// self-eval to measure recall@k on the user's OWN data.
    public func sample(limit: Int) async throws -> [Chunk] {
        let rows = try await database.query("""
        SELECT id, object_id, ordinal, text, char_start, char_end, page_number, created_at, context_prefix, context_prefix_source, evidence_block_id, block_kind, salience, context_template_version
        FROM chunks
        WHERE review_status IS NULL AND superseded_by_run IS NULL AND admit_embedding = 1 AND length(text) >= 40
        ORDER BY rowid
        LIMIT ?;
        """, [.integer(Int64(limit))])
        return try await hydrateLineage(rows.compactMap(decode))
    }

    /// Chunks whose `evidence_block_id` is one of `blockIDs` (non-rejected).
    /// Slot-aware retrieval uses this to pull the block that CARRIES a
    /// requested fact value into the candidate set regardless of bm25 rank;
    /// the chunks still pass through the caller's scope filter downstream.
    public func chunksForEvidenceBlocks(_ blockIDs: [UUID], limit: Int = 60) async throws -> [Chunk] {
        let ids = Array(Set(blockIDs)).prefix(200)
        guard !ids.isEmpty else { return [] }
        let placeholders = ids.map { _ in "?" }.joined(separator: ",")
        let rows = try await database.query("""
        SELECT id, object_id, ordinal, text, char_start, char_end, page_number, created_at, context_prefix, context_prefix_source, evidence_block_id, block_kind, salience, context_template_version
        FROM chunks
        WHERE (evidence_block_id IN (\(placeholders))
               OR id IN (SELECT chunk_id FROM chunk_blocks WHERE evidence_block_id IN (\(placeholders))))
          AND review_status IS NULL AND superseded_by_run IS NULL
        ORDER BY rowid
        LIMIT ?;
        """, ids.map { SQLValue.uuid($0) } + ids.map { SQLValue.uuid($0) } + [.integer(Int64(limit))])
        return try await hydrateLineage(rows.compactMap(decode))
    }

    // MARK: - Human-in-loop review status (v51)

    /// Soft-exclude ("reject") or restore a chunk. "rejected" excludes it from
    /// FTS, vector-hit hydration, and first-chunk lookups; nil restores it. The
    /// row and text are never deleted. Distinct from `admit_embedding` (the
    /// ingest-time noise gate) — this is an explicit human decision.
    public func setReviewStatus(_ id: Chunk.ID, _ status: String?) async throws {
        try await database.exec(
            "UPDATE chunks SET review_status = ? WHERE id = ?;",
            [status.map { .text($0) } ?? .null, .uuid(id)]
        )
    }

    /// L1 — attach each chunk's full block lineage (`chunk_blocks`) in ONE
    /// batched query. Rows written before v133 have no lineage rows and keep
    /// their primary block via `allBlockIDs`.
    private func hydrateLineage(_ chunks: [Chunk]) async throws -> [Chunk] {
        guard !chunks.isEmpty else { return chunks }
        var lineage: [UUID: [UUID]] = [:]
        let ids = chunks.map(\.id)
        for slice in stride(from: 0, to: ids.count, by: 400).map({ Array(ids[$0..<min($0 + 400, ids.count)]) }) {
            let qs = slice.map { _ in "?" }.joined(separator: ",")
            let rows = try await database.query("""
            SELECT chunk_id, evidence_block_id FROM chunk_blocks WHERE chunk_id IN (\(qs)) ORDER BY chunk_id, ordinal;
            """, slice.map { .uuid($0) })
            for r in rows {
                guard let c = r.uuid(0), let b = r.uuid(1) else { continue }
                lineage[c, default: []].append(b)
            }
        }
        guard !lineage.isEmpty else { return chunks }
        return chunks.map { c in lineage[c.id].map { c.withBlockIDs($0) } ?? c }
    }

    private func decode(_ row: SQLRow) -> Chunk? {
        guard
            let id = row.uuid(0),
            let objectID = row.uuid(1),
            let ordinal = row.int(2),
            let text = row.string(3),
            let start = row.int(4),
            let end = row.int(5),
            let created = row.date(7)
        else { return nil }
        return Chunk(
            id: id,
            objectID: objectID,
            ordinal: Int(ordinal),
            text: text,
            characterRange: Int(start)..<Int(end),
            pageNumber: row.int(6).map(Int.init),
            createdAt: created,
            contextPrefix: row.string(8),
            contextPrefixSource: row.string(9),
            // v54 — the evidence-first block link. Written by insertBatch but
            // omitted from every SELECT until now, so readers always saw nil and
            // the chunk→EvidenceBlock provenance was unusable at query time.
            // Optional row accessors return nil when a SELECT doesn't project
            // these columns, so this is safe for the (few) narrower queries.
            evidenceBlockID: row.uuid(10),
            blockKind: row.string(11),
            // S2-U1 — projected only by SELECTs that carry column 12; narrower
            // queries fall back to the neutral prior, same as legacy rows.
            // F08 — projected (column 14) only by the scoped readers; nil everywhere else.
            sourceVersionID: row.uuid(14),
            salience: row.double(12) ?? SalienceTable.neutral,
            contextTemplateVersion: row.int(13).map(Int.init)
        )
    }
}
