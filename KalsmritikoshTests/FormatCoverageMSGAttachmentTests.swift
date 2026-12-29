//
//  FormatCoverageMSGAttachmentTests.swift
//  KalsmritikoshTests
//
//  Format coverage D12 (2026-12-21): an Outlook .msg's attachments were listed by name and never read ("Penhallow", only in
//  the attached receipt.txt, was missing). Now each attached file (attachDataBinary 0x3701) is staged like a MIME
//  message's attachment and read as its own document with the message as its parent; a scanned attachment goes to "Scan
//  readings to check" like any scan. E-mail and attachments (2026-12-21): an attached message (0x3701 as an embedded
//  message storage) is read too — staged as an .eml rebuilt from its own properties, with its own attachments.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
import CoreGraphics
import ImageIO
@testable import Kalsmritikosh

/// A recogniser that "reads" every picture as the given lines (no Vision needed).
private final class FixedLinesOCR: OCREngine, @unchecked Sendable {
    nonisolated var engineID: String { "fixed-lines-stub" }
    let lines: [String]
    init(_ lines: [String]) { self.lines = lines }
    func recognizePrinted(at url: URL) async -> [String] { lines }
    func recognizeHandwritten(at url: URL) async -> [String] { [] }
    func recognizeTable(at url: URL) async -> [[String]] { [] }
    func recognizeRegion(at url: URL) async -> OCRRegionReading {
        OCRRegionReading(lines: lines.map { OCRLine(text: $0, confidence: -1, boundingBox: .zero) }, boxesKnown: false)
    }
}

@MainActor
@Suite("Format coverage D12 — an Outlook .msg's attachments are read", .serialized)
struct FormatCoverageMSGAttachmentTests {

    /// A small grey picture (well above the size read automatically, below the fixture writer's 4 KB stream limit).
    static func smallPNG() throws -> Data {
        let ctx = try #require(CGContext(data: nil, width: 320, height: 160, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        ctx.setFillColor(gray: 0.9, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 320, height: 160))
        ctx.setFillColor(gray: 0.1, alpha: 1)
        ctx.fill(CGRect(x: 20, y: 60, width: 280, height: 30))
        let image = try #require(ctx.makeImage())
        let data = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(data as CFMutableData, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        #expect(CGImageDestinationFinalize(dest))
        return data as Data
    }

    /// A .msg with a scanned picture attached and a forwarded message attached.
    static func msgWithScanAndMessage() throws -> Data {
        let png = try smallPNG()
        #expect(png.count < 4096, "the fixture writer keeps every stream in the mini stream")
        return CFBFixtureWriter().build([
            CFBFixtureWriter.unicodeProperty(id: .senderName, "Margaret Thornbury"),
            CFBFixtureWriter.unicodeProperty(id: .subject, "Scanned receipt US-3306"),
            CFBFixtureWriter.unicodeProperty(id: .body, "Please find the scanned receipt attached."),
            .storage("__attach_version1.0_#00000000", [
                CFBFixtureWriter.unicodeProperty(id: .attachLongFilename, "receipt-scan.png"),
                CFBFixtureWriter.unicodeProperty(id: .attachMimeTag, "image/png"),
                CFBFixtureWriter.binaryProperty(id: .attachDataBinary, png)
            ]),
            .storage("__attach_version1.0_#00000001", [
                CFBFixtureWriter.unicodeProperty(id: .displayName, "Fwd: earlier remittance"),
                .storage("__substg1.0_3701000D", [
                    CFBFixtureWriter.unicodeProperty(id: .subject, "Earlier remittance"),
                    CFBFixtureWriter.unicodeProperty(id: .body, "Forwarded body")
                ])
            ])
        ])
    }

    @Test("The corpus .msg: the attached receipt is read as its own document and Penhallow is found by search")
    func corpusAttachmentIsRead() async throws {
        let entry = try #require(FormatCorpus.entries.first { $0.file == "US-outlook.msg" })
        let row = try await FormatCorpusTests.measure(entry, timeout: 240)
        #expect(row.keyFTS["Penhallow"] == true, "\(row.textSample)")
        #expect(row.keyFTS["US-3306"] == true)
        #expect(row.versions >= 2, "the message and its attachment")
        #expect(row.receiptOutcome == ImportItemOutcome.fullyRead.rawValue, "\(row.receiptOutcome ?? "nil") \(row.receiptReason ?? "")")
    }

    @Test("A scanned attachment is read and goes to Scan readings to check; an attached message is recorded as not read")
    func scanAttachmentQueuedAndAttachedMessageRecorded() async throws {
        let r = try await FormatCorpusTests.rig(ocr: FixedLinesOCR(["Receipt PEN-7731 Penhallow"]))
        defer { try? FileManager.default.removeItem(at: r.dir) }
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        let url = input.appendingPathComponent("scan-mail.msg")
        try Self.msgWithScanAndMessage().write(to: url)
        let coordinator = r.coordinator
        _ = try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        let root = try #require(try await r.db.query("SELECT id FROM source_versions WHERE filename = ? LIMIT 1;",
                                                     [.text("scan-mail.msg")]).first?.uuid(0))
        // The picture is a child of the message, read by text recognition (the attached message is the other child).
        let child = try #require(try await r.db.query("""
            SELECT r.child_source_version_id, sv.filename FROM source_version_relations r
              JOIN source_versions sv ON upper(sv.id) = upper(r.child_source_version_id)
             WHERE r.parent_source_version_id = ?;
            """, [.uuid(root)]).first { $0.string(1)?.hasSuffix(".png") == true })
        #expect(child.string(1)?.hasPrefix("receipt-scan") == true && child.string(1)?.hasSuffix(".png") == true, "\(child.string(1) ?? "nil")")
        let childID = try #require(child.uuid(0))
        let ocrBlocks = try await r.db.query("""
            SELECT raw_text FROM evidence_blocks WHERE source_version_id = ? AND extraction_method = 'ocr' AND superseded_by_run IS NULL;
            """, [.uuid(childID)]).compactMap { $0.string(0) }
        #expect(ocrBlocks.contains { $0.contains("PEN-7731") }, "\(ocrBlocks)")
        let hits = try await ChunksRepository(database: r.db).searchFTSPhrase("PEN-7731", limit: 3)
        #expect(!hits.isEmpty, "the attachment's text is searchable")

        // Scan readings to check: the attachment's reading is offered for a person's check.
        let record = try #require(try await r.cases.fetch(caseID: r.caseID))
        let scope = try await CaseRetrievalScopeResolver(evidence: EvidenceStore(database: r.db)).scope(for: record).authorizedSourceVersionIDs
        #expect(scope.contains(childID), "the attachment joined the case with its message")
        let model = ScanReadingReviewModel(caseID: r.caseID, actor: "Ada", database: r.db, scope: { _ in scope })
        await model.load()
        #expect(model.rows.contains { $0.documentName.hasPrefix("receipt-scan") }, "\(model.rows.map(\.documentName))")

        // The attached message (e-mail and attachments, 2026-12-21): listed as an attached message that is read as its own
        // e-mail — a child ".eml" rebuilt from its properties, whose text is in the ledger and found by search.
        let attachment = try #require(try await r.db.query("""
            SELECT raw_text, json_extract(attributes, '$.examination'), json_extract(attributes, '$.attachmentKind')
              FROM evidence_blocks WHERE source_version_id = ? AND kind = 'attachment' AND superseded_by_run IS NULL
             ORDER BY ordinal;
            """, [.uuid(root)]).last)
        #expect(attachment.string(0) == "Fwd: earlier remittance")
        #expect(attachment.string(1) == MSGStructuralParser.readAsOwnDocument && attachment.string(2) == MSGStructuralParser.attachedMessage)
        let children = try await r.db.query("""
            SELECT sv.filename FROM source_version_relations r
              JOIN source_versions sv ON upper(sv.id) = upper(r.child_source_version_id)
             WHERE r.parent_source_version_id = ? ORDER BY sv.filename;
            """, [.uuid(root)]).compactMap { $0.string(0) }
        #expect(children.contains { $0.hasPrefix("Earlier remittance") && $0.hasSuffix(".eml") }, "\(children)")
        let forwarded = try await ChunksRepository(database: r.db).searchFTSPhrase("Forwarded body", limit: 3)
        #expect(!forwarded.isEmpty, "the attached message's text is searchable")
    }

    @Test("The structural parser: an attached file and an attached message are both read as their own documents")
    func parserMarksAttachments() async throws {
        let doc = try await MSGStructuralParser().parse(data: try Self.msgWithScanAndMessage(), filename: "m.msg", type: .msg,
                                                        logicalSourceID: UUID(), sourceVersionID: UUID())
        let attachments = doc.blocks.filter { $0.kind == .attachment }
        #expect(attachments.map(\.rawText) == ["receipt-scan.png", "Fwd: earlier remittance"])
        #expect(attachments.first?.attributes[OfficeEmbeddedImages.examinationKey] == AnyCodable(.string(MSGStructuralParser.readAsOwnDocument)))
        #expect(attachments.last?.attributes[OfficeEmbeddedImages.examinationKey] == AnyCodable(.string(MSGStructuralParser.readAsOwnDocument)))
        #expect(attachments.last?.attributes[MSGStructuralParser.attachmentKindKey] == AnyCodable(.string(MSGStructuralParser.attachedMessage)))
        #expect(attachments.last?.attributes[MSGStructuralParser.notReadReasonKey] == nil)
        #expect(doc.extractionStatus == .complete)
        #expect(!doc.warnings.contains { $0.code == "msg.attachments_not_read" })

        // The loader stages the attached file AND the attached message (as an .eml rebuilt from its properties).
        let ole2 = try OLE2Reader(data: try Self.msgWithScanAndMessage())
        let staged = EmailLoader.stageMSGAttachments(ole2, for: URL(fileURLWithPath: "/tmp/m.msg"))
        defer { if let d = staged.first?.deletingLastPathComponent() { try? FileManager.default.removeItem(at: d) } }
        #expect(staged.count == 2 && staged.map(\.pathExtension).sorted() == ["eml", "png"], "\(staged.map(\.lastPathComponent))")
        let eml = try #require(staged.first { $0.pathExtension == "eml" })
        #expect(eml.lastPathComponent.hasPrefix("Earlier remittance"))
        let raw = try String(decoding: Data(contentsOf: eml), as: UTF8.self)
        let (headers, body) = EmailStructuralParser.splitHeadersAndBody(raw)
        #expect(EmailLoader.decodeRFC2047(headers["subject"] ?? "") == "Earlier remittance")
        let decoded = EmailLoader.decodeBody(headers: headers, body: body, for: eml, stageAttachments: false)
        #expect(decoded.text.contains("Forwarded body"), "\(decoded.text)")
    }
}
#endif
