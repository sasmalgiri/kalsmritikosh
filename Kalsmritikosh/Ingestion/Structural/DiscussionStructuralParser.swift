//
//  DiscussionStructuralParser.swift
//  Kalsmritikosh
//
//  DISC-1 — the ONE parser for every discussion platform. It never knows which
//  platform it is reading: DiscussionExportRegistry picks a mapper, the mapper
//  produces DiscussionRecords, and this turns records into typed blocks. Adding
//  Discord or Reddit adds a mapper, not a parser.
//
//  Structure emitted, grouped by thread:
//    .sectionHeading   one per thread — title, message count, date span
//    .discussionMessage one per utterance — "author (time): body", located by
//                       thread and record id, with the reply target in attributes
//
//  Threads are ordered by their earliest message and messages within a thread by
//  time, so the archive reads as conversations in the order they happened. Ties
//  break on record id, because two messages in the same second must still have a
//  fixed order or citations renumber on re-ingest.
//

import Foundation
import CryptoKit

public nonisolated struct DiscussionStructuralParser: StructuralParser {
    public nonisolated var supportedTypes: Set<SourceType> { [.discussionExport, .chatExport] }
    public nonisolated var parserName: String { "discussion-export" }
    /// "2" (G3): message blocks may carry recipients / direction / call duration /
    /// call status, so a ledger read by "1" is stale and can be re-read in place.
    public nonisolated var parserVersion: String { "2" }

    private let registry: DiscussionExportRegistry

    public nonisolated init(registry: DiscussionExportRegistry = .standard) {
        self.registry = registry
    }

    public func parse(
        data: Data, filename: String, type: SourceType,
        logicalSourceID: UUID, sourceVersionID: UUID
    ) async throws -> ParsedDocument {
        let documentID = UUID()
        let hash = StructuralDigest.sha256(data)   // Speed PERF-24 (owner 2026-11-23) — not tested yet: the intake digest when these are its bytes
        var blocks: [EvidenceBlock] = []
        var warnings: [ParserWarning] = []

        func add(_ kind: EvidenceBlockKind, _ raw: String, path: [String],
                 attributes: [String: AnyCodable] = [:]) {
            blocks.append(EvidenceBlock(
                documentID: documentID, sourceVersionID: sourceVersionID,
                ordinal: blocks.count, kind: kind, rawText: raw,
                locator: SourceLocator(sectionPath: path), attributes: attributes))
        }

        func document(_ status: ExtractionStatus) -> ParsedDocument {
            ParsedDocument(
                id: documentID, logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID,
                // Format coverage 2026-12-21: a chat export (WhatsApp "_chat.txt" / "WhatsApp Chat - X.txt") keeps its own
                // type — the parser executor refuses a document whose type differs from the request's (sourceTypeMismatch),
                // so every WhatsApp export failed to read.
                filename: filename, detectedType: type == .chatExport ? .chatExport : .discussionExport,
                mimeType: "application/vnd.kalsmritikosh.discussion-export",
                contentHash: hash, blocks: blocks, warnings: warnings, extractionStatus: status)
        }

        guard !data.isEmpty else {
            warnings.append(ParserWarning(severity: .warning, code: "discussion.empty",
                                          message: "File is zero bytes."))
            return document(.empty)
        }
        // Format coverage D10 (2026-12-21): a chat export (typed by its name) whose lines match no known shape is read as
        // plain text — partial, with the reason — instead of failing as corrupt.
        func plainTextFallback(_ reason: String) async throws -> ParsedDocument {
            let plain = try await PlainTextStructuralParser().parse(
                data: data, filename: filename, type: .txt,
                logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID)
            var fallbackWarnings = plain.warnings
            fallbackWarnings.append(ParserWarning(severity: .warning, code: "chatexport.read_as_plain_text",
                message: "\(reason) The file was read as plain text: its words are searchable, but messages, senders and times were not separated."))
            return ParsedDocument(
                id: plain.id, logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID,
                filename: filename, detectedType: type, mimeType: "text/plain", contentHash: plain.contentHash,
                metadata: plain.metadata, blocks: plain.blocks, warnings: fallbackWarnings,
                extractionStatus: plain.blocks.isEmpty ? .empty : .partial)
        }

        guard let mapper = registry.mapper(filename: filename, data: data) else {
            if type == .chatExport {
                return try await plainTextFallback("No WhatsApp, Signal or Slack message line was recognised.")
            }
            // Recognized as a discussion export by name but no mapper claims the
            // content. Named honestly so the gap is visible, never guessed at.
            warnings.append(ParserWarning(severity: .error, code: "discussion.no_mapper",
                message: "No platform mapper claims \"\(filename)\". Known platforms: "
                       + registry.platforms.joined(separator: ", ") + "."))
            return document(.corrupt)
        }

        let export = mapper.map(data: data, filename: filename)
        if export.records.isEmpty, type == .chatExport {
            return try await plainTextFallback("No messages were found.")
        }
        warnings.append(contentsOf: export.warnings)
        guard !export.records.isEmpty else {
            warnings.append(ParserWarning(severity: .warning, code: "discussion.no_records",
                message: "\(export.platform) export decoded but contained no messages."))
            return document(.empty)
        }

        add(.documentHeader,
            "\(export.platform) export \"\(export.artifact)\": \(export.records.count) record(s)",
            path: [export.platform, export.artifact],
            attributes: [
                "platform": AnyCodable(.string(export.platform)),
                "mapper": AnyCodable(.string(mapper.mapperVersion)),
                "recordCount": AnyCodable(.int(Int64(export.records.count)))
            ])

        // Group into threads. Records with no thread id share one bucket, labelled
        // as such rather than pretending each is its own conversation.
        let unthreadedKey = "\u{0}unthreaded"
        var threads: [String: [DiscussionRecord]] = [:]
        for record in export.records {
            threads[record.threadID ?? unthreadedKey, default: []].append(record)
        }

        let ordered = threads.sorted { lhs, rhs in
            let l = lhs.value.compactMap(\.timestamp).min()
            let r = rhs.value.compactMap(\.timestamp).min()
            switch (l, r) {
            case let (l?, r?) where l != r: return l < r
            // Undated threads sort last, then by key, so the order is total.
            case (nil, _?): return false
            case (_?, nil): return true
            default: return lhs.key < rhs.key
            }
        }

        for (key, unsorted) in ordered {
            let records = unsorted.sorted { a, b in
                switch (a.timestamp, b.timestamp) {
                case let (x?, y?) where x != y: return x < y
                case (nil, _?): return false
                case (_?, nil): return true
                default: return a.recordID < b.recordID
                }
            }
            let title = records.first?.threadTitle
                ?? (key == unthreadedKey ? "(no thread recorded)" : key)
            let dates = records.compactMap(\.timestamp)
            var heading = "\(export.platform) — \(title): \(records.count) message(s)"
            if let first = dates.min(), let last = dates.max() {
                heading += first == last
                    ? ", \(Self.iso8601.string(from: first))"
                    : ", \(Self.iso8601.string(from: first)) to \(Self.iso8601.string(from: last))"
            }
            let threadPath = [export.platform, title]
            add(.sectionHeading, heading, path: threadPath, attributes: [
                "platform": AnyCodable(.string(export.platform)),
                "threadID": AnyCodable(.string(key == unthreadedKey ? "" : key)),
                "messageCount": AnyCodable(.int(Int64(records.count)))
            ])

            for record in records {
                var line = record.citedAuthor
                if let when = record.timestamp { line += " (\(Self.iso8601.string(from: when)))" }
                if record.kind == .reply, let parent = record.parentID {
                    line += " replying to \(parent)"
                }
                line += ": \(record.body)"

                var attributes: [String: AnyCodable] = [
                    "platform": AnyCodable(.string(record.platform)),
                    "kind": AnyCodable(.string(record.kind.rawValue)),
                    "recordID": AnyCodable(.string(record.recordID))
                ]
                if let parent = record.parentID { attributes["parentID"] = AnyCodable(.string(parent)) }
                if let author = record.authorID { attributes["authorID"] = AnyCodable(.string(author)) }
                if let handle = record.authorHandle { attributes["authorHandle"] = AnyCodable(.string(handle)) }
                if let when = record.timestamp {
                    attributes["timestamp"] = AnyCodable(.string(Self.iso8601.string(from: when)))
                }
                if let link = record.permalink { attributes["permalink"] = AnyCodable(.string(link)) }
                // G3 — call & message facts, written only when the mapper had them.
                if !record.recipients.isEmpty {
                    attributes["recipients"] = AnyCodable(.array(record.recipients.map { .string($0) }))
                }
                if let direction = record.direction { attributes["direction"] = AnyCodable(.string(direction)) }
                if let seconds = record.durationSeconds {
                    attributes["durationSeconds"] = AnyCodable(.int(Int64(seconds)))
                }
                if let status = record.callStatus { attributes["callStatus"] = AnyCodable(.string(status)) }

                add(.discussionMessage, line,
                    path: threadPath + [record.recordID], attributes: attributes)
            }
        }

        let status: ExtractionStatus = warnings.isEmpty ? .complete : .partial
        return document(status)
    }

    private nonisolated static let iso8601: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
}
