//
//  TextEncodingDecoderTests.swift
//  KalsmritikoshTests
//
//  Format coverage D9 (2026-12-21): text in a legacy encoding (Shift_JIS, Windows-1252, GB 18030, EUC-KR, UTF-16) was
//  decoded as lossy UTF-8 by the structural parsers and the CSV loader and reported "Read". The ONE shared decoder
//  (SyncCore/TextEncodingDecoder) is used by TextLoader, SpreadsheetLoader and the plain-text / CSV / structured-text
//  structural parsers; the encoding is recorded and a guessed decode is partial, never complete.
//

import Testing
import Foundation
@testable import Kalsmritikosh

struct TextEncodingDecoderTests {

    private static let corpus = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/FormatCorpus", isDirectory: true)

    private static func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: corpus.appendingPathComponent(name))
    }

    private static func encoding(_ e: CFStringEncodings) -> String.Encoding {
        String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(e.rawValue)))
    }

    // MARK: - The decoder

    @Test func certainEncodingsAreNotGuessed() throws {
        let utf8 = TextEncodingDecoder.decode(Data("Grüße, case DE-5582".utf8))
        #expect(utf8 == .init(text: "Grüße, case DE-5582", encoding: "utf-8", isGuessed: false, isLossy: false))

        let bom = TextEncodingDecoder.decode(Data([0xEF, 0xBB, 0xBF]) + Data("Aktenzeichen".utf8))
        #expect(bom.text == "Aktenzeichen")
        #expect(bom.encoding == "utf-8-bom")
        #expect(!bom.isGuessed)

        let utf16 = TextEncodingDecoder.decode(try Self.fixture("SA-note-utf16.txt"))
        #expect(utf16.encoding == "utf-16-le")
        #expect(!utf16.isGuessed)
        #expect(!utf16.text.hasPrefix("\u{FEFF}"))
        #expect(utf16.text.contains("SA-9241"))
    }

    @Test func utf16WithoutAMarkIsFoundByItsNULPattern() throws {
        let le = try #require("Case US-1001 paid on 4 March\n".data(using: .utf16LittleEndian))
        let be = try #require("Case US-1001 paid on 4 March\n".data(using: .utf16BigEndian))
        #expect(TextEncodingDecoder.decode(le).encoding == "utf-16-le")
        #expect(TextEncodingDecoder.decode(le).text.contains("US-1001"))
        #expect(TextEncodingDecoder.decode(be).encoding == "utf-16-be")
        #expect(TextEncodingDecoder.decode(be).isGuessed)
    }

    @Test func legacyEncodingsAreDetectedAndMarkedGuessed() throws {
        let sjis = TextEncodingDecoder.decode(try Self.fixture("JP-register-shiftjis.csv"))
        #expect(sjis.encoding == "shift_jis")
        #expect(sjis.isGuessed && !sjis.isLossy)
        #expect(sjis.text.contains("事件番号"))
        #expect(sjis.text.contains("佐藤花子"))

        let cp1252 = TextEncodingDecoder.decode(try Self.fixture("DE-buchung-cp1252.csv"))
        #expect(cp1252.encoding == "windows-1252")
        #expect(cp1252.text.contains("Empfänger"))
        #expect(cp1252.text.contains("€"))

        let gb = TextEncodingDecoder.decode(try #require("付款记录 李娜 支付 金额".data(using: Self.encoding(.GB_18030_2000))))
        #expect(gb.encoding == "gb18030")
        #expect(gb.text == "付款记录 李娜 支付 金额")

        let kr = TextEncodingDecoder.decode(try #require("사건 번호 김민수 지급".data(using: Self.encoding(.EUC_KR))))
        #expect(kr.encoding == "euc-kr")
        #expect(kr.text == "사건 번호 김민수 지급")
    }

    @Test func binaryIsNeverDecodedAsLatin1() throws {
        // A video's bytes contain NULs: no legacy text does, so the decoder does not pretend (lossy, reported).
        let video = TextEncodingDecoder.decode(try Self.fixture("US-clip.mp4"))
        #expect(video.encoding == "utf-8-lossy")
        #expect(video.isLossy && video.isGuessed)
    }

    // MARK: - The readers use it

    @Test func csvStructuralParserReadsShiftJISAndMarksItPartial() async throws {
        let doc = try await CSVStructuralParser().parse(
            data: try Self.fixture("JP-register-shiftjis.csv"), filename: "JP-register-shiftjis.csv", type: .csv,
            logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.reconstructedText.contains("佐藤花子"))
        #expect(!doc.reconstructedText.contains("\u{FFFD}"))
        #expect(doc.metadata["encoding"] == AnyCodable(.string("shift_jis")))
        #expect(doc.extractionStatus == .partial)
        #expect(doc.warnings.contains { $0.code == "text.encoding_guessed" })
    }

    @Test func csvStructuralParserUTF8StaysComplete() async throws {
        let doc = try await CSVStructuralParser().parse(
            data: Data("a,b\n1,2\n".utf8), filename: "x.csv", type: .csv,
            logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.extractionStatus == .complete)
        #expect(doc.warnings.isEmpty)
        #expect(doc.metadata["encoding"] == AnyCodable(.string("utf-8")))
    }

    @Test func plainTextStructuralParserReadsUTF16Blocks() async throws {
        let doc = try await PlainTextStructuralParser().parse(
            data: try Self.fixture("SA-note-utf16.txt"), filename: "SA-note-utf16.txt", type: .txt,
            logicalSourceID: UUID(), sourceVersionID: UUID())
        // Before D9 the blocks were lossy-UTF-8 garbage, so not even the ASCII case number was searchable.
        #expect(doc.reconstructedText.contains("SA-9241"))
        #expect(doc.reconstructedText.contains("إيصال"))
        #expect(doc.extractionStatus == .complete)   // a byte-order mark is certain
        #expect(doc.metadata["encoding"] == AnyCodable(.string("utf-16-le")))
    }

    @Test func plainTextStructuralParserGuessedLegacyIsPartial() async throws {
        let bytes = try #require("Zahlung für Müller über 500 €\n\nAktenzeichen DE-5582".data(using: .windowsCP1252))
        let doc = try await PlainTextStructuralParser().parse(
            data: bytes, filename: "note.txt", type: .txt, logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.reconstructedText.contains("Müller"))
        #expect(doc.reconstructedText.contains("€"))
        #expect(doc.extractionStatus == .partial)
        #expect(doc.metadata["encodingGuessed"] == AnyCodable(.bool(true)))
    }

    @Test func structuredTextLogDecodesLegacyText() async throws {
        let bytes = try #require("2026-03-05 Zahlung an Bäckerei Schröder\n".data(using: .windowsCP1252))
        let doc = try await StructuredTextStructuralParser().parse(
            data: bytes, filename: "server.log", type: .log, logicalSourceID: UUID(), sourceVersionID: UUID())
        #expect(doc.reconstructedText.contains("Bäckerei Schröder"))
        #expect(doc.extractionStatus == .partial)
    }

    @Test func spreadsheetLoaderCSVUsesTheSameDecoder() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("D9-\(UUID().uuidString).csv")
        try Self.fixture("DE-buchung-cp1252.csv").write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let ko = try await SpreadsheetLoader().ingest(fileAt: url, type: .csv)
        #expect(ko.content.contains("Empfänger"))
        #expect(ko.content.contains("€"))
        #expect(ko.metadata["encoding"] == AnyCodable(.string("windows-1252")))
        #expect(ko.metadata["extractionPartial"] == AnyCodable(.bool(true)))
    }

    @Test func textLoaderRecordsTheGuessedEncoding() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("D9-\(UUID().uuidString).txt")
        try Self.fixture("JP-register-shiftjis.csv").write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let ko = try await TextLoader().ingest(fileAt: url, type: .txt)
        #expect(ko.content.contains("佐藤花子"))
        #expect(ko.metadata["encoding"] == AnyCodable(.string("shift_jis")))
        #expect(ko.metadata["encodingGuessed"] == AnyCodable(.bool(true)))

        let plain = FileManager.default.temporaryDirectory.appendingPathComponent("D9-\(UUID().uuidString).txt")
        try Data("Plain UTF-8 note, case US-1001".utf8).write(to: plain)
        defer { try? FileManager.default.removeItem(at: plain) }
        let ko2 = try await TextLoader().ingest(fileAt: plain, type: .txt)
        #expect(ko2.metadata["encoding"] == AnyCodable(.string("utf-8")))
        #expect(ko2.metadata["encodingGuessed"] == nil)
    }
}
