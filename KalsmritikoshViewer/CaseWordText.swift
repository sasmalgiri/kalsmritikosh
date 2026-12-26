//
//  CaseWordText.swift
//  KalsmritikoshViewer
//
//  OCR acceptance pack 2026-12-20 (input 09, gap C) — a Word file (.docx) read ON THIS DEVICE, nothing sent anywhere and
//  no third-party code: the package is opened with a minimal ZIP reader (stored and deflated members, Apple's Compression
//  framework), `word/document.xml` is walked paragraph by paragraph (Foundation's XMLParser, external entities never
//  resolved), and each paragraph with text becomes a passage at its paragraph number (a `row` locator: the phone's case
//  store holds page, time and row places; a separate "paragraph" place would need a store migration). A picture inside the document is
//  listed where it sits (its paragraph and its place in the package) and is NOT read: the part is then "partly read" with
//  the reason, so its pictures are never taken as examined. The Mac reads the same file with DocxStructuralParser; this is
//  the phone's own small reader, so the viewer does not need the Mac's ingestion code.
//

import Foundation
import Compression

nonisolated enum CaseWordText {

    /// The reading of a Word file, or nil when the bytes are not a Word package (so other readers may try).
    static func read(_ data: Data) -> CaseReadResult? {
        guard data.starts(with: [0x50, 0x4B, 0x03, 0x04]) else { return nil }
        let zip = CaseZipMembers(data)
        guard let names = try? zip.names(), names.contains("word/document.xml") else { return nil }
        guard let xml = try? zip.read("word/document.xml") else { return .notRead("plainText", .failed) }
        let walker = CaseWordParagraphs()
        let parser = XMLParser(data: xml)
        parser.shouldResolveExternalEntities = false
        parser.delegate = walker
        guard parser.parse() else { return .notRead("plainText", .failed) }

        let rels: [String: String]
        if names.contains("word/_rels/document.xml.rels"), let relsXML = try? zip.read("word/_rels/document.xml.rels") {
            rels = Self.relationships(relsXML)
        } else {
            rels = [:]
        }
        let pictures = walker.pictures.map { p in
            CaseUnexaminedPicture(paragraph: p.paragraph, target: rels[p.relationID].map(Self.packagePath))
        }
        let segments = walker.paragraphs.map {
            CaseReadSegment(locator: .row, start: Double($0.number), end: Double($0.number), text: $0.text)
        }
        var r: CaseReadResult
        if segments.isEmpty {
            r = .notRead("plainText", pictures.isEmpty ? .noTextFound : .picturesNotRead)
        } else {
            // The text read is current case text; the part stays partly read while a picture in it is unexamined.
            r = CaseReadResult(method: "plainText", status: .read, reason: pictures.isEmpty ? nil : .picturesNotRead, segments: segments)
        }
        r.unexaminedPictures = pictures
        // The paragraphs that hold an unexamined picture: the part's places not fully read (the coverage says partly read).
        r.unreadPages = Array(Set(pictures.map(\.paragraph))).sorted()
        return r
    }

    /// Relationship id → target, from a `.rels` part (internal targets only; an external link is not a picture here).
    static func relationships(_ xml: Data) -> [String: String] {
        let walker = CaseWordRelationships()
        let parser = XMLParser(data: xml)
        parser.shouldResolveExternalEntities = false
        parser.delegate = walker
        _ = parser.parse()
        return walker.targets
    }

    /// A relationship target of `word/document.xml` as a path in the package ("media/image1.png" → "word/media/image1.png").
    static func packagePath(_ target: String) -> String {
        if target.hasPrefix("/") { return String(target.dropFirst()) }
        var parts = ["word"]
        for piece in target.split(separator: "/") {
            if piece == ".." { if !parts.isEmpty { parts.removeLast() } } else if piece != "." { parts.append(String(piece)) }
        }
        return parts.joined(separator: "/")
    }
}

/// Walks `word/document.xml`: every `w:p` is a paragraph (numbered from 1 in document order, empty ones counted so a
/// number is the paragraph's place), its `w:t` runs joined (tabs and breaks kept); a `a:blip` / `v:imagedata` inside a
/// paragraph is a picture at that paragraph.
private nonisolated final class CaseWordParagraphs: NSObject, XMLParserDelegate {
    private(set) var paragraphs: [(number: Int, text: String)] = []
    private(set) var pictures: [(paragraph: Int, relationID: String)] = []
    private var number = 0
    private var depth = 0
    private var current = ""
    private var capturing = false

    private static func local(_ name: String) -> String { name.split(separator: ":").last.map(String.init) ?? name }

    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String]) {
        switch Self.local(e) {
        case "p":
            // A paragraph inside another (a text box) belongs to the outer paragraph's place.
            if depth == 0 { number += 1; current = "" }
            depth += 1
        case "t": capturing = true
        case "tab": if depth > 0 { current.append("\t") }
        case "br", "cr": if depth > 0 { current.append("\n") }
        case "blip", "imagedata":
            if let rid = a["r:embed"] ?? a["r:id"] { pictures.append((max(1, number), rid)) }
        default: break
        }
    }

    func parser(_ p: XMLParser, foundCharacters s: String) {
        if capturing, depth > 0 { current.append(s) }
    }

    func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName q: String?) {
        switch Self.local(e) {
        case "t": capturing = false
        case "p":
            depth = max(0, depth - 1)
            if depth == 0 {
                let text = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { paragraphs.append((number, text)) }
                current = ""
            }
        default: break
        }
    }
}

/// Reads `Relationship` elements of a `.rels` part.
private nonisolated final class CaseWordRelationships: NSObject, XMLParserDelegate {
    private(set) var targets: [String: String] = [:]
    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String]) {
        guard e.hasSuffix("Relationship"), let id = a["Id"], let target = a["Target"], a["TargetMode"] != "External" else { return }
        targets[id] = target
    }
}

/// The members of a ZIP package: the central directory's names, and one member's bytes (stored or deflated). Not a full
/// ZIP implementation — no ZIP64, no encryption, no multi-disk; Word packages use none of these.
nonisolated struct CaseZipMembers {
    enum Failure: Error { case notAZip, truncated, unsupportedMethod, inflateFailed, missing }
    private struct Member { let name: String; let method: UInt16; let compressed: Int; let size: Int; let offset: Int; let flags: UInt16 }
    private let data: Data

    init(_ data: Data) { self.data = data }

    func names() throws -> [String] { try members().map(\.name) }

    func read(_ name: String) throws -> Data {
        guard let m = try members().first(where: { $0.name == name }) else { throw Failure.missing }
        guard m.flags & 0x0001 == 0 else { throw Failure.unsupportedMethod }   // encrypted
        guard m.offset + 30 <= data.count, u32(m.offset) == 0x04034b50 else { throw Failure.notAZip }
        let start = m.offset + 30 + Int(u16(m.offset + 26)) + Int(u16(m.offset + 28))
        let end = start + m.compressed
        guard start <= end, end <= data.count else { throw Failure.truncated }
        let payload = data.subdata(in: (data.startIndex + start)..<(data.startIndex + end))
        switch m.method {
        case 0: return payload
        case 8: return try inflate(payload, expecting: m.size)
        default: throw Failure.unsupportedMethod
        }
    }

    private func members() throws -> [Member] {
        let eocd = try endOfCentralDirectory()
        let size = Int(u32(eocd + 12)), offset = Int(u32(eocd + 16))
        let end = offset + size
        guard end <= data.count else { throw Failure.truncated }
        var out: [Member] = []
        var cursor = offset
        while cursor + 46 <= end, u32(cursor) == 0x02014b50 {
            let nameLength = Int(u16(cursor + 28)), extra = Int(u16(cursor + 30)), comment = Int(u16(cursor + 32))
            let nameStart = cursor + 46
            guard nameStart + nameLength <= end else { throw Failure.truncated }
            let name = String(decoding: data.subdata(in: (data.startIndex + nameStart)..<(data.startIndex + nameStart + nameLength)), as: UTF8.self)
            out.append(Member(name: name, method: u16(cursor + 10), compressed: Int(u32(cursor + 20)), size: Int(u32(cursor + 24)),
                              offset: Int(u32(cursor + 42)), flags: u16(cursor + 8)))
            cursor = nameStart + nameLength + extra + comment
        }
        return out
    }

    private func endOfCentralDirectory() throws -> Int {
        guard data.count >= 22 else { throw Failure.notAZip }
        var cursor = data.count - 22
        let floor = max(0, data.count - 65_535 - 22)
        while cursor >= floor {
            if u32(cursor) == 0x06054b50 { return cursor }
            cursor -= 1
        }
        throw Failure.notAZip
    }

    private func u16(_ o: Int) -> UInt16 {
        guard o >= 0, o + 2 <= data.count else { return 0 }
        let b = data.startIndex + o
        return UInt16(data[b]) | UInt16(data[b + 1]) << 8
    }

    private func u32(_ o: Int) -> UInt32 {
        guard o >= 0, o + 4 <= data.count else { return 0 }
        let b = data.startIndex + o
        return UInt32(data[b]) | UInt32(data[b + 1]) << 8 | UInt32(data[b + 2]) << 16 | UInt32(data[b + 3]) << 24
    }

    /// Raw DEFLATE (what ZIP stores) through Apple's Compression framework; the buffer grows when the recorded size is short.
    private func inflate(_ input: Data, expecting: Int) throws -> Data {
        guard !input.isEmpty else { return Data() }
        var capacity = max(expecting, max(256, input.count * 4))
        for _ in 0..<4 {
            var out = Data(count: capacity)
            let written = out.withUnsafeMutableBytes { o -> Int in
                input.withUnsafeBytes { i -> Int in
                    guard let ob = o.bindMemory(to: UInt8.self).baseAddress, let ib = i.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                    return compression_decode_buffer(ob, capacity, ib, input.count, nil, COMPRESSION_ZLIB)
                }
            }
            if written > 0, written < capacity || expecting == capacity {
                out.count = written
                return out
            }
            capacity *= 2
        }
        throw Failure.inflateFailed
    }
}
