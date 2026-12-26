//
//  ReReadIdentityTests.swift
//  KalsmritikoshTests
//
//  Release list A10 walk (2026-12-22): the acceptance case's blank scan was read twice (the automatic first read, then
//  "Read all folders" — a page with no text is never "done"); the second reading carried a new document id, the identity
//  gate refused it, and the file was retried every half minute for ever ("Reading your files… 9/10" never ended). A re-read
//  of the same version and bytes may take the place of an earlier reading that holds no evidence; one that holds evidence
//  stays the version's only document.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("A10: a re-read of a version whose earlier reading held no evidence is stored, not refused for ever")
struct ReReadIdentityTests {

    typealias T = TranscriptionReviewTests

    static func reading(_ d: T.Doc, blocks: Int) -> ParsedDocument {
        let id = UUID()
        let made = (0..<blocks).map { i in
            EvidenceBlock(documentID: id, sourceVersionID: d.version, ordinal: i, kind: .paragraph, rawText: "Line \(i)",
                          locator: SourceLocator(page: 1, paragraphIndex: i), extractionMethod: .native)
        }
        return ParsedDocument(id: id, logicalSourceID: d.file, sourceVersionID: d.version, filename: "scan.pdf",
                              detectedType: .pdf, contentHash: d.sha, blocks: made, extractionStatus: blocks == 0 ? .empty : .complete)
    }

    @Test("Blank earlier reading → the re-read is stored and attached; an earlier reading with evidence → still refused")
    func reReadTakesThePlaceOfAnEmptyReading() async throws {
        let r = try await T.rig()
        let blank = try await T.makeDoc(r.db, content: "", blocks: [])
        let store = EvidenceStore(database: r.db)
        let again = Self.reading(blank, blocks: 0)
        let earlier = try #require(try await r.db.query("SELECT document_id FROM source_versions WHERE id = ?;", [.uuid(blank.version)]).first?.uuid(0))
        let receipt = try await store.persist(again, parser: "pdf", parserVersion: "test", startedAt: Date())
        #expect(receipt.sourceDocumentID == earlier, "stored under the version's earlier, empty document (attached once)")
        #expect(try await r.db.query("SELECT document_id FROM source_versions WHERE id = ?;", [.uuid(blank.version)]).first?.uuid(0) == earlier)
        // A re-read with text of a blank version: its blocks are stored under the earlier document.
        let textual = Self.reading(blank, blocks: 2)
        _ = try await store.persist(textual, parser: "pdf", parserVersion: "test", startedAt: Date())
        #expect(try await r.db.query("SELECT COUNT(*) FROM evidence_blocks WHERE document_id = ?;", [.uuid(earlier)]).first?.int(0) == 2)

        // The new reading now holds evidence: a further reading with another id is refused, as before.
        let withText = try await T.makeDoc(r.db, content: "Text", blocks: [("Received 12,950.00", "native", 1)])
        await #expect(throws: SourceIntakeError.self) {
            try await store.persist(Self.reading(withText, blocks: 1), parser: "pdf", parserVersion: "test", startedAt: Date())
        }
    }

    @Test("A blank scan kept with no text is processed: the reading ends (10 of 10) and says \"1 kept, no text read\"")
    func keptWithoutTextIsProcessed() async throws {
        let r = try await T.rig()
        let attempts = IngestAttemptsRepository(database: r.db)
        let blank = URL(fileURLWithPath: "/tmp/a10/scan-receipt-unreadable.pdf"), memo = URL(fileURLWithPath: "/tmp/a10/memo.md")
        for (u, ko) in [(blank, false), (memo, true)] {
            let file = UUID()
            try await r.db.exec("INSERT INTO files (id, url, source_type) VALUES (?,?,?);", [.uuid(file), .text(u.absoluteString), .text("pdf")])
            if ko {
                try await r.db.exec("INSERT INTO knowledge_objects (id, file_id, source_type, content, created_at, updated_at) VALUES (?,?,'markdown','Memo',0,0);",
                                    [.uuid(UUID()), .uuid(file)])
            }
            await attempts.record(url: u, status: .passCompleted)
        }
        #expect(await attempts.keptWithoutTextCount() == 1)
        #expect(await attempts.failedCount() == 0)
        var p = AppState.IngestProgress()
        p.filesTotal = 2; p.filesDone = 2; p.filesKeptNoText = 1
        let tally = ReadingTally(progress: p, partial: 0)
        #expect(!tally.busy && tally.read == 1 && tally.keptNoText == 1)
        #expect(tally.line == "2 files · 1 read · 1 kept, no text read")
    }
}
