//
//  MailFixtureBytes.swift
//  KalsmritikoshTests
//
//  E-mail and attachments (2026-12-21) — the bytes of the e-mail shapes the Mac and the phone must both read, built in
//  the test (synthetic, fictional people; no third-party code): RFC 822 messages with MIME parts, a forwarded message
//  (message/rfc822), Outlook's winmail.dat (a TNEF stream), S/MIME signed and encrypted bodies (CMS, DER), uuencoded
//  text, RFC 2231 file names.
//

import Foundation
import CoreGraphics
import ImageIO

enum MailFixtureBytes {

    // MARK: RFC 822

    struct Part {
        var headers: [String]
        var body: Data
        init(_ headers: [String], _ body: Data) { self.headers = headers; self.body = body }
        init(_ headers: [String], text: String) { self.headers = headers; self.body = Data(text.utf8) }
    }

    /// A multipart/mixed message with the given top headers (From/To/Subject/Date added when missing) and parts.
    static func multipart(_ headers: [String] = [], subtype: String = "mixed", parts: [Part], boundary: String = "kals-b1") -> Data {
        var s = ""
        var head = headers
        if !head.contains(where: { $0.lowercased().hasPrefix("from:") }) { head.append("From: Case Desk <desk@example.org>") }
        if !head.contains(where: { $0.lowercased().hasPrefix("to:") }) { head.append("To: investigator@example.org") }
        if !head.contains(where: { $0.lowercased().hasPrefix("subject:") }) { head.append("Subject: Documents") }
        if !head.contains(where: { $0.lowercased().hasPrefix("date:") }) { head.append("Date: Sat, 14 Mar 2026 10:00:00 +0000") }
        head.append("MIME-Version: 1.0")
        head.append("Content-Type: multipart/\(subtype); boundary=\"\(boundary)\"")
        s += head.joined(separator: "\r\n") + "\r\n\r\n"
        var out = Data(s.utf8)
        for p in parts {
            out.append(Data(("--\(boundary)\r\n" + p.headers.joined(separator: "\r\n") + "\r\n\r\n").utf8))
            out.append(p.body)
            out.append(Data("\r\n".utf8))
        }
        out.append(Data("--\(boundary)--\r\n".utf8))
        return out
    }

    /// A single-part message (the body is the given bytes under the given Content-Type / transfer encoding).
    static func single(_ headers: [String], contentType: String, encoding: String? = nil, body: Data) -> Data {
        var head = headers
        if !head.contains(where: { $0.lowercased().hasPrefix("from:") }) { head.append("From: Case Desk <desk@example.org>") }
        if !head.contains(where: { $0.lowercased().hasPrefix("to:") }) { head.append("To: investigator@example.org") }
        if !head.contains(where: { $0.lowercased().hasPrefix("subject:") }) { head.append("Subject: Documents") }
        head.append("MIME-Version: 1.0")
        head.append("Content-Type: \(contentType)")
        if let encoding { head.append("Content-Transfer-Encoding: \(encoding)") }
        var out = Data((head.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        out.append(body)
        return out
    }

    static func base64Lines(_ d: Data) -> Data {
        Data(d.base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed]).utf8)
    }

    static func textPart(_ text: String, type: String = "text/plain; charset=utf-8") -> Part {
        Part(["Content-Type: \(type)", "Content-Transfer-Encoding: 8bit"], text: text)
    }

    static func filePart(_ name: String, type: String, _ data: Data, disposition: String = "attachment", extra: [String] = []) -> Part {
        Part(["Content-Type: \(type); name=\"\(name)\"", "Content-Disposition: \(disposition); filename=\"\(name)\"",
              "Content-Transfer-Encoding: base64"] + extra, base64Lines(data))
    }

    /// A small PNG (a grey page with a dark bar whose place depends on `seed`, so two pictures differ in bytes — hash-first
    /// dedup would otherwise fold them), large enough to be read by recognition, decodable by Image I/O.
    static func png(seed: Int = 0) -> Data {
        guard let ctx = CGContext(data: nil, width: 320, height: 160, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return Data() }
        ctx.setFillColor(gray: 0.92, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 320, height: 160))
        ctx.setFillColor(gray: 0.1, alpha: 1)
        ctx.fill(CGRect(x: 20 + CGFloat(seed % 5) * 10, y: 40 + CGFloat(seed % 3) * 20, width: 240, height: 24))
        guard let image = ctx.makeImage() else { return Data() }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, "public.png" as CFString, 1, nil) else { return Data() }
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
        return data as Data
    }

    /// A one-page PDF whose page text is `text` (no compression).
    static func pdf(_ text: String) -> Data {
        let escaped = text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "(", with: "\\(").replacingOccurrences(of: ")", with: "\\)")
        let stream = "BT /F1 18 Tf 40 700 Td (\(escaped)) Tj ET"
        var objs: [String] = []
        objs.append("<< /Type /Catalog /Pages 2 0 R >>")
        objs.append("<< /Type /Pages /Kids [3 0 R] /Count 1 >>")
        objs.append("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>")
        objs.append("<< /Length \(stream.utf8.count) >>\nstream\n\(stream)\nendstream")
        objs.append("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
        var out = "%PDF-1.4\n"
        var offsets: [Int] = []
        for (i, o) in objs.enumerated() {
            offsets.append(out.utf8.count)
            out += "\(i + 1) 0 obj\n\(o)\nendobj\n"
        }
        let xref = out.utf8.count
        out += "xref\n0 \(objs.count + 1)\n0000000000 65535 f \n"
        for off in offsets { out += String(format: "%010d 00000 n \n", off) }
        out += "trailer\n<< /Size \(objs.count + 1) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n"
        return Data(out.utf8)
    }

    /// A stored ZIP holding one text file (no compression).
    static func zip(_ name: String, _ content: Data) -> Data {
        func le16(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)] }
        func le32(_ v: UInt32) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 24) & 0xFF)] }
        let crc = crc32(content)
        let nameBytes = Array(name.utf8)
        var local: [UInt8] = [0x50, 0x4B, 0x03, 0x04] + le16(20) + le16(0) + le16(0) + le16(0) + le16(0) + le32(crc)
        local += le32(UInt32(content.count)) + le32(UInt32(content.count)) + le16(nameBytes.count) + le16(0) + nameBytes
        local += [UInt8](content)
        var central: [UInt8] = [0x50, 0x4B, 0x01, 0x02] + le16(20) + le16(20) + le16(0) + le16(0) + le16(0) + le16(0) + le32(crc)
        central += le32(UInt32(content.count)) + le32(UInt32(content.count)) + le16(nameBytes.count) + le16(0) + le16(0) + le16(0) + le16(0)
        central += le32(0) + le32(0) + nameBytes
        var end: [UInt8] = [0x50, 0x4B, 0x05, 0x06] + le16(0) + le16(0) + le16(1) + le16(1)
        end += le32(UInt32(central.count)) + le32(UInt32(local.count)) + le16(0)
        return Data(local + central + end)
    }

    static func crc32(_ d: Data) -> UInt32 {
        var table = [UInt32](repeating: 0, count: 256)
        for i in 0..<256 {
            var c = UInt32(i)
            for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
            table[i] = c
        }
        var crc: UInt32 = 0xFFFFFFFF
        for b in d { crc = table[Int((crc ^ UInt32(b)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFFFFFF
    }

    // MARK: uuencode

    static func uuencode(_ name: String, _ data: Data) -> String {
        var out = "begin 644 \(name)\n"
        let bytes = [UInt8](data)
        var i = 0
        func ch(_ v: UInt8) -> Character { Character(UnicodeScalar(v == 0 ? 0x60 : v + 0x20)) }
        while i < bytes.count {
            let n = min(45, bytes.count - i)
            var line = String(ch(UInt8(n)))
            var j = i
            while j < i + n {
                let a = bytes[j], b = j + 1 < bytes.count ? bytes[j + 1] : 0, c = j + 2 < bytes.count ? bytes[j + 2] : 0
                line.append(ch(a >> 2)); line.append(ch(((a & 3) << 4) | (b >> 4)))
                line.append(ch(((b & 0xF) << 2) | (c >> 6))); line.append(ch(c & 0x3F))
                j += 3
            }
            out += line + "\n"
            i += n
        }
        out += "`\nend\n"
        return out
    }

    // MARK: TNEF (winmail.dat)

    /// A TNEF stream: the message's subject and body, then each file as an attachment (attAttachRenddata, attAttachTitle,
    /// attAttachData), checksums as [MS-OXTNEF] asks.
    static func tnef(subject: String, body: String, files: [(name: String, data: Data)]) -> Data {
        var out = Data([0x78, 0x9F, 0x3E, 0x22, 0x01, 0x00])
        func attr(_ level: UInt8, _ id: UInt32, _ value: Data) {
            out.append(level)
            for k in 0..<4 { out.append(UInt8((id >> (8 * k)) & 0xFF)) }
            let n = UInt32(value.count)
            for k in 0..<4 { out.append(UInt8((n >> (8 * k)) & 0xFF)) }
            out.append(value)
            let sum = value.reduce(0) { ($0 + UInt32($1)) & 0xFFFF }
            out.append(UInt8(sum & 0xFF)); out.append(UInt8((sum >> 8) & 0xFF))
        }
        attr(1, 0x0001_8004, Data((subject + "\0").utf8))
        attr(1, 0x0001_800C, Data((body + "\0").utf8))
        for f in files {
            attr(2, 0x0006_9002, Data(repeating: 0, count: 14))
            attr(2, 0x0001_8010, Data((f.name + "\0").utf8))
            attr(2, 0x0006_800F, f.data)
        }
        return out
    }

    // MARK: CMS (S/MIME)

    static func der(_ tag: UInt8, _ content: Data) -> Data {
        var out = Data([tag])
        let n = content.count
        if n < 0x80 { out.append(UInt8(n)) }
        else if n < 0x100 { out.append(0x81); out.append(UInt8(n)) }
        else if n < 0x10000 { out.append(0x82); out.append(UInt8(n >> 8)); out.append(UInt8(n & 0xFF)) }
        else { out.append(0x83); out.append(UInt8(n >> 16)); out.append(UInt8((n >> 8) & 0xFF)); out.append(UInt8(n & 0xFF)) }
        out.append(content)
        return out
    }

    static let oidData = Data([0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x01])
    static let oidSignedData = Data([0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02])
    static let oidEnvelopedData = Data([0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x03])

    /// SignedData wrapping `content` (a MIME entity) — the signature set is empty: the readers do not check it.
    static func cmsSigned(_ content: Data) -> Data {
        let encap = der(0x30, der(0x06, oidData) + der(0xA0, der(0x04, content)))
        let signed = der(0x30, der(0x02, Data([1])) + der(0x31, Data()) + encap + der(0x31, Data()))
        return der(0x30, der(0x06, oidSignedData) + der(0xA0, signed))
    }

    /// EnvelopedData with opaque bytes (unreadable without the recipient's key, as a real one is).
    static func cmsEnveloped() -> Data {
        let enveloped = der(0x30, der(0x02, Data([0])) + der(0x31, der(0x30, Data(repeating: 0x5A, count: 24)))
                              + der(0x30, der(0x06, oidData) + der(0x30, der(0x06, Data([0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x03, 0x07])))
                                    + Data([0x80, 0x10]) + Data(repeating: 0xA5, count: 16)))
        return der(0x30, der(0x06, oidEnvelopedData) + der(0xA0, enveloped))
    }

    /// A signed message: the signed content is a multipart entity with text and a file.
    static func signedMessage(subject: String = "Signed documents", text: String, file: (name: String, type: String, data: Data)?) -> Data {
        var parts = [textPart(text)]
        if let file { parts.append(filePart(file.name, type: file.type, file.data)) }
        var innerData = Data("Content-Type: multipart/mixed; boundary=\"kals-signed\"\r\n\r\n".utf8)
        for p in parts {
            innerData.append(Data(("--kals-signed\r\n" + p.headers.joined(separator: "\r\n") + "\r\n\r\n").utf8))
            innerData.append(p.body); innerData.append(Data("\r\n".utf8))
        }
        innerData.append(Data("--kals-signed--\r\n".utf8))
        return single(["Subject: \(subject)"], contentType: "application/pkcs7-mime; smime-type=signed-data; name=\"smime.p7m\"",
                      encoding: "base64", body: base64Lines(cmsSigned(innerData)))
    }

    static func encryptedMessage(subject: String = "Encrypted documents") -> Data {
        single(["Subject: \(subject)"], contentType: "application/pkcs7-mime; smime-type=enveloped-data; name=\"smime.p7m\"",
               encoding: "base64", body: base64Lines(cmsEnveloped()))
    }

    // MARK: Shapes used by both suites

    /// A message forwarding another (message/rfc822) that carries a picture and a PDF, with an inline (cid) picture and a
    /// ZIP attachment on the outer message.
    static func forwarded(outerText: String = "Forwarding the documents, see attached.",
                          innerSubject: String = "Earlier remittance", innerText: String = "Inner message text PEN-9981.",
                          pdfText: String = "Receipt PDF-4471 Penhallow", zipText: String = "Zipped note ZIP-5520") -> Data {
        let inner = multipart(["Subject: \(innerSubject)", "From: Margaret Thornbury <m.thornbury@example.org>"],
                              parts: [textPart(innerText), filePart("receipt.pdf", type: "application/pdf", pdf(pdfText)),
                                      filePart("scan.png", type: "image/png", png(seed: 2))], boundary: "kals-inner")
        return multipart(["Subject: Fwd: \(innerSubject)"], parts: [
            textPart(outerText),
            filePart("logo.png", type: "image/png", png(seed: 1), disposition: "inline", extra: ["Content-ID: <logo@example.org>"]),
            Part(["Content-Type: message/rfc822", "Content-Disposition: attachment"], inner),
            filePart("notes.zip", type: "application/zip", zip("note.txt", Data(zipText.utf8))),
        ])
    }

    /// A message with winmail.dat holding a text file and the message's own body text.
    static func withWinmail(text: String = "See winmail.dat.", tnefBody: String = "TNEF body TNB-7310", fileName: String = "advice.txt",
                            fileText: String = "Remittance advice RA-6652 Thornbury") -> Data {
        multipart(["Subject: Advice (Outlook rich text)"], parts: [
            textPart(text),
            filePart("winmail.dat", type: "application/ms-tnef", tnef(subject: "Advice", body: tnefBody, files: [(fileName, Data(fileText.utf8))])),
        ])
    }

    /// A message whose text carries a uuencoded file.
    static func withUuencode(fileName: String = "note.txt", fileText: String = "Uuencoded note UUE-2208") -> Data {
        single(["Subject: Old mailer"], contentType: "text/plain; charset=us-ascii", encoding: "7bit",
               body: Data(("Dear all,\nthe note follows.\n\n" + uuencode(fileName, Data(fileText.utf8)) + "\nRegards\n").utf8))
    }

    /// A message with an RFC 2231 (UTF-8, percent-encoded) file name and an RFC 2047 encoded-word file name.
    static func withEncodedNames(text: String = "Two files with non-ASCII names.") -> Data {
        multipart(["Subject: Namen"], parts: [
            textPart(text),
            Part(["Content-Type: text/plain; charset=utf-8", "Content-Disposition: attachment; filename*=UTF-8''%E8%AB%8B%E6%B1%82%E6%9B%B8.txt",
                  "Content-Transfer-Encoding: base64"], base64Lines(Data("請求書 JP-6613 佐藤花子".utf8))),
            Part(["Content-Type: text/plain; charset=utf-8", "Content-Disposition: attachment; filename=\"=?UTF-8?B?w5xiZXJ3ZWlzdW5nLnR4dA==?=\"",
                  "Content-Transfer-Encoding: base64"], base64Lines(Data("Überweisung DE-5582 Schröder".utf8))),
        ])
    }

    /// A message with an iCalendar invitation attached.
    static func withInvite(summary: String = "Hearing INV-3390 with Thornbury") -> Data {
        let ics = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:inv-3390@example.org\r\nDTSTART:20260401T090000Z\r\nSUMMARY:\(summary)\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
        return multipart(["Subject: Invitation"], parts: [
            textPart("Please see the invitation."),
            filePart("invite.ics", type: "text/calendar; method=REQUEST", Data(ics.utf8)),
        ])
    }
}
