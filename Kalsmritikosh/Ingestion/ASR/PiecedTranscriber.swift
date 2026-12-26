//
//  PiecedTranscriber.swift
//  Kalsmritikosh
//
//  P2 (owner 2026-12-06, "IDM and torrent wherever reading can benefit") — a long recording is transcribed in pieces:
//  cut into 5-minute ranges with a few seconds of overlap (the IDM way), the pieces transcribed a few at a time under the
//  transcription stage's permits (the torrent way), each piece's timecodes shifted back to the recording's own clock, the
//  words of each overlap kept once, and a failed piece retried alone. A piece that still fails leaves a stated gap
//  ("[not transcribed 12:00–17:00]"), never a silent hole; only when every piece fails does the recording fail. Short
//  recordings go to the engine whole, as before. On-device only: the pieces are temporary audio files on this Mac,
//  removed as soon as each is read.
//

import Foundation
#if canImport(AVFoundation)
import AVFoundation
#endif
import os

public struct PiecedTranscriber: AudioTranscribing {
    public let base: any AudioTranscribing
    public nonisolated var engineID: String { base.engineID }
    public nonisolated var segmentsAreAuthoritative: Bool { base.segmentsAreAuthoritative }

    /// Recordings longer than this are transcribed in pieces.
    public static let wholeUpTo: Double = 7 * 60
    public static let pieceSeconds: Double = 5 * 60
    public static let overlapSeconds: Double = 3
    /// Pieces read at once (on-device recognition is heavy; the stage permits bound it further).
    public static let width = 2

    public init(base: any AudioTranscribing) { self.base = base }

    /// One piece: the range read, and the part of it whose words are kept (the overlaps are read twice, kept once).
    public struct Piece: Sendable, Equatable {
        public let start: Double, end: Double, keepFrom: Double, keepTo: Double
    }

    /// The pieces of a recording `duration` seconds long.
    public static func pieces(duration: Double) -> [Piece] {
        guard duration > wholeUpTo else { return [Piece(start: 0, end: duration, keepFrom: 0, keepTo: duration)] }
        var out: [Piece] = [], from = 0.0
        while from < duration {
            let keepTo = min(duration, from + pieceSeconds)
            out.append(Piece(start: max(0, from - overlapSeconds), end: min(duration, keepTo + overlapSeconds), keepFrom: from, keepTo: keepTo))
            from = keepTo
        }
        return out
    }

    /// The pieces' segments on the recording's clock, each word kept once (a segment belongs to the piece its middle
    /// falls in), with a stated gap for each piece that could not be read.
    public static func merge(_ results: [(piece: Piece, segments: [ASRSegment]?)]) -> [ASRSegment] {
        var out: [ASRSegment] = []
        let lastKeepTo: Double = results.last?.piece.keepTo ?? -1
        for r in results {
            guard let segments = r.segments else {
                out.append(ASRSegment(start: r.piece.keepFrom, end: r.piece.keepTo,
                                      text: "[not transcribed \(clock(r.piece.keepFrom))–\(clock(r.piece.keepTo))]", confidence: 0))
                continue
            }
            for s in segments {
                let shifted = ASRSegment(start: s.start + r.piece.start, end: s.end + r.piece.start, text: s.text, confidence: s.confidence)
                let middle: Double = (shifted.start + shifted.end) / 2
                let inside: Bool = middle < r.piece.keepTo || r.piece.keepTo == lastKeepTo
                if middle >= r.piece.keepFrom && inside { out.append(shifted) }
            }
        }
        return out.sorted { $0.start < $1.start }
    }

    static func clock(_ s: Double) -> String {
        let t = Int(s.rounded(.down))
        if t >= 3600 { return String(format: "%d:%02d:%02d", t / 3600, (t / 60) % 60, t % 60) }
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    public func transcribe(audioAt url: URL) async throws -> String {
        guard let duration = await Self.duration(url), duration > Self.wholeUpTo else {
            return try await Self.wholeText(url, with: base)
        }
        return try await transcribeSegments(audioAt: url).map(\.text).joined(separator: " ")
    }

    public func transcribeSegments(audioAt url: URL) async throws -> [ASRSegment] {
        guard let duration = await Self.duration(url), duration > Self.wholeUpTo else {
            return try await Self.wholeSegments(url, with: base)
        }
        let plan: [Piece] = Self.pieces(duration: duration)
        let base: any AudioTranscribing = self.base
        // Kept in plain, explicitly typed steps: the inline closures this replaced stalled the Xcode 26.6 compiler on CI
        // (runs 47694153182 and 47705456182 never finished compiling this file's batch).
        let body: @Sendable (Piece) async throws -> [ASRSegment] = { piece in
            try await Self.transcribeWithRetry(piece, of: url, with: base)
        }
        let results: [Result<[ASRSegment], Error>] = await AdaptiveConcurrency.mapResults(plan, cap: Self.width, start: 1, body)
        var merged: [(piece: Piece, segments: [ASRSegment]?)] = []
        var missing = 0
        var firstError: Error?
        for (index, piece) in plan.enumerated() {
            switch results[index] {
            case .success(let segments):
                merged.append((piece: piece, segments: segments))
            case .failure(let error):
                missing += 1
                if firstError == nil { firstError = error }
                merged.append((piece: piece, segments: nil))
            }
        }
        if missing == plan.count, let firstError { throw firstError }
        if missing > 0 {
            KalsmritikoshLog.ingestion.error("Long recording: \(missing, privacy: .public) of \(plan.count, privacy: .public) piece(s) could not be transcribed; their times are marked in the transcript")
        }
        return Self.merge(merged)
    }

    /// One piece, retried once alone when it fails.
    private static func transcribeWithRetry(_ piece: Piece, of url: URL, with base: any AudioTranscribing) async throws -> [ASRSegment] {
        var lastError: Error?
        for _ in 0..<2 {
            do {
                return try await permittedPiece(piece, of: url, with: base)
            } catch {
                lastError = error
            }
        }
        throw lastError ?? ASRError("A piece of the recording could not be read.")
    }

    // Each permit closure sits alone in its own function — no loop, catch or early exit around it. The Xcode 26.6
    // compiler's ClosureLifetimeFixup pass never finished a closure passed to withPermit inside the retry loop
    // (CI compile watch, run 47832993308: swift-frontend in computeDominatedBoundaryBlocks for 8+ minutes).
    private static func permittedPiece(_ piece: Piece, of url: URL, with base: any AudioTranscribing) async throws -> [ASRSegment] {
        try await PipelineStages.withPermit(.transcribe) { try await transcribe(piece, of: url, with: base) }
    }

    private static func wholeText(_ url: URL, with base: any AudioTranscribing) async throws -> String {
        try await PipelineStages.withPermit(.transcribe) { try await base.transcribe(audioAt: url) }
    }

    private static func wholeSegments(_ url: URL, with base: any AudioTranscribing) async throws -> [ASRSegment] {
        try await PipelineStages.withPermit(.transcribe) { try await base.transcribeSegments(audioAt: url) }
    }

    /// The seconds a recording lasts (nil when it cannot be read as media).
    public static func duration(_ url: URL) async -> Double? {
        #if canImport(AVFoundation)
        guard let d = try? await AVURLAsset(url: url).load(.duration) else { return nil }
        let s = d.seconds
        return s.isFinite && s > 0 ? s : nil
        #else
        return nil
        #endif
    }

    /// The import time budget for a file: a recording gets about twice its length (at least 3 minutes); others `fallback`.
    public static func ingestBudget(for url: URL, fallback: Double) async -> Double {
        let ext = url.pathExtension.lowercased()
        guard ["mp3", "wav", "m4a", "aac", "aiff", "aif", "aifc", "caf", "flac", "3gp", "3gpp", "mp4", "m4v", "mov", "avi"].contains(ext),
              let d = await duration(url) else { return fallback }
        return max(fallback, d * 2 + 120)
    }

    private static func transcribe(_ piece: Piece, of url: URL, with base: any AudioTranscribing) async throws -> [ASRSegment] {
        #if canImport(AVFoundation)
        let asset = AVURLAsset(url: url)
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw ASRError("This recording could not be cut into pieces for transcription.")
        }
        export.timeRange = CMTimeRange(start: CMTime(seconds: piece.start, preferredTimescale: 600),
                                       end: CMTime(seconds: piece.end, preferredTimescale: 600))
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("kalsmritikosh-asr-piece-\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: out) }
        try await export.export(to: out, as: .m4a)
        return try await base.transcribeSegments(audioAt: out)
        #else
        throw ASRError("Speech framework unavailable on this platform.")
        #endif
    }
}
