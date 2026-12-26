//
//  TranscriptHandOff.swift
//  Kalsmritikosh
//
//  Format coverage D8 (owner 2026-12-21, "fix all") — a recording's timecoded transcript as evidence blocks, from the SAME
//  transcription run. The media plugin runs its content loader (AudioLoader / VideoLoader: the one recognition) and then
//  its structural parser (MediaTranscriptStructuralParser) over the same snapshot; the loader leaves the segments it
//  produced here and the parser turns them into `asr` blocks (locator = time range) — it never transcribes again. The
//  transcriber records here the language it transcribed in and whether that language was known (the case's or the
//  person's) or only this Mac's.
//

import Foundation

public nonisolated final class TranscriptHandOff: @unchecked Sendable {
    /// The hand-off of the recording being read (set by the media plugin around its loader and parser).
    @TaskLocal public static var current: TranscriptHandOff?

    private let lock = NSLock()
    private var _segments: [ASRSegment]?
    private var _language: String?
    private var _languageKnown = false

    public init() {}

    /// The timecoded segments the loader produced (nil: none were produced — a flat transcript, or nothing read).
    public var segments: [ASRSegment]? { lock.lock(); defer { lock.unlock() }; return _segments }
    /// The language the recording was transcribed in (a locale identifier), when the transcriber said.
    public var language: String? { lock.lock(); defer { lock.unlock() }; return _language }
    /// The language came from the case or the person (not only this Mac's own language).
    public var languageKnown: Bool { lock.lock(); defer { lock.unlock() }; return _languageKnown }

    public func deposit(_ segments: [ASRSegment]) {
        lock.lock(); defer { lock.unlock() }
        _segments = (_segments ?? []) + segments
    }

    /// Called by the transcriber once a recogniser has PRODUCED a transcript (D17), with that recogniser's language. The
    /// first language stays the label; a piece of the same recording read by a recogniser in another language, or not in
    /// a known language, makes the whole transcript "not known" (so its review row warns).
    public func noteLanguage(_ identifier: String, known: Bool) {
        lock.lock(); defer { lock.unlock() }
        guard let current = _language else { _language = identifier; _languageKnown = known; return }
        if !known || !SpeechLocaleReservations.same(current, identifier) { _languageKnown = false }
    }

    /// Run `body` with a fresh hand-off.
    public static func around<T: Sendable>(_ body: () async throws -> T) async rethrows -> T {
        try await $current.withValue(TranscriptHandOff()) { try await body() }
    }

    // MARK: Block attributes

    public static let languageKey = "asrLanguage"
    public static let languageKnownKey = "asrLanguageKnown"
    public static let confidenceKey = "asrConfidence"
}
