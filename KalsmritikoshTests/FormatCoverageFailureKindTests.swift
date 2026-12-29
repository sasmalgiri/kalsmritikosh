//
//  FormatCoverageFailureKindTests.swift
//  KalsmritikoshTests
//
//  Format coverage D5 (2026-12-21): a password-protected Office file, a damaged or random file, an empty file and an
//  unknown type all said "no text could be read" with "Read again" (and "Read with AI…" for the password PDF). The
//  reader's failure is now classified at ingest (ParserFailureKind): the case list reaches "Needs a password" / "Damaged"
//  / "Unsupported file type", the reason says which, and Needs attention offers what can help — the password prompt, a
//  copy request — instead of reading again.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Format coverage D5 — password, damaged, empty and unsupported files are told apart", .serialized)
struct FormatCoverageFailureKindTests {

    static func entry(_ name: String) throws -> FormatCorpusEntry {
        try #require(FormatCorpus.entries.first { $0.file == name }, "\(name) is in the corpus manifest")
    }

    @Test("The bytes decide the kind: Office envelope, random bytes, zero bytes, unknown type, a PDF password")
    func classify() throws {
        func kind(_ name: String, _ type: SourceType, error: any Error = IngestorError.parseFailure(URL(fileURLWithPath: "/x"), reason: "notAZIP")) -> ParserFailureKind? {
            let url = FormatCorpus.folder.appendingPathComponent(name)
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value
            return ParserFailureKind.classify(error: error, type: type, sizeBytes: size, snapshotURL: url)
        }
        #expect(kind("US-password.docx", .docx) == .protectedCannotOpen)
        #expect(kind("BR-password.xlsx", .xlsx) == .protectedCannotOpen)
        #expect(kind("BR-garbage.xlsx", .xlsx) == .damaged)
        #expect(kind("DE-truncated.docx", .docx) == .damaged)
        #expect(kind("EMPTY-zero.docx", .docx) == .empty)
        #expect(kind("EMPTY-zero.pdf", .pdf, error: IngestorError.unreadable(URL(fileURLWithPath: "/x.pdf"), underlying: nil)) == .empty)
        #expect(kind("MIX-unknown.xyz", .unknown, error: IngestorError.unreadable(URL(fileURLWithPath: "/x.xyz"), underlying: nil)) == .unsupported)
        #expect(kind("US-password.pdf", .pdf, error: UniversalParserError.loaderFailure(pluginID: "format.pdf", detail: "passwordProtected(file:///x.pdf)")) == .passwordNeeded)
        #expect(kind("US-truncated.pdf", .pdf, error: UniversalParserError.loaderFailure(pluginID: "format.pdf", detail: "unreadable(file:///x.pdf, underlying: nil)")) == .damaged)
        // A time limit or an ordinary reader failure is not a property of the file: "Read again" may help.
        #expect(kind("US-native.pdf", .pdf, error: UniversalParserError.loaderFailure(pluginID: "format.pdf", detail: "empty(no text layer)")) == nil)
        for k in ParserFailureKind.allCases { #expect(ParserFailureKind.fromDetail(k.detail(raw: "x")) == k) }
    }

    @Test("Reasons and remedies: Read again and Read with AI only where they can help")
    func remedies() {
        typealias R = UnreadSourceReason
        let pdfPassword = ParserFailureKind.passwordNeeded.detail(raw: "loaderFailure(passwordProtected(x.pdf))")
        #expect(R.failureReason(stage: "parser", detail: pdfPassword) == "reading failed (it needs a password)")
        #expect(R.remedies(stage: "parser", detail: pdfPassword, fileExtension: "pdf", hasVersion: true) == [.enterPassword, .requestCopy])
        let office = ParserFailureKind.protectedCannotOpen.detail(raw: "notAZIP")
        #expect(R.failureReason(stage: "parser", detail: office) == "reading failed (it is password-protected in a way this app cannot open)")
        #expect(R.remedies(stage: "parser", detail: office, fileExtension: "docx", hasVersion: true) == [.requestCopy])
        #expect(R.failureReason(stage: "parser", detail: ParserFailureKind.empty.detail(raw: "notAZIP")) == "reading failed (the file is empty)")
        #expect(R.remedies(stage: "parser", detail: ParserFailureKind.damaged.detail(raw: "unreadable(x.pdf)"), fileExtension: "pdf", hasVersion: true) == [.requestCopy])
        #expect(R.failureReason(stage: "parser", detail: ParserFailureKind.unsupported.detail(raw: "x")) == "reading failed (this kind of file is not supported)")
        // Older attempts (recorded before the kind): the words of the raw error still decide.
        #expect(R.failureReason(stage: "parser", detail: "loaderFailure(pluginID: \"format.docx\", detail: \"notAZIP\")") == "reading failed (the file is damaged)")
        #expect(R.failureReason(stage: "parser", detail: "loaderFailure(pluginID: \"system.generic-text-fallback\", detail: \"unreadable(x)\")") == "reading failed (this kind of file is not supported)")
        // An ordinary failure on a scan keeps Read again and Read with AI.
        #expect(R.remedies(stage: "parser", detail: "Vision OCR failed", fileExtension: "png", hasVersion: true) == [.readAgain, .readWithAI])
        #expect(R.remedies(stage: "parser", detail: "Vision OCR failed", fileExtension: "txt", hasVersion: true) == [.readAgain])
        // Every kind has a plain note in Needs attention.
        for k in ParserFailureKind.allCases { #expect(SourcesView.remedyNote(k) != nil) }
    }

    @Test("Through Add documents: the case list reaches the right stage and the receipt the right reason",
          arguments: [("US-password.docx", CaseIntakeStage.passwordNeeded, "it is password-protected in a way this app cannot open"),
                      ("BR-password.xlsx", .passwordNeeded, "it is password-protected in a way this app cannot open"),
                      ("US-password.pdf", .passwordNeeded, "it needs a password"),
                      ("BR-garbage.xlsx", .damaged, "the file is damaged"),
                      ("US-truncated.pdf", .damaged, "the file is damaged"),
                      ("EMPTY-zero.txt", .damaged, "the file is empty"),
                      ("EMPTY-zero.docx", .damaged, "the file is empty"),
                      ("MIX-unknown.xyz", .unsupported, "this kind of file is not supported")])
    func throughAddDocuments(_ name: String, _ stage: CaseIntakeStage, _ reason: String) async throws {
        let row = try await FormatCorpusTests.measure(try Self.entry(name), timeout: 240)
        #expect(!row.timedOut)
        #expect(row.intakeStage?.hasPrefix(stage.label) == true, "\(name): \(row.intakeStage ?? "nil")")
        #expect(row.receiptReason == reason, "\(name): \(row.receiptReason ?? "nil")")
        #expect(row.needsAttention, "\(name) is listed in Needs attention")
        #expect(row.needsAttentionReason == "reading failed (\(reason))", "\(name): \(row.needsAttentionReason ?? "nil")")
        if name == "EMPTY-zero.txt" { #expect(row.intakeStage == "Damaged — the file is empty") }
    }

    @Test("Request a copy: an evidence request in the open case that holds the damaged file")
    func copyRequest() async throws {
        let r = try await FormatCorpusTests.rig()
        defer { try? FileManager.default.removeItem(at: r.dir) }
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        let url = input.appendingPathComponent("BR-garbage.xlsx")
        try FileManager.default.copyItem(at: FormatCorpus.folder.appendingPathComponent("BR-garbage.xlsx"), to: url)
        let coordinator = r.coordinator
        _ = try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        let failure = try #require(await IngestAttemptsRepository(database: r.db).recentFailures(limit: 5).first)
        let version = try #require(failure.sourceVersionID, "the failed attempt names its version (the password sheet opens it)")
        #expect(SourcesView.remedies(failure) == [.requestCopy])
        let service = UnreadSourceCopyRequest(database: r.db)
        #expect(try await service.openCases(holding: version).map(\.id) == [r.caseID])
        let made = try await service.request(sourceVersionID: version, filename: "BR-garbage.xlsx",
                                             reason: UnreadSourceReason.failureDetail(stage: failure.stage, detail: failure.detail), actor: "Ada")
        #expect(made == [r.caseID])
        let requests = try await InvestigationAnalysisRepository(database: r.db).requests(caseID: r.caseID)
        #expect(requests.count == 1)
        #expect(requests.first?.description.contains("BR-garbage.xlsx") == true)
        #expect(requests.first?.description.contains("the file is damaged") == true)
        // A version in no open case: nothing is written.
        #expect(try await service.request(sourceVersionID: UUID(), filename: "x", reason: "y", actor: "Ada").isEmpty)
    }
    // MARK: - D5 follow-up: a file that failed before D5 is re-classified when read again

    @Test("Re-read of a file that failed before D5: text extraction goes failed → running (invalidated, with a reason) → blocked/corrupt")
    func failedBeforeD5IsReclassified() async throws {
        // The rules: a terminal state is left only by an explicit invalidation to running; the steps say so.
        let blocked = ParserFailureKind.damaged.textReadinessUpdate
        #expect(IngestCoordinator.reclassificationSteps(from: .failed, to: blocked).map(\.state) == [.running, .blocked])
        #expect(IngestCoordinator.reclassificationSteps(from: .failed, to: blocked).first?.action == .invalidate)
        #expect(IngestCoordinator.reclassificationSteps(from: .running, to: blocked) == [blocked])
        #expect(IngestCoordinator.reclassificationSteps(from: .blocked, to: blocked) == [blocked])
        #expect(IngestCoordinator.reclassificationSteps(from: .ready, to: ParserFailureKind.unsupported.textReadinessUpdate).count == 2)
        #expect(IngestCoordinator.reclassificationSteps(from: nil, to: blocked) == [blocked])

        let r = try await FormatCorpusTests.rig()
        defer { try? FileManager.default.removeItem(at: r.dir) }
        let url = r.dir.appendingPathComponent("BR-garbage.xlsx")
        try FileManager.default.copyItem(at: FormatCorpus.folder.appendingPathComponent("BR-garbage.xlsx"), to: url)
        let first = try await r.coordinator.ingest(fileAt: url, intent: .fullAvailable)
        let version = try #require(first.sourceVersionID)
        let readiness = SourceReadinessRepository(database: r.db)
        func text() async throws -> SourceReadinessDimensionRecord? {
            try await readiness.snapshot(sourceVersionID: version).dimensions.first { $0.dimension == .textExtraction }
        }
        #expect(try await text()?.state == .blocked)
        // As before D5: the generic failure.
        var snap = try await readiness.snapshot(sourceVersionID: version)
        _ = try await readiness.apply(SourceReadinessUpdatePlan(sourceVersionID: version, expectedRevision: snap.aggregateRevision,
            updates: [SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .failed, action: .fail, detail: "notAZIP")],
            producerID: "usf-002.pipeline", producerVersion: "1", occurredAt: Date()))
        #expect(try await text()?.state == .failed)
        // The classified state alone is refused from failed (the rule this follow-up honours) …
        snap = try await readiness.snapshot(sourceVersionID: version)
        await #expect(throws: SourceReadinessError.self) {
            _ = try await readiness.apply(SourceReadinessUpdatePlan(sourceVersionID: version, expectedRevision: snap.aggregateRevision,
                updates: [blocked], producerID: "test", producerVersion: "1", occurredAt: Date()))
        }
        // … and reading the file again re-classifies it through the invalidation.
        _ = try await r.coordinator.ingest(fileAt: url, intent: .fullAvailable)
        let after = try #require(try await text())
        #expect(after.state == .blocked && after.condition == .corrupt, "\(after.state) \(String(describing: after.condition))")
        let events = try await SourceReadinessLedgerInspector(database: r.db).events(sourceVersionID: version)
            .filter { $0.dimension == .textExtraction }
        #expect(events.contains { $0.action == .invalidate && $0.fromState == .failed && $0.toState == .running }, "\(events.map { "\($0.action) \(String(describing: $0.fromState))→\($0.toState)" })")
    }
}
#endif
