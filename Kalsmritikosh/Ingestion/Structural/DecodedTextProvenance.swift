//
//  DecodedTextProvenance.swift
//  Kalsmritikosh
//
//  Format coverage D9 (2026-12-21): how a plain-text structural parser records the encoding the shared
//  `TextEncodingDecoder` (SyncCore) chose. The encoding goes into the parsed document's metadata; a guessed encoding (no
//  byte-order mark, not UTF-8 — e.g. Shift_JIS or Windows-1252) adds a warning, and the parser reports the read partial,
//  never complete: the words are readable and searchable, but the encoding was inferred.
//

import Foundation

extension TextEncodingDecoder.Decoded {
    /// `encoding` (always) and `encodingGuessed` (when guessed) for `ParsedDocument.metadata` / a knowledge object.
    nonisolated var provenanceMetadata: [String: AnyCodable] {
        var m: [String: AnyCodable] = ["encoding": AnyCodable(.string(encoding))]
        if isGuessed { m["encodingGuessed"] = AnyCodable(.bool(true)) }
        return m
    }

    /// The warning a guessed decode adds (nil for a certain one).
    nonisolated var encodingWarning: ParserWarning? {
        guard isGuessed else { return nil }
        return ParserWarning(
            severity: .warning,
            code: isLossy ? "text.encoding_unknown" : "text.encoding_guessed",
            message: isLossy
                ? "The text encoding could not be recognised; unreadable characters were replaced."
                : "No encoding was declared; the text was read as \(encoding). Check that the characters look right.")
    }

    /// `status` downgraded to partial when the encoding was guessed (empty/failed states are kept).
    nonisolated func adjusted(_ status: ExtractionStatus) -> ExtractionStatus {
        (isGuessed && status == .complete) ? .partial : status
    }
}
