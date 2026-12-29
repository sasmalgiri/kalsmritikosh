//
//  SpeechTranscriber.swift
//  Kalsmritikosh
//
//  Audio / video transcription via Apple Speech. WhisperKit lands as
//  a swap-in provider once we add it via SPM. The transcriber writes
//  follow-up KnowledgeObjects so the brain treats transcripts like
//  any other source.
//

import Foundation
import os
#if canImport(Speech)
import Speech
import AVFoundation
#endif

/// Format-specialist abstraction for audio transcription. The current
/// implementation is `SpeechTranscriber` (Apple Speech). Future swap-
/// ins (WhisperKit, Parakeet, Canary) conform to this protocol and
/// AudioLoader / VideoLoader pick them up via constructor injection
/// without any further code change.
///
/// Quality ranking on Apple Silicon (from 2026 benchmarks):
///   1. Parakeet v2 — best English WER, ~80 ms latency
///   2. WhisperKit (Whisper Large v3) — best multilingual (99 langs)
///   3. Apple SpeechAnalyzer (macOS 26) — mid-tier; on-device
///   4. SFSpeechRecognizer (current) — mid-tier; requires online for
///      some languages
/// A timecoded line of transcript produced by an ASR engine (F8). Times are
/// seconds from the start of the media. `confidence` is 0…1 (engine-reported;
/// 0 when unknown). No speaker label here — diarization is not done on-device,
/// so speakers are assigned/renamed by the user downstream.
public struct ASRSegment: Sendable, Hashable {
    public let start: Double
    public let end: Double
    public let text: String
    public let confidence: Double
    public nonisolated init(start: Double, end: Double, text: String, confidence: Double) {
        self.start = start; self.end = end; self.text = text; self.confidence = confidence
    }
}

public extension ASRSegment {
    /// Format a second offset as `[mm:ss]`, or `[h:mm:ss]` past one hour, so the
    /// marker reads naturally at the head of a transcript line.
    static func timecode(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.down))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0
            ? String(format: "[%d:%02d:%02d]", h, m, s)
            : String(format: "[%02d:%02d]", m, s)
    }
}

public extension Array where Element == ASRSegment {
    /// Render timecoded segments into a transcript where every line is prefixed
    /// with its start marker. Because the marker lives *in the text*, it rides
    /// through chunking, FTS, vectors, and cited answers unchanged — so an answer
    /// drawn from a recording can point at "in recording.m4a at 12:34" without
    /// any schema or retrieval change. Returns "" for an empty transcript.
    func timecodedTranscript() -> String {
        map { "\(ASRSegment.timecode($0.start)) \($0.text)" }
            .joined(separator: "\n")
    }
}

public protocol AudioTranscribing: Sendable {
    /// Identifier surfaced in logs and KO metadata so the user can
    /// tell which engine transcribed a given file.
    nonisolated var engineID: String { get }
    func transcribe(audioAt url: URL) async throws -> String
    /// F8 — timecoded segments for the transcript workflow. Engines that
    /// cannot produce timings return `[]` (the default), so the UI falls back
    /// to the flat transcript. `SpeechTranscriber` overrides this with real
    /// per-word timings grouped into sentence-level lines.
    func transcribeSegments(audioAt url: URL) async throws -> [ASRSegment]
    /// Speed PERF-24 (owner 2026-11-23) — not tested yet: true when an EMPTY segment list is the engine's final
    /// answer (its flat transcript runs the very same recognition, so a second pass would only repeat it).
    nonisolated var segmentsAreAuthoritative: Bool { get }
}

public extension AudioTranscribing {
    func transcribeSegments(audioAt url: URL) async throws -> [ASRSegment] { [] }
    nonisolated var segmentsAreAuthoritative: Bool { false }
}

/// L9 (owner 2026-12-07) — the names the on-device recogniser should expect in this archive (the cases' people, the most
/// mentioned people and organisations), installed once by the app; at most 100 short names, never sent anywhere.
public nonisolated enum SpeechVocabulary {
    private static let source = OSAllocatedUnfairLock<(@Sendable () async -> [String])?>(initialState: nil)
    private static let fixed = OSAllocatedUnfairLock<[String]?>(initialState: nil)

    public static func install(_ provider: @escaping @Sendable () async -> [String]) { source.withLock { $0 = provider } }
    /// For a measurement: these names instead of the ledger's (nil: back to the ledger's).
    public static func use(_ names: [String]?) { fixed.withLock { $0 = names } }

    static func names() async -> [String] {
        if let f = fixed.withLock({ $0 }) { return Array(f.prefix(100)) }
        guard let p = source.withLock({ $0 }) else { return [] }
        return Array(await p().prefix(100))
    }
}

public struct ASRError: LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public actor SpeechTranscriber: AudioTranscribing {
    public nonisolated let engineID = "apple-speech"
    /// Speed PERF-24 (owner 2026-11-23) — not tested yet: `transcribe` and `transcribeSegments` run the same on-device
    /// recognition; empty segments mean no speech was recognized, so the flat pass is not run a second time.
    public nonisolated let segmentsAreAuthoritative = true

    /// D-1 (completion instructions) — user-facing capability-unavailable
    /// messages, exposed as constants so tests can hold them to the contract:
    /// they name the real remedy (System Settings), and never reference cloud
    /// routing or Apple Intelligence (Speech uses neither).
    public nonisolated static let recognizerUnavailableMessage =
        "Speech recognition isn't available right now. Check that English is installed under System Settings → Keyboard → Dictation, and that Investigations Made Easy is allowed under Privacy & Security → Speech Recognition."
    public nonisolated static let languageAssetsMissingMessage =
        "On-device English (en-US) transcription needs macOS's Dictation language assets, which aren't installed yet. Turn on Dictation in System Settings → Keyboard → Dictation (English), wait for the download, then try again. Nothing is sent off your Mac."

    public init() {}

    /// Gap review E08 — the language a recording is transcribed in on this Mac (said beside each recording).
    public nonisolated static var languageCode: String {
        #if canImport(Speech)
        return recognizer()?.locale.identifier ?? "en-US"
        #else
        return "en-US"
        #endif
    }

    /// Format coverage D8 (2026-12-21) — the languages a recording may be transcribed in, in order: the case's reading
    /// languages (its country, or the language the person chose with "Read again in …" — `ReadingLanguages.caseLanguages`),
    /// marked known; then this Mac's languages and English, marked not known (the recording's language was not stated).
    nonisolated static func languageCandidates(caseLanguages: [String] = ReadingLanguages.caseLanguages,
                                               system: [String] = InterfaceLanguage.systemLanguages) -> [(identifier: String, known: Bool)] {
        var out: [(identifier: String, known: Bool)] = []
        func add(_ id: String, _ known: Bool) { if !out.contains(where: { $0.identifier == id }) { out.append((id, known)) } }
        for l in caseLanguages { add(ReadingLanguages.speechLocaleIdentifier(l), true) }
        // CS3: the Mac's own languages, never the app's interface language (declared separately from the interface).
        for l in system { add(l, false) }
        add("en-US", false)
        return out
    }

    #if canImport(Speech)
    /// LANG (owner 2026-12-06): the first language that can be transcribed ON this Mac — D8: the case's language first,
    /// then this Mac's languages; English otherwise (recognition never leaves the Mac). `known`: the language came from
    /// the case or the person.
    nonisolated static func recognizerChoice() -> (recognizer: SFSpeechRecognizer?, known: Bool) {
        for c in languageCandidates() {
            if let r = SFSpeechRecognizer(locale: Locale(identifier: c.identifier)), r.supportsOnDeviceRecognition { return (r, c.known) }
        }
        return (SFSpeechRecognizer(locale: Locale(identifier: "en-US")), false)
    }

    nonisolated static func recognizer() -> SFSpeechRecognizer? { recognizerChoice().recognizer }
    #endif

    /// Format coverage D17 — one recognition: the words, and the language the recogniser that produced them read in
    /// (`known`: that language is the case's or the person's, not only this Mac's).
    public struct Recognition: Sendable {
        public let segments: [ASRSegment]
        public let language: String
        public let known: Bool
        public nonisolated init(segments: [ASRSegment], language: String, known: Bool) {
            self.segments = segments; self.language = language; self.known = known
        }
    }

    /// Format coverage D17 — the newer recogniser first, the older one when it cannot run; the language is recorded in the
    /// transcript hand-off only AFTER a recogniser has produced the transcript, and it is that recogniser's language. The
    /// newer recogniser used to record the case's language before it ran, so when it failed (the speech-language limit)
    /// the older recogniser's transcript in this Mac's language kept the case's label, "known", readiness ready and no
    /// warning on the review row. The older recogniser's language is known only when it really read in the case's language.
    nonisolated static func recognise(newer: (@Sendable () async throws -> Recognition)?,
                                      older: @Sendable () async throws -> Recognition) async throws -> [ASRSegment] {
        if let newer {
            do {
                let r = try await newer()
                note(r, by: "newer")
                return r.segments
            } catch {
                KalsmritikoshLog.ingestion.error("Newer speech recogniser unavailable, using the older one: \(String(describing: error), privacy: .private)")
            }
        }
        let r = try await older()
        note(r, by: "older")
        return r.segments
    }

    private nonisolated static func note(_ r: Recognition, by recogniser: String) {
        KalsmritikoshLog.ingestion.info("Recording transcribed by the \(recogniser, privacy: .public) speech recogniser in \(r.language, privacy: .public) (\(r.known ? "the case's language" : "language not stated", privacy: .public)); \(r.segments.count, privacy: .public) line(s)")
        TranscriptHandOff.current?.noteLanguage(r.language, known: r.known)
    }

    public func transcribe(audioAt url: URL) async throws -> String {
        try await transcribeSegments(audioAt: url).map(\.text).joined(separator: " ")
    }

    /// F8 — timecoded segments. L9 (measured 2026-12-07, docs/evidence/TRANSCRIPTION_L9.md): on macOS 26 Apple's newer
    /// on-device recogniser (SpeechAnalyzer) reads recordings better — mean word error 23.5 % against 31.4 % on the same
    /// four voices — so it is used first; the older recogniser stays for earlier macOS and when the newer one cannot run.
    /// The older one groups Apple's per-word `SFTranscriptionSegment`s into sentence-level lines (split on terminal
    /// punctuation, a >1.5s gap, or ~18 words) so each line carries a real start/end for jump-to-time. (`transcribe` is
    /// the same recognition joined, as it always was.)
    public func transcribeSegments(audioAt url: URL) async throws -> [ASRSegment] {
        #if canImport(Speech)
        var newer: (@Sendable () async throws -> Recognition)?
        if #available(macOS 26, iOS 26, *) { newer = { try await Self.analyzerSegments(url) } }
        return try await Self.recognise(newer: newer, older: { try await Self.olderRecognition(url) })
        #else
        throw ASRError("Speech framework unavailable on this platform.")
        #endif
    }

    #if canImport(Speech)
    /// The older on-device recogniser (SFSpeechRecognizer) in the first language of `languageCandidates` it can read on
    /// this Mac.
    nonisolated static func olderRecognition(_ url: URL) async throws -> Recognition {
        // 1. Permission — REQUIRED before any recognition. Without the
        //    Info.plist usage string this call would trap, so the key must
        //    be present (see NSSpeechRecognitionUsageDescription).
        try await ensureAuthorized()
        let choice = recognizerChoice()
        guard let recognizer = choice.recognizer, recognizer.isAvailable else {
            throw ASRError(recognizerUnavailableMessage)
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        // 2. Privacy-first (U-0): audio stays ON DEVICE in every build —
        //    there is no cloud fallback. Without on-device recognition the
        //    remedy is the Dictation language assets, so say exactly that.
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        } else {
            throw ASRError(languageAssetsMissingMessage)
        }
        if #available(macOS 13.0, iOS 16.0, *) { request.addsPunctuation = true }
        // 3. Every utterance, not just the first final one (see `recognizeAll`).
        let lines = groupIntoLines(try await recognizeAll(recognizer, request))
        return Recognition(segments: lines, language: recognizer.locale.identifier, known: choice.known)
    }
    #endif

    #if canImport(Speech)
    /// Merge per-word segments into readable, timecoded lines.
    nonisolated static func groupIntoLines(_ words: [SFTranscriptionSegment]) -> [ASRSegment] {
        var lines: [ASRSegment] = []
        var bucket: [SFTranscriptionSegment] = []

        func flush() {
            guard let first = bucket.first, let last = bucket.last else { return }
            // Apple splits a clock time into "9:" and "30"; they rejoin without a space.
            var text = ""
            for w in bucket.map(\.substring) {
                if text.isEmpty || (text.hasSuffix(":") && w.first?.isNumber == true) { text += w } else { text += " " + w }
            }
            text = text.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { bucket.removeAll(); return }
            let conf = bucket.map { Double($0.confidence) }.reduce(0, +) / Double(bucket.count)
            lines.append(ASRSegment(
                start: first.timestamp,
                end: last.timestamp + last.duration,
                text: text,
                confidence: conf
            ))
            bucket.removeAll()
        }

        for (i, w) in words.enumerated() {
            if let prev = bucket.last {
                let gap = w.timestamp - (prev.timestamp + prev.duration)
                if gap > 1.5 { flush() }
            }
            bucket.append(w)
            let endsSentence = w.substring.hasSuffix(".") || w.substring.hasSuffix("?") || w.substring.hasSuffix("!")
            // The word cap never cuts a value in two ("9:" | "30", case bench 2026-10-25).
            let midValue = w.substring.hasSuffix(":") && i + 1 < words.count && words[i + 1].substring.first?.isNumber == true
            if endsSentence || (bucket.count >= 18 && !midValue) || i == words.count - 1 { flush() }
        }
        flush()
        return lines
    }

    /// L9 — the recording read by Apple's newer on-device recogniser (SpeechAnalyzer with its transcriber module): one
    /// timecoded line per result, with the recogniser's own confidence. D8 — the language is the first of
    /// `languageCandidates` this recogniser supports (the case's language first, then this Mac's, then English). Its
    /// language model is part of macOS and is installed by macOS if missing; the recording itself never leaves this Mac.
    /// D17 — the language is returned with the lines (recorded by `recognise` only once they exist); a language reservation
    /// the app no longer needs is released first when the app is at the limit (`SpeechLocaleReservations`).
    @available(macOS 26, iOS 26, *)
    nonisolated static func analyzerSegments(_ url: URL) async throws -> Recognition {
        var chosen: (locale: Locale, known: Bool)?
        for c in languageCandidates() {
            if let l = await Speech.SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: c.identifier)) { chosen = (l, c.known); break }
        }
        guard let (locale, known) = chosen else {
            throw ASRError(languageAssetsMissingMessage)
        }
        let language = locale.identifier(.bcp47)
        return try await SpeechLocaleReservations.inUse(language) {
            await SpeechLocaleReservations.makeRoom(for: locale)
            let lines = try await analyze(url, locale: locale)
            return Recognition(segments: lines, language: language, known: known)
        }
    }

    @available(macOS 26, iOS 26, *)
    private nonisolated static func analyze(_ url: URL, locale: Locale) async throws -> [ASRSegment] {
        let module = Speech.SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [],
                                              attributeOptions: [.transcriptionConfidence])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            try await request.downloadAndInstall()
        }
        let file = try AVAudioFile(forReading: url)
        let analyzer = SpeechAnalyzer(modules: [module])
        // L9 — the names this archive already knows, so "Okafor" is not heard as "oka for".
        let names = await SpeechVocabulary.names()
        if !names.isEmpty {
            let context = AnalysisContext()
            context.contextualStrings[.general] = names
            try await analyzer.setContext(context)
        }
        let collector = Task { () -> [ASRSegment] in
            var lines: [ASRSegment] = []
            for try await r in module.results {
                let text = String(r.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }
                var confidences: [Double] = []
                for run in r.text.runs { if let c = run.transcriptionConfidence { confidences.append(Double(c)) } }
                var confidence: Double = 0
                if !confidences.isEmpty { confidence = confidences.reduce(Double(0), +) / Double(confidences.count) }
                lines.append(ASRSegment(start: r.range.start.seconds, end: r.range.end.seconds, text: text, confidence: confidence))
            }
            return lines
        }
        if let last = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collector.value
    }

    /// Request Speech authorization once; throw a clear error if unavailable.
    private nonisolated static func ensureAuthorized() async throws {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            return
        case .denied, .restricted:
            throw ASRError("Speech recognition permission was denied. Enable it in System Settings → Privacy & Security → Speech Recognition.")
        case .notDetermined:
            let status = await withCheckedContinuation { (c: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
                SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
            }
            guard status == .authorized else {
                throw ASRError("Speech recognition wasn't authorized.")
            }
        @unknown default:
            throw ASRError("Speech recognition is unavailable.")
        }
    }

    /// Ensures a CheckedContinuation is resumed at most once, from any queue
    /// (SFSpeechRecognitionTask may deliver partials + a final on arbitrary
    /// threads).
    /// Every word of the recording. On-device recognition delivers a long recording as SEVERAL
    /// final results, one per utterance; the old callback kept only the first final result and
    /// dropped the rest (measured 2026-10-25: a three-sentence recording came back as its middle
    /// sentence — 19 of 47 words). The delegate collects each finished utterance and resumes once,
    /// when the whole task has finished.
    static func recognizeAll(_ recognizer: SFSpeechRecognizer, _ request: SFSpeechURLRecognitionRequest) async throws -> [SFTranscriptionSegment] {
        let collector = UtteranceCollector()
        let words: [SFTranscriptionSegment] = try await withCheckedThrowingContinuation { continuation in
            collector.gate = ResumeOnce(continuation)
            collector.task = recognizer.recognitionTask(with: request, delegate: collector)
        }
        return withExtendedLifetime(collector) { words }
    }

    private final class UtteranceCollector: NSObject, SFSpeechRecognitionTaskDelegate, @unchecked Sendable {
        var gate: ResumeOnce<[SFTranscriptionSegment]>?
        var task: SFSpeechRecognitionTask?
        private var words: [SFTranscriptionSegment] = []
        private var seen = Set<String>()
        private let lock = NSLock()

        func speechRecognitionTask(_ task: SFSpeechRecognitionTask, didFinishRecognition result: SFSpeechRecognitionResult) {
            lock.lock(); defer { lock.unlock() }
            // The same word at the same moment can be reported twice; anything else is kept in order.
            for w in result.bestTranscription.segments where seen.insert("\(w.timestamp)|\(w.substring)").inserted {
                words.append(w)
            }
        }

        func speechRecognitionTask(_ task: SFSpeechRecognitionTask, didFinishSuccessfully successfully: Bool) {
            lock.lock(); let collected = words; lock.unlock()
            if successfully || !collected.isEmpty {
                gate?.resume(returning: collected)
            } else {
                gate?.resume(throwing: task.error ?? ASRError("No speech was recognized in this recording."))
            }
        }
    }

    private final class ResumeOnce<T>: @unchecked Sendable {
        private let continuation: CheckedContinuation<T, Error>
        private var resumed = false
        private let lock = NSLock()
        // Not optimised: Xcode 26.6's Swift 6.3.3 crashes inlining into a generic class's implicit deinit in the optimised iOS build (CI runs 52311979650, 52334705451).
        @_optimize(none)
        deinit {}
        init(_ continuation: CheckedContinuation<T, Error>) {
            self.continuation = continuation
        }
        func resume(returning value: T) {
            lock.lock(); defer { lock.unlock() }
            guard !resumed else { return }
            resumed = true
            continuation.resume(returning: value)
        }
        func resume(throwing error: Error) {
            lock.lock(); defer { lock.unlock() }
            guard !resumed else { return }
            resumed = true
            continuation.resume(throwing: error)
        }
    }
    #endif
}
