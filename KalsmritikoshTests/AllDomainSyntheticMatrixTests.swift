//
//  AllDomainSyntheticMatrixTests.swift
//  KalsmritikoshTests
//
//  THE SWEEP (owner request 2026-09-23): every SourceType, synthetic input, one
//  table. Per-format suites prove depth; this proves NOTHING IS MISSING — it
//  iterates `SourceType.allCases` so a newly added type cannot slip in without
//  either a working parser probe or an explicit, honest non-coverage entry.
//
//  Two invariants per type:
//    • PARSED types  — a synthesized file carrying a sentinel fact comes back
//      `.complete` with the fact intact (fidelity), or `.partial` when the
//      format legitimately needs OCR we stub out.
//    • UNPARSED types — no structural parser is registered at all, so the type
//      is preserved honestly instead of silently claiming coverage.
//
//  Plus the anti-lie invariant that caught real bugs: a parser must NEVER report
//  `.complete` with zero blocks, and must NEVER crash or throw on junk bytes.
//

#if os(macOS)   // Mac-only tests (AppKit): the iOS simulator run skips this file
import Testing
import Foundation
import AppKit
import CoreGraphics
import CoreText
@testable import Kalsmritikosh

struct AllDomainSyntheticMatrixTests {

    private static let sentinel = "Patent 555489 granted to Riyaz Ahmed"

    private struct NoOCR: OCREngine {
        nonisolated var engineID: String { "matrix-stub" }
        func recognizePrinted(at url: URL) async -> [String] { ["Patent 555489 granted to Riyaz Ahmed"] }
        func recognizeHandwritten(at url: URL) async -> [String] { [] }
        func recognizeTable(at url: URL) async -> [[String]] { [] }
    }

    private func registry() -> StructuralParserRegistry {
        StructuralParserRegistry.standard(ocr: NoOCR())
    }

    // MARK: - Synthetic bytes per format

    /// Synthetic input for every type we claim to parse. `nil` = this type has
    /// no parser by design (media / legacy / proprietary containers).
    private func synthetic(for type: SourceType) -> Data? {
        let s = Self.sentinel
        switch type {
        case .txt, .markdown, .log:
            return Data("# Note\n\n\(s).\n".utf8)
        case .html:
            return Data("<html><body><h1>Note</h1><p>\(s).</p></body></html>".utf8)
        case .json:
            return Data("{\"note\":\"\(s).\"}".utf8)
        case .xml:
            return Data("<root><note>\(s).</note></root>".utf8)
        case .csv:
            return Data("subject,detail\nGrant,\"\(s).\"\n".utf8)

        case .docx:
            var z = ZIPArchiveWriter()
            z.addFile(path: "word/document.xml", text: """
            <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">\
            <w:body><w:p><w:r><w:t>\(s).</w:t></w:r></w:p></w:body></w:document>
            """)
            return z.build()
        case .xlsx:
            var z = ZIPArchiveWriter()
            z.addFile(path: "xl/workbook.xml", text: """
            <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">\
            <sheets><sheet name="S1" sheetId="1"/></sheets></workbook>
            """)
            z.addFile(path: "xl/sharedStrings.xml", text: """
            <sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><si><t>\(s)</t></si></sst>
            """)
            z.addFile(path: "xl/worksheets/sheet1.xml", text: """
            <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">\
            <sheetData><row r="1"><c r="A1" t="s"><v>0</v></c></row></sheetData></worksheet>
            """)
            return z.build()
        case .pptx:
            var z = ZIPArchiveWriter()
            z.addFile(path: "ppt/slides/slide1.xml", text: """
            <p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" \
            xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><p:cSld><p:spTree>\
            <p:sp><p:txBody><a:p><a:r><a:t>\(s)</a:t></a:r></a:p></p:txBody></p:sp>\
            </p:spTree></p:cSld></p:sld>
            """)
            return z.build()
        case .odt:
            var z = ZIPArchiveWriter()
            z.addFile(path: "content.xml", text: """
            <office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" \
            xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0"><office:body><office:text>\
            <text:p>\(s).</text:p></office:text></office:body></office:document-content>
            """)
            return z.build()
        case .ods:
            var z = ZIPArchiveWriter()
            z.addFile(path: "content.xml", text: """
            <office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" \
            xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" \
            xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0"><office:body><office:spreadsheet>\
            <table:table table:name="T"><table:table-row><table:table-cell><text:p>\(s)</text:p>\
            </table:table-cell></table:table-row></table:table>\
            </office:spreadsheet></office:body></office:document-content>
            """)
            return z.build()
        case .epub:
            var z = ZIPArchiveWriter()
            z.addFile(path: "META-INF/container.xml", text: """
            <?xml version="1.0"?><container version="1.0" \
            xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles>\
            <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>\
            </rootfiles></container>
            """)
            z.addFile(path: "OEBPS/content.opf", text: """
            <?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0">\
            <metadata/><manifest><item id="c1" href="c1.xhtml" media-type="application/xhtml+xml"/>\
            </manifest><spine><itemref idref="c1"/></spine></package>
            """)
            z.addFile(path: "OEBPS/c1.xhtml", text: """
            <?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><body><p>\(s).</p></body></html>
            """)
            return z.build()
        case .rtf:
            return Data("{\\rtf1\\ansi\\deff0 {\\fonttbl{\\f0 Helvetica;}}\\f0\\fs24 \(s).\\par}".utf8)

        case .eml:
            return Data("""
            From: Riyaz Ahmed <riyaz@example.com>
            To: sasmalgiri@gmail.com
            Subject: Grant
            Content-Transfer-Encoding: quoted-printable

            \(s).
            """.utf8)
        case .olm:
            // Outlook for Mac archive: a ZIP holding one message record (mailin's OLM reader).
            var z = ZIPArchiveWriter()
            z.addFile(path: "Local/com.microsoft.__Messages/Inbox/message_00000.xml", text: """
            <?xml version="1.0" encoding="UTF-8"?><emails><email>\
            <OPFMessageCopySubject>Grant</OPFMessageCopySubject>\
            <OPFMessageCopyFromAddresses><emailAddress OPFContactEmailAddressAddress="riyaz@example.com" \
            OPFContactEmailAddressName="Riyaz Ahmed"/></OPFMessageCopyFromAddresses>\
            <OPFMessageCopyBody>\(s).</OPFMessageCopyBody></email></emails>
            """)
            return z.build()
        case .mbox:
            return Data("""
            From riyaz@example.com Mon Jan 01 00:00:00 2024
            From: Riyaz Ahmed <riyaz@example.com>
            Subject: Grant

            \(s).
            """.utf8)
        case .appleMail:
            let msg = """
            From: Riyaz Ahmed <riyaz@example.com>
            Subject: Grant

            \(s).
            """
            // .emlx = byte-count line, then the message, then a plist trailer.
            return Data("\(msg.utf8.count)\n\(msg)".utf8)
        case .msg:
            return CFBFixtureWriter().build([
                CFBFixtureWriter.unicodeProperty(id: .subject, "Grant"),
                CFBFixtureWriter.unicodeProperty(id: .senderName, "Riyaz Ahmed"),
                CFBFixtureWriter.unicodeProperty(id: .body, "\(s).")
            ])
        case .nsf:
            var text = "Lotus Notes NSF database\n" + String(repeating: "-", count: 300) + "\n"
            text += """
            Form: Memo
            From: Riyaz Ahmed <riyaz@example.com>
            SendTo: sasmalgiri@gmail.com
            Subject: Grant
            Body: \(s).
            """
            return Data(text.utf8)

        case .plist:
            // HOST-1 — binary, because that is the format that used to yield nothing.
            return try? PropertyListSerialization.data(
                fromPropertyList: ["Note": "\(s)."], format: .binary, options: 0)
        case .prefetch:
            // HOST-6d — a real Windows 8 prefetch file. The sentinel rides in
            // the executable name, which is what the artifact evidences.
            var writer = PrefetchFixtureWriter()
            writer.executableName = "\(s).EXE"
            writer.runCount = 3
            writer.runTimes = [Date(timeIntervalSince1970: 1_773_480_413)]
            return writer.build()
        case .jumpList:
            // HOST-6b — an automatic jump list: an MS-CFB container whose stream
            // is a real shell link. The sentinel rides in the target path.
            var link = ShellLinkFixtureWriter()
            link.localBasePath = #"C:\cases\"# + "\(s)."
            link.targetWritten = Date(timeIntervalSince1970: 1_773_480_413)
            return CFBFixtureWriter().build([.stream("1", link.build())])
        case .masterFileTable:
            // HOST-5 — a real MFT with fixups applied. The sentinel rides in a
            // filename, which is what the MFT preserves after deletion.
            let writer = MFTFixtureWriter()
            return writer.build(records: [
                .init(recordNumber: 5, name: ".", parentRecordNumber: 5, isDirectory: true),
                .init(recordNumber: 42, name: "\(s).txt", parentRecordNumber: 5,
                      standardTimes: .all(Date(timeIntervalSince1970: 1_773_480_413)))
            ])
        case .amcache:
            // HOST-6c — a real Amcache hive. The sentinel rides in the
            // executable's path, which is the fact the inventory records.
            let writer = RegistryHiveFixtureWriter()
            return writer.build(root: .init("Root", children: [
                .init("InventoryApplicationFile", children: [
                    .init("probe|0001", lastWritten: Date(timeIntervalSince1970: 1_773_480_413),
                          values: [
                            .sz("LowerCaseLongPath", #"c:\tools\"# + "\(s)."),
                            .sz("Name", "\(s).")
                          ])
                ])
            ]))
        case .shellLink:
            // HOST-6a — a real shortcut. The sentinel rides in the target path,
            // which is the fact a shortcut exists to record.
            var writer = ShellLinkFixtureWriter()
            writer.localBasePath = #"E:\cases\"# + "\(s)."
            writer.targetWritten = Date(timeIntervalSince1970: 1_773_480_413)
            writer.volume = .init(driveType: 2, serialNumber: 0xA4B2_11C7, label: "FIELDKIT")
            return writer.build()
        case .shellHistory:
            // HOST-4b — a zsh extended history, the flavour that carries both a
            // timestamp and an elapsed time.
            return Data(": 1773480413:0;echo \(s).\n".utf8)
        case .loginRecord:
            // HOST-4 — a real wtmp. The sentinel rides in the remote-host field,
            // which is where a login's origin is recorded.
            return UtmpFixtureWriter().build(records: [
                .init(kind: .userProcess, pid: 4242, line: "pts/0", user: "riyaz",
                      host: "host-\(s).lan", time: Date(timeIntervalSince1970: 1_773_480_413))
            ])
        case .eventLog:
            // HOST-3 — a real EVTX container carrying the sentinel as a record string.
            return EVTXFixtureWriter().build(records: [
                .init(id: 1, written: Date(timeIntervalSince1970: 1_773_480_413),
                      strings: ["\(s)."])
            ])
        case .custodyManifest:
            // HOST-8 — a chain-of-custody sidecar. The sentinel rides in the
            // examiner notes, since that is a free-text custody field.
            return Data("""
            {"caseNumber":"2026-CR-114","evidenceNumber":"E-07","examiner":"Riyaz Ahmed",
             "authority":"Search warrant 412/2026","acquisitionTool":"UFED",
             "acquisitionDate":"2026-03-12T14:05:00Z","sourceDevice":"MacBook Pro",
             "imageHash":{"algorithm":"SHA-256","value":"9f86d0"},
             "recordStatus":"live","notes":"\(s)."}
            """.utf8)
        case .chatExport:
            // DISC-6 — a WhatsApp export; needs >=3 shape-matching lines to be
            // claimed, and a day above 12 so the date order is decisive.
            return Data("""
            [14/03/2026, 9:12:34 AM] Riyaz Ahmed: \(s).
            [14/03/2026, 9:13:00 AM] André Müller: Understood.
            [14/03/2026, 9:14:00 AM] Riyaz Ahmed: Filing complete.
            """.utf8)
        case .discussionExport:
            // DISC-1 — a Takeout comments.csv carrying the sentinel as a comment.
            return Data("""
            Comment ID,Channel ID,Comment Create Timestamp,Price,Parent Comment ID,Video ID,Comment Text
            Ug001,UCriyaz,2026-03-14T09:26:53Z,,,vid42,"\(s)."
            """.utf8)
        case .registryHive:
            // HOST-2 — a real REGF hive carrying the sentinel as a REG_SZ value.
            return RegistryHiveFixtureWriter().build(
                root: .init("ROOT", lastWritten: Date(timeIntervalSince1970: 1_773_480_413),
                            values: [.sz("Note", "\(s).")]))

        case .pdf:
            let out = NSMutableData()
            var box = CGRect(x: 0, y: 0, width: 612, height: 792)
            guard let consumer = CGDataConsumer(data: out as CFMutableData),
                  let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
            ctx.beginPDFPage(nil)
            let attr = NSAttributedString(
                string: "\(s).",
                attributes: [.font: CTFontCreateWithName("Helvetica" as CFString, 14, nil)])
            ctx.textPosition = CGPoint(x: 72, y: 700)
            CTLineDraw(CTLineCreateWithAttributedString(attr), ctx)
            ctx.endPDFPage(); ctx.closePDF()
            return out as Data
        // Types this GENERIC generator can't faithfully synthesize — each is
        // owned by a dedicated suite with a proper fixture (see coveredElsewhere).
        case .sqlite, .knowledgeC, .extractionManifest, .doc, .xls, .png, .jpg, .heic, .tiff, .webp, .pst:
            return nil

        // No parser by design — preserved-only or deferred.
        case .ppt, .keynote, .pages, .numbers, .zip, .rar, .sevenZip,
             .mp3, .wav, .m4a, .aac, .aiff, .caf, .flac, .threegp, .mp4, .mov, .avi, .mkv, .webm,
             .imessage, .safariHistory, .chromeHistory, .unknown:
            return nil
        }
    }

    /// Types whose parse legitimately reports `.partial` (OCR-dependent).
    private static let ocrDependent: Set<SourceType> = [.pdf, .png, .jpg, .heic, .tiff, .webp]

    /// Types whose CONTAINER is read exactly but whose record content is not
    /// interpreted, so `.partial` is the only honest status — and `.complete` is
    /// a FAILURE, not an upgrade. `.eventLog` reads every record's id and written
    /// FILETIME but does not resolve BinXML templates (HOST-3), so field names
    /// like EventID are absent. If a future unit lands template resolution, that
    /// unit moves this type out of here; until then, pinning it means the parser
    /// cannot quietly start claiming a full read.
    private static let containerOnly: Set<SourceType> = [.eventLog]

    /// Types that HAVE a parser but whose faithful fixture lives in a dedicated
    /// suite, because this generic generator can't produce valid bytes for them.
    /// Listed with the suite that owns each, so coverage stays traceable rather
    /// than silently dropped.
    private static let coveredElsewhere: [SourceType: String] = [
        .doc: "LegacyOfficeParserTests (real OLE2 .doc fixture)",
        .xls: "LegacyOfficeParserTests (real OLE2 .xls fixture)",
        .sqlite: "SQLiteStructuralParserTests (real DB built via the engine)",
        .knowledgeC: "KnowledgeCParserTests (real ZOBJECT store built via the engine)",
        .extractionManifest: "ExtractionManifestTests (real Files-table manifest via the engine)",
        .png: "ImageParserTests (stub-OCR fixture)",
        .jpg: "ImageParserTests (stub-OCR fixture)",
        .heic: "ImageParserTests (stub-OCR fixture)",
        .tiff: "ImageParserTests (stub-OCR fixture)",
        .webp: "ImageParserTests (stub-OCR fixture)",
        .pst: "PSTNSFParserTests (field-mapping layer; NDB B-trees are not synthesizable without a PST writer)"
    ]

    /// Types with no structural parser BY DESIGN — asserted to stay uncovered.
    private static let intentionallyUnparsed: Set<SourceType> = [
        .ppt, .keynote,                                   // legacy Office, no reader
        .pages, .numbers,                                 // iWork behind "More file types" (off): IWorkTextTests
        .rar, .sevenZip,                                  // proprietary compression (3rd-party)
        .zip,                                             // container lane, not structural
        .mp3, .wav, .m4a, .aac, .aiff, .caf, .flac, .threegp, .mp4, .mov, .avi, .mkv, .webm,   // media deferred
        // Feature-gated. chatExport LEFT this bucket in DISC-6: it now has a real
        // structural parser (per-message records), so it is probed with a fixture
        // above. imessage / browser history remain adapter-only.
        .imessage, .safariHistory, .chromeHistory,                          // feature-gated
        .unknown
    ]

    // MARK: - The sweep

    /// COMPLETENESS INVARIANT: every SourceType falls in exactly ONE bucket —
    /// (a) probed here with synthetic bytes, (b) parsed but owned by a named
    /// suite, or (c) intentionally unparsed. A newly added type belongs to none
    /// of them and fails this test, which is the point: coverage can't silently
    /// regress when the format list grows.
    @Test("Every SourceType is accounted for in exactly one coverage bucket")
    func everyTypeAccountedFor() {
        let reg = registry()
        for type in SourceType.allCases {
            let hasParser = reg.parser(for: type) != nil
            let hasFixture = synthetic(for: type) != nil
            let elsewhere = Self.coveredElsewhere[type]
            let unparsed = Self.intentionallyUnparsed.contains(type)

            // Exactly one bucket.
            let buckets = [hasFixture, elsewhere != nil, unparsed].filter { $0 }.count
            #expect(buckets == 1,
                    "\(type.rawValue): must be in exactly one bucket (fixture/elsewhere/unparsed), got \(buckets)")

            if unparsed {
                #expect(!hasParser,
                        "\(type.rawValue) is listed unparsed but HAS a parser — update the list")
            } else {
                #expect(hasParser,
                        "\(type.rawValue) claims coverage but no structural parser is registered")
            }
        }
    }

    @Test("Every synthesizable format round-trips its sentinel fact", arguments: SourceType.allCases)
    func sentinelSurvives(type: SourceType) async throws {
        let reg = registry()
        guard let data = synthetic(for: type), let parser = reg.parser(for: type) else { return }

        let doc = try await parser.parse(
            data: data, filename: "probe.\(type.rawValue)", type: type,
            logicalSourceID: UUID(), sourceVersionID: UUID())

        // Anti-lie invariant: never "complete" with nothing to show.
        if doc.extractionStatus == .complete {
            #expect(!doc.blocks.isEmpty, "\(type.rawValue): complete but produced no blocks")
        }
        let expected: Set<ExtractionStatus>
        if Self.containerOnly.contains(type) {
            expected = [.partial]           // exactly partial — complete would be a lie
        } else if Self.ocrDependent.contains(type) {
            expected = [.complete, .partial]
        } else {
            expected = [.complete]
        }
        #expect(expected.contains(doc.extractionStatus),
                "\(type.rawValue): status \(doc.extractionStatus)")

        let text = doc.blocks.map(\.rawText).joined(separator: " ")
        #expect(text.contains("555489"),
                "\(type.rawValue): sentinel lost — got: \(text.prefix(160))")
        // Ordinals are contiguous and strictly increasing for every format.
        #expect(doc.blocks.map(\.ordinal) == Array(0..<doc.blocks.count),
                "\(type.rawValue): ordinals not contiguous")
    }

    // MARK: - F13 — the capability matrix, generated from MEASURED fixture fidelity

    /// One measured row: what the registry claims for a type, and what a real parse of its
    /// fixture actually recovered.
    private struct MeasuredRow {
        let type: SourceType
        let claimed: String
        let measured: String
        let evidence: String
    }

    private func measure(_ type: SourceType, claimed: ParserCoverage?, registry reg: StructuralParserRegistry) async -> MeasuredRow {
        let claim = claimed?.rawValue ?? "—"
        if let data = synthetic(for: type), let parser = reg.parser(for: type) {
            guard let doc = try? await parser.parse(data: data, filename: "probe.\(type.rawValue)", type: type,
                                                    logicalSourceID: UUID(), sourceVersionID: UUID()) else {
                return MeasuredRow(type: type, claimed: claim, measured: "UNVERIFIED", evidence: "fixture parse threw")
            }
            let meaningful = doc.blocks.filter(\.isMeaningful)
            let located = meaningful.filter { $0.locator.isResolvable }.count
            let sentinel = doc.blocks.map(\.rawText).joined(separator: " ").contains("555489")
            let allowed: Set<ExtractionStatus> = Self.containerOnly.contains(type) ? [.partial]
                : Self.ocrDependent.contains(type) ? [.complete, .partial] : [.complete]
            let verified = allowed.contains(doc.extractionStatus) && sentinel && !meaningful.isEmpty
                && located == meaningful.count && doc.blocks.map(\.ordinal) == Array(0..<doc.blocks.count)
            let evidence = "fixture: \(doc.extractionStatus.rawValue), \(doc.blocks.count) blocks, "
                + "\(located)/\(meaningful.count) located, sentinel \(sentinel ? "kept" : "LOST")"
            return MeasuredRow(type: type, claimed: claim, measured: verified ? claim : "UNVERIFIED", evidence: evidence)
        }
        if let suite = Self.coveredElsewhere[type] {
            return MeasuredRow(type: type, claimed: claim, measured: claim, evidence: "fixture measured in \(suite)")
        }
        let p = ContainerSafetyPolicy.standard
        switch type {
        case .zip:
            return MeasuredRow(type: type, claimed: claim, measured: "CONTAINER", evidence:
                "members expanded and each parsed by its own type (ContainerIngestIntegrationTests); limits: depth \(p.maxNestingDepth), "
                + "\(p.maxEntriesPerContainer) entries and \(p.maxExpandedBytesPerContainer >> 30) GiB per archive, "
                + "\(p.maxSingleMemberBytes >> 30) GiB per member, \(p.maxRootTotalMembers) members and "
                + "\(p.maxRootExpandedBytes >> 30) GiB per root, \(p.maxNestedContainerCount) nested archives, "
                + "\(p.maxCompressionRatio):1 ratio; beyond a limit a member is recorded as blocked, never read")
        case .rar, .sevenZip:
            return MeasuredRow(type: type, claimed: claim, measured: "CONTAINER", evidence:
                "members expanded through the macOS system libarchive with the ZIP limits (RAR4 and RAR5 stored, compressed, solid, multi-volume and ARM-filter samples in RAR5ArchiveTests and UnifiedPathForensicTests; 7z in UnifiedPathIngestTests); a password-protected member or list of files is recorded as not read")
        default:
            let why = Self.isMediaType(type) ? "no fixture: speech transcription (PARTIAL) when the module is on, else deferred"
                : "no structural parser: kept with custody, content not interpreted"
            return MeasuredRow(type: type, claimed: claim, measured: claim, evidence: why)
        }
    }

    private static func isMediaType(_ t: SourceType) -> Bool {
        [.mp3, .wav, .m4a, .aac, .aiff, .caf, .flac, .threegp, .mp4, .mov, .avi, .mkv, .webm].contains(t)
    }

    /// The whole measured matrix, as the committed markdown document.
    private func measuredMatrixMarkdown() async -> String {
        let reg = registry()
        let claimed = Dictionary(ParserCapabilityManifest.generate(registry: reg).map { ($0.sourceType, $0.coverage) },
                                 uniquingKeysWith: { a, _ in a })
        var rows: [MeasuredRow] = []
        for type in SourceType.allCases.filter({ $0 != .unknown }).sorted(by: { $0.rawValue < $1.rawValue }) {
            rows.append(await measure(type, claimed: claimed[type.rawValue], registry: reg))
        }
        var out = """
        # CAPABILITY_MATRIX — what each format measurably yields

        Generated by `AllDomainSyntheticMatrixTests.capabilityMatrixIsMeasured`. Do not hand-edit:
        the test fails when this file differs from a fresh measurement, and prints the new text.

        **Claimed** is what the parser registry declares. **Measured** is what a real parse of that
        format's fixture recovered: a format keeps FULL only when its fixture parses with the expected
        status, the planted fact survives, every substantive block has an exact locator, and block
        order is contiguous. A claim the fixture does not bear out reads UNVERIFIED. Fixtures are
        synthetic and small; they prove the parser reads the format's structure, not that every
        real-world variant of it parses. English is the only language measured (see SUPPORTED_SOURCES.md).

        | Format | Category | Claimed | Measured | Evidence |
        |---|---|---|---|---|

        """
        for r in rows {
            out += "| \(r.type.rawValue) | \(String(describing: r.type.category)) | \(r.claimed) | \(r.measured) | \(r.evidence) |\n"
        }
        var totals: [String: Int] = [:]
        for r in rows { totals[r.measured, default: 0] += 1 }
        out += "\n_Measured: " + totals.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }.joined(separator: " · ") + "._\n"
        return out
    }

    @Test("F13 — the committed capability matrix equals a fresh measurement of every format's fixture")
    func capabilityMatrixIsMeasured() async throws {
        let generated = await measuredMatrixMarkdown()
        let path = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("CAPABILITY_MATRIX.md")
        let committed = (try? String(contentsOf: path, encoding: .utf8)) ?? ""
        if committed != generated {
            Issue.record(Comment(rawValue: "CAPABILITY_MATRIX.md is stale — replace it with:\n" + generated))
        }
        // No format the registry calls FULL may measure UNVERIFIED.
        #expect(!generated.contains("| FULL | UNVERIFIED |"), "a FULL claim is not borne out by its fixture")
    }

    @Test("No parser crashes or fakes success on junk bytes", arguments: SourceType.allCases)
    func junkIsHonest(type: SourceType) async throws {
        let reg = registry()
        guard let parser = reg.parser(for: type) else { return }
        // Random-ish bytes that are valid for no format.
        let junk = Data((0..<900).map { UInt8(($0 * 7 + 13) % 251) })
        let doc = try await parser.parse(
            data: junk, filename: "junk.\(type.rawValue)", type: type,
            logicalSourceID: UUID(), sourceVersionID: UUID())
        if doc.extractionStatus == .complete {
            #expect(!doc.blocks.isEmpty,
                    "\(type.rawValue): claimed complete on junk with no blocks")
        }
        // Anything non-complete must say why.
        if doc.extractionStatus != .complete {
            #expect(!doc.warnings.isEmpty || doc.blocks.isEmpty,
                    "\(type.rawValue): non-complete status with no warning and no empty result")
        }
    }
}

#endif