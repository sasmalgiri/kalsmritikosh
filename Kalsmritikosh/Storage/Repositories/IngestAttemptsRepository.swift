//
//  IngestAttemptsRepository.swift
//  Kalsmritikosh
//
//  A2 §7.3/§7.7 — durable record of each file's ingest outcome, so a failed or
//  skipped ingest is visible and re-tryable instead of silently lost. Append-
//  only: every ingest attempt writes a row; the latest row per URL is the
//  current state. Never throws to the caller — recording is best-effort and
//  must never fail an ingest.
//

import Foundation

public actor IngestAttemptsRepository {
    private let database: Database

    public init(database: Database) {
        self.database = database
    }

    /// The outcome of one ingest attempt for a file.
    public enum Status: String, Sendable {
        case started     // v54 — ingest began; a durable in-progress marker. If
                         // this is still the LATEST status for a URL at boot, the
                         // ingest was interrupted (crash/quit) and is resumable.
        case queryable   // LEGACY (pre-USF-M3) — parsed + persisted; answerable. Retained for old
                         // rows; NEW production ingests write `.passCompleted` instead (attempt status
                         // is operational history, NOT source completion — see IngestionCompletionSnapshot).
        case passCompleted  // USF-M3 — the requested processing pass returned without an execution
                            // failure. This does NOT mean searchable / evidence-ready / answerable;
                            // ask SourceReadinessSnapshot for what the exact SourceVersion can support.
        case unchanged   // hash matched a prior ingest; skipped
        case aliased     // deduped to a canonical copy
        case moved       // same bytes, new location
        case deferred    // USF-001 — custody registered, processing deferred (e.g. media)
        case failed      // an error prevented ingest
    }

    public struct Attempt: Sendable, Hashable, Identifiable {
        public let id: UUID
        public let url: String
        public let contentHash: String?
        public let status: String
        public let stage: String?
        public let detail: String?
        public let attemptedAt: Date
        /// The exact version the attempt read, when intake got that far (format coverage D5: the password sheet opens it).
        public var sourceVersionID: UUID? = nil
    }

    /// Record an attempt outcome. Best-effort; swallows errors. USF-001 — once intake
    /// succeeds, the attempt is tied to the exact logical source + source version.
    public func record(
        url: URL, status: Status, contentHash: String? = nil,
        stage: String? = nil, detail: String? = nil,
        logicalSourceID: UUID? = nil, sourceVersionID: UUID? = nil, at when: Date = Date()
    ) async {
        try? await database.exec("""
        INSERT INTO ingest_file_attempts
            (id, url, content_hash, status, stage, detail, attempted_at, logical_source_id, source_version_id)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
        """, [
            .uuid(UUID()),
            .text(url.absoluteString),
            contentHash.map { .text($0) } ?? .null,
            .text(status.rawValue),
            stage.map { .text($0) } ?? .null,
            detail.map { .text($0) } ?? .null,
            .real(when.timeIntervalSince1970),
            logicalSourceID.map { .uuid($0) } ?? .null,
            sourceVersionID.map { .uuid($0) } ?? .null
        ])
    }

    /// v54 resume — URLs whose LATEST attempt is still `.started`, i.e. an
    /// ingest that began but never recorded a terminal outcome (interrupted by a
    /// crash or quit). These are the files to re-ingest on the next launch.
    /// `startedBefore`: only attempts begun before it (an earlier launch); an ingest this launch is running right now is
    /// also `.started`, and re-ingesting it alongside would read the file twice.
    public func interruptedURLs(limit: Int = 1_000, startedBefore: Date? = nil) async -> [URL] {
        let rows = (try? await database.query("""
        SELECT url FROM (
            SELECT url, status, attempted_at,
                   ROW_NUMBER() OVER (PARTITION BY url ORDER BY attempted_at DESC) AS rn
            FROM ingest_file_attempts
        ) WHERE rn = 1 AND status = 'started' AND attempted_at < ?
        LIMIT ?;
        """, [.real((startedBefore ?? .distantFuture).timeIntervalSince1970), .integer(Int64(limit))])) ?? []
        return rows.compactMap { $0.string(0).flatMap(URL.init(string:)) }
    }

    /// Phase 2 recovery — URLs whose LATEST attempt failed and whose extension
    /// is one of `extensions` (lowercased, no dot), e.g. ["doc","xls"]. Used to
    /// re-ingest legacy files that failed before the real OLE2 parsers landed.
    public func failedURLs(matchingExtensions extensions: Set<String>, limit: Int = 5_000) async -> [URL] {
        let rows = (try? await database.query("""
        SELECT url FROM (
            SELECT url, status,
                   ROW_NUMBER() OVER (PARTITION BY url ORDER BY attempted_at DESC) AS rn
            FROM ingest_file_attempts WHERE status IN \(Self.processingOutcomes)
        ) WHERE rn = 1 AND status = 'failed'
        LIMIT ?;
        """, [.integer(Int64(limit))])) ?? []
        return rows.compactMap { row -> URL? in
            guard let s = row.string(0), let u = URL(string: s) else { return nil }
            return extensions.contains(u.pathExtension.lowercased()) ? u : nil
        }
    }

    /// UI journey run d (2026-10-30, D-1): a later pass that finds a file UNCHANGED (or moved,
    /// aliased, or only started) records a skip, not a new processing outcome — the file's last real
    /// result stands. Otherwise a file that failed once and was then skipped as unchanged stopped
    /// counting as failed, and the ingest indicator sat at "1 item remaining" forever.
    static let processingOutcomes = "('queryable','passCompleted','deferred','failed')"

    /// Whether this URL's latest PROCESSING outcome is a failure — such a file is read again when it is
    /// next ingested, even with unchanged bytes (a recognition that failed under load may succeed now).
    public func lastProcessingFailed(url: URL) async -> Bool {
        let rows = (try? await database.query("""
        SELECT status FROM ingest_file_attempts
        WHERE url = ? AND status IN \(Self.processingOutcomes)
        ORDER BY attempted_at DESC LIMIT 1;
        """, [.text(url.absoluteString)])) ?? []
        return rows.first?.string(0) == Status.failed.rawValue
    }

    /// How many processing outcomes in a row, counting back from the latest, were failures for this URL.
    public func failureStreak(url: URL) async -> Int {
        let rows = (try? await database.query("""
        SELECT status FROM ingest_file_attempts
        WHERE url = ? AND status IN \(Self.processingOutcomes)
        ORDER BY attempted_at DESC LIMIT 20;
        """, [.text(url.absoluteString)])) ?? []
        var n = 0
        for r in rows { if r.string(0) == Status.failed.rawValue { n += 1 } else { break } }
        return n
    }

    /// A10 walk (2026-12-22): files whose latest processing pass ENDED without a failure but gave no knowledge object —
    /// a blank scan kept with its page account and no text (format coverage, 2026-12-21), a deferred recording. Their pass
    /// is over: counted as processed (else "Reading your files… 9/10" never ends) and shown as kept with no text read.
    public func keptWithoutTextCount() async -> Int {
        let rows = (try? await database.query("""
        SELECT COUNT(*) FROM (
            SELECT url, status,
                   ROW_NUMBER() OVER (PARTITION BY url ORDER BY attempted_at DESC) AS rn
            FROM ingest_file_attempts WHERE status IN \(Self.processingOutcomes)
        ) a WHERE a.rn = 1 AND a.status <> 'failed'
          AND EXISTS (SELECT 1 FROM files f WHERE f.url = a.url)
          AND NOT EXISTS (SELECT 1 FROM files f JOIN knowledge_objects k ON k.file_id = f.id WHERE f.url = a.url);
        """, [])) ?? []
        return Int(rows.first?.int(0) ?? 0)
    }

    /// Count of files whose latest PROCESSING outcome failed — a Sources signal.
    public func failedCount() async -> Int {
        let rows = (try? await database.query("""
        SELECT COUNT(*) FROM (
            SELECT url, status,
                   ROW_NUMBER() OVER (PARTITION BY url ORDER BY attempted_at DESC) AS rn
            FROM ingest_file_attempts WHERE status IN \(Self.processingOutcomes)
        ) WHERE rn = 1 AND status = 'failed';
        """, [])) ?? []
        return Int(rows.first?.int(0) ?? 0)
    }

    /// The most recent failed attempts (latest per URL), newest first.
    public func recentFailures(limit: Int = 100) async -> [Attempt] {
        let rows = (try? await database.query("""
        SELECT id, url, content_hash, status, stage, detail, attempted_at, source_version_id FROM (
            SELECT *, ROW_NUMBER() OVER (PARTITION BY url ORDER BY attempted_at DESC) AS rn
            FROM ingest_file_attempts WHERE status IN \(Self.processingOutcomes)
        ) WHERE rn = 1 AND status = 'failed'
        ORDER BY attempted_at DESC LIMIT ?;
        """, [.integer(Int64(limit))])) ?? []
        return rows.compactMap { row in
            guard let id = row.uuid(0), let url = row.string(1),
                  let status = row.string(3), let at = row.double(6) else { return nil }
            return Attempt(
                id: id, url: url, contentHash: row.string(2), status: status,
                stage: row.string(4), detail: row.string(5),
                attemptedAt: Date(timeIntervalSince1970: at), sourceVersionID: row.uuid(7)
            )
        }
    }
}
