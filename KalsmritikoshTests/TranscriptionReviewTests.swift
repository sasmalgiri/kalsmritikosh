//
//  TranscriptionReviewTests.swift
//  KalsmritikoshTests
//
//  Evidence reading W2 (owner 2026-12-18; docs/owner-instructions-2026-12-18-evidence-reading/Kalsmritikosh_Human_Review.md
//  §5) — the Mac approval core: machine readings wait for review and stay out of case reading until a person approves the
//  exact transcription (HR01); the corrected approved value is what the case reads (HR02); the same bytes in separate
//  occurrences get separate decisions (HR08); a retry or rescue is a new suggestion only (HR09); a failed approval publishes
//  nothing and a duplicate operation id returns the original outcome (HR10); a stale base generation or a changed source is
//  refused (HR11); a withdrawal stops the text at once (HR12); an accurate transcription of an erroneous original is kept
//  verbatim (HR17); v237 marks earlier readings legacy unverified and leaves born-digital text alone.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Evidence reading W2 — approved transcriptions (HR01, HR02, HR08–HR12, HR17, v237)")
struct TranscriptionReviewTests {

    struct Rig {
        let db: Database
        let review: TranscriptionReviewRepository
        let resolver: ApprovedTextResolver
        let objects: KnowledgeObjectRepository
        let workspace: UUID
    }

    struct Doc {
        let file: UUID
        let object: UUID
        let version: UUID
        let sha: String
    }

    static func rig(atVersion version: Int = SchemaMigrations.latestVersion) async throws -> Rig {
        let db = try await MigrationFixtureBuilder.database(atVersion: version)
        let ws = UUID()
        try await db.exec("INSERT INTO workspaces (id, title, created_at, updated_at) VALUES (?,?,1,1);", [.uuid(ws), .text("WS")])
        return Rig(db: db, review: TranscriptionReviewRepository(database: db), resolver: ApprovedTextResolver(database: db),
                   objects: KnowledgeObjectRepository(database: db), workspace: ws)
    }

    static func makeCase(_ r: Rig, _ title: String = "Case") async throws -> UUID {
        let id = UUID()
        try await r.db.exec("INSERT INTO investigation_cases (id, workspace_id, title, status, revision, actor, created_at, updated_at) VALUES (?,?,?,'open',1,'Ada',1,1);",
                            [.uuid(id), .uuid(r.workspace), .text(title)])
        return id
    }

    static func hex(_ seed: String) -> String { TranscriptionReviewRepository.sha256(seed) }

    /// A document: a file, its source version (digest `sha`), one object with `content`, and its evidence blocks
    /// (text, extraction method, page).
    static func makeDoc(_ db: Database, content: String, sourceType: String = "pdf", sha given: String? = nil,
                        blocks: [(String, String, Int?)] = [], file: UUID = UUID(), version: UUID = UUID()) async throws -> Doc {
        let object = UUID(), document = UUID()
        let sha = given ?? hex(UUID().uuidString)
        if try await db.query("SELECT 1 FROM files WHERE id = ?;", [.uuid(file)]).isEmpty {
            try await db.exec("INSERT INTO files (id, url, source_type) VALUES (?,?,?);", [.uuid(file), .text("file:///w2/\(file).\(sourceType)"), .text(sourceType)])
        }
        if try await db.query("SELECT 1 FROM source_versions WHERE id = ?;", [.uuid(version)]).isEmpty {
            try await db.exec("INSERT INTO source_versions (id, logical_source_id, document_id, content_hash, valid_from, is_current, created_at) VALUES (?,?,?,?,0,1,0);",
                              [.uuid(version), .uuid(file), .uuid(document), .text(sha)])
        }
        try await db.exec("INSERT INTO knowledge_objects (id, file_id, source_type, content, created_at, updated_at) VALUES (?,?,?,?,0,0);",
                          [.uuid(object), .uuid(file), .text(sourceType), .text(content)])
        for (i, b) in blocks.enumerated() {
            let block = UUID()
            let locator = b.2.map { "{\"page\":\($0)}" } ?? "{}"
            try await db.exec("""
                INSERT INTO evidence_blocks (id, document_id, source_version_id, ordinal, kind, raw_text, normalized_text, locator, extraction_method, extraction_confidence)
                VALUES (?,?,?,?,'paragraph',?,?,?,?,0.7);
                """, [.uuid(block), .uuid(document), .uuid(version), .integer(Int64(i)), .text(b.0), .text(b.0), .text(locator), .text(b.1)])
            try await db.exec("INSERT INTO evidence_block_objects (evidence_block_id, knowledge_object_id, linked_at) VALUES (?,?,0);",
                              [.uuid(block), .uuid(object)])
        }
        return Doc(file: file, object: object, version: version, sha: sha)
    }

    /// A machine reading of page `page` offered to `caseID` as a draft.
    static func suggest(_ r: Rig, _ caseID: UUID, _ d: Doc, page: Int = 1, text: String, origin: TranscriptionReadingOrigin = .pageReading,
                        object: UUID? = nil) async throws -> (TranscriptionOccurrence, TranscriptionRevision?) {
        let raw = try await r.review.recordRawReading(sourceVersionID: d.version, objectID: object ?? d.object, span: .page(page), method: .ai,
                                                      engine: "test-reader", origin: origin, text: text)
        let (occ, rev) = try await r.review.suggest(caseID: caseID, raw: raw, originalSHA256: d.sha)
        return (occ, rev)
    }

    /// A reviewer's checked revision of the occurrence (page checked, no unresolved marks).
    static func checked(_ r: Rig, _ caseID: UUID, _ occ: TranscriptionOccurrence, _ text: String, parent: UUID? = nil,
                        edits: [TranscriptionEdit] = []) async throws -> TranscriptionRevision {
        try await r.review.saveRevision(caseID: caseID, occurrenceID: occ.id, text: text, parentRevisionID: parent, edits: edits,
                                        pageChecked: true, actor: "Reviewer")
    }

    static func approveRequest(_ caseID: UUID, _ occ: TranscriptionOccurrence, _ rev: TranscriptionRevision, _ d: Doc,
                               op: UUID = UUID(), base: Int? = nil, confirmed: Bool = true, source: String? = nil) -> TranscriptionApprovalRequest {
        TranscriptionApprovalRequest(operationID: op, caseID: caseID, occurrenceID: occ.id, revisionID: rev.id, revisionSHA256: rev.textSHA256,
                                     sourceSHA256: source ?? d.sha, baseGeneration: base ?? occ.generation, pageConfirmed: confirmed,
                                     actor: "Reviewer", role: "owner")
    }

    static func caseText(_ r: Rig, _ caseID: UUID?, _ d: Doc) async throws -> String {
        let docs = try await AppState.caseReadableDocuments(caseID: caseID, versions: [d.version], objects: r.objects,
                                                           resolver: r.resolver, review: r.review)
        return docs.first { $0.objectID == d.object }?.text ?? ""
    }

    static func count(_ db: Database, _ sql: String, _ binds: [SQLValue] = []) async throws -> Int {
        Int(try await db.query(sql, binds).first?.int(0) ?? -1)
    }

    // MARK: HR01

    @Test("HR01: OCR and AI page text await review — absent from the case reader, chunks and approvals until approved; born-digital text unchanged")
    func hr01() async throws {
        let r = try await Self.rig()
        let caseID = try await Self.makeCase(r)
        let scan = try await Self.makeDoc(r.db, content: "Cover note\n\nReceived 12,950.00 from R. Sen",
                                          blocks: [("Cover note", "native", 1), ("Received 12,950.00 from R. Sen", "ocr", 2)])
        let memo = try await Self.makeDoc(r.db, content: "Born-digital memo: meeting on 3 March.", sourceType: "md")
        // The case reader: the native page stays, the OCR page is withheld; the memo is unchanged.
        let text = try await Self.caseText(r, caseID, scan)
        #expect(text.contains("Cover note"))
        #expect(!text.contains("12,950.00"), "unapproved OCR text reached the case reader")
        #expect(try await Self.caseText(r, caseID, memo).contains("Born-digital memo: meeting on 3 March."))
        // The reading waits for the case's reviewers as a draft (registered by the case reading) — not approved.
        let drafts = try await TranscriptionDraftReader(database: r.db).queue(caseID: caseID, actor: nil)
        #expect(drafts.contains { $0.occurrence.span == .page(2) && $0.newestRevision?.text.contains("12,950.00") == true && !$0.isApproved })
        #expect(try await r.resolver.approved(caseID: caseID, sourceVersionID: scan.version).isEmpty)
        // An AI page reading of a picture: a draft only, never a chunk, never case text.
        let (occ, rev) = try await Self.suggest(r, caseID, scan, page: 3, text: "Signed: A. Bose, 14 March")
        #expect(rev?.state == .draft && occ.generation == 0 && occ.currentDecisionID == nil)
        #expect(try await Self.count(r.db, "SELECT COUNT(*) FROM chunks WHERE text LIKE '%A. Bose%' OR text LIKE '%12,950%';") == 0)
        #expect(!(try await Self.caseText(r, caseID, scan)).contains("A. Bose"))
        // Without a case nothing transcribed is case text.
        #expect(!(try await Self.caseText(r, nil, scan)).contains("12,950.00"))
        // The publication state keeps review apart from extraction.
        let summary = try await r.review.publicationSummary(caseID: caseID, sourceVersionID: scan.version)
        #expect(summary.approved == 0 && summary.awaitingReview >= 2)
    }

    // MARK: HR02

    @Test("HR02: a misread amount and an omitted 'not' — only the corrected, approved value feeds the case; unchecked or unresolved readings are refused")
    func hr02() async throws {
        let r = try await Self.rig()
        let caseID = try await Self.makeCase(r)
        let scan = try await Self.makeDoc(r.db, content: "", sourceType: "png", blocks: [("Amount 12,950.00 released", "ocr", nil)])
        let (occ, raw) = try await Self.suggest(r, caseID, scan, page: 1, text: "Amount 12,950.00 released")
        let machine = try #require(raw)
        // The machine reading as it stands cannot be approved: no page check.
        await #expect(throws: TranscriptionReviewError.pageNotChecked) { try await r.review.approve(Self.approveRequest(caseID, occ, machine, scan)) }
        let marked = try await r.review.saveRevision(caseID: caseID, occurrenceID: occ.id, text: "Amount 12,450.00 not released",
                                                     parentRevisionID: machine.id, pageChecked: true, unresolvedCount: 1, actor: "Reviewer")
        await #expect(throws: TranscriptionReviewError.unresolvedMarks(1)) { try await r.review.approve(Self.approveRequest(caseID, occ, marked, scan)) }
        let corrected = try await Self.checked(r, caseID, occ, "Amount 12,450.00 not released", parent: machine.id,
                                               edits: [TranscriptionEdit(original: "12,950.00", replacement: "12,450.00", reason: "digit misread"),
                                                       TranscriptionEdit(original: "released", replacement: "not released", reason: "missed word")])
        await #expect(throws: TranscriptionReviewError.notConfirmed) {
            try await r.review.approve(Self.approveRequest(caseID, occ, corrected, scan, confirmed: false))
        }
        _ = try await r.review.approve(Self.approveRequest(caseID, occ, corrected, scan))
        let text = try await Self.caseText(r, caseID, scan)
        #expect(text.contains("12,450.00 not released"))
        #expect(!text.contains("12,950"), "the raw misreading must not feed case work")
        // The raw reading and the first draft are kept unchanged.
        #expect(try await r.review.revision(id: machine.id)?.text == "Amount 12,950.00 released")
        #expect(try await r.review.revision(id: corrected.id)?.edits.count == 2)
    }

    // MARK: HR08

    @Test("HR08: the same bytes in two parts and in another case — separate occurrences, separate decisions; reuse of a reading grants nothing")
    func hr08() async throws {
        let r = try await Self.rig()
        let caseA = try await Self.makeCase(r, "A"), caseB = try await Self.makeCase(r, "B")
        let sha = Self.hex("same-scan")
        let part1 = try await Self.makeDoc(r.db, content: "", sourceType: "png", sha: sha)
        let part2 = try await Self.makeDoc(r.db, content: "", sourceType: "png", sha: sha, file: part1.file, version: part1.version)
        let (o1, d1) = try await Self.suggest(r, caseA, part1, text: "Payment released")
        let (o2, _) = try await Self.suggest(r, caseA, part2, text: "Payment released", object: part2.object)
        let (oB, _) = try await Self.suggest(r, caseB, part1, text: "Payment released")
        #expect(Set([o1.id, o2.id, oB.id]).count == 3)
        let rev = try await Self.checked(r, caseA, o1, try #require(d1).text)
        _ = try await r.review.approve(Self.approveRequest(caseA, o1, rev, part1))
        #expect(try await r.resolver.approved(caseID: caseA, sourceVersionID: part1.version, partKey: part1.object.uuidString).count == 1)
        #expect(try await r.resolver.approved(caseID: caseA, sourceVersionID: part1.version, partKey: part2.object.uuidString).isEmpty)
        #expect(try await r.resolver.approved(caseID: caseB, sourceVersionID: part1.version).isEmpty)
        #expect(!(try await Self.caseText(r, caseB, part1)).contains("Payment"))
        // A revision of one occurrence cannot approve another.
        await #expect(throws: TranscriptionReviewError.revisionNotFound) { try await r.review.approve(Self.approveRequest(caseA, o2, rev, part1)) }
        await #expect(throws: TranscriptionReviewError.occurrenceNotFound) { try await r.review.approve(Self.approveRequest(caseB, o1, rev, part1)) }
    }

    // MARK: HR09

    @Test("HR09: an OCR retry or AI rescue of the same file is a new suggestion only — the approval stays, nothing is replaced")
    func hr09() async throws {
        let r = try await Self.rig()
        let caseID = try await Self.makeCase(r)
        let scan = try await Self.makeDoc(r.db, content: "", sourceType: "png")
        let (occ, first) = try await Self.suggest(r, caseID, scan, text: "Invoice 7741 total 41,000")
        let rev = try await Self.checked(r, caseID, occ, try #require(first).text)
        let approved = try await r.review.approve(Self.approveRequest(caseID, occ, rev, scan))
        for origin in [TranscriptionReadingOrigin.retry, .scanRescue] {
            let (again, draft) = try await Self.suggest(r, caseID, scan, text: "Invoice 7741 total 47,000 (\(origin.rawValue))", origin: origin)
            #expect(again.id == occ.id && again.generation == approved.generation && again.currentDecisionID == approved.decisionID)
            #expect(draft?.state == .draft)
        }
        let current = try await r.resolver.approved(caseID: caseID, sourceVersionID: scan.version)
        #expect(current.map(\.text) == ["Invoice 7741 total 41,000"])
        #expect(try await r.review.decisions(occurrenceID: occ.id).count == 1)
        #expect(try await Self.count(r.db, "SELECT COUNT(*) FROM transcription_occurrences;") == 1, "no duplicate evidence")
    }

    // MARK: HR10

    @Test("HR10: a failed approval write publishes nothing; the retry commits once; a duplicate operation id returns the original outcome")
    func hr10() async throws {
        let r = try await Self.rig()
        let caseID = try await Self.makeCase(r)
        let scan = try await Self.makeDoc(r.db, content: "", sourceType: "png")
        let (occ, _) = try await Self.suggest(r, caseID, scan, text: "Cheque 004512")
        let rev = try await Self.checked(r, caseID, occ, "Cheque 004512")
        let op = UUID()
        let request = Self.approveRequest(caseID, occ, rev, scan, op: op)
        await #expect(throws: TranscriptionReviewError.injectedFailure) {
            try await TranscriptionReviewFaults.$failAfterPointer.withValue(true) { try await r.review.approve(request) }
        }
        #expect(try await Self.count(r.db, "SELECT COUNT(*) FROM transcription_decisions;") == 0)
        #expect(try await Self.count(r.db, "SELECT COUNT(*) FROM transcription_rebuild_work;") == 0)
        #expect(try await r.review.occurrence(id: occ.id)?.generation == 0)
        #expect(try await r.resolver.approved(caseID: caseID, sourceVersionID: scan.version).isEmpty)
        let first = try await r.review.approve(request)
        #expect(first == .committed(decisionID: op, generation: 1))
        let again = try await r.review.approve(request)   // a double tap
        #expect(again == .alreadyRecorded(decisionID: op, generation: 1))
        #expect(try await Self.count(r.db, "SELECT COUNT(*) FROM transcription_decisions;") == 1)
        #expect(try await Self.count(r.db, "SELECT COUNT(*) FROM transcription_rebuild_work WHERE state = 'pending';") == 1)
        // The same id for a different request is refused.
        let other = try await Self.checked(r, caseID, try #require(try await r.review.occurrence(id: occ.id)), "Cheque 004513")
        await #expect(throws: TranscriptionReviewError.operationIDReused) {
            try await r.review.approve(Self.approveRequest(caseID, occ, other, scan, op: op, base: 1))
        }
        // Decisions are append-only.
        await #expect(throws: (any Error).self) { try await r.db.exec("DELETE FROM transcription_decisions;", []) }
        await #expect(throws: (any Error).self) { try await r.db.exec("UPDATE transcription_revisions SET text = 'x';", []) }
    }

    // MARK: HR11

    @Test("HR11: two reviewers on one page — the stale submission is refused (no last writer wins); a changed source is refused")
    func hr11() async throws {
        let r = try await Self.rig()
        let caseID = try await Self.makeCase(r)
        let scan = try await Self.makeDoc(r.db, content: "", sourceType: "png")
        let (occ, _) = try await Self.suggest(r, caseID, scan, text: "Dated 01/02/2024")
        let mine = try await Self.checked(r, caseID, occ, "Dated 01/02/2024")
        let theirs = try await Self.checked(r, caseID, occ, "Dated 07/02/2024")
        await #expect(throws: TranscriptionReviewError.sourceChanged) {
            try await r.review.approve(Self.approveRequest(caseID, occ, mine, scan, source: Self.hex("another original")))
        }
        _ = try await r.review.approve(Self.approveRequest(caseID, occ, mine, scan))
        await #expect(throws: TranscriptionReviewError.staleGeneration(expected: 0, current: 1)) {
            try await r.review.approve(Self.approveRequest(caseID, occ, theirs, scan))
        }
        // Even claiming the new generation, a revision saved against the old one needs a fresh comparison.
        await #expect(throws: TranscriptionReviewError.staleGeneration(expected: 0, current: 1)) {
            try await r.review.approve(Self.approveRequest(caseID, occ, theirs, scan, base: 1))
        }
        #expect(try await r.resolver.approved(caseID: caseID, sourceVersionID: scan.version).map(\.text) == ["Dated 01/02/2024"])
    }

    // MARK: HR12

    @Test("HR12: withdrawing an approved reading stops it at once — case reader, resolver and the derived-work check; rebuild recorded")
    func hr12() async throws {
        let r = try await Self.rig()
        let caseID = try await Self.makeCase(r)
        let scan = try await Self.makeDoc(r.db, content: "", sourceType: "png")
        let (occ, _) = try await Self.suggest(r, caseID, scan, text: "Total due 8,400")
        let rev = try await Self.checked(r, caseID, occ, "Total due 8,400")
        let approved = try await r.review.approve(Self.approveRequest(caseID, occ, rev, scan))
        #expect(try await Self.caseText(r, caseID, scan).contains("Total due 8,400"))
        #expect(try await r.resolver.isCurrent(caseID: caseID, occurrenceID: occ.id, generation: approved.generation, textSHA256: rev.textSHA256))
        await #expect(throws: TranscriptionReviewError.reasonRequired) {
            try await r.review.withdraw(TranscriptionWithdrawalRequest(operationID: UUID(), caseID: caseID, occurrenceID: occ.id,
                                                                       baseGeneration: 1, actor: "Reviewer", role: "owner", reason: " "))
        }
        let withdrawn = try await r.review.withdraw(TranscriptionWithdrawalRequest(operationID: UUID(), caseID: caseID, occurrenceID: occ.id,
                                                                                   baseGeneration: approved.generation, actor: "Reviewer",
                                                                                   role: "owner", reason: "total misread"))
        #expect(withdrawn.generation == 2)
        #expect(try await r.resolver.approved(caseID: caseID, sourceVersionID: scan.version).isEmpty)
        #expect(!(try await Self.caseText(r, caseID, scan)).contains("8,400"))
        #expect(!(try await r.resolver.isCurrent(caseID: caseID, occurrenceID: occ.id, generation: approved.generation, textSHA256: rev.textSHA256)))
        #expect(try await Self.count(r.db, "SELECT COUNT(*) FROM transcription_rebuild_work WHERE kind = 'publish' AND state = 'superseded';") == 1)
        #expect(try await Self.count(r.db, "SELECT COUNT(*) FROM transcription_rebuild_work WHERE kind = 'withdraw' AND state = 'pending';") == 1)
        // A result for the withdrawn generation is refused.
        #expect(!(try await r.review.finishWork(occurrenceID: occ.id, generation: approved.generation)))
        await #expect(throws: TranscriptionReviewError.nothingToWithdraw) {
            try await r.review.withdraw(TranscriptionWithdrawalRequest(operationID: UUID(), caseID: caseID, occurrenceID: occ.id,
                                                                       baseGeneration: 2, actor: "Reviewer", role: "owner", reason: "again"))
        }
        // The pointer cannot be moved back by hand.
        await #expect(throws: (any Error).self) {
            try await r.db.exec("UPDATE transcription_occurrences SET generation = 3, current_decision_id = ? WHERE id = ?;",
                                [.uuid(approved.decisionID), .uuid(occ.id)])
        }
    }

    // MARK: HR17

    @Test("HR17: an accurate transcription of an erroneous original is kept exactly — the error, spelling and notation verbatim")
    func hr17() async throws {
        let r = try await Self.rig()
        let caseID = try await Self.makeCase(r)
        let scan = try await Self.makeDoc(r.db, content: "", sourceType: "png")
        let faithful = "Recieved Rs. 12,450.00 + 1,000.00 = 14,450.00 on 31/02/2024 — (৳ ১২৪৫০) -0042"
        let (occ, _) = try await Self.suggest(r, caseID, scan, text: faithful)
        let rev = try await Self.checked(r, caseID, occ, faithful)
        _ = try await r.review.approve(Self.approveRequest(caseID, occ, rev, scan))
        let approved = try await r.resolver.approved(caseID: caseID, sourceVersionID: scan.version)
        #expect(approved.map(\.text) == [faithful])
        #expect(approved.first?.textSHA256 == TranscriptionReviewRepository.sha256(faithful))
        #expect(try await Self.caseText(r, caseID, scan).contains(faithful))
    }

    // MARK: v237 migration

    @Test("v236 → v237: earlier AI page readings, OCR pages and AI transcription documents marked legacy unverified; originals kept; born-digital untouched")
    func migrationV237() async throws {
        let r = try await Self.rig(atVersion: 236)
        let caseID = try await Self.makeCase(r)
        let scan = try await Self.makeDoc(r.db, content: "Header\n\nHandwritten: paid 500",
                                          blocks: [("Header", "native", 1), ("Handwritten: paid 500", "ocr", 2)])
        let memo = try await Self.makeDoc(r.db, content: "Plain memo text", sourceType: "md", blocks: [("Plain memo text", "native", 1)])
        let rescue = try await Self.makeDoc(r.db, content: "AI TRANSCRIPTION — NOT THE ORIGINAL DOCUMENT\nOriginal file: x.pdf\n\nLedger total 9,000",
                                            sourceType: "txt")
        let ai = UUID()
        try await r.db.exec("""
            INSERT INTO ai_page_readings (id, knowledge_object_id, source_version_id, page, text, model, image_sha256, level, created_at)
            VALUES (?,?,?,3,'Stamp: Received 4 May','m','img','standard',1);
            """, [.uuid(ai), .uuid(scan.object), .uuid(scan.version)])
        try await SchemaMigrations.migrate(r.db)
        #expect(try await r.db.currentUserVersion() == SchemaMigrations.latestVersion)
        let legacy = Set(try await r.db.query("SELECT id, kind FROM transcription_legacy_readings;", []).map { "\($0.string(1) ?? "")|\($0.string(0) ?? "")" })
        #expect(legacy.contains("aiPageReading|ai:\(ai.uuidString)"))
        #expect(legacy.contains("ocrPage|ocr:\(scan.version.uuidString):\(scan.object.uuidString):2"))
        #expect(legacy.contains("aiTranscriptDocument|doc:\(rescue.object.uuidString)"))
        #expect(!legacy.contains { $0.contains(memo.version.uuidString) }, "born-digital text is not a transcription")
        #expect(!legacy.contains("ocrPage|ocr:\(scan.version.uuidString):\(scan.object.uuidString):1"), "a native page is not a transcription")
        // Originals kept as they were.
        #expect(try await r.db.query("SELECT text FROM ai_page_readings WHERE id = ?;", [.uuid(ai)]).first?.string(0) == "Stamp: Received 4 May")
        #expect(try await Self.count(r.db, "SELECT COUNT(*) FROM evidence_blocks WHERE raw_text = 'Handwritten: paid 500';") == 1)
        for t in ["transcription_raw_readings", "transcription_revisions", "transcription_decisions"] {
            #expect(try await Self.count(r.db, "SELECT COUNT(*) FROM append_only_logs WHERE table_name = ?;", [.text(t)]) == 1)
        }
        #expect(try await r.db.withSavepoint("inv") { d in try CaseDataInventory.unregistered(d) }.isEmpty)
        // Case use: the born-digital memo unchanged; the OCR page and the earlier AI reading withheld (offered to reviewers as
        // legacy unverified); the imported AI transcription document left out whole.
        #expect(try await Self.caseText(r, caseID, memo).contains("Plain memo text"))
        let text = try await Self.caseText(r, caseID, scan)
        #expect(text.contains("Header") && !text.contains("paid 500") && !text.contains("Received 4 May"))
        #expect(try await Self.caseText(r, caseID, rescue).isEmpty)
        let revisions = try await r.db.query("SELECT state, text FROM transcription_revisions;", []).map { ($0.string(0) ?? "", $0.string(1) ?? "") }
        #expect(revisions.contains { $0.0 == "legacyUnverified" && $0.1 == "Stamp: Received 4 May" })
        #expect(revisions.contains { $0.0 == "legacyUnverified" && $0.1 == "Handwritten: paid 500" })
        #expect(try await r.resolver.approved(caseID: caseID, sourceVersionID: scan.version).isEmpty)
    }
}
