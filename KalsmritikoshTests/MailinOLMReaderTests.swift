//
//  MailinOLMReaderTests.swift
//  KalsmritikoshTests
//
//  E-mail and attachments (owner 2026-12-21: mailin's tested code, all of it) — Outlook for Mac archives (.olm) read
//  through mailin's OLM reader (Ingestion/Archives/OLMReader.swift + ZIPArchiveReader.swift).
//
//  The real file is mailin's native fixture `native-outlook.olm` (Fixtures/Mail; written by Microsoft Outlook for Mac
//  16.112.4 on 2026-10-03, synthetic content, example.test addresses — sha256 a179b91e…de602), checked against mailin's
//  cross-format answer key (oracles/native_cross_format.json): one mail message — subject "OfficeIMO validation —
//  Zażółć 日本語", from synthetic@example.test to recipient@example.test, Message-ID
//  0E6A6136-1050-4252-91CC-3280DB8783C4@example.test — with an inline picture pixel.png (68 bytes, cid
//  synthetic-pixel) and a file zażółć.txt (42 bytes), each matched by SHA-256; and contacts and calendar records that
//  are not mail.
//

import Foundation
import CryptoKit
import Testing
@testable import Kalsmritikosh

@Suite("Outlook for Mac (.olm): mailin's OLM reader")
struct MailinOLMReaderTests {

    static let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/Mail/native-outlook.olm")

    static let subject = "OfficeIMO validation — Zażółć 日本語"
    static let messageID = "0E6A6136-1050-4252-91CC-3280DB8783C4@example.test"
    static let pixelSHA = "a31bc9e0d54f843f4a3c088c88f7542e3ca553a0d9f2ec5956bb1e3ae23621d5"
    static let textSHA = "3d5b3a5d3cbfe3b002f15d1b73331b9ab4f528831c9631cc09e41e032d8ceb2f"

    static func attachments(_ ko: KnowledgeObject) -> [URL] {
        guard case .string(let json)? = ko.metadata[EmailLoader.attachmentURLsMetaKey]?.value else { return [] }
        return EmailLoader.decodeAttachmentURLs(from: json)
    }

    static func sha(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }

    @Test("The reader: one message rebuilt with the answer key's fields; contacts and calendar counted out")
    func reader() throws {
        var messages: [OLMParser.Rebuilt] = []
        let outcome = try OLMParser.read(fileURL: Self.fixture) { messages.append($0) }
        #expect(outcome.parsed == 1 && outcome.failed == 0 && messages.count == 1)
        #expect(outcome.categories["olm_attachment_bytes_missing"] == nil)
        #expect((outcome.categories["olm_contacts_not_imported"] ?? 0) > 0, "\(outcome.categories)")
        #expect((outcome.categories["olm_calendar_not_imported"] ?? 0) > 0, "\(outcome.categories)")
        let m = try #require(messages.first)
        #expect(m.folder == "OfficeIMO native Outlook validation PST/OfficeIMO Mail")
        #expect(m.rfc822.contains("Message-ID: <\(Self.messageID)>"))
        #expect(m.rfc822.contains("X-Kalsmritikosh-Reconstructed: rebuilt from an Outlook for Mac (OLM) record"))
        #expect(m.rfc822.contains("X-Kalsmritikosh-Folder: OfficeIMO native Outlook validation PST/OfficeIMO Mail"))
    }

    @Test("Through EmailLoader: one .olm message object with the subject, sender, body and both attachments (by SHA-256)")
    func loader() async throws {
        let kos = try await EmailLoader().ingestMany(fileAt: Self.fixture, type: .olm)
        try #require(kos.count == 1)
        let ko = kos[0]
        defer {
            for u in Self.attachments(ko) { try? FileManager.default.removeItem(at: u.deletingLastPathComponent()) }
        }
        #expect(ko.sourceType == .olm)
        #expect(ko.metadata["messageIndex"] == AnyCodable(.int(0)))
        #expect(ko.metadata["loader"] == AnyCodable(.string("olm-per-message")))
        #expect(ko.metadata["folderPath"] == AnyCodable(.string("OfficeIMO native Outlook validation PST/OfficeIMO Mail")))
        #expect(ko.content.contains(Self.subject), "\(ko.content.prefix(400))")
        #expect(ko.content.contains("synthetic@example.test"))
        #expect(ko.content.contains("recipient@example.test"))
        #expect(ko.content.contains("Offline synthetic message"))
        let files = Self.attachments(ko)
        let hashes = Set(try files.map { Self.sha(try Data(contentsOf: $0)) })
        #expect(hashes == [Self.pixelSHA, Self.textSHA], "\(files.map(\.lastPathComponent))")
        #expect(files.contains { $0.lastPathComponent.hasPrefix("zażółć") || $0.lastPathComponent.precomposedStringWithCanonicalMapping.hasPrefix("zażółć") },
                "\(files.map(\.lastPathComponent))")
        // The streamed path emits the same messages.
        var streamed: [KnowledgeObject] = []
        try await EmailLoader().streamRecords(fileAt: Self.fixture, type: .olm, budget: StreamBatchBudget(maxObjects: 2, maxContentBytes: 1 << 20)) { streamed += $0 }
        defer {
            for k in streamed { for u in Self.attachments(k) { try? FileManager.default.removeItem(at: u.deletingLastPathComponent()) } }
        }
        #expect(streamed.map(\.content) == kos.map(\.content))
    }

    @Test("The structural parser: typed blocks for the message (messageIndex 0), its two attachments, non-mail said")
    func structural() async throws {
        let data = try Data(contentsOf: Self.fixture)
        let doc = try await OLMStructuralParser().parse(data: data, filename: "native-outlook.olm", type: .olm,
                                                         logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.detectedType == .olm)
        #expect(doc.extractionStatus == .complete, "\(doc.warnings)")
        #expect(doc.metadata["messageCount"] == AnyCodable(.int(1)))
        #expect(doc.blocks.contains { $0.kind == .emailHeader && $0.rawText == Self.subject })
        #expect(doc.blocks.contains { $0.kind == .emailBody && $0.rawText.contains("Offline synthetic message") })
        #expect(doc.blocks.filter { $0.kind == .attachment }.count == 2)
        #expect(doc.blocks.allSatisfy { $0.attributes["messageIndex"] == AnyCodable(.int(0)) })
        #expect(doc.warnings.contains { $0.code == "olm.not_mail" && $0.message.contains("contact") && $0.message.contains("calendar") })
        for block in doc.blocks where block.kind == .attachment {
            if case .string(let path)? = block.attributes["path"]?.value { try? FileManager.default.removeItem(at: URL(fileURLWithPath: path).deletingLastPathComponent()) }
        }
    }

    @Test(".olm is detected as an Outlook for Mac archive (never expanded as a ZIP) and offered for import")
    func routing() {
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/x/Archive.olm")) == .olm)
        #expect(SourceType.zipSubtype(forDeclaredExtension: "OLM") == .olm)
        #expect(SourceType.olm.category == .email)
        #expect(SourceType.attachableExtensions.contains("olm"))
        #expect(OLMParser.isOLM(data: (try? Data(contentsOf: Self.fixture)) ?? Data()))
    }

    @Test("Not an OLM: corrupt with a named warning, never an empty success; a ZIP with no messages is empty and said")
    func notAnOLM() async throws {
        let junk = try await OLMStructuralParser().parse(data: Data("not a zip at all".utf8), filename: "x.olm", type: .olm,
                                                          logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(junk.extractionStatus == .corrupt && junk.warnings.contains { $0.code == "olm.unreadable" })
        var z = ZIPArchiveWriter()
        z.addFile(path: "readme.txt", text: "hello")
        let empty = try await OLMStructuralParser().parse(data: z.build(), filename: "y.olm", type: .olm,
                                                           logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(empty.extractionStatus == .empty && empty.warnings.contains { $0.code == "olm.empty" })
    }
}
