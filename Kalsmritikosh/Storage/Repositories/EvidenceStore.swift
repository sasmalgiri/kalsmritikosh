//
//  EvidenceStore.swift
//  Kalsmritikosh
//
//  A1 (2/3) — persistence for the canonical structural evidence layer (schema
//  v37): source_versions, evidence_blocks, document_profiles, parser_runs. This
//  is the authoritative store the ingest pipeline (A2) writes to and the block
//  compatibility projection (A1 3/3) reads from. Raw sqlite3 C-API style,
//  matching the other repositories; the Database actor owns the connection.
//

import Foundation
import os

/// PA-PROD B6 — a block resolved to its CANONICAL KnowledgeObject owner and a reopenable source
/// version. Unlike `ResolvedEvidenceReference` (which historically carried `logical_source_id` in
/// the objectID slot), `knowledgeObjectID` is a real `knowledge_objects` row.
public struct ResolvedEvidenceBlock: Sendable, Equatable {
    public let blockID: EvidenceBlock.ID
    public let knowledgeObjectID: KnowledgeObject.ID
    public let sourceVersionID: UUID
    public nonisolated init(blockID: EvidenceBlock.ID, knowledgeObjectID: KnowledgeObject.ID, sourceVersionID: UUID) {
        self.blockID = blockID; self.knowledgeObjectID = knowledgeObjectID; self.sourceVersionID = sourceVersionID
    }
}

/// The outcome of resolving one block for canonical Claim evidence. Ambiguity (multiple distinct
/// KnowledgeObject owners) and absence (missing block, no owner, or no reopenable version) are
/// EXPLICIT — the producer must never guess a KnowledgeObject id or substitute `logical_source_id`.
public enum CanonicalBlockResolution: Sendable, Equatable {
    case resolved(ResolvedEvidenceBlock)
    case unresolved(blockID: EvidenceBlock.ID)
    case ambiguous(blockID: EvidenceBlock.ID)
}

/// USF-002.1 — the COMMITTED outcome of attaching a structural document, returned only after the
/// savepoint commits. Readiness may advance structural / metadata / OCR dimensions ONLY from this
/// receipt (never from the parser's in-memory result). A persistence failure throws instead of
/// producing a receipt, so a source can never claim structural readiness on uncommitted blocks.
public struct StructuralPersistenceReceipt: Sendable, Hashable {
    public let sourceVersionID: UUID
    public let sourceDocumentID: UUID
    public let parserRunID: UUID
    public let blockCount: Int
    public let substantiveBlockCount: Int
    public let locatedSubstantiveBlockCount: Int
    public let ocrBlockCount: Int
    /// D8 (2026-12-21) — speech-transcript blocks, and those transcribed in a language that was not known (this Mac's).
    public var asrBlockCount = 0
    public var asrLanguageUnknownCount = 0
    public let extractionStatus: ExtractionStatus
    public let warningCount: Int
    public let parserID: String
    public let parserVersion: String

    /// D8 — the transcript counts of `blocks` (speech blocks, and those whose language was not known).
    static func asrCounts(_ blocks: [EvidenceBlock]) -> (asr: Int, unknown: Int) {
        let asr = blocks.filter { $0.extractionMethod == .asr }
        let unknown = asr.filter { b in
            if case .bool(let known)? = b.attributes[TranscriptHandOff.languageKnownKey]?.value { return !known }
            return true
        }
        return (asr.count, unknown.count)
    }

    /// Structural extraction is fully ready only when the parser reported COMPLETE and every
    /// substantive block is located. A `.partial` parse (or a missing locator) is never ready.
    public var isStructurallyComplete: Bool {
        extractionStatus == .complete && substantiveBlockCount > 0
            && locatedSubstantiveBlockCount == substantiveBlockCount
    }
}

public actor EvidenceStore: EvidenceBlockResolving {
    private let database: Database

    public init(database: Database) {
        self.database = database
    }

    /// The document already attached to `doc`'s version when it is another document of the same logical source and bytes
    /// that holds no live evidence block (nil otherwise — the identity gate then decides).
    private func emptyAttachedDocument(for doc: ParsedDocument) async throws -> UUID? {
        guard let v = try await database.query("""
            SELECT logical_source_id, content_hash, document_id FROM source_versions WHERE id = ?;
            """, [.uuid(doc.sourceVersionID)]).first,
              let existing = v.uuid(2), existing != doc.id,
              v.uuid(0) == doc.logicalSourceID, (v.string(1) ?? "").lowercased() == doc.contentHash.lowercased() else { return nil }
        // Fail closed: when the ledger cannot say whether the attached document holds live evidence (an older schema
        // without supersession, CI 51528892591), nothing is re-used and the identity gate decides.
        do {
            let carried = try await database.query("""
                SELECT 1 FROM evidence_blocks WHERE document_id = ? AND superseded_by_run IS NULL LIMIT 1;
                """, [.uuid(existing)])
            return carried.isEmpty ? existing : nil
        } catch {
            KalsmritikoshLog.storage.error("Re-read check could not read evidence blocks; the identity gate decides: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    // MARK: - Write

    /// USF-001.1 — ATTACH a parsed document to the source version universal intake already
    /// created, in ONE savepoint. EvidenceStore never inserts or retires a `source_versions`
    /// row: intake is the sole version authority. The attachment is fully fail-closed — the
    /// version must exist, its logical source + normalized content hash must match the parsed
    /// document, and its `document_id` must be NULL or already this document. Any mismatch
    /// writes nothing (no partial source_documents row).
    @discardableResult
    public func persist(
        _ doc: ParsedDocument,
        parser: String,
        parserVersion: String,
        sizeBytes: Int64 = 0,
        originalURL: String? = nil,
        makeCurrent: Bool = true,
        startedAt: Date,
        endedAt: Date = Date()
    ) async throws -> StructuralPersistenceReceipt {
        // A10 walk (2026-12-22): a file read again (a page with no text is never "done", so "Read all folders" reads it
        // again) comes with a new document id; refused by the identity gate, it was retried every half minute for ever
        // and the reading never finished. A version's document is attached once (a ledger rule), so a re-read of the same
        // version and bytes whose attached document holds NO live evidence block is stored under that document's id —
        // nothing is duplicated (it held nothing) and nothing re-pointed. Otherwise the gate below decides, as before.
        var doc = doc
        if let existing = try await emptyAttachedDocument(for: doc) {
            doc = doc.rekeyed(to: existing)
            KalsmritikoshLog.ingestion.notice("Structural: a re-read is stored under the version's earlier, empty document")
        }
        let now = Date().timeIntervalSince1970
        let profile = DocumentProfile.from(doc, parser: parser, parserVersion: parserVersion, sizeBytes: sizeBytes)
        let docHash = doc.contentHash.lowercased()
        let parserRunID = UUID()
        // USF-002.1 — the committed receipt is computed from the blocks this savepoint persists.
        let substantive = doc.meaningfulBlocks
        let receipt = StructuralPersistenceReceipt(
            sourceVersionID: doc.sourceVersionID, sourceDocumentID: doc.id, parserRunID: parserRunID,
            blockCount: doc.blocks.count, substantiveBlockCount: substantive.count,
            locatedSubstantiveBlockCount: substantive.filter { $0.locator.isResolvable }.count,
            ocrBlockCount: doc.blocks.filter { $0.extractionMethod == .ocr }.count,
            asrBlockCount: StructuralPersistenceReceipt.asrCounts(doc.blocks).asr,
            asrLanguageUnknownCount: StructuralPersistenceReceipt.asrCounts(doc.blocks).unknown,
            extractionStatus: doc.extractionStatus, warningCount: doc.warnings.count,
            parserID: parser, parserVersion: parserVersion)
        let sp = "es_attach_\(doc.sourceVersionID.uuidString.prefix(8))"
        try await database.withSavepoint(sp) { db in
            // Identity gate FIRST — before any write.
            guard let v = try db.query("""
                SELECT logical_source_id, content_hash, document_id FROM source_versions WHERE id = ?;
                """, [.uuid(doc.sourceVersionID)]).first else {
                throw SourceIntakeError.sourceVersionNotFound(doc.sourceVersionID)
            }
            guard v.uuid(0) == doc.logicalSourceID else {
                throw SourceIntakeError.parsedDocumentIdentityMismatch("logical source mismatch for version \(doc.sourceVersionID)")
            }
            guard (v.string(1) ?? "").lowercased() == docHash else {
                throw SourceIntakeError.parsedDocumentIdentityMismatch("content hash mismatch for version \(doc.sourceVersionID)")
            }
            if let existingDoc = v.uuid(2), existingDoc != doc.id {
                throw SourceIntakeError.parsedDocumentIdentityMismatch("version \(doc.sourceVersionID) already has document \(existingDoc)")
            }

            try db.exec("""
            INSERT OR REPLACE INTO source_documents
                (id, logical_source_id, filename, detected_type, mime_type, content_hash, extraction_status, metadata, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
            """, [.uuid(doc.id), .uuid(doc.logicalSourceID), .text(doc.filename), .text(doc.detectedType.rawValue),
                   doc.mimeType.map { .text($0) } ?? .null, .text(doc.contentHash), .text(doc.extractionStatus.rawValue),
                   .text(Self.json(doc.metadata) ?? "{}"), .real(now)])

            // Attach only — never create or retire a version.
            try db.exec("UPDATE source_versions SET document_id = ? WHERE id = ?;", [.uuid(doc.id), .uuid(doc.sourceVersionID)])

            let withRun = try Self.recordsRunProvenance(db)
            for block in doc.blocks.sorted(by: { $0.ordinal < $1.ordinal }) {
                try db.exec(Self.blockInsertSQL("INSERT OR REPLACE", withRun: withRun),
                            Self.blockBinds(block, documentID: block.documentID, versionID: doc.sourceVersionID, runID: withRun ? parserRunID : nil))
            }

            try Self.writeProfile(db, profile, at: now)
            try Self.writeParserRun(db, id: parserRunID, doc: doc, parser: parser, parserVersion: parserVersion,
                                    startedAt: startedAt, endedAt: endedAt)
        }
        return receipt
    }

    private static func writeProfile(_ db: isolated Database, _ profile: DocumentProfile, at now: TimeInterval) throws {
        try db.exec("""
        INSERT OR REPLACE INTO document_profiles
            (source_version_id, filename, detected_type, mime_type, content_hash, size_bytes, parser, parser_version, language, section_outline, first_meaningful_block, block_count, page_count, sheet_count, slide_count, message_count, attachment_count, child_count, extraction_status, warning_count, extraction_confidence, is_queryable, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """, [.uuid(profile.sourceVersionID), .text(profile.filename), .text(profile.detectedType.rawValue),
               profile.mimeType.map { .text($0) } ?? .null, .text(profile.contentHash), .integer(profile.sizeBytes),
               .text(profile.parser), .text(profile.parserVersion), profile.language.map { .text($0) } ?? .null,
               .text(Self.json(profile.sectionOutline) ?? "[]"), profile.firstMeaningfulBlock.map { .text($0) } ?? .null,
               .integer(Int64(profile.blockCount)), profile.pageCount.map { .integer(Int64($0)) } ?? .null,
               profile.sheetCount.map { .integer(Int64($0)) } ?? .null, profile.slideCount.map { .integer(Int64($0)) } ?? .null,
               profile.messageCount.map { .integer(Int64($0)) } ?? .null, profile.attachmentCount.map { .integer(Int64($0)) } ?? .null,
               profile.childCount.map { .integer(Int64($0)) } ?? .null, .text(profile.extractionStatus.rawValue),
               .integer(Int64(profile.warningCount)), .real(profile.extractionConfidence),
               .integer(profile.isQueryable ? 1 : 0), .real(now)])
    }

    private static func writeParserRun(_ db: isolated Database, id: UUID, doc: ParsedDocument, parser: String,
                                       parserVersion: String, startedAt: Date, endedAt: Date) throws {
        try db.exec("""
        INSERT INTO parser_runs
            (id, source_version_id, parser, parser_version, started_at, ended_at, status, block_count, warning_count, error)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
        """, [.uuid(id), .uuid(doc.sourceVersionID), .text(parser), .text(parserVersion),
               .real(startedAt.timeIntervalSince1970), .real(endedAt.timeIntervalSince1970),
               .text(doc.extractionStatus.rawValue), .integer(Int64(doc.blocks.count)),
               .integer(Int64(doc.warnings.count)), .null])
        // SRC-02 — the recognition engines (and versions) the run's passages used.
        if try recordsRunProvenance(db), let engines = ExtractionEngineIdentity.enginesJSON(for: Set(doc.blocks.map(\.extractionMethod))) {
            try db.exec("UPDATE parser_runs SET engines = ? WHERE id = ?;", [.text(engines), .uuid(id)])
        }
    }

    // MARK: - v178 (SRC-02) — run provenance

    /// Whether the ledger records run provenance (schema v178: `evidence_blocks.parser_run_id`, `parser_runs.engines`).
    /// A live ledger is always migrated to the newest schema before it is used; only a fixture pinned to an older
    /// schema lacks the columns, and there rows are written exactly as that schema defines them.
    static func recordsRunProvenance(_ db: isolated Database) throws -> Bool {
        try db.query("PRAGMA table_info(evidence_blocks);", []).contains { $0.string(1) == "parser_run_id" }
    }

    /// The block insert, naming the reader run that wrote the passage when the ledger records it.
    nonisolated static func blockInsertSQL(_ verb: String, withRun: Bool) -> String {
        "\(verb) INTO evidence_blocks (id, document_id, source_version_id, parent_block_id, ordinal, kind, raw_text, normalized_text, locator, "
            + "extraction_method, extraction_confidence, language, attributes\(withRun ? ", parser_run_id" : "")) "
            + "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?\(withRun ? ", ?" : ""));"
    }

    /// The block insert's values, in `blockInsertSQL`'s order (the run last, when recorded).
    nonisolated static func blockBinds(_ block: EvidenceBlock, documentID: UUID, versionID: UUID, runID: UUID?) -> [SQLValue] {
        var binds: [SQLValue] = [.uuid(block.id), .uuid(documentID), .uuid(versionID),
                                 block.parentBlockID.map { .uuid($0) } ?? .null, .integer(Int64(block.ordinal)),
                                 .text(block.kind.rawValue), .text(block.rawText), .text(block.normalizedText),
                                 .text(json(block.locator) ?? "{}"), .text(block.extractionMethod.rawValue),
                                 .real(block.extractionConfidence), block.language.map { .text($0) } ?? .null,
                                 .text(json(block.attributes) ?? "{}")]
        if let runID { binds.append(.uuid(runID)) }
        return binds
    }

    // MARK: - F04/F05 — evidence committed WITH each streamed record

    /// Append one streamed record's evidence to its version's document — call INSIDE the savepoint that
    /// commits the record. The first call of a version attaches `document` (identity-gated exactly like
    /// `persist`); later calls require the SAME document. Blocks carry deterministic ids, so a redo of a
    /// record is `INSERT OR IGNORE` (no duplicates); `owned` blocks are linked to `owner`. The run row
    /// is created once per run and finished by `finishStreamedRun`.
    static func appendStreamedEvidence(_ db: isolated Database, document doc: ParsedDocument, parser: String,
                                       parserVersion: String, runID: UUID, runStartedAt: Date, sizeBytes: Int64,
                                       blocks: [EvidenceBlock], owner: KnowledgeObject.ID, owned: [EvidenceBlock.ID],
                                       at now: Date) throws {
        guard let v = try db.query("SELECT logical_source_id, content_hash, document_id FROM source_versions WHERE id = ?;",
                                   [.uuid(doc.sourceVersionID)]).first else {
            throw SourceIntakeError.sourceVersionNotFound(doc.sourceVersionID)
        }
        guard v.uuid(0) == doc.logicalSourceID, (v.string(1) ?? "").lowercased() == doc.contentHash.lowercased() else {
            throw SourceIntakeError.parsedDocumentIdentityMismatch("streamed evidence: identity mismatch for version \(doc.sourceVersionID)")
        }
        let t = now.timeIntervalSince1970
        if let existing = v.uuid(2) {
            guard existing == doc.id else {
                throw SourceIntakeError.parsedDocumentIdentityMismatch("version \(doc.sourceVersionID) already has document \(existing)")
            }
        } else {
            try db.exec("""
            INSERT INTO source_documents
                (id, logical_source_id, filename, detected_type, mime_type, content_hash, extraction_status, metadata, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
            """, [.uuid(doc.id), .uuid(doc.logicalSourceID), .text(doc.filename), .text(doc.detectedType.rawValue),
                   doc.mimeType.map { .text($0) } ?? .null, .text(doc.contentHash), .text(ExtractionStatus.partial.rawValue),
                   .text(Self.json(doc.metadata) ?? "{}"), .real(t)])
            try db.exec("UPDATE source_versions SET document_id = ? WHERE id = ?;", [.uuid(doc.id), .uuid(doc.sourceVersionID)])
            try Self.writeProfile(db, DocumentProfile.from(doc, parser: parser, parserVersion: parserVersion, sizeBytes: sizeBytes), at: t)
        }
        try db.exec("""
        INSERT OR IGNORE INTO parser_runs
            (id, source_version_id, parser, parser_version, started_at, ended_at, status, block_count, warning_count, error)
        VALUES (?, ?, ?, ?, ?, ?, ?, 0, 0, NULL);
        """, [.uuid(runID), .uuid(doc.sourceVersionID), .text(parser), .text(parserVersion),
               .real(runStartedAt.timeIntervalSince1970), .real(t), .text(ExtractionStatus.partial.rawValue)])
        // SRC-02 — the recognition engines this record's passages used, merged into the run's record.
        let withRun = try Self.recordsRunProvenance(db)
        if withRun, let engines = ExtractionEngineIdentity.enginesJSON(for: Set(blocks.map(\.extractionMethod))) {
            try db.exec("UPDATE parser_runs SET engines = json_patch(COALESCE(engines, '{}'), ?) WHERE id = ?;", [.text(engines), .uuid(runID)])
        }
        for block in blocks {
            try db.exec(Self.blockInsertSQL("INSERT OR IGNORE", withRun: withRun),
                        Self.blockBinds(block, documentID: doc.id, versionID: doc.sourceVersionID, runID: withRun ? runID : nil))
        }
        for id in owned {
            try db.exec("INSERT OR IGNORE INTO evidence_block_objects (evidence_block_id, knowledge_object_id, linked_at) VALUES (?, ?, ?);",
                        [.uuid(id), .uuid(owner), .real(t)])
        }
    }

    /// Close a streamed run: its status and the version's live block count on the run, profile and
    /// document. `complete` only when every discovered unit is committed.
    public func finishStreamedRun(sourceVersionID svid: UUID, runID: UUID, complete: Bool, at now: Date) async throws {
        let status = (complete ? ExtractionStatus.complete : .partial).rawValue
        try await database.withSavepoint("es_stream_finish") { db in
            let live = try db.query("SELECT COUNT(*) FROM evidence_blocks WHERE source_version_id = ? AND superseded_by_run IS NULL;",
                                    [.uuid(svid)]).first?.int(0) ?? 0
            try db.exec("UPDATE parser_runs SET ended_at = ?, status = ?, block_count = ? WHERE id = ?;",
                        [.real(now.timeIntervalSince1970), .text(status), .integer(live), .uuid(runID)])
            try db.exec("UPDATE document_profiles SET block_count = ?, extraction_status = ? WHERE source_version_id = ?;",
                        [.integer(live), .text(status), .uuid(svid)])
            try db.exec("""
                UPDATE source_documents SET extraction_status = ?
                 WHERE id = (SELECT document_id FROM source_versions WHERE id = ?);
                """, [.text(status), .uuid(svid)])
        }
    }

    // MARK: - F16 — versioned derivations

    /// The committed result of activating a newer parser's derivation of a version.
    public struct DerivationActivation: Sendable {
        public let receipt: StructuralPersistenceReceipt
        public let activated: [EvidenceBlock]
        public let supersededCount: Int
        /// Activated blocks left without a KnowledgeObject owner because the owner was not knowable.
        public let unownedCount: Int
    }

    /// F16 — make `fresh` (a newer parser's output for the version's EXACT bytes) the version's active
    /// structure, in ONE savepoint: the identity gate, superseding the active blocks (stamped with the
    /// new parser run, never deleted), inserting the new blocks into the EXISTING document (fresh ids,
    /// parents remapped), carrying ownership over, and replacing the profile. An interruption rolls
    /// the whole activation back; nothing is ever half-active.
    ///
    /// Ownership: when one KnowledgeObject owns the active blocks, every new block is linked to it.
    /// With several owners a new block takes the unique owner of the old blocks of the SAME RECORD
    /// (`recordIdentity`: row key / message index); a block whose record has no single owner, or that
    /// names no record, stays unowned (counted, never guessed). Display order is never used — a parser
    /// that inserts or splits a block shifts every ordinal after it.
    public func activateDerivation(_ fresh: ParsedDocument, parser: String, parserVersion: String,
                                   startedAt: Date, endedAt: Date = Date()) async throws -> DerivationActivation {
        let svid = fresh.sourceVersionID
        let parserRunID = UUID()
        let freshBlocks = fresh.blocks.sorted { $0.ordinal < $1.ordinal }
        var idMap: [UUID: UUID] = [:]
        for b in freshBlocks { idMap[b.id] = UUID() }
        let newIDs = idMap
        return try await database.withSavepoint("es_activate_\(svid.uuidString.prefix(8))") { db -> DerivationActivation in
            guard let v = try db.query("SELECT logical_source_id, content_hash, document_id FROM source_versions WHERE id = ?;",
                                       [.uuid(svid)]).first else {
                throw SourceIntakeError.sourceVersionNotFound(svid)
            }
            guard v.uuid(0) == fresh.logicalSourceID, (v.string(1) ?? "").lowercased() == fresh.contentHash.lowercased() else {
                throw SourceIntakeError.parsedDocumentIdentityMismatch("activate: identity mismatch for version \(svid)")
            }
            guard let documentID = v.uuid(2) else {
                throw SourceIntakeError.parsedDocumentIdentityMismatch("activate: version \(svid) has no attached structure")
            }

            var ownersByRecord: [String: Set<UUID>] = [:]
            var allOwners = Set<UUID>()
            for r in try db.query("""
                SELECT b.attributes, ebo.knowledge_object_id FROM evidence_blocks b
                JOIN evidence_block_objects ebo ON ebo.evidence_block_id = b.id
                WHERE b.source_version_id = ? AND b.superseded_by_run IS NULL;
                """, [.uuid(svid)]) {
                guard let ko = r.uuid(1) else { continue }
                allOwners.insert(ko)
                let attrs = r.string(0).flatMap { Self.decode([String: AnyCodable].self, $0) } ?? [:]
                let probe = EvidenceBlock(documentID: documentID, ordinal: 0, kind: .paragraph, rawText: "", locator: SourceLocator(), attributes: attrs)
                if let record = probe.recordIdentity { ownersByRecord[record, default: []].insert(ko) }
            }

            try db.exec("UPDATE evidence_blocks SET superseded_by_run = ? WHERE source_version_id = ? AND superseded_by_run IS NULL;",
                        [.uuid(parserRunID), .uuid(svid)])
            let superseded = Int(try db.query("SELECT changes();", []).first?.int(0) ?? 0)

            var activated: [EvidenceBlock] = []
            var unowned = 0
            let linkedAt = endedAt.timeIntervalSince1970
            let withRun = try Self.recordsRunProvenance(db)
            for b in freshBlocks {
                let block = EvidenceBlock(
                    id: newIDs[b.id] ?? UUID(), documentID: documentID, sourceVersionID: svid,
                    parentBlockID: b.parentBlockID.flatMap { newIDs[$0] }, ordinal: b.ordinal, kind: b.kind,
                    rawText: b.rawText, normalizedText: b.normalizedText, locator: b.locator,
                    extractionMethod: b.extractionMethod, extractionConfidence: b.extractionConfidence,
                    language: b.language, attributes: b.attributes)
                try db.exec(Self.blockInsertSQL("INSERT", withRun: withRun),
                            Self.blockBinds(block, documentID: documentID, versionID: svid, runID: withRun ? parserRunID : nil))
                let ofRecord = b.recordIdentity.flatMap { ownersByRecord[$0] } ?? []
                let owner = allOwners.count == 1 ? allOwners.first : (ofRecord.count == 1 ? ofRecord.first : nil)
                if let owner {
                    try db.exec("INSERT OR IGNORE INTO evidence_block_objects (evidence_block_id, knowledge_object_id, linked_at) VALUES (?, ?, ?);",
                                [.uuid(block.id), .uuid(owner), .real(linkedAt)])
                } else {
                    unowned += 1
                }
                activated.append(block)
            }

            try db.exec("UPDATE source_documents SET extraction_status = ?, metadata = ? WHERE id = ?;",
                        [.text(fresh.extractionStatus.rawValue), .text(Self.json(fresh.metadata) ?? "{}"), .uuid(documentID)])
            let size = try db.query("SELECT size_bytes FROM document_profiles WHERE source_version_id = ?;",
                                    [.uuid(svid)]).first?.int(0) ?? 0
            try Self.writeProfile(db, DocumentProfile.from(fresh, parser: parser, parserVersion: parserVersion, sizeBytes: size),
                                  at: endedAt.timeIntervalSince1970)
            try Self.writeParserRun(db, id: parserRunID, doc: fresh, parser: parser, parserVersion: parserVersion,
                                    startedAt: startedAt, endedAt: endedAt)

            let substantive = activated.filter(\.isMeaningful)
            let receipt = StructuralPersistenceReceipt(
                sourceVersionID: svid, sourceDocumentID: documentID, parserRunID: parserRunID,
                blockCount: activated.count, substantiveBlockCount: substantive.count,
                locatedSubstantiveBlockCount: substantive.filter { $0.locator.isResolvable }.count,
                ocrBlockCount: activated.filter { $0.extractionMethod == .ocr }.count,
            asrBlockCount: StructuralPersistenceReceipt.asrCounts(activated).asr,
            asrLanguageUnknownCount: StructuralPersistenceReceipt.asrCounts(activated).unknown,
                extractionStatus: fresh.extractionStatus, warningCount: fresh.warnings.count,
                parserID: parser, parserVersion: parserVersion)
            return DerivationActivation(receipt: receipt, activated: activated, supersededCount: superseded, unownedCount: unowned)
        }
    }

    /// F16 — the committed receipt of the derivation that is ACTIVE because it replaced another (the
    /// newest parser run that superseded blocks of this version), measured from its live blocks. Nil
    /// when the version's structure was never replaced.
    public func activatedDerivationReceipt(forVersion svid: UUID) async throws -> StructuralPersistenceReceipt? {
        guard let run = try await database.query("""
            SELECT pr.id, pr.parser, pr.parser_version, pr.status, pr.warning_count, sv.document_id
              FROM parser_runs pr JOIN source_versions sv ON sv.id = pr.source_version_id
             WHERE pr.source_version_id = ?
               AND EXISTS (SELECT 1 FROM evidence_blocks b WHERE b.superseded_by_run = pr.id)
             ORDER BY pr.started_at DESC, pr.rowid DESC LIMIT 1;
            """, [.uuid(svid)]).first,
              let runID = run.uuid(0), let documentID = run.uuid(5) else { return nil }
        let active = try await blocks(forVersion: svid)
        let substantive = active.filter(\.isMeaningful)
        return StructuralPersistenceReceipt(
            sourceVersionID: svid, sourceDocumentID: documentID, parserRunID: runID,
            blockCount: active.count, substantiveBlockCount: substantive.count,
            locatedSubstantiveBlockCount: substantive.filter { $0.locator.isResolvable }.count,
            ocrBlockCount: active.filter { $0.extractionMethod == .ocr }.count,
            asrBlockCount: StructuralPersistenceReceipt.asrCounts(active).asr,
            asrLanguageUnknownCount: StructuralPersistenceReceipt.asrCounts(active).unknown,
            extractionStatus: run.string(3).flatMap(ExtractionStatus.init(rawValue:)) ?? .partial,
            warningCount: Int(run.int(4) ?? 0), parserID: run.string(1) ?? "", parserVersion: run.string(2) ?? "")
    }

    /// The parser that produced a version's active structure (its profile), if any.
    public func activeParser(forVersion versionID: UUID) async throws -> String? {
        try await database.query("SELECT parser FROM document_profiles WHERE source_version_id = ?;",
                                 [.uuid(versionID)]).first?.string(0)
    }

    // MARK: - F15 — live structural coverage + repair of lost blocks

    /// The version's COMMITTED structure measured now, by the same rules the persist receipt uses.
    public func liveStructuralCounts(forVersion versionID: UUID) async throws -> (substantive: Int, located: Int, ocr: Int) {
        let all = try await blocks(forVersion: versionID)
        let meaningful = all.filter(\.isMeaningful)
        return (meaningful.count, meaningful.filter { $0.locator.isResolvable }.count,
                all.filter { $0.extractionMethod == .ocr }.count)
    }

    /// F15 — restore blocks lost from a version's committed structure. `fresh` is a re-parse of the
    /// version's exact bytes by the same parser; parsing is deterministic, so a block is identified by
    /// its ordinal. Surviving blocks are untouched (their ids and ownership stand); each MISSING
    /// ordinal is inserted into the EXISTING document (attach-once is kept), with its parent re-pointed
    /// at the surviving block of that ordinal. Returns the restored blocks. Fail-closed on identity.
    public func restoreMissingBlocks(from fresh: ParsedDocument) async throws -> [EvidenceBlock] {
        let sp = "es_restore_\(fresh.sourceVersionID.uuidString.prefix(8))"
        return try await database.withSavepoint(sp) { db -> [EvidenceBlock] in
            guard let v = try db.query("SELECT logical_source_id, content_hash, document_id FROM source_versions WHERE id = ?;",
                                       [.uuid(fresh.sourceVersionID)]).first else {
                throw SourceIntakeError.sourceVersionNotFound(fresh.sourceVersionID)
            }
            guard v.uuid(0) == fresh.logicalSourceID, (v.string(1) ?? "").lowercased() == fresh.contentHash.lowercased() else {
                throw SourceIntakeError.parsedDocumentIdentityMismatch("restore: identity mismatch for version \(fresh.sourceVersionID)")
            }
            guard let documentID = v.uuid(2) else { return [] }   // never attached: a normal persist, not a restore
            var existing: [Int: UUID] = [:]
            for r in try db.query("SELECT ordinal, id FROM evidence_blocks WHERE source_version_id = ? AND superseded_by_run IS NULL;",
                                  [.uuid(fresh.sourceVersionID)]) {
                if let o = r.int(0), let id = r.uuid(1) { existing[Int(o)] = id }
            }
            // fresh id → the id the block has (or will have) in the ledger.
            var idMap: [UUID: UUID] = [:]
            for b in fresh.blocks { idMap[b.id] = existing[b.ordinal] ?? b.id }
            var restored: [EvidenceBlock] = []
            for b in fresh.blocks.sorted(by: { $0.ordinal < $1.ordinal }) where existing[b.ordinal] == nil {
                let block = EvidenceBlock(
                    id: b.id, documentID: documentID, sourceVersionID: fresh.sourceVersionID,
                    parentBlockID: b.parentBlockID.map { idMap[$0] ?? $0 }, ordinal: b.ordinal, kind: b.kind,
                    rawText: b.rawText, normalizedText: b.normalizedText, locator: b.locator,
                    extractionMethod: b.extractionMethod, extractionConfidence: b.extractionConfidence,
                    language: b.language, attributes: b.attributes)
                try db.exec("""
                INSERT INTO evidence_blocks
                    (id, document_id, source_version_id, parent_block_id, ordinal, kind, raw_text, normalized_text, locator, extraction_method, extraction_confidence, language, attributes)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
                """, [.uuid(block.id), .uuid(documentID), .uuid(fresh.sourceVersionID),
                       block.parentBlockID.map { .uuid($0) } ?? .null, .integer(Int64(block.ordinal)),
                       .text(block.kind.rawValue), .text(block.rawText), .text(block.normalizedText),
                       .text(Self.json(block.locator) ?? "{}"), .text(block.extractionMethod.rawValue),
                       .real(block.extractionConfidence), block.language.map { .text($0) } ?? .null,
                       .text(Self.json(block.attributes) ?? "{}")])
                restored.append(block)
            }
            return restored
        }
    }

    // MARK: - B6 — canonical block → KnowledgeObject ownership

    /// Record that each of `blockIDs` belongs to KnowledgeObject `koID` (PA-PROD B6). Idempotent
    /// (INSERT OR IGNORE on the composite PK). Called by ingest once the structural blocks and the
    /// KnowledgeObject both exist, so canonical Claim evidence can resolve a real object id.
    public func linkBlocks(_ blockIDs: [EvidenceBlock.ID], toObject koID: KnowledgeObject.ID, at when: Date) async throws {
        guard !blockIDs.isEmpty else { return }
        let now = when.timeIntervalSince1970
        for blockID in blockIDs {
            try await database.exec("""
            INSERT OR IGNORE INTO evidence_block_objects (evidence_block_id, knowledge_object_id, linked_at)
            VALUES (?, ?, ?);
            """, [.uuid(blockID), .uuid(koID), .real(now)])
        }
    }

    /// Resolve blocks to their canonical KnowledgeObject owner + reopenable source version. A block
    /// is `.resolved` only when it exists, has exactly ONE persisted KnowledgeObject owner, and its
    /// source version (its own, or its document's current) exists. Zero owners → `.unresolved`;
    /// more than one distinct owner → `.ambiguous`. Never falls back to `logical_source_id`.
    public func resolveCanonicalBlocks(_ blockIDs: [EvidenceBlock.ID]) async throws -> [CanonicalBlockResolution] {
        var out: [CanonicalBlockResolution] = []
        for blockID in blockIDs {
            let rows = try await database.query("""
            SELECT ebo.knowledge_object_id, COALESCE(sv.id, cur.id) AS version_id
            FROM evidence_blocks b
            JOIN evidence_block_objects ebo ON ebo.evidence_block_id = b.id
            LEFT JOIN source_versions sv  ON sv.id = b.source_version_id
            LEFT JOIN source_versions cur ON cur.document_id = b.document_id AND cur.is_current = 1
            WHERE b.id = ?;
            """, [.uuid(blockID)])
            let owners = Set(rows.compactMap { $0.uuid(0) })
            if owners.isEmpty { out.append(.unresolved(blockID: blockID)); continue }
            if owners.count > 1 { out.append(.ambiguous(blockID: blockID)); continue }
            guard let version = rows.compactMap({ $0.uuid(1) }).first else {
                out.append(.unresolved(blockID: blockID)); continue
            }
            out.append(.resolved(ResolvedEvidenceBlock(
                blockID: blockID, knowledgeObjectID: owners.first!, sourceVersionID: version)))
        }
        return out
    }

    /// Whether a `knowledge_objects` row exists — so object-only evidence can verify its object id
    /// is a REAL KnowledgeObject before it is stored on an EvidenceReference.
    public func knowledgeObjectExists(_ id: KnowledgeObject.ID) async throws -> Bool {
        let rows = try await database.query("SELECT 1 FROM knowledge_objects WHERE id = ? LIMIT 1;", [.uuid(id)])
        return !rows.isEmpty
    }

    /// The current, reopenable source version for a KnowledgeObject, resolved through the file it
    /// belongs to:  knowledge_objects.file_id → source_versions.logical_source_id (is_current). Used
    /// for object-only evidence — NEVER by passing a KnowledgeObject id to a file-keyed lookup.
    public func currentVersionID(forObject koID: KnowledgeObject.ID) async throws -> UUID? {
        let rows = try await database.query("""
        SELECT sv.id
        FROM knowledge_objects ko
        JOIN source_versions sv ON sv.logical_source_id = ko.file_id AND sv.is_current = 1
        WHERE ko.id = ?
        ORDER BY sv.created_at DESC LIMIT 1;
        """, [.uuid(koID)])
        return rows.first?.uuid(0)
    }

    // MARK: - Read

    /// L1 — the blocks a KnowledgeObject OWNS (via evidence_block_objects), in
    /// reading order. A mailbox thread owns only its own messages' blocks, where
    /// `blocks(forVersion:)` would return the whole file's.
    /// The knowledge objects a file produced.
    public func objectIDs(forFile fileID: UUID) async throws -> Set<KnowledgeObject.ID> {
        Set(try await database.query("SELECT id FROM knowledge_objects WHERE file_id = ?;", [.uuid(fileID)]).compactMap { $0.uuid(0) })
    }

    public func blocks(forObject koID: KnowledgeObject.ID) async throws -> [EvidenceBlock] {
        let rows = try await database.query("""
        SELECT b.id, b.document_id, b.source_version_id, b.parent_block_id, b.ordinal, b.kind, b.raw_text, b.normalized_text, b.locator, b.extraction_method, b.extraction_confidence, b.language, b.attributes
        FROM evidence_blocks b
        JOIN evidence_block_objects ebo ON ebo.evidence_block_id = b.id
        WHERE ebo.knowledge_object_id = ? ORDER BY b.ordinal ASC;
        """, [.uuid(koID)])
        return rows.compactMap(decodeBlock)
    }

    /// L1 — specific blocks by id, in reading order.
    public func blocks(ids: [UUID]) async throws -> [EvidenceBlock] {
        guard !ids.isEmpty else { return [] }
        var out: [EvidenceBlock] = []
        for slice in stride(from: 0, to: ids.count, by: 400).map({ Array(ids[$0..<min($0 + 400, ids.count)]) }) {
            let qs = slice.map { _ in "?" }.joined(separator: ",")
            let rows = try await database.query("""
            SELECT id, document_id, source_version_id, parent_block_id, ordinal, kind, raw_text, normalized_text, locator, extraction_method, extraction_confidence, language, attributes
            FROM evidence_blocks WHERE id IN (\(qs));
            """, slice.map { .uuid($0) })
            out.append(contentsOf: rows.compactMap(decodeBlock))
        }
        return out.sorted { $0.ordinal < $1.ordinal }
    }

    /// The ACTIVE blocks for a source version, in reading order. Blocks superseded by a newer
    /// parser's derivation (F16) are excluded here; they still resolve by id.
    public func blocks(forVersion versionID: UUID) async throws -> [EvidenceBlock] {
        let rows = try await database.query("""
        SELECT id, document_id, source_version_id, parent_block_id, ordinal, kind, raw_text, normalized_text, locator, extraction_method, extraction_confidence, language, attributes
        FROM evidence_blocks WHERE source_version_id = ? AND superseded_by_run IS NULL ORDER BY ordinal ASC;
        """, [.uuid(versionID)])
        return rows.compactMap(decodeBlock)
    }

    /// Unified path AI-30 (owner 2026-11-22) — not tested yet. The live spreadsheet sheet blocks (their
    /// header rows), newest first, so a table question can find the one sheet whose headers it names.
    public func spreadsheetSheets(limit: Int = 200) async throws -> [EvidenceBlock] {
        let rows = try await database.query("""
        SELECT id, document_id, source_version_id, parent_block_id, ordinal, kind, raw_text, normalized_text, locator, extraction_method, extraction_confidence, language, attributes
        FROM evidence_blocks WHERE kind = ? AND superseded_by_run IS NULL ORDER BY rowid DESC LIMIT ?;
        """, [.text(EvidenceBlockKind.spreadsheetSheet.rawValue), .integer(Int64(limit))])
        return rows.compactMap(decodeBlock)
    }

    /// F16 — blocks of a version that a newer derivation replaced (kept for citations), in reading order.
    public func supersededBlocks(forVersion versionID: UUID) async throws -> [EvidenceBlock] {
        let rows = try await database.query("""
        SELECT id, document_id, source_version_id, parent_block_id, ordinal, kind, raw_text, normalized_text, locator, extraction_method, extraction_confidence, language, attributes
        FROM evidence_blocks WHERE source_version_id = ? AND superseded_by_run IS NOT NULL ORDER BY ordinal ASC;
        """, [.uuid(versionID)])
        return rows.compactMap(decodeBlock)
    }

    /// PA-REC-001 — the EXACT custody hash of each given source VERSION (never the current file
    /// hash). This is the canonical authority for work-product receipts: a receipt citing an older
    /// source version must pin that version's bytes, not whatever the file now holds. Chunked ≤500;
    /// blank/malformed hashes are ignored; a returned value is always a normalized 64-char
    /// lowercase SHA-256. Database failures propagate.
    public func contentHashes(forSourceVersionIDs ids: Set<UUID>) async throws -> [UUID: String] {
        guard !ids.isEmpty else { return [:] }
        var out: [UUID: String] = [:]
        let all = Array(ids)
        for chunk in stride(from: 0, to: all.count, by: 500).map({ Array(all[$0..<min($0 + 500, all.count)]) }) {
            let placeholders = chunk.map { _ in "?" }.joined(separator: ",")
            let rows = try await database.query(
                "SELECT id, content_hash FROM source_versions WHERE id IN (\(placeholders));",
                chunk.map { SQLValue.uuid($0) })
            for r in rows {
                guard let id = r.uuid(0), let raw = r.string(1),
                      let norm = Self.normalizedSHA256(raw) else { continue }
                out[id] = norm
            }
        }
        return out
    }

    /// Candidate UI run (B35/B36) — the DOCUMENT each source version is: its recorded file name, or
    /// the last path component of its original location when only a placeholder name was migrated.
    /// Versions with neither map to nothing (the citation keeps its unresolved/unnamed rendering).
    public func sourceNames(forSourceVersionIDs ids: Set<UUID>) async throws -> [UUID: String] {
        guard !ids.isEmpty else { return [:] }
        var out: [UUID: String] = [:]
        let all = Array(ids)
        for chunk in stride(from: 0, to: all.count, by: 500).map({ Array(all[$0..<min($0 + 500, all.count)]) }) {
            let placeholders = chunk.map { _ in "?" }.joined(separator: ",")
            let rows = try await database.query(
                "SELECT id, filename, original_url FROM source_versions WHERE id IN (\(placeholders));",
                chunk.map { SQLValue.uuid($0) })
            for r in rows {
                guard let id = r.uuid(0) else { continue }
                let filename = (r.string(1) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !filename.isEmpty, filename != "legacy-source" {
                    out[id] = filename
                } else if let url = r.string(2), !url.isEmpty {
                    let last = URL(fileURLWithPath: url).lastPathComponent
                    let name = last.isEmpty ? (URL(string: url)?.lastPathComponent ?? url) : last
                    if !name.isEmpty { out[id] = name }
                }
            }
        }
        return out
    }

    /// A content hash is accepted only as a 64-char hex SHA-256 (case/space-insensitive input),
    /// returned lowercase. Anything else → nil (treated as "no recorded hash").
    nonisolated static func normalizedSHA256(_ raw: String) -> String? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard t.count == 64, t.allSatisfy({ $0.isHexDigit }) else { return nil }
        return t
    }

    /// The current version ID for a logical source, if any.
    public func currentVersionID(forLogicalSource logicalID: UUID) async throws -> UUID? {
        let rows = try await database.query("""
        SELECT id FROM source_versions WHERE logical_source_id = ? AND is_current = 1
        ORDER BY created_at DESC LIMIT 1;
        """, [.uuid(logicalID)])
        return rows.first?.uuid(0)
    }

    public func blockCount() async throws -> Int {
        let rows = try await database.query("SELECT COUNT(*) FROM evidence_blocks;", [])
        return Int(rows.first?.int(0) ?? 0)
    }

    /// S0.5 — resolve EvidenceBlock ids to the KnowledgeObject / source version / locator
    /// that back them. A block belongs to a source version (or, when its version id is
    /// null, to the current version of its document); that version's `logical_source_id`
    /// IS the KnowledgeObject id. This is what lets a GenericFact-derived HistoryItem
    /// carry a reopenable objectID+blockID citation instead of an empty evidence array.
    /// Order is not guaranteed; the caller keys by blockID.
    /// L5 — the document a block belongs to (first owner), for citing a fact.
    public func owningObject(forBlock blockID: EvidenceBlock.ID) async throws -> KnowledgeObject.ID? {
        try await database.query(
            "SELECT knowledge_object_id FROM evidence_block_objects WHERE evidence_block_id = ? ORDER BY knowledge_object_id LIMIT 1;",
            [.uuid(blockID)]).first?.uuid(0)
    }

    public func resolveEvidenceBlocks(_ blockIDs: [EvidenceBlock.ID]) async throws -> [ResolvedEvidenceReference] {
        guard !blockIDs.isEmpty else { return [] }
        let placeholders = blockIDs.map { _ in "?" }.joined(separator: ", ")
        let rows = try await database.query("""
        SELECT b.id, b.locator,
               COALESCE(sv1.id, sv2.id)                 AS version_id,
               COALESCE(sv1.logical_source_id, sv2.logical_source_id) AS object_id
        FROM evidence_blocks b
        LEFT JOIN source_versions sv1 ON sv1.id = b.source_version_id
        LEFT JOIN source_versions sv2 ON sv2.document_id = b.document_id AND sv2.is_current = 1
        WHERE b.id IN (\(placeholders));
        """, blockIDs.map { SQLValue.uuid($0) })
        return rows.compactMap { row in
            guard let blockID = row.uuid(0), let objectID = row.uuid(3) else { return nil }
            let locator = row.string(1).flatMap { Self.decode(SourceLocator.self, $0) }
            return ResolvedEvidenceReference(
                objectID: objectID, blockID: blockID,
                sourceVersionID: row.uuid(2), locator: locator)
        }
    }

    /// A6.1 — full-text search over the structural evidence layer (schema v41).
    /// Returns matching EvidenceBlocks (with their exact locators) ranked by
    /// bm25, so retrieval can surface typed, precisely-located evidence rather
    /// than only flattened chunks. The query is sanitized into quoted tokens so
    /// user punctuation can't produce an FTS5 syntax error.
    public func searchBlocks(_ query: String, limit: Int = 50) async throws -> [EvidenceBlock] {
        let match = Self.ftsQuery(query)
        guard !match.isEmpty else { return [] }
        let rows = try await database.query("""
        SELECT eb.id, eb.document_id, eb.source_version_id, eb.parent_block_id, eb.ordinal, eb.kind,
               eb.raw_text, eb.normalized_text, eb.locator, eb.extraction_method, eb.extraction_confidence,
               eb.language, eb.attributes
        FROM evidence_blocks eb
        JOIN evidence_blocks_fts ON evidence_blocks_fts.rowid = eb.rowid
        WHERE evidence_blocks_fts MATCH ? AND eb.superseded_by_run IS NULL
        ORDER BY rank
        LIMIT ?;
        """, [.text(match), .integer(Int64(limit))])
        return rows.compactMap(decodeBlock)
    }

    /// Turn free text into a safe FTS5 MATCH expression: alphanumeric tokens,
    /// each quoted (so operators / punctuation are treated literally), ANDed.
    nonisolated static func ftsQuery(_ query: String) -> String {
        let tokens = query.lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .filter { $0.count >= 2 }
        guard !tokens.isEmpty else { return "" }
        return tokens.map { "\"\($0)\"" }.joined(separator: " ")
    }

    /// A5.7 — document profiles whose extraction was not clean: partial,
    /// corrupt, encrypted, unsupported, or failed. Used by the gap scanner to
    /// surface unreadable regions where evidence may be missing from the ledger.
    public struct ExtractionIssue: Sendable, Hashable {
        public let sourceVersionID: UUID
        public let filename: String
        public let status: String
        public let warningCount: Int
    }

    public func documentsWithExtractionIssues(limit: Int = 200) async throws -> [ExtractionIssue] {
        let rows = try await database.query("""
        SELECT source_version_id, filename, extraction_status, warning_count
        FROM document_profiles
        WHERE extraction_status IN ('partial', 'corrupt', 'encrypted', 'unsupported', 'failed')
        ORDER BY created_at DESC LIMIT ?;
        """, [.integer(Int64(limit))])
        return rows.compactMap { row in
            guard let vid = row.uuid(0), let filename = row.string(1), let status = row.string(2) else { return nil }
            return ExtractionIssue(
                sourceVersionID: vid, filename: filename, status: status,
                warningCount: Int(row.int(3) ?? 0)
            )
        }
    }

    // MARK: - Internals

    private nonisolated func decodeBlock(_ row: SQLRow) -> EvidenceBlock? {
        guard
            let id = row.uuid(0),
            let documentID = row.uuid(1),
            let ordinal = row.int(4),
            let kindRaw = row.string(5),
            let kind = EvidenceBlockKind(rawValue: kindRaw),
            let raw = row.string(6),
            let norm = row.string(7),
            let methodRaw = row.string(9),
            let method = ExtractionMethod(rawValue: methodRaw)
        else { return nil }
        let locator: SourceLocator = row.string(8).flatMap { Self.decode(SourceLocator.self, $0) } ?? SourceLocator()
        let attrs: [String: AnyCodable] = row.string(12).flatMap { Self.decode([String: AnyCodable].self, $0) } ?? [:]
        return EvidenceBlock(
            id: id,
            documentID: documentID,
            sourceVersionID: row.uuid(2),
            parentBlockID: row.uuid(3),
            ordinal: Int(ordinal),
            kind: kind,
            rawText: raw,
            normalizedText: norm,
            locator: locator,
            extractionMethod: method,
            extractionConfidence: row.double(10) ?? 1.0,
            language: row.string(11),
            attributes: attrs
        )
    }

    private nonisolated static func json<T: Encodable>(_ value: T) -> String? {
        (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) }
    }

    private nonisolated static func decode<T: Decodable>(_ type: T.Type, _ s: String) -> T? {
        s.data(using: .utf8).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}

extension ParsedDocument {
    /// The same reading under another document id (its blocks re-pointed to it) — A10: a re-read stored under a version's
    /// earlier, empty document.
    nonisolated func rekeyed(to id: UUID) -> ParsedDocument {
        ParsedDocument(id: id, logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID, filename: filename,
                       detectedType: detectedType, mimeType: mimeType, contentHash: contentHash, metadata: metadata,
                       blocks: blocks.map { b in
                           EvidenceBlock(id: b.id, documentID: id, sourceVersionID: b.sourceVersionID, parentBlockID: b.parentBlockID,
                                         ordinal: b.ordinal, kind: b.kind, rawText: b.rawText, normalizedText: b.normalizedText,
                                         locator: b.locator, extractionMethod: b.extractionMethod,
                                         extractionConfidence: b.extractionConfidence, language: b.language, attributes: b.attributes)
                       },
                       warnings: warnings, extractionStatus: extractionStatus)
    }
}
