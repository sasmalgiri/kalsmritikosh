//
//  XMLTextFidelityTests.swift
//  KalsmritikoshTests
//
//  F32 — XML/HTML text is kept exactly: CDATA text survives, a '>' inside a comment or
//  CDATA never leaks markup into evidence, numeric entities decode, a declared non-UTF-8
//  encoding is honoured, external entities are never fetched, and malformed input is
//  reported as partial instead of complete.
//

#if os(macOS)   // Mac-only in the test bundle: it uses Mac-only tests or APIs (the iOS simulator run skips it)
import Foundation
import Testing
@testable import Kalsmritikosh

@Suite("F32 — XML / HTML text fidelity")
struct XMLTextFidelityTests {

    private func parse(_ data: Data, _ type: SourceType) async throws -> ParsedDocument {
        try await StructuredTextStructuralParser().parse(
            data: data, filename: "f.\(type == .html ? "html" : "xml")", type: type,
            logicalSourceID: UUID(), sourceVersionID: UUID())
    }

    private func texts(_ doc: ParsedDocument) -> [String] { doc.blocks.map(\.rawText) }

    @Test("Plain text and CDATA text are both retained, with their element path")
    func cdataKept() async throws {
        let doc = try await parse(Data("<r><a>plain</a><b><![CDATA[x < y && z]]></b></r>".utf8), .xml)
        #expect(texts(doc) == ["plain", "x < y && z"])
        #expect(doc.blocks.last?.locator.sectionPath == ["r", "b"])
        #expect(doc.extractionStatus == .complete)
    }

    @Test("A '>' inside a comment or CDATA never leaks markup into the text")
    func noLeakFromAngleBrackets() async throws {
        for type in [SourceType.xml, .html] {
            let doc = try await parse(Data("<r><!-- a > b --><p>kept</p><q><![CDATA[1 > 0]]></q></r>".utf8), type)
            #expect(texts(doc) == ["kept", "1 > 0"], "\(type)")
        }
    }

    @Test("Named and numeric entities decode")
    func entitiesDecode() async throws {
        let doc = try await parse(Data("<r><a>caf&#233; &#x2014; &apos;q&apos; &amp; co</a></r>".utf8), .xml)
        #expect(texts(doc) == ["café — 'q' & co"])
    }

    @Test("A declared ISO-8859-1 encoding is honoured")
    func declaredEncoding() async throws {
        var bytes = Data("<?xml version=\"1.0\" encoding=\"ISO-8859-1\"?><r><a>".utf8)
        bytes.append(contentsOf: [0x63, 0x61, 0x66, 0xE9])            // "caf" + é in Latin-1
        bytes.append(contentsOf: Data("</a></r>".utf8))
        let doc = try await parse(bytes, .xml)
        #expect(texts(doc) == ["café"])
    }

    @Test("An external entity is never fetched or expanded")
    func externalEntityNotFetched() async throws {
        let xml = """
        <?xml version="1.0"?><!DOCTYPE r [<!ENTITY ext SYSTEM "file:///etc/hosts">]><r><a>before &ext; after</a></r>
        """
        let doc = try await parse(Data(xml.utf8), .xml)
        #expect(!texts(doc).joined().contains("localhost"))
    }

    @Test("Malformed XML keeps what it can but is reported partial, never complete")
    func malformedIsPartial() async throws {
        let doc = try await parse(Data("<r><a>kept</a><b>unclosed".utf8), .xml)
        #expect(texts(doc).contains("kept"))
        #expect(doc.extractionStatus == .partial)
        #expect(!doc.warnings.isEmpty)
    }

    // MARK: Attribute values (format coverage 2026-12-21)

    @Test("The corpus XML: attribute values are read — the names and the amount in <zahlung …/> are stored and found")
    func corpusAttributes() async throws {
        let data = try Data(contentsOf: FormatCorpus.folder.appendingPathComponent("DE-akte.xml"))
        let doc = try await parse(data, .xml)
        let all = texts(doc)
        #expect(all.contains("id: DE-5582"))
        #expect(all.contains("Überweisungsbeleg"))
        let payment = try #require(doc.blocks.first { $0.rawText.contains("Schröder") })
        #expect(payment.rawText == "an: Bäckerei Schröder GmbH · betrag: 4.750,00 € · datum: 03.02.2026 · von: Jürgen Müller")
        #expect(payment.locator.sectionPath == ["akte", "zahlung"])
        #expect(doc.extractionStatus == .complete)
        // The readable text (the document's content, what search indexes) holds them too.
        let content = TextLoader.readableMarkupText(decoded: String(decoding: data, as: UTF8.self), data: data, type: .xml)
        for key in ["DE-5582", "Überweisungsbeleg", "Schröder", "Jürgen Müller"] { #expect(content.contains(key), "\(key)") }
    }

    @Test("Attributes are bounded: namespace declarations left out, a long value cut, at most 64 per element; HTML attributes stay markup")
    func attributesBounded() async throws {
        let long = String(repeating: "x", count: 5_000)
        let many = (0..<100).map { "a\(String(format: "%03d", $0))=\"v\($0)\"" }.joined(separator: " ")
        let doc = try await parse(Data("<r xmlns=\"urn:x\" xmlns:p=\"urn:p\" note=\"\(long)\"><e \(many)/></r>".utf8), .xml)
        let lines = texts(doc)
        let note = try #require(lines.first { $0.hasPrefix("note: ") })
        #expect(note.count == "note: ".count + StructuredTextStructuralParser.maxAttributeValue + 1)
        #expect(!lines.joined().contains("urn:"))
        let e = try #require(lines.first { $0.hasPrefix("a000") })
        #expect(e.components(separatedBy: " · ").count == StructuredTextStructuralParser.maxAttributesPerElement)
        let html = try await parse(Data("<html><body><p class=\"c1\" title=\"t\">kept</p></body></html>".utf8), .html)
        #expect(texts(html) == ["kept"])
    }

    @Test("Malformed XML: the tolerant scanner keeps attribute values too, in document order")
    func malformedKeepsAttributes() async throws {
        let doc = try await parse(Data("<r><z von='Ana &amp; Co' an=\"B\"/><a>kept</a><unclosed>".utf8), .xml)
        #expect(doc.extractionStatus == .partial)
        #expect(texts(doc).contains("von: Ana & Co · an: B"))
        #expect(texts(doc).contains("kept"))
    }
}
#endif
