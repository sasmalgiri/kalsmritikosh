//
//  MailinPortedReaderTests.swift
//  KalsmritikoshTests
//
//  E-mail and attachments (2026-12-21, owner: "we already have mailin codes, use them for email") — what was brought
//  over from mailin's ArchiveCore and holds here: the 4 KiB-page OST of Outlook 2013 and later (zlib blocks), the
//  hostile-input hardening of the PST reader (mailin HostilePSTInputTests: bit-63 offsets, a truncated header, a
//  repeating data tree), Windows Information Protection named, and the TNEF envelope (sent date, To/Cc/Message-ID, a
//  winmail.dat attached by value).
//
//  The real-file test reads mailin's public fixture `example-2013.ost` (java-libpst test resource, in
//  Mailin_Online_Mail_Fixtures_and_SMIME_2026-11-07.zip → originals/) from /tmp/kals-mail-fixtures; it is SKIPPED, not
//  passed, when the file is absent. Expected values: mailin's readpst inventory (example2013-readpst-inventory.json).
//

import Foundation
import Compression
import Testing
@testable import Kalsmritikosh

@Suite("mailin readers ported: OST 4 KiB pages, PST hardening, TNEF envelope")
struct MailinPortedReaderTests {

    // MARK: PST / OST

    /// A 600-byte Unicode header ("!BDN", wVer 23) with the given NBT/BBT roots and bCryptMethod.
    private static func unicodeHeader(nbt: UInt64 = 0, bbt: UInt64 = 0, crypt: UInt8 = 0, count: Int = 600) -> Data {
        var d = Data(count: count)
        d.replaceSubrange(0..<4, with: [0x21, 0x42, 0x44, 0x4E])
        d[10] = 23
        for k in 0..<8 { d[224 + k] = UInt8((nbt >> (8 * UInt64(k))) & 0xFF); d[240 + k] = UInt8((bbt >> (8 * UInt64(k))) & 0xFF) }
        if count > 513 { d[513] = crypt }
        return d
    }

    @Test("A root offset with bit 63 set does not trap: the file opens with nothing in it")
    func bit63RootDoesNotTrap() throws {
        let reader = try MSPSTSpecReader(data: Self.unicodeHeader(nbt: 0x8000_0000_0000_0200, bbt: 0xFFFF_FFFF_FFFF_FFFF))
        #expect(reader.nodes.isEmpty && reader.blocks.isEmpty)
        #expect(MSPSTSpecReader.offset(0x8000_0000_0000_0000, length: 1, in: 10) == nil)
        #expect(MSPSTSpecReader.offset(4, length: 6, in: 10) == 4)
        #expect(MSPSTSpecReader.offset(4, length: 7, in: 10) == nil)
    }

    @Test("A 512-byte Unicode header is a truncated header, not read past its end")
    func truncatedHeaderThrows() {
        #expect(throws: MSPSTSpecError.self) { try MSPSTSpecReader(data: Self.unicodeHeader(count: 512)) }
    }

    @Test("Windows Information Protection (bCryptMethod 0x10) is named in the refusal")
    func windowsProtectionNamed() {
        do {
            _ = try MSPSTSpecReader(data: Self.unicodeHeader(crypt: 0x10))
            Issue.record("a WIP file must not open")
        } catch MSPSTSpecError.invalidFormat(let why) {
            #expect(why.contains("Windows Information Protection"), "\(why)")
        } catch {
            Issue.record("unexpected \(error)")
        }
    }

    @Test("Page geometry from wVer: 14/15 ANSI, 23 Unicode 512, 36 the 4 KiB OST, 37 Unicode 512")
    func geometryFromVersion() {
        #expect(MSPSTPageGeometry.forHeaderVersion(14) == .ansi)
        #expect(MSPSTPageGeometry.forHeaderVersion(23) == .unicode512)
        #expect(MSPSTPageGeometry.forHeaderVersion(36) == .fourK)
        #expect(MSPSTPageGeometry.forHeaderVersion(37) == .unicode512)
        #expect(MSPSTPageGeometry.fourK.pageSize == 4096 && MSPSTPageGeometry.fourK.entriesEnd == 4056)
    }

    @Test("A zlib-wrapped block inflates to exactly cbInflated bytes; anything else is refused")
    func blockInflate() throws {
        let plain = [UInt8]((0..<3000).map { UInt8($0 % 7) })
        // zlib = 0x78 0x9C, raw DEFLATE (COMPRESSION_ZLIB), Adler-32 (left unread by the reader).
        var raw = [UInt8](repeating: 0, count: 4096)
        let n = raw.withUnsafeMutableBufferPointer { dst in
            plain.withUnsafeBufferPointer { src in
                compression_encode_buffer(dst.baseAddress!, dst.count, src.baseAddress!, src.count, nil, COMPRESSION_ZLIB)
            }
        }
        try #require(n > 0)
        let stored = [0x78, 0x9C] + raw.prefix(n) + [0, 0, 0, 0]
        #expect(MSPSTBlockInflate.inflate(stored, expected: plain.count) == plain)
        #expect(MSPSTBlockInflate.inflate(stored, expected: plain.count + 1) == nil, "a short stream is not padded")
        #expect(MSPSTBlockInflate.inflate([0x01, 0x02, 0x03], expected: 3) == nil, "not a zlib header")
    }

    @Test(".ost is routed to the PST reader and offered as an attachable mail store")
    func ostRouted() {
        #expect(SourceType.detect(from: URL(fileURLWithPath: "/x/Outlook.ost")) == .pst)
        #expect(SourceType.attachableExtensions.contains("ost"))
    }

    static let ost2013 = URL(fileURLWithPath: "/tmp/kals-mail-fixtures/example-2013.ost")

    @Test("The real Outlook 2013 OST (wVer 36, zlib blocks) reads its 3 messages as mailin and readpst do",
          .enabled(if: FileManager.default.isReadableFile(atPath: ost2013.path), "example-2013.ost not in /tmp/kals-mail-fixtures"))
    func realOutlook2013OST() throws {
        let data = try Data(contentsOf: Self.ost2013, options: .mappedIfSafe)
        let reader = try MSPSTSpecReader(data: data)
        #expect(reader.geometry == .fourK)
        let items = reader.items()
        // readpst lists 4 entries, one of them an empty root item it writes itself (16.eml: no subject, no Message-ID);
        // the messages are 3 — mailin's RealMailStoreFixtureTests asserts the same.
        #expect(items.count == 3, "\(items.map(\.message.subject))")
        let bySubject = Dictionary(grouping: items) { $0.message.subject }
        #expect(bySubject["Microsoft Outlook Test Message"]?.count == 2)
        #expect(bySubject["Test 2"]?.count == 1)
        #expect(bySubject["Test 2"]?.first?.message.folderPath.hasSuffix("Sent Items") == true)
        #expect(bySubject["Microsoft Outlook Test Message"]?.allSatisfy { $0.message.folderPath.hasSuffix("Inbox") } == true)
        #expect(bySubject["Test 2"]?.first?.message.senderEmail.contains("bernard.chung@apogeephysicians.com") == true)
        let ids = Set(items.compactMap(\.message.internetMessageId))
        #expect(ids == ["<7D1139ED-A46E-49DF-9570-7EC8A06108DD@apogeephysicians.com>",
                        "<B9.03.22673.84990935@smtp69.gate.dfw1a.rsapps.net>",
                        "<F6.E6.04758.F75A5435@smtp42.gate.dfw1a.rsapps.net>"], "\(ids)")
        #expect(items.allSatisfy { !$0.unreadable && $0.attachments.isEmpty }, "every compressed block inflated; readpst found no attachments")
    }

    // MARK: TNEF

    /// attDateSent (2026-03-04 05:06:07 UTC), a message-level attMAPIProps with To / Cc / Message-ID, and one attachment
    /// that is itself a winmail.dat (attached by value).
    private static func tnefWithEnvelope() -> Data {
        var out = Data([0x78, 0x9F, 0x3E, 0x22, 0x01, 0x00])
        func le16(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)] }
        func le32(_ v: Int) -> [UInt8] { (0..<4).map { UInt8((v >> (8 * $0)) & 0xFF) } }
        func attr(_ level: UInt8, _ id: UInt32, _ value: Data) {
            out.append(level); out.append(contentsOf: le32(Int(id))); out.append(contentsOf: le32(value.count))
            out.append(value)
            let sum = value.reduce(0) { ($0 + Int($1)) & 0xFFFF }
            out.append(contentsOf: le16(sum))
        }
        func string8(_ id: Int, _ s: String) -> [UInt8] {
            let bytes = Array((s + "\0").utf8)
            return le16(0x001E) + le16(id) + le32(1) + le32(bytes.count) + bytes + [UInt8](repeating: 0, count: (4 - bytes.count % 4) % 4)
        }
        attr(1, 0x0001_8004, Data("Quarterly figures\0".utf8))
        attr(1, 0x0003_8005, Data(le16(2026) + le16(3) + le16(4) + le16(5) + le16(6) + le16(7) + le16(3)))
        let props = le32(3) + string8(0x0E04, "Ann Rao") + string8(0x0E03, "Cara Lim") + string8(0x1035, "<q1@example.test>")
        attr(1, 0x0006_9003, Data(props))
        let inner = MailFixtureBytes.tnef(subject: "Inner note", body: "Inside", files: [])
        attr(2, 0x0006_9002, Data(repeating: 0, count: 14))
        attr(2, 0x0001_8010, Data("winmail.dat\0".utf8))
        attr(2, 0x0006_800F, inner)
        return out
    }

    @Test("TNEF envelope: sent date, To, Cc and Message-ID are read; a winmail.dat attached by value is its message")
    func tnefEnvelope() throws {
        let m = try #require(TNEFReader.read(Self.tnefWithEnvelope()))
        #expect(m.subject == "Quarterly figures")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let sent = try #require(m.sent)
        #expect(calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: sent)
                == DateComponents(year: 2026, month: 3, day: 4, hour: 5, minute: 6, second: 7))
        #expect(m.to == "Ann Rao" && m.cc == "Cara Lim" && m.messageID == "<q1@example.test>")
        try #require(m.attachments.count == 1)
        #expect(m.attachments[0].message?.subject == "Inner note" && m.attachments[0].data == nil)
        let rebuilt = EmailLoader.rebuilt(m, origin: "test")
        #expect(rebuilt.date == sent && rebuilt.to == "Ann Rao" && rebuilt.messageID == "<q1@example.test>")
        #expect(rebuilt.messages.first?.subject == "Inner note")
    }
}
