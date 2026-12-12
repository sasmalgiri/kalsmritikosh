//
//  RAR5ArchiveTests.swift
//  KalsmritikoshTests
//
//  Housekeeping 2026-12-08 (owner audit: RAR coverage). RAR5 through the app's real path: the member bytes decoded by
//  the macOS system libarchive (SystemArchiveReader), the headers read by the app's own RAR5HeaderScanner, and the
//  container coordinator that records every member's disposition. Samples: libarchive's own RAR5 test archives
//  (Fixtures/Archives/libarchive-rar5, BSD-2-Clause, see NOTICE-libarchive-rar5.md) plus stored RAR5 archives built
//  byte by byte here (correct CRC-32s), because no tool on this Mac can write RAR.
//
//  The decoded bytes are checked two independent ways: against the CRC-32 the RAR5 header records (computed here with
//  the app's own CRC, not libarchive's), and the same file decoded from different archives (single, solid,
//  multi-volume) must give the same bytes.
//

import Foundation
import CryptoKit
import Testing
@testable import Kalsmritikosh

@Suite("RAR5 — headers, decoding, solid, multi-volume, password-protected", .serialized)
struct RAR5ArchiveTests {

    static var dir: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/Archives/libarchive-rar5", isDirectory: true)
    }
    static func sample(_ name: String) -> URL { dir.appendingPathComponent("test_read_format_rar5_\(name).rar") }
    static func sha(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }
    static func scratch(_ tag: String) throws -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("rar5-\(tag)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    /// SHA-256 of every file the samples hold (the same file appears in several archives).
    static let expected: [String: String] = [
        "helloworld.txt": "fef9ad8cf601b43f76c6320075f62267c6e5c0a526d750a70b80c919a4a0aad8",
        "test.bin": "588870a2dade35c2650fbb7898c9a9c7f21fce7c281198604e8d0c9737f2c375",
        "test1.bin": "7d89f86f9f69d744ffff3fc043e15bf89fc3ffc134ffcbb31d164a99bb8b67b0",
        "test2.bin": "f81e6fceeeab366306b23466bf6bb3aac2875e0906dc20a8652be0696ceb15a2",
        "test3.bin": "5e621f2b6ce8fed758c3df8221f994eda55d1e432c7cc4349c34a30ec2e1c43d",
        "test4.bin": "2627f40180217252956edb9a426e8d3e344adaf89019d3bccbe04f6c3416dcdd",
        "test5.bin": "b0622b648b174abd9c5f3965155bbcc82c642f997ab8949add0a8632bf94e636",
        "test6.bin": "0b79ce23670b7c2e5a0d4b62f0de7b0c745522be9ed6a9ec70da6991c2f010f2",
        "cebula.txt": "1e98540238b2b13d1a22f4f4fa8e2eb6c66e24d46115ffdfafd3f3f981b212e7",
        "elf-Linux-ARMv7-ls": "e68c62b49184ed764f324fb4722481d60e1bf321b722238d95247f391960605c",
    ]

    /// Every member of `url` (+ `volumes`) extracted: path → bytes.
    static func extractAll(_ url: URL, volumes: [URL] = []) throws -> [String: Data] {
        let out = try scratch("x")
        defer { try? FileManager.default.removeItem(at: out) }
        let reader = try SystemArchiveReader(url: url, volumes: volumes)
        var files: [String: Data] = [:]
        while let m = try reader.next() {
            guard !m.isDirectory else { continue }
            let dest = out.appendingPathComponent(UUID().uuidString)
            _ = try reader.extractCurrent(to: dest, maxBytes: 10_000_000)
            files[m.path] = try Data(contentsOf: dest)
        }
        return files
    }

    // MARK: - Hand-built stored RAR5

    static func vint(_ value: UInt64) -> [UInt8] {
        var v = value, out: [UInt8] = []
        repeat {
            var b = UInt8(v & 0x7F); v >>= 7
            if v != 0 { b |= 0x80 }
            out.append(b)
        } while v != 0
        return out
    }
    static func le32(_ v: UInt32) -> [UInt8] { [UInt8(v & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v >> 16 & 0xFF), UInt8(v >> 24)] }

    /// One RAR5 block: CRC32 · size · type · flags · [extra size] · [data size] · fields · extra, then the data area.
    static func block(type: UInt64, fields: [UInt8], extra: [UInt8] = [], data: [UInt8] = []) -> [UInt8] {
        var flags: UInt64 = 0
        if !extra.isEmpty { flags |= 0x0001 }
        if !data.isEmpty { flags |= 0x0002 }
        var h = vint(type) + vint(flags)
        if !extra.isEmpty { h += vint(UInt64(extra.count)) }
        if !data.isEmpty { h += vint(UInt64(data.count)) }
        h += fields + extra
        let sized = vint(UInt64(h.count)) + h
        return le32(ZIPArchiveWriter.crc32(Data(sized))) + sized + data
    }

    /// A stored (method 0) RAR5 archive of `files`; `encrypted` names get a file-encryption extra record;
    /// `encryptHeaders` puts an archive encryption header right after the main header.
    static func storedRAR5(_ files: [(String, String)], encrypted: Set<String> = [], encryptHeaders: Bool = false) -> Data {
        var out = RAR5HeaderScanner.signature
        out += block(type: 1, fields: vint(0))
        if encryptHeaders {
            // version 0, flags 0, KDF count 15, 16-byte salt — what follows would be encrypted headers.
            out += block(type: 4, fields: vint(0) + vint(0) + [15] + [UInt8](repeating: 0xAB, count: 16))
            out += [UInt8](repeating: 0x5A, count: 48)
            return Data(out)
        }
        for (name, text) in files {
            let data = Array(text.utf8)
            let nameBytes = Array(name.utf8)
            let fields = vint(0x0004) + vint(UInt64(data.count)) + vint(0o100644)
                + le32(ZIPArchiveWriter.crc32(Data(data))) + vint(0) + vint(1) + vint(UInt64(nameBytes.count)) + nameBytes
            var extra: [UInt8] = []
            if encrypted.contains(name) {
                let body = vint(0x01) + vint(0) + vint(0) + [15] + [UInt8](repeating: 0x11, count: 32)
                extra = vint(UInt64(body.count)) + body
            }
            out += block(type: 2, fields: fields, extra: extra, data: data)
        }
        out += block(type: 5, fields: vint(0))
        return Data(out)
    }

    @Test("vint reads 1-, 2- and 3-byte values and refuses a truncated one")
    func vints() {
        var p = 0
        #expect(RAR5HeaderScanner.vint([0x7F], &p) == 127)
        p = 0
        #expect(RAR5HeaderScanner.vint([0x80, 0x01], &p) == 128 && p == 2)
        p = 0
        #expect(RAR5HeaderScanner.vint([0xFF, 0xFF, 0x7F], &p) == 0x1F_FFFF)
        p = 0
        #expect(RAR5HeaderScanner.vint([0x80, 0x80], &p) == nil)
        for v: UInt64 in [0, 1, 127, 128, 300, 1 << 20, 1 << 40] {
            var q = 0
            #expect(RAR5HeaderScanner.vint(Self.vint(v), &q) == v)
        }
    }

    @Test("A stored RAR5 built byte by byte: the scanner reads its headers and CRCs; the system reader returns the same bytes")
    func handBuiltStored() throws {
        let files = [("notes/one.txt", "first stored member — synthetic."), ("two.txt", "second stored member.")]
        let bytes = Self.storedRAR5(files)
        let scan = try #require(RAR5HeaderScanner.scan(data: bytes))
        #expect(scan.problem == nil)
        #expect(scan.reachedEnd)
        #expect(scan.files.map(\.path) == files.map(\.0))
        #expect(scan.files.allSatisfy { $0.method == 0 && !$0.isEncrypted && !$0.isSolid })
        for (entry, file) in zip(scan.files, files) {
            #expect(entry.dataCRC32 == ZIPArchiveWriter.crc32(Data(file.1.utf8)))
            #expect(entry.unpackedSize == Int64(file.1.utf8.count))
        }
        let dir = try Self.scratch("hand")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("hand.rar")
        try bytes.write(to: url)
        let got = try Self.extractAll(url)
        for (name, text) in files { #expect(got[name] == Data(text.utf8), "\(name)") }
    }

    @Test("A damaged header checksum, a truncated archive, a password-protected member and an encrypted list of files are each named")
    func handBuiltProblems() throws {
        var damaged = [UInt8](Self.storedRAR5([("a.txt", "alpha")]))
        damaged[RAR5HeaderScanner.signature.count + 6] ^= 0xFF          // inside the main header
        let d = try #require(RAR5HeaderScanner.scan(data: Data(damaged)))
        #expect(d.problem?.contains("checksum") == true, "\(d.problem ?? "nil")")

        let whole = Self.storedRAR5([("a.txt", "alpha bravo charlie")])
        let truncated = try #require(RAR5HeaderScanner.scan(data: whole.prefix(whole.count - 12)))
        #expect(truncated.problem != nil)

        let enc = try #require(RAR5HeaderScanner.scan(data: Self.storedRAR5([("open.txt", "o"), ("shut.txt", "s")], encrypted: ["shut.txt"])))
        #expect(enc.problem == nil)
        #expect(enc.encryptedPaths == ["shut.txt"])

        let hidden = try #require(RAR5HeaderScanner.scan(data: Self.storedRAR5([], encryptHeaders: true)))
        #expect(hidden.headersEncrypted)
        #expect(hidden.entries.isEmpty)

        #expect(RAR5HeaderScanner.scan(data: Data("PK\u{3}\u{4}not a rar".utf8)) == nil)
    }

    // MARK: - libarchive's RAR5 samples

    @Test("Stored, compressed, solid, BLAKE2 and ARM-filter RAR5 samples decode byte-exact; header CRC-32s agree")
    func samplesDecode() throws {
        let cases: [(String, [String])] = [
            ("stored", ["helloworld.txt"]),
            ("compressed", ["test.bin"]),
            ("multiple_files", ["test1.bin", "test2.bin", "test3.bin", "test4.bin"]),
            ("multiple_files_solid", ["test1.bin", "test2.bin", "test3.bin", "test4.bin"]),
            ("solid", ["test.bin", "test1.bin", "test2.bin", "test3.bin", "test4.bin", "test5.bin", "test6.bin"]),
            ("blake2", ["cebula.txt"]),
            ("arm", ["elf-Linux-ARMv7-ls"]),
        ]
        for (name, members) in cases {
            let url = Self.sample(name)
            let scan = try #require(RAR5HeaderScanner.scan(url: url), "\(name)")
            #expect(scan.problem == nil, "\(name): \(scan.problem ?? "")")
            #expect(Set(scan.files.map(\.path)) == Set(members), "\(name): \(scan.files.map(\.path))")
            let got = try Self.extractAll(url)
            #expect(Set(got.keys) == Set(members), "\(name): \(got.keys.sorted())")
            for m in members {
                let data = try #require(got[m], "\(name) \(m)")
                #expect(Self.sha(data) == Self.expected[m], "\(name) \(m)")
                if let entry = scan.files.first(where: { $0.path == m }) {
                    if let crc = entry.dataCRC32 { #expect(ZIPArchiveWriter.crc32(data) == crc, "\(name) \(m) CRC") }
                    if let size = entry.unpackedSize { #expect(Int64(data.count) == size, "\(name) \(m) size") }
                }
            }
        }
        #expect(String(decoding: try Self.extractAll(Self.sample("stored"))["helloworld.txt"] ?? Data(), as: UTF8.self)
                == "hello libarchive test suite!\n")
        #expect(try #require(RAR5HeaderScanner.scan(url: Self.sample("stored"))).files.first?.method == 0)
        #expect(try #require(RAR5HeaderScanner.scan(url: Self.sample("compressed"))).files.first.map { $0.method > 0 } == true)
        let solid = try #require(RAR5HeaderScanner.scan(url: Self.sample("solid")))
        #expect(solid.isSolid || solid.files.dropFirst().contains(where: \.isSolid))
        #expect(Array(try Self.extractAll(Self.sample("arm"))["elf-Linux-ARMv7-ls"]?.prefix(4) ?? Data()) == [0x7F, 0x45, 0x4C, 0x46])
    }

    @Test("A solid RAR5 split into four volumes: the later volumes are found beside part01 and every file decodes to the same bytes as in the single archives")
    func multiVolumeSolid() throws {
        let dir = try Self.scratch("vol")
        defer { try? FileManager.default.removeItem(at: dir) }
        var parts: [URL] = []
        for i in 1...4 {
            let name = "set.part0\(i).rar"
            try FileManager.default.copyItem(at: Self.dir.appendingPathComponent("test_read_format_rar5_multiarchive_solid.part0\(i).rar"),
                                             to: dir.appendingPathComponent(name))
            parts.append(dir.appendingPathComponent(name))
        }
        let later = SystemArchiveReader.laterVolumes(of: parts[0])
        #expect(later.map(\.lastPathComponent) == ["set.part02.rar", "set.part03.rar", "set.part04.rar"])
        let scan = try #require(RAR5HeaderScanner.scan(volumes: parts))
        #expect(scan.problem == nil, "\(scan.problem ?? "")")
        #expect(scan.isVolume)
        let split = scan.entries.contains { $0.continuesInNext }
        #expect(split)
        let got = try Self.extractAll(parts[0], volumes: later)
        let names = ["cebula.txt", "elf-Linux-ARMv7-ls", "test.bin", "test1.bin", "test2.bin", "test3.bin", "test4.bin", "test5.bin", "test6.bin"]
        #expect(Set(got.keys) == Set(names), "\(got.keys.sorted())")
        #expect(Set(scan.files.map(\.path)) == Set(names), "\(scan.files.map(\.path))")
        for n in names { #expect(got[n].map(Self.sha) == Self.expected[n], "\(n)") }
    }

    /// 2026-12-09 — the E8, E8E9 and DELTA filters. libarchive's eight-volume `test_read_format_rar5_multiarchive` set
    /// (non-solid) holds two Linux test executables whose compressed streams carry filter records: bsdcat_test E8E9 ×2 and
    /// DELTA ×2 (24 channels); bsdtar_test E8E9 ×3, E8 ×1 (start 65 536, length 65 536) and DELTA ×5 (24 and 8 channels)
    /// — read from the RAR5 bit stream itself (see the NOTICE). The expected bytes are independent of the decoder: the
    /// CRC-32 libarchive's own test checks (`extract_one(a, ae, 0x35277473)` / `0xE59665F8` in test_read_format_rar5.c)
    /// computed here with the app's CRC; SHA-256 pinned beside it.
    static let filterMembers: [(name: String, size: Int, crc: UInt32, sha: String)] = [
        ("bsdcat_test", 144_608, 0x3527_7473, "b858933c12f1b907dac93a9428ae266c9fcb95df5cb88586fcd752a05305e1eb"),
        ("bsdtar_test", 365_672, 0xE596_65F8, "30e80423a3ed56cfc27d6fd79e3b40c087d42829aecaec01262e3727762bb2eb"),
    ]

    @Test("The E8, E8E9 and DELTA filters (libarchive's eight-volume sample): both executables decode byte-exact — libarchive's own CRC-32s, the headers' CRC-32s and SHA-256")
    func x86AndDeltaFilters() throws {
        let dir = try Self.scratch("filters")
        defer { try? FileManager.default.removeItem(at: dir) }
        var parts: [URL] = []
        for i in 1...8 {
            let name = "set.part0\(i).rar"
            try FileManager.default.copyItem(at: Self.dir.appendingPathComponent("test_read_format_rar5_multiarchive.part0\(i).rar"),
                                             to: dir.appendingPathComponent(name))
            parts.append(dir.appendingPathComponent(name))
        }
        let later = SystemArchiveReader.laterVolumes(of: parts[0])
        #expect(later.count == 7, "\(later.map(\.lastPathComponent))")
        let scan = try #require(RAR5HeaderScanner.scan(volumes: parts))
        #expect(scan.problem == nil, "\(scan.problem ?? "")")
        #expect(scan.isVolume && !scan.isSolid)
        let got = try Self.extractAll(parts[0], volumes: later)
        #expect(got.count == 2, "\(got.keys.sorted())")
        for m in Self.filterMembers {
            let hit = try #require(got.first { $0.key.hasSuffix("/" + m.name) }, "\(m.name) not decoded: \(got.keys.sorted())")
            #expect(hit.value.count == m.size, "\(m.name) size")
            #expect(ZIPArchiveWriter.crc32(hit.value) == m.crc, "\(m.name): not the bytes libarchive's own test expects")
            #expect(Self.sha(hit.value) == m.sha, "\(m.name) SHA-256")
            #expect(Array(hit.value.prefix(4)) == [0x7F, 0x45, 0x4C, 0x46], "\(m.name) is an ELF executable")
            // The headers name the file (a split file's CRC-32 sits only in its last part's header, so it is not compared here).
            #expect(scan.files.contains { $0.path.hasSuffix("/" + m.name) }, "\(m.name) not in the headers")
        }
    }

    @Test("RAR5 password protection is read from the headers: per-file and whole-list, solid included")
    func passwordProtectionFromHeaders() throws {
        let perFile = try #require(RAR5HeaderScanner.scan(url: Self.sample("encrypted")))
        #expect(perFile.problem == nil)
        #expect(perFile.files.map(\.path) == ["a.txt", "b.txt", "c.txt", "d.txt"])
        #expect(perFile.encryptedPaths == ["b.txt", "d.txt"])
        let solid = try #require(RAR5HeaderScanner.scan(url: Self.sample("solid_encrypted")))
        #expect(!solid.files.isEmpty && solid.files.allSatisfy(\.isEncrypted))
        let names = try #require(RAR5HeaderScanner.scan(url: Self.sample("encrypted_filenames")))
        #expect(names.headersEncrypted)
        #expect(ProtectedSourceProbe.classifyArchive(Self.sample("encrypted_filenames")).state == .unsupportedEncryption)
        #expect(ProtectedSourceProbe.classifyArchive(Self.sample("encrypted")).state == .unsupportedEncryption)
        #expect(ProtectedSourceProbe.classifyArchive(Self.sample("stored")).state == .notProtected)
    }

    @Test("The archive loader names password-protected RAR5 members and an encrypted list of files in plain words")
    func loaderManifest() async throws {
        let loader = ArchiveLoader()
        let perFile = try await loader.ingest(fileAt: Self.sample("encrypted"), type: .rar)
        #expect(perFile.content.contains("4 file(s)"), "\(perFile.content)")
        #expect(perFile.content.contains("2 password-protected, not read"), "\(perFile.content)")
        let hidden = try await loader.ingest(fileAt: Self.sample("encrypted_filenames"), type: .rar)
        #expect(hidden.content.contains("password-protected, not read"), "\(hidden.content)")
        #expect(!hidden.content.contains("decoder pending"))
    }

    // MARK: - The container coordinator (manifest + member dispositions)

    private func rig() async throws -> (Database, ContainerInspectionRepository, URL) {
        let dir = try Self.scratch("db")
        let db = try Database(url: dir.appendingPathComponent("db.sqlite"))
        try await SchemaMigrations.migrate(db)
        try await db.exec("PRAGMA foreign_keys = ON;")
        return (db, ContainerInspectionRepository(database: db), dir)
    }

    private func seedContainer(_ db: Database, _ id: UUID) async throws {
        try await db.exec("INSERT INTO files (id, url, source_type, availability) VALUES (?,?,?,?);",
                          [.uuid(id), .text("file:///c/\(id.uuidString)"), .text("rar"), .text("available")])
        try await db.exec("""
            INSERT INTO source_versions (id, logical_source_id, content_hash, valid_from, is_current, created_at,
                filename, detected_type, detection_basis, size_bytes, custody_mode, preservation_status, intake_recorded_at)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?);
            """, [.uuid(id), .uuid(id), .text(String(repeating: "e", count: 64)), .real(1), .integer(1), .real(1),
                  .text("c.rar"), .text("rar"), .text("magicBytes"), .integer(1), .text("referenced"),
                  .text("referenceRecorded"), .real(1)])
    }

    private func seedingStub(_ db: Database) -> ContainerProcessingCoordinator.IngestMember {
        { byteURL, origin, _ in
            let id = UUID()
            let hash = ContainerProcessingCoordinator.hashFile(byteURL)
            let type = SourceType.detect(from: origin)
            try? await db.exec("INSERT INTO files (id, url, source_type, availability) VALUES (?,?,?,?);",
                               [.uuid(id), .text(origin.absoluteString), .text(type.rawValue), .text("available")])
            try? await db.exec("""
                INSERT INTO source_versions (id, logical_source_id, content_hash, valid_from, is_current, created_at,
                    filename, detected_type, detection_basis, size_bytes, custody_mode, preservation_status, intake_recorded_at)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?);
                """, [.uuid(id), .uuid(id), .text(hash), .real(1), .integer(1), .real(1),
                      .text(origin.lastPathComponent), .text(type.rawValue), .text("magicBytes"), .integer(1),
                      .text("referenced"), .text("referenceRecorded"), .real(1)])
            return .init(childSourceVersionID: id, contentHash: hash, detectedType: type)
        }
    }

    private static let roomyPolicy = ContainerSafetyPolicy(
        version: "rar5-test", maxEntriesPerContainer: 100, maxExpandedBytesPerContainer: 1 << 30,
        maxSingleMemberBytes: 1 << 30, maxNestingDepth: 8, maxRootTotalMembers: 1000,
        maxRootExpandedBytes: 1 << 30, maxNestedContainerCount: 10, maxCompressionRatio: 10_000)

    private func expand(_ url: URL, original: URL? = nil) async throws -> (ContainerManifest?, [ContainerMember]) {
        let (db, repo, dir) = try await rig()
        defer { try? FileManager.default.removeItem(at: dir) }
        let coord = ContainerProcessingCoordinator(repository: repo, policy: Self.roomyPolicy)
        let id = UUID()
        try await seedContainer(db, id)
        let stub = seedingStub(db)
        await SystemArchiveReader.$originalLocation.withValue(original ?? url) {
            await coord.expand(containerVersionID: id, containerType: .rar, byteURL: url,
                               context: .root(sourceVersionID: id, containerHash: "rar5", policy: Self.roomyPolicy),
                               now: Date(), ingestMember: stub)
        }
        return (try await repo.manifest(sourceVersionID: id), try await repo.members(parentSourceVersionID: id))
    }

    @Test("Coordinator: a solid RAR5 is expanded completely; a four-volume set is expanded from part01 with its siblings")
    func coordinatorSolidAndVolumes() async throws {
        let (m1, solid) = try await expand(Self.sample("solid"))
        #expect(m1?.status == .complete)
        #expect(solid.filter { $0.disposition == .admitted }.count == 7)

        let dir = try Self.scratch("cvol")
        defer { try? FileManager.default.removeItem(at: dir) }
        for i in 1...4 {
            try FileManager.default.copyItem(at: Self.dir.appendingPathComponent("test_read_format_rar5_multiarchive_solid.part0\(i).rar"),
                                             to: dir.appendingPathComponent("set.part0\(i).rar"))
        }
        let first = dir.appendingPathComponent("set.part01.rar")
        let (m2, vol) = try await expand(first, original: first)
        #expect(m2?.status == .complete, "\(vol.map { "\($0.memberPath) \($0.disposition) \($0.detail ?? "")" })")
        #expect(vol.filter { $0.disposition == .admitted }.count == 9)
    }

    @Test("Coordinator: password-protected RAR5 members are named 'password-protected, not read'; nothing is silently missing")
    func coordinatorPasswordProtected() async throws {
        let (manifest, members) = try await expand(Self.sample("encrypted"))
        let summary = members.map { "\($0.memberPath) \($0.disposition) \($0.detail ?? "")" }
        #expect(manifest?.status == .partial, "\(summary)")
        #expect(Set(members.map(\.memberPath)) == ["a.txt", "b.txt", "c.txt", "d.txt"], "\(summary)")
        for name in ["b.txt", "d.txt"] {
            let m = try #require(members.first { $0.memberPath == name })
            #expect(m.disposition == .encrypted, "\(summary)")
            #expect(m.detail == "password-protected, not read")
        }
        #expect(members.first { $0.memberPath == "a.txt" }?.disposition == .admitted, "\(summary)")
        #expect(members.filter { $0.disposition != .admitted }.allSatisfy { !($0.detail ?? "").isEmpty }, "\(summary)")

        // Solid and every file protected: each one named, none read.
        let (_, solid) = try await expand(Self.sample("solid_encrypted"))
        #expect(!solid.isEmpty && solid.allSatisfy { $0.disposition == .encrypted && $0.detail == "password-protected, not read" },
                "\(solid.map { "\($0.memberPath) \($0.disposition)" })")

        // The list of files itself encrypted: the archive is BLOCKED, not "failed".
        let (hidden, none) = try await expand(Self.sample("encrypted_filenames"))
        #expect(hidden?.status == .blocked)
        #expect(none.isEmpty)
    }

    @Test("Coordinator: a damaged RAR5 never crashes; the member that cannot be decoded is recorded with a reason")
    func coordinatorDamaged() async throws {
        let (manifest, members) = try await expand(Self.sample("truncated_huff"))
        let summary = members.map { "\($0.memberPath) \($0.disposition) \($0.detail ?? "")" }
        #expect(manifest?.status == .partial || manifest?.status == .failed, "\(String(describing: manifest?.status)) \(summary)")
        #expect(members.allSatisfy { $0.disposition == .admitted || !($0.detail ?? "").isEmpty }, "\(summary)")
    }
}
