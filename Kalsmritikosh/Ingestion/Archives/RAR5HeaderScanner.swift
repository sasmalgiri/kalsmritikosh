//
//  RAR5HeaderScanner.swift
//  Kalsmritikosh
//
//  Housekeeping 2026-12-08 (owner audit: RAR coverage). The member BYTES of a RAR4/RAR5 archive are decoded by the
//  macOS system libarchive (SystemArchiveReader — LZ + Huffman, the DELTA/E8/E8E9/ARM filters, solid archives and
//  multi-volume sets; measured in UnifiedPathForensicTests against libarchive's own RAR5 test archives). What that
//  library does NOT do for RAR5 is say which members are password-protected: it does not flag them, tries to decode
//  the encrypted bytes and stops with "Unsupported block header size", and every member after that one is never
//  reached. This scanner reads the RAR5 HEADERS only (no decoding), in Swift with no dependency, so the ingest can:
//    • name a password-protected member as "password-protected, not read" before the library touches it;
//    • name an archive whose list of files is itself encrypted (archive encryption header) the same way;
//    • list every member the headers declare, so a member the library never reached is reported with a reason
//      instead of being silently missing.
//
//  Format (RAR 5.0 technical note, rarlab.com/technote.htm): signature 52 61 72 21 1A 07 01 00, then blocks of
//  CRC32 (uint32, over the header-size field and the header) · header size (vint) · header type (vint) · header
//  flags (vint) · [extra area size (vint)] · [data size (vint)] · type fields · extra area · data area.
//  Types: 1 main archive, 2 file, 3 service, 4 archive encryption, 5 end of archive. vint = 7 bits per byte,
//  least significant group first, high bit set on every byte but the last.
//

import Foundation
import OSLog

nonisolated struct RAR5HeaderScan: Sendable, Equatable {
    /// One file (or service) header.
    struct Entry: Sendable, Equatable {
        let path: String
        /// nil when the header says the unpacked size is unknown.
        let unpackedSize: Int64?
        let packedSize: Int64
        let isDirectory: Bool
        /// The header carries a file-encryption extra record: the member's data is password-protected.
        let isEncrypted: Bool
        /// Compression method 0 (stored) … 5.
        let method: Int
        /// The member is decoded with the dictionary left by the previous one (solid).
        let isSolid: Bool
        /// The CRC-32 of the unpacked data when the header records one.
        let dataCRC32: UInt32?
        /// Which volume of the set the header was read from (0 = the first).
        let volume: Int
        /// The data continues from the previous volume / into the next one (a file split across volumes).
        let continuesFromPrevious: Bool
        let continuesInNext: Bool
    }

    /// Archive encryption header found: every later header (file names included) is encrypted.
    var headersEncrypted = false
    /// The main header's flags.
    var isVolume = false
    var isSolid = false
    var hasRecoveryRecord = false
    var isLocked = false
    /// File headers, in archive order (a file split across volumes appears once per volume).
    var entries: [Entry] = []
    /// Names of service headers (CMT comment, QO quick open, ACL, STM …).
    var services: [String] = []
    /// Every volume ended with an end-of-archive header.
    var reachedEnd = false
    /// The end-of-archive header of the last volume read says more volumes follow.
    var expectsMoreVolumes = false
    /// The first structural problem met (checksum mismatch, truncation), in plain words; scanning stopped there.
    var problem: String?

    /// The members a person would count: file headers that start a file (not the continuation of a split one).
    var files: [Entry] { entries.filter { !$0.continuesFromPrevious && !$0.isDirectory } }
    /// Paths of password-protected members.
    var encryptedPaths: Set<String> { Set(entries.filter(\.isEncrypted).map(\.path)) }
}

/// Random access to the bytes of one volume (a file on disk, or memory in tests).
nonisolated protocol RAR5ByteSource {
    var count: UInt64 { get }
    func read(at offset: UInt64, count: Int) -> [UInt8]?
}

nonisolated final class RAR5FileByteSource: RAR5ByteSource {
    private let handle: FileHandle
    let count: UInt64
    init(url: URL) throws {
        handle = try FileHandle(forReadingFrom: url)
        count = try handle.seekToEnd()
    }
    func read(at offset: UInt64, count n: Int) -> [UInt8]? {
        do {
            try handle.seek(toOffset: offset)
            guard let d = try handle.read(upToCount: n), d.count == n else { return nil }
            return [UInt8](d)
        } catch {
            KalsmritikoshLog.ingestion.error("RAR5HeaderScanner: read failed — \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
    func close() {
        do { try handle.close() } catch {
            KalsmritikoshLog.ingestion.error("RAR5HeaderScanner: close failed — \(error.localizedDescription, privacy: .public)")
        }
    }
}

nonisolated struct RAR5DataByteSource: RAR5ByteSource {
    let bytes: [UInt8]
    init(_ data: Data) { bytes = [UInt8](data) }
    var count: UInt64 { UInt64(bytes.count) }
    func read(at offset: UInt64, count n: Int) -> [UInt8]? {
        guard n >= 0, offset <= UInt64(bytes.count), UInt64(n) <= UInt64(bytes.count) - offset else { return nil }
        let start = Int(offset)
        return Array(bytes[start..<(start + n)])
    }
}

nonisolated enum RAR5HeaderScanner {
    static let signature: [UInt8] = [0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x01, 0x00]
    /// RAR5 caps a header at 2 MiB; anything larger is damage, not data.
    static let maxHeaderSize: UInt64 = 2 * 1024 * 1024
    static let maxEntries = 200_000

    /// What a person is told about a password-protected RAR member or archive.
    static let protectedReason = "password-protected, not read"

    /// True when `url` starts with the RAR5 signature.
    static func isRAR5(_ url: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? h.close() }
        let head = (try? h.read(upToCount: signature.count)) ?? Data()
        return [UInt8](head) == signature
    }

    /// Scan the headers of a RAR5 archive and of its later volumes, in order. nil when `volumes[0]` is not RAR5.
    static func scan(volumes: [URL]) -> RAR5HeaderScan? {
        guard let first = volumes.first, isRAR5(first) else { return nil }
        var result = RAR5HeaderScan()
        for (index, url) in volumes.enumerated() {
            let source: RAR5FileByteSource
            do { source = try RAR5FileByteSource(url: url) } catch {
                KalsmritikoshLog.ingestion.error("RAR5HeaderScanner: volume not opened — \(error.localizedDescription, privacy: .public)")
                result.problem = "volume \(index + 1) could not be opened"
                return result
            }
            defer { source.close() }
            scanOne(source, volume: index, into: &result)
            if result.problem != nil || result.headersEncrypted { break }
        }
        return result
    }

    static func scan(url: URL) -> RAR5HeaderScan? { scan(volumes: [url]) }

    /// Scan in-memory bytes (tests, small members).
    static func scan(data: Data) -> RAR5HeaderScan? {
        guard [UInt8](data.prefix(signature.count)) == signature else { return nil }
        var result = RAR5HeaderScan()
        scanOne(RAR5DataByteSource(data), volume: 0, into: &result)
        return result
    }

    // MARK: - vint

    /// Reads a RAR5 variable-length integer at `p` (advanced past it). nil when truncated or longer than 10 bytes.
    static func vint(_ b: [UInt8], _ p: inout Int) -> UInt64? {
        var value: UInt64 = 0
        var shift: UInt64 = 0
        for _ in 0..<10 {
            guard p < b.count else { return nil }
            let byte = b[p]
            p += 1
            value |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return value }
            shift += 7
        }
        return nil
    }

    static func uint32(_ b: [UInt8], _ p: inout Int) -> UInt32? {
        guard p + 4 <= b.count else { return nil }
        let v = UInt32(b[p]) | UInt32(b[p + 1]) << 8 | UInt32(b[p + 2]) << 16 | UInt32(b[p + 3]) << 24
        p += 4
        return v
    }

    // MARK: - One volume

    private static func scanOne(_ src: some RAR5ByteSource, volume: Int, into r: inout RAR5HeaderScan) {
        guard let sig = src.read(at: 0, count: signature.count), sig == signature else {
            r.problem = "volume \(volume + 1) is not a RAR5 volume"; return
        }
        r.reachedEnd = false
        var pos = UInt64(signature.count)
        while pos < src.count {
            // CRC32 + up to 3 bytes of header size (2 MiB fits in 3 vint bytes).
            let probeCount = Int(min(UInt64(7), src.count - pos))
            guard probeCount > 4, let probe = src.read(at: pos, count: probeCount) else {
                r.problem = "the archive ends inside a header at byte \(pos)"; return
            }
            var p = 4
            guard let headerSize = vint(probe, &p), headerSize > 0, headerSize <= maxHeaderSize else {
                r.problem = "unreadable header size at byte \(pos)"; return
            }
            let sizeFieldLength = p - 4
            let total = UInt64(sizeFieldLength) + headerSize
            guard pos + 4 + total <= src.count, let block = src.read(at: pos + 4, count: Int(total)) else {
                r.problem = "the archive ends inside a header at byte \(pos)"; return
            }
            let storedCRC = UInt32(probe[0]) | UInt32(probe[1]) << 8 | UInt32(probe[2]) << 16 | UInt32(probe[3]) << 24
            guard ZIPArchiveWriter.crc32(Data(block)) == storedCRC else {
                r.problem = "header checksum mismatch at byte \(pos) (damaged archive)"; return
            }
            // Fields after the size field.
            var q = sizeFieldLength
            let headerEnd = block.count
            guard let type = vint(block, &q), let flags = vint(block, &q) else {
                r.problem = "unreadable header at byte \(pos)"; return
            }
            var extraSize: UInt64 = 0, dataSize: UInt64 = 0
            if flags & 0x0001 != 0 { guard let v = vint(block, &q) else { r.problem = "unreadable header at byte \(pos)"; return }; extraSize = v }
            if flags & 0x0002 != 0 { guard let v = vint(block, &q) else { r.problem = "unreadable header at byte \(pos)"; return }; dataSize = v }
            guard extraSize <= UInt64(headerEnd - q) else { r.problem = "unreadable header at byte \(pos)"; return }
            let extraStart = headerEnd - Int(extraSize)

            switch type {
            case 1: // main archive header
                guard let archiveFlags = vint(block, &q) else { r.problem = "unreadable main header"; return }
                r.isVolume = r.isVolume || archiveFlags & 0x0001 != 0
                r.isSolid = r.isSolid || archiveFlags & 0x0004 != 0
                r.hasRecoveryRecord = r.hasRecoveryRecord || archiveFlags & 0x0008 != 0
                r.isLocked = r.isLocked || archiveFlags & 0x0010 != 0
            case 2, 3: // file / service header
                guard let entry = fileFields(block, from: q, extraStart: extraStart, headerFlags: flags,
                                             packed: dataSize, volume: volume) else {
                    r.problem = "unreadable file header at byte \(pos)"; return
                }
                if type == 2 {
                    guard r.entries.count < maxEntries else { r.problem = "more than \(maxEntries) entries; scan stopped"; return }
                    r.entries.append(entry)
                } else {
                    r.services.append(entry.path)
                }
            case 4: // archive encryption header: everything after it is encrypted
                r.headersEncrypted = true
                return
            case 5: // end of archive
                let endFlags = vint(block, &q) ?? 0
                r.expectsMoreVolumes = endFlags & 0x0001 != 0
                r.reachedEnd = true
                return
            default:
                break // unknown header types are skipped by their declared sizes
            }
            let next = pos + 4 + total + dataSize
            guard next > pos else { r.problem = "unreadable header at byte \(pos)"; return }
            pos = next
        }
        if pos > src.count { r.problem = "the archive ends inside a member's data (truncated)" }
    }

    /// The common file/service header fields from offset `q` of `b`.
    private static func fileFields(_ b: [UInt8], from start: Int, extraStart: Int, headerFlags: UInt64,
                                   packed: UInt64, volume: Int) -> RAR5HeaderScan.Entry? {
        var q = start
        guard let fileFlags = vint(b, &q), let unpacked = vint(b, &q), vint(b, &q) != nil else { return nil }
        if fileFlags & 0x0002 != 0 { guard uint32(b, &q) != nil else { return nil } }      // mtime
        var crc: UInt32?
        if fileFlags & 0x0004 != 0 { guard let c = uint32(b, &q) else { return nil }; crc = c }
        guard let compression = vint(b, &q), vint(b, &q) != nil, let nameLength = vint(b, &q),
              nameLength <= UInt64(max(0, extraStart - q)) else { return nil }
        let nameBytes = b[q..<(q + Int(nameLength))]
        let name = String(decoding: nameBytes, as: UTF8.self)
        // Extra records: size (vint, from the type on) · type (vint) · data. Type 1 = file encryption.
        var encrypted = false
        var e = extraStart
        while e < b.count {
            let recordStart = e
            guard let size = vint(b, &e), size > 0 else { break }
            let bodyStart = e
            guard let recordType = vint(b, &e) else { break }
            if recordType == 0x01 { encrypted = true }
            let next = bodyStart + Int(min(size, UInt64(b.count)))
            guard next > recordStart, next <= b.count else { break }
            e = next
        }
        return RAR5HeaderScan.Entry(
            path: name,
            unpackedSize: fileFlags & 0x0008 != 0 ? nil : Int64(clamping: unpacked),
            packedSize: Int64(clamping: packed),
            isDirectory: fileFlags & 0x0001 != 0,
            isEncrypted: encrypted,
            method: Int((compression >> 7) & 0x7),
            isSolid: compression & 0x0040 != 0,
            dataCRC32: crc,
            volume: volume,
            continuesFromPrevious: headerFlags & 0x0008 != 0,
            continuesInNext: headerFlags & 0x0010 != 0)
    }
}
