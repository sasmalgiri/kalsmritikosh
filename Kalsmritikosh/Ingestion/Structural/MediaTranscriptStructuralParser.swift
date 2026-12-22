//
//  MediaTranscriptStructuralParser.swift
//  Kalsmritikosh
//
//  Format coverage D8 (owner 2026-12-21, "fix all") — a recording's transcript as evidence blocks. Media used to be wired
//  with no structural parser, so a transcript was only knowledge-object text: no `asr` evidence block existed, the
//  transcript never reached "Scan readings to check", and its import receipt said "unreadable" while it was searchable.
//
//  This parser does NOT transcribe. It runs after the media loader on the same snapshot (ExistingParserPluginAdapter) and
//  takes the timecoded segments that one recognition produced (TranscriptHandOff): one `.transcriptSegment` block per line,
//  extraction method `asr`, locator = its time range, the text "[mm:ss] words" exactly as the transcript carries it (so a
//  cited answer still points at the moment), the language it was transcribed in and whether that language was known (the
//  case's or the person's) or only this Mac's. A recording with no timecoded segment (nothing recognised, a sound not
//  read, an engine with a flat transcript only) gets no block and is partial with the reason; its loader's text is kept.
//

import Foundation

public nonisolated struct MediaTranscriptStructuralParser: StructuralParser {
    public nonisolated var supportedTypes: Set<SourceType> {
        Set(SourceType.allCases.filter { $0.category == .audio || $0.category == .video })
    }
    public nonisolated var parserName: String { "media-asr-transcript" }
    public nonisolated var parserVersion: String { "2" }   // 2: wrong-script transcripts marked (2026-12-22)

    public nonisolated init() {}

    public func parse(data: Data, filename: String, type: SourceType, logicalSourceID: UUID,
                      sourceVersionID: UUID) async throws -> ParsedDocument {
        let documentID = UUID()
        let hash = StructuralDigest.sha256(data)
        let handOff = TranscriptHandOff.current
        let segments = (handOff?.segments ?? []).filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let language = handOff?.language
        let known = handOff?.languageKnown ?? false
        var blocks: [EvidenceBlock] = []
        // 2026-12-22 (format corpus): a transcript written in another script than its language's (Hindi in Latin letters)
        // is marked as possibly the wrong language — a person checks it (A3), and the receipt says so.
        let wrongScript = ReadingLanguages.writtenInAnotherScript(lines: segments.map(\.text), language: language)
        for (i, s) in segments.enumerated() {
            var attrs: [String: AnyCodable] = [TranscriptHandOff.confidenceKey: AnyCodable(.double(s.confidence))]
            if wrongScript { attrs[OCRLanguageReport.suspectKey] = AnyCodable(.bool(true)) }
            if let language {
                attrs[TranscriptHandOff.languageKey] = AnyCodable(.string(language))
                attrs[TranscriptHandOff.languageKnownKey] = AnyCodable(.bool(known))
            }
            blocks.append(EvidenceBlock(
                documentID: documentID, sourceVersionID: sourceVersionID, ordinal: i, kind: .transcriptSegment,
                rawText: "\(ASRSegment.timecode(s.start)) \(s.text)",
                locator: SourceLocator(transcriptStart: s.start, transcriptEnd: max(s.start, s.end)),
                extractionMethod: .asr, extractionConfidence: s.confidence > 0 ? s.confidence : 0.5,
                language: language, attributes: attrs))
        }
        var warnings: [ParserWarning] = []
        if wrongScript {
            warnings.append(ParserWarning(severity: .warning, code: "media.transcript_wrong_script",
                                          message: "The transcript is not written in its language's own script (the speech recogniser wrote it in Latin letters); a person checks it, and a keyword in the language's script will not find it."))
        }
        var metadata: [String: AnyCodable] = ["segmentCount": AnyCodable(.int(Int64(segments.count)))]
        if let language {
            metadata["transcriptLanguage"] = AnyCodable(.string(language))
            metadata["transcriptLanguageKnown"] = AnyCodable(.bool(known))
        }
        let status: ExtractionStatus
        if segments.isEmpty {
            status = .partial
            warnings.append(ParserWarning(severity: .warning, code: "media.no_timecoded_transcript",
                                          message: "No timecoded transcript was produced for this recording; nothing here was transcribed line by line."))
        } else if !known {
            // Transcribed in this Mac's language because the recording's language was not stated: kept, but not complete.
            status = .partial
            warnings.append(ParserWarning(severity: .warning, code: "media.language_not_known",
                                          message: "The recording's language was not known; it was transcribed in \(language ?? "this Mac's language"). Check it, or read it again in its language."))
        } else {
            status = .complete
        }
        return ParsedDocument(id: documentID, logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID,
                              filename: filename, detectedType: type, mimeType: nil, contentHash: hash,
                              metadata: metadata, blocks: blocks, warnings: warnings, extractionStatus: status)
    }
}
