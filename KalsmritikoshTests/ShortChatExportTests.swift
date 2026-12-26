//
//  ShortChatExportTests.swift
//  KalsmritikoshTests
//
//  Format coverage D10 (2026-12-21): a WhatsApp / Signal / Slack export with fewer than three messages failed entirely
//  ("reading failed — no text could be read"), loose or inside a ZIP. A file whose NAME says chat export now needs one
//  matching line; a chat export whose lines match no shape is read as plain text (partial, with the reason), never
//  unreadable. Other names keep the floor of three, so ordinary notes are still not claimed.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Short chat exports read (format coverage D10)")
struct ShortChatExportTests {

    private static let corpus = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/FormatCorpus", isDirectory: true)

    private func parse(_ data: Data, _ filename: String) async throws -> ParsedDocument {
        try await DiscussionStructuralParser().parse(data: data, filename: filename, type: .chatExport,
                                                     logicalSourceID: UUID(), sourceVersionID: UUID())
    }

    private func messages(_ doc: ParsedDocument) -> [String] {
        doc.blocks.filter { $0.kind == .discussionMessage }.map(\.rawText)
    }

    private func temp(_ data: Data, name: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("D10-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    @Test("A two-message iPhone _chat.txt is read as two messages")
    func twoMessageChatIsRead() async throws {
        let data = try Data(contentsOf: Self.corpus.appendingPathComponent("_chat.txt"))
        let doc = try await parse(data, "_chat.txt")
        #expect(doc.extractionStatus == .complete)
        #expect(messages(doc).count == 2)
        #expect(messages(doc).contains { $0.contains("BR-7729") })
        #expect(doc.detectedType == .chatExport)
    }

    @Test("One message is enough when the name says WhatsApp")
    func oneMessageNamedExport() async throws {
        let text = "14/03/2026, 10:02 - Ravi Menon: Payment done for case IN-4417\n"
        let doc = try await parse(Data(text.utf8), "WhatsApp Chat - Ravi Menon.txt")
        #expect(messages(doc).count == 1)
        #expect(TextChatExportMapper.isNamedChatExport("WhatsApp Chat - Ravi Menon.txt"))
        #expect(TextChatExportMapper.isNamedChatExport("_chat.txt"))
        #expect(!TextChatExportMapper.isNamedChatExport("notes.txt"))
    }

    @Test("Other names keep the floor of three: one stamped line in notes.txt is not a chat")
    func otherNamesKeepTheFloor() {
        let data = Data("14/03/2026, 10:02 - Ravi Menon: hello\njust notes\n".utf8)
        #expect(!TextChatExportMapper().claims(filename: "notes.txt", sample: data))
        #expect(TextChatExportMapper().claims(filename: "_chat.txt", sample: data))
    }

    @Test("A chat export with no recognisable line is read as plain text (partial, reason given), not corrupt")
    func unrecognisedChatFallsBackToPlainText() async throws {
        let text = "Exported conversation\nRavi: payment for IN-4417 done\nSunita: received, thanks\n"
        let doc = try await parse(Data(text.utf8), "_chat.txt")
        #expect(doc.extractionStatus == .partial)
        #expect(doc.detectedType == .chatExport)
        #expect(doc.reconstructedText.contains("IN-4417"))
        #expect(doc.warnings.contains { $0.code == "chatexport.read_as_plain_text" })
    }

    @Test("The loader reads an unrecognised chat export as plain text instead of throwing unreadable")
    func loaderFallsBackToPlainText() async throws {
        let url = try temp(Data("Exported conversation\nRavi: payment for IN-4417 done\n".utf8), name: "_chat.txt")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let objects = try await DiscussionExportLoader(supportedTypes: [.chatExport]).ingestMany(fileAt: url, type: .chatExport)
        #expect(objects.count == 1)
        #expect(objects.first?.content.contains("IN-4417") == true)
        #expect(objects.first?.metadata["readAsPlainText"] == AnyCodable(.bool(true)))
    }

    @Test("The loader reads the short _chat.txt as messages")
    func loaderReadsShortChat() async throws {
        let data = try Data(contentsOf: Self.corpus.appendingPathComponent("_chat.txt"))
        let url = try temp(data, name: "_chat.txt")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let objects = try await DiscussionExportLoader(supportedTypes: [.chatExport]).ingestMany(fileAt: url, type: .chatExport)
        #expect(objects.first?.content.contains("BR-7729") == true)
        #expect(objects.first?.metadata["readAsPlainText"] == nil)
    }

    @Test("A non-chat discussion export with no mapper is still named as unsupported (unchanged)")
    func discussionExportUnchanged() async throws {
        let doc = try await DiscussionStructuralParser().parse(
            data: Data("id,text\n1,hello\n".utf8), filename: "messages.csv", type: .discussionExport,
            logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.extractionStatus == .corrupt)
    }

    @Test("Inside a ZIP: the _chat.txt member is typed a chat export by name and its two messages are read")
    func zipWrappedShortChat() async throws {
        let zip = try ZIPReader(url: Self.corpus.appendingPathComponent("BR-WhatsApp-export.zip"))
        let member = try #require(try zip.entries().first { ($0.name as NSString).lastPathComponent == "_chat.txt" })
        #expect(SourceType.detectPathPattern(from: URL(fileURLWithPath: "/x/" + member.name)) == .chatExport)
        let data = try zip.read(member.name)
        let doc = try await parse(data, (member.name as NSString).lastPathComponent)
        #expect(messages(doc).count == 2)
        #expect(doc.extractionStatus == .complete)
    }
}
