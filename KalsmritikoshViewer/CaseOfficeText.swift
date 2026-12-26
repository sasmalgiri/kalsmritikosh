//
//  CaseOfficeText.swift
//  KalsmritikoshViewer
//
//  Format coverage D15 (2026-12-21) — an Excel workbook (.xlsx) and a PowerPoint deck (.pptx) read ON THIS DEVICE with the
//  same minimal ZIP reader as a Word file (`CaseZipMembers`) and Foundation's XMLParser (external entities never resolved);
//  nothing is sent anywhere and no third-party code is used.
//
//  - A workbook: each sheet in the workbook's order; the sheet's name is one row, then each sheet row with a value is one
//    row (its cells' values in column order, joined by a tab — shared strings, inline strings, a formula's cached value,
//    numbers as stored). Rows are numbered in reading order from 1 (the phone's case store holds page, time and row places).
//  - A deck: each slide in the deck's order (`ppt/presentation.xml`), each paragraph with text one row, numbered in
//    reading order from 1.
//  - Pictures placed on a sheet (through its drawing) or on a slide are listed where they sit (the row of the sheet's
//    name, or the slide's first row) and are NOT read: the part is then partly read with the reason, as for a Word file.
//    The Mac reads them (format coverage D11).
//

import Foundation

nonisolated enum CaseOfficeText {

    /// The reading of a workbook or deck, or nil when the bytes are neither (so other readers may try).
    static func read(_ data: Data) -> CaseReadResult? {
        guard data.starts(with: [0x50, 0x4B, 0x03, 0x04]) else { return nil }
        let zip = CaseZipMembers(data)
        guard let names = try? zip.names() else { return nil }
        if names.contains("xl/workbook.xml") { return workbook(zip, names: Set(names)) }
        if names.contains("ppt/presentation.xml") { return deck(zip, names: Set(names)) }
        return nil
    }

    // MARK: Workbook

    static func workbook(_ zip: CaseZipMembers, names: Set<String>) -> CaseReadResult {
        guard let workbookXML = try? zip.read("xl/workbook.xml") else { return .notRead("plainText", .failed) }
        let sheets = CaseXMLAttributes.collect(workbookXML, element: "sheet")
        let rels = relationships(zip, "xl/_rels/workbook.xml.rels", base: "xl")
        var shared: [String] = []
        if names.contains("xl/sharedStrings.xml"), let xml = try? zip.read("xl/sharedStrings.xml") {
            let walker = CaseSharedStrings()
            guard parse(xml, walker) else { return .notRead("plainText", .failed) }
            shared = walker.strings
        }
        var segments: [CaseReadSegment] = []
        var pictures: [CaseUnexaminedPicture] = []
        var row = 0
        var formulasWithoutValue = 0
        for sheet in sheets {
            guard let rid = sheet["r:id"], let path = rels[rid], let xml = try? zip.read(path) else { continue }
            let walker = CaseSheetRows(shared: shared)
            guard parse(xml, walker) else { return .notRead("plainText", .failed) }
            let images = sheetPictures(zip, sheetPath: path, names: names)
            guard !walker.rows.isEmpty || !images.isEmpty else { continue }
            row += 1
            let heading = row
            let name = (sheet["name"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            segments.append(CaseReadSegment(locator: .row, start: Double(row), end: Double(row), text: name.isEmpty ? path : name))
            for cells in walker.rows {
                row += 1
                segments.append(CaseReadSegment(locator: .row, start: Double(row), end: Double(row), text: cells.joined(separator: "\t")))
            }
            pictures += images.map { CaseUnexaminedPicture(paragraph: heading, target: $0) }
            formulasWithoutValue += walker.formulasWithoutValue
        }
        let r = result(segments, pictures)
        // 2026-12-22 (format corpus): formula results not saved in the file are said, never a silent "read".
        guard formulasWithoutValue > 0, r.status == .read, r.reason == nil else { return r }
        var said = CaseReadResult(method: r.method, status: .read, reason: .formulaResultsNotSaved, segments: r.segments)
        said.unexaminedPictures = r.unexaminedPictures
        said.unreadPages = r.unreadPages
        return said
    }

    /// The pictures a sheet's drawing places on it ("xl/media/image1.png").
    static func sheetPictures(_ zip: CaseZipMembers, sheetPath: String, names: Set<String>) -> [String] {
        let sheetRels = relationships(zip, relsPath(of: sheetPath), base: directory(of: sheetPath), type: "/drawing")
        var out: [String] = []
        for drawing in sheetRels.values.sorted() where names.contains(drawing) {
            out += relationships(zip, relsPath(of: drawing), base: directory(of: drawing), type: "/image").values.sorted()
        }
        return out
    }

    // MARK: Deck

    static func deck(_ zip: CaseZipMembers, names: Set<String>) -> CaseReadResult {
        guard let presentation = try? zip.read("ppt/presentation.xml") else { return .notRead("plainText", .failed) }
        let rels = relationships(zip, "ppt/_rels/presentation.xml.rels", base: "ppt")
        var slides = CaseXMLAttributes.collect(presentation, element: "sldId").compactMap { $0["r:id"].flatMap { rels[$0] } }
        if slides.isEmpty {
            // No slide list: the slide parts by their number.
            slides = names.filter { $0.hasPrefix("ppt/slides/slide") && $0.hasSuffix(".xml") }
                .sorted { (slideNumber($0) ?? 0) < (slideNumber($1) ?? 0) }
        }
        var segments: [CaseReadSegment] = []
        var pictures: [CaseUnexaminedPicture] = []
        var row = 0
        for path in slides {
            guard let xml = try? zip.read(path) else { continue }
            let walker = CaseSlideParagraphs()
            guard parse(xml, walker) else { return .notRead("plainText", .failed) }
            let first = row + 1
            for text in walker.paragraphs {
                row += 1
                segments.append(CaseReadSegment(locator: .row, start: Double(row), end: Double(row), text: text))
            }
            let images: [String: String] = walker.pictureIDs.isEmpty ? [:] : relationships(zip, relsPath(of: path), base: directory(of: path), type: "/image")
            for id in walker.pictureIDs {
                pictures.append(CaseUnexaminedPicture(paragraph: max(1, min(first, max(row, 1))), target: images[id]))
            }
        }
        return result(segments, pictures)
    }

    static func slideNumber(_ path: String) -> Int? {
        Int(path.dropFirst("ppt/slides/slide".count).dropLast(".xml".count))
    }

    // MARK: Shared

    /// The text read is case text; the part stays partly read while a picture in it is unexamined (as for a Word file).
    static func result(_ segments: [CaseReadSegment], _ pictures: [CaseUnexaminedPicture]) -> CaseReadResult {
        var r: CaseReadResult
        if segments.isEmpty {
            r = .notRead("plainText", pictures.isEmpty ? .noTextFound : .picturesNotRead)
        } else {
            r = CaseReadResult(method: "plainText", status: .read, reason: pictures.isEmpty ? nil : .picturesNotRead, segments: segments)
        }
        r.unexaminedPictures = pictures
        r.unreadPages = Array(Set(pictures.map(\.paragraph))).sorted()
        return r
    }

    static func parse(_ xml: Data, _ delegate: any XMLParserDelegate) -> Bool {
        let parser = XMLParser(data: xml)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        return parser.parse()
    }

    /// Relationship id → package path, from a `.rels` part (internal targets only), optionally only of one type suffix.
    static func relationships(_ zip: CaseZipMembers, _ relsPath: String, base: String, type: String? = nil) -> [String: String] {
        guard let xml = try? zip.read(relsPath) else { return [:] }
        var out: [String: String] = [:]
        for r in CaseXMLAttributes.collect(xml, element: "Relationship") where r["TargetMode"] != "External" {
            guard let id = r["Id"], let target = r["Target"] else { continue }
            if let type, !(r["Type"] ?? "").hasSuffix(type) { continue }
            out[id] = resolve(target, base: base)
        }
        return out
    }

    /// "worksheets/sheet1.xml" against "xl" → "xl/worksheets/sheet1.xml"; "../media/image1.png" against "xl/drawings" →
    /// "xl/media/image1.png"; an absolute "/xl/…" is taken from the package root.
    static func resolve(_ target: String, base: String) -> String {
        if target.hasPrefix("/") { return String(target.dropFirst()) }
        var parts = base.split(separator: "/").map(String.init)
        for piece in target.split(separator: "/") {
            if piece == ".." { if !parts.isEmpty { parts.removeLast() } } else if piece != "." { parts.append(String(piece)) }
        }
        return parts.joined(separator: "/")
    }

    static func directory(of path: String) -> String {
        path.split(separator: "/").dropLast().joined(separator: "/")
    }

    /// "xl/worksheets/sheet1.xml" → "xl/worksheets/_rels/sheet1.xml.rels".
    static func relsPath(of path: String) -> String {
        let dir = directory(of: path), file = path.split(separator: "/").last.map(String.init) ?? path
        return (dir.isEmpty ? "" : dir + "/") + "_rels/" + file + ".rels"
    }
}

/// The attributes of every element with a given local name.
private nonisolated final class CaseXMLAttributes: NSObject, XMLParserDelegate {
    private let element: String
    private(set) var found: [[String: String]] = []
    init(_ element: String) { self.element = element }

    static func collect(_ xml: Data, element: String) -> [[String: String]] {
        let walker = CaseXMLAttributes(element)
        _ = CaseOfficeText.parse(xml, walker)
        return walker.found
    }

    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String]) {
        if (e.split(separator: ":").last.map(String.init) ?? e) == element { found.append(a) }
    }
}

private nonisolated func localName(_ name: String) -> String { name.split(separator: ":").last.map(String.init) ?? name }

/// `xl/sharedStrings.xml`: each `si` is one string, its `t` runs joined (a phonetic reading `rPh` is left out).
private nonisolated final class CaseSharedStrings: NSObject, XMLParserDelegate {
    private(set) var strings: [String] = []
    private var current = ""
    private var capturing = false
    private var phonetic = 0

    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String]) {
        switch localName(e) {
        case "si": current = ""
        case "rPh": phonetic += 1
        case "t": capturing = phonetic == 0
        default: break
        }
    }

    func parser(_ p: XMLParser, foundCharacters s: String) { if capturing { current.append(s) } }

    func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName q: String?) {
        switch localName(e) {
        case "t": capturing = false
        case "rPh": phonetic = max(0, phonetic - 1)
        case "si": strings.append(current)
        default: break
        }
    }
}

/// A worksheet: each `row` with a value is one list of cell values (column order as written): a shared string (`t="s"`),
/// an inline string (`t="inlineStr"`), a formula's cached string (`t="str"`), a boolean, an error or a number as stored.
private nonisolated final class CaseSheetRows: NSObject, XMLParserDelegate {
    private let shared: [String]
    private(set) var rows: [[String]] = []
    private var cells: [String] = []
    private var type = ""
    private var value = ""
    private var capturing = false
    private var inCell = false
    private var hasFormula = false
    /// Formula cells with no saved result (no `<v>`, or an empty one).
    private(set) var formulasWithoutValue = 0

    init(shared: [String]) { self.shared = shared }

    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String]) {
        switch localName(e) {
        case "row": cells = []
        case "c": inCell = true; type = a["t"] ?? ""; value = ""; hasFormula = false
        case "f": if inCell { hasFormula = true }
        case "v": capturing = inCell
        case "t": capturing = inCell && type == "inlineStr"
        default: break
        }
    }

    func parser(_ p: XMLParser, foundCharacters s: String) { if capturing { value.append(s) } }

    func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName q: String?) {
        switch localName(e) {
        case "v", "t": capturing = false
        case "c":
            inCell = false
            var text = value
            if type == "s" { text = Int(value.trimmingCharacters(in: .whitespaces)).flatMap { shared.indices.contains($0) ? shared[$0] : nil } ?? "" }
            if type == "b" { text = value == "1" ? "TRUE" : (value == "0" ? "FALSE" : value) }
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { cells.append(t) } else if hasFormula { formulasWithoutValue += 1 }
        case "row":
            if !cells.isEmpty { rows.append(cells) }
            cells = []
        default: break
        }
    }
}

/// A slide: each `a:p` with text is one paragraph (its `a:t` runs joined, a line break kept); each `p:pic` picture's
/// `a:blip r:embed` is listed.
private nonisolated final class CaseSlideParagraphs: NSObject, XMLParserDelegate {
    private(set) var paragraphs: [String] = []
    private(set) var pictureIDs: [String] = []
    private var current = ""
    private var depth = 0
    private var capturing = false

    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String]) {
        switch localName(e) {
        case "p" where e.hasPrefix("a:") || namespaceURI?.hasSuffix("drawingml/2006/main") == true:
            if depth == 0 { current = "" }
            depth += 1
        case "t": capturing = depth > 0
        case "br": if depth > 0 { current.append("\n") }
        case "blip": if let rid = a["r:embed"] { pictureIDs.append(rid) }
        default: break
        }
    }

    func parser(_ p: XMLParser, foundCharacters s: String) { if capturing { current.append(s) } }

    func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName q: String?) {
        switch localName(e) {
        case "t": capturing = false
        case "p" where e.hasPrefix("a:") || namespaceURI?.hasSuffix("drawingml/2006/main") == true:
            depth = max(0, depth - 1)
            if depth == 0 {
                let text = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { paragraphs.append(text) }
                current = ""
            }
        default: break
        }
    }
}
