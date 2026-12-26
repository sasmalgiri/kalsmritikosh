//
//  ParserFailureKind.swift
//  Kalsmritikosh
//
//  Format coverage D5 (2026-12-21) — why a file's reader failed, told apart where the remedy differs: a file that needs a
//  password, one protected in a way this app cannot open (an encrypted Word / Excel / PowerPoint package), a damaged file,
//  an empty (zero-byte) file and a kind of file the app does not read. Every parser failure used to be one "text failed"
//  with the same "Read again" for all of them, so the case list never reached "Needs a password" / "Damaged" / "Not
//  supported" and their remedies.
//
//  The kind is decided once, at ingest, from the reader's typed error, the file's size and (for Office files) the bytes'
//  envelope (ProtectedSourceProbe). It is written two ways: as the readiness condition of the text dimension (blocked /
//  encrypted, blocked / corrupt, unsupported — the evaluator then derives the completion state) and as the plain words that
//  start the failed attempt's detail ("needs a password — …"), which Needs attention and the import receipt read.
//

import Foundation

public nonisolated enum ParserFailureKind: String, Sendable, Equatable, CaseIterable {
    /// Password-protected in a way the app opens with the password (a PDF, a RAR / 7z archive).
    case passwordNeeded
    /// Password-protected in a way the app cannot open (an encrypted Office package): an unprotected copy is needed.
    case protectedCannotOpen
    /// The bytes are not a readable file of their type.
    case damaged
    /// The file has no bytes at all.
    case empty
    /// The app does not read this kind of file.
    case unsupported

    /// The plain words that start a failed attempt's recorded detail (English, stable: the reason is read back from them).
    public var detailPrefix: String {
        switch self {
        case .passwordNeeded: return "needs a password"
        case .protectedCannotOpen: return "needs a password this app cannot use (protected Office file)"
        case .damaged: return "the file is damaged"
        case .empty: return "the file is empty"
        case .unsupported: return "this kind of file is not supported"
        }
    }

    /// The recorded detail: the plain words, then the raw reader error (kept for the technical tooltip).
    public func detail(raw: String) -> String { "\(detailPrefix) — \(raw)" }

    /// The kind a recorded detail starts with (nil for any other failure).
    public static func fromDetail(_ detail: String?) -> ParserFailureKind? {
        guard let detail else { return nil }
        // Longest prefix first: "needs a password this app cannot use" also starts with "needs a password".
        return allCases.sorted { $0.detailPrefix.count > $1.detailPrefix.count }.first { detail.hasPrefix($0.detailPrefix) }
    }

    /// The readiness update for the text dimension (the evaluator derives encrypted / corrupt / unsupported from it).
    public var textReadinessUpdate: SourceReadinessDimensionUpdate {
        switch self {
        case .passwordNeeded, .protectedCannotOpen:
            return SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .blocked, action: .block,
                                                  condition: .encrypted, detail: detailPrefix)
        case .damaged, .empty:
            return SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .blocked, action: .block,
                                                  condition: .corrupt, detail: detailPrefix)
        case .unsupported:
            return SourceReadinessDimensionUpdate(dimension: .textExtraction, state: .unsupported, action: .markUnsupported,
                                                  detail: detailPrefix)
        }
    }

    /// Classify one reader failure. `sizeBytes` is the file's size; `snapshotURL` the bytes that were read (for the Office
    /// envelope check). nil: an ordinary failure (the reader failed on a readable file, a time limit, a busy Mac) — "Read
    /// again" may help.
    public static func classify(error: any Error, type: SourceType, sizeBytes: Int64?, snapshotURL: URL?) -> ParserFailureKind? {
        let text = String(describing: error)
        // A time limit or a missing snapshot is not a property of the file.
        if text.contains("Timeout") || text.contains("snapshotUnreadable") { return nil }
        if let sizeBytes, sizeBytes == 0 { return .empty }
        if text.contains("passwordProtected(") { return .passwordNeeded }
        // An OOXML document saved with a password is an OLE2 compound file, not a ZIP: the loader says "notAZIP".
        if ([.docx, .xlsx, .pptx] as [SourceType]).contains(type), let snapshotURL {
            switch ProtectedSourceProbe.classify(fileAt: snapshotURL, type: type).state {
            case .unsupportedEncryption: return .protectedCannotOpen
            case .passwordNeeded, .wrongPassword: return .passwordNeeded
            case .corrupt: return .damaged
            default: break
            }
        }
        if type == .unknown || text.contains("unsupportedType(") { return .unsupported }
        if text.contains("notAZIP") || text.contains("unreadable(") || text.lowercased().contains("corrupt") { return .damaged }
        return nil
    }
}
