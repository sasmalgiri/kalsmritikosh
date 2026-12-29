//
//  RecordingTranscriptReviewTests.swift
//  KalsmritikoshTests
//
//  Format coverage D8 (owner 2026-12-21, "fix all") — recordings in other languages were transcribed as English and no
//  transcript reached review. These tests hold, over the production media plugin with an injected transcriber (Speech
//  needs a permission the test host does not have): the recording is transcribed ONCE, in the case's language when the
//  case names a country (known) and in this Mac's language otherwise (not known); the timecoded lines become `asr`
//  evidence blocks with their time range; transcription readiness is ready (known) or partial (not known); "Scan readings
//  to check" lists the recording by time piece as a speech transcript; and an approved piece becomes case text.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
@testable import Kalsmritikosh

/// A transcriber that records the case languages it was asked under and returns fixed lines.
nonisolated final class FakeLanguageTranscriber: AudioTranscribing, @unchecked Sendable {
    let engineID = "fake-asr"
    var segmentsAreAuthoritative: Bool { true }
    private let lock = NSLock()
    private var _calls = 0
    private var _seen: [[String]] = []
    var calls: Int { lock.lock(); defer { lock.unlock() }; return _calls }
    var seen: [[String]] { lock.lock(); defer { lock.unlock() }; return _seen }

    func transcribe(audioAt url: URL) async throws -> String { try await transcribeSegments(audioAt: url).map(\.text).joined(separator: " ") }

    func transcribeSegments(audioAt url: URL) async throws -> [ASRSegment] {
        let langs = ReadingLanguages.caseLanguages
        lock.lock(); _calls += 1; _seen.append(langs); lock.unlock()
        let choice = SpeechTranscriber.languageCandidates(caseLanguages: langs, system: ["en-US"]).first ?? (identifier: "en-US", known: false)
        TranscriptHandOff.current?.noteLanguage(choice.identifier, known: choice.known)
        return [ASRSegment(start: 0.5, end: 2.0, text: "भुगतान मामला संख्या", confidence: 0.8),
                ASRSegment(start: 3, end: 4, text: "सुनीता देवी", confidence: 0.7)]
    }
}

/// D17 — a transcriber whose newer recogniser fails the way the speech-language limit makes it fail, and whose older
/// recogniser reads in this Mac's language (en-IN), not the case's; the production `SpeechTranscriber.recognise` decides
/// what the hand-off records.
nonisolated final class LimitFallbackTranscriber: AudioTranscribing, @unchecked Sendable {
    let engineID = "fake-asr-fallback"
    var segmentsAreAuthoritative: Bool { true }
    func transcribe(audioAt url: URL) async throws -> String { try await transcribeSegments(audioAt: url).map(\.text).joined(separator: " ") }
    func transcribeSegments(audioAt url: URL) async throws -> [ASRSegment] {
        try await SpeechTranscriber.recognise(
            newer: { throw NSError(domain: "SFSpeechErrorDomain", code: 11, userInfo: [NSLocalizedDescriptionKey: "Too many allocated locales, 5 maximum"]) },
            older: { SpeechTranscriber.Recognition(segments: [ASRSegment(start: 0.5, end: 2, text: "Process Subah Hi Sach", confidence: 0.4)],
                                                    language: "en-IN", known: false) })
    }
}

@MainActor
@Suite("D8 — recordings: case language, asr blocks by time, readiness, review, approval", .serialized)
struct RecordingTranscriptReviewTests {

    @Test("Speech languages: the case's first (known), then this Mac's (not known)")
    func candidates() {
        let c = SpeechTranscriber.languageCandidates(caseLanguages: ["hi-Deva-IN"], system: ["en-IN"])
        #expect(c.first?.identifier == "hi-IN")
        #expect(c.first?.known == true)
        #expect(c.dropFirst().allSatisfy { !$0.known })
        let none = SpeechTranscriber.languageCandidates(caseLanguages: [], system: ["de-DE"])
        #expect(none.first?.identifier == "de-DE")
        #expect(none.first?.known == false)
    }

    @Test("Review pieces are fixed five-minute windows of the lines")
    func windows() {
        let w = TranscriptionReviewRepository.speechWindows([(0.5, 2, "a"), (299, 301, "b"), (310, 312, "c")])
        #expect(w.count == 2)
        #expect(w[0].span == .time(0, 300))
        #expect(w[0].text == "a\nb")
        #expect(w[1].span == .time(300, 600))
    }

    struct Run {
        let rig: FormatCorpusTests.Rig
        let version: UUID
        let fake: FakeLanguageTranscriber
    }

    static func ingestRecording(country: String?) async throws -> Run {
        try await ingestRecording(country: country, transcriber: FakeLanguageTranscriber())
    }

    static func ingestRecording<T: AudioTranscribing>(country: String?, transcriber: T) async throws -> Run {
        let r = try await FormatCorpusTests.rig()
        if let country {
            var proposal = CaseContextTests.contextA
            proposal.country = country
            _ = try await CaseContextService(database: r.db).confirmLegacy(caseID: r.caseID, proposal: proposal, actor: "Ada")
        }
        let fake = (transcriber as? FakeLanguageTranscriber) ?? FakeLanguageTranscriber()
        let vault = EvidenceVault(root: r.dir.appendingPathComponent("vault-media", isDirectory: true))
        let coordinator = IngestCoordinator(
            universalRegistry: try UniversalParserRegistryBuilder.standard(ocr: VisionOCR(), mediaTranscriptionEnabled: true, transcriber: transcriber),
            entityExtractor: NLEntityExtractor(), entityLinker: EntityLinker(), eventExtractor: RuleEventExtractor(),
            files: FilesRepository(database: r.db), objects: KnowledgeObjectRepository(database: r.db),
            chunks: ChunksRepository(database: r.db), evidenceStore: EvidenceStore(database: r.db),
            ingestAttempts: IngestAttemptsRepository(database: r.db), sourceRelations: SourceRelationsRepository(database: r.db),
            readiness: SourceReadinessRepository(database: r.db),
            intakeCoordinator: UniversalSourceIntakeCoordinator(repository: CanonicalSourceIntakeRepository(database: r.db, vault: vault)))
        let input = r.dir.appendingPathComponent("in", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        let url = input.appendingPathComponent("IN-voice.m4a")
        try FileManager.default.copyItem(at: FormatCorpus.folder.appendingPathComponent("IN-voice.m4a"), to: url)
        _ = try await r.adder.add(caseID: r.caseID, urls: [url], actor: "Ada", at: Date()) { u in
            let res = try await coordinator.ingest(fileAt: u, intent: .fullAvailable)
            return (res.fileRecord.id, res.sourceVersionID, res.intakeOutcome)
        }
        let version = try #require(try await r.db.query("SELECT id FROM source_versions WHERE filename = 'IN-voice.m4a' LIMIT 1;", []).first?.uuid(0))
        return Run(rig: r, version: version, fake: fake)
    }

    static func model(_ r: FormatCorpusTests.Rig) async throws -> ScanReadingReviewModel {
        let record = try #require(try await r.cases.fetch(caseID: r.caseID))
        let scope = try await CaseRetrievalScopeResolver(evidence: EvidenceStore(database: r.db)).scope(for: record).authorizedSourceVersionIDs
        return ScanReadingReviewModel(caseID: r.caseID, actor: "Ada", database: r.db, scope: { _ in scope })
    }

    @Test("An Indian case's recording: transcribed once in Hindi, asr blocks by time, ready, listed for review, approved into case text")
    func knownLanguage() async throws {
        let run = try await Self.ingestRecording(country: "IN")
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        let db = run.rig.db
        #expect(run.fake.calls == 1, "one recognition, never two")
        #expect(run.fake.seen.first?.first.map(ReadingLanguages.base) == "hi")
        let blocks = try await db.query("""
            SELECT raw_text, CAST(json_extract(locator, '$.transcriptStart') AS REAL), CAST(json_extract(locator, '$.transcriptEnd') AS REAL), language,
                   json_extract(attributes, '$.asrLanguageKnown')
            FROM evidence_blocks WHERE extraction_method = 'asr' AND superseded_by_run IS NULL ORDER BY ordinal;
            """, [])
        #expect(blocks.count == 2)
        #expect(blocks.first?.string(0) == "[00:00] भुगतान मामला संख्या")
        #expect(blocks.first?.double(1) == 0.5)
        #expect(blocks.first?.double(2) == 2.0)
        #expect(blocks.first?.string(3) == "hi-IN")
        #expect(blocks.first?.int(4) == 1)
        let snap = try await SourceReadinessRepository(database: db).snapshot(sourceVersionID: run.version)
        #expect(snap.dimension(.transcription)?.state == .ready)
        #expect(snap.dimension(.structuralExtraction)?.state == .ready)

        let model = try await Self.model(run.rig)
        await model.load()
        let row = try #require(model.rows.first { $0.occurrence.sourceVersionID == run.version })
        #expect(row.occurrence.span == .time(0, 300))
        #expect(row.revision?.method == .asr)
        #expect(row.state == .unverified)
        #expect(row.revision?.text.contains("सुनीता देवी") == true)
        #expect(row.languageNote?.languages == ["hi-IN"])
        #expect(row.languageNote?.languageKnown == true)
        #expect(!row.possiblyWrongLanguage, "transcribed in the case's language: no warning")

        // Release list A3 (risk-based review): a confident transcript in a known language is usable unchecked, labelled; a
        // case that checks every machine reading withholds it until approved; approved, it is case text without the label.
        #expect(!row.needsPerson && row.usableUnchecked, "\(row.reasons)")
        let object = try #require(row.occurrence.objectID)
        let resolver = ApprovedTextResolver(database: db)
        let unchecked = try await resolver.caseText(caseID: run.rig.caseID, objectID: object, sourceVersionID: run.version, ownText: "")
        #expect(unchecked.text.contains("सुनीता") && unchecked.text.contains(MachineReadingRisk.uncheckedLabel))
        #expect(unchecked.uncheckedSpeech)
        try await MachineReadingRiskRepository(database: db).setChecksEveryReading(caseID: run.rig.caseID, true, actor: "Ada")
        let before = try await resolver.caseText(caseID: run.rig.caseID, objectID: object, sourceVersionID: run.version, ownText: "")
        #expect(!before.text.contains("सुनीता"))
        await model.load()
        #expect(model.rows.first { $0.occurrence.sourceVersionID == run.version }?.reasons.contains(.strictCase) == true)
        await model.select(row.id)
        model.confirmed = true
        await model.approve()
        #expect(model.error == nil)
        let after = try await resolver.caseText(caseID: run.rig.caseID, objectID: object, sourceVersionID: run.version, ownText: "")
        #expect(after.text.contains("सुनीता देवी") && !after.text.contains(MachineReadingRisk.uncheckedLabel))
        #expect(after.approvals.count == 1)
    }

    @Test("A case with no country: this Mac's language, marked not known; transcription partial; still listed for review")
    func unknownLanguage() async throws {
        let run = try await Self.ingestRecording(country: nil)
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        let db = run.rig.db
        #expect(run.fake.calls == 1)
        let known = try await db.query("SELECT json_extract(attributes, '$.asrLanguageKnown') FROM evidence_blocks WHERE extraction_method = 'asr' LIMIT 1;", [])
        #expect(known.first?.int(0) == 0)
        let snap = try await SourceReadinessRepository(database: db).snapshot(sourceVersionID: run.version)
        #expect(snap.dimension(.transcription)?.state == .partial)
        let model = try await Self.model(run.rig)
        await model.load()
        let row = try #require(model.rows.first { $0.occurrence.sourceVersionID == run.version && $0.occurrence.span.kind == .time })
        // The row says the language was not stated, offers "Read again in …" with the script's language first.
        #expect(row.isRecording)
        #expect(row.languageNote?.recording == true)
        #expect(row.languageNote?.languageKnown == false)
        #expect(row.possiblyWrongLanguage)
        #expect(ScanReadingReviewModel.languageLine(row)?.isEmpty == false)
        #expect(model.readAgainLanguages(row).first == "hi")
    }

    // MARK: D17 — the language of the recogniser that produced the transcript

    @Test("D17: the language is recorded only after a transcript exists, from the recogniser that made it")
    func languageAfterTranscript() async throws {
        let handOff = TranscriptHandOff()
        let lines = try await TranscriptHandOff.$current.withValue(handOff) {
            try await SpeechTranscriber.recognise(
                newer: {
                    // Nothing recorded before the newer recogniser produced anything.
                    #expect(TranscriptHandOff.current?.language == nil)
                    throw NSError(domain: "SFSpeechErrorDomain", code: 11)
                },
                older: { SpeechTranscriber.Recognition(segments: [ASRSegment(start: 0, end: 1, text: "x", confidence: 0.5)],
                                                        language: "en-IN", known: false) })
        }
        #expect(lines.count == 1)
        #expect(handOff.language == "en-IN")
        #expect(handOff.languageKnown == false)

        // The newer recogniser that works records its own language, known.
        let ok = TranscriptHandOff()
        _ = try await TranscriptHandOff.$current.withValue(ok) {
            try await SpeechTranscriber.recognise(
                newer: { SpeechTranscriber.Recognition(segments: [], language: "pt-BR", known: true) },
                older: { Issue.record("the older recogniser must not run"); return SpeechTranscriber.Recognition(segments: [], language: "en-IN", known: false) })
        }
        #expect(ok.language == "pt-BR")
        #expect(ok.languageKnown == true)

        // Both fail: nothing recorded, the error goes up.
        let none = TranscriptHandOff()
        await #expect(throws: (any Error).self) {
            try await TranscriptHandOff.$current.withValue(none) {
                try await SpeechTranscriber.recognise(newer: { throw ASRError("a") }, older: { throw ASRError("b") })
            }
        }
        #expect(none.language == nil)
    }

    @Test("D17: pieces of one recording read in different languages make the transcript not known")
    func mixedPieces() {
        let h = TranscriptHandOff()
        h.noteLanguage("pt-BR", known: true)
        h.noteLanguage("pt_BR", known: true)
        #expect(h.language == "pt-BR")
        #expect(h.languageKnown)
        h.noteLanguage("en-IN", known: false)
        #expect(h.language == "pt-BR", "the first label stays")
        #expect(!h.languageKnown)
    }

    @Test("D17: speech-language reservations released to make room — never one in use, this Mac's languages last")
    func reservations() {
        let five = ["en-US", "hi-IN", "de-DE", "ja-JP", "en-IN"]
        // Room left, or already reserved: nothing released.
        #expect(SpeechLocaleReservations.toRelease(reserved: Array(five.prefix(4)), needed: "pt-BR", maximum: 5, inUse: [], keepLast: []).isEmpty)
        #expect(SpeechLocaleReservations.toRelease(reserved: five, needed: "de_DE", maximum: 5, inUse: [], keepLast: []).isEmpty)
        // At the limit: one goes — not the one in use, not this Mac's language while another can go.
        let one = SpeechLocaleReservations.toRelease(reserved: five, needed: "pt-BR", maximum: 5, inUse: ["en-US"], keepLast: ["en-IN", "en-US"])
        #expect(one == ["hi-IN"])
        // Over the limit (the maximum shrank with storage): enough go to fit one more.
        let three = SpeechLocaleReservations.toRelease(reserved: five, needed: "zh-CN", maximum: 3, inUse: ["hi-IN"], keepLast: ["en-IN"])
        #expect(three == ["en-US", "de-DE", "ja-JP"])
        // Only this Mac's languages are free: they go last, but they go.
        #expect(SpeechLocaleReservations.toRelease(reserved: ["en-IN", "hi-IN"], needed: "pt-BR", maximum: 2, inUse: ["hi-IN"], keepLast: ["en-IN"]) == ["en-IN"])
        // All in use: nothing can go (the newer recogniser then fails and the older one reads, flagged).
        #expect(SpeechLocaleReservations.toRelease(reserved: ["en-IN", "hi-IN"], needed: "pt-BR", maximum: 2, inUse: ["hi-IN", "en-IN"], keepLast: []).isEmpty)
    }

    @Test("D17: a Brazilian case's recording the newer recogniser could not read — labelled en-IN, not known, partial, flagged")
    func fallbackRecordingIsFlagged() async throws {
        let run = try await Self.ingestRecording(country: "BR", transcriber: LimitFallbackTranscriber())
        defer { try? FileManager.default.removeItem(at: run.rig.dir) }
        let db = run.rig.db
        let blocks = try await db.query("""
            SELECT language, json_extract(attributes, '$.asrLanguage'), json_extract(attributes, '$.asrLanguageKnown')
            FROM evidence_blocks WHERE extraction_method = 'asr' AND superseded_by_run IS NULL;
            """, [])
        #expect(blocks.count == 1)
        #expect(blocks.first?.string(1) == "en-IN", "the language the transcript was made in, not the case's")
        #expect(blocks.first?.int(2) == 0)
        let snap = try await SourceReadinessRepository(database: db).snapshot(sourceVersionID: run.version)
        #expect(snap.dimension(.transcription)?.state == .partial)
        let model = try await Self.model(run.rig)
        await model.load()
        let row = try #require(model.rows.first { $0.occurrence.sourceVersionID == run.version && $0.occurrence.span.kind == .time })
        #expect(row.languageNote?.languages == ["en-IN"])
        #expect(row.languageNote?.languageKnown == false)
        #expect(row.possiblyWrongLanguage, "the reviewer is warned")
    }
}
#endif
