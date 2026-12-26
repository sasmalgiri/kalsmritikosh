//
//  UnreadSourceReason.swift
//  Kalsmritikosh
//
//  Smart-map S14 (QA-15) — why a source version the app holds produced no readable text (a failed scan, an
//  unsupported or damaged file), in the words the case intake list uses. One place, so the workspace picker, the
//  case map and the brief name the same reason. Reads only; never empty (an unknown reason is said as such).
//

import Foundation
import os

public nonisolated enum UnreadSourceReason {

    /// Said when the version has no readiness record to explain it.
    public static let noRecord = "no text could be read from it (no reading record says why)"

    /// The reason for each version, from its readiness record (the intake list's stage and detail).
    public static func reasons(for versions: Set<UUID>, database: Database) async -> [UUID: String] {
        guard !versions.isEmpty else { return [:] }
        let readiness = SourceReadinessRepository(database: database)
        var out: [UUID: String] = [:]
        for v in versions.sorted(by: { $0.uuidString < $1.uuidString }) {
            let snapshot: SourceReadinessSnapshot?
            do {
                snapshot = try await readiness.snapshot(sourceVersionID: v)
            } catch let e as SourceReadinessError {
                if case .aggregateNotFound(_) = e { snapshot = nil } else {
                    KalsmritikoshLog.app.error("Unread source reason: readiness unreadable: \(String(describing: e), privacy: .public)")
                    snapshot = nil
                }
            } catch {
                KalsmritikoshLog.app.error("Unread source reason: readiness unreadable: \(error.localizedDescription, privacy: .public)")
                snapshot = nil
            }
            out[v] = text(snapshot: snapshot)
        }
        return out
    }

    /// The reason for one readiness snapshot of a version that holds no text.
    public static func text(snapshot: SourceReadinessSnapshot?) -> String {
        guard snapshot != nil else { return noRecord }
        let (stage, detail) = CaseIntakeStages.stage(snapshot: snapshot, hasLedgerText: false)
        let head = stage.label.prefix(1).lowercased() + stage.label.dropFirst()
        return detail.map { "\(head) (\($0))" } ?? head
    }

    // MARK: GUI walk 2026-11-13 D5 — one plain-words reason for a failed reading, on every screen

    /// Said when the reading failed and nothing more specific is known: the parser produced no text.
    public static let noTextRead = "no text could be read from it"

    /// The plain words for the reading step that failed (a readiness limitation). Internal step names such as
    /// "metadataExtraction" are never shown: anything but text recognition or transcription is "no text could be read".
    public static func failureDetail(dimension: SourceReadinessDimension?) -> String {
        switch dimension {
        case .ocr?: return "text recognition (OCR) failed"
        case .transcription?: return "transcription failed"
        default: return noTextRead
        }
    }

    /// The same reason, from a failed reading attempt's technical stage and detail (the Evidence screen's list). The
    /// stage and detail stay available as technical details; the label is this sentence, so the Evidence screen, the
    /// Add-sources sheet and the case overview say the same thing for the same file.
    public static func failureReason(stage: String?, detail: String?) -> String {
        "reading failed (\(failureDetail(stage: stage, detail: detail)))"
    }

    /// Format coverage D16 (2026-12-21): a raw reader error for the TECHNICAL tooltip only — every file URL and absolute
    /// path in it (the private staging copy "…/kalsmritikosh-staging/intake-…/x.pdf") is cut to the file's own name, so no
    /// staging or home path is ever shown. Capped at 300 characters; nil when there is nothing.
    public static func technicalDetail(_ detail: String?) -> String? {
        guard let detail, !detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var out = detail
        // file:///…/name and /abs/olute/…/name → name (stops at whitespace, quotes, brackets, commas).
        for pattern in ["file://[^\\s\"'(),]+", "(?<![\\w.:])/(?:[^\\s\"'(),/]+/)+[^\\s\"'(),/]+"] {
            guard let re = try? NSRegularExpression(pattern: pattern) else { continue }
            let ns = out as NSString
            var result = ""
            var last = 0
            for m in re.matches(in: out, range: NSRange(location: 0, length: ns.length)) {
                result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                let raw = ns.substring(with: m.range)
                let path = raw.hasPrefix("file://") ? (URL(string: raw)?.path ?? String(raw.dropFirst(7))) : raw
                result += (path as NSString).lastPathComponent.removingPercentEncoding ?? (path as NSString).lastPathComponent
                last = m.range.location + m.range.length
            }
            result += ns.substring(from: last)
            out = result
        }
        return out.count > 300 ? String(out.prefix(300)) + "…" : out
    }

    static func failureDetail(stage: String?, detail: String?) -> String {
        // Format coverage D5: the kind the reader's failure was classified as at ingest says it first.
        switch ParserFailureKind.fromDetail(detail) {
        case .passwordNeeded?: return "it needs a password"
        case .protectedCannotOpen?: return "it is password-protected in a way this app cannot open"
        case .damaged?: return "the file is damaged"
        case .empty?: return "the file is empty"
        case .unsupported?: return "this kind of file is not supported"
        case nil: break
        }
        let text = (detail ?? "").lowercased()
        let step = (stage ?? "").lowercased()
        if text.contains("timeout") || text.contains("timed out") { return "it took longer than the time allowed" }
        if text.contains("password") || text.contains("encrypted") { return "it needs a password" }
        if text.contains("corrupt") || text.contains("damaged") || text.contains("notazip") { return "the file is damaged" }
        if step == "router" || text.contains("unsupported") || text.contains("generic-text-fallback") { return "this kind of file is not supported" }
        if text.contains("ocr") || text.contains("vision") || text.contains("recogni") { return failureDetail(dimension: .ocr) }
        if text.contains("transcri") { return failureDetail(dimension: .transcription) }
        // A reader that could not open the bytes at all (an attempt recorded before D5 classified it).
        if text.contains("unreadable(") { return "the file is damaged" }
        return noTextRead
    }

    /// Format coverage D5 — what a person can do about a failed reading in Sources ▸ Needs attention. "Read again" and
    /// "Read with AI" are offered only where they can help (a reader failure on a readable file); a locked, damaged, empty
    /// or unsupported file gets its own remedy instead.
    public enum Remedy: String, Sendable, Equatable, CaseIterable {
        /// Open the password sheet for the exact version (a PDF, a RAR / 7z archive).
        case enterPassword
        /// Ask whoever supplied it for a copy (a better, unprotected or readable one), as a case evidence request.
        case requestCopy
        case readAgain
        case readWithAI
    }

    /// The file types "Read with AI" can send as page pictures.
    public static let pictureReadableExtensions: Set<String> = ["pdf", "png", "jpg", "jpeg", "tif", "tiff", "heic", "gif", "bmp", "webp"]

    /// The remedies for one failed attempt, in the order they are shown. Pure.
    public static func remedies(stage: String?, detail: String?, fileExtension: String, hasVersion: Bool) -> [Remedy] {
        switch failureKind(stage: stage, detail: detail) {
        case .passwordNeeded?: return hasVersion ? [.enterPassword, .requestCopy] : [.requestCopy]
        case .protectedCannotOpen?, .damaged?, .empty?, .unsupported?: return [.requestCopy]
        case nil:
            var out: [Remedy] = [.readAgain]
            if pictureReadableExtensions.contains(fileExtension.lowercased()) { out.append(.readWithAI) }
            return out
        }
    }

    /// The failure's kind: as classified at ingest, else inferred from the words of an older attempt's detail.
    public static func failureKind(stage: String?, detail: String?) -> ParserFailureKind? {
        if let kind = ParserFailureKind.fromDetail(detail) { return kind }
        switch failureDetail(stage: stage, detail: detail) {
        case "it needs a password": return .passwordNeeded
        case "the file is damaged": return .damaged
        case "this kind of file is not supported": return .unsupported
        default: return nil
        }
    }
}
