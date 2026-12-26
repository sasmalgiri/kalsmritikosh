//
//  MatroskaInfo.swift
//  Kalsmritikosh
//
//  Owner 2026-12-12 — what the app can read of a Matroska (.mkv) or WebM file without decoding it: the container's own
//  header (EBML) says its kind, its length and its tracks with their codec names. macOS (AVFoundation) cannot open these
//  containers, so their sound is not transcribed; this is the honest part that can be read, with no third-party code.
//  Reads at most the first 4 MB; a header it cannot follow gives what it found so far.
//

import Foundation

public nonisolated struct MatroskaInfo: Sendable, Equatable {
    public struct Track: Sendable, Equatable {
        /// "video", "audio", "subtitles" or "other".
        public let kind: String
        public let codec: String
    }

    /// "matroska" or "webm" (the header's DocType).
    public var docType: String?
    public var durationSeconds: Double?
    public var tracks: [Track] = []

    static let readLimit = 4 << 20

    /// The DocType in the EBML header of `data`, if it starts with one.
    public static func docType(in data: Data) -> String? {
        parse(Data(data.prefix(4_096)))?.docType
    }

    /// The container facts of the file at `url`, or nil when it is not an EBML file.
    public static func read(_ url: URL) -> MatroskaInfo? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: readLimit) else { return nil }
        return parse(data)
    }

    /// Parse the EBML header, the segment's Info (timestamp scale, duration) and its Tracks.
    public static func parse(_ data: Data) -> MatroskaInfo? {
        let bytes = [UInt8](data)
        var r = Reader(bytes: bytes)
        guard let header = r.element(), header.id == 0x1A45_DFA3 else { return nil }
        var info = MatroskaInfo()
        r.children(of: header) { id, start, end, reader in
            if id == 0x4282 { info.docType = reader.string(start, end) }
        }
        var scale = 1_000_000.0
        var rawDuration: Double?
        guard let segment = r.element(), segment.id == 0x1853_8067 else { return info }
        r.children(of: segment) { id, start, end, reader in
            switch id {
            case 0x1549_A966:   // Info
                reader.within(start, end) { cid, s, e, rr in
                    if cid == 0x2AD7B1, let v = rr.uint(s, e) { scale = Double(v) }
                    if cid == 0x4489 { rawDuration = rr.float(s, e) }
                }
            case 0x1654_AE6B:   // Tracks
                reader.within(start, end) { cid, s, e, rr in
                    guard cid == 0xAE else { return }   // TrackEntry
                    var kind = "other", codec = ""
                    rr.within(s, e) { tid, ts, te, tr in
                        if tid == 0x83, let t = tr.uint(ts, te) { kind = trackKind(t) }
                        if tid == 0x86 { codec = tr.string(ts, te) ?? "" }
                    }
                    info.tracks.append(Track(kind: kind, codec: codec))
                }
            default: break
            }
        }
        if let d = rawDuration { info.durationSeconds = d * scale / 1_000_000_000 }
        return info
    }

    static func trackKind(_ type: UInt64) -> String {
        switch type {
        case 1: return "video"
        case 2: return "audio"
        case 17: return "subtitles"
        default: return "other"
        }
    }

    // MARK: - EBML reading

    struct Element { let id: UInt64; let dataStart: Int; let dataEnd: Int }

    struct Reader {
        let bytes: [UInt8]
        var pos = 0

        /// A variable-length integer at `pos`; `keepMarker` for element IDs. nil past the end. Size all-ones = unknown.
        mutating func vint(keepMarker: Bool) -> (value: UInt64, unknown: Bool)? {
            guard pos < bytes.count else { return nil }
            let first = bytes[pos]
            guard first != 0 else { return nil }
            let length = first.leadingZeroBitCount + 1
            guard pos + length <= bytes.count else { return nil }
            var value = UInt64(keepMarker ? first : first & (0xFF >> length))
            var allOnes = value == UInt64(0xFF >> length)
            for i in 1..<length {
                value = (value << 8) | UInt64(bytes[pos + i])
                allOnes = allOnes && bytes[pos + i] == 0xFF
            }
            pos += length
            return (value, !keepMarker && allOnes)
        }

        /// The element at `pos`; its data runs to the end of the buffer when its size is unknown or overruns it.
        mutating func element() -> Element? {
            guard let id = vint(keepMarker: true), let size = vint(keepMarker: false) else { return nil }
            let start = pos
            let end = size.unknown || size.value > UInt64(bytes.count - start) ? bytes.count : start + Int(size.value)
            pos = end
            return Element(id: id.value, dataStart: start, dataEnd: end)
        }

        /// Each child of `parent`: its id and data range.
        func children(of parent: Element, _ body: (UInt64, Int, Int, Reader) -> Void) {
            within(parent.dataStart, parent.dataEnd, body)
        }

        func within(_ start: Int, _ end: Int, _ body: (UInt64, Int, Int, Reader) -> Void) {
            var r = Reader(bytes: bytes, pos: start)
            while r.pos < end, let e = r.element() {
                body(e.id, e.dataStart, min(e.dataEnd, end), self)
                // A Cluster holds the media itself: nothing after it is header.
                if e.id == 0x1F43_B675 { break }
            }
        }

        func uint(_ s: Int, _ e: Int) -> UInt64? {
            guard e > s, e - s <= 8 else { return nil }
            return bytes[s..<e].reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        }

        func float(_ s: Int, _ e: Int) -> Double? {
            guard let bits = uint(s, e) else { return nil }
            if e - s == 4 { return Double(Float(bitPattern: UInt32(bits))) }
            if e - s == 8 { return Double(bitPattern: bits) }
            return nil
        }

        func string(_ s: Int, _ e: Int) -> String? {
            guard e > s else { return nil }
            let raw = bytes[s..<e].prefix { $0 != 0 }
            return String(bytes: raw, encoding: .utf8)
        }
    }
}
