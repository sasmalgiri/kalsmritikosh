//
//  MediaSoundNotRead.swift
//  Kalsmritikosh
//
//  Owner 2026-12-12 — a video whose sound could not be read on this Mac is kept as a known document with what could be
//  read of it, and its text says plainly that its sound was not read and why. Never silent: the line starts with a fixed
//  marker the Sources list reads to show "Sound not read on this Mac" instead of "Transcribed".
//

import Foundation

public nonisolated enum MediaSoundNotRead {
    /// Why the sound was not read.
    public enum Reason: String, Sendable, CaseIterable {
        /// macOS cannot open the file's container (Matroska, WebM).
        case containerNotOpenable
        /// macOS opened the file but could not take its sound out.
        case soundNotExtracted
        /// The sound was taken out but the speech recognition on this Mac did not finish.
        case recognitionFailed
    }

    /// The fixed first words of the document's text (the record is English, like every transcript's metadata).
    public static let marker = "[Sound not read on this Mac]"
    /// The KnowledgeObject metadata key carrying the reason.
    public static let metadataKey = "soundNotRead"

    /// True when a document's text (or its preview) is this line.
    public static func isMarked(_ text: String) -> Bool { text.hasPrefix(marker) }

    /// Record what the container header said (kind, length, tracks) in the document's metadata.
    public static func describe(_ info: MatroskaInfo?, into meta: inout [String: AnyCodable]) {
        guard let info else { return }
        if let doc = info.docType { meta["container"] = AnyCodable(.string(doc)) }
        if let d = info.durationSeconds { meta["durationSeconds"] = AnyCodable(.double(d)) }
        if !info.tracks.isEmpty {
            let list = info.tracks.map { $0.codec.isEmpty ? $0.kind : "\($0.kind) (\($0.codec))" }
            meta["tracks"] = AnyCodable(.string(list.joined(separator: ", ")))
        }
    }

    static func formatName(_ type: SourceType) -> String {
        switch type {
        case .mkv: return "Matroska (.mkv)"
        case .webm: return "WebM"
        case .avi: return "AVI"
        case .mov: return "QuickTime (.mov)"
        default: return "MPEG-4"
        }
    }

    static func why(_ reason: Reason, _ type: SourceType) -> String {
        switch reason {
        case .containerNotOpenable:
            return "macOS cannot open the \(formatName(type)) format, so it was not transcribed"
        case .soundNotExtracted:
            return "macOS opened the file but could not take its sound out, so it was not transcribed"
        case .recognitionFailed:
            return "the speech recognition on this Mac did not finish"
        }
    }

    /// A length in plain words: "1 h 2 min 5 s", "1 min 32 s", "4 s".
    static func length(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        var parts: [String] = []
        if h > 0 { parts.append("\(h) h") }
        if h > 0 || m > 0 { parts.append("\(m) min") }
        parts.append("\(s) s")
        return parts.joined(separator: " ")
    }

    /// The document's text: the marker, what happened and why, and what could be read of the file.
    public static func line(fileName: String, type: SourceType, reason: Reason, metadata: [String: AnyCodable]) -> String {
        var facts: [String] = []
        if case .double(let d)? = metadata["durationSeconds"]?.value, d.isFinite, d > 0 { facts.append("length \(length(d))") }
        if case .string(let t)? = metadata["tracks"]?.value { facts.append("tracks: \(t)") }
        let read = facts.isEmpty ? "" : " Read from the file: \(formatName(type)) video, \(facts.joined(separator: "; "))."
        let head = "\(marker) Video file “\(fileName)”: its sound could not be read on this Mac — \(why(reason, type))."
        return head + " The file is kept as it is; open it in another app to watch or listen." + read
    }
}
