//
//  VideoLoader.swift
//  Kalsmritikosh
//
//  Extracts the audio track, sends it to the SpeechTranscriber, persists
//  the transcript as the KnowledgeObject content. Falls back to metadata
//  only if extraction fails.
//
//  Owner 2026-12-12: also AVI, Matroska (.mkv) and WebM. When the sound cannot be read on this Mac — macOS cannot open the
//  container (Matroska, WebM), cannot take the sound out of it, or the speech recognition fails — the document's text is a
//  plain line saying so (`MediaSoundNotRead`), with what could be read of the file (its kind, length, tracks), never a
//  silent placeholder; the file's status reads "Sound not read on this Mac".
//

import Foundation
import OSLog
#if canImport(AVFoundation)
import AVFoundation
#endif

public nonisolated struct VideoLoader: Ingestor {
    public let supportedTypes: Set<SourceType> = [.mp4, .mov, .avi, .mkv, .webm]
    public let primaryLane: ResourceLane = .neuralEngine // SFSpeechRecognizer over the audio track
    private let transcriber: any AudioTranscribing

    public nonisolated init(transcriber: any AudioTranscribing) {
        self.transcriber = transcriber
    }

    public func ingest(fileAt url: URL, type: SourceType) async throws -> KnowledgeObject {
        var meta: [String: AnyCodable] = [
            "filename": AnyCodable(.string(url.lastPathComponent)),
            "loader": AnyCodable(.string("video-asr:\(transcriber.engineID)"))
        ]
        var content = ""
        var confidence = Confidence.low
        var notRead: MediaSoundNotRead.Reason?

        // Matroska and WebM: macOS cannot open them; the container's own header is read instead.
        if type == .mkv || type == .webm {
            let info = MatroskaInfo.read(url)
            MediaSoundNotRead.describe(info, into: &meta)
            notRead = .containerNotOpenable
        } else {
            #if canImport(AVFoundation)
            let asset = AVURLAsset(url: url)
            if let duration = try? await asset.load(.duration).seconds {
                meta["durationSeconds"] = AnyCodable(.double(duration))
            }
            if let audioURL = try? await exportAudio(from: asset, original: url) {
                defer { try? FileManager.default.removeItem(at: audioURL) }
                do {
                    // Prefer timecoded segments so a cited answer can point at the
                    // exact moment in the recording; fall back to the flat transcript
                    // when the engine can't produce timings.
                    let segments = try await transcriber.transcribeSegments(audioAt: audioURL)
                    if segments.isEmpty && !transcriber.segmentsAreAuthoritative {   // Speed PERF-24 (owner 2026-11-23) — not tested yet: no second recognition
                        content = try await transcriber.transcribe(audioAt: audioURL)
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
                    notRead = .recognitionFailed
                }
            } else {
                notRead = .soundNotExtracted
            }
            #else
            notRead = .containerNotOpenable
            #endif
        }

        if let notRead {
            meta[MediaSoundNotRead.metadataKey] = AnyCodable(.string(notRead.rawValue))
            content = MediaSoundNotRead.line(fileName: url.lastPathComponent, type: type, reason: notRead, metadata: meta)
            confidence = .low
        }

        return KnowledgeObject(
            sourceFile: url,
            sourceType: type,
            content: content.isEmpty ? "[video: transcription unavailable]" : content,
            metadata: meta,
            confidence: confidence
        )
    }

    #if canImport(AVFoundation)
    private func exportAudio(from asset: AVURLAsset, original: URL) async throws -> URL? {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("kalsmritikosh-asr-\(UUID().uuidString).m4a")
        guard let export = AVAssetExportSession(
            asset: asset,
            presetName: AVAssetExportPresetAppleM4A
        ) else { return nil }
        // macOS 15+ async throwing export API (replaces the deprecated
        // outputURL/outputFileType + export() + status dance).
        do {
            try await export.export(to: outputURL, as: .m4a)
            return outputURL
        } catch {
            KalsmritikoshLog.knowledge.error("VideoLoader: audio export failed for \(original.lastPathComponent, privacy: .private) — \(String(describing: error), privacy: .public)")
            return nil
        }
    }
    #endif
}
