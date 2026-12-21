//
//  CaseMailText.swift
//  KalsmritikoshViewer
//
//  Format coverage D15 (2026-12-21) — an e-mail message (.eml, and Apple Mail's .emlx) read ON THIS DEVICE as a message,
//  not as its raw source: the From/To/Cc/Date/Subject headers (RFC 2047 encoded words decoded) and the body text — a
//  text/plain part in preference to text/html (whose tags are dropped), quoted-printable and base64 undone, each part in its
//  declared character set (the shared `TextEncodingDecoder` when none is declared or it is unknown). Before this the phone
//  stored "=?utf-8?b?6KuL5rGC5pu4?=" and base64 lines, so a non-ASCII word in a message was never found.
//
//  Attached files are listed by name and NOT read on this device (they are read on the Mac, each as its own document):
//  the part is then partly read with the reason, so an attachment is never taken as examined.
//
//  Rows are numbered from 1 in reading order: the headers, then the body's lines.
//

import Foundation
#if canImport(Kalsmritikosh)
@testable import Kalsmritikosh
#endif

nonisolated enum CaseMailText {

    /// The reading of an e-mail message, or nil when the bytes do not start with a message's headers.
    static func read(_ data: Data) -> CaseReadResult? {
        // Byte-preserving (one byte, one character); line ends as "\n" ("\r\n" is one Character in Swift).
        guard var raw = String(data: data, encoding: .isoLatin1)?.replacingOccurrences(of: "\r\n", with: "\n") else { return nil }
        // Apple Mail's .emlx: the message's byte count on the first line, the message, then a property list.
        if let firstBreak = raw.firstIndex(of: "\n"), let count = Int(raw[..<firstBreak].trimmingCharacters(in: .whitespacesAndNewlines)), count > 0 {
            let body = raw[raw.index(after: firstBreak)...]
            raw = String(body.prefix(count))
        }
        guard isMessage(raw) else { return nil }
        let message = Part(raw)
        var rows: [String] = []
        for name in ["From", "To", "Cc", "Date", "Subject"] {
            if let value = message.header(name).map(decodeWords), !value.isEmpty { rows.append("\(name): \(value)") }
        }
        var attachments: [String] = []
        let body = bodyText(message, attachments: &attachments)
        for line in body.components(separatedBy: .newlines) {
            let t = line.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { rows.append(t) }
        }
        let segments = rows.enumerated().map { CaseReadSegment(locator: .row, start: Double($0.offset + 1), end: Double($0.offset + 1), text: $0.element) }
        var r: CaseReadResult
        if segments.isEmpty {
            r = .notRead("plainText", attachments.isEmpty ? .noTextFound : .attachmentsNotRead)
        } else {
            r = CaseReadResult(method: "plainText", status: .read, reason: attachments.isEmpty ? nil : .attachmentsNotRead, segments: segments)
        }
        r.unreadAttachments = attachments
        // Each attachment's place: after the message's last row (the coverage says partly read; a retry reads it again).
        r.unreadPages = attachments.indices.map { segments.count + $0 + 1 }
        return r
    }

    /// A message starts with header fields (and continuation lines) up to the first empty line; at least two of them are
    /// fields every message carries (From, To, Date, Subject, Message-ID, MIME-Version, Received, Return-Path).
    static func isMessage(_ raw: String) -> Bool {
        let head = raw.prefix(64 * 1024)
        var known = 0, fields = 0
        for line in head.split(separator: "\n", omittingEmptySubsequences: false) {
            let l = line.hasSuffix("\r") ? line.dropLast() : line
            if l.isEmpty { break }
            if l.first == " " || l.first == "\t" { guard fields > 0 else { return false }; continue }
            guard let colon = l.firstIndex(of: ":"), colon != l.startIndex,
                  l[..<colon].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) else { return false }
            fields += 1
            if ["from", "to", "date", "subject", "message-id", "mime-version", "received", "return-path"].contains(l[..<colon].lowercased()) { known += 1 }
        }
        return known >= 2
    }

    /// One MIME part: its headers (unfolded, by lower-cased name) and its raw body (Latin-1, byte-preserving).
    nonisolated struct Part {
        var headers: [(String, String)] = []
        var body: String

        init(_ raw: String) {
            let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
            let split = normalized.range(of: "\n\n")
            let head = split.map { String(normalized[..<$0.lowerBound]) } ?? normalized
            body = split.map { String(normalized[$0.upperBound...]) } ?? ""
            for line in head.components(separatedBy: "\n") {
                if (line.hasPrefix(" ") || line.hasPrefix("\t")), !headers.isEmpty {
                    headers[headers.count - 1].1 += " " + line.trimmingCharacters(in: .whitespaces)
                } else if let colon = line.firstIndex(of: ":") {
                    headers.append((line[..<colon].lowercased(),
                                    CaseMailText.rawHeader(line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces))))
                }
            }
        }

        func header(_ name: String) -> String? { headers.first { $0.0 == name.lowercased() }?.1 }

        /// "text/plain; charset=utf-8" → ("text/plain", ["charset": "utf-8"]).
        func field(_ name: String) -> (value: String, params: [String: String]) {
            guard let raw = header(name) else { return ("", [:]) }
            let pieces = raw.split(separator: ";", omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) }
            var params: [String: String] = [:]
            for p in pieces.dropFirst() {
                guard let eq = p.firstIndex(of: "=") else { continue }
                var v = p[p.index(after: eq)...].trimmingCharacters(in: .whitespaces)
                if v.hasPrefix("\""), v.hasSuffix("\""), v.count >= 2 { v = String(v.dropFirst().dropLast()) }
                params[p[..<eq].trimmingCharacters(in: .whitespaces).lowercased()] = v
            }
            return ((pieces.first ?? "").lowercased(), params)
        }

        var contentType: String { let t = field("Content-Type").value; return t.isEmpty ? "text/plain" : t }

        /// The attachment's name (Content-Disposition filename, else Content-Type name), decoded.
        var filename: String? {
            (field("Content-Disposition").params["filename"] ?? field("Content-Type").params["name"]).map(CaseMailText.decodeWords)
        }

        var isAttachment: Bool {
            field("Content-Disposition").value == "attachment" || (filename != nil && !contentType.hasPrefix("multipart/"))
        }

        /// The body's bytes with the transfer encoding undone.
        var decodedBytes: Data {
            let bytes = Data(body.unicodeScalars.map { UInt8(truncatingIfNeeded: $0.value) })
            switch (header("Content-Transfer-Encoding") ?? "").lowercased().trimmingCharacters(in: .whitespaces) {
            case "base64":
                let compact = body.filter { !$0.isWhitespace }
                return Data(base64Encoded: compact, options: .ignoreUnknownCharacters) ?? Data()
            case "quoted-printable": return CaseMailText.quotedPrintable(bytes)
            default: return bytes
            }
        }

        /// The body as text, in its declared character set.
        var text: String { CaseMailText.decode(decodedBytes, charset: field("Content-Type").params["charset"]) }

        var children: [Part] {
            guard let boundary = field("Content-Type").params["boundary"], !boundary.isEmpty else { return [] }
            var out: [Part] = []
            let marker = "--" + boundary
            let pieces = body.components(separatedBy: marker)
            for piece in pieces.dropFirst() {
                if piece.hasPrefix("--") { break }    // the closing boundary
                var p = piece
                if p.hasPrefix("\n") { p.removeFirst() }
                if p.hasSuffix("\n") { p.removeLast() }
                out.append(Part(p))
            }
            return out
        }
    }

    /// The text of a message or part (text/plain first, text/html as text otherwise); attachments' names are collected.
    static func bodyText(_ part: Part, attachments: inout [String]) -> String {
        let type = part.contentType
        if type.hasPrefix("multipart/") {
            let children = part.children
            if type == "multipart/alternative" {
                for child in children where child.isAttachment { attachments.append(child.filename ?? child.contentType) }
                let texts = children.filter { !$0.isAttachment }
                if let plain = texts.first(where: { $0.contentType == "text/plain" }) { return plain.text }
                if let html = texts.first(where: { $0.contentType == "text/html" }) { return htmlText(html.text) }
                return texts.map { bodyText($0, attachments: &attachments) }.first { !$0.isEmpty } ?? ""
            }
            var out: [String] = []
            for child in children {
                let t = bodyText(child, attachments: &attachments)
                if !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { out.append(t) }
            }
            return out.joined(separator: "\n")
        }
        if part.isAttachment || !(type.hasPrefix("text/") || type == "message/rfc822") {
            attachments.append(part.filename ?? type)
            return ""
        }
        if type == "message/rfc822" {
            // A forwarded message inside: its own headers and text.
            let inner = Part(String(data: part.decodedBytes, encoding: .isoLatin1) ?? "")
            var lines: [String] = []
            for name in ["From", "Date", "Subject"] { if let v = inner.header(name).map(decodeWords) { lines.append("\(name): \(v)") } }
            lines.append(bodyText(inner, attachments: &attachments))
            return lines.joined(separator: "\n")
        }
        return type == "text/html" ? htmlText(part.text) : part.text
    }

    // MARK: Decoding

    /// A header value as written: 8-bit bytes in a header are UTF-8 when they form valid UTF-8 (else left as Latin-1).
    static func rawHeader(_ latin1: String) -> String {
        guard latin1.unicodeScalars.contains(where: { $0.value > 0x7F }) else { return latin1 }
        let bytes = Data(latin1.unicodeScalars.map { UInt8(truncatingIfNeeded: $0.value) })
        return String(data: bytes, encoding: .utf8) ?? latin1
    }

    static func decode(_ bytes: Data, charset: String?) -> String {
        if let charset, !charset.isEmpty {
            let cf = CFStringConvertIANACharSetNameToEncoding(charset as CFString)
            if cf != kCFStringEncodingInvalidId {
                let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
                if let s = String(data: bytes, encoding: encoding) { return s }
            }
        }
        return TextEncodingDecoder.decode(bytes).text
    }

    static func quotedPrintable(_ bytes: Data) -> Data {
        var out = Data()
        let b = [UInt8](bytes)
        var i = 0
        func hex(_ c: UInt8) -> UInt8? {
            switch c {
            case 0x30...0x39: return c - 0x30
            case 0x41...0x46: return c - 0x37
            case 0x61...0x66: return c - 0x57
            default: return nil
            }
        }
        while i < b.count {
            if b[i] == 0x3D {   // "="
                if i + 1 < b.count, b[i + 1] == 0x0A { i += 2; continue }                       // soft break
                if i + 2 < b.count, b[i + 1] == 0x0D, b[i + 2] == 0x0A { i += 3; continue }
                if i + 2 < b.count, let h = hex(b[i + 1]), let l = hex(b[i + 2]) { out.append(h << 4 | l); i += 3; continue }
            }
            out.append(b[i])
            i += 1
        }
        return out
    }

    /// RFC 2047 encoded words ("=?utf-8?b?…?=", "=?iso-8859-1?q?…?="); whitespace between two encoded words is dropped.
    static func decodeWords(_ value: String) -> String {
        guard value.contains("=?") else { return value }
        guard let regex = try? NSRegularExpression(pattern: "=\\?([^?]+)\\?([bBqQ])\\?([^?]*)\\?=") else { return value }
        let ns = value as NSString
        var out = ""
        var cursor = 0
        var lastWasWord = false
        for m in regex.matches(in: value, range: NSRange(location: 0, length: ns.length)) {
            let between = ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            if !(lastWasWord && between.trimmingCharacters(in: .whitespaces).isEmpty) { out += between }
            let charset = ns.substring(with: m.range(at: 1)).split(separator: "*").first.map(String.init) ?? "utf-8"
            let mode = ns.substring(with: m.range(at: 2)).lowercased()
            let payload = ns.substring(with: m.range(at: 3))
            let bytes: Data
            if mode == "b" {
                bytes = Data(base64Encoded: payload, options: .ignoreUnknownCharacters) ?? Data()
            } else {
                bytes = quotedPrintable(Data(payload.replacingOccurrences(of: "_", with: " ").utf8))
            }
            out += decode(bytes, charset: charset)
            cursor = m.range.location + m.range.length
            lastWasWord = true
        }
        out += ns.substring(from: cursor)
        return out
    }

    /// HTML as text: scripts and styles dropped, block ends as line breaks, tags removed, entities decoded. (The HTML
    /// importer of NSAttributedString needs the main thread and may load resources; this never does.)
    static func htmlText(_ html: String) -> String {
        var s = html
        for (pattern, replacement) in [("(?is)<(script|style|head)\\b.*?</\\1\\s*>", ""),
                                       ("(?i)<br\\s*/?>", "\n"),
                                       ("(?i)</(p|div|tr|li|h[1-6]|table|blockquote)\\s*>", "\n"),
                                       ("(?s)<[^>]*>", "")] {
            s = s.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return entities(s)
    }

    static func entities(_ s: String) -> String {
        guard s.contains("&"), let regex = try? NSRegularExpression(pattern: "&(#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z]+);") else { return s }
        let named: [String: String] = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "euro": "€", "pound": "£", "yen": "¥", "copy": "©", "ndash": "–", "mdash": "—", "hellip": "…"]
        let ns = s as NSString
        var out = ""
        var cursor = 0
        for m in regex.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            let name = ns.substring(with: m.range(at: 1))
            var replacement: String?
            if name.hasPrefix("#x") || name.hasPrefix("#X") {
                replacement = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
            } else if name.hasPrefix("#") {
                replacement = UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
            } else {
                replacement = named[name.lowercased()]
            }
            out += replacement ?? ns.substring(with: m.range)
            cursor = m.range.location + m.range.length
        }
        out += ns.substring(from: cursor)
        return out
    }
}
