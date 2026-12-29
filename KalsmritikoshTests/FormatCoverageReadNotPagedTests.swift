//
//  FormatCoverageReadNotPagedTests.swift
//  KalsmritikoshTests
//
//  Format coverage D6 (2026-12-21): the import receipt said "unreadable — no text was read" and the page disclosure
//  "<file> was not read (notStarted). Its contents are unknown" for files that WERE read — ZIP/7z archives whose every
//  member was read, a legacy .ppt, a .jsonl file, recordings. A version with no evidence blocks but stored text is now
//  "read, not paged"; an archive is judged by the files inside it (n read / n not read / n password-protected).
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Format coverage D6 — files that were read are never called unreadable; archives summarise their files", .serialized)
struct FormatCoverageReadNotPagedTests {

    static func entry(_ name: String) throws -> FormatCorpusEntry {
        try #require(FormatCorpus.entries.first { $0.file == name }, "\(name) is in the corpus manifest")
    }

    @Test("Read without pages: fully read on the receipt, no 'was not read' disclosure",
          .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"),
          arguments: ["US-legacy.ppt", "US-events.jsonl", "BR-WhatsApp-export.zip", "MIX-nested.zip", "JP-archive.7z"])
    func readNotPaged(_ name: String) async throws {
        let row = try await FormatCorpusTests.measure(try Self.entry(name), timeout: 300)
        #expect(row.chunks > 0, "\(name) was read")
        #expect(row.receiptOutcome == ImportItemOutcome.fullyRead.rawValue, "\(name): \(row.receiptOutcome ?? "nil") \(row.receiptReason ?? "")")
        #expect(row.readingLimit == nil, "\(name): \(row.readingLimit ?? "")")
        #expect(row.disclosure?.contains("was not read") != true, "\(name): \(row.disclosure ?? "")")
        // Case list vs receipt (2026-12-21): the case list agrees with the receipt.
        #expect(row.intakeStage == "Read", "\(name): the case list says \(row.intakeStage ?? "nil")")
    }

    @Test("A recording with a transcript is not 'unreadable'",
          .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func recording() async throws {
        let row = try await FormatCorpusTests.measure(try Self.entry("US-voice.m4a"), timeout: 300)
        try #require(row.chunks > 0, "the recording's transcript is stored (transcription on this Mac)")
        #expect(row.receiptOutcome != ImportItemOutcome.unreadable.rawValue, "\(row.receiptOutcome ?? "nil") \(row.receiptReason ?? "")")
        #expect(row.disclosure?.contains("was not read") != true, "\(row.disclosure ?? "")")
    }

    @Test("A ZIP with a password-protected member: the receipt names it and asks for review",
          .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func protectedMember() async throws {
        let row = try await FormatCorpusTests.measure(try Self.entry("US-encrypted-member.zip"), timeout: 300)
        #expect(row.receiptOutcome == ImportItemOutcome.needsReview.rawValue, "\(row.receiptOutcome ?? "nil")")
        #expect(row.receiptReason?.hasPrefix("1 file inside is password-protected: secret.txt") == true, "\(row.receiptReason ?? "nil")")
        // The case list keeps it partly read, naming the file.
        #expect(row.intakeStage?.hasPrefix("Partly read — 1 file inside is password-protected: secret.txt") == true, "\(row.intakeStage ?? "nil")")
    }

    @Test("Classification: an archive is judged by its files; a version read without pages is fully read")
    func classify() {
        let line = IntakeBatchLine(path: "/in/a.zip", state: "done", outcome: .received, channel: nil, sourceVersionID: UUID(), intakeOutcome: nil, error: nil)
        var r = ImportVersionReading(objects: 4)
        r.members = ContainerReadingSummary(read: 3)
        #expect(ImportReceipt.classify(line, reading: r, active: false).outcome == .fullyRead)
        r.members = ContainerReadingSummary(read: 2, notRead: ["b.bin"], protected: ["secret.txt"])
        let item = ImportReceipt.classify(line, reading: r, active: false)
        #expect(item.outcome == .needsReview)
        #expect(item.reason == "1 file inside is password-protected: secret.txt; 1 file inside was not read: b.bin")
        // Not an archive and not read at all: still unreadable.
        #expect(ImportReceipt.classify(line, reading: ImportVersionReading(notRead: true), active: false).outcome == .unreadable)
        #expect(ContainerReadingSummary(read: 3).line == "all 3 files inside were read")
        #expect(ContainerReadingSummary(protected: ["a", "b"]).line == "2 files inside are password-protected: a, b")
    }
}
#endif
