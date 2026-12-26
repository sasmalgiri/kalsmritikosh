//
//  NSFStructuralParser.swift
//  Kalsmritikosh
//
//  Lotus/HCL Notes .nsf → typed, exactly-located EvidenceBlocks, one group per
//  mail note. NSFReader (structured item-record pass with a text-scan fallback)
//  already produced NSFNote values; this adds the STRUCTURAL layer so an NSF
//  fact can cite "the SendTo field of note 3", not just the document.
//
//  Notes names its fields differently from RFC-822 (SendTo / CopyTo /
//  DeliveredDate / $HtmlBody …). They are mapped to the SAME lower-cased header
//  vocabulary the .eml / .msg / .pst lanes emit, so nothing downstream has to
//  know the container. Field aliases follow the loader's existing precedence.
//

import Foundation
import CryptoKit

public nonisolated struct NSFStructuralParser: StructuralParser {
    public nonisolated var supportedTypes: Set<SourceType> { [.nsf] }
    public nonisolated var parserName: String { "nsf" }
    /// "2" — e-mail and attachments (2026-12-21): a note's attached files are listed and marked not read (their bytes are
    /// in the database's object store, which is not decoded); the database is then partial.
    /// "3" — release list A2 (2026-12-21): a real Notes database (ODS) is read by mailin's ODS reader — each mail note
    /// rebuilt as a message (its attachments from the object store) and read like one message of an .mbox; the earlier
    /// reader only when that one reads no mail note. A database read before is read again once.
    public nonisolated var parserVersion: String { "3" }

    public nonisolated init() {}

    public func parse(
        data: Data,
        filename: String,
        type: SourceType,
        logicalSourceID: UUID,
        sourceVersionID: UUID
    ) async throws -> ParsedDocument {
        let documentID = UUID()
        let hash = StructuralDigest.sha256(data)   // Speed PERF-24 (owner 2026-11-23) — not tested yet: the intake digest when these are its bytes

        func result(_ blocks: [EvidenceBlock], _ status: ExtractionStatus,
                    _ warnings: [ParserWarning] = [],
                    _ metadata: [String: AnyCodable] = [:]) -> ParsedDocument {
            ParsedDocument(
                id: documentID, logicalSourceID: logicalSourceID, sourceVersionID: sourceVersionID,
                filename: filename, detectedType: .nsf, mimeType: "application/vnd.lotus-notes",
                contentHash: hash, metadata: metadata, blocks: blocks,
                warnings: warnings, extractionStatus: status)
        }

        // Release list A2: mailin's ODS reader first; each message with the `messageIndex` EmailLoader stamps.
        var odsMessages: [String] = []
        if let inventory = try? NSFODSMessages.read(data: data, each: { odsMessages.append($0.rfc822) }), !odsMessages.isEmpty {
            var blocks: [EvidenceBlock] = []
            var warnings: [ParserWarning] = []
            var ordinal = 0
            for (i, message) in odsMessages.enumerated() {
                let (msgBlocks, msgWarnings, next) = EmailStructuralParser.messageBlocks(
                    raw: message, documentID: documentID, sourceVersionID: sourceVersionID,
                    filename: filename, ordinalStart: ordinal, messageIndex: i)
                blocks.append(contentsOf: msgBlocks)
                warnings.append(contentsOf: msgWarnings.filter { w in !warnings.contains { $0.code == w.code } })
                ordinal = next
            }
            let notRebuilt = inventory.mailFailed.count + inventory.unplacedDocuments.count
            if notRebuilt > 0 {
                warnings.append(ParserWarning(severity: .warning, code: EmailStructuralParser.unreadCode,
                    message: "Lotus Notes database: \(notRebuilt) document(s) that may be mail could not be read."))
            }
            if inventory.sealedMailNotes > 0 {
                warnings.append(ParserWarning(severity: .warning, code: EmailStructuralParser.encryptedCode,
                    message: "Lotus Notes database: \(inventory.sealedMailNotes) encrypted (sealed) message(s): their sealed parts need the recipient's Notes ID file."))
            }
            let metadata: [String: AnyCodable] = ["messageCount": AnyCodable(.int(Int64(odsMessages.count))),
                                                  "noteRecords": AnyCodable(.int(Int64(inventory.noteRecords)))]
            return result(blocks, blocks.isEmpty ? .empty : (EmailStructuralParser.hasUnread(warnings) ? .partial : .complete), warnings, metadata)
        }

        let notes: [NSFReader.NSFNote]
        do { notes = try NSFReader(data: data).readNotes() }
        catch {
            return result([], .corrupt, [ParserWarning(
                severity: .error, code: "nsf.unreadable",
                message: "Not a readable NSF database: \(error)")])
        }

        guard !notes.isEmpty else {
            return result([], .empty, [ParserWarning(
                severity: .warning, code: "nsf.no_notes",
                message: "Database parsed but held no mail notes.")])
        }

        var blocks: [EvidenceBlock] = []
        var ordinal = 0
        var unread = 0
        for (index, note) in notes.enumerated() {
            var attrs: [String: AnyCodable] = ["noteIndex": AnyCodable(.int(Int64(index)))]
            if !note.categories.isEmpty {
                attrs["categories"] = AnyCodable(.string(note.categories.joined(separator: ", ")))
            }
            func add(_ kind: EvidenceBlockKind, _ text: String, _ locator: SourceLocator) {
                blocks.append(EvidenceBlock(
                    documentID: documentID, sourceVersionID: sourceVersionID, ordinal: ordinal,
                    kind: kind, rawText: text, locator: locator,
                    extractionMethod: .native, attributes: attrs))
                ordinal += 1
            }

            let messageID = note.items["$MessageID"] ?? note.items["UNID"]
            for (field, value) in Self.headerFields(of: note) where !value.isEmpty {
                add(.emailHeader, value,
                    SourceLocator(messageID: messageID, emailHeaderField: field))
            }
            let body = Self.body(of: note)
            if !body.isEmpty {
                add(.emailBody, body, SourceLocator(sectionPath: ["body"], messageID: messageID))
            }
            for name in note.attachmentNames {
                let keep = attrs
                attrs[OfficeEmbeddedImages.examinationKey] = AnyCodable(.string(OfficeEmbeddedImages.unexamined))
                attrs[MSGStructuralParser.notReadReasonKey] = AnyCodable(.string(Self.objectStore))
                add(.attachment, name, SourceLocator(messageID: messageID, attachmentID: name))
                attrs = keep
                unread += 1
            }
        }

        let metadata: [String: AnyCodable] = ["noteCount": AnyCodable(.int(Int64(notes.count)))]
        var warnings: [ParserWarning] = []
        if unread > 0 {
            warnings.append(ParserWarning(severity: .warning, code: "nsf.attachments_not_read",
                message: "\(unread) attachment(s) were not read: Lotus Notes keeps attached files in the database's object store, which this reader does not decode. Open them in Notes."))
        }
        return result(blocks, blocks.isEmpty ? .empty : (unread > 0 ? .partial : .complete), warnings, metadata)
    }

    /// `notReadReason` of a Notes attachment: its bytes are in the object store.
    static let objectStore = "notesObjectStore"

    // MARK: - Notes field vocabulary → RFC-822 header names (pure)

    static func headerFields(of note: NSFReader.NSFNote) -> [(String, String)] {
        func item(_ keys: [String]) -> String {
            for key in keys {
                if let value = note.items[key], !value.isEmpty { return value }
            }
            return ""
        }
        return [
            ("from", item(["From", "$From", "SMTPOriginator", "Principal"])),
            ("to", item(["SendTo", "EnterSendTo"])),
            ("cc", item(["CopyTo", "EnterCopyTo"])),
            ("bcc", item(["BlindCopyTo"])),
            ("subject", item(["Subject"])),
            ("date", item(["DeliveredDate", "PostedDate"]))
        ]
    }

    /// Plain `Body` wins; the HTML variants are tag-stripped as fallback.
    static func body(of note: NSFReader.NSFNote) -> String {
        if let plain = note.items["Body"], !plain.isEmpty { return plain }
        for key in ["$HtmlBody", "Body_HTML"] {
            if let html = note.items[key], !html.isEmpty { return DocxLoader.stripTags(html) }
        }
        return ""
    }
}
