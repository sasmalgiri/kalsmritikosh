//
//  ImportReceiptReasonTests.swift
//  KalsmritikoshTests
//
//  Format coverage D16 (2026-12-21): the import receipt's reason for a failed item was the raw reader error —
//  `loaderFailure(pluginID: "format.pdf", detail: "passwordProtected(file:///…/kalsmritikosh-staging/intake-…/DE-password.pdf)")`.
//  The reason is now the plain words Needs attention gives (UnreadSourceReason); the raw error is kept for the technical
//  tooltip only, and every path in it is cut to the file's name, so no staging path is shown anywhere.
//

import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("Import receipt: plain reasons, no staging paths (format coverage D16)")
struct ImportReceiptReasonTests {

    static let rawPassword = "loaderFailure(pluginID: \"format.pdf\", detail: \"passwordProtected(file:///private/var/folders/g2/T/kalsmritikosh-staging/intake-4F1C/DE-password.pdf)\")"

    static func line(_ path: String, outcome: IntakeItemOutcome?, state: String = "done", error: String? = nil) -> IntakeBatchLine {
        IntakeBatchLine(path: path, state: state, outcome: outcome, channel: .fileImport,
                        sourceVersionID: outcome == .received ? UUID() : nil,
                        intakeOutcome: outcome == .received ? .newLogicalSource : nil, error: error)
    }

    @Test("An unreadable item (password PDF) says what Needs attention says; the raw error is technical only, without the staging path")
    func unreadablePasswordPDF() {
        let reading = ImportVersionReading(processingFailed: true, detail: Self.rawPassword, stage: "parser")
        let item = ImportReceipt.classify(Self.line("/Users/x/DE-password.pdf", outcome: .received), reading: reading, active: false)
        #expect(item.outcome == .unreadable)
        #expect(item.reason == "it needs a password")
        #expect(UnreadSourceReason.failureReason(stage: "parser", detail: Self.rawPassword) == "reading failed (\(item.reason ?? ""))",
                "the receipt and Needs attention say the same thing")
        let technical = item.technicalDetail
        #expect(technical != nil)
        #expect(technical?.contains("DE-password.pdf") == true)
        #expect(technical?.contains("staging") == false)
        #expect(technical?.contains("/private/") == false)
        #expect(technical?.contains("file://") == false)
        let shown = ImportReceiptText.lines(item).joined()
        #expect(!shown.contains("loaderFailure") && !shown.contains("staging") && !shown.contains("file://"))
    }

    @Test("An item the import could not take in: the plain reason, the raw error technical only")
    func failedLine() {
        let item = ImportReceipt.classify(
            Self.line("/in/a.docx", outcome: .failed, state: "failed",
                      error: "notAZIP(/var/folders/aa/T/kalsmritikosh-staging/intake-1/a.docx)"),
            reading: nil, active: false)
        #expect(item.outcome == .failed)
        // Format coverage D5: a file that is not the ZIP its type says is damaged, not "no text could be read".
        #expect(item.reason == "the file is damaged")
        #expect(item.technicalDetail == "notAZIP(a.docx)")
        // No error recorded: still a plain reason, nothing technical.
        let bare = ImportReceipt.classify(Self.line("/in/b.pdf", outcome: .failed, state: "failed"), reading: nil, active: false)
        #expect(bare.reason == "could not be read" && bare.technicalDetail == nil)
    }

    @Test("The technical detail cuts every file URL and absolute path to the file's name and keeps the rest")
    func technicalDetailCutsPaths() {
        #expect(UnreadSourceReason.technicalDetail(nil) == nil)
        #expect(UnreadSourceReason.technicalDetail("  ") == nil)
        #expect(UnreadSourceReason.technicalDetail("Vision OCR failed") == "Vision OCR failed")
        #expect(UnreadSourceReason.technicalDetail("passwordProtected(file:///tmp/st/My%20File.pdf)") == "passwordProtected(My File.pdf)")
        #expect(UnreadSourceReason.technicalDetail("empty(/Users/someone/Library/Containers/x/Data/tmp/scan.pdf), retry 2/3")
                == "empty(scan.pdf), retry 2/3")
        #expect((UnreadSourceReason.technicalDetail(String(repeating: "x", count: 500))?.count ?? 0) <= 301)
    }

    @Test("A deferred item never shows a path either")
    func deferredReasonHasNoPath() {
        let item = ImportReceipt.classify(Self.line("/v.mov", outcome: .received),
                                          reading: ImportVersionReading(deferred: true, detail: "deferred: /private/var/folders/T/kalsmritikosh-staging/v.mov"),
                                          active: false)
        #expect(item.outcome == .skipped)
        #expect(item.reason == "deferred: v.mov")
    }
}
