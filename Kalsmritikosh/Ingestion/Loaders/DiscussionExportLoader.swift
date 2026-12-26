//
//  DiscussionExportLoader.swift
//  Kalsmritikosh
//
//  DISC-1 — searchable-text surface for a discussion export, ONE KnowledgeObject
//  PER THREAD. That grouping is the point: a conversation is the unit a person
//  asks about, and keeping a thread whole means retrieval returns the exchange
//  rather than one orphaned comment. A platform export holding thousands of
//  threads becomes thousands of objects, the same way an mbox becomes one object
//  per message.
//

import Foundation
import os

public nonisolated struct DiscussionExportLoader: Ingestor {
    /// Injected, NOT fixed. `.chatExport` is an opt-in adapter, so a loader that
    /// claimed it unconditionally would open that gate by existing — the registry
    /// decides ownership purely from which loaders are present. Default is the
    /// ungated type only.
    public let supportedTypes: Set<SourceType>

    private let registry: DiscussionExportRegistry

    public nonisolated init(registry: DiscussionExportRegistry = .standard,
                            supportedTypes: Set<SourceType> = [.discussionExport]) {
        self.registry = registry
        self.supportedTypes = supportedTypes
    }

    public func ingest(fileAt url: URL, type: SourceType) async throws -> KnowledgeObject {
        let objects = try await ingestMany(fileAt: url, type: type)
        guard let first = objects.first else { throw IngestorError.empty(url) }
        return first
    }

    public func ingestMany(fileAt url: URL, type: SourceType) async throws -> [KnowledgeObject] {
        let data: Data
        // Unified path IN-27 (owner 2026-11-22, round 2) — not tested yet: C-6 size cap.
        try PlainTextSizeCap.check(url, kind: "discussion export")
        // Speed PERF-24 (owner 2026-11-23) — not tested yet: a memory-mapped read (pages in on demand), not a heap copy.
        do { data = try Data(contentsOf: url, options: .mappedIfSafe) }
        catch { throw IngestorError.unreadable(url, underlying: error) }

        let filename = url.lastPathComponent
        guard let mapper = registry.mapper(filename: filename, data: data) else {
            // Format coverage D10 (2026-12-21): a chat export (typed by its name) whose lines match no known shape is
            // still text — read it as plain text so its words are readable and searchable, never "unreadable".
            if type == .chatExport { return [try await Self.plainTextFallback(url, type: type)] }
            throw IngestorError.unreadable(url, underlying: NSError(
                domain: "Kalsmritikosh.DiscussionExportLoader", code: 1,
                userInfo: [NSLocalizedDescriptionKey:
                            "no platform mapper claims \"\(filename)\""]))
        }
        let export = mapper.map(data: data, filename: filename)
        guard !export.records.isEmpty else {
            if type == .chatExport { return [try await Self.plainTextFallback(url, type: type)] }
            throw IngestorError.empty(url)
        }

        let unthreaded = "\u{0}unthreaded"
        var threads: [String: [DiscussionRecord]] = [:]
        for record in export.records {
            threads[record.threadID ?? unthreaded, default: []].append(record)
        }

        var objects: [KnowledgeObject] = []
        for key in threads.keys.sorted() {
            let records = (threads[key] ?? []).sorted { a, b in
                switch (a.timestamp, b.timestamp) {
                case let (x?, y?) where x != y: return x < y
                case (nil, _?): return false
                case (_?, nil): return true
                default: return a.recordID < b.recordID
                }
            }
            let title = records.first?.threadTitle
                ?? (key == unthreaded ? "(no thread recorded)" : key)

            var lines = ["\(export.platform) — \(title) (\(records.count) message(s)):"]
            for record in records {
                var line = record.citedAuthor
                if let when = record.timestamp { line += " (\(Self.iso8601.string(from: when)))" }
                if record.kind == .reply, let parent = record.parentID {
                    line += " replying to \(parent)"
                }
                lines.append(line + ": " + record.body)
            }

            var meta: [String: AnyCodable] = [
                "filename": AnyCodable(.string(filename)),
                "loader": AnyCodable(.string("discussion-export")),
                "platform": AnyCodable(.string(export.platform)),
                "threadTitle": AnyCodable(.string(title)),
                "messageCount": AnyCodable(.int(Int64(records.count)))
            ]
            if key != unthreaded { meta["threadID"] = AnyCodable(.string(key)) }
            if let first = records.compactMap(\.timestamp).min() {
                meta["threadStart"] = AnyCodable(.string(Self.iso8601.string(from: first)))
            }

            objects.append(KnowledgeObject(
                sourceFile: url, sourceType: type,
                content: lines.joined(separator: "\n"),
                metadata: meta,
                confidence: export.warnings.isEmpty ? .high : .medium))
        }
        return objects
    }

    /// D10 — the chat export's words as plain text (TextLoader: shared decoder, binary guard), labelled as such.
    private nonisolated static func plainTextFallback(_ url: URL, type: SourceType) async throws -> KnowledgeObject {
        KalsmritikoshLog.ingestion.info("DiscussionExportLoader: no chat line shape in \(url.lastPathComponent, privacy: .private) — read as plain text")
        let ko = try await TextLoader().ingest(fileAt: url, type: type)
        var meta = ko.metadata
        meta["loader"] = AnyCodable(.string("discussion-export-plain-text"))
        meta["readAsPlainText"] = AnyCodable(.bool(true))
        return KnowledgeObject(sourceFile: url, sourceType: type, content: ko.content, metadata: meta, confidence: .medium)
    }

    private nonisolated static let iso8601: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
}
