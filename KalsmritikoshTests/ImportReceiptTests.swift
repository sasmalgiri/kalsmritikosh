//
//  ImportReceiptTests.swift
//  KalsmritikoshTests
//
//  W5 (owner 2026-12-18; OCR and Astra §1, Human Review §3 intake example, HR15) — the per-import receipt: original item
//  ids, one outcome per item, pages and child objects counted apart, a deterministic precedence for mixed files, kept until
//  dismissed, and the same receipt after a restart (it is read from the durable run record, not live counters).
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("W5 import receipt", .serialized)
struct ImportReceiptTests {

    static func line(_ path: String, state: String = "done", outcome: IntakeItemOutcome?, version: UUID? = UUID(), error: String? = nil) -> IntakeBatchLine {
        IntakeBatchLine(path: path, state: state, outcome: outcome, channel: .fileImport, sourceVersionID: version,
                        intakeOutcome: outcome == .received ? .newLogicalSource : nil, error: error)
    }

    @Test("Precedence: failed > on hold (unreadable) > awaiting review > approved (fully read); skipped, cancelled and in progress are not combined")
    func precedence() {
        #expect(ImportItemOutcome.combined([.fullyRead, .needsReview, .fullyRead]) == .needsReview)
        #expect(ImportItemOutcome.combined([.needsReview, .unreadable]) == .unreadable)
        #expect(ImportItemOutcome.combined([.unreadable, .failed, .needsReview]) == .failed)
        #expect(ImportItemOutcome.combined([.fullyRead]) == .fullyRead)
        #expect(ImportItemOutcome.combined([.skipped, .cancelled, .inProgress]) == nil)
        // Deterministic whatever the order.
        let all: [ImportItemOutcome] = [.fullyRead, .needsReview, .unreadable, .failed]
        for _ in 0..<10 { #expect(ImportItemOutcome.combined(all.shuffled()) == .failed) }
    }

    @Test("Each line has exactly one outcome, with its reason")
    func classify() {
        let noText = ImportVersionReading(notRead: true, pageCount: 1, attentionPages: [.init(page: 1, finding: .noTextDetected)])
        #expect(ImportReceipt.classify(Self.line("/a.pdf", outcome: .received), reading: ImportVersionReading(pageCount: 3), active: false).outcome == .fullyRead)
        let scan = ImportReceipt.classify(Self.line("/scan-receipt-unreadable.pdf", outcome: .received), reading: noText, active: false)
        #expect(scan.outcome == .needsReview && scan.attentionPages.map(\.page) == [1])
        #expect(ImportReceiptText.lines(scan) == ["scan-receipt-unreadable.pdf • Page 1 • No text detected"])
        #expect(ImportReceiptText.consequence(scan) == "This page was excluded from text comparisons.")
        #expect(ImportReceipt.classify(Self.line("/l.pdf", outcome: .received), reading: ImportVersionReading(processingFailed: true, detail: "password-protected"),
                                       active: false).outcome == .unreadable)
        #expect(ImportReceipt.classify(Self.line("/n.pdf", outcome: .received), reading: ImportVersionReading(notRead: true), active: false).outcome == .unreadable)
        #expect(ImportReceipt.classify(Self.line("/v.mov", outcome: .received), reading: ImportVersionReading(deferred: true, detail: "media"), active: false).outcome == .skipped)
        #expect(ImportReceipt.classify(Self.line("/h.pdf", outcome: .alreadyHeld), reading: nil, active: false).outcome == .skipped)
        #expect(ImportReceipt.classify(Self.line("/d.pdf", outcome: .duplicate), reading: nil, active: false).outcome == .skipped)
        #expect(ImportReceipt.classify(Self.line("/f.pdf", state: "failed", outcome: .failed, version: nil, error: "damaged"), reading: nil, active: false).reason == "the file is damaged")
        #expect(ImportReceipt.classify(Self.line("/t.pdf", state: "failed", outcome: .timedOut, version: nil), reading: nil, active: false).outcome == .failed)
        #expect(ImportReceipt.classify(Self.line("/p.pdf", state: "running", outcome: nil), reading: nil, active: true).outcome == .inProgress)
        #expect(ImportReceipt.classify(Self.line("/p.pdf", state: "running", outcome: nil), reading: nil, active: false).outcome == .cancelled)
        let mailbox = ImportReceipt.classify(Self.line("/m.mbox", outcome: .received), reading: ImportVersionReading(objects: 41), active: false)
        #expect(mailbox.outcome == .fullyRead && mailbox.childObjects == 40)
    }

    @Test("HR15: 10 imports finish out of order, one fails, the app restarts — 10 outcomes persisted and itemised, nothing disappears")
    func tenOutOfOrderOneFailsRestart() async throws {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("w5-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let names = (1...9).map { "receipt-\($0).pdf" } + ["scan-receipt-unreadable.pdf"]
        let paths = names.map { "/Imports/\($0)" }
        var versions: [String: UUID] = [:]
        let run: UUID
        do {
            let db = try Database(url: url)
            try await SchemaMigrations.migrate(db)
            let runs = IngestRunRepository(database: db), receipts = IntakeReceiptRepository(database: db)
            run = try await runs.startRun(totalFiles: 10, atMillis: 1)
            await receipts.setChannel(run: run, channel: .fileImport)
            for (i, p) in paths.enumerated() { try await runs.setFileState(run: run, path: p, state: .running, atMillis: Double(10 + i)) }
            // They finish in a different order; receipt-4.pdf fails.
            var t = 100.0
            for p in [6, 2, 9, 0, 4, 8, 1, 3, 7, 5].map({ paths[$0] }) {
                t += 1
                if p.hasSuffix("receipt-4.pdf") {
                    try await runs.setFileState(run: run, path: p, state: .failed, error: "the file is damaged", atMillis: t)
                    await receipts.recordFailed(run: run, path: p, channel: .fileImport, timedOut: false)
                } else {
                    let v = UUID(); versions[p] = v
                    try await runs.setFileState(run: run, path: p, state: .done, atMillis: t)
                    await receipts.recordReceived(run: run, path: p, channel: .fileImport, sourceVersionID: v, intakeOutcome: .newLogicalSource)
                }
            }
            try await runs.finish(run: run, status: .completed, atMillis: t + 1)
            await db.close()
        }
        // Restart: a new connection, nothing carried over in memory.
        let db2 = try Database(url: url)
        let scanVersion = try #require(versions["/Imports/scan-receipt-unreadable.pdf"])
        let receipt = try #require(try await ImportReceiptLoader(database: db2).receipt(run: run) { v in
            v == scanVersion ? ImportVersionReading(notRead: true, pageCount: 1, attentionPages: [.init(page: 1, finding: .noTextDetected)])
                             : ImportVersionReading(pageCount: 2)
        })
        #expect(receipt.items.count == 10 && Set(receipt.items.map(\.id)).count == 10, "each original item by its own id")
        #expect(Set(receipt.items.map(\.id)) == Set(paths.map(IngestRunRepository.pathHash)))
        #expect(!receipt.active && receipt.finished && receipt.reconciles)
        #expect(receipt.accountedFor == 10 && receipt.total == 10)
        #expect(receipt.count(.fullyRead) == 8 && receipt.count(.needsReview) == 1 && receipt.count(.failed) == 1)
        #expect(receipt.pages == 17, "pages counted apart from files: 8 × 2 + 1")
        #expect(ImportReceiptText.headline(receipt) == "Processing finished • 10 of 10 files accounted for")
        #expect(ImportReceiptText.outcomes(receipt) == "8 fully read • 1 file needs review • 1 failed")
        // The failed item comes first (precedence), with its reason; the scan names its page.
        #expect(receipt.attention.map(\.name) == ["receipt-4.pdf", "scan-receipt-unreadable.pdf"])
        #expect(receipt.attention[0].reason == "the file is damaged" || receipt.attention[0].reason == "could not be read")
        #expect(ImportReceiptText.lines(receipt.attention[1]) == ["scan-receipt-unreadable.pdf • Page 1 • No text detected"])
        // The same receipt again (a second restart): deterministic.
        let again = try await ImportReceiptLoader(database: db2).receipt(run: run) { v in
            v == scanVersion ? ImportVersionReading(notRead: true, pageCount: 1, attentionPages: [.init(page: 1, finding: .noTextDetected)])
                             : ImportVersionReading(pageCount: 2)
        }
        #expect(again == receipt)
        await db2.close()
    }

    @Test("A stopped import: unread items and items never reached are cancelled, shown apart; nothing is 'remaining' forever")
    func stoppedImport() async throws {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("w5s-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let db = try Database(url: url)
        try await SchemaMigrations.migrate(db)
        let runs = IngestRunRepository(database: db), receipts = IntakeReceiptRepository(database: db)
        let run = try await runs.startRun(totalFiles: 5, atMillis: 1)
        try await runs.setFileState(run: run, path: "/a.txt", state: .done, atMillis: 2)
        await receipts.recordReceived(run: run, path: "/a.txt", channel: .fileImport, sourceVersionID: UUID(), intakeOutcome: .newLogicalSource)
        try await runs.setFileState(run: run, path: "/b.txt", state: .running, atMillis: 3)
        let loader = ImportReceiptLoader(database: db)
        let mid = try #require(try await loader.receipt(run: run) { _ in ImportVersionReading() })
        #expect(mid.active && mid.count(.inProgress) == 1 && mid.accountedFor == 1 && !mid.finished)
        #expect(ImportReceiptText.headline(mid).hasPrefix("Processing • "))
        try await runs.finish(run: run, status: .paused, atMillis: 4)
        let r = try #require(try await loader.receipt(run: run) { _ in ImportVersionReading() })
        #expect(r.count(.cancelled) == 4 && r.notReached == 3 && r.accountedFor == 5 && r.reconciles && r.finished)
        #expect(ImportReceiptText.outcomes(r) == "1 fully read • 4 cancelled")
        await db.close()
    }

    @Test("Dismissed stays dismissed across launches; the receipt itself is kept")
    func dismissal() throws {
        let suite = "w5-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let run = UUID()
        #expect(!ImportReceiptDismissals(defaults: defaults).isDismissed(run))
        ImportReceiptDismissals(defaults: defaults).dismiss(run)
        #expect(ImportReceiptDismissals(defaults: try #require(UserDefaults(suiteName: suite))).isDismissed(run))
    }
}
