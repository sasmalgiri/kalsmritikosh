//
//  CJKSearchTests.swift
//  KalsmritikoshTests
//
//  Format coverage D4 (owner 2026-12-21, "fix all") — Chinese and Japanese words inside a sentence could not be found by
//  keyword search (unicode61 makes a whole run of such characters one token). These tests hold: the pairs and the query
//  expressions; v239 indexes the existing live passages that hold such characters (and only those); the triggers index a
//  new passage, drop a superseded or deleted one (its pairs are gone from the index — an erasure leaves nothing to find);
//  the keyword searches (any-word, phrase, scoped) find a name inside a sentence and keep ordinary hits; a backup copy
//  keeps the index; and on the corpus every Chinese and Japanese born-digital file's keys are found by search.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("D4 — CJK words inside a sentence are found (v239 character-pair index)", .serialized)
struct CJKSearchTests {

    @Test("Pairs: runs of CJK, kana, Hangul and Thai; each run's pairs and last character")
    func grams() {
        #expect(CJKSearchGrams.grams("王伟向李娜支付了人民币¥86,000元。") == "王伟 伟向 向李 李娜 娜支 支付 付了 了人 人民 民币 币 元")
        #expect(CJKSearchGrams.grams("Payment voucher CN-8834") == "")
        #expect(CJKSearchGrams.runs("山田太郎 paid 佐藤花子 ¥350,000").count == 2)
        #expect(CJKSearchGrams.grams("김민준 씨") == "김민 민준 준 씨")
        #expect(!CJKSearchGrams.grams("สมชาย ใจดี").isEmpty)
        #expect(FTSQuerySanitizer.cjkPhrase("佐藤花子") == "\"佐藤 藤花 花子\"")
        #expect(FTSQuerySanitizer.cjkPhrase("李娜 CN-8834") == "\"李娜\"")
        #expect(FTSQuerySanitizer.cjkPhrase("李") == "\"李\" *")
        #expect(FTSQuerySanitizer.cjkPhrase("Sunita") == "")
        #expect(FTSQuerySanitizer.cjkAny("李娜に支払い") == "\"李娜\" OR \"娜に\" OR \"に支\" OR \"支払\" OR \"払い\"")
        #expect(FTSQuerySanitizer.cjkAny("who paid Thornbury") == "")
    }

    static let passages: [(id: UUID, text: String)] = [
        (UUID(), "王伟向李娜支付了人民币¥86,000元。"),
        (UUID(), "山田太郎は佐藤花子に¥350,000を支払った。"),
        (UUID(), "Margaret Thornbury paid $8,920.50 to Riverside Plumbing."),
        (UUID(), "付款凭证"),
    ]

    static func insert(_ db: Database, _ id: UUID, _ text: String, version: UUID? = nil) async throws {
        try await db.exec("""
            INSERT INTO chunks (id, object_id, ordinal, text, char_start, char_end, created_at, source_version_id) VALUES (?, ?, 0, ?, 0, ?, 0, ?);
            """, [.uuid(id), .uuid(UUID()), .text(text), .integer(Int64(text.count)), version.map { .uuid($0) } ?? .null])
    }

    static func cjkCount(_ db: Database) async throws -> Int {
        Int(try await db.query("SELECT COUNT(*) FROM chunks_cjk_fts;", []).first?.int(0) ?? -1)
    }

    @Test("v239 indexes the existing live passages with CJK characters, and only those")
    func migrationBackfills() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: 238)
        try await db.exec("PRAGMA foreign_keys=OFF;")
        for p in Self.passages { try await Self.insert(db, p.id, p.text) }
        let superseded = UUID()
        try await Self.insert(db, superseded, "旧版本的李娜")
        try await db.exec("UPDATE chunks SET superseded_by_run = 'run-x' WHERE id = ?;", [.uuid(superseded)])
        try await SchemaMigrations.applyOne(db, version: 239, sql: try #require(SchemaMigrations.migrationSQL(for: 239)))
        #expect(try await db.currentUserVersion() == 239)
        #expect(try await Self.cjkCount(db) == 3, "the three live CJK passages; the Latin one and the superseded one are not indexed")
        let chunks = ChunksRepository(database: db)
        #expect(try await chunks.searchFTSPhrase("李娜", limit: 5).map(\.id) == [Self.passages[0].id])
        #expect(try await chunks.searchFTSPhrase("佐藤花子", limit: 5).map(\.id) == [Self.passages[1].id])
        #expect(try await chunks.searchFTSPhrase("付款凭证", limit: 5).map(\.id) == [Self.passages[3].id])
        #expect(try await chunks.searchFTSPhrase("花子佐藤", limit: 5).isEmpty, "the run as written, not its characters in any order")
    }

    @Test("Triggers: a new passage is indexed; a superseded or deleted one is gone from the index")
    func triggersKeepIndex() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        try await db.exec("PRAGMA foreign_keys=OFF;")
        let chunks = ChunksRepository(database: db)
        let a = UUID(), b = UUID(), c = UUID()
        try await Self.insert(db, a, "事件番号 JP-6613：山田太郎は佐藤花子に支払った。")
        try await Self.insert(db, b, "王伟向李娜支付了人民币。")
        try await Self.insert(db, c, "Payment voucher for Sunita Devi")
        #expect(try await Self.cjkCount(db) == 2)
        #expect(try await chunks.searchFTS("佐藤花子", limit: 5).map(\.id) == [a])
        // Supersession takes it out of search, as chunks_fts does.
        try await db.exec("UPDATE chunks SET superseded_by_run = 'run-y' WHERE id = ?;", [.uuid(a)])
        #expect(try await chunks.searchFTS("佐藤花子", limit: 5).isEmpty)
        #expect(try await Self.cjkCount(db) == 1)
        // A deleted passage (an erasure deletes from chunks) leaves nothing to find in the index.
        try await db.exec("DELETE FROM chunks WHERE id = ?;", [.uuid(b)])
        #expect(try await Self.cjkCount(db) == 0)
        #expect(try await db.query("SELECT rowid FROM chunks_cjk_fts WHERE chunks_cjk_fts MATCH ?;", [.text("\"李娜\"")]).isEmpty)
        #expect(try await chunks.searchFTSPhrase("李娜", limit: 5).isEmpty)
        // Ordinary search is unchanged.
        #expect(try await chunks.searchFTS("Sunita", limit: 5).map(\.id) == [c])
    }

    @Test("Any-word and scoped searches find a name inside a sentence beside ordinary hits")
    func searchLanes() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        try await db.exec("PRAGMA foreign_keys=OFF;")
        let chunks = ChunksRepository(database: db)
        let v1 = UUID(), v2 = UUID()
        let inScope = UUID(), outScope = UUID(), latin = UUID()
        try await Self.insert(db, inScope, "王伟向李娜支付了人民币¥86,000元。", version: v1)
        try await Self.insert(db, outScope, "李娜的另一份文件", version: v2)
        try await Self.insert(db, latin, "Payment CN-8834 confirmed", version: v1)
        let mixed = try await chunks.searchFTS("李娜 CN-8834", limit: 10)
        #expect(Set(mixed.map(\.id)) == [inScope, outScope, latin], "both lanes answer a mixed query")
        let scoped = try await chunks.searchFTS("李娜", limit: 10, sourceVersionIDs: [v1])
        #expect(scoped.map(\.id) == [inScope], "the scope holds for the CJK lane")
        #expect(scoped.first?.sourceVersionID == v1)
        let phraseScoped = try await chunks.searchFTSPhrase("李娜", limit: 10, sourceVersionIDs: [v2])
        #expect(phraseScoped.map(\.id) == [outScope])
        #expect(try await chunks.searchFTSPhrase("李", limit: 10).count == 2, "one character is found as a prefix")
    }

    @Test("A backup copy keeps the index; the copy is searchable")
    func backupKeepsIndex() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        try await db.exec("PRAGMA foreign_keys=OFF;")
        let id = UUID()
        try await Self.insert(db, id, "山田太郎は佐藤花子に¥350,000を支払った。")
        let copy = MigrationFixtureBuilder.newTemporaryURL()
        defer { try? FileManager.default.removeItem(at: copy) }
        try await db.backupSnapshot(to: copy)
        let restored = try MigrationFixtureBuilder.reopen(at: copy)
        #expect(try await ChunksRepository(database: restored).searchFTSPhrase("佐藤花子", limit: 5).map(\.id) == [id])
        // A passage written in the restored copy is indexed too (the function is registered on every connection).
        let more = UUID()
        try await restored.exec("PRAGMA foreign_keys=OFF;")
        try await Self.insert(restored, more, "李娜")
        #expect(try await ChunksRepository(database: restored).searchFTSPhrase("李娜", limit: 5).map(\.id) == [more])
    }
}

/// The corpus: every Chinese and Japanese born-digital file through "Add documents…", each key found by search.
@MainActor
@Suite("D4 — the corpus's Chinese and Japanese files are found by search", .serialized)
struct CJKSearchCorpusTests {
    static let files = ["JP-native.pdf", "CN-native.pdf", "JP-letter.docx", "CN-letter.docx", "JP-slides.pptx", "JP-textutil.rtf",
                        "CN-book.epub", "JP-note.txt", "CN-note.txt", "JP-register-shiftjis.csv", "CN-payments.csv", "CN-page.html",
                        "JP-record.json", "JP-mail.eml", "CN-mail.eml", "JP-archive.7z"]

    @Test("Every key of every CJK born-digital file is found by keyword search", .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func keysFound() async throws {
        for file in Self.files {
            let e = try #require(FormatCorpus.entries.first { $0.file == file }, "\(file) in the manifest")
            let row = try await FormatCorpusTests.measure(e)
            print("D4-FTS \(file) inText=\(row.keyInText) fts=\(row.keyFTS)")
            for key in e.expectedKeys where row.keyInText[key] == true {
                #expect(row.keyFTS[key] == true, "\(file): \(key) is in the text and must be found by search")
            }
        }
    }
}
#endif
