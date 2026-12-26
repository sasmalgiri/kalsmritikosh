//
//  MIMEParser.swift
//  Kalsmritikosh
//
//  Minimal RFC 5322 / 2045 multipart parser used by EmailLoader to:
//  (a) hand only the decoded text/plain or text/html body to extraction
//      (NEVER raw base64 or MIME-part bytes — T13.7), and
//  (b) surface real attachments as their own files so IngestCoordinator
//      can route them through the existing loader registry, with T7's
//      content-hash dedup catching the same attachment recurring across
//      many messages.
//
//  Handles multipart/mixed, multipart/alternative, multipart/related, and
//  unrolls nested multipart/* recursively. Base64 + quoted-printable
//  decoding. Folded headers. Anything more exotic falls through with
//  best-effort text decoding.
//

import Foundation

public nonisolated struct MIMEPart: Sendable {
    public let headers: [String: String]
    public let body: Data

    public nonisolated init(headers: [String: String], body: Data) {
        self.headers = headers
        self.body = body
    }

    /// Lower-cased major/minor type stripped of parameters
    /// ("text/plain", "application/pdf"). Defaults to text/plain if the
    /// part carries no Content-Type, per RFC 2045 §5.2.
    public var contentType: String {
        let raw = headers["content-type"] ?? "text/plain"
        let major = raw.split(separator: ";").first.map(String.init) ?? "text/plain"
        return major.trimmingCharacters(in: .whitespaces).lowercased()
    }

    public var isText: Bool { contentType.hasPrefix("text/") }

    /// IN-10 — a part the sender marked as a file (`Content-Disposition: attachment`), even when its type is text:
    /// a .txt / .csv / .html attachment is its own document with its own name, not more body text.
    public var isAttachment: Bool {
        headers["content-disposition"]?.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("attachment") == true
    }

    /// Charset declared in this part's Content-Type (e.g. "windows-1252").
    public var charset: String? {
        headers["content-type"].flatMap { Self.extractParam($0, key: "charset") }
    }

    /// Map a MIME charset name to a Foundation encoding. Covers the
    /// western-European sets that dominate legacy mail — without this,
    /// windows-1252 / ISO-8859-1 bodies read as UTF-8 turn accented
    /// characters into mojibake (é → Ã©, ' → â€™).
    public nonisolated static func encoding(forCharset charset: String?) -> String.Encoding? {
        guard let raw = charset?.lowercased().trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        if raw.contains("utf-8") || raw == "utf8" { return .utf8 }
        if raw.contains("utf-16") { return .utf16 }
        if raw.contains("1252") || raw.contains("windows-125") { return .windowsCP1252 }
        // ISO-8859-15 (Latin-9) adds €/Š/etc.; CP1252 is the closest
        // Foundation encoding that round-trips those glyphs.
        if raw.contains("8859-15") || raw.contains("latin-9") || raw.contains("latin9") { return .windowsCP1252 }
        if raw.contains("8859-1") || raw.contains("latin-1") || raw.contains("latin1") { return .isoLatin1 }
        if raw.contains("8859-2") || raw.contains("latin-2") || raw.contains("latin2") { return .isoLatin2 }
        if raw.contains("ascii") { return .ascii }
        return nil
    }

    /// Decode the (already transfer-decoded) body bytes to text using the
    /// part's declared charset, falling back to UTF-8 then Windows-1252.
    /// Never returns raw bytes.
    public nonisolated func decodedText() -> String {
        if let enc = Self.encoding(forCharset: charset), let s = String(data: body, encoding: enc) {
            return s
        }
        if let s = String(data: body, encoding: .utf8) { return s }
        if let s = String(data: body, encoding: .windowsCP1252) { return s }
        return String(decoding: body, as: UTF8.self)
    }

    /// The attachment's name as the sender wrote it: Content-Disposition `filename`, else Content-Type `name` — RFC 2231
    /// (`filename*=UTF-8''…` and `filename*0*=` continuations) and RFC 2047 encoded words decoded (e-mail and attachments,
    /// 2026-12-21: a Japanese or German file name used to arrive as "=?UTF-8?B?…?=" or was missed entirely).
    public var filename: String? {
        for (header, key) in [("content-disposition", "filename"), ("content-type", "name")] {
            guard let value = headers[header] else { continue }
            if let name = MailHeaderParameter.value(Self.unfold(value), key), !name.trimmingCharacters(in: .whitespaces).isEmpty {
                return name.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    /// Extracts a parameter from a header value (e.g. `boundary` from
    /// `Content-Type: multipart/mixed; boundary="abc"`). Handles quoted
    /// values and unquoted runs separated by semicolons.
    public nonisolated static func extractParam(_ header: String, key: String) -> String? {
        let lower = header.lowercased()
        let needle = "\(key)="
        guard let range = lower.range(of: needle) else { return nil }
        let offset = lower.distance(from: lower.startIndex, to: range.upperBound)
        let startIdx = header.index(header.startIndex, offsetBy: offset)
        let rest = header[startIdx...]
        if rest.first == "\"" {
            let inner = rest.dropFirst()
            if let endQuote = inner.firstIndex(of: "\"") {
                return String(inner[..<endQuote])
            }
        }
        if let endParam = rest.firstIndex(of: ";") {
            return String(rest[..<endParam]).trimmingCharacters(in: .whitespaces)
        }
        return String(rest).trimmingCharacters(in: .whitespaces)
    }

    private static func unfold(_ s: String) -> String {
        s.replacingOccurrences(of: "\r\n ", with: "")
            .replacingOccurrences(of: "\n ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public enum MIMEParser {
    /// Returns a flat list of LEAF parts; multipart/* containers are
    /// recursively unrolled.
    /// Nested multipart levels unrolled at most (a deeper part is kept as one leaf, never recursed into).
    nonisolated static let maxMultipartDepth = 32

    public nonisolated static func parseMultipart(body: String, boundary: String) -> [MIMEPart] {
        parseMultipart(body: body, boundary: boundary, depth: 0)
    }

    nonisolated static func parseMultipart(body: String, boundary: String, depth: Int) -> [MIMEPart] {
        let openMarker = "--\(boundary)"
        var pieces: [String] = []
        var current = ""
        var sawFirstBoundary = false
        for line in body.components(separatedBy: "\n") {
            if line.hasPrefix(openMarker) {
                if sawFirstBoundary, !current.isEmpty {
                    pieces.append(current)
                }
                current = ""
                sawFirstBoundary = true
                // End boundary (`--<boundary>--`) — stop.
                if line.hasPrefix(openMarker + "--") { break }
                continue
            }
            if sawFirstBoundary {
                current += line + "\n"
            }
        }
        if sawFirstBoundary, !current.isEmpty {
            pieces.append(current)
        }
        var out: [MIMEPart] = []
        for piece in pieces {
            let part = parseSinglePart(piece)
            if part.contentType.hasPrefix("multipart/"), depth < maxMultipartDepth,
               let innerBoundary = part.headers["content-type"].flatMap({ MIMEPart.extractParam($0, key: "boundary") }),
               let innerBody = String(data: part.body, encoding: .utf8) {
                out.append(contentsOf: parseMultipart(body: innerBody, boundary: innerBoundary, depth: depth + 1))
            } else {
                out.append(part)
            }
        }
        return out
    }

    private nonisolated static func parseSinglePart(_ text: String) -> MIMEPart {
        // Real-data audit (2026-06-28): CRLF emails ("\r\n" line
        // terminators, the vast majority of mail) were silently
        // failing attachment extraction because the previous
        // `text.range(of: "\n\n")` never matched — `\r\n\r\n` has no
        // two consecutive `\n` chars. Every multipart leaf then
        // parsed with empty headers, defaulted to text/plain,
        // landed in textPieces instead of being staged as an
        // attachment. The user's mbox had 221 attachments (incl.
        // patent grant PDFs) — zero were ingested.
        // Fix: accept both "\r\n\r\n" (CRLF) and "\n\n" (LF),
        // preferring whichever comes first.
        let crlfBlank = text.range(of: "\r\n\r\n")
        let lfBlank   = text.range(of: "\n\n")
        let blank: Range<String.Index>?
        switch (crlfBlank, lfBlank) {
        case (let c?, let l?): blank = (c.lowerBound < l.lowerBound) ? c : l
        case (let c?, nil):    blank = c
        case (nil, let l?):    blank = l
        default:               blank = nil
        }
        guard let blank else {
            return MIMEPart(headers: [:], body: text.data(using: .utf8) ?? Data())
        }
        let headerBlock = String(text[..<blank.lowerBound])
        let bodyText = String(text[blank.upperBound...])
        let headers = parseHeaders(headerBlock)
        let encoding = (headers["content-transfer-encoding"] ?? "7bit").lowercased()
        let charset = headers["content-type"].flatMap { MIMEPart.extractParam($0, key: "charset") }
        let decoded = decodeBody(bodyText, encoding: encoding, charset: charset)
        return MIMEPart(headers: headers, body: decoded)
    }

    private nonisolated static func parseHeaders(_ block: String) -> [String: String] {
        // Real-data audit (2026-06-28) found Content-Transfer-Encoding
        // was missing from MIME parts because lines split on "\n" still
        // had trailing "\r" in CRLF emails, and adjacent headers
        // weren't separating cleanly under all Substring vs String
        // edge cases. Normalize once up-front: drop every CR so the
        // split sees clean line boundaries regardless of source
        // mailer's line terminator choice.
        let normalized = block.replacingOccurrences(of: "\r", with: "")
        var headers: [String: String] = [:]
        var current: (String, String)?
        for line in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.first == " " || line.first == "\t" {
                if let (k, v) = current {
                    current = (k, v + " " + line.trimmingCharacters(in: .whitespaces))
                }
            } else if let colon = line.firstIndex(of: ":") {
                if let (k, v) = current { headers[k] = v }
                let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                current = (key, value)
            }
        }
        if let (k, v) = current { headers[k] = v }
        return headers
    }

    /// SINGLE-PART transfer-decode (owner archive audit 2026-09-23). The multipart
    /// branch decodes each part, but a single-part message with
    /// `Content-Transfer-Encoding: quoted-printable` or `base64` was passed through
    /// RAW — so a QP soft break (`=` at end-of-line) that split an email address
    /// left the fragment (`algiri@gmail.com`) in the stored text, which the
    /// whole-document address regex then extracted as a real address (the live
    /// `sasmalgiri@gmail.com` → 7 truncated variants). Returns the decoded text,
    /// or nil when the body needs no decoding (7bit/8bit/absent) or when decoding
    /// yields non-text bytes (never inject garbage; caller keeps the raw body).
    nonisolated static func decodeSinglePartBody(_ body: String, headers: [String: String]) -> String? {
        guard let enc = headers["content-transfer-encoding"]?
            .trimmingCharacters(in: .whitespaces).lowercased(),
              enc == "base64" || enc == "quoted-printable" else { return nil }
        var charset: String?
        if let ct = headers["content-type"]?.lowercased(),
           let r = ct.range(of: "charset=") {
            charset = ct[r.upperBound...]
                .split(whereSeparator: { $0 == ";" || $0 == " " }).first
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"' ")) }
        }
        let data = decodeBody(body, encoding: enc, charset: charset)
        guard !data.isEmpty else { return nil }
        if let s = String(data: data, encoding: .utf8) { return s }
        return String(data: data, encoding: .isoLatin1)
    }

    /// A single-part body's bytes with its transfer encoding undone (a message whose whole body is one attachment, an
    /// S/MIME or TNEF body).
    nonisolated static func transferDecoded(_ body: String, headers: [String: String]) -> Data {
        let encoding = (headers["content-transfer-encoding"] ?? "7bit").trimmingCharacters(in: .whitespaces).lowercased()
        let charset = headers["content-type"].flatMap { MIMEPart.extractParam($0, key: "charset") }
        return decodeBody(body, encoding: encoding, charset: charset)
    }

    private nonisolated static func decodeBody(_ text: String, encoding: String, charset: String?) -> Data {
        switch encoding {
        case "base64":
            let cleaned = text.filter { !$0.isWhitespace }
            return Data(base64Encoded: cleaned) ?? Data()
        case "quoted-printable":
            return decodeQuotedPrintable(text)
        default:
            // 7bit / 8bit / binary / unknown — best-effort raw bytes.
            if let cs = charset?.lowercased(), cs.contains("latin") || cs.contains("8859") {
                return text.data(using: .isoLatin1) ?? text.data(using: .utf8) ?? Data()
            }
            return text.data(using: .utf8) ?? Data()
        }
    }

    private nonisolated static func decodeQuotedPrintable(_ text: String) -> Data {
        var bytes: [UInt8] = []
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "=", i + 1 < chars.count {
                let nc = chars[i + 1]
                if nc == "\n" {
                    i += 2
                    continue
                }
                if nc == "\r", i + 2 < chars.count, chars[i + 2] == "\n" {
                    i += 3
                    continue
                }
                if i + 2 < chars.count {
                    let hex = String([chars[i + 1], chars[i + 2]])
                    if let byte = UInt8(hex, radix: 16) {
                        bytes.append(byte)
                        i += 3
                        continue
                    }
                }
            }
            // Pass through ASCII / UTF-8.
            for u in String(c).utf8 { bytes.append(u) }
            i += 1
        }
        return Data(bytes)
    }
}
