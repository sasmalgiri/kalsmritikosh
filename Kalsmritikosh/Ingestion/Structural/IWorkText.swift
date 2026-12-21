//
//  IWorkText.swift
//  Kalsmritikosh
//
//  Release list A2 (owner 2026-12-21: every claimed format proved with a real sample — Keynote, Pages, Numbers among
//  them). The text of an iWork 2013+ single-file document (.key, .pages, .numbers), read by OBJECT TYPE instead of by
//  guessing: each Index/*.iwa file is a run of Snappy chunks (IWAReader.payload) holding, one after another, a varint
//  length, an ArchiveInfo message (field 2: MessageInfo{field 1 type, field 3 length}) and the messages it describes.
//  The person's text lives in two kinds of object:
//    • TSWP.StorageArchive (type 2001), field 3 `text` — a Pages body, a Keynote slide's title and body, a text box, a
//      Numbers sheet's text box; paragraphs separated by U+2029 / newlines, U+FFFC marking an attachment point;
//    • TST.TableDataList (type 6005), field 3 entries, each field 3 `string` — the text in table cells (Numbers, and
//      tables in Pages and Keynote).
//  Measured on real files made with Pages, Numbers and Keynote 2026 (KalsmritikoshTests/Fixtures/iWork): the earlier
//  schema-less scan returned the theme's and template's own words ("1st quarter", date formats, placeholder Latin) and
//  nothing from Pages or Numbers. Theme, template-slide, stylesheet, view-state and metadata files are not read, so a
//  template's placeholder text never becomes evidence. Not read: numbers, dates and formulas stored as cell values (only
//  text cells), charts, images, layout and slide order (slides come in their files' order).
//

import Foundation

nonisolated enum IWorkText {

    /// Object types holding a person's text.
    static let storageArchive: UInt64 = 2001
    static let tableDataList: UInt64 = 6005

    /// One section of text: the internal file it came from (e.g. "Slide-2651", "Document", "DataList-4") and its paragraphs.
    struct Section: Sendable, Equatable {
        let name: String
        let paragraphs: [String]
    }

    struct Reading: Sendable {
        var sections: [Section] = []
        /// Internal files that could not be decompressed or walked.
        var unreadableParts = 0
    }

    /// Internal files never read: they hold the theme, template slides, styles, view state and metadata — not the
    /// document's text.
    static func isContentFile(_ name: String) -> Bool {
        guard name.hasPrefix("Index/"), name.hasSuffix(".iwa") else { return false }
        let base = (name as NSString).lastPathComponent
        let skipped = ["TemplateSlide", "Theme", "DocumentStylesheet", "ViewState", "Metadata", "DocumentMetadata",
                       "AnnotationAuthorStorage", "CalculationEngine", "MasterSlide"]
        return !skipped.contains { base.hasPrefix($0) }
    }

    /// The document's text, file by file (content files in name order; a Keynote's slides by file name).
    static func read(zip: ZIPReader) throws -> Reading {
        let entries = try zip.entries().filter { isContentFile($0.name) }.sorted { $0.name < $1.name }
        var reading = Reading()
        var seen = Set<String>()
        for entry in entries {
            guard let raw = try? zip.extract(entry: entry), let payload = try? IWAReader.payload([UInt8](raw)) else {
                reading.unreadableParts += 1
                continue
            }
            var paragraphs: [String] = []
            for object in objects(payload) {
                for text in texts(of: object) {
                    for p in paragraphsOf(text) where seen.insert(p).inserted { paragraphs.append(p) }
                }
            }
            if !paragraphs.isEmpty {
                reading.sections.append(Section(name: ((entry.name as NSString).lastPathComponent as NSString).deletingPathExtension,
                                                paragraphs: paragraphs))
            }
        }
        return reading
    }

    /// The objects of one decompressed .iwa payload: (type, message bytes), in order. A damaged header ends the walk.
    static func objects(_ payload: [UInt8]) -> [(type: UInt64, bytes: ArraySlice<UInt8>)] {
        var out: [(type: UInt64, bytes: ArraySlice<UInt8>)] = []
        var i = 0
        while i < payload.count {
            guard let infoLength = varint(payload, &i), infoLength > 0, i + Int(infoLength) <= payload.count else { break }
            let info = payload[i..<(i + Int(infoLength))]
            i += Int(infoLength)
            for messageInfo in fields(info) where messageInfo.number == 2 {
                guard case .bytes(let mi) = messageInfo.value else { continue }
                var type: UInt64 = 0, length: UInt64 = 0
                for f in fields(mi) {
                    if f.number == 1, case .int(let v) = f.value { type = v }
                    if f.number == 3, case .int(let v) = f.value { length = v }
                }
                guard i + Int(length) <= payload.count else { return out }
                out.append((type, payload[i..<(i + Int(length))]))
                i += Int(length)
            }
        }
        return out
    }

    /// The text an object holds: a storage's `text` strings, a data list's entry strings; nothing for other objects.
    static func texts(of object: (type: UInt64, bytes: ArraySlice<UInt8>)) -> [String] {
        switch object.type {
        case storageArchive:
            return fields(object.bytes).compactMap { f -> String? in
                guard f.number == 3, case .bytes(let b) = f.value else { return nil }
                return String(bytes: b, encoding: .utf8)
            }
        case tableDataList:
            return fields(object.bytes).compactMap { f -> String? in
                guard f.number == 3, case .bytes(let entry) = f.value else { return nil }
                for g in fields(entry) where g.number == 3 {
                    if case .bytes(let s) = g.value { return String(bytes: s, encoding: .utf8) }
                }
                return nil
            }
        default:
            return []
        }
    }

    /// A storage's text as paragraphs: split at paragraph / line separators, attachment marks (U+FFFC) and control
    /// characters removed, blank paragraphs dropped.
    static func paragraphsOf(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: "\u{2029}\u{2028}\n\r"))
            .map { p in
                String(String.UnicodeScalarView(p.unicodeScalars.filter {
                    $0 != "\u{FFFC}" && !(CharacterSet.controlCharacters.contains($0) && $0 != "\t")
                })).trimmingCharacters(in: .whitespaces)
            }
            .filter { !$0.isEmpty }
    }

    // MARK: Protobuf (only what is needed: varints and length-delimited fields)

    enum Value { case int(UInt64), bytes(ArraySlice<UInt8>) }

    static func fields(_ bytes: ArraySlice<UInt8>) -> [(number: UInt64, value: Value)] {
        var out: [(number: UInt64, value: Value)] = []
        var i = bytes.startIndex
        let array = bytes
        while i < array.endIndex {
            guard let key = varint(array, &i), key > 0 else { break }
            let number = key >> 3
            switch key & 7 {
            case 0:
                guard let v = varint(array, &i) else { return out }
                out.append((number, .int(v)))
            case 1: i += 8
            case 5: i += 4
            case 2:
                guard let len = varint(array, &i), len <= UInt64(array.endIndex - i) else { return out }
                out.append((number, .bytes(array[i..<(i + Int(len))])))
                i += Int(len)
            default:
                return out
            }
            if i > array.endIndex { break }
        }
        return out
    }

    static func varint<C: Collection>(_ bytes: C, _ i: inout C.Index) -> UInt64? where C.Element == UInt8 {
        var result: UInt64 = 0, shift: UInt64 = 0
        while i < bytes.endIndex {
            let b = UInt64(bytes[i]); i = bytes.index(after: i)
            result |= (b & 0x7F) << shift
            if b & 0x80 == 0 { return result }
            shift += 7
            if shift > 63 { return nil }
        }
        return nil
    }
}
