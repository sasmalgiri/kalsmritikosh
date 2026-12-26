//
//  OLMStructuralParser.swift
//  Kalsmritikosh
//
//  E-mail and attachments (owner 2026-12-21: mailin's tested code, all of it) — an Outlook for Mac archive (.olm) into
//  structured EvidenceBlocks. mailin's OLM reader (Ingestion/Archives/OLMReader.swift) rebuilds every message record as
//  RFC 822 text; each is run through EmailStructuralParser.messageBlocks exactly like one message of an .mbox, so its
//  headers / body / attachments become typed blocks with a message-id locator and the `messageIndex` EmailLoader stamps
//  on the same message's object. Contacts, calendar items, tasks and notes are counted out, never read as mail, and
//  said. A file that is not a readable OLM is corrupt with a named warning, never an empty success.
//

import Foundation
import os

public nonisolated struct OLMStructuralParser: StructuralParser {
    public nonisolated var supportedTypes: Set<SourceType> { [.olm] }
    public nonisolated var parserName: String { "olm" }
    public nonisolated var parserVersion: String { "1" }

    public nonisolated init() {}

    static let mimeType = "application/vnd.ms-outlook-mac-archive"

    public func parse(
        data: Data,
        filename: String,
        type: SourceType,
        logicalSourceID: UUID,
        sourceVersionID: UUID
    ) async throws -> ParsedDocument {
        let documentID = UUID()
        let hash = StructuralDigest.sha256(data)
        var messages: [String] = []
        let outcome: OLMParser.Outcome
        do {
            outcome = try OLMParser.read(data: data) { messages.append($0.rfc822) }
        } catch {
            KalsmritikoshLog.ingestion.error("OLM: the archive could not be read: \(String(describing: error), privacy: .public)")
            return ParsedDocument(
                id: documentID, logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID,
                filename: filename, detectedType: .olm, mimeType: Self.mimeType, contentHash: hash, blocks: [],
                warnings: [ParserWarning(severity: .error, code: "olm.unreadable",
                                         message: "Not a readable Outlook for Mac archive: \(error)")],
                extractionStatus: .corrupt
            )
        }

        var blocks: [EvidenceBlock] = []
        var warnings: [ParserWarning] = []
        var ordinal = 0
        for (i, message) in messages.enumerated() {
            let (msgBlocks, msgWarnings, next) = EmailStructuralParser.messageBlocks(
                raw: message, documentID: documentID, sourceVersionID: sourceVersionID,
                filename: filename, ordinalStart: ordinal, messageIndex: i
            )
            blocks.append(contentsOf: msgBlocks)
            warnings.append(contentsOf: msgWarnings.filter { w in !warnings.contains { $0.code == w.code } })
            ordinal = next
        }

        // What the archive holds that is not mail, and records that could not be read — said, never dropped silently.
        let notMail = outcome.categories.filter { $0.key.hasSuffix("_not_imported") }
        if !notMail.isEmpty {
            let list = notMail.sorted { $0.key < $1.key }.map { "\($0.value) \(Self.label($0.key))" }.joined(separator: ", ")
            warnings.append(ParserWarning(severity: .info, code: "olm.not_mail",
                                          message: "Outlook for Mac archive: not mail, so not read as messages — \(list)."))
        }
        let unread = outcome.failed + (outcome.categories["olm_attachment_bytes_missing"] ?? 0)
        if unread > 0 {
            warnings.append(ParserWarning(severity: .warning, code: EmailStructuralParser.unreadCode,
                                          message: "Outlook for Mac archive: \(outcome.failed) message record(s) and \(outcome.categories["olm_attachment_bytes_missing"] ?? 0) attachment(s) could not be read."))
        }
        if messages.isEmpty, warnings.isEmpty {
            warnings.append(ParserWarning(severity: .warning, code: "olm.empty", message: "No messages found."))
        }

        return ParsedDocument(
            id: documentID, logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID,
            filename: filename, detectedType: .olm, mimeType: Self.mimeType,
            contentHash: hash,
            metadata: ["messageCount": AnyCodable(.int(Int64(messages.count))),
                       "folders": AnyCodable(.string(outcome.declaredFolders.joined(separator: "\n")))],
            blocks: blocks, warnings: warnings,
            extractionStatus: blocks.isEmpty ? .empty : (EmailStructuralParser.hasUnread(warnings) ? .partial : .complete)
        )
    }

    static func label(_ category: String) -> String {
        switch category {
        case "olm_contacts_not_imported": return "contact(s)"
        case "olm_contact_groups_not_imported": return "contact group(s)"
        case "olm_calendar_not_imported": return "calendar item(s)"
        case "olm_tasks_not_imported": return "task(s)"
        case "olm_notes_not_imported": return "note(s)"
        default: return "other object(s)"
        }
    }
}
