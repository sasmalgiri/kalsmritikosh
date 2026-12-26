//
//  EmailAttachmentExpansion.swift
//  Kalsmritikosh
//
//  E-mail and attachments (owner 2026-12-21: "we have mail codes so for any type of email it should be easy to read
//  including its attachments"). One decode of a message's body for every MIME path (.eml, Apple Mail .emlx, .mbox — the
//  loader and the structural parsers alike): the text goes to the reader, every attached file is staged and read as its
//  own document with the message as its parent (EmailLoader.stageAttachment; a scan goes to "Scan readings to check" like
//  any scan), and what is not read is said, with the reason. Before this:
//    • a forwarded message (message/rfc822) was staged with no extension and read as plain text — its own attachments
//      were never reached; now it is staged as "<subject>.eml" and read as an e-mail, recursively;
//    • Outlook's winmail.dat (application/ms-tnef) was staged as an unreadable .dat; now its text joins the message and
//      each file inside it (and a message attached inside it) is staged;
//    • an S/MIME signed message (smime.p7m) was an unreadable attachment; now the signed message inside it is read and
//      its SIGNATURE CHECKED (opaque p7m, and multipart/signed against the exact signed entity — SMIMEReading, mailin's
//      tested CMS reader and verdict rules); the detached signature (smime.p7s) is not staged as a file; an ENCRYPTED
//      message is OPENED with the recipient's own key from this Mac's keychain (the key never leaves it) and read like
//      any message; without that key it is recorded as not read — "encrypted e-mail", with the recipients it was
//      encrypted for — never as an empty message;
//    • files uuencoded inside the text ("begin 644 …") stayed as garbage in the body; now they are staged files;
//    • a message whose whole body is one file (Content-Type: application/pdf at the top) gave its base64 as body text;
//      now the file is staged;
//    • RFC 2231 / RFC 2047 file names are decoded (MIMEPart.filename).
//  Bounded: nesting (S/MIME, TNEF, multipart) at most `maxDepth` levels; at most `maxAttachments` files and
//  `maxStagedBytes` per message — anything over is recorded as not read (reason `limit`), never dropped silently.
//

import Foundation
import os

extension EmailLoader {

    /// An attachment that was not read, with its reason (`notReadEncrypted`, `notReadLimit`, `notReadUnwritable`).
    nonisolated struct NotReadAttachment: Sendable, Equatable {
        let name: String
        let reason: String
    }

    nonisolated static let notReadEncrypted = "encrypted"
    nonisolated static let notReadLimit = "limit"
    nonisolated static let notReadUnwritable = "notStaged"

    /// The decoded body of one message.
    nonisolated struct DecodedBody: Sendable {
        var text: String
        var attachments: [URL]
        var notRead: [NotReadAttachment]
        /// The message (or a part of it) was S/MIME signed; the signed content was read.
        var signed: Bool
        /// The message (or a part of it) is S/MIME encrypted and was not read.
        var encrypted: Bool
        /// Each S/MIME signature met, checked (mailin's verdict rules; SMIMEReading).
        var signatures: [SMIMEReading.Signature] = []
        /// An encrypted part was opened with the recipient's key from the keychain and read.
        var decrypted = false
        /// Why each encrypted part that stayed locked was not opened.
        var lockedReasons: [String] = []
    }

    nonisolated static let maxDepth = 6
    nonisolated static let maxAttachments = 1_000
    nonisolated static let maxStagedBytes = 2_000_000_000

    private struct Accumulator {
        var pieces: [String] = []
        var attachments: [URL] = []
        var notRead: [NotReadAttachment] = []
        var signed = false
        var encrypted = false
        var signatures: [SMIMEReading.Signature] = []
        var decrypted = false
        var lockedReasons: [String] = []
        /// The outermost message's From (a valid signature vouches for the sender only when its certificate names it).
        var from: String?
        /// nil: the identities in this Mac's keychain (searched only when an encrypted part is met).
        var keyOperation: CMSPrivateKeyOperation?
        let dir: URL?
        var created = false
        var stagedBytes = 0
    }

    /// The text of a message and its attachments (staged under a fresh folder when `stageAttachments`).
    nonisolated static func decodeBody(headers: [String: String], body: String, for sourceURL: URL,
                                       stageAttachments: Bool = true,
                                       keyOperation: CMSPrivateKeyOperation? = nil) -> DecodedBody {
        let dir = stageAttachments
            ? FileManager.default.temporaryDirectory
                .appendingPathComponent("kalsmritikosh-email-attachments", isDirectory: true)
                .appendingPathComponent(sourceURL.lastPathComponent + "-" + UUID().uuidString.prefix(8), isDirectory: true)
            : nil
        var acc = Accumulator(from: headers["from"].map { EmailLoader.decodeRFC2047($0) }, keyOperation: keyOperation, dir: dir)
        decodeEntity(headers: headers, body: body, into: &acc, depth: 0)
        if !acc.notRead.isEmpty {
            KalsmritikoshLog.ingestion.notice("E-mail: \(acc.notRead.count, privacy: .public) attachment(s) not read (\(Set(acc.notRead.map(\.reason)).sorted().joined(separator: ","), privacy: .public))")
        }
        return DecodedBody(text: acc.pieces.joined(separator: "\n\n"), attachments: acc.attachments, notRead: acc.notRead,
                           signed: acc.signed, encrypted: acc.encrypted, signatures: acc.signatures,
                           decrypted: acc.decrypted, lockedReasons: acc.lockedReasons)
    }

    private nonisolated static func decodeEntity(headers: [String: String], body: String, into acc: inout Accumulator, depth: Int) {
        let ct = headers["content-type"] ?? ""
        let mime = ct.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
        if mime.hasPrefix("multipart/") {
            guard let boundary = MailHeaderParameter.value(ct, "boundary") ?? MIMEPart.extractParam(ct, key: "boundary") else {
                acc.pieces.append(body)
                return
            }
            let parts = MIMEParser.parseMultipart(body: body, boundary: boundary)
            // multipart/signed: the signature checked against the first part exactly as it was signed.
            if mime == "multipart/signed",
               let sig = parts.first(where: { ["application/pkcs7-signature", "application/x-pkcs7-signature"].contains($0.contentType) }) {
                acc.signed = true
                acc.signatures.append(SMIMEReading.verify(signedData: sig.body,
                                                          detachedContent: SMIMEReading.detachedSignedEntity(body: body, boundary: boundary),
                                                          from: acc.from))
            }
            for part in parts {
                handle(part, into: &acc, depth: depth)
            }
            return
        }
        if mime.isEmpty || mime.hasPrefix("text/") {
            // Single-part text: transfer-decoded as before (a QP soft break must never split a word), uuencoded files out.
            let text = MIMEParser.decodeSinglePartBody(body, headers: headers) ?? body
            appendText(text, into: &acc)
            return
        }
        // A message whose whole body is one non-text part (an S/MIME body, winmail.dat, a PDF sent on its own).
        handle(MIMEPart(headers: headers, body: MIMEParser.transferDecoded(body, headers: headers)), into: &acc, depth: depth)
    }

    private nonisolated static func handle(_ part: MIMEPart, into acc: inout Accumulator, depth: Int) {
        let type = part.contentType
        let name = part.filename
        let lowerName = name?.lowercased() ?? ""
        let smimeType = part.headers["content-type"].flatMap { MailHeaderParameter.value($0, "smime-type") }?.lowercased()
        // The detached signature of a signed message: not a document.
        if type == "application/pkcs7-signature" || type == "application/x-pkcs7-signature" || lowerName.hasSuffix(".p7s") {
            acc.signed = true
            return
        }
        if depth < maxDepth, type == "application/pkcs7-mime" || type == "application/x-pkcs7-mime" || lowerName.hasSuffix(".p7m") {
            switch CMSContent.read(part.body) {
            case .signed(let content):
                acc.signed = true
                acc.signatures.append(SMIMEReading.verify(signedData: part.body, detachedContent: nil, from: acc.from))
                let raw = String(data: content, encoding: .utf8) ?? String(decoding: content, as: UTF8.self)
                let (h, b) = EmailStructuralParser.splitHeadersAndBody(raw)
                decodeEntity(headers: h, body: b, into: &acc, depth: depth + 1)
                return
            case .encrypted:
                openEncrypted(part, name: name, into: &acc, depth: depth)
                return
            case .other:
                if smimeType == "enveloped-data" || smimeType == "authenveloped-data" {
                    openEncrypted(part, name: name, into: &acc, depth: depth)
                    return
                }
            }
        }
        if depth < maxDepth, type == "application/ms-tnef" || type == "application/vnd.ms-tnef" || lowerName == "winmail.dat"
            || TNEFReader.isTNEF(part.body), let message = TNEFReader.read(part.body) {
            expand(message, into: &acc, depth: depth)
            return
        }
        // A text part marked as an attachment is a FILE (staged, ingested as its own source with its name and its parent
        // link) when attachments are staged — folding it into the body lost the attachment entirely.
        if part.isText && !(part.isAttachment && acc.dir != nil) {
            let text = part.decodedText()
            appendText(part.contentType == "text/html" ? stripHTMLTags(text) : text, into: &acc)
            return
        }
        guard acc.dir != nil else { return }
        if type == "message/rfc822" || type == "message/global" {
            // A forwarded message: an .eml of its own (its own attachments read in turn).
            var fileName = name ?? ""
            if fileName.isEmpty {
                let (inner, _) = EmailStructuralParser.splitHeadersAndBody(String(decoding: part.body.prefix(64 * 1024), as: UTF8.self))
                let subject = EmailLoader.decodeRFC2047(inner["subject"] ?? "").trimmingCharacters(in: .whitespaces)
                fileName = String((subject.isEmpty ? "attached message" : subject).prefix(80))
            }
            if (fileName as NSString).pathExtension.lowercased() != "eml" { fileName += ".eml" }
            stage(part.body, name: fileName, mime: "message/rfc822", into: &acc)
            return
        }
        stage(part.body, name: name, mime: part.headers["content-type"] ?? type, into: &acc)
    }

    /// An S/MIME encrypted part: opened with the recipient's key and read like any message, or recorded as not read
    /// with the reason.
    private nonisolated static func openEncrypted(_ part: MIMEPart, name: String?, into acc: inout Accumulator, depth: Int) {
        switch SMIMEReading.open(part.body, keyOperation: acc.keyOperation) {
        case .content(let content, _):
            acc.decrypted = true
            let raw = String(data: content, encoding: .utf8) ?? String(decoding: content, as: UTF8.self)
            let (h, b) = EmailStructuralParser.splitHeadersAndBody(raw)
            decodeEntity(headers: h, body: b, into: &acc, depth: depth + 1)
        case .locked(let reason):
            acc.encrypted = true
            acc.lockedReasons.append(reason)
            acc.notRead.append(NotReadAttachment(name: name ?? "smime.p7m", reason: notReadEncrypted))
        }
    }

    /// A text piece of the body; files uuencoded inside it are staged and taken out of the text.
    private nonisolated static func appendText(_ text: String, into acc: inout Accumulator) {
        if acc.dir != nil, let found = UUEncodedFiles.extract(text) {
            acc.pieces.append(found.text)
            for f in found.files { stage(f.data, name: f.name, mime: "", into: &acc) }
        } else {
            acc.pieces.append(text)
        }
    }

    /// winmail.dat: its text joins the message; each file inside it, and each message attached inside it, is staged.
    private nonisolated static func expand(_ m: TNEFReader.Message, into acc: inout Accumulator, depth: Int) {
        if let text = tnefText(m), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { appendText(text, into: &acc) }
        guard acc.dir != nil else { return }
        for a in m.attachments {
            if let inner = a.message {
                let rebuilt = rebuilt(inner, origin: "a message attached inside winmail.dat (TNEF)")
                stage(rebuilt.emlData(), name: String((inner.subject?.isEmpty == false ? inner.subject! : "attached message").prefix(80)) + ".eml",
                      mime: "message/rfc822", into: &acc)
            } else if let data = a.data, !data.isEmpty {
                stage(data, name: a.name, mime: a.mimeType ?? "", into: &acc)
            }
        }
    }

    /// The text of a TNEF message: plain, else HTML without tags, else the compressed RTF body.
    nonisolated static func tnefText(_ m: TNEFReader.Message) -> String? {
        if let b = m.body, !b.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return b }
        if let h = m.html, !h.isEmpty { return DocxLoader.stripTags(h) }
        if let r = m.rtfCompressed { return decompressRTFLZFu(r) }
        return nil
    }

    /// A TNEF message as an e-mail of its own (its files and attached messages included).
    nonisolated static func rebuilt(_ m: TNEFReader.Message, origin: String, depth: Int = 0) -> RebuiltEmail {
        var r = RebuiltEmail()
        r.from = m.from ?? ""
        r.to = m.to ?? ""
        r.cc = m.cc ?? ""
        r.subject = m.subject ?? ""
        r.date = m.sent
        r.messageID = m.messageID
        r.body = tnefText(m) ?? ""
        r.origin = origin
        for a in m.attachments {
            if let inner = a.message, depth < RebuiltEmail.maxDepth {
                r.messages.append(rebuilt(inner, origin: origin, depth: depth + 1))
            } else if let data = a.data {
                r.files.append(.init(name: a.name ?? "attachment", mimeType: a.mimeType ?? "application/octet-stream", data: data))
            }
        }
        return r
    }

    private nonisolated static func stage(_ data: Data, name: String?, mime: String, into acc: inout Accumulator) {
        guard let dir = acc.dir else { return }
        let label = name ?? "attachment"
        guard acc.attachments.count < maxAttachments, acc.stagedBytes + data.count <= maxStagedBytes else {
            acc.notRead.append(NotReadAttachment(name: label, reason: notReadLimit))
            return
        }
        if let url = stageAttachment(data, filename: name, contentType: mime, in: dir, created: &acc.created) {
            acc.attachments.append(url)
            acc.stagedBytes += data.count
        } else {
            acc.notRead.append(NotReadAttachment(name: label, reason: notReadUnwritable))
        }
    }

    /// Tags dropped and the common entities decoded (the multipart path's long-standing HTML treatment).
    private nonisolated static func stripHTMLTags(_ s: String) -> String {
        s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
    }

    /// An Outlook message attached inside a .msg (an embedded message storage) as an e-mail of its own: its headers and
    /// text, its attached files, and the messages attached to it (nested to `RebuiltEmail.maxDepth`).
    nonisolated static func rebuiltMSG(_ ole2: OLE2Reader, storageIndex: Int, origin: String, depth: Int = 0) -> RebuiltEmail {
        let props = ole2.readMAPIProperties(inEmbeddedMessageAt: storageIndex)
        let fields = MSGStructuralParser.headerFields(from: props)
        var r = RebuiltEmail()
        r.from = fields["from"] ?? ""
        r.to = fields["to"] ?? ""
        r.cc = fields["cc"] ?? ""
        r.subject = fields["subject"] ?? ""
        r.date = props.dateProperty(.messageDeliveryTime) ?? props.dateProperty(.clientSubmitTime) ?? props.dateProperty(.creationTime)
        r.messageID = props.stringProperty(.internetMessageId)
        r.body = MSGStructuralParser.body(from: props)
        r.origin = origin
        for storage in ole2.attachmentStorages(inStorageAt: storageIndex) {
            let a = ole2.readMAPIProperties(inStorageAt: storage.index)
            if let inner = ole2.embeddedMessageStorage(inAttachmentAt: storage.index) {
                if depth < RebuiltEmail.maxDepth { r.messages.append(rebuiltMSG(ole2, storageIndex: inner.index, origin: origin, depth: depth + 1)) }
            } else if let bytes = a.binaryProperty(.attachDataBinary), !bytes.isEmpty {
                r.files.append(.init(name: MSGStructuralParser.attachmentName(from: a) ?? "attachment",
                                     mimeType: a.stringProperty(.attachMimeTag) ?? "application/octet-stream", data: bytes))
            }
        }
        return r
    }
}
