//
//  MailAttachmentReaders.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  E-mail and attachments (owner 2026-12-21: "for any type of email it should be easy to read including its
//  attachments"). The small readers both devices need to get at what an e-mail carries, with no third-party code:
//    • MailHeaderParameter — a parameter of a MIME header as the sender meant it: RFC 2231 (`filename*=UTF-8''…`, and
//      continuations `filename*0*=` / `filename*1=`) and RFC 2047 encoded words inside a quoted value;
//    • UUEncodedFiles — files written inside a message's text with uuencode ("begin 644 name" … "end");
//    • TNEFReader — Outlook's winmail.dat (application/ms-tnef): the message text, each attached file's name and bytes,
//      and an attached message (itself TNEF, or a winmail.dat attached by value) — [MS-OXTNEF]; the envelope (sent date,
//      To, Cc, Message-ID, the sender from the MAPI properties) as mailin's tested ArchiveCore TNEFReader reads it;
//    • CMSContent — an S/MIME body (smime.p7m): a signed message gives back the message it signs (the signature is not
//      checked — the signed content is read); an encrypted one is said to be encrypted (it cannot be read without the
//      recipient's private key);
//    • RebuiltEmail — a message held only as properties (an Outlook message attached inside another, a message attached
//      inside winmail.dat or a PST) written as an RFC 822 message, so it is read like any other e-mail with its own
//      attachments.
//  Every reader is bounded (sizes, counts, nesting) and returns nil / a plain kind instead of throwing on damaged input.
//

import Foundation

// MARK: - MIME header parameters

nonisolated enum MailHeaderParameter {

    /// The value of parameter `key` ("filename", "name", "boundary" …) of a structured header value
    /// ("attachment; filename*=UTF-8''%E8%AB%8B%E6%B1%82.pdf"), decoded; nil when the header does not carry it.
    static func value(_ header: String, _ key: String) -> String? {
        let params = parameters(header)
        let k = key.lowercased()
        // RFC 2231 §4: one encoded value.
        if let raw = params[k + "*"] { return decode2231(raw, firstPiece: true).map { decodeCharset($0.bytes, $0.charset) } }
        // RFC 2231 §3: continuations, numbered from 0, each either encoded (k*n*) or plain (k*n).
        if params[k + "*0"] != nil || params[k + "*0*"] != nil {
            var bytes = Data()
            var charset: String?
            for n in 0..<100 {
                if let enc = params["\(k)*\(n)*"] {
                    guard let piece = decode2231(enc, firstPiece: n == 0) else { break }
                    if n == 0 { charset = piece.charset }
                    bytes.append(piece.bytes)
                } else if let plain = params["\(k)*\(n)"] {
                    bytes.append(Data(plain.utf8))
                } else { break }
            }
            return decodeCharset(bytes, charset)
        }
        // Plain (possibly with RFC 2047 encoded words, which many mailers put in a quoted file name).
        return params[k].map(decodeEncodedWords)
    }

    /// Every parameter of a header value, by lower-cased name, unquoted (backslash escapes undone).
    static func parameters(_ header: String) -> [String: String] {
        var out: [String: String] = [:]
        let chars = Array(header.replacingOccurrences(of: "\r\n", with: "").replacingOccurrences(of: "\n", with: ""))
        var i = 0
        // Skip the value before the first ';' (outside quotes).
        var quoted = false
        while i < chars.count {
            if chars[i] == "\"" { quoted.toggle() }
            if chars[i] == ";" && !quoted { break }
            i += 1
        }
        while i < chars.count {
            i += 1   // past ';'
            while i < chars.count, chars[i].isWhitespace { i += 1 }
            var name = ""
            while i < chars.count, chars[i] != "=", chars[i] != ";" { name.append(chars[i]); i += 1 }
            guard i < chars.count, chars[i] == "=" else { continue }
            i += 1
            while i < chars.count, chars[i] == " " || chars[i] == "\t" { i += 1 }
            var value = ""
            if i < chars.count, chars[i] == "\"" {
                i += 1
                while i < chars.count, chars[i] != "\"" {
                    if chars[i] == "\\", i + 1 < chars.count { i += 1 }
                    value.append(chars[i]); i += 1
                }
                while i < chars.count, chars[i] != ";" { i += 1 }
            } else {
                while i < chars.count, chars[i] != ";" { value.append(chars[i]); i += 1 }
                value = value.trimmingCharacters(in: .whitespaces)
            }
            let key = name.trimmingCharacters(in: .whitespaces).lowercased()
            if !key.isEmpty, out[key] == nil { out[key] = value }
        }
        return out
    }

    /// "UTF-8'en'%E2%82%AC%20rates" → (bytes, "UTF-8"); a later continuation piece has no charset part.
    private static func decode2231(_ raw: String, firstPiece: Bool) -> (bytes: Data, charset: String?)? {
        var text = Substring(raw)
        var charset: String?
        if firstPiece {
            let pieces = raw.split(separator: "'", maxSplits: 2, omittingEmptySubsequences: false)
            if pieces.count == 3 {
                charset = pieces[0].isEmpty ? nil : String(pieces[0])
                text = pieces[2]
            }
        }
        var bytes = Data()
        let utf8 = Array(text.utf8)
        var i = 0
        while i < utf8.count {
            if utf8[i] == 0x25, i + 2 < utf8.count, let h = hex(utf8[i + 1]), let l = hex(utf8[i + 2]) {
                bytes.append(h << 4 | l); i += 3
            } else {
                bytes.append(utf8[i]); i += 1
            }
        }
        return (bytes, charset)
    }

    private static func hex(_ c: UInt8) -> UInt8? {
        switch c {
        case 0x30...0x39: return c - 0x30
        case 0x41...0x46: return c - 0x37
        case 0x61...0x66: return c - 0x57
        default: return nil
        }
    }

    /// Bytes in a named character set (IANA name); UTF-8, then the shared decoder when the name is unknown.
    static func decodeCharset(_ bytes: Data, _ charset: String?) -> String {
        if let charset, !charset.isEmpty {
            let cf = CFStringConvertIANACharSetNameToEncoding(charset as CFString)
            if cf != kCFStringEncodingInvalidId,
               let s = String(data: bytes, encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))) {
                return s
            }
        }
        if let s = String(data: bytes, encoding: .utf8) { return s }
        return TextEncodingDecoder.decode(bytes).text
    }

    /// RFC 2047 encoded words ("=?utf-8?B?…?=", "=?iso-8859-1?Q?…?="); whitespace between two words dropped.
    static func decodeEncodedWords(_ value: String) -> String {
        guard value.contains("=?"),
              let regex = try? NSRegularExpression(pattern: "=\\?([^?]+)\\?([bBqQ])\\?([^?]*)\\?=") else { return value }
        let ns = value as NSString
        var out = ""
        var cursor = 0
        var lastWasWord = false
        for m in regex.matches(in: value, range: NSRange(location: 0, length: ns.length)) {
            let between = ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            if !(lastWasWord && between.trimmingCharacters(in: .whitespaces).isEmpty) { out += between }
            let charset = ns.substring(with: m.range(at: 1)).split(separator: "*").first.map(String.init) ?? "utf-8"
            let payload = ns.substring(with: m.range(at: 3))
            let bytes: Data
            if ns.substring(with: m.range(at: 2)).lowercased() == "b" {
                bytes = Data(base64Encoded: payload, options: .ignoreUnknownCharacters) ?? Data()
            } else {
                var b = Data()
                let u = Array(payload.utf8)
                var i = 0
                while i < u.count {
                    if u[i] == 0x5F { b.append(0x20); i += 1; continue }
                    if u[i] == 0x3D, i + 2 < u.count, let h = hex(u[i + 1]), let l = hex(u[i + 2]) { b.append(h << 4 | l); i += 3; continue }
                    b.append(u[i]); i += 1
                }
                bytes = b
            }
            out += decodeCharset(bytes, charset)
            cursor = m.range.location + m.range.length
            lastWasWord = true
        }
        out += ns.substring(from: cursor)
        return out
    }
}

// MARK: - uuencode

nonisolated enum UUEncodedFiles {
    nonisolated struct File: Sendable, Equatable { let name: String; let data: Data }

    static let maxFiles = 64
    static let maxBytes = 64 * 1024 * 1024

    /// The files uuencoded inside a message's text ("begin 644 report.pdf" … "end", or "begin-base64 644 name" …
    /// "===="), and the text without them; nil when the text holds none.
    static func extract(_ text: String) -> (text: String, files: [File])? {
        guard text.contains("begin ") || text.contains("begin-base64 ") else { return nil }
        let lines = text.components(separatedBy: "\n")
        var kept: [String] = []
        var files: [File] = []
        var total = 0
        var i = 0
        while i < lines.count {
            let line = lines[i].hasSuffix("\r") ? String(lines[i].dropLast()) : lines[i]
            guard files.count < maxFiles, let (base64, name) = beginLine(line) else { kept.append(lines[i]); i += 1; continue }
            var data = Data()
            var j = i + 1
            var closed = false
            var b64 = ""
            while j < lines.count {
                let l = lines[j].hasSuffix("\r") ? String(lines[j].dropLast()) : lines[j]
                if base64 {
                    if l == "====" { closed = true; break }
                    b64 += l.trimmingCharacters(in: .whitespaces)
                } else {
                    if l == "end" { closed = true; break }
                    guard let bytes = decodeLine(l) else { break }
                    data.append(bytes)
                }
                j += 1
                if data.count + b64.count > maxBytes { break }
            }
            if base64, closed { data = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) ?? Data() }
            guard closed, !data.isEmpty, total + data.count <= maxBytes else { kept.append(lines[i]); i += 1; continue }
            total += data.count
            files.append(File(name: name, data: data))
            i = j + 1
        }
        guard !files.isEmpty else { return nil }
        return (kept.joined(separator: "\n"), files)
    }

    /// "begin 644 name" → (false, name); "begin-base64 644 name" → (true, name).
    private static func beginLine(_ line: String) -> (Bool, String)? {
        let base64 = line.hasPrefix("begin-base64 ")
        guard base64 || line.hasPrefix("begin ") else { return nil }
        let rest = line.dropFirst(base64 ? 13 : 6)
        let parts = rest.split(separator: " ", maxSplits: 1)
        guard parts.count == 2, (3...4).contains(parts[0].count), parts[0].allSatisfy({ ("0"..."7").contains($0) }) else { return nil }
        let name = parts[1].trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : (base64, name)
    }

    /// One uuencoded line (its first character gives the byte count); nil when it is not one.
    private static func decodeLine(_ line: String) -> Data? {
        let u = Array(line.utf8)
        guard let first = u.first else { return Data() }
        let count = Int((first &- 0x20) & 0x3F)
        if count == 0 { return Data() }
        var out = Data()
        var i = 1
        func v(_ k: Int) -> UInt8? {
            guard k < u.count else { return 0 }
            let c = u[k]
            guard c >= 0x20, c <= 0x60 else { return nil }
            return (c &- 0x20) & 0x3F
        }
        while out.count < count {
            guard let a = v(i), let b = v(i + 1), let c = v(i + 2), let d = v(i + 3) else { return nil }
            out.append(a << 2 | b >> 4)
            if out.count < count { out.append((b & 0x0F) << 4 | c >> 2) }
            if out.count < count { out.append((c & 0x03) << 6 | d) }
            i += 4
            if i > u.count + 4 { return nil }
        }
        return out
    }
}

// MARK: - TNEF (winmail.dat)

nonisolated enum TNEFReader {
    nonisolated struct Attachment: Sendable {
        var name: String?
        var mimeType: String?
        var data: Data?
        /// An attached message (attach method 5), read from its own TNEF stream.
        var message: Message?
    }

    nonisolated struct Message: Sendable {
        var subject: String?
        var from: String?
        /// The envelope from the message-level MAPI properties (PR_DISPLAY_TO / _CC, PR_INTERNET_MESSAGE_ID), as mailin's
        /// ArchiveCore TNEFReader reads it.
        var to: String?
        var cc: String?
        var messageID: String?
        var messageClass: String?
        /// attDateSent (UTC DTR), else PR_CLIENT_SUBMIT_TIME / PR_MESSAGE_DELIVERY_TIME.
        var sent: Date?
        /// Plain text body (attBody or PR_BODY).
        var body: String?
        /// HTML body (PR_BODY_HTML).
        var html: String?
        /// Compressed RTF body (PR_RTF_COMPRESSED) — the Mac decompresses it.
        var rtfCompressed: Data?
        var attachments: [Attachment] = []
    }

    static let signature: [UInt8] = [0x78, 0x9F, 0x3E, 0x22]
    static let maxDepth = 3
    static let maxAttachments = 500
    static let maxAttribute = 512 * 1024 * 1024

    static func isTNEF(_ d: Data) -> Bool { d.starts(with: signature) }

    /// The message a TNEF stream carries; nil when the bytes are not TNEF or nothing could be read.
    static func read(_ d: Data, depth: Int = 0) -> Message? {
        guard depth <= maxDepth, isTNEF(d), d.count >= 6 else { return nil }
        let b = [UInt8](d)
        var o = 6
        var m = Message()
        var current: Attachment?
        var codepage = String.Encoding.windowsCP1252
        func flush() { if let a = current, m.attachments.count < maxAttachments { m.attachments.append(a) }; current = nil }
        while o + 9 <= b.count {
            let level = b[o]
            let attr = u32(b, o + 1)
            let len = Int(u32(b, o + 5))
            let start = o + 9
            guard len >= 0, len <= maxAttribute, start + len <= b.count else { break }
            let value = Data(b[start..<(start + len)])
            o = start + len + 2   // value, then a 2-byte checksum
            let id = attr & 0xFFFF
            if level == 0x01 {
                switch id {
                case 0x8004: m.subject = string8(value, codepage)
                case 0x8005:
                    // attDateSent, a DTR: year, month, day, hour, minute, second, day of week — 16-bit each, UTC.
                    let v = [UInt8](value)
                    if v.count >= 12, m.sent == nil, Int(u16(v, 0)) > 1900 {
                        var c = DateComponents()
                        c.year = Int(u16(v, 0)); c.month = Int(u16(v, 2)); c.day = Int(u16(v, 4))
                        c.hour = Int(u16(v, 6)); c.minute = Int(u16(v, 8)); c.second = Int(u16(v, 10))
                        var calendar = Calendar(identifier: .gregorian)
                        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
                        m.sent = calendar.date(from: c)
                    }
                case 0x8008: m.messageClass = string8(value, codepage)
                case 0x800C: m.body = string8(value, codepage)
                case 0x8000:
                    // attFrom is a TRP triple: an 8-byte header (cch: name length at +4, cb: address length at +6), the
                    // name, then the address ("SMTP:…").
                    let v = [UInt8](value)
                    let cch = Int(u16(v, 4)), cb = Int(u16(v, 6))
                    if v.count >= 8 + cch {
                        let name = string8(Data(v[8..<(8 + cch)]), codepage)
                        let addrStart = 8 + cch, addrEnd = min(v.count, addrStart + cb)
                        let addr = addrStart < addrEnd ? string8(Data(v[addrStart..<addrEnd]), codepage) : ""
                        let bare = addr.split(separator: ":", maxSplits: 1).last.map(String.init) ?? addr
                        m.from = bare.isEmpty ? name : (name.isEmpty ? bare : "\(name) <\(bare)>")
                    }
                case 0x9007:
                    if value.count >= 4, let e = encoding(codepage: u32([UInt8](value), 0)) { codepage = e }
                case 0x9003:
                    let props = mapiProperties(value, codepage)
                    if let s = props.strings[0x0037], m.subject == nil { m.subject = s }
                    if let s = props.strings[0x1000], !s.isEmpty { m.body = s }
                    if let h = props.strings[0x1013] { m.html = h } else if let h = props.binaries[0x1013] { m.html = String(decoding: h, as: UTF8.self) }
                    if let r = props.binaries[0x1009] { m.rtfCompressed = r }
                    if m.from == nil {
                        let name = props.strings[0x0C1A] ?? props.strings[0x0042] ?? ""
                        let addr = props.strings[0x5D01] ?? props.strings[0x0C1F] ?? props.strings[0x0065] ?? ""
                        if !name.isEmpty || !addr.isEmpty { m.from = addr.isEmpty ? name : (name.isEmpty || name == addr ? addr : "\(name) <\(addr)>") }
                    }
                    if m.to == nil { m.to = props.strings[0x0E04] }
                    if m.cc == nil { m.cc = props.strings[0x0E03] }
                    if m.messageID == nil { m.messageID = props.strings[0x1035] }
                    if m.sent == nil { m.sent = props.dates[0x0039] ?? props.dates[0x0E06] }
                default: break
                }
            } else if level == 0x02 {
                switch id {
                case 0x9002: flush(); current = Attachment()   // attAttachRenddata starts an attachment
                case 0x8010:
                    if current == nil { current = Attachment() }
                    if current?.name == nil { current?.name = string8(value, codepage) }
                case 0x800F:
                    if current == nil { current = Attachment() }
                    current?.data = value
                case 0x9005:
                    if current == nil { current = Attachment() }
                    let props = mapiProperties(value, codepage)
                    if let long = props.strings[0x3707], !long.isEmpty { current?.name = long }
                    else if let short = props.strings[0x3704], !short.isEmpty, current?.name == nil { current?.name = short }
                    else if let display = props.strings[0x3001], !display.isEmpty, current?.name == nil { current?.name = display }
                    if let mime = props.strings[0x370E] { current?.mimeType = mime }
                    if let obj = props.objects[0x3701] {
                        // An attached message: a 16-byte interface identifier (IID_IMessage), then the message's own TNEF
                        // stream (or the bare stream).
                        if let inner = nestedTNEF(obj), let sub = read(inner, depth: depth + 1) { current?.message = sub }
                        else if current?.data == nil { current?.data = obj }
                    } else if let bin = props.binaries[0x3701], current?.data == nil {
                        current?.data = bin
                    }
                default: break
                }
            }
        }
        flush()
        // A winmail.dat attached by value inside this one (mailin TNEFReader.nestedTNEF): read as the attached message.
        for i in m.attachments.indices where m.attachments[i].message == nil {
            if let d = m.attachments[i].data, let inner = nestedTNEF(d), let sub = read(inner, depth: depth + 1) {
                m.attachments[i].message = sub
                m.attachments[i].data = nil
            }
        }
        let empty = m.body == nil && m.html == nil && m.rtfCompressed == nil && m.attachments.isEmpty && m.subject == nil
        return empty ? nil : m
    }

    /// The TNEF stream of an attached message's value: the bare stream, or IID_IMessage (16 bytes) then the stream.
    static func nestedTNEF(_ d: Data) -> Data? {
        if isTNEF(d) { return d }
        if d.count > 16 + 6 {
            let rest = d.subdata(in: (d.startIndex + 16)..<d.endIndex)
            if isTNEF(rest) { return rest }
        }
        return nil
    }

    /// The MAPI properties of an attMAPIProps / attAttachment value ([MS-OXTNEF] 2.1.3.4): strings, binaries, objects
    /// and FILETIME dates by property id (named properties are skipped over).
    nonisolated struct Properties {
        var strings: [UInt16: String] = [:]; var binaries: [UInt16: Data] = [:]; var objects: [UInt16: Data] = [:]
        var dates: [UInt16: Date] = [:]
    }

    static func mapiProperties(_ value: Data, _ codepage: String.Encoding) -> Properties {
        let b = [UInt8](value)
        var p = Properties()
        guard b.count >= 4 else { return p }
        let count = Int(u32(b, 0))
        var o = 4
        func pad(_ n: Int) -> Int { (n + 3) & ~3 }
        for _ in 0..<min(count, 10_000) {
            guard o + 4 <= b.count else { break }
            let type = u16(b, o), id = u16(b, o + 2)
            o += 4
            if id >= 0x8000 {   // a named property: GUID, kind, then an id or a name
                guard o + 20 <= b.count else { break }
                let kind = u32(b, o + 16)
                o += 20
                if kind == 0 { o += 4 } else {
                    guard o + 4 <= b.count else { break }
                    let n = Int(u32(b, o)); o += 4 + pad(n)
                }
            }
            let multi = type & 0x1000 != 0
            let base = type & 0x0FFF
            var values = 1
            if multi || [0x001E, 0x001F, 0x0102, 0x000D].contains(base) {
                guard o + 4 <= b.count else { break }
                values = Int(u32(b, o)); o += 4
            }
            guard values >= 0, values <= 100_000 else { break }
            for _ in 0..<values {
                switch base {
                case 0x0002, 0x0003, 0x0004, 0x000A, 0x000B: o += 4
                case 0x0005, 0x0006, 0x0007, 0x0014, 0x0040:
                    if !multi, base == 0x0040, o + 8 <= b.count {
                        let fileTime = UInt64(u32(b, o)) | UInt64(u32(b, o + 4)) << 32
                        if fileTime > 0 { p.dates[id] = Date(timeIntervalSince1970: Double(fileTime) / 10_000_000.0 - 11_644_473_600.0) }
                    }
                    o += 8
                case 0x0048: o += 16
                case 0x001E, 0x001F, 0x0102, 0x000D:
                    guard o + 4 <= b.count else { return p }
                    let n = Int(u32(b, o)); o += 4
                    guard n >= 0, o + n <= b.count else { return p }
                    let bytes = Data(b[o..<(o + n)])
                    if !multi {
                        switch base {
                        case 0x001F:
                            var s = String(data: bytes, encoding: .utf16LittleEndian) ?? ""
                            if let z = s.firstIndex(of: "\0") { s = String(s[..<z]) }
                            p.strings[id] = s
                        case 0x001E: p.strings[id] = string8(bytes, codepage)
                        case 0x0102: p.binaries[id] = bytes
                        default: p.objects[id] = bytes
                        }
                    }
                    o += pad(n)
                default: return p   // an unknown type: the rest cannot be walked
                }
            }
        }
        return p
    }

    static func string8(_ d: Data, _ codepage: String.Encoding) -> String {
        let trimmed = d.prefix { $0 != 0 }
        return String(data: trimmed, encoding: codepage) ?? String(decoding: trimmed, as: UTF8.self)
    }

    static func encoding(codepage: UInt32) -> String.Encoding? {
        let cf = CFStringConvertWindowsCodepageToEncoding(codepage)
        guard cf != kCFStringEncodingInvalidId else { return nil }
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
    }

    static func u16(_ b: [UInt8], _ o: Int) -> UInt16 { o + 2 <= b.count ? UInt16(b[o]) | UInt16(b[o + 1]) << 8 : 0 }
    static func u32(_ b: [UInt8], _ o: Int) -> UInt32 {
        o + 4 <= b.count ? UInt32(b[o]) | UInt32(b[o + 1]) << 8 | UInt32(b[o + 2]) << 16 | UInt32(b[o + 3]) << 24 : 0
    }
}

// MARK: - S/MIME (CMS)

nonisolated enum CMSContent {
    nonisolated enum Kind: Sendable, Equatable {
        /// A signed message: the content it signs (a MIME entity), the signature not checked.
        case signed(Data)
        /// An encrypted message (enveloped or authenticated-enveloped data): not readable without the private key.
        case encrypted
        /// Not a CMS structure this reader knows.
        case other
    }

    static let signedData: [UInt8] = [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02]
    static let envelopedData: [UInt8] = [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x03]
    static let authEnvelopedData: [UInt8] = [0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x09, 0x10, 0x01, 0x17]
    static let maxContent = 256 * 1024 * 1024

    static func read(_ data: Data) -> Kind {
        let b = [UInt8](data)
        // ContentInfo ::= SEQUENCE { contentType OID, content [0] EXPLICIT ANY }
        guard let info = BER.node(b, 0), info.tag == 0x30, let kids = BER.children(b, info), kids.count >= 1,
              kids[0].tag == 0x06 else { return .other }
        let oid = Array(b[kids[0].content])
        if oid == envelopedData || oid == authEnvelopedData { return .encrypted }
        guard oid == signedData, kids.count >= 2, kids[1].tag == 0xA0,
              let wrapped = BER.children(b, kids[1])?.first, wrapped.tag == 0x30,
              let signed = BER.children(b, wrapped), signed.count >= 3 else { return .other }
        // SignedData ::= SEQUENCE { version, digestAlgorithms SET, encapContentInfo SEQUENCE { eContentType, [0] eContent } … }
        let encap = signed[2]
        guard encap.tag == 0x30, let e = BER.children(b, encap), e.count >= 2, e[1].tag == 0xA0,
              let octets = BER.children(b, e[1])?.first else { return .other }
        var out = Data()
        guard BER.octets(b, octets, into: &out, depth: 0), !out.isEmpty else { return .other }
        return .signed(out)
    }

    /// A minimal BER reader: definite and indefinite lengths, constructed strings.
    nonisolated enum BER {
        nonisolated struct Node { let tag: UInt8; let constructed: Bool; let content: Range<Int>; let end: Int; let indefinite: Bool }

        static func node(_ b: [UInt8], _ at: Int) -> Node? {
            guard at + 2 <= b.count else { return nil }
            let tag = b[at]
            guard tag & 0x1F != 0x1F else { return nil }   // high tag numbers are not used here
            var o = at + 1
            let first = b[o]; o += 1
            if first == 0x80 {
                // Indefinite length: the content runs to the matching end-of-contents (00 00).
                guard tag & 0x20 != 0 else { return nil }
                var p = o
                var guardCount = 0
                while p + 2 <= b.count {
                    if b[p] == 0, b[p + 1] == 0 { return Node(tag: tag, constructed: true, content: o..<p, end: p + 2, indefinite: true) }
                    guard let child = node(b, p), child.end > p else { return nil }
                    p = child.end
                    guardCount += 1
                    if guardCount > 1_000_000 { return nil }
                }
                return nil
            }
            var len = 0
            if first & 0x80 == 0 { len = Int(first) } else {
                let n = Int(first & 0x7F)
                guard n >= 1, n <= 4, o + n <= b.count else { return nil }
                for k in 0..<n { len = len << 8 | Int(b[o + k]) }
                o += n
            }
            guard len >= 0, o + len <= b.count else { return nil }
            return Node(tag: tag, constructed: tag & 0x20 != 0, content: o..<(o + len), end: o + len, indefinite: false)
        }

        static func children(_ b: [UInt8], _ n: Node) -> [Node]? {
            guard n.constructed else { return nil }
            var out: [Node] = []
            var p = n.content.lowerBound
            while p < n.content.upperBound {
                guard let c = node(b, p), c.end > p, c.end <= n.content.upperBound else { return nil }
                out.append(c)
                p = c.end
                if out.count > 100_000 { return nil }
            }
            return out
        }

        /// An OCTET STRING's bytes, primitive or constructed (pieces concatenated).
        static func octets(_ b: [UInt8], _ n: Node, into out: inout Data, depth: Int) -> Bool {
            guard depth < 16, n.tag & 0x1F == 0x04 else { return false }
            if !n.constructed {
                guard out.count + n.content.count <= CMSContent.maxContent else { return false }
                out.append(contentsOf: b[n.content]); return true
            }
            guard let kids = children(b, n) else { return false }
            for k in kids where !octets(b, k, into: &out, depth: depth + 1) { return false }
            return true
        }
    }
}

// MARK: - A message held only as properties, written as RFC 822

nonisolated struct RebuiltEmail: Sendable {
    nonisolated struct File: Sendable { var name: String; var mimeType: String; var data: Data }

    var from = ""
    var to = ""
    var cc = ""
    var subject = ""
    var date: Date?
    var messageID: String?
    var body = ""
    var html: String?
    var files: [File] = []
    var messages: [RebuiltEmail] = []
    /// What the message was rebuilt from ("an Outlook message attached inside a .msg").
    var origin = ""

    static let maxDepth = 8

    /// The message as RFC 822 bytes (UTF-8, base64 parts): headers, the text, then each file and each attached message.
    func emlData(depth: Int = 0) -> Data {
        let boundary = "kalsmritikosh-" + UUID().uuidString
        var s = ""
        func header(_ name: String, _ value: String) {
            let v = value.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
            guard !v.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            s += "\(name): \(Self.encodeWord(v))\r\n"
        }
        header("From", from); header("To", to); header("Cc", cc); header("Subject", subject)
        if let date {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "UTC")
            f.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
            s += "Date: \(f.string(from: date))\r\n"
        }
        if let messageID, !messageID.isEmpty { header("Message-ID", messageID) }
        if !origin.isEmpty { header("X-Kalsmritikosh-Rebuilt-From", origin) }
        s += "MIME-Version: 1.0\r\n"
        let nested = depth < Self.maxDepth ? messages : []
        let hasParts = !files.isEmpty || !nested.isEmpty
        if hasParts { s += "Content-Type: multipart/mixed; boundary=\"\(boundary)\"\r\n\r\n--\(boundary)\r\n" }
        let text = body.isEmpty ? (html ?? "") : body
        let textType = body.isEmpty && html != nil ? "text/html" : "text/plain"
        s += "Content-Type: \(textType); charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n"
        s += Data(text.utf8).base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed]) + "\r\n"
        var out = Data(s.utf8)
        for f in files {
            let name = f.name.isEmpty ? "attachment" : f.name
            let part = "--\(boundary)\r\nContent-Type: \(f.mimeType.isEmpty ? "application/octet-stream" : f.mimeType)\r\n"
                + "Content-Disposition: attachment; filename*=UTF-8''\(Self.percent(name))\r\nContent-Transfer-Encoding: base64\r\n\r\n"
            out.append(Data(part.utf8))
            out.append(Data((f.data.base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed]) + "\r\n").utf8))
        }
        for m in nested {
            let name = (m.subject.isEmpty ? "attached message" : m.subject) + ".eml"
            let part = "--\(boundary)\r\nContent-Type: message/rfc822\r\nContent-Disposition: attachment; filename*=UTF-8''\(Self.percent(name))\r\n\r\n"
            out.append(Data(part.utf8))
            out.append(m.emlData(depth: depth + 1))
            out.append(Data("\r\n".utf8))
        }
        if hasParts { out.append(Data("--\(boundary)--\r\n".utf8)) }
        return out
    }

    /// A header value as one RFC 2047 word when it is not plain ASCII.
    static func encodeWord(_ v: String) -> String {
        guard v.unicodeScalars.contains(where: { !$0.isASCII }) else { return v }
        return "=?UTF-8?B?\(Data(v.utf8).base64EncodedString())?="
    }

    /// RFC 2231 percent-encoding of a file name.
    static func percent(_ name: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return name.addingPercentEncoding(withAllowedCharacters: allowed) ?? "attachment"
    }
}
