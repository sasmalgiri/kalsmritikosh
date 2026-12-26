//
//  CaseIntakePlainWordsTests.swift
//  KalsmritikoshTests
//
//  Format coverage D14 (2026-12-21): the case list said "Partly read — metadataExtraction partial, parsing blocked,
//  transcription blocked" for every audio, video, archive and .ppt file. The detail is now plain words for each step and
//  state, and file details read in part (normal) are not mentioned. No internal step or state name ever reaches it.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Case intake list: plain words for a partly read document (format coverage D14)")
struct CaseIntakePlainWordsTests {

    private func partial(_ limits: [(SourceReadinessDimension, SourceReadinessDimensionState)]) -> SourceReadinessSnapshot {
        SourceReadinessSnapshot(
            sourceVersionID: UUID(), aggregateRevision: 1, dimensions: [], completionState: .searchablePartial,
            isSearchReady: true, isEvidenceReady: false, isAnalyticallyReady: false,
            limitations: limits.map { SourceReadinessLimitation(dimension: $0.0, state: $0.1, detail: nil) },
            blockers: [], updatedAt: Date())
    }

    /// The internal step and state names (the camel-case ones; "ocr" / "transcription" are also plain words) and the
    /// words the old detail used.
    private static let internalNames: [String] =
        SourceReadinessDimension.allCases.map(\.rawValue).filter { $0.contains(where: \.isUppercase) }
        + ["preservation", "blocked", "notStarted", "unsupported", "parsing"]

    @Test("The recording's detail from the format check reads in plain words; file details read in part are left out")
    func recordingDetail() {
        let (stage, detail) = CaseIntakeStages.stage(
            snapshot: partial([(.metadataExtraction, .partial), (.structuralExtraction, .blocked), (.transcription, .blocked)]),
            hasLedgerText: true)
        #expect(stage == .partial)
        #expect(detail == "text not read yet, recording not transcribed yet")
    }

    @Test("Only file details read in part: no detail at all")
    func metadataPartialAloneIsNormal() {
        let (stage, detail) = CaseIntakeStages.stage(snapshot: partial([(.metadataExtraction, .partial)]), hasLedgerText: true)
        #expect(stage == .partial)
        #expect(detail == nil)
    }

    @Test("Every step in every limitation state has plain words, never an internal name; the same words are said once")
    func everyPairIsPlain() {
        let states: [SourceReadinessDimensionState] = [.partial, .blocked, .unsupported, .failed]
        for d in SourceReadinessDimension.allCases {
            for s in states {
                let words = CaseIntakeStages.limitationWords(SourceReadinessLimitation(dimension: d, state: s, detail: nil))
                if d == .metadataExtraction && s == .partial { #expect(words == nil); continue }
                guard let w = words, !w.isEmpty else { Issue.record("no words for \(d) \(s)"); continue }
                for name in Self.internalNames {
                    #expect(!w.contains(name), "\(d) \(s): \(w)")
                }
            }
        }
        let (_, detail) = CaseIntakeStages.stage(
            snapshot: partial([(.textExtraction, .blocked), (.structuralExtraction, .blocked)]), hasLedgerText: true)
        #expect(detail == "text not read yet")
    }

    @Test("Scans and search: the words name what is missing")
    func ocrAndIndexing() {
        let (_, detail) = CaseIntakeStages.stage(
            snapshot: partial([(.ocr, .partial), (.indexing, .failed)]), hasLedgerText: true)
        #expect(detail == "some pages not recognised, search index could not be built")
    }

    @Test("A running step that is not text, OCR, transcription or indexing is 'reading', not its internal name")
    func activityFallback() {
        #expect(CaseIntakeStages.activity(.metadataExtraction) == "reading")
        #expect(CaseIntakeStages.activity(.ocr) == "text recognition (OCR)")
    }

    // MARK: Case list vs import receipt (2026-12-21)

    /// A snapshot evaluated from dimension states as the readiness ledger records them.
    private func evaluated(_ states: [SourceReadinessDimension: (SourceReadinessDimensionState, Int?)]) -> SourceReadinessSnapshot {
        let v = UUID()
        let notApplicable: Set<SourceReadinessDimension> = [.ocr, .transcription]
        let dims = SourceReadinessDimension.allCases.map { d -> SourceReadinessDimensionRecord in
            let (state, total) = states[d] ?? (.notStarted, nil)
            return SourceReadinessDimensionRecord(
                sourceVersionID: v, dimension: d, state: state,
                applicability: notApplicable.contains(d) ? .notApplicable : (d == .typedFieldExtraction ? .conditional : .required),
                condition: nil, completedUnits: total, totalUnits: total, producerID: "test", producerVersion: "1",
                basis: nil, detail: nil, revision: 1, updatedAt: Date())
        }
        return SourceReadinessEvaluator.evaluate(sourceVersionID: v, aggregateRevision: 1, dimensions: dims, updatedAt: Date())
    }

    @Test("Read without located blocks (a .ppt, a .jsonl, an archive's listing): 'Read', as the receipt's 'fully read'")
    func readNotPagedIsRead() {
        // Measured on the corpus .ppt / ZIP / 7z: text and search ready, no structural reader, file details partial.
        let s = evaluated([.preservation: (.ready, nil), .metadataExtraction: (.partial, nil), .textExtraction: (.ready, 1),
                           .ocr: (.ready, nil), .transcription: (.ready, nil), .indexing: (.ready, 1)])
        #expect(s.completionState == .searchablePartial)
        #expect(s.readWithoutStructure)
        let (stage, detail) = CaseIntakeStages.stage(snapshot: s, hasLedgerText: true)
        #expect(stage == .available)
        #expect(detail == nil)
        #expect(CaseIntakeStages.remedies(inclusion: .included, stage: stage).isEmpty)
        // The case overview says the same.
        let item = CaseCoverageItem(logicalSourceID: UUID(), sourceVersionID: s.sourceVersionID, sourceType: .zip, isDirectRoot: true,
                                    parentPaths: [], completionState: s.completionState, isSearchReady: true, isEvidenceReady: false,
                                    isAnalyticallyReady: false, limitations: [], blockers: [], custodyMode: "copy", preservationStatus: "ok",
                                    readWithoutStructure: s.readWithoutStructure)
        #expect(CaseCoverageReadout.classify(item, hasLedgerText: true).0 == .read)
    }

    @Test("Real gaps stay partly read: text in a guessed encoding, a recording partly transcribed, located blocks missing")
    func realGapsStayPartial() {
        // Encoding guessed: the text step is partial.
        let guessed = evaluated([.preservation: (.ready, nil), .metadataExtraction: (.ready, nil), .textExtraction: (.partial, 1),
                                 .ocr: (.ready, nil), .transcription: (.ready, nil), .indexing: (.ready, 1)])
        #expect(!guessed.readWithoutStructure)
        #expect(CaseIntakeStages.stage(snapshot: guessed, hasLedgerText: true).0 == .partial)
        // A recording: structural and transcription partial.
        let voice = evaluated([.preservation: (.ready, nil), .metadataExtraction: (.ready, nil), .textExtraction: (.ready, 1),
                               .structuralExtraction: (.partial, 2), .transcription: (.partial, 2), .indexing: (.ready, 1)])
        #expect(!voice.readWithoutStructure)
        #expect(CaseIntakeStages.stage(snapshot: voice, hasLedgerText: true).0 == .partial)
        // Not yet indexed: not read.
        let unindexed = evaluated([.preservation: (.ready, nil), .textExtraction: (.ready, 1), .indexing: (.running, nil)])
        #expect(!unindexed.readWithoutStructure)
    }
}
