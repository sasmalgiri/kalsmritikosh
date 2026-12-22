//
//  ImportReceipt.swift
//  Kalsmritikosh
//
//  W5 (owner 2026-12-18; OCR and Astra §1, Human Review §3 "Intake progress example", HR15) — the receipt of ONE import,
//  item by item. The sidebar's bar polls an aggregate (library objects, planned units and failures mixed) and hides when
//  the stage changes, so a finished batch could vanish at "9 of 10". This receipt is built from the durable run record the
//  ingest already keeps (`ingest_runs` / `ingest_run_files`, IntakeBatchReceipt — no new storage, no schema change) plus
//  each received version's page-reading report, so it survives a restart and names every item:
//
//    • each original item by its id (the run line's path hash) and name, in exactly ONE outcome — fully read, needs review,
//      unreadable, skipped, cancelled or failed (or still being read while the import runs);
//    • pages and child objects (messages, attachments) counted separately from the files;
//    • a file with mixed pages sits in one bucket by a deterministic precedence — failed > on hold (unreadable) >
//      awaiting review (needs review) > approved (fully read); cancellations and skips are shown on their own;
//    • kept until dismissed (dismissal is a per-run preference, ImportReceiptDismissals) and reachable later.
//
//  A page with no text is never called blank: it is "No text detected", needs review, and is excluded from text
//  comparisons until someone reads it. Formats die at ingestion: nothing here looks at a file's type.
//

import Foundation
import os

/// What happened to one original item of an import (mutually exclusive).
public nonisolated enum ImportItemOutcome: String, Sendable, Codable, CaseIterable, Hashable {
    /// The import could not take it in (an error or the time allowed ran out). Nothing of it is in the library.
    case failed
    /// Taken in, but its content could not be read at all (locked, damaged, unsupported, the reader failed) — on hold.
    case unreadable
    /// Read, but at least one page has no text detected or was read with low certainty — awaiting review.
    case needsReview
    /// Read; every page recorded text from the document's own text layer.
    case fullyRead
    /// Not read in this import: already held unchanged, the same bytes as another document, or reading deferred.
    case skipped
    /// The import was stopped before this item was read.
    case cancelled
    /// The import is still reading it (only while the import runs).
    case inProgress

    /// The precedence that puts a mixed item in one bucket: failed > on hold (unreadable) > awaiting review > approved
    /// (fully read). Skipped, cancelled and in progress are not combined with these (nil).
    public var precedence: Int? {
        switch self {
        case .failed: return 0
        case .unreadable: return 1
        case .needsReview: return 2
        case .fullyRead: return 3
        case .skipped, .cancelled, .inProgress: return nil
        }
    }

    /// Whether the item has a recorded outcome (accounted for).
    public var isFinal: Bool { self != .inProgress }

    /// The bucket of several outcomes (pages of one file): the highest precedence wins; nil when none is combinable.
    public static func combined(_ outcomes: [ImportItemOutcome]) -> ImportItemOutcome? {
        outcomes.filter { $0.precedence != nil }.min { ($0.precedence ?? 9) < ($1.precedence ?? 9) }
    }
}

/// A page of an item that needs attention, with what was found.
public nonisolated struct ImportReceiptPage: Sendable, Equatable, Hashable {
    public enum Finding: String, Sendable, Equatable, Hashable { case noTextDetected, lowCertainty }
    public let page: Int
    public let finding: Finding
}

/// One original item of the import.
public nonisolated struct ImportReceiptItem: Sendable, Equatable, Identifiable, Hashable {
    /// The run line's id (the stable hash of the original's path) — the same id across restarts.
    public let id: String
    public let path: String
    public var name: String { (path as NSString).lastPathComponent }
    public let sourceVersionID: UUID?
    public let outcome: ImportItemOutcome
    /// Why (the reader's or the import's own words), when the outcome is not "fully read". For a failed or unreadable item
    /// these are the plain words Needs attention uses (UnreadSourceReason), never a raw error (format coverage D16).
    public let reason: String?
    /// Pages the reader recorded (nil: not paged or not known).
    public let pages: Int?
    /// The pages that need attention.
    public let attentionPages: [ImportReceiptPage]
    /// Library objects inside the item beyond the item itself (messages of a mailbox, attachments), counted separately.
    public let childObjects: Int
    /// The raw reader error behind a failed or unreadable item, for the technical tooltip only — with every file path cut
    /// to the file's name (no staging path). nil when there is none.
    public var technicalDetail: String? = nil

    /// Whether the item needs a person (failed, unreadable or needs review) — these get the actions.
    public var needsAttention: Bool { outcome == .failed || outcome == .unreadable || outcome == .needsReview }
}

/// What the page reader recorded for one received version (input to the classification; built from the ledger by
/// `ImportReceiptLoader`, or given directly in tests).
public nonisolated struct ImportVersionReading: Sendable, Equatable {
    /// The latest processing outcome failed (the reader could not read it), with the recorded reason.
    public var processingFailed = false
    /// Processing was deferred (custody kept, not read now), with the reason.
    public var deferred = false
    public var detail: String?
    /// The reading stage the latest processing outcome recorded (parser, router, ingest …), when known.
    public var stage: String?
    /// Nothing was read into structure (no text blocks at all).
    public var notRead = false
    /// Pages the reader recorded, and the state of each page that may hold unread material.
    public var pageCount: Int?
    public var attentionPages: [ImportReceiptPage] = []
    /// Library objects for the item (1 for a plain document; more for a mailbox or an archive).
    public var objects = 1
    /// Format coverage D6 / D13: for an archive, what became of the files inside (read, not read, password-protected).
    public var members: ContainerReadingSummary? = nil
    /// Format coverage D11 / D12: pictures inside the document (Word, Excel, PowerPoint) and attachments of a message that
    /// were not read — the structural reader marked them unexamined (a kind of picture this app does not read, more than
    /// are read per file, an attached message).
    public var picturesNotRead = 0
    public var attachmentsNotRead = 0
    /// E-mail and attachments (2026-12-21): encrypted e-mail (S/MIME) whose content could not be read.
    public var encryptedMessages = 0
    /// 2026-12-22 (format corpus): a recording's transcript a person must check before it is relied on — its language was
    /// not known, or it is not written in its language's script — and formula cells with no saved result.
    public var transcriptLanguageUnknown = false
    public var transcriptWrongScript = false
    public var formulasWithoutValue = 0

    /// The plain sentence for the parts not read ("1 picture inside was not read"), nil when none.
    public var partsNotReadLine: String? {
        let b = L10n.bundle
        var out: [String] = []
        if picturesNotRead == 1 {
            out.append(String(localized: "1 picture inside was not read", bundle: b,
                              comment: "Import receipt: one picture inside a Word, Excel or PowerPoint file could not be read (open the original to look at it)."))
        } else if picturesNotRead > 1 {
            out.append(String(localized: "\(picturesNotRead) pictures inside were not read", bundle: b,
                              comment: "Import receipt: pictures inside a Word, Excel or PowerPoint file could not be read; the argument is the count."))
        }
        if attachmentsNotRead == 1 {
            out.append(String(localized: "1 attachment was not read", bundle: b,
                              comment: "Import receipt: one attachment of an email (an attached message, or a file not stored in it) was not read."))
        } else if attachmentsNotRead > 1 {
            out.append(String(localized: "\(attachmentsNotRead) attachments were not read", bundle: b,
                              comment: "Import receipt: attachments of an email were not read; the argument is the count."))
        }
        if encryptedMessages > 0 {
            out.append(String(localized: "Encrypted e-mail: its content cannot be read without the recipient's key", bundle: b,
                              comment: "Import receipt: an S/MIME encrypted e-mail was kept but its content could not be read (only the recipient's private key opens it)."))
        }
        if transcriptWrongScript {
            out.append(String(localized: "Recording: the transcript is not written in its language's script — a person checks it", bundle: b,
                              comment: "Import receipt: the speech recogniser wrote the transcript in another script (e.g. Hindi in Latin letters)."))
        } else if transcriptLanguageUnknown {
            out.append(String(localized: "Recording: transcribed in a language that may not be its own — a person checks it", bundle: b,
                              comment: "Import receipt: the recording was transcribed in this Mac's language because its own was not available."))
        }
        if formulasWithoutValue == 1 {
            out.append(String(localized: "1 formula result is not saved in the file and was not read", bundle: b,
                              comment: "Import receipt: one spreadsheet formula cell with no saved result."))
        } else if formulasWithoutValue > 1 {
            out.append(String(localized: "\(formulasWithoutValue) formula results are not saved in the file and were not read", bundle: b,
                              comment: "Import receipt: spreadsheet formula cells with no saved result; the argument is the count."))
        }
        return out.isEmpty ? nil : out.joined(separator: "; ")
    }

    public init(processingFailed: Bool = false, deferred: Bool = false, detail: String? = nil, stage: String? = nil, notRead: Bool = false,
                pageCount: Int? = nil, attentionPages: [ImportReceiptPage] = [], objects: Int = 1) {
        self.processingFailed = processingFailed; self.deferred = deferred; self.detail = detail; self.stage = stage; self.notRead = notRead
        self.pageCount = pageCount; self.attentionPages = attentionPages; self.objects = objects
    }
}

/// The receipt of one import (one ingest run).
public nonisolated struct ImportReceipt: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let startedAt: Date
    /// Whether the import is still running (its items may still be in progress).
    public let active: Bool
    /// Files the import planned to read.
    public let planned: Int
    public let items: [ImportReceiptItem]

    /// Planned but never reached (the import was stopped first) — cancelled, with no item to name.
    public var notReached: Int { active ? 0 : max(0, planned - items.count) }
    /// The files of the import: the larger of what was planned and what was recorded.
    public var total: Int { max(planned, items.count) }
    /// Files with a recorded outcome (including those never reached, once the import is over).
    public var accountedFor: Int { items.filter(\.outcome.isFinal).count + notReached }
    public var finished: Bool { !active && accountedFor == total }

    public func count(_ outcome: ImportItemOutcome) -> Int {
        items.filter { $0.outcome == outcome }.count + (outcome == .cancelled ? notReached : 0)
    }
    /// Pages recorded across the import's items (counted separately from the files).
    public var pages: Int { items.compactMap(\.pages).reduce(0, +) }
    /// Child objects (messages, attachments) across the import (counted separately from the files).
    public var childObjects: Int { items.map(\.childObjects).reduce(0, +) }
    /// The items needing a person, in precedence order (failed first), then by name.
    public var attention: [ImportReceiptItem] {
        items.filter(\.needsAttention).sorted {
            ($0.outcome.precedence ?? 9, $0.name) < ($1.outcome.precedence ?? 9, $1.name)
        }
    }
    /// Every item is accounted for exactly once.
    public var reconciles: Bool {
        ImportItemOutcome.allCases.map(count).reduce(0, +) == items.count + notReached
    }

    /// Classify one run line (pure; deterministic).
    public static func classify(_ line: IntakeBatchLine, reading: ImportVersionReading?, active: Bool) -> ImportReceiptItem {
        let id = IngestRunRepository.pathHash(line.path)
        func item(_ outcome: ImportItemOutcome, _ reason: String?, pages: Int? = nil, attention: [ImportReceiptPage] = [], children: Int = 0,
                  technical: String? = nil) -> ImportReceiptItem {
            ImportReceiptItem(id: id, path: line.path, sourceVersionID: line.sourceVersionID, outcome: outcome, reason: reason,
                              pages: pages, attentionPages: attention, childObjects: children,
                              technicalDetail: UnreadSourceReason.technicalDetail(technical))
        }
        // Format coverage D16 (2026-12-21): a failed item's reason is the plain words Needs attention gives for the same
        // error (UnreadSourceReason); the raw error, its staging path cut, is the technical tooltip only.
        func failed(_ error: String?) -> ImportReceiptItem {
            guard let error else { return item(.failed, "could not be read") }
            return item(.failed, UnreadSourceReason.failureDetail(stage: nil, detail: error), technical: error)
        }
        switch line.outcome {
        case .failed?:
            return failed(line.error)
        case .timedOut?:
            return item(.failed, "took longer than the time allowed")
        case nil where line.state == "failed":
            return failed(line.error)
        case nil:
            return active ? item(.inProgress, nil) : item(.cancelled, "the import stopped before it was read")
        case .alreadyHeld?:
            return item(.skipped, "already in the library, unchanged")
        case .duplicate?:
            return item(.skipped, "the same bytes as a document already in the library")
        case .received?:
            guard let r = reading else { return item(.needsReview, "no reading record was kept for it") }
            let children = max(0, r.objects - 1)
            if r.deferred {
                return item(.skipped, UnreadSourceReason.technicalDetail(r.detail) ?? "reading deferred", pages: r.pageCount, children: children)
            }
            if r.processingFailed {
                let reason = r.detail == nil && r.stage == nil
                    ? "the reader could not read it" : UnreadSourceReason.failureDetail(stage: r.stage, detail: r.detail)
                return item(.unreadable, reason, pages: r.pageCount, children: children, technical: r.detail)
            }
            // D6 / D13 — an archive is judged by the files inside it: a protected or unread file inside needs a person.
            if let members = r.members, members.files > 0 {
                if members.needsAttention {
                    return item(.needsReview, members.line, pages: r.pageCount, children: children)
                }
                if r.attentionPages.isEmpty { return item(.fullyRead, nil, pages: r.pageCount, children: children) }
            }
            if r.notRead, r.attentionPages.isEmpty {
                return item(.unreadable, r.detail ?? "no text was read", pages: r.pageCount, children: children)
            }
            // A page outcome per page; the file's bucket by precedence. D11 / D12 — pictures or attachments inside that were
            // not read put the file in "needs review", named.
            let parts = r.partsNotReadLine
            var pageOutcomes: [ImportItemOutcome] = r.attentionPages.isEmpty ? [.fullyRead] : r.attentionPages.map { _ in .needsReview }
            if parts != nil { pageOutcomes.append(.needsReview) }
            let bucket = ImportItemOutcome.combined(pageOutcomes) ?? .fullyRead
            let reason = bucket == .fullyRead ? nil : ([r.attentionPages.isEmpty ? nil : r.detail, parts].compactMap { $0 }.joined(separator: "; "))
            return item(bucket, reason.flatMap { $0.isEmpty ? nil : $0 }, pages: r.pageCount, attention: r.attentionPages, children: children)
        }
    }

    public static func build(run: IntakeBatchReceipt, active: Bool, readings: [UUID: ImportVersionReading]) -> ImportReceipt {
        let items = run.lines.map { line in classify(line, reading: line.sourceVersionID.flatMap { readings[$0] }, active: active) }
        return ImportReceipt(id: run.id, startedAt: run.startedAt, active: active, planned: run.planned, items: items)
    }
}

/// Builds import receipts from the durable run record and the ledger's page-reading reports.
public nonisolated struct ImportReceiptLoader: Sendable {
    private let database: Database
    public init(database: Database) { self.database = database }

    /// The most recent imports, newest first.
    public func recentRuns(limit: Int = 20) async throws -> [UUID] {
        try await IntakeReceiptRepository(database: database).recentRuns(limit: limit)
    }

    /// A cheap signature of a run (status, settled lines, last change) — the sidebar reloads the full receipt only when it
    /// changes.
    public func signature(run: UUID) async throws -> String? {
        guard let r = try await database.query("""
            SELECT status, updated_at, (SELECT COUNT(*) FROM ingest_run_files WHERE run_id = ?),
                   (SELECT COUNT(*) FROM ingest_run_files WHERE run_id = ? AND (outcome IS NOT NULL OR state = 'failed'))
              FROM ingest_runs WHERE id = ?;
            """, [.uuid(run), .uuid(run), .uuid(run)]).first else { return nil }
        return "\(r.string(0) ?? "")|\(r.double(1) ?? 0)|\(r.int(2) ?? 0)|\(r.int(3) ?? 0)"
    }

    /// The receipt of one run. `reading` overrides how a version's reading is read (tests); by default the ledger's own.
    public func receipt(run: UUID, reading: (@Sendable (UUID) async -> ImportVersionReading?)? = nil) async throws -> ImportReceipt? {
        guard let batch = try await IntakeReceiptRepository(database: database).receipt(run: run) else { return nil }
        let active = batch.status == IngestRunStatus.running.rawValue
        var readings: [UUID: ImportVersionReading] = [:]
        for line in batch.lines where line.outcome == .received {
            guard let v = line.sourceVersionID, readings[v] == nil else { continue }
            if let reading { readings[v] = await reading(v) } else { readings[v] = await versionReading(v) }
        }
        return ImportReceipt.build(run: batch, active: active, readings: readings)
    }

    /// What the ledger recorded for one version: its latest processing outcome, its page report and its objects.
    public func versionReading(_ version: UUID) async -> ImportVersionReading? {
        var out = ImportVersionReading()
        do {
            if let a = try await database.query("""
                SELECT status, detail, stage FROM ingest_file_attempts WHERE source_version_id = ?
                   AND status IN \(IngestAttemptsRepository.processingOutcomes) ORDER BY attempted_at DESC LIMIT 1;
                """, [.uuid(version)]).first {
                out.processingFailed = a.string(0) == IngestAttemptsRepository.Status.failed.rawValue
                out.deferred = a.string(0) == IngestAttemptsRepository.Status.deferred.rawValue
                out.detail = a.string(1)
                out.stage = a.string(2)
            }
            out.objects = max(1, Int(try await database.query("""
                SELECT COUNT(*) FROM knowledge_objects ko JOIN source_versions sv ON sv.logical_source_id = ko.file_id WHERE sv.id = ?;
                """, [.uuid(version)]).first?.int(0) ?? 1))
            let report = try await SourcePageReadingService(database: database).report(sourceVersionID: version)
            out.pageCount = report.pageCount
            out.notRead = report.limit == .notRead
            out.members = await ContainerReadingSummary.load(database: database, sourceVersionID: version)
            for row in try await database.query("""
                SELECT kind, COALESCE(json_extract(attributes, '$.notReadReason'), '') = 'encrypted', COUNT(*) FROM evidence_blocks
                 WHERE source_version_id = ? AND superseded_by_run IS NULL AND kind IN ('image', 'attachment')
                   AND json_extract(attributes, '$.examination') = 'unexamined'
                 GROUP BY 1, 2;
                """, [.uuid(version)]) {
                let n = Int(row.int(2) ?? 0)
                if row.string(0) == "image" { out.picturesNotRead += n }
                else if (row.int(1) ?? 0) != 0 { out.encryptedMessages += n }
                else { out.attachmentsNotRead += n }
            }
            if let t = try await database.query("""
                SELECT MAX(CASE WHEN json_extract(attributes, '$.asrLanguageKnown') IN (0, 'false') THEN 1 ELSE 0 END),
                       MAX(CASE WHEN json_extract(attributes, '$.ocrLanguageSuspect') IN (1, 'true') THEN 1 ELSE 0 END),
                       SUM(COALESCE(CAST(json_extract(attributes, '$.formulasWithoutValue') AS INTEGER), 0))
                FROM evidence_blocks WHERE source_version_id = ? AND superseded_by_run IS NULL AND json_valid(attributes)
                  AND (extraction_method = 'asr' OR json_extract(attributes, '$.formulasWithoutValue') IS NOT NULL);
                """, [.uuid(version)]).first {
                out.transcriptLanguageUnknown = (t.int(0) ?? 0) == 1
                out.transcriptWrongScript = (t.int(1) ?? 0) == 1
                out.formulasWithoutValue = Int(t.int(2) ?? 0)
            }
            out.attentionPages = report.uncertainOrUnread.map {
                ImportReceiptPage(page: $0.page, finding: $0.state == .noTextFound ? .noTextDetected : .lowCertainty)
            }
            // No text at all and no page count: one page with nothing detected is still something a person must look at.
            if report.limit == .pageCountUnknown, out.attentionPages.isEmpty { out.attentionPages = [ImportReceiptPage(page: 1, finding: .noTextDetected)] }
            return out
        } catch {
            KalsmritikoshLog.ingestion.error("Import receipt: reading record unavailable: \(error.localizedDescription, privacy: .public)")
            return out.processingFailed || out.deferred ? out : nil
        }
    }
}

/// Which import receipts the person dismissed (a preference, per run id; the receipt itself is never deleted and stays
/// reachable from the list of recent imports).
public nonisolated struct ImportReceiptDismissals: Sendable {
    public static let key = "kalsmritikosh.importReceipts.dismissed.v1"
    private let defaults: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func isDismissed(_ run: UUID) -> Bool { (defaults.stringArray(forKey: Self.key) ?? []).contains(run.uuidString) }

    public func dismiss(_ run: UUID) {
        var list = defaults.stringArray(forKey: Self.key) ?? []
        guard !list.contains(run.uuidString) else { return }
        list.append(run.uuidString)
        defaults.set(Array(list.suffix(200)), forKey: Self.key)
    }
}
