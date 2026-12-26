//
//  ReleaseListA7Tests.swift
//  KalsmritikoshTests
//
//  Release list A7 (owner 2026-12-21; 2026-12-22): the leftovers of the format check —
//    • SVG: an .svg file, and an SVG picture inside a Word, Excel or PowerPoint file, are read for the text they show
//      (never their drawing data); an SVG with no text stays "not read";
//    • EMF / WMF pictures inside Office files: the warning names them as Windows drawings this app does not read;
//    • Chinese, Japanese, Korean or Thai words in advanced search syntax and in the whole-document lanes are found inside
//      a sentence (the CJK index, v239).
//  The phone's locked-device message is tested in StandaloneContinuityTests.lockedDevice.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("A7 leftovers: SVG text, EMF/WMF wording, CJK in advanced search", .serialized)
struct ReleaseListA7Tests {

    static let svg = Data("""
    <?xml version="1.0" encoding="UTF-8"?>
    <svg xmlns="http://www.w3.org/2000/svg" width="400" height="200" viewBox="0 0 400 200">
      <title>Payment flow chart</title>
      <style>.label { font: 12px sans-serif; }</style>
      <path d="M10 20 L300 180 C 40 50 60 70 80 90" stroke="black" fill="none"/>
      <rect x="10" y="10" width="120" height="40" fill="#3B6BE6"/>
      <text x="20" y="35" class="label">Harbour Lane Ltd</text>
      <text x="200" y="35"><tspan>paid</tspan> <tspan font-weight="bold">EUR 48,500.00</tspan></text>
    </svg>
    """.utf8)

    static let svgNoText = Data("""
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><path d="M0 0 L10 10"/><circle cx="5" cy="5" r="2"/></svg>
    """.utf8)

    @Test("SVG: the text it shows is read — title, text and spans — never path data, styles or attributes")
    func svgText() {
        let texts = StructuredTextStructuralParser.xmlElementTexts(Self.svg)
        #expect(texts.failure == nil)
        let all = texts.texts.map(\.text).joined(separator: " | ")
        #expect(all.contains("Payment flow chart") && all.contains("Harbour Lane Ltd") && all.contains("EUR 48,500.00") && all.contains("paid"), "\(all)")
        #expect(!all.contains("M10 20") && !all.contains("font:") && !all.contains("viewBox") && !all.contains("#3B6BE6"), "\(all)")
        #expect(StructuredTextStructuralParser.xmlElementTexts(Self.svgNoText).texts.isEmpty)
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/tmp/chart.svg")) == .xml)
        // An ordinary XML record still has its attribute values read.
        let record = StructuredTextStructuralParser.xmlElementTexts(Data("<akte><zahlung von=\"Jürgen Müller\" betrag=\"4.750,00 €\"/></akte>".utf8))
        #expect(record.texts.contains { $0.text.contains("von: Jürgen Müller") })
    }

    @Test("SVG inside an Office file: one with text is read as its own document; one without stays not read")
    func svgPicturePlan() {
        let files = ["word/media/image1.svg": Self.svg, "word/media/image2.svg": Self.svgNoText]
        let plan = OfficeEmbeddedImages.plan(pictures: files.keys.sorted(), size: { files[$0]?.count },
                                             read: { try files[$0] ?? { throw CocoaError(.fileNoSuchFile) }() })
        #expect(plan["word/media/image1.svg"] == .read(1))
        #expect(plan["word/media/image2.svg"] == .notRead(reason: OfficeEmbeddedImages.Disposition.kindNotRead))
        #expect(OfficeEmbeddedImages.childFilename(parent: "letter.docx", index: 1, path: "word/media/image1.svg").hasSuffix(".svg"))
    }

    @Test("EMF / WMF: the warning names Windows drawings; other reasons are said as before")
    func windowsDrawingWording() throws {
        let drawings: [String: OfficeEmbeddedImages.Disposition] = [
            "word/media/image1.emf": .notRead(reason: OfficeEmbeddedImages.Disposition.kindNotRead),
            "word/media/image2.wmf": .notRead(reason: OfficeEmbeddedImages.Disposition.kindNotRead)]
        let only = try #require(OfficeEmbeddedImages.warning(prefix: "docx", bodyCount: 2, decorativeCount: 0, plan: drawings))
        #expect(only.message.contains("Windows drawings (EMF or WMF), which this app does not read"), "\(only.message)")
        var mixed = drawings
        mixed["word/media/image3.png"] = .notRead(reason: OfficeEmbeddedImages.Disposition.overLimit)
        let some = try #require(OfficeEmbeddedImages.warning(prefix: "docx", bodyCount: 3, decorativeCount: 0, plan: mixed))
        #expect(some.message.contains("2 of them Windows drawings (EMF or WMF)"), "\(some.message)")
        let none = try #require(OfficeEmbeddedImages.warning(prefix: "docx", bodyCount: 1, decorativeCount: 0))
        #expect(none.message.contains("a kind of picture this app does not read"))
    }

    // MARK: CJK

    struct Doc { let object: UUID; let chunk: UUID }

    static func doc(_ db: Database, _ text: String, name: String) async throws -> Doc {
        let file = UUID(), object = UUID(), chunk = UUID()
        try await db.exec("INSERT INTO files (id, url, source_type, modified_at) VALUES (?,?,?,?);",
                          [.uuid(file), .text("file:///a7/\(name)"), .text("txt"), .real(Date().timeIntervalSince1970)])
        try await db.exec("INSERT INTO knowledge_objects (id, file_id, source_type, content, created_at, updated_at) VALUES (?,?,?,?,0,0);",
                          [.uuid(object), .uuid(file), .text("txt"), .text(text)])
        try await db.exec("INSERT INTO chunks (id, object_id, ordinal, text, char_start, char_end, created_at) VALUES (?,?,0,?,0,?,0);",
                          [.uuid(chunk), .uuid(object), .text(text), .integer(Int64(text.count))])
        return Doc(object: object, chunk: chunk)
    }

    @Test("Advanced search: CJK words inside a sentence with AND, OR, NOT, a type filter and Latin words; NEAR is said as both words")
    func advancedCJK() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        let chunks = ChunksRepository(database: db)
        let a = try await Self.doc(db, "王伟向李娜支付了人民币¥86,000元,发票 INV-7781。", name: "a.txt")
        let b = try await Self.doc(db, "山田太郎は佐藤花子に¥350,000を支払った。", name: "b.txt")
        let c = try await Self.doc(db, "李娜的合同已经取消。", name: "c.txt")
        func ids(_ q: String) async throws -> Set<UUID> {
            let compiled = AdvancedSearchCompiler.compile(q)
            #expect(compiled.booleanPieces != nil || !AdvancedSearchCompiler.hasCJK(q), "\(q)")
            return Set(try await chunks.searchAdvanced(compiled, limit: 20).map(\.id))
        }
        #expect(try await ids("李娜 AND 支付") == [a.chunk])
        #expect(try await ids("李娜 OR 佐藤花子") == [a.chunk, b.chunk, c.chunk])
        #expect(try await ids("李娜 -支付") == [c.chunk])
        #expect(try await ids("李娜 AND INV-7781") == [a.chunk], "a Latin word in the ordinary index, a CJK word in the CJK index")
        #expect(try await ids("\"李娜支付\" type:txt") == [a.chunk], "a phrase as written, with a filter")
        #expect(try await ids("(佐藤花子 OR 合同) NOT 支付") == [b.chunk, c.chunk])
        let near = AdvancedSearchCompiler.compile("李娜 NEAR/3 支付")
        #expect(near.issues.contains { $0.contains("NEAR/3") })
        #expect(Set(try await chunks.searchAdvanced(near, limit: 20).map(\.id)) == [a.chunk])
        // Without CJK, the expression is the FTS one, unchanged.
        #expect(AdvancedSearchCompiler.compile("invoice AND paid").booleanPieces == nil)
    }

    @Test("Whole-document lanes: a CJK word inside a sentence ranks and finds its documents")
    func documentLanesCJK() async throws {
        let db = try await MigrationFixtureBuilder.database(atVersion: SchemaMigrations.latestVersion)
        let a = try await Self.doc(db, "王伟向李娜支付了人民币¥86,000元。", name: "a.txt")
        _ = try await Self.doc(db, "Margaret Thornbury paid $8,920.50 to Riverside Plumbing.", name: "b.txt")
        #expect(try await KnowledgeObjectRepository(database: db).objectIDsRanked(matching: "李娜") == [a.object])
        #expect(try await ChunksRepository(database: db).searchDocumentFTS("李娜").map(\.objectID) == [a.object])
        #expect(try await KnowledgeObjectRepository(database: db).objectIDsRanked(matching: "Thornbury").count == 1, "ordinary words unchanged")
    }
}
