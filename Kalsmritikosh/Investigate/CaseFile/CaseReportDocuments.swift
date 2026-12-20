//
//  CaseReportDocuments.swift
//  Kalsmritikosh
//
//  Ease fixes B (AI-off assessment 2026-11-15, friction point 4) — the case file report as PDF and as Word (.docx), next
//  to the Markdown file. Both are drawn from the SAME protected text the output door froze, revalidated and scrubbed
//  (CaseOutputService.prepare), so they carry exactly what the Markdown carries: the DRAFT or approval line with the case
//  revision, every section including "What the app could read" and the limitations, citations as "document, p. 4", and
//  the identifiers' appendix.
//
//  Built-in frameworks only, no dependency:
//  • PDF — Core Text laid out on Letter or A4 pages with a running title and Page N of M, through a Core Graphics PDF context. No links, no
//    annotations, no forms, no script: the page holds text only.
//  • Word — Office Open XML (.docx) written with the app's ZipWriter: [Content_Types].xml, the package relationships,
//    word/document.xml and its (empty) relationships, plus docProps/core.xml. Chosen over .rtf because .docx is what courts,
//    HR teams and insurers ask for, and the app already writes valid OOXML (Data Lab). No macros (a plain .document
//    content type, never .macroEnabled), no external relationships, no fields except the footer's page numbers, no embedded objects.
//
//  The read-back (`pdfText`, `docxText`, `activeContent`) is what the output door uses to reconcile a written file with
//  its manifest before it is recorded as an export.
//

import CoreGraphics
import CoreText
import Foundation
import PDFKit
import os

/// The binary formats of the case file report.
public nonisolated enum CaseReportDocumentFormat: String, Sendable, CaseIterable {
    case pdf, docx
    public var fileExtension: String { rawValue }
    public var label: String { self == .pdf ? "PDF" : "Word" }
}

/// Love programme L3 (owner 2026-12-06) — the paper a report is laid out on: Letter where it is the norm (the United
/// States, Canada and a few others), A4 everywhere else (India included).
public nonisolated enum CaseReportPaper: String, Sendable, CaseIterable {
    case letter, a4
    /// Points (1/72 inch).
    public var size: CGSize { self == .letter ? CGSize(width: 612, height: 792) : CGSize(width: 595.28, height: 841.89) }
    /// Twentieths of a point (Word).
    var twips: (w: Int, h: Int) { self == .letter ? (12240, 15840) : (11906, 16838) }
    /// The paper of a country: the one shared list (CaseConventions.letterPaperCountries, also read by the phone).
    public static func forRegion(_ code: String?) -> CaseReportPaper {
        CaseConventions.paper(country: code) == .letter ? .letter : .a4
    }
    // CS5 §7 — there is no "current" paper: the Mac's region never chooses it. The paper is resolved from the deliverable and
    // the case (CaseIssuanceDefaults) and passed into the renderers as a frozen value.
}

public nonisolated enum CaseReportDocumentRenderer {

    // MARK: The text, as blocks

    enum Block: Equatable {
        case heading(Int, String)
        case bullet(Int, String)
        case quote(String)
        case paragraph(String)
        case rule
        /// A Markdown table (love programme L3): the first row is the header; the separator row is dropped.
        case table([[String]])
        /// Follow-up 3 (form standards §C) — the start (true) or end (false) of a block kept whole on one page (a signature
        /// block, the issue details). Drawn as nothing.
        case keep(Bool)
    }

    /// The layout marks of a block kept together, one line each (an HTML comment: Markdown readers show nothing).
    public static let keepStart = "<!-- keep-together -->"
    public static let keepEnd = "<!-- /keep-together -->"

    /// `text` marked to be kept whole on one page in the PDF and in Word.
    public static func keptTogether(_ text: String) -> String {
        "\n" + keepStart + "\n" + text + (text.hasSuffix("\n") ? "" : "\n") + keepEnd + "\n"
    }

    /// The text without its layout marks (what a Markdown file carries).
    public static func stripLayoutMarks(_ text: String) -> String {
        guard text.contains(keepStart) || text.contains(keepEnd) else { return text }
        return text.components(separatedBy: "\n").filter { l in
            let t = l.trimmingCharacters(in: .whitespaces)
            return t != keepStart && t != keepEnd
        }.joined(separator: "\n")
    }

    /// The cells of a Markdown table row ("| a | b |" → ["a", "b"]). An escaped bar ("\|", written by
    /// `CaseFileDocuments.tableCell` for a quotation holding one) stays inside its cell as "|".
    static func cells(_ row: String) -> [String] {
        var t = row.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("|") { t.removeFirst() }
        if t.hasSuffix("|"), !t.hasSuffix("\\|") { t.removeLast() }
        var out: [String] = []
        var current = ""
        var escaped = false
        for ch in t {
            if escaped {
                // Only "\|" is an escape; any other backslash is kept as written.
                if ch != "|" { current.append("\\") }
                if ch == "\\" { continue }
                current.append(ch)
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else if ch == "|" {
                out.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(ch)
            }
        }
        if escaped { current.append("\\") }
        out.append(current.trimmingCharacters(in: .whitespaces))
        return out
    }

    /// A table's separator row ("|---|:--:|").
    static func isSeparator(_ row: String) -> Bool {
        let t = row.trimmingCharacters(in: .whitespaces)
        return t.hasPrefix("|") && t.contains("-") && t.allSatisfy { "|-: ".contains($0) }
    }

    /// The report's Markdown as blocks: headings, bullets (by indent), quoted lines, paragraphs and rules.
    static func blocks(_ text: String) -> [Block] {
        var out: [Block] = []
        for raw in text.components(separatedBy: "\n") {
            let line = raw.replacingOccurrences(of: "\t", with: "    ")
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if trimmed == "---" { out.append(.rule); continue }
            if trimmed == keepStart { out.append(.keep(true)); continue }
            if trimmed == keepEnd { out.append(.keep(false)); continue }
            if trimmed.hasPrefix("#") {
                let level = trimmed.prefix { $0 == "#" }.count
                out.append(.heading(min(level, 3), trimmed.dropFirst(level).trimmingCharacters(in: .whitespaces)))
                continue
            }
            if trimmed.hasPrefix("|") {
                if isSeparator(trimmed) { continue }
                if case .table(var rows)? = out.last { rows.append(cells(trimmed)); out[out.count - 1] = .table(rows) }
                else { out.append(.table([cells(trimmed)])) }
                continue
            }
            if trimmed.hasPrefix("> ") { out.append(.quote(String(trimmed.dropFirst(2)))); continue }
            if trimmed.hasPrefix("- ") {
                let indent = line.prefix { $0 == " " }.count
                out.append(.bullet(min(indent / 2, 3), String(trimmed.dropFirst(2))))
                continue
            }
            out.append(.paragraph(trimmed))
        }
        return out
    }

    /// Runs of a line: (text, bold, italic). "**x**" is bold; a line wrapped in "_…_" is italic; "`x`" loses its marks.
    static func runs(_ s: String) -> [(text: String, bold: Bool, italic: Bool)] {
        var line = s.replacingOccurrences(of: "`", with: "")
        var italic = false
        if line.count > 2, line.hasPrefix("_"), line.hasSuffix("_") { italic = true; line = String(line.dropFirst().dropLast()) }
        var out: [(String, Bool, Bool)] = []
        for (i, part) in line.components(separatedBy: "**").enumerated() where !part.isEmpty {
            out.append((part, i % 2 == 1, italic))
        }
        return out.isEmpty ? [("", false, italic)] : out
    }

    /// The plain text of the document as a reader sees it (what the read-back compares).
    static func plainLine(_ b: Block) -> String {
        switch b {
        case .heading(_, let t), .quote(let t), .paragraph(let t): return runs(t).map(\.text).joined()
        case .bullet(_, let t): return "• " + runs(t).map(\.text).joined()
        case .rule: return "—"
        case .table(let rows): return rows.map { $0.joined(separator: "  ") }.joined(separator: "\n")
        case .keep: return ""
        }
    }

    /// The document title: the report's first heading (already protected), else "Case file report".
    static func title(_ text: String) -> String {
        for b in blocks(text) { if case .heading(_, let t) = b { return t } }
        return "Case file report"
    }

    // MARK: PDF (Core Text)

    static func font(_ size: CGFloat, bold: Bool, italic: Bool) -> CTFont {
        let base = CTFontCreateUIFontForLanguage(bold ? .emphasizedSystem : .system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        guard italic else { return base }
        return CTFontCreateCopyWithSymbolicTraits(base, size, nil, .traitItalic, .traitItalic) ?? base
    }

    static func paragraphStyle(indent: CGFloat, spacingAfter: CGFloat, hanging: CGFloat = 0, spacingBefore: CGFloat = 0) -> CTParagraphStyle {
        // `hanging`: a bullet's wrapped lines start under its text, not under the bullet.
        var first = indent, head = indent + hanging, after = spacingAfter, before = spacingBefore
        return withUnsafePointer(to: &first) { f in
            withUnsafePointer(to: &head) { h in
                withUnsafePointer(to: &after) { a in
                    withUnsafePointer(to: &before) { b in
                        let size = MemoryLayout<CGFloat>.size
                        let settings = [CTParagraphStyleSetting(spec: .firstLineHeadIndent, valueSize: size, value: f),
                                        CTParagraphStyleSetting(spec: .headIndent, valueSize: size, value: h),
                                        CTParagraphStyleSetting(spec: .paragraphSpacing, valueSize: size, value: a),
                                        CTParagraphStyleSetting(spec: .paragraphSpacingBefore, valueSize: size, value: b)]
                        return CTParagraphStyleCreate(settings, settings.count)
                    }
                }
            }
        }
    }

    static func attributed(_ text: String) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let fontKey = NSAttributedString.Key(kCTFontAttributeName as String)
        let colorKey = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
        let styleKey = NSAttributedString.Key(kCTParagraphStyleAttributeName as String)
        let black = CGColor(red: 0, green: 0, blue: 0, alpha: 1), grey = CGColor(red: 0.3, green: 0.3, blue: 0.3, alpha: 1)
        func add(_ s: String, size: CGFloat, bold: Bool = false, italic: Bool = false, indent: CGFloat = 0, after: CGFloat = 4, color: CGColor? = nil,
                 hanging: CGFloat = 0, before: CGFloat = 0, band: ReportTheme.Band? = nil) {
            let style = paragraphStyle(indent: indent, spacingAfter: after, hanging: hanging, spacingBefore: before)
            let from = out.length
            for r in runs(s) {
                out.append(NSAttributedString(string: r.text, attributes: [fontKey: font(size, bold: bold || r.bold, italic: italic || r.italic),
                                                                           colorKey: color ?? black, styleKey: style]))
            }
            out.append(NSAttributedString(string: "\n", attributes: [fontKey: font(size, bold: false, italic: false), styleKey: style]))
            // Report theme (owner 2026-12-20) — the paragraph is drawn on a blue band (ReportTheme.drawBands).
            if let band { out.addAttribute(ReportTheme.bandKey, value: band.rawValue, range: NSRange(location: from, length: out.length - from)) }
        }
        var group = 0, groupStart: Int?
        for b in blocks(text) {
            switch b {
            case .keep(let starts):
                // Follow-up 3 — everything between the marks carries one group number; the paginator keeps it on one page.
                if starts { group += 1; groupStart = out.length; continue }
                if let from = groupStart, out.length > from {
                    out.addAttribute(keepKey, value: group, range: NSRange(location: from, length: out.length - from))
                }
                groupStart = nil
            case .heading(let level, let t):
                let from = out.length
                // Report theme (owner 2026-12-20) — the title (level 1, 18 pt bold) white on a blue band; other headings blue.
                if level == 1 {
                    add(t, size: 18, bold: true, after: 10, color: ReportTheme.onPrimary.cgColor, before: 8, band: .title)
                } else {
                    add(t, size: level == 2 ? 14 : 12, bold: true, after: 6, color: (level == 2 ? ReportTheme.primary : ReportTheme.secondary).cgColor)   // app theme: level 3 ocean
                }
                // Form standards §C — a heading is kept with what follows it (never left alone at the foot of a page).
                out.addAttribute(headingKey, value: true, range: NSRange(location: from, length: out.length - from))
            case .bullet(let level, let t): add("• " + t, size: 10.5, indent: CGFloat(12 + level * 14), hanging: 8)
            case .quote(let t): add(t, size: 10.5, bold: true, after: 6, color: grey)
            case .paragraph(let t): add(t, size: 10.5)
            case .rule: add("—", size: 10.5, color: grey)
            case .table(let rows): addTable(rows, to: out, width: tableWidth)
            }
        }
        return out
    }

    /// Form standards §C — layout marks read by the paginator: a heading paragraph, and a table body row carrying its
    /// header row (drawn again at the top of a continuation page).
    static let headingKey = NSAttributedString.Key("kalsmritikosh.heading")
    static let tableHeaderKey = NSAttributedString.Key("kalsmritikosh.tableHeader")
    /// Follow-up 3 — a block kept whole on one page (its group number).
    static let keepKey = NSAttributedString.Key("kalsmritikosh.keepTogether")

    /// The width a PDF table may use: the text column (page width less the two 54-point margins), A4 being the narrower.
    static let tableWidth: CGFloat = CaseReportPaper.a4.size.width - 108

    /// A table in the PDF. When every cell fits its column, the rows are drawn as aligned columns (header bold); when a
    /// cell would not fit, each row becomes one line of "Header: value" pairs — nothing is ever cut short.
    static func addTable(_ rows: [[String]], to out: NSMutableAttributedString, width: CGFloat) {
        guard let header = rows.first else { return }
        let fontKey = NSAttributedString.Key(kCTFontAttributeName as String)
        let styleKey = NSAttributedString.Key(kCTParagraphStyleAttributeName as String)
        let size: CGFloat = 9.5, gap: CGFloat = 10
        func measure(_ s: String, bold: Bool) -> CGFloat {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [fontKey: font(size, bold: bold, italic: false)]))
            return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        }
        let columns = rows.map(\.count).max() ?? 0
        var widths = [CGFloat](repeating: 0, count: columns)
        for (r, row) in rows.enumerated() { for (c, cell) in row.enumerated() { widths[c] = max(widths[c], measure(cell, bold: r == 0)) } }
        let needed = widths.reduce(0, +) + gap * CGFloat(max(columns - 1, 0))
        if needed <= width {
            var stops: [CTTextTab] = [], x: CGFloat = 0
            for w in widths.dropLast() { x += w + gap; stops.append(CTTextTabCreate(.left, Double(x), nil)) }
            var spacing: CGFloat = 2
            var array = stops as CFArray
            let style: CTParagraphStyle = withUnsafePointer(to: &array) { a in
                withUnsafePointer(to: &spacing) { sp in
                    let settings = [CTParagraphStyleSetting(spec: .tabStops, valueSize: MemoryLayout<CFArray>.size, value: a),
                                    CTParagraphStyleSetting(spec: .paragraphSpacing, valueSize: MemoryLayout<CGFloat>.size, value: sp)]
                    return CTParagraphStyleCreate(settings, settings.count)
                }
            }
            // Report theme (owner 2026-12-20) — the header row white on a dark-blue band (#2F56C0: small text on blue),
            // alternate body rows on the light blue tint.
            let colorKey = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
            let white = ReportTheme.onPrimary.cgColor
            let headerLine = NSAttributedString(string: header.joined(separator: "\t"),
                                                attributes: [fontKey: font(size, bold: true, italic: false), styleKey: style, colorKey: white])
            for (r, row) in rows.enumerated() {
                var attrs: [NSAttributedString.Key: Any] = [fontKey: font(size, bold: r == 0, italic: false), styleKey: style]
                if r > 0 { attrs[tableHeaderKey] = headerLine }
                if r == 0 { attrs[colorKey] = white; attrs[ReportTheme.bandKey] = ReportTheme.Band.header.rawValue }
                else if r % 2 == 0 { attrs[ReportTheme.bandKey] = ReportTheme.Band.zebra.rawValue }
                out.append(NSAttributedString(string: row.joined(separator: "\t") + "\n", attributes: attrs))
            }
        } else {
            let style = paragraphStyle(indent: 12, spacingAfter: 3, hanging: 8)
            for row in rows.dropFirst() {
                let pairs = row.enumerated().map { c, v in (c < header.count ? header[c] + ": " : "") + v }
                out.append(NSAttributedString(string: "• " + pairs.joined(separator: " · ") + "\n",
                                              attributes: [fontKey: font(size, bold: false, italic: false), styleKey: style]))
            }
        }
        out.append(NSAttributedString(string: "\n", attributes: [fontKey: font(4, bold: false, italic: false)]))
    }

    /// The report as a PDF on the frozen paper (CS5: no default — every issuance passes it), 54-point margins; from the second page the report's
    /// title at the head of the page; "Page N of M" at the foot of every page (love programme L3). nil when nothing could
    /// be drawn.
    public static func pdf(_ text: String, paper: CaseReportPaper) -> Data? {
        let body = attributed(text)
        guard body.length > 0 else { return nil }
        var media = CGRect(origin: .zero, size: paper.size)
        let out = NSMutableData()
        // ALCOA ALC-20 — an archival PDF: fonts embedded, sRGB output intent, XMP metadata (PDF/A-2b not claimed).
        guard let ctx = ArchivalPDF.context(into: out, mediaBox: &media, title: title(text), author: InvestigatorProfile.name) else { return nil }
        let fs = CTFramesetterCreateWithAttributedString(body)
        let pages = paginate(body, framesetter: fs, media: media)
        let fontKey = NSAttributedString.Key(kCTFontAttributeName as String)
        let colorKey = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
        let grey = CGColor(red: 0.4, green: 0.4, blue: 0.4, alpha: 1)
        func small(_ s: String) -> CTLine {
            CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [fontKey: font(8.5, bold: false, italic: false), colorKey: grey]))
        }
        let head = String(title(text).prefix(90))
        // Report theme (owner 2026-12-20) — bands reach 6 points past the text column on each side.
        let bandLeft: CGFloat = 48, bandRight = media.width - 48
        for (i, page) in pages.enumerated() {
            ctx.beginPDFPage(nil)
            let frame = CTFramesetterCreateFrame(fs, page.range, page.path, nil)
            ReportTheme.drawBands(frame, text: body, left: bandLeft, right: bandRight, in: ctx)
            CTFrameDraw(frame, ctx)
            if let header = page.repeatedHeader {
                let line = CTLineCreateWithAttributedString(header)
                ReportTheme.drawBand(.header, line: line, baseline: media.height - 54 - 10, left: bandLeft, right: bandRight, in: ctx)
                ctx.textPosition = CGPoint(x: 54, y: media.height - 54 - 10)
                CTLineDraw(line, ctx)
            }
            if i > 0 {
                // The running header: the title in white on a dark-blue band (small text on blue).
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: head, attributes: [fontKey: font(8.5, bold: true, italic: false),
                                                                                                          colorKey: ReportTheme.onPrimary.cgColor]))
                ReportTheme.drawBand(.header, line: line, baseline: media.height - 36, left: bandLeft, right: bandRight, in: ctx)
                ctx.textPosition = CGPoint(x: 54, y: media.height - 36)
                CTLineDraw(line, ctx)
            }
            let foot = small(String(format: CaseContextText.text("report.footer.pageOf", "Page %1$lld of %2$lld"), i + 1, pages.count))
            let width = CTLineGetTypographicBounds(foot, nil, nil, nil)
            ctx.textPosition = CGPoint(x: media.width - 54 - CGFloat(width), y: 40)
            CTLineDraw(foot, ctx)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return out as Data
    }

    /// One PDF page: the text range it shows, the frame it is laid out in, and the table header repeated at its top.
    struct PDFPage {
        let range: CFRange
        let path: CGPath
        let repeatedHeader: NSAttributedString?
    }

    /// Form standards §C — where each page starts. A page that begins inside a table repeats the table's header row at
    /// its top (the frame starts below it); a heading that would be the last thing on a page moves to the next page with
    /// the text it introduces.
    static func paginate(_ body: NSAttributedString, framesetter fs: CTFramesetter, media: CGRect) -> [PDFPage] {
        let full = CGRect(x: 54, y: 72, width: media.width - 108, height: media.height - 126)
        let text = body.string as NSString
        var pages: [PDFPage] = []
        var start = 0
        while start < body.length && pages.count < 5_000 {
            let header = body.attribute(tableHeaderKey, at: start, effectiveRange: nil) as? NSAttributedString
            var rect = full
            if header != nil { rect.size.height -= 16 }
            let path = CGPath(rect: rect, transform: nil)
            let frame = CTFramesetterCreateFrame(fs, CFRange(location: start, length: 0), path, nil)
            var length = CTFrameGetVisibleStringRange(frame).length
            if length <= 0 { break }
            length = keptLength(body, text: text, start: start, length: length)
            pages.append(PDFPage(range: CFRange(location: start, length: length), path: path, repeatedHeader: header))
            start += length
        }
        return pages
    }

    /// The length of a page that would show `length` characters from `start`: a block kept together that the page break
    /// would split moves whole to the next page (unless it starts the page: a block longer than a page must split), then
    /// a heading left as the last paragraph moves too.
    static func keptLength(_ body: NSAttributedString, text: NSString, start: Int, length shown: Int) -> Int {
        var length = shown
        guard start + length < body.length else { return length }
        let end = start + length
        var group = NSRange(location: 0, length: 0)
        let all = NSRange(location: 0, length: body.length)
        if let g = body.attribute(keepKey, at: end - 1, longestEffectiveRange: &group, in: all) as? Int,
           (body.attribute(keepKey, at: end, effectiveRange: nil) as? Int) == g, group.location > start {
            length = group.location - start
        }
        // The last paragraph on the page: a heading moves to the next page.
        let last = text.paragraphRange(for: NSRange(location: start + length - 1, length: 0))
        if last.location > start, body.attribute(headingKey, at: last.location, effectiveRange: nil) != nil {
            length = last.location - start
        }
        return length
    }

    // MARK: Word (Office Open XML)

    static func xml(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for u in s.unicodeScalars {
            switch u {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            default:
                let v = u.value
                // Characters XML 1.0 cannot carry are dropped.
                if v == 0x9 || v == 0xA || v == 0xD || (v >= 0x20 && v != 0xFFFE && v != 0xFFFF) { out.unicodeScalars.append(u) }
            }
        }
        return out
    }

    static func paragraphXML(_ s: String, size: Int, bold: Bool = false, italic: Bool = false, indentTwips: Int = 0, afterTwips: Int = 80,
                             color: String? = nil, keepNext: Bool = false, keepLines: Bool = false) -> String {
        var p = "<w:p><w:pPr>" + (keepNext ? "<w:keepNext/>" : "") + (keepLines ? "<w:keepLines/>" : "") + "<w:spacing w:after=\"\(afterTwips)\"/>"
        if indentTwips > 0 { p += "<w:ind w:left=\"\(indentTwips)\" w:hanging=\"220\"/>" }
        p += "</w:pPr>"
        for r in runs(s) {
            // Schema order inside w:rPr: b, i, color, sz.
            var props = (color.map { "<w:color w:val=\"\($0)\"/>" } ?? "") + "<w:sz w:val=\"\(size)\"/>"
            if italic || r.italic { props = "<w:i/>" + props }
            if bold || r.bold { props = "<w:b/>" + props }
            p += "<w:r><w:rPr>\(props)</w:rPr><w:t xml:space=\"preserve\">\(xml(r.text))</w:t></w:r>"
        }
        return p + "</w:p>"
    }

    /// Report theme (owner 2026-12-20) — a band: `content` (paragraphs) in a one-cell, full-width table shaded `fill`, then a
    /// small spacer paragraph. A shaded table cell shows in Word, Pages, LibreOffice and Quick Look alike (Quick Look drops
    /// paragraph shading, which would leave white text on white paper).
    static func bandXML(_ content: String, fill: String) -> String {
        let none = "w:val=\"nil\""
        return "<w:tbl><w:tblPr><w:tblW w:w=\"5000\" w:type=\"pct\"/><w:tblBorders><w:top \(none)/><w:left \(none)/><w:bottom \(none)/><w:right \(none)/><w:insideH \(none)/><w:insideV \(none)/></w:tblBorders><w:tblCellMar><w:top w:w=\"100\" w:type=\"dxa\"/><w:left w:w=\"160\" w:type=\"dxa\"/><w:bottom w:w=\"100\" w:type=\"dxa\"/><w:right w:w=\"160\" w:type=\"dxa\"/></w:tblCellMar></w:tblPr><w:tblGrid><w:gridCol/></w:tblGrid>"
            + "<w:tr><w:trPr><w:cantSplit/></w:trPr><w:tc><w:tcPr><w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\(fill)\"/></w:tcPr>\(content)</w:tc></w:tr></w:tbl>"
            + paragraphXML("", size: 8, afterTwips: 120)
    }

    /// A real Word table: single borders, the header row bold and repeated at the top of each page.
    static func tableXML(_ rows: [[String]]) -> String {
        let columns = rows.map(\.count).max() ?? 0
        guard columns > 0 else { return "" }
        let border = "w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"999999\""
        var t = "<w:tbl><w:tblPr><w:tblW w:w=\"5000\" w:type=\"pct\"/><w:tblBorders><w:top \(border)/><w:left \(border)/><w:bottom \(border)/><w:right \(border)/><w:insideH \(border)/><w:insideV \(border)/></w:tblBorders><w:tblCellMar><w:left w:w=\"80\" w:type=\"dxa\"/><w:right w:w=\"80\" w:type=\"dxa\"/></w:tblCellMar></w:tblPr><w:tblGrid>"
        t += String(repeating: "<w:gridCol/>", count: columns) + "</w:tblGrid>"
        for (r, row) in rows.enumerated() {
            // Form standards §C — a row never splits across pages; the header row repeats on each page.
            t += "<w:tr>" + (r == 0 ? "<w:trPr><w:cantSplit/><w:tblHeader/></w:trPr>" : "<w:trPr><w:cantSplit/></w:trPr>")
            // Report theme (owner 2026-12-20) — the header row white on dark blue (small text on blue), alternate body rows
            // on the light blue tint.
            let fill = r == 0 ? ReportTheme.primaryDark.hex : (r % 2 == 0 ? ReportTheme.zebra.hex : nil)
            let cellPr = fill.map { "<w:tcPr><w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\($0)\"/></w:tcPr>" } ?? ""
            for c in 0..<columns {
                t += "<w:tc>" + cellPr + paragraphXML(c < row.count ? row[c] : "", size: 19, bold: r == 0, afterTwips: 0,
                                                      color: r == 0 ? ReportTheme.onPrimary.hex : nil) + "</w:tc>"
            }
            t += "</w:tr>"
        }
        // Word needs a paragraph between a table and what follows.
        return t + "</w:tbl>" + paragraphXML("", size: 8, afterTwips: 0)
    }

    /// The report as a Word document (.docx, Office Open XML, no macros).
    public static func docx(_ text: String, paper: CaseReportPaper, language: String? = nil) -> Data {
        var body = ""
        let list = blocks(text)
        var inside = false
        for (i, b) in list.enumerated() {
            // Follow-up 3 — inside a block kept together every paragraph keeps its lines and stays with the next one, the
            // last excepted, so Word moves the whole block (a signature block) to the next page rather than split it.
            let next = inside && i + 1 < list.count && list[i + 1] != .keep(false)
            switch b {
            case .keep(let starts): inside = starts
            case .heading(let level, let t):
                // Report theme (owner 2026-12-20) — the title white on a blue band; other headings blue.
                body += level == 1
                    ? bandXML(paragraphXML(t, size: 36, bold: true, afterTwips: 0, color: ReportTheme.onPrimary.hex, keepNext: true, keepLines: inside),
                              fill: ReportTheme.primary.hex)
                    : paragraphXML(t, size: level == 2 ? 28 : 24, bold: true, afterTwips: 120, color: (level == 2 ? ReportTheme.primary : ReportTheme.secondary).hex, keepNext: true, keepLines: inside)
            case .bullet(let level, let t): body += paragraphXML("• " + t, size: 21, indentTwips: 360 + level * 280, keepNext: next, keepLines: inside)
            case .quote(let t): body += paragraphXML(t, size: 21, bold: true, afterTwips: 120, color: "4D4D4D", keepNext: next, keepLines: inside)
            case .paragraph(let t): body += paragraphXML(t, size: 21, keepNext: next, keepLines: inside)
            case .rule: body += paragraphXML("—", size: 21, color: "4D4D4D", keepNext: next, keepLines: inside)
            case .table(let rows): body += tableXML(rows)
            }
        }
        let w = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
        let document = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<w:document xmlns:w=\"\(w)\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><w:body>\(body)<w:sectPr><w:headerReference w:type=\"default\" r:id=\"rIdH\"/><w:footerReference w:type=\"default\" r:id=\"rIdF\"/><w:pgSz w:w=\"\(paper.twips.w)\" w:h=\"\(paper.twips.h)\"/><w:pgMar w:top=\"1080\" w:right=\"1080\" w:bottom=\"1080\" w:left=\"1080\" w:header=\"720\" w:footer=\"720\" w:gutter=\"0\"/></w:sectPr></w:body></w:document>"
        let types = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/><Override PartName=\"/docProps/core.xml\" ContentType=\"application/vnd.openxmlformats-package.core-properties+xml\"/><Override PartName=\"/word/header1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml\"/><Override PartName=\"/word/footer1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml\"/></Types>"
        let rels = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/><Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties\" Target=\"docProps/core.xml\"/></Relationships>"
        let docRels = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rIdH\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/header\" Target=\"header1.xml\"/><Relationship Id=\"rIdF\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer\" Target=\"footer1.xml\"/></Relationships>"
        let core = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<cp:coreProperties xmlns:cp=\"http://schemas.openxmlformats.org/package/2006/metadata/core-properties\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:title>\(xml(title(text)))</dc:title><dc:creator>Investigations Made Easy</dc:creator>\(language.map { "<dc:language>\(xml($0))</dc:language>" } ?? "")</cp:coreProperties>"
        // Love programme L3: the title at the head of each page, "Page N of M" at its foot (the only fields: PAGE, NUMPAGES).
        let small = "<w:rPr><w:color w:val=\"666666\"/><w:sz w:val=\"17\"/></w:rPr>"
        // Report theme (owner 2026-12-20) — the running header in bold dark blue over a blue rule. Not white on a shaded
        // band: an app that drops paragraph shading (Pages, Quick Look) would show white on white; and no table or "<w:top"
        // border, as the outgoing preview reads header text by its "<w:t" runs.
        let headerBand = "<w:pPr><w:pBdr><w:bottom w:val=\"single\" w:sz=\"8\" w:space=\"2\" w:color=\"\(ReportTheme.primary.hex)\"/></w:pBdr></w:pPr>"
        let onBand = "<w:rPr><w:b/><w:color w:val=\"\(ReportTheme.primaryDark.hex)\"/><w:sz w:val=\"17\"/></w:rPr>"
        let header = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<w:hdr xmlns:w=\"\(w)\"><w:p>\(headerBand)<w:r>\(onBand)<w:t xml:space=\"preserve\">\(xml(String(title(text).prefix(90))))</w:t></w:r></w:p></w:hdr>"
        let footer = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n<w:ftr xmlns:w=\"\(w)\"><w:p><w:pPr><w:jc w:val=\"right\"/></w:pPr><w:r>\(small)<w:t xml:space=\"preserve\">\(xml(CaseContextText.text("report.footer.page", "Page"))) </w:t></w:r><w:fldSimple w:instr=\" PAGE \"><w:r>\(small)<w:t>1</w:t></w:r></w:fldSimple><w:r>\(small)<w:t xml:space=\"preserve\"> \(xml(CaseContextText.text("report.footer.of", "of"))) </w:t></w:r><w:fldSimple w:instr=\" NUMPAGES \"><w:r>\(small)<w:t>1</w:t></w:r></w:fldSimple></w:p></w:ftr>"
        return ZipWriter().archive([
            .init(path: "[Content_Types].xml", data: Data(types.utf8)),
            .init(path: "_rels/.rels", data: Data(rels.utf8)),
            .init(path: "docProps/core.xml", data: Data(core.utf8)),
            .init(path: "word/document.xml", data: Data(document.utf8)),
            .init(path: "word/_rels/document.xml.rels", data: Data(docRels.utf8)),
            .init(path: "word/header1.xml", data: Data(header.utf8)),
            .init(path: "word/footer1.xml", data: Data(footer.utf8))
        ])
    }

    // MARK: Read-back

    /// The text a PDF holds, read back with PDFKit (nil when it does not open or has no pages).
    public static func pdfText(_ data: Data) -> String? {
        guard let doc = PDFDocument(data: data), doc.pageCount > 0 else { return nil }
        return doc.string
    }

    /// The text of a .docx's document part, one paragraph per line (nil when the package or its XML does not read).
    public static func docxText(_ data: Data) -> String? {
        let xmlData: Data
        do { xmlData = try ZIPReader(data: data).read("word/document.xml") } catch {
            KalsmritikoshLog.app.error("Report read-back: the Word package does not open: \(String(describing: error), privacy: .public)")
            return nil
        }
        let reader = WordTextReader()
        let parser = XMLParser(data: xmlData)
        parser.delegate = reader
        guard parser.parse() else { return nil }
        return reader.paragraphs.joined(separator: "\n")
    }

    /// Anything in a written report that could run, fetch or open something: macros, external relationships, fields,
    /// embedded objects (Word); script, actions, links or form fields (PDF). Empty when there is none.
    public static func activeContent(_ data: Data, format: CaseReportDocumentFormat) -> [String] {
        switch format {
        case .docx:
            let zip = ZIPReader(data: data)
            let names: [String]
            do { names = try zip.entries().map(\.name) } catch { return ["the package does not open"] }
            var found: [String] = []
            if names.contains(where: { $0.lowercased().contains("vbaproject") }) { found.append("a macro project") }
            if names.contains(where: { $0.lowercased().hasPrefix("word/embeddings") || $0.lowercased().contains("activex") }) { found.append("an embedded object") }
            for name in names where name.hasSuffix(".rels") || name == "[Content_Types].xml" || name == "word/document.xml" {
                guard let part = try? zip.read(name), let s = String(data: part, encoding: .utf8) else { continue }
                if s.contains("TargetMode=\"External\"") { found.append("an external link in \(name)") }
                if s.lowercased().contains("macroenabled") { found.append("a macro-enabled content type") }
                if name == "word/document.xml", s.contains("<w:fldSimple") || s.contains("<w:instrText") { found.append("a field") }
            }
            // Love programme L3: a header or footer may hold only the page-number fields (PAGE, NUMPAGES).
            for name in names where name.hasPrefix("word/header") || name.hasPrefix("word/footer") {
                guard let part = try? zip.read(name), let s = String(data: part, encoding: .utf8) else { continue }
                if s.contains("<w:instrText") { found.append("a field in \(name)") }
                let instr = s.components(separatedBy: "w:instr=\"").dropFirst().map { $0.prefix { $0 != "\"" }.trimmingCharacters(in: .whitespaces) }
                if instr.contains(where: { $0 != "PAGE" && $0 != "NUMPAGES" }) { found.append("a field in \(name)") }
            }
            return found
        case .pdf:
            guard let doc = PDFDocument(data: data) else { return ["the PDF does not open"] }
            var found: [String] = []
            for i in 0..<doc.pageCount where !(doc.page(at: i)?.annotations.isEmpty ?? true) { found.append("annotations on page \(i + 1)") }
            let raw = String(decoding: data, as: UTF8.self)
            for token in ["/JavaScript", "/JS ", "/Launch", "/URI", "/AcroForm", "/OpenAction", "/EmbeddedFile"] where raw.contains(token) {
                found.append(token)
            }
            return found
        }
    }
}

/// Collects the text of each Word paragraph (<w:p>) from its runs (<w:t>).
private nonisolated final class WordTextReader: NSObject, XMLParserDelegate {
    var paragraphs: [String] = []
    private var current = ""
    private var inText = false
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        if elementName == "w:p" { current = "" }
        if elementName == "w:t" { inText = true }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if inText { current += string } }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "w:t" { inText = false }
        if elementName == "w:p" { paragraphs.append(current) }
    }
}
