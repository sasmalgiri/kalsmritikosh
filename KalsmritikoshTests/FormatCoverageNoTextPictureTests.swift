//
//  FormatCoverageNoTextPictureTests.swift
//  KalsmritikoshTests
//
//  Format coverage D7 (2026-12-21): a picture with no text, a picture below the size read automatically, and a zero-byte
//  picture all showed "Being read — waiting to be read" forever; the narrow strip was called "No text detected" when it
//  had been skipped, with no "Read anyway"; the zero-byte .jpg was kept as "[image: no text recognized]".
//  Now: the reader finishing with no text is terminal ("Kept, no text read"), the skip is carried into the page outcome
//  (recognitionSkipped, belowSizeThreshold) with "Read anyway" among the repairs, and a zero-byte picture is an empty file.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
@testable import Kalsmritikosh

@MainActor
@Suite("Format coverage D7 — pictures with no text, skipped pictures and empty pictures reach a final state", .serialized)
struct FormatCoverageNoTextPictureTests {

    static func entry(_ name: String) throws -> FormatCorpusEntry {
        try #require(FormatCorpus.entries.first { $0.file == name }, "\(name) is in the corpus manifest")
    }

    @Test("A blank picture: kept, no text read — page 1 no text detected, needs review; never 'waiting'",
          .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func blankPicture() async throws {
        let row = try await FormatCorpusTests.measure(try Self.entry("US-blank-page.png"), timeout: 240)
        #expect(row.intakeStage == "Kept, no text read — kept, but no text could be read from it", "\(row.intakeStage ?? "nil")")
        #expect(row.pageOutcomes == ["p1:noTextDetected"], "\(row.pageOutcomes)")
        #expect(row.receiptOutcome == ImportItemOutcome.needsReview.rawValue)
        #expect(!row.textSample.contains("[image: no text recognized]"), "no placeholder text is stored")
        #expect(row.chunks == 0)
    }

    @Test("A picture below the size read automatically: skipped by policy, with Read anyway",
          .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func narrowStrip() async throws {
        let name = "US-narrow-strip.png"
        let hash = StructuralDigest.sha256(try Data(contentsOf: FormatCorpus.folder.appendingPathComponent(name)))
        ImageOCRForceRead.withdraw(contentHash: hash)
        let row = try await FormatCorpusTests.measure(try Self.entry(name), timeout: 240)
        #expect(row.pageOutcomes == ["p1:recognitionSkipped"], "skipped, not 'no text detected': \(row.pageOutcomes)")
        let stage = try #require(row.intakeStage)
        #expect(stage.hasPrefix("Kept, no text read — not read: the picture was skipped"), "\(stage)")
        #expect(!stage.contains("waiting"))
        // The reason the add receipt and the case overview give is repaired with Read anyway.
        let reason = try #require(row.unreadReason)
        #expect(ImportRepair.classify(reason) == .skippedByPolicy, "\(reason)")
        #expect(ImportRepair.make(name: name, reason: reason, version: UUID(), excluded: []).remedies.first == .readAnyway)
        #expect(ImportRepair.make(name: name, reason: reason, version: nil, excluded: []).remedies.contains(.readAnyway) == false)
    }

    @Test("Read anyway reads the skipped strip through the same import",
          .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func readAnyway() async throws {
        let name = "US-narrow-strip.png"
        let hash = StructuralDigest.sha256(try Data(contentsOf: FormatCorpus.folder.appendingPathComponent(name)))
        ImageOCRForceRead.request(contentHash: hash)
        defer { ImageOCRForceRead.withdraw(contentHash: hash) }
        let row = try await FormatCorpusTests.measure(try Self.entry(name), timeout: 240)
        #expect(row.pageOutcomes != ["p1:recognitionSkipped"], "\(row.pageOutcomes)")
        #expect(row.intakeStage?.contains("waiting") == false)
    }

    @Test("A zero-byte picture is an empty file, not a picture with no text",
          .enabled(if: FormatCorpus.visionReady, "Vision does not answer on this machine"))
    func zeroBytePicture() async throws {
        let row = try await FormatCorpusTests.measure(try Self.entry("EMPTY-zero.jpg"), timeout: 240)
        #expect(row.intakeStage == "Damaged — the file is empty", "\(row.intakeStage ?? "nil")")
        #expect(row.needsAttentionReason == "reading failed (the file is empty)")
        #expect(row.objects == 0, "no placeholder document is kept")
    }

    @Test("Bytes that are not a picture fail as damaged; an empty picture as empty (the loader itself)")
    func loaderRefusesNonPictures() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("d7-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let empty = dir.appendingPathComponent("zero.jpg"), junk = dir.appendingPathComponent("junk.png")
        try Data().write(to: empty)
        try Data("this is not a picture at all, just words".utf8).write(to: junk)
        let loader = ImageLoader(ocr: VisionOCR())
        await #expect { _ = try await loader.ingest(fileAt: empty, type: .jpg) } throws: { e in
            if case IngestorError.empty = e { return true }; return false
        }
        await #expect { _ = try await loader.ingest(fileAt: junk, type: .png) } throws: { e in
            if case IngestorError.unreadable = e { return true }; return false
        }
        #expect(ParserFailureKind.classify(error: UniversalParserError.loaderFailure(pluginID: "format.image", detail: "unreadable(junk.png)"),
                                           type: .png, sizeBytes: 40, snapshotURL: junk) == .damaged)
    }

    @Test("The case list: a finished no-text reading is final; a skip says Read anyway")
    func stageWords() {
        func snapshot(textDetail: String?) -> SourceReadinessSnapshot {
            let v = UUID(), at = Date()
            let dims = SourceReadinessDimension.allCases.map { d -> SourceReadinessDimensionRecord in
                let state: SourceReadinessDimensionState
                switch d {
                case .preservation, .metadataExtraction, .indexing: state = .ready
                case .textExtraction, .structuralExtraction: state = .partial
                default: state = .notStarted
                }
                return SourceReadinessDimensionRecord(sourceVersionID: v, dimension: d, state: state,
                                                      applicability: [.ocr, .transcription, .basicQuestionAnswering, .typedFieldExtraction, .analyticalReadiness].contains(d) ? .notApplicable : .required,
                                                      condition: nil, completedUnits: 0, totalUnits: d == .indexing ? 0 : 1, producerID: "t", producerVersion: "1",
                                                      basis: nil, detail: d == .textExtraction ? textDetail : nil, revision: 1, updatedAt: at)
            }
            return SourceReadinessEvaluator.evaluate(sourceVersionID: v, aggregateRevision: 1, dimensions: dims, updatedAt: at)
        }
        let blank = CaseIntakeStages.stage(snapshot: snapshot(textDetail: "page 1: no text detected"), hasLedgerText: false)
        #expect(blank.0 == .keptWithoutText && blank.1 == "kept, but no text could be read from it")
        let label = PageReadingOutcome.recognitionSkipped.label
        let skipped = CaseIntakeStages.stage(snapshot: snapshot(textDetail: "page 1: " + label.prefix(1).lowercased() + label.dropFirst()), hasLedgerText: false)
        #expect(skipped.0 == .keptWithoutText && skipped.1?.contains("Read anyway") == true)
        #expect(snapshot(textDetail: "page 1: " + label.prefix(1).lowercased() + label.dropFirst()).textRecognitionSkippedByPolicy)
        #expect(!snapshot(textDetail: "page 1: no text detected").textRecognitionSkippedByPolicy)
    }

    @Test("The case overview: a skipped picture is 'not read: … skipped', repaired with Read anyway — never 'no text could be read'")
    func overviewOffersReadAnyway() {
        func item(skipped: Bool) -> CaseCoverageItem {
            CaseCoverageItem(logicalSourceID: UUID(), sourceVersionID: UUID(), sourceType: .png, isDirectRoot: true, parentPaths: [],
                             completionState: .preservedOnly, isSearchReady: false, isEvidenceReady: false, isAnalyticallyReady: false,
                             limitations: [], blockers: [], custodyMode: "managed", preservationStatus: "preserved",
                             recognitionSkippedByPolicy: skipped)
        }
        let strip = item(skipped: true), blank = item(skipped: false)
        let manifest = PackageBTests.manifest([strip, blank])
        let readout = CaseCoverageReadout.make(manifest: manifest, scope: nil,
                                               labels: [strip.sourceVersionID: "strip.png", blank.sourceVersionID: "blank.png"], hasLedgerText: [])
        let s = readout.entries.first { $0.name == "strip.png" }
        #expect(s?.reason == CaseCoverageReadout.skippedPicture && s?.reason?.contains("no text could be read") == false)
        let repair = s.flatMap { ImportRepair.item($0, excluded: []) }
        #expect(repair?.problem == .skippedByPolicy && repair?.remedies.first == .readAnyway, "\(String(describing: repair))")
        #expect(!(repair?.remedies.contains(.retryReading) ?? true), "Retry reading would not pass the size rule")
        // A picture read with nothing found keeps its words and Retry reading.
        let b = readout.entries.first { $0.name == "blank.png" }
        #expect(b?.reason == "kept, but no text could be read from it")
        #expect(b.flatMap { ImportRepair.item($0, excluded: []) }?.remedies.first == .retryReading)
        #expect(CaseReportWords.coverageReason(CaseCoverageReadout.skippedPicture) == CaseCoverageReadout.skippedPicture, "English governs")
    }
}
#endif
