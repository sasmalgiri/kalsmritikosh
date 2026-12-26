//
//  NSFODSMessages.swift
//  Kalsmritikosh
//
//  Ported 2026-12-21 from mailin (Packages/ArchiveCore/Sources/ArchiveCore/NSFODSParser.swift) for release list A2:
//  the mail notes NSFODSReader reads, each rebuilt as RFC 5322 text exactly as mailin rebuilds it (native-MIME mail from
//  its RFC822_TEXT and MIME_PART items, a part's body from its attachment object; a Notes rich-text memo from its fields
//  and its CD text runs, $FILE attachments as base64 parts; a sealed note's locked items named, never read). The
//  hand-off is Kalsmritikosh's: each message is given to the caller as RFC 822 text, read like one message of an .mbox
//  (EmailLoader, NSFStructuralParser), instead of mailin's RawEmail. Everything else in the database is counted in the
//  Inventory, never dropped silently.
//

import Foundation
import os

nonisolated enum NSFODSMessages {
    private static let logger = Logger(subsystem: "Kalsmritikosh", category: "NSFODSMessages")

    /// One mail note, rebuilt.
    struct Rebuilt: Sendable {
        let rfc822: String
        let folder: String?
        let noteID: UInt32
    }

    /// Every mail note of the database in `data`, in record order, handed to `each`; the inventory of everything else.
    @discardableResult
    static func read(data: Data, each: (Rebuilt) throws -> Void) throws -> NSFODSReader.Inventory {
        let reader = try NSFODSReader(data: data)
        let folders = NotesFolders.read(reader)
        var inventory = NSFODSReader.Inventory()
        inventory.odsVersion = reader.odsVersion
        inventory.rrvBuckets = reader.rrvBucketCount
        inventory.summaryDescriptorPages = reader.summaryDescriptorPages
        inventory.nonSummaryDescriptorPages = reader.nonSummaryDescriptorPages
        inventory.folders = folders.folders.count + folders.unread.count
        inventory.foldersRead = folders.folders.count
        inventory.foldersUnread = folders.unread
        var cursor = NSFODSReader.Cursor()
        while let record = reader.next(&cursor) {
            if let message = account(record, reader: reader, folders: folders, inventory: &inventory) {
                try autoreleasepool { try each(message) }
            }
        }
        logger.info("NSF ODS: \(inventory.mailRead, privacy: .public) of \(inventory.mailNotes, privacy: .public) mail notes read; \(inventory.designNotes, privacy: .public) design, \(inventory.deletionStubs, privacy: .public) stubs, \(inventory.otherDocuments, privacy: .public) other documents")
        return inventory
    }

    // MARK: - One record

    private static func account(_ record: NSFODSReader.Record, reader: NSFODSReader, folders: NotesFolders.Directory,
                                inventory: inout NSFODSReader.Inventory) -> Rebuilt? {
        switch record {
        case .object:
            inventory.rrvEntries += 1; inventory.objects += 1
        case .unresolved(let id):
            inventory.rrvEntries += 1; inventory.unresolvedEntries.append(id)
        case .deletionStub:
            inventory.rrvEntries += 1; inventory.noteRecords += 1; inventory.deletionStubs += 1
        case .design(_, let cls):
            inventory.rrvEntries += 1; inventory.noteRecords += 1; inventory.designNotesByClass[cls, default: 0] += 1
        case .empty:
            inventory.rrvEntries += 1; inventory.noteRecords += 1; inventory.emptyDocuments += 1
        case .unplaced(let id):
            inventory.rrvEntries += 1; inventory.noteRecords += 1; inventory.unplacedDocuments.append(id)
        case .unplacedAtStepLimit(let id):
            inventory.rrvEntries += 1; inventory.noteRecords += 1; inventory.unplacedDocuments.append(id)
            inventory.unplacedAtStepLimit.append(id)
        case .note(let note):
            inventory.rrvEntries += 1; inventory.noteRecords += 1
            guard isMail(note) else {
                let form = note.first("Form").map(NotesValue.string) ?? ""
                inventory.otherDocumentsByForm[form, default: 0] += 1
                return nil
            }
            inventory.mailNotes += 1
            do {
                let paths = folders.paths(for: note.id)
                if paths.isEmpty { inventory.mailWithoutFolder += 1 } else { inventory.mailInFolders += 1 }
                let text = try message(note, reader: reader, folder: paths.first, inventory: &inventory)
                inventory.mailRead += 1
                return Rebuilt(rfc822: text, folder: paths.first, noteID: note.id)
            } catch {
                logger.error("NSF ODS: mail note 0x\(String(note.id, radix: 16), privacy: .public) not rebuilt: \(error.localizedDescription, privacy: .public)")
                inventory.mailFailed[note.id] = error.localizedDescription
            }
        }
        return nil
    }

    static let mailForms: Set<String> = ["memo", "reply", "reply with history", "forward"]

    /// A document is mail when its Form is a mail form, or when it has no
    /// Form (mail delivered by SMTP/POP often carries none) and has a sender
    /// or recipients. Profiles and other documents are counted, not read.
    static func isMail(_ note: NSFODSReader.Note) -> Bool {
        if let form = note.first("Form").map(NotesValue.string)?.trimmingCharacters(in: .whitespaces), !form.isEmpty {
            return mailForms.contains(form.lowercased())
        }
        return note.first("From") != nil || note.first("SendTo") != nil
    }

    // MARK: - Rebuilding the message

    struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    private struct FileRef { let name: String; let bytes: Data?; let reason: String? }

    private static func files(_ note: NSFODSReader.Note, reader: NSFODSReader, inventory: inout NSFODSReader.Inventory,
                              notes: inout [String]) -> [FileRef] {
        note.all("$FILE").compactMap { item -> FileRef? in
            let v = item.value
            guard item.type == 0x0003, v.count >= 36 else {
                inventory.attachmentObjectsNotDecoded += 1
                notes.append("NSF ODS: a $FILE item of \(v.count) bytes is not a file object and was not read")
                return nil
            }
            let rrvID = NSFODSReader.u32(v, 2)
            let nameLength = Int(NSFODSReader.u16(v, 6))
            let compression = NSFODSReader.u16(v, 10)
            let size = Int(NSFODSReader.u32(v, 16))
            // The name runs to the end of the value; a damaged length word
            // (seen once on the public sample: 0x0108 for "mime.htm") does
            // not lose the file — the stored bytes are the name.
            let name = LMBCS.decode(v.subdata(in: 36..<min(v.count, 36 + nameLength)))
            if 36 + nameLength != v.count {
                notes.append("NSF ODS: file object \(name) declares a \(nameLength)-byte name in a \(v.count - 36)-byte field; the stored bytes were used")
            }
            let (bytes, reason) = fileBytes(reader.objectPayload(rrvID: rrvID), compression: compression, size: size)
            if let bytes {
                inventory.attachmentObjectsDecoded += 1
                if compression == 1 { inventory.attachmentObjectsHuffman += 1 }
                return FileRef(name: name, bytes: bytes, reason: nil)
            }
            inventory.attachmentObjectsNotDecoded += 1
            return FileRef(name: name, bytes: nil, reason: reason)
        }
    }

    /// A FILEOBJECT's bytes from its object record, or why not.
    static func fileBytes(_ payload: Data?, compression: UInt16, size: Int) -> (Data?, String?) {
        guard let payload else { return (nil, "its object record is not in the file") }
        switch compression {
        case 0:
            guard payload.count >= size else {
                return (nil, "stored in more than one record — this record holds \(payload.count) of \(size) bytes; how Notes chains the rest is not described in any public source and the sample has no such object")
            }
            return (payload.prefix(size), nil)
        case 1:
            do { return (try NotesHuffman.decompress(payload, expectedSize: size), nil) }
            catch { return (nil, error.localizedDescription) }
        case 2:
            return (nil, "LZ1-compressed (Notes 6+ attachment compression; its format has no public description and no sample was available to check a decoder against)")
        default:
            return (nil, "compression type \(compression) is unknown")
        }
    }

    /// Item types of a note's encryption keys (TYPE_SEAL, TYPE_SEALDATA, TYPE_SEAL2).
    static let sealTypes: Set<UInt16> = [0x0009, 0x000A, 0x001F]

    /// A sealed (encrypted) note: it carries $Seal / $SealData. Its items
    /// flagged ITEM_SEAL (0x0002) are ciphertext that only the recipient's
    /// Notes ID file opens; they are taken out and named, never read as text.
    static func unsealedPart(_ note: NSFODSReader.Note) -> (note: NSFODSReader.Note, locked: [String])? {
        let sealed = note.items.contains { sealTypes.contains($0.type) || $0.name == "$Seal" || $0.name == "$SealData" }
        guard sealed else { return nil }
        var locked: [String] = []
        var kept: [NSFODSReader.Item] = []
        for item in note.items {
            if sealTypes.contains(item.type) || item.name == "$Seal" || item.name == "$SealData" { continue }
            if item.flags & 0x0002 != 0 {
                if !locked.contains(item.name) { locked.append(item.name) }
            } else {
                kept.append(item)
            }
        }
        return (NSFODSReader.Note(id: note.id, noteClass: note.noteClass, statusFlags: note.statusFlags, items: kept,
                                  header: note.header), locked)
    }

    /// One mail note as RFC 822 text: the rebuilt message with, before its own header lines, where it came from
    /// (X-Source-Format, X-Notes-NoteID, X-Notes-Form), its folder (X-Kalsmritikosh-Folder) and what it could not give
    /// back (X-Kalsmritikosh-Reading-Note, one per note) — mailin kept these as RawEmail headers / anomalies.
    private static func message(_ stored: NSFODSReader.Note, reader: NSFODSReader, folder: String?,
                                inventory: inout NSFODSReader.Inventory) throws -> String {
        var notes: [String] = []
        var note = stored
        if let (open, locked) = unsealedPart(stored) {
            inventory.sealedMailNotes += 1
            note = open
            notes.append("NSF ODS: the message is encrypted (sealed) for its recipients; "
                         + (locked.isEmpty ? "no item is marked as sealed"
                            : "\(locked.joined(separator: ", ")) stay locked — they need the recipient's Notes ID file, which this app does not have"))
        }
        let attachments = files(note, reader: reader, inventory: &inventory, notes: &notes)
        let raw: Data
        let parts = note.items.filter { $0.type == 0x0019 }
        if !parts.isEmpty {
            inventory.nativeMIMEMail += 1
            raw = try nativeMIME(note, parts: parts, files: attachments, notes: &notes)
        } else {
            inventory.richTextMail += 1
            raw = richTextMessage(note, files: attachments, notes: &notes)
        }
        let text = String(data: raw, encoding: .utf8) ?? String(data: raw, encoding: .isoLatin1) ?? String(decoding: raw, as: UTF8.self)
        func line(_ name: String, _ value: String) -> String {
            let clean = value.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
            return clean.unicodeScalars.allSatisfy(\.isASCII) ? "\(name): \(clean)\r\n" : "\(name): =?UTF-8?B?\(Data(clean.utf8).base64EncodedString())?=\r\n"
        }
        var head = line("X-Source-Format", "NSF") + line("X-Notes-NoteID", String(format: "0x%X", note.id))
        if let form = note.first("Form").map(NotesValue.string), !form.isEmpty { head += line("X-Notes-Form", form) }
        if let folder { head += line("X-Kalsmritikosh-Folder", folder) }
        for n in notes { head += line("X-Kalsmritikosh-Reading-Note", n) }
        // A rich-text memo with no Date header: the posted date as one (mailin set the record's timestamp).
        if !text.lowercased().contains("\ndate:"), !text.lowercased().hasPrefix("date:"),
           let posted = (note.first("PostedDate") ?? note.first("DeliveredDate")).flatMap(NotesValue.dateValue) {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC")
            f.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
            head += "Date: \(f.string(from: posted))\r\n"
        }
        return head + text
    }

    /// RFC822_TEXT lines in item order, then the MIME parts in item order.
    private static func nativeMIME(_ note: NSFODSReader.Note, parts: [NSFODSReader.Item], files: [FileRef],
                                   notes: inout [String]) throws -> Data {
        var out = Data()
        for item in note.items where item.type == 0x0502 {
            var line: Data
            if let parsed = NotesValue.rfc822(item.value) {
                line = parsed.line
            } else if let rest = NotesValue.rfc822HeaderLine(item.value) {
                // The length words are damaged but the stored bytes after the
                // native value still read as one header line: keep it, say so.
                line = rest
                notes.append("NSF ODS: header item \(item.name) has inconsistent lengths; its stored header line was used")
            } else {
                notes.append("NSF ODS: header item \(item.name) (\(item.value.count) bytes) could not be read and is missing from the message")
                continue
            }
            guard !line.isEmpty else { continue }
            out.append(line)
            if !line.ends(with: [0x0D, 0x0A]) { out.append(contentsOf: [0x0D, 0x0A]) }
        }
        var referenced = Set<String>()
        for part in parts {
            let v = part.value
            guard v.count >= 20, NSFODSReader.u16(v, 0) == 0x0002 else {
                notes.append("NSF ODS: a MIME part of \(part.value.count) bytes is not in the MIME_PART layout and was left out")
                continue
            }
            let flags = NSFODSReader.u32(v, 2)
            let count = Int(NSFODSReader.u16(v, 8)), boundary = Int(NSFODSReader.u16(v, 10)), headers = Int(NSFODSReader.u16(v, 12))
            guard 20 + count <= v.count, boundary + headers <= count else {
                throw Failure("MIME part lengths exceed the stored value")
            }
            let content = v.subdata(in: 20..<(20 + count))
            let bound = content.subdata(in: 0..<boundary)
            var head = content.subdata(in: boundary..<(boundary + headers))
            var body = content.subdata(in: (boundary + headers)..<content.count)
            if flags & 0x0004 != 0 {                       // MIME_PART_BODY_IN_DBOBJECT
                let name = LMBCS.decode(body).trimmingCharacters(in: .whitespacesAndNewlines)
                referenced.insert(name)
                if let file = files.first(where: { $0.name == name }), let bytes = file.bytes {
                    body = bytes
                } else {
                    let why = files.first(where: { $0.name == name })?.reason ?? "no $FILE item of that name"
                    notes.append("NSF ODS: MIME part body \(name) not read (\(why))")
                    body = Data()
                }
            }
            if body.contains(where: { $0 >= 0x80 || $0 == 0 }) {
                head = base64Headers(head)
                body = Data(body.base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed]).utf8)
                body.append(contentsOf: [0x0D, 0x0A])
            }
            out.append(bound); out.append(head); out.append(body)
        }
        for file in files where !referenced.contains(file.name) {
            notes.append("NSF ODS: attachment \(file.name) is not part of the MIME structure and was not added")
        }
        return out
    }

    /// The part's headers with Content-Transfer-Encoding set to base64.
    private static func base64Headers(_ head: Data) -> Data {
        let text = String(decoding: head, as: UTF8.self)
        var lines: [String] = []
        var skipping = false
        for line in text.components(separatedBy: "\r\n") {
            if skipping, line.first == " " || line.first == "\t" { continue }
            skipping = line.lowercased().hasPrefix("content-transfer-encoding:")
            if !skipping { lines.append(line) }
        }
        while let last = lines.last, last.isEmpty { lines.removeLast() }
        lines.append("Content-Transfer-Encoding: base64")
        return Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
    }

    /// A Notes rich-text memo: header fields from the items, CD text as the body.
    private static func richTextMessage(_ note: NSFODSReader.Note, files: [FileRef], notes: inout [String]) -> Data {
        func field(_ names: String...) -> String? {
            for name in names {
                if let item = note.first(name) {
                    let s = NotesValue.string(item).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !s.isEmpty { return s }
                }
            }
            return nil
        }
        func header(_ name: String, _ value: String) -> String {
            let clean = value.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
            if clean.unicodeScalars.allSatisfy({ $0.isASCII }) { return "\(name): \(clean)\r\n" }
            return "\(name): =?UTF-8?B?\(Data(clean.utf8).base64EncodedString())?=\r\n"
        }
        var head = ""
        head += header("From", field("From", "$From", "SMTPOriginator") ?? "")
        if let to = field("SendTo", "EnterSendTo") { head += header("To", to) }
        if let cc = field("CopyTo", "EnterCopyTo") { head += header("Cc", cc) }
        if let bcc = field("BlindCopyTo") { head += header("Bcc", bcc) }
        head += header("Subject", field("Subject") ?? "")
        if let date = (note.first("PostedDate") ?? note.first("DeliveredDate")).flatMap(NotesValue.dateValue) {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "UTC")
            f.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
            head += "Date: \(f.string(from: date))\r\n"
        }
        if let id = field("$MessageID") { head += header("Message-ID", id) }
        head += "MIME-Version: 1.0\r\n"

        var text = ""
        let bodies = note.all("Body")
        for body in bodies {
            switch body.type {
            case 0x0001: text += NotesRichText.plainText(body.value)
            case 0x0500, 0x0501: text += NotesValue.string(body)
            default: notes.append("NSF ODS: Body item of type 0x\(String(body.type, radix: 16)) not converted")
            }
        }
        if bodies.contains(where: { $0.type == 0x0001 }) {
            notes.append("NSF ODS: rich-text body read as plain text (formatting, tables, links and embedded images not kept)")
        }
        let encodedText = Data(text.utf8).base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed])
        let readable = files.filter { $0.bytes != nil }
        for file in files where file.bytes == nil {
            notes.append("NSF ODS: attachment \(file.name) not read (\(file.reason ?? "unknown layout"))")
        }
        guard !readable.isEmpty else {
            head += "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n"
            return Data((head + encodedText + "\r\n").utf8)
        }
        let boundary = "=_kalsmritikosh_nsf_\(String(format: "%08X", note.id))"
        var out = head + "Content-Type: multipart/mixed; boundary=\"\(boundary)\"\r\n\r\n"
        out += "--\(boundary)\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n\(encodedText)\r\n"
        for file in readable {
            let name = file.name.replacingOccurrences(of: "\"", with: "'")
            out += "--\(boundary)\r\nContent-Type: application/octet-stream; name=\"\(name)\"\r\n"
            out += "Content-Disposition: attachment; filename=\"\(name)\"\r\nContent-Transfer-Encoding: base64\r\n\r\n"
            out += file.bytes!.base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed])
            out += "\r\n"
        }
        out += "--\(boundary)--\r\n"
        return Data(out.utf8)
    }
}

private nonisolated extension Data {
    func ends(with suffix: [UInt8]) -> Bool {
        count >= suffix.count && Array(self.suffix(suffix.count)) == suffix
    }
}
