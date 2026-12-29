//
//  FormatCoverageOfficePictureTests.swift
//  KalsmritikoshTests
//
//  Format coverage D11 (2026-12-21): pictures inside Word, Excel and PowerPoint files were never read (PIC-4040, only in
//  the picture, was missing from all three corpus files) and the import receipt said "fully read". Now each picture is
//  taken out of the package and read as its own document with the Office file as its parent (the picture reader of scans
//  and photos: Vision, the case's languages, the page account), its lines go to "Scan readings to check", and its text
//  is searchable. Pictures not read (a kind text recognition does not read, past the per-file limit) stay unexamined and
//  the receipt says "needs review — n pictures inside were not read"; tiny decorative ones are skipped for their size.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
import CoreGraphics
import ImageIO
@testable import Kalsmritikosh

@MainActor
@Suite("Format coverage D11 — pictures inside Word, Excel and PowerPoint files are read", .serialized)
struct FormatCoverageOfficePictureTests {

    static func entry(_ name: String) throws -> FormatCorpusEntry {
        try #require(FormatCorpus.entries.first { $0.file == name }, "\(name) is in the corpus manifest")
    }

    @Test("The corpus Word, Excel and PowerPoint files: the picture's PIC-4040 is stored, searchable and offered for review",
          .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"),
          arguments: ["DE-word-with-picture.docx", "DE-sheet-with-picture.xlsx", "JP-slides-with-picture.pptx"])
    func corpusPictureIsRead(_ name: String) async throws {
        let row = try await FormatCorpusTests.measure(try Self.entry(name), timeout: 300)
        #expect(row.keyInText["PIC-4040"] == true, "\(row.textSample)")
        #expect(row.keyFTS["PIC-4040"] == true, "the picture's text is found by search")
        #expect(row.blockMethods["ocr", default: 0] > 0, "\(row.blockMethods)")
        #expect(row.versions >= 2, "the file and its picture")
        #expect(row.receiptOutcome == ImportItemOutcome.fullyRead.rawValue, "\(row.receiptOutcome ?? "nil") \(row.receiptReason ?? "")")
        #expect(row.reviewRows.contains { $0.hasPrefix("\(name) picture 1") }, "\(row.reviewRows)")
    }

    // MARK: - The plan

    static func png(width: Int, height: Int) -> Data {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        ctx?.setFillColor(gray: 1, alpha: 1)
        ctx?.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = ctx?.makeImage() else { return Data() }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, "public.png" as CFString, 1, nil) else { return Data() }
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
        return data as Data
    }

    @Test("The plan: readable pictures are read in order, tiny ones skipped, EMF/WMF and undecodable bytes not read, a limit per file")
    func plan() {
        var files: [String: Data] = [
            "word/media/a.png": Self.png(width: 300, height: 200),
            "word/media/b.emf": Data(repeating: 1, count: 100),
            "word/media/c.png": Self.png(width: 20, height: 20),
            "word/media/d.jpg": Data("not a picture".utf8)
        ]
        let entries = Array(files.keys) + ["word/document.xml", "word/media/"]
        let pictures = OfficeEmbeddedImages.mediaPictures(entries: entries, mediaPrefix: "word/media/")
        #expect(pictures == ["word/media/a.png", "word/media/b.emf", "word/media/c.png", "word/media/d.jpg"])
        let plan = OfficeEmbeddedImages.plan(pictures: pictures, size: { files[$0]?.count }, read: { try #require(files[$0]) })
        #expect(plan["word/media/a.png"] == .read(1))
        #expect(plan["word/media/b.emf"] == .notRead(reason: OfficeEmbeddedImages.Disposition.kindNotRead))
        #expect(plan["word/media/c.png"] == .tooSmall)
        #expect(plan["word/media/d.jpg"] == .notRead(reason: OfficeEmbeddedImages.Disposition.couldNotOpen))
        #expect(OfficeEmbeddedImages.childFilename(parent: "letter.docx", index: 1, path: "word/media/a.png") == "letter.docx picture 1.png")

        // Past the limit: the rest stay unexamined.
        let picture = Self.png(width: 100, height: 100)
        files = [:]
        for i in 0..<(OfficeEmbeddedImages.maxPicturesRead + 2) { files[String(format: "ppt/media/image%03d.png", i)] = picture }
        let many = OfficeEmbeddedImages.plan(pictures: Array(files.keys), size: { _ in picture.count }, read: { try #require(files[$0]) })
        #expect(many.values.filter { if case .read = $0 { return true }; return false }.count == OfficeEmbeddedImages.maxPicturesRead)
        #expect(many.values.filter { $0 == .notRead(reason: OfficeEmbeddedImages.Disposition.overLimit) }.count == 2)
    }

    @Test("The receipt: pictures or attachments not read put the file in needs review, named")
    func receiptNamesPartsNotRead() {
        let line = IntakeBatchLine(path: "/x/letter.docx", state: "done", outcome: .received, channel: nil, sourceVersionID: UUID(),
                                   intakeOutcome: nil, error: nil)
        var reading = ImportVersionReading()
        #expect(ImportReceipt.classify(line, reading: reading, active: false).outcome == .fullyRead)
        reading.picturesNotRead = 2
        var item = ImportReceipt.classify(line, reading: reading, active: false)
        #expect(item.outcome == .needsReview && item.reason == "2 pictures inside were not read", "\(item.reason ?? "nil")")
        reading.picturesNotRead = 0
        reading.attachmentsNotRead = 1
        item = ImportReceipt.classify(line, reading: reading, active: false)
        #expect(item.outcome == .needsReview && item.reason == "1 attachment was not read")
    }

    @Test("A Word file with an EMF picture: the receipt says the picture was not read")
    func emfReceipt() async throws {
        let r = try await FormatCorpusTests.rig()
        defer { try? FileManager.default.removeItem(at: r.dir) }
        var z = ZIPArchiveWriter()
        z.addFile(path: "[Content_Types].xml", text: #"<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>"#)
        z.addFile(path: "word/document.xml", text: """
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" \
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" \
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><w:body>\
        <w:p><w:r><w:t>Invoice EMF-1188 attached below.</w:t></w:r></w:p>\
        <w:p><w:r><w:drawing><a:graphic><a:graphicData><a:blip r:embed="rId7"/></a:graphicData></a:graphic></w:drawing></w:r></w:p>\
        </w:body></w:document>
        """)
        z.addFile(path: "word/_rels/document.xml.rels", text: """
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
        <Relationship Id="rId7" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/image1.emf"/>\
        </Relationships>
        """)
        z.addFile(path: "word/media/image1.emf", data: Data(repeating: 1, count: 300))
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        let url = input.appendingPathComponent("emf-letter.docx")
        try z.build().write(to: url)
        let coordinator = r.coordinator
        let added = try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        let run = try #require(added.runID)
        let receipt = try #require(try await ImportReceiptLoader(database: r.db).receipt(run: run))
        let item = try #require(receipt.items.first)
        #expect(item.outcome == .needsReview && item.reason == "1 picture inside was not read", "\(item.outcome) \(item.reason ?? "nil")")
        let versions = try await r.db.query("SELECT COUNT(*) FROM source_versions;", []).first?.int(0)
        #expect(versions == 1, "an EMF is not taken out")
    }
    /// A Word package with no text: one paragraph holding a picture (`picture`: its bytes, nil for none).
    static func pictureOnlyDocx(picture: Data?) throws -> Data {
        var z = ZIPArchiveWriter()
        z.addFile(path: "[Content_Types].xml", text: #"<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>"#)
        z.addFile(path: "word/document.xml", text: """
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" \
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" \
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><w:body>\
        <w:p><w:r><w:drawing><a:graphic><a:graphicData><a:blip r:embed="rId7"/></a:graphicData></a:graphic></w:drawing></w:r></w:p>\
        </w:body></w:document>
        """)
        if let picture {
            z.addFile(path: "word/_rels/document.xml.rels", text: """
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
            <Relationship Id="rId7" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/image1.png"/>\
            </Relationships>
            """)
            z.addFile(path: "word/media/image1.png", data: picture)
        }
        return z.build()
    }

    @Test("A Word file whose only content is a picture (a scan pasted into Word) is kept and its picture read; with no picture either it is not read")
    func pictureOnlyWordFile() async throws {
        let r = try await FormatCorpusTests.rig(ocr: NoTextOCR())
        defer { try? FileManager.default.removeItem(at: r.dir) }
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        let scan = input.appendingPathComponent("pasted-scan.docx")
        try Self.pictureOnlyDocx(picture: Self.png(width: 600, height: 400)).write(to: scan)
        let nothing = input.appendingPathComponent("no-text.docx")
        try Self.pictureOnlyDocx(picture: nil).write(to: nothing)

        // The content loader keeps the document (no body text) and stages its picture.
        let ko = try await DocxLoader().ingest(fileAt: scan, type: .docx)
        #expect(ko.content.isEmpty && ko.metadata[OfficeEmbeddedImages.embeddedPartURLsMetaKey] != nil)
        await #expect(throws: IngestorError.self) { _ = try await DocxLoader().ingest(fileAt: nothing, type: .docx) }

        let coordinator = r.coordinator
        let added = try await r.adder.add(caseID: r.caseID, urls: [scan, nothing], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        let run = try #require(added.runID)
        let receipt = try #require(try await ImportReceiptLoader(database: r.db).receipt(run: run))
        let kept = try #require(receipt.items.first { $0.name == "pasted-scan.docx" })
        #expect(kept.outcome != .failed && !(kept.reason ?? "").contains("empty"), "\(kept.outcome) \(kept.reason ?? "nil")")
        let empty = try #require(receipt.items.first { $0.name == "no-text.docx" })
        // A Word file with neither text nor a picture is unchanged: not read (a zero-byte file is "the file is empty", D5).
        #expect(empty.outcome == .unreadable || empty.outcome == .failed, "\(empty.outcome) \(empty.reason ?? "nil")")
        let children = try await r.db.query("SELECT COUNT(*) FROM source_version_relations;", []).first?.int(0)
        #expect(children == 1, "the picture is read as its own document")
    }
}

/// Recognises nothing (a blank picture), without Vision.
private nonisolated struct NoTextOCR: OCREngine {
    nonisolated var engineID: String { "no-text-stub" }
    func recognizePrinted(at url: URL) async -> [String] { [] }
    func recognizeHandwritten(at url: URL) async -> [String] { [] }
    func recognizeTable(at url: URL) async -> [[String]] { [] }
}
#endif
