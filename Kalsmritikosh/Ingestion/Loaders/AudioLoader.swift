//
//  AudioLoader.swift
//  Kalsmritikosh
//
//  Apple Speech transcription at ingest. WhisperKit can swap in later as
//  another SpeechTranscriber implementation behind the same protocol.
//

import Foundation
#if canImport(AVFoundation)
import AVFoundation
#endif

public nonisolated struct AudioLoader: Ingestor {
    public let supportedTypes: Set<SourceType> = [.mp3, .wav, .m4a, .aac, .aiff, .caf, .flac, .threegp]
    public let primaryLane: ResourceLane = .neuralEngine // SFSpeechRecognizer
    private let transcriber: any AudioTranscribing

    public nonisolated init(transcriber: any AudioTranscribing) {
        self.transcriber = transcriber
    }

    public func ingest(fileAt url: URL, type: SourceType) async throws -> KnowledgeObject {
        var meta: [String: AnyCodable] = [
            "filename": AnyCodable(.string(url.lastPathComponent)),
            "loader": AnyCodable(.string(transcriber.engineID))
        ]
        #if canImport(AVFoundation)
        let asset = AVURLAsset(url: url)
        let duration = try? await asset.load(.duration).seconds
        if let duration { meta["durationSeconds"] = AnyCodable(.double(duration)) }
        #endif

        var content = ""
        var confidence = Confidence.low
        do {
            // Prefer timecoded segments so a cited answer can point at the exact
            // moment ("at 12:34"). Engines without segment support return [] and
            // we fall back to the flat transcript — a single pass either way.
            let segments = try await transcriber.transcribeSegments(audioAt: url)
            if segments.isEmpty && !transcriber.segmentsAreAuthoritative {   // Speed PERF-24 (owner 2026-11-23) — not tested yet: no second recognition
                content = try await transcriber.transcribe(audioAt: url)
            } else {
                content = segments.timecodedTranscript()
                meta["transcriptTimecoded"] = AnyCodable(.bool(true))
                meta["segmentCount"] = AnyCodable(.int(Int64(segments.count)))
                // D8 (2026-12-21) — the same segments become the recording's `asr` evidence blocks (no second recognition).
                TranscriptHandOff.current?.deposit(segments)
            }
            if let handOff = TranscriptHandOff.current, let language = handOff.language {
                meta["transcriptLanguage"] = AnyCodable(.string(language))
                meta["transcriptLanguageKnown"] = AnyCodable(.bool(handOff.languageKnown))
            }
            confidence = content.isEmpty ? .low : .high
        } catch {
            meta["asrError"] = AnyCodable(.string("\(error)"))
        }

        return KnowledgeObject(
            sourceFile: url,
            sourceType: type,
            content: content.isEmpty ? "[audio: transcription unavailable]" : content,
            metadata: meta,
            confidence: confidence
        )
    }
}
