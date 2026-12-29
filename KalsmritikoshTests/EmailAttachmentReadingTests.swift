//
//  EmailAttachmentReadingTests.swift
//  KalsmritikoshTests
//
//  E-mail and attachments (owner 2026-12-21: "for any type of email it should be easy to read including its
//  attachments") — the Mac's e-mail reading: every attachment staged and read as its own document, recursively; what
//  is not read said with its reason. The shapes: a forwarded message (message/rfc822) with its own attachments, an
//  inline (cid) picture, a ZIP, Outlook's winmail.dat (TNEF), S/MIME signed (read) and encrypted (said), a uuencoded
//  file, RFC 2231 / RFC 2047 file names, an iCalendar invitation, a message whose whole body is one file, the
//  per-message limit, and the routing of .ics and of Apple Mail's exported "Name.mbox/mbox".
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import CoreGraphics
import Testing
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
@Suite("E-mail and attachments — the Mac reads every attachment, recursively", .serialized)
struct EmailAttachmentReadingTests {

    static func decode(_ eml: Data, stage: Bool = true) -> (EmailLoader.DecodedBody, [String: String]) {
        let raw = String(decoding: eml, as: UTF8.self)
        let (headers, body) = EmailStructuralParser.splitHeadersAndBody(raw)
        return (EmailLoader.decodeBody(headers: headers, body: body, for: URL(fileURLWithPath: "/tmp/m.eml"), stageAttachments: stage), headers)
    }

    static func cleanUp(_ d: EmailLoader.DecodedBody) {
        if let dir = d.attachments.first?.deletingLastPathComponent() { try? FileManager.default.removeItem(at: dir) }
    }

    static func names(_ d: EmailLoader.DecodedBody) -> [String] { d.attachments.map(\.lastPathComponent).sorted() }

    @Test("A forwarded message is staged as an .eml of its own and read in turn: its text, its PDF and its picture; the inline picture and the ZIP of the outer message are staged too")
    func forwardedMessage() throws {
        let (d, _) = Self.decode(MailFixtureBytes.forwarded())
        defer { Self.cleanUp(d) }
        #expect(d.text.contains("Forwarding the documents"), "\(d.text)")
        #expect(d.notRead.isEmpty && !d.encrypted && !d.signed)
        let names = Self.names(d)
        #expect(names.count == 3, "\(names)")
        #expect(names.contains { $0.hasPrefix("logo") && $0.hasSuffix(".png") }, "inline cid picture staged: \(names)")
        #expect(names.contains { $0.hasPrefix("notes") && $0.hasSuffix(".zip") }, "\(names)")
        let eml = try #require(d.attachments.first { $0.pathExtension == "eml" })
        #expect(eml.lastPathComponent.hasPrefix("Earlier remittance"), "named after the inner subject: \(eml.lastPathComponent)")
        #expect(SourceType.detect(from: eml) == .eml)
        // The inner message read as any e-mail: its own text and attachments.
        let (inner, headers) = Self.decode(try Data(contentsOf: eml))
        defer { Self.cleanUp(inner) }
        #expect(headers["subject"] == "Earlier remittance")
        #expect(inner.text.contains("PEN-9981"), "\(inner.text)")
        let innerNames = Self.names(inner)
        #expect(innerNames.contains { $0.hasPrefix("receipt") && $0.hasSuffix(".pdf") } && innerNames.contains { $0.hasPrefix("scan") && $0.hasSuffix(".png") }, "\(innerNames)")
    }

    @Test("winmail.dat (TNEF) is expanded: its text joins the message, the file inside it is staged, no .dat is left")
    func winmail() throws {
        let (d, _) = Self.decode(MailFixtureBytes.withWinmail())
        defer { Self.cleanUp(d) }
        #expect(d.text.contains("See winmail.dat.") && d.text.contains("TNB-7310"), "\(d.text)")
        let names = Self.names(d)
        #expect(names.count == 1 && names[0].hasPrefix("advice") && names[0].hasSuffix(".txt"), "\(names)")
        #expect(!names.contains { $0.hasSuffix(".dat") })
        let text = try String(decoding: Data(contentsOf: try #require(d.attachments.first)), as: UTF8.self)
        #expect(text == "Remittance advice RA-6652 Thornbury")
        // The reader itself.
        let m = try #require(TNEFReader.read(MailFixtureBytes.tnef(subject: "S", body: "B", files: [("a.txt", Data("x".utf8))])))
        #expect(m.subject == "S" && m.body == "B" && m.attachments.count == 1 && m.attachments[0].name == "a.txt" && m.attachments[0].data == Data("x".utf8))
        #expect(TNEFReader.read(Data("not tnef".utf8)) == nil)
    }

    @Test("A uuencoded file inside the text is staged and taken out of the body")
    func uuencoded() throws {
        let (d, _) = Self.decode(MailFixtureBytes.withUuencode())
        defer { Self.cleanUp(d) }
        #expect(!d.text.contains("begin 644") && d.text.contains("the note follows") && d.text.contains("Regards"), "\(d.text)")
        let names = Self.names(d)
        #expect(names.count == 1 && names[0].hasPrefix("note") && names[0].hasSuffix(".txt"), "\(names)")
        #expect(try String(decoding: Data(contentsOf: try #require(d.attachments.first)), as: UTF8.self) == "Uuencoded note UUE-2208")
        // Round trip of the encoder used by the fixture, on bytes of every length mod 3.
        for n in 0..<7 {
            let bytes = Data((0..<n).map { UInt8($0 * 37 % 251) })
            let found = UUEncodedFiles.extract(MailFixtureBytes.uuencode("f.bin", bytes))
            if n == 0 { #expect(found == nil) } else { #expect(found?.files.first?.data == bytes, "\(n) bytes") }
        }
    }

    @Test("RFC 2231 and RFC 2047 file names are decoded (Japanese and German names arrive as written)")
    func encodedNames() throws {
        let (d, _) = Self.decode(MailFixtureBytes.withEncodedNames())
        defer { Self.cleanUp(d) }
        let names = Self.names(d)
        #expect(names.count == 2 && names.contains { $0.hasPrefix("請求書") } && names.contains { $0.hasPrefix("Überweisung") }, "\(names)")
        #expect(MailHeaderParameter.value("attachment; filename*0*=UTF-8''%E8%AB%8B; filename*1*=%E6%B1%82.txt", "filename") == "請求.txt")
        #expect(MailHeaderParameter.value("attachment; filename=\"plain name.pdf\"", "filename") == "plain name.pdf")
        #expect(MailHeaderParameter.value("text/plain; charset=utf-8", "filename") == nil)
    }

    @Test("S/MIME signed: the signed content is read (text and file), the message says it was signed (this fixture carries no signer, so its verdict is unverifiable; checked signatures: SMIMEPortableTests)")
    func signed() async throws {
        let eml = MailFixtureBytes.signedMessage(text: "Signed body SGN-1180", file: ("terms.txt", "text/plain", Data("Terms TRM-4402".utf8)))
        let (d, _) = Self.decode(eml)
        defer { Self.cleanUp(d) }
        #expect(d.signed && !d.encrypted && d.notRead.isEmpty)
        #expect(d.text.contains("SGN-1180"), "\(d.text)")
        #expect(Self.names(d).contains { $0.hasPrefix("terms") && $0.hasSuffix(".txt") }, "\(Self.names(d))")
        let doc = try await EmailStructuralParser().parse(data: eml, filename: "s.eml", type: .eml, logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.extractionStatus == .complete)
        #expect(doc.warnings.contains { $0.code == "eml.signed" && $0.severity == .info })
        #expect(doc.blocks.contains { $0.kind == .emailBody && $0.rawText.contains("SGN-1180") })
        if case .signed(let content) = CMSContent.read(MailFixtureBytes.cmsSigned(Data("abc".utf8))) { #expect(content == Data("abc".utf8)) } else { Issue.record("not signed") }
    }

    @Test("S/MIME encrypted: said plainly as an encrypted e-mail — a not-read attachment with the reason, the message partial — never an empty message")
    func encrypted() async throws {
        let eml = MailFixtureBytes.encryptedMessage()
        let (d, _) = Self.decode(eml)
        #expect(d.encrypted && d.attachments.isEmpty)
        #expect(d.notRead == [EmailLoader.NotReadAttachment(name: "smime.p7m", reason: EmailLoader.notReadEncrypted)])
        #expect(CMSContent.read(MailFixtureBytes.cmsEnveloped()) == .encrypted)
        let doc = try await EmailStructuralParser().parse(data: eml, filename: "e.eml", type: .eml, logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.extractionStatus == .partial)
        #expect(doc.warnings.contains { $0.code == EmailStructuralParser.encryptedCode && $0.message.contains("Encrypted e-mail") })
        let block = try #require(doc.blocks.first { $0.kind == .attachment })
        #expect(block.rawText == "smime.p7m")
        #expect(block.attributes[OfficeEmbeddedImages.examinationKey] == AnyCodable(.string(OfficeEmbeddedImages.unexamined)))
        #expect(block.attributes[MSGStructuralParser.notReadReasonKey] == AnyCodable(.string(EmailLoader.notReadEncrypted)))
    }

    @Test("An iCalendar invitation is staged as .ics and routed to the text reader; Apple Mail's exported Name.mbox/mbox is a mailbox")
    func inviteAndRouting() throws {
        let (d, _) = Self.decode(MailFixtureBytes.withInvite())
        defer { Self.cleanUp(d) }
        let ics = try #require(d.attachments.first { $0.pathExtension == "ics" })
        #expect(SourceType.detect(from: ics) == .txt)
        #expect(try String(decoding: Data(contentsOf: ics), as: UTF8.self).contains("INV-3390"))
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/tmp/x/Inbox.mbox/mbox")) == .mbox)
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/tmp/x/Inbox.mbox/table_of_contents")) != .mbox)
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/tmp/x/notes/mbox")) != .mbox)
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/tmp/card.vcf")) == .txt)
        #expect(SourceType.attachableExtensions.contains("ics"))
    }

    @Test("A message whose whole body is one file (Content-Type: application/pdf at the top) stages the file instead of giving its base64 as text")
    func singlePartFile() throws {
        let eml = MailFixtureBytes.single(["Subject: Just the file"], contentType: "application/pdf; name=\"only.pdf\"", encoding: "base64",
                                          body: MailFixtureBytes.base64Lines(MailFixtureBytes.pdf("Only PDF ONL-9090")))
        let (d, _) = Self.decode(eml)
        defer { Self.cleanUp(d) }
        #expect(d.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(d.text)")
        let names = Self.names(d)
        #expect(names.count == 1 && names[0].hasPrefix("only") && names[0].hasSuffix(".pdf"), "\(names)")
        #expect(try Data(contentsOf: try #require(d.attachments.first)).starts(with: Data("%PDF".utf8)))
    }

    @Test("Over the per-message limit, an attachment is recorded as not read with the reason, never dropped silently")
    func limit() throws {
        let parts = (0...EmailLoader.maxAttachments).map { MailFixtureBytes.filePart("f\($0).bin", type: "application/octet-stream", Data([UInt8($0 & 0xFF)])) }
        let (d, _) = Self.decode(MailFixtureBytes.multipart(parts: [MailFixtureBytes.textPart("many")] + parts))
        defer { Self.cleanUp(d) }
        #expect(d.attachments.count == EmailLoader.maxAttachments)
        #expect(d.notRead.count == 1 && d.notRead[0].reason == EmailLoader.notReadLimit && d.notRead[0].name == "f\(EmailLoader.maxAttachments).bin")
    }

    @Test("A text-only decode (no staging) writes nothing and lists nothing as not read")
    func textOnly() {
        let (d, _) = Self.decode(MailFixtureBytes.forwarded(), stage: false)
        #expect(d.attachments.isEmpty && d.notRead.isEmpty && d.text.contains("Forwarding the documents"))
    }

    @Test("End to end: the forwarded message's text, its PDF, its scan (read by recognition, offered for review) and the ZIP's note are all in the ledger and found by search")
    func forwardedMessageIngested() async throws {
        let r = try await FormatCorpusTests.rig(ocr: FixedLinesOCR(["Scan says SCN-7731 Penhallow"]))
        defer { try? FileManager.default.removeItem(at: r.dir) }
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        let url = input.appendingPathComponent("forwarded.eml")
        try MailFixtureBytes.forwarded().write(to: url)
        let coordinator = r.coordinator
        _ = try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        let root = try #require(try await r.db.query("SELECT id FROM source_versions WHERE filename = ? LIMIT 1;", [.text("forwarded.eml")]).first?.uuid(0))
        func children(of parent: UUID) async throws -> [(UUID, String)] {
            try await r.db.query("""
                SELECT r.child_source_version_id, sv.filename FROM source_version_relations r
                  JOIN source_versions sv ON upper(sv.id) = upper(r.child_source_version_id)
                 WHERE r.parent_source_version_id = ? ORDER BY sv.filename;
                """, [.uuid(parent)]).compactMap { row in row.uuid(0).map { ($0, row.string(1) ?? "") } }
        }
        let level1 = try await children(of: root)
        #expect(level1.count == 3, "\(level1.map(\.1))")
        let eml = try #require(level1.first { $0.1.hasSuffix(".eml") })
        let level2 = try await children(of: eml.0)
        #expect(level2.map(\.1).contains { $0.hasPrefix("receipt") } && level2.map(\.1).contains { $0.hasPrefix("scan") }, "\(level2.map(\.1))")
        let chunks = ChunksRepository(database: r.db)
        for key in ["Forwarding the documents", "PEN-9981", "PDF-4471", "ZIP-5520", "SCN-7731"] {
            let hits = try await chunks.searchFTSPhrase(key, limit: 3)
            #expect(!hits.isEmpty, "\(key) found by search")
        }
        // The scan inside the forwarded message is offered to a person like any scan.
        let record = try #require(try await r.cases.fetch(caseID: r.caseID))
        let scope = try await CaseRetrievalScopeResolver(evidence: EvidenceStore(database: r.db)).scope(for: record).authorizedSourceVersionIDs
        let model = ScanReadingReviewModel(caseID: r.caseID, actor: "Ada", database: r.db, scope: { _ in scope })
        await model.load()
        #expect(model.rows.contains { $0.documentName.hasPrefix("scan") }, "\(model.rows.map(\.documentName))")
        // The import receipt: fully read, nothing encrypted.
        let reading = try #require(await ImportReceiptLoader(database: r.db).versionReading(root))
        #expect(reading.encryptedMessages == 0 && reading.attachmentsNotRead == 0, "\(reading)")
    }

    @Test("Subject-case run (2026-12-23): the AI's case reading is told which e-mail an attachment came from and its original name; an e-mail lists its attachments — in the header only, never the text")
    func attachmentProvenanceInTheReading() async throws {
        #expect(AppState.originalAttachmentName("riverside-totals-7559e5bc.xlsx") == "riverside-totals.xlsx")
        #expect(AppState.originalAttachmentName("VC880_master_formulation_rev7-0a1b2c3d.xlsx") == "VC880_master_formulation_rev7.xlsx")
        #expect(AppState.originalAttachmentName("plan-final.pdf") == "plan-final.pdf")
        let r = try await FormatCorpusTests.rig(ocr: FixedLinesOCR(["Scan says SCN-7731 Penhallow"]))
        defer { try? FileManager.default.removeItem(at: r.dir) }
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        let url = input.appendingPathComponent("forwarded.eml")
        try MailFixtureBytes.forwarded().write(to: url)
        let coordinator = r.coordinator
        _ = try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        let versions = Set(try await r.db.query("SELECT id FROM source_versions;").compactMap { $0.uuid(0) })
        let docs = try await AppState.caseReadableDocuments(caseID: nil, versions: versions, objects: KnowledgeObjectRepository(database: r.db),
                                                           resolver: nil, review: nil)
        let receipt = try #require(docs.first { ($0.fileName ?? "").hasPrefix("receipt") }, "\(docs.map(\.fileName))")
        let note = try #require(receipt.provenance)
        #expect(note.hasPrefix("attached to the e-mail") && note.contains(".eml") && note.contains("as “receipt"), "\(note)")
        #expect(!note.contains(receipt.fileName ?? "-") || receipt.fileName == AppState.originalAttachmentName(receipt.fileName ?? ""), "the original name, not the staged one")
        // The forwarded (inner) e-mail lists the receipt among its attachments; the outer one lists the inner e-mail.
        #expect(docs.contains { ($0.provenance ?? "").contains("this e-mail's attachments") && ($0.provenance ?? "").contains("“receipt") },
                "\(docs.map(\.provenance))")
        #expect(docs.contains { ($0.provenance ?? "").contains("this e-mail's attachments") && ($0.provenance ?? "").contains(".eml”") })
        // The e-mail's own text names its attachments, as the message does (quotable evidence, the content tag taken off).
        #expect(EmailLoader.attachmentNamesLine([URL(fileURLWithPath: "/s/VC880_master_formulation_rev7-0a1b2c3d.xlsx"),
                                                 URL(fileURLWithPath: "/s/scan-11223344.pdf")])
                == ["Attachments: VC880_master_formulation_rev7.xlsx, scan.pdf"])
        #expect(EmailLoader.attachmentNamesLine([]).isEmpty)
        #expect(docs.contains { d in
            d.text.range(of: #"Attachments: [^\n]*receipt"#, options: .regularExpression) != nil
                && d.text.range(of: #"Attachments: [^\n]*receipt-[0-9a-f]{8}"#, options: .regularExpression) == nil
        }, "\(docs.map { $0.text.prefix(300) })")
        let prefix = CaseReader.prefix(docs).joined(separator: "\n")
        #expect(prefix.contains("read by the app, not part of the text"))
        #expect(!receipt.text.contains("attached to the e-mail"), "the evidence text is unchanged")
    }

    @Test("End to end: an encrypted e-mail is kept and its receipt says the content cannot be read without the recipient's key")
    func encryptedIngested() async throws {
        let r = try await FormatCorpusTests.rig()
        defer { try? FileManager.default.removeItem(at: r.dir) }
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        let url = input.appendingPathComponent("secret.eml")
        try MailFixtureBytes.encryptedMessage().write(to: url)
        let coordinator = r.coordinator
        _ = try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        let root = try #require(try await r.db.query("SELECT id FROM source_versions WHERE filename = ? LIMIT 1;", [.text("secret.eml")]).first?.uuid(0))
        let reading = try #require(await ImportReceiptLoader(database: r.db).versionReading(root))
        #expect(reading.encryptedMessages == 1 && reading.attachmentsNotRead == 0, "\(reading)")
        #expect(reading.partsNotReadLine?.contains("Encrypted e-mail") == true, "\(reading.partsNotReadLine ?? "nil")")
        let children = try await r.db.query("SELECT COUNT(*) FROM source_version_relations WHERE parent_source_version_id = ?;", [.uuid(root)]).first?.int(0)
        #expect(children == 0, "nothing staged from an encrypted body")
    }
}
#endif
