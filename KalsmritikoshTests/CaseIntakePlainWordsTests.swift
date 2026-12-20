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
}
