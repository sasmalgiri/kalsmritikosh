//
//  TextLoader.swift
//  Kalsmritikosh
//
//  Plain-text, Markdown, and RTF. RTF uses NSAttributedString to peel
//  formatting; the others are decoded by the shared TextEncodingDecoder (D9).
//

import Foundation
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

public nonisolated struct TextLoader: Ingestor {
    public let supportedTypes: Set<SourceType> = [.txt, .markdown, .rtf]

    public nonisolated init() {}

    public func ingest(fileAt url: URL, type: SourceType) async throws -> KnowledgeObject {
        let data: Data
        // Unified path IN-27 (owner 2026-11-22, round 2) — not tested yet: C-6 size cap.
        try PlainTextSizeCap.check(url, kind: type.rawValue, limit: type == .rtf ? PlainTextSizeCap.maxRTFBytes : PlainTextSizeCap.maxBytes)
        do {
            // Speed PERF-24 (owner 2026-11-23) — not tested yet: a memory-mapped read (pages in on demand), not a heap copy.
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } catch {
            throw IngestorError.unreadable(url, underlying: error)
        }

        let content: String
        var encodingTag = "utf-8"
        // D9: a decode whose encoding was inferred (no BOM, not UTF-8) is recorded, and the read is partial.
        var encodingGuessed = false
        switch type {
        case .rtf:
            #if canImport(AppKit) || canImport(UIKit)   // RTF is read on iPhone/iPad too (2026-12-29: Mac-only before)
            if let attr = try? NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            ) {
                content = attr.string
                encodingTag = "rtf-attributed"
            } else {
                let decoded = TextEncodingDecoder.decode(data)
                content = decoded.text
                encodingTag = decoded.encoding
                encodingGuessed = decoded.isGuessed
            }
            #else
            let decoded = TextEncodingDecoder.decode(data)
            content = decoded.text
            encodingTag = decoded.encoding
            encodingGuessed = decoded.isGuessed
            #endif
        case .html, .xml:
            // Case bench 2026-10-24: html/xml reach this loader as the text-fallback reader, and the
            // decoded MARKUP used to become the KO's content — so every consumer of `content`
            // (incident/milestone event extraction, fetchContent readers) quoted `<p class="p1">…`
            // into answers. The content is the readable text instead: the SAME element texts the
            // structural parser cites, one per line. The original bytes are untouched.
            let decoded = TextEncodingDecoder.decode(data)
            content = Self.readableMarkupText(decoded: decoded.text, data: data, type: type)
            encodingTag = decoded.encoding
            encodingGuessed = decoded.isGuessed
        case .log where JournaldReader.isJournal(data):
            // Unified path SRC-12 (owner 2026-11-22, round 2) — not tested yet: a binary systemd journal.
            content = JournaldReader.text(from: data) ?? ""
            encodingTag = "systemd-journal"
        default:
            let decoded = TextEncodingDecoder.decode(data)
            content = decoded.text
            encodingTag = decoded.encoding
            encodingGuessed = decoded.isGuessed
        }

        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw IngestorError.empty(url)
        }

        // File-level binary guard. `.unknown`-type files (e.g. a `.3gp` video or
        // an opaque `attachment-*` blob from an mbox) get routed here and lossy-
        // decoded into mojibake dominated by the Unicode replacement character
        // (U+FFFD), which real text never contains at scale. Reject such content
        // so it is not ingested as garbage text chunks. Nothing is deleted — the
        // file record + ingest attempt are still tracked and the bytes on disk
        // are untouched; we simply decline to fabricate garbage from binary.
        // Verified on the real corpus: genuine text KOs sit at <1% replacement
        // chars, binary blobs at 10-30%, with an EMPTY gap between — a 5% cutoff
        // has zero false positives on real text.
        let scalarCount = content.unicodeScalars.count
        if scalarCount >= 200 {
            let replacements = content.unicodeScalars.reduce(0) { $0 + ($1 == "\u{FFFD}" ? 1 : 0) }
            if Double(replacements) / Double(scalarCount) > 0.05 {
                throw IngestorError.unreadable(url, underlying: NSError(
                    domain: "Kalsmritikosh.TextLoader", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "content is binary / undecodable (\(replacements) replacement chars in \(scalarCount)); not ingested as text"]
                ))
            }
        }

        var metadata: [String: AnyCodable] = [
            "filename": AnyCodable(.string(url.lastPathComponent)),
            "encoding": AnyCodable(.string(encodingTag))
        ]
        if encodingGuessed {
            metadata["encodingGuessed"] = AnyCodable(.bool(true))
            metadata["extractionStatus"] = AnyCodable(.string(ExtractionStatus.partial.rawValue))
            metadata["extractionPartial"] = AnyCodable(.bool(true))
        }
        return KnowledgeObject(
            sourceFile: url,
            sourceType: type,
            content: content,
            metadata: metadata
        )
    }

    /// The readable text of an HTML/XML document: its element texts (tags dropped, entities
    /// decoded, script/style/head skipped for HTML) joined by newlines — exactly the texts
    /// `StructuredTextStructuralParser` emits as evidence blocks. Well-formed XML goes through
    /// XMLParser (declared encoding, CDATA); malformed XML and all HTML through the tolerant scanner.
    /// HTML inline tags (`<span>`, `<b>`, `<a>` …) are unwrapped first: the scanner breaks a run at
    /// EVERY tag, and Cocoa HTML Writer wraps sentence pieces in `<span class="s1">`, so without
    /// this one sentence would be split across lines and sentence-level extractors would see halves.
    static func readableMarkupText(decoded: String, data: Data, type: SourceType) -> String {
        let texts: [String]
        if type == .xml {
            let parsed = StructuredTextStructuralParser.xmlElementTexts(data)
            texts = parsed.failure == nil
                ? parsed.texts.map(\.text)
                : StructuredTextStructuralParser.elementTexts(in: decoded, isHTML: false).map(\.text)
        } else {
            let unwrapped = decoded.replacingOccurrences(
                of: "</?(?:span|font|a|b|i|u|s|em|strong|small|big|sup|sub|abbr|code|mark|strike|tt|cite|q|time|kbd|var|dfn|label|wbr)\\b[^>]*>",
                with: "", options: [.regularExpression, .caseInsensitive])
            texts = StructuredTextStructuralParser.elementTexts(in: unwrapped, isHTML: true).map(\.text)
        }
        return texts.joined(separator: "\n")
    }
}
