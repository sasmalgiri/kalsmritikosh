//
//  CaseMapExport.swift
//  Kalsmritikosh
//
//  Living case map, M8 (plan §9): a map leaves the app only through CaseOutputService (prepareMap → write /
//  release), never as a screenshot of the canvas. What is exported is FROZEN from what the person sees: the
//  view, the items and links shown, the selection, the legend, the case, the moment or recorded state, the
//  scope fingerprint and every source. A picture alone cannot be traced to its sources, so every map export
//  carries a readable relationship and evidence table — in the PDF, and as the CSV that accompanies a PNG, or
//  alone. A historical export says which recorded state it depicts; current restrictions apply to it as to any
//  export (cited sources re-checked against the case's export policy now — a source labelled privileged since
//  refuses it — protected identities scrubbed and verified gone, the case's legal holds stated as they are now).
//
//  Pure rendering (CoreGraphics + CoreText + ImageIO, offline). No AI, no network.
//

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

public nonisolated enum CaseMapExportFormat: String, Sendable, CaseIterable {
    /// The map drawn on the first page, then the relationship and evidence table.
    case pdf
    /// The map as an image (always released with the CSV table beside it).
    case png
    /// The relationship and evidence table alone (also the text copied or printed).
    case csv
}

/// What the person is looking at, as it is when they choose Export.
public nonisolated struct CaseMapExportRequest: Sendable {
    public enum State: Sendable {
        /// The case as it is now (the time it was read).
        case current(Date)
        /// A recorded state (read-only history).
        case recorded(CaseCheckpointSummary)
    }
    public var projection: CaseMapProjection
    public var placements: [CaseMapNodeID: CaseMapPlacement]
    /// The items and links shown in the view (only these are exported).
    public var shown: [CaseMapNodeID]
    public var links: [String]
    public var selection: CaseMapNodeID?
    public var viewTitle: String
    public var state: State
    public var scopeFingerprint: String?

    public init(projection: CaseMapProjection, placements: [CaseMapNodeID: CaseMapPlacement], shown: [CaseMapNodeID], links: [String],
                selection: CaseMapNodeID?, viewTitle: String, state: State, scopeFingerprint: String?) {
        self.projection = projection; self.placements = placements; self.shown = shown; self.links = links
        self.selection = selection; self.viewTitle = viewTitle; self.state = state; self.scopeFingerprint = scopeFingerprint
    }
}

/// The frozen text of a map export, before and after protection (every string the bytes are rendered from).
public nonisolated struct CaseMapExportFrozen: Sendable, Equatable {
    public struct Item: Sendable, Equatable { public var ref: String, kind: String, title: String, state: String, review: String, recorded: String, event: String, sources: String }
    public struct Relation: Sendable, Equatable {
        public var from: String, type: String, to: String, why: String, assertedBy: String, state: String, sources: String
        public var fromRef: String, toRef: String
    }
    public var header: [String]
    public var legend: [String]
    public var items: [Item]
    public var relations: [Relation]
    public var citations: [StudioEvidenceRef]
    /// S15 (ARCH-05) — every shown item's references as typed values (object, version, locator, availability now, scope,
    /// provenance), filled by the output service from the ledger; a missing or out-of-scope source is stated in its row.
    public var references: [CaseTypedReference] = []

    /// Every text the rendering uses (for the protected-identity check of the bytes).
    public var texts: [String] {
        var out = header + legend
        out += items.flatMap { [$0.ref, $0.kind, $0.title, $0.state, $0.review, $0.recorded, $0.event, $0.sources] }
        out += relations.flatMap { [$0.from, $0.type, $0.to, $0.why, $0.assertedBy, $0.state, $0.sources] }
        out += references.flatMap(\.fields)
        return out
    }

    /// A copy with every string passed through `f` (protection).
    func mapped(_ f: (String) throws -> String) rethrows -> CaseMapExportFrozen {
        var c = self
        c.header = try header.map(f); c.legend = try legend.map(f)
        c.items = try items.map { Item(ref: $0.ref, kind: try f($0.kind), title: try f($0.title), state: try f($0.state), review: try f($0.review),
                                       recorded: $0.recorded, event: $0.event, sources: try f($0.sources)) }
        c.relations = try relations.map { Relation(from: try f($0.from), type: try f($0.type), to: try f($0.to), why: try f($0.why), assertedBy: try f($0.assertedBy),
                                                   state: try f($0.state), sources: try f($0.sources), fromRef: $0.fromRef, toRef: $0.toRef) }
        c.references = try references.map { var r = $0; r.provenance = try f(r.provenance); return r }
        return c
    }
}

public nonisolated enum CaseMapExportRenderer {

    static func day(_ d: Date?) -> String { d.map { ISO8601DateFormatter.string(from: $0, timeZone: .gmt, formatOptions: [.withFullDate]) } ?? "" }
    static func stamp(_ d: Date) -> String { ISO8601DateFormatter.string(from: d, timeZone: .gmt, formatOptions: [.withInternetDateTime]) }

    /// S15 (DATA-10) — an item's event date as exported: at its own precision (a month is "2026-03", never an invented day;
    /// a day never carries a time), in the zone it was recorded in (else `zone`, the reader's — chronology days are local
    /// days; money days are stored as UTC days), a range as "start/end", the source's own wording kept, and an unrecorded
    /// precision said so. No date is an empty cell — never 1970, never midnight — and a date kept only as written is written.
    static func eventText(_ n: CaseMapNode, zone: TimeZone) -> String {
        let trimmed = n.dateText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let written: String? = trimmed.isEmpty ? nil : trimmed
        guard let d = n.eventDate else { return written.map { "as written: \($0)" } ?? "" }
        let tz = n.dateTimeZone.flatMap(TimeZone.init(identifier:)) ?? (n.id.kind == .moneyRecord ? TimeZone(identifier: "UTC") ?? zone : zone)
        let p = n.datePrecision ?? .unknown
        func fmt(_ x: Date) -> String { dateText(x, precision: p, zone: tz) }
        var out = fmt(d)
        if let e = n.dateEnd { out += "/" + fmt(e) }
        if p == .unknown { out += " (precision not recorded)" }
        if let q = n.dateQualifier, q != .stated { out += " (\(q.label))" }
        if let written { out += " — as written: \(written)" }
        return out
    }

    /// One date at its own precision in `tz` (a month is "2026-03", a day "2026-03-14", a minute "2026-03-14T09:30+05:30").
    /// Shared by the map export and the structured exchange (deep dive batch 3) so both write a date the same way.
    static func dateText(_ x: Date, precision p: DatePrecision, zone tz: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: x)
        let y = String(format: "%04d", c.year ?? 0), m = String(format: "%02d", c.month ?? 0), dd = String(format: "%02d", c.day ?? 0)
        switch p {
        case .decade: return "\((c.year ?? 0) / 10 * 10)s"
        case .year: return y
        case .quarter: return "\(y)-Q\(((c.month ?? 1) - 1) / 3 + 1)"
        case .month: return "\(y)-\(m)"
        case .day, .unknown: return "\(y)-\(m)-\(dd)"
        case .minute:
            let off = tz.secondsFromGMT(for: x)
            let sign = off < 0 ? "-" : "+"
            let zoneText = off == 0 ? "Z" : sign + String(format: "%02d:%02d", abs(off) / 3600, abs(off) % 3600 / 60)
            return "\(y)-\(m)-\(dd)T" + String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0) + zoneText
        case .instant: return ISO8601DateFormatter.string(from: x, timeZone: tz, formatOptions: [.withInternetDateTime])
        }
    }

    /// Ease fixes B — each source as "document, p. 4 · “words”": the place from the passage's recorded locator ("page not
    /// recorded" when there is none), never an identifier (the identifiers are in the export's typed references).
    static func sourcesText(_ refs: [CaseMapSourceRef], places: CaseCitationPlaces = CaseCitationPlaces()) -> String {
        refs.map { r in
            let name = r.documentName ?? places.name(version: r.sourceVersionID, object: r.objectID, block: r.blockID)
            let place = r.positionAvailable ? CaseCitationText.place(r.blockID.flatMap { places.locators[$0] }) : "Position unavailable"
            return [(name ?? CaseCitationText.unnamedDocument) + ", " + place, r.quote.map { "“\($0)”" }].compactMap { $0 }.joined(separator: " · ")
        }.joined(separator: " | ")
    }

    /// Freeze the request: the shown items, the links among them, the legend and the header naming the case,
    /// the moment or recorded state, the scope and the selection. `restrictions` are lines describing the
    /// restrictions applied now (holds, protection).
    public static func freeze(_ r: CaseMapExportRequest, restrictions: [String], timeZone: TimeZone = .current,
                              places: CaseCitationPlaces = CaseCitationPlaces()) -> CaseMapExportFrozen {
        // Export language (CS5 follow-up): the export is frozen in the language the output service renders it in (the
        // issuance's export language, `L10n.withLanguage`), English when none is set — never the interface's by accident.
        L10n.withLanguage(L10n.overrideLanguage ?? .en) { freezeInLanguage(r, restrictions: restrictions, timeZone: timeZone, places: places) }
    }

    private static func freezeInLanguage(_ r: CaseMapExportRequest, restrictions: [String], timeZone: TimeZone,
                                        places: CaseCitationPlaces) -> CaseMapExportFrozen {
        let p = r.projection
        let shown = Set(r.shown)
        let nodes = p.nodes.filter { shown.contains($0.id) }
        let links = r.links.compactMap { p.link($0) }.filter { shown.contains($0.from) && shown.contains($0.to) }
        var header = [CaseReportText.format("report.map.title", "Case map — %@", p.title), CaseReportText.format("report.map.view", "View: %@", r.viewTitle)]
        switch r.state {
        case .current(let at): header.append(CaseReportText.format("report.map.stateCurrent", "State: the case as it was read at %@ (current).", stamp(at)))
        case .recorded(let cp): header.append(cp.stateLabel)
        }
        if let q = p.question { header.append(CaseReportText.format("report.map.question", "Question: %@", q)) }
        let fingerprint = r.scopeFingerprint ?? CaseReportText.text("report.map.notAvailable", "not available")
        header.append(CaseReportText.format("report.map.scope", "Scope fingerprint: %@", fingerprint))
        header.append(CaseReportText.format("report.map.shown", "Shown: %1$@ of %2$@ item(s) and %3$@ of %4$@ link(s) — the rest of the case is not in this export.",
                                            String(nodes.count), String(p.nodes.count), String(links.count), String(p.links.count)))
        if let sel = r.selection, let n = p.node(sel) { header.append(CaseReportText.format("report.map.selected", "Selected: %@", n.title)) }
        header += restrictions
        header.append(CaseReportText.text("report.map.proves", "A map's layout, size or tidiness says nothing about whether anything is proved. Every link is traced to its sources in the table."))
        let itemWord = CaseReportText.text("report.map.legendItem", "Item: %@")
        let linkWord = CaseReportText.text("report.map.legendLink", "Link: %1$@ (%2$@ line)")
        let stateWord = CaseReportText.text("report.map.legendState", "State: %@")
        var legend = CaseMapNodeKind.allCases.filter { $0 != .group }.map { String(format: itemWord, $0.label) }
        legend += CaseMapLinkType.allCases.map { String(format: linkWord, $0.label, $0.stroke.rawValue) }
        legend += CaseMapStatus.Kind.allCases.map { String(format: stateWord, $0.label) }
        let items = nodes.map { n in
            CaseMapExportFrozen.Item(ref: n.id.key, kind: n.kind.label, title: n.title, state: "\(n.status.kind.label): \(n.status.text)", review: n.review.label,
                                     recorded: day(n.recordedAt), event: eventText(n, zone: timeZone), sources: sourcesText(n.sources, places: places))
        }
        let relations = links.map { l in
            CaseMapExportFrozen.Relation(from: p.node(l.from)?.title ?? l.from.key, type: l.type.label, to: p.node(l.to)?.title ?? l.to.key, why: l.basis,
                                         assertedBy: l.assertedBy.label, state: "\(l.status.kind.label): \(l.status.text) · \(l.review.label)",
                                         sources: sourcesText(l.sources, places: places), fromRef: l.from.key, toRef: l.to.key)
        }
        var cites: [StudioEvidenceRef] = []
        var seen = Set<String>()
        for ref in nodes.flatMap(\.sources) + links.flatMap(\.sources) {
            guard let v = ref.sourceVersionID else { continue }
            let key = "\(v.uuidString)|\(ref.quote ?? "")"
            if seen.insert(key).inserted { cites.append(StudioEvidenceRef(sourceVersionID: v, objectID: ref.objectID, quote: ref.quote)) }
        }
        return CaseMapExportFrozen(header: header, legend: legend, items: items, relations: relations, citations: cites)
    }

    static func csvField(_ s: String) -> String {
        // S14 (SEC-10): a cell a spreadsheet would run as a formula is written as text; a line break inside a cell (CR, LF
        // or CRLF) is quoted, never a row break (deep dive batch 3 — the shared escaper).
        CSVFormulaGuard.csvField(s)
    }

    /// The relationship and evidence table (CSV): the header lines as comments, then one row per link and one
    /// row per item, each with its sources.
    public static func csv(_ f: CaseMapExportFrozen) -> String {
        var out = f.header.map { "# " + $0 }.joined(separator: "\n") + "\n"
        out += "row,from,relationship,to,why this link exists,asserted by,state,sources\n"
        for r in f.relations {
            out += ["link", r.from, r.type, r.to, r.why, r.assertedBy, r.state, r.sources].map(csvField).joined(separator: ",") + "\n"
        }
        out += "row,item,kind,title,state,review,recorded,event date,sources\n"
        for i in f.items {
            out += ["item", i.ref, i.kind, i.title, i.state, i.review, i.recorded, i.event, i.sources].map(csvField).joined(separator: ",") + "\n"
        }
        if !f.references.isEmpty {
            out += "row,cited by,object,version,locator,availability,checked against scope,asserted by\n"
            for r in f.references { out += (["reference"] + r.fields).map(csvField).joined(separator: ",") + "\n" }
        }
        return out
    }

    // MARK: Drawing

    private static func font(_ size: CGFloat, bold: Bool = false) -> CTFont {
        let base = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        return bold ? (CTFontCreateCopyWithSymbolicTraits(base, size, nil, .traitBold, .traitBold) ?? base) : base
    }
    private static func attributed(_ text: String, _ size: CGFloat, bold: Bool = false, color: ReportTheme.Colour? = nil,
                                   band: ReportTheme.Band? = nil) -> NSAttributedString {
        var attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font(size, bold: bold),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color?.cgColor ?? CGColor(red: 0, green: 0, blue: 0, alpha: 1)]
        if let band { attrs[ReportTheme.bandKey] = band.rawValue }
        return NSAttributedString(string: text, attributes: attrs)
    }
    private static func draw(_ text: String, in rect: CGRect, size: CGFloat, bold: Bool = false, ctx: CGContext) {
        draw(attributed(text, size, bold: bold), in: rect, ctx: ctx)
    }
    private static func draw(_ text: NSAttributedString, in rect: CGRect, ctx: CGContext) {
        let fs = CTFramesetterCreateWithAttributedString(text)
        let frame = CTFramesetterCreateFrame(fs, CFRange(location: 0, length: 0), CGPath(rect: rect, transform: nil), nil)
        ReportTheme.drawBands(frame, text: text, left: rect.minX - 6, right: rect.maxX + 6, in: ctx)
        CTFrameDraw(frame, ctx)
    }

    /// Report theme (owner 2026-12-20) — the header: its first line (the map's title) bold white on a dark-blue band
    /// (small text on blue), the other lines as before.
    static func headerText(_ header: [String], size: CGFloat) -> NSAttributedString {
        let s = NSMutableAttributedString()
        for (i, line) in header.enumerated() {
            let text = line + (i + 1 < header.count ? "\n" : "")
            s.append(i == 0 ? attributed(text, size, bold: true, color: ReportTheme.onPrimary, band: .header) : attributed(text, size))
        }
        return s
    }

    /// Draw the shown items and links into `area` (y grows upward, as in PDF space).
    static func drawMap(_ f: CaseMapExportFrozen, placements: [String: CaseMapPoint], area: CGRect, ctx: CGContext) {
        let pts = f.items.compactMap { placements[$0.ref] }
        guard !pts.isEmpty else {
            draw(CaseReportText.text("report.map.noPositions", "No positioned items to draw; see the table."), in: area, size: 10, ctx: ctx)
            return
        }
        let minX = pts.map(\.x).min() ?? 0, maxX = pts.map(\.x).max() ?? 1, minY = pts.map(\.y).min() ?? 0, maxY = pts.map(\.y).max() ?? 1
        let box = CGSize(width: 120, height: 34)
        let w = max(maxX - minX, 1), h = max(maxY - minY, 1)
        let scale = min((area.width - box.width) / w, (area.height - box.height) / h, 1.5)
        func at(_ ref: String) -> CGPoint? {
            guard let p = placements[ref] else { return nil }
            // World y grows downward on screen; PDF y grows upward.
            return CGPoint(x: area.minX + box.width / 2 + (p.x - minX) * scale, y: area.maxY - box.height / 2 - (p.y - minY) * scale)
        }
        ctx.setStrokeColor(CGColor(gray: 0.35, alpha: 1)); ctx.setLineWidth(0.8)
        for r in f.relations {
            guard let a = at(r.fromRef), let b = at(r.toRef) else { continue }
            // The frozen export recorded the link type's label in the export's language (drawn in that language too); an
            // export frozen in English before is still matched.
            let dashed = CaseMapLinkType.allCases.first { $0.label == r.type }?.stroke
                ?? L10n.withLanguage(.en) { CaseMapLinkType.allCases.first { $0.label == r.type }?.stroke }
            ctx.setLineDash(phase: 0, lengths: dashed == .dashed ? [5, 3] : dashed == .dotted ? [1.5, 2.5] : [])
            ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath()
        }
        ctx.setLineDash(phase: 0, lengths: [])
        for i in f.items {
            guard let c = at(i.ref) else { continue }
            let rect = CGRect(x: c.x - box.width / 2, y: c.y - box.height / 2, width: box.width, height: box.height)
            ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fill(rect)
            // Report theme (owner 2026-12-20) — item boxes outlined in the app's blue.
            ctx.setStrokeColor(ReportTheme.primary.cgColor); ctx.stroke(rect)
            draw("\(i.kind)\n\(String(i.title.prefix(48)))", in: rect.insetBy(dx: 3, dy: 2), size: 6.5, ctx: ctx)
        }
    }

    static func tableText(_ f: CaseMapExportFrozen) -> NSAttributedString {
        let s = NSMutableAttributedString()
        let none = CaseReportText.text("report.findings.noResponse", "none recorded")
        let why = CaseReportText.text("report.map.why", "Why: %@"), asserted = CaseReportText.text("report.map.asserted", "Asserted: %@")
        let state = CaseReportText.text("report.map.legendState", "State: %@"), sources = CaseReportText.text("report.map.sources", "Sources: %@")
        s.append(attributed(CaseReportText.text("report.map.relations", "Relationships and their evidence") + "\n", 13, bold: true, color: ReportTheme.primary))
        for r in f.relations {
            s.append(attributed("\(r.from) — \(r.type) — \(r.to)\n", 9, bold: true))
            let src = r.sources.isEmpty ? none : r.sources
            let lines = [String(format: why, r.why), String(format: asserted, r.assertedBy), String(format: state, r.state), String(format: sources, src)]
            s.append(attributed(lines.joined(separator: "\n") + "\n\n", 8.5))
        }
        s.append(attributed(CaseReportText.text("report.map.items", "Items") + "\n", 13, bold: true, color: ReportTheme.primary))
        for i in f.items {
            s.append(attributed("\(i.kind): \(i.title)\n", 9, bold: true))
            var line = String(format: state, i.state + " · " + i.review)
            if !i.recorded.isEmpty { line += " · " + CaseReportText.format("report.map.recorded", "recorded %@", i.recorded) }
            if !i.event.isEmpty { line += " · " + CaseReportText.format("report.map.eventDate", "event date %@", i.event) }
            let src = i.sources.isEmpty ? none : i.sources
            s.append(attributed(line + "\n" + String(format: sources, src) + "\n\n", 8.5))
        }
        s.append(attributed(CaseReportText.text("report.map.legend", "Legend") + "\n", 13, bold: true, color: ReportTheme.primary))
        s.append(attributed(f.legend.joined(separator: "\n") + "\n", 8.5))
        return s
    }

    /// PDF: the header and the map on page one, then the table on as many pages as it needs.
    public static func pdf(_ f: CaseMapExportFrozen, placements: [String: CaseMapPoint]) -> Data {
        var media = CGRect(x: 0, y: 0, width: 792, height: 612)
        let out = NSMutableData()
        guard let consumer = CGDataConsumer(data: out as CFMutableData), let ctx = CGContext(consumer: consumer, mediaBox: &media, nil) else { return Data() }
        ctx.beginPDFPage(nil)
        draw(headerText(f.header, size: 8), in: CGRect(x: 36, y: 612 - 36 - 120, width: 720, height: 120), ctx: ctx)
        drawMap(f, placements: placements, area: CGRect(x: 36, y: 36, width: 720, height: 612 - 36 - 36 - 130), ctx: ctx)
        ctx.endPDFPage()
        let table = tableText(f)
        let fs = CTFramesetterCreateWithAttributedString(table)
        var start = 0
        let path = CGPath(rect: CGRect(x: 36, y: 36, width: 720, height: 540), transform: nil)
        repeat {
            ctx.beginPDFPage(nil)
            let frame = CTFramesetterCreateFrame(fs, CFRange(location: start, length: 0), path, nil)
            CTFrameDraw(frame, ctx)
            let visible = CTFrameGetVisibleStringRange(frame)
            ctx.endPDFPage()
            if visible.length <= 0 { break }
            start += visible.length
        } while start < table.length
        ctx.closePDF()
        return out as Data
    }

    /// PNG: the header and the map (the table goes beside it as CSV).
    public static func png(_ f: CaseMapExportFrozen, placements: [String: CaseMapPoint]) -> Data {
        let w = 1600, h = 1200
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return Data() }
        ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        draw(headerText(f.header, size: 15), in: CGRect(x: 40, y: CGFloat(h) - 40 - 220, width: CGFloat(w) - 80, height: 220), ctx: ctx)
        drawMap(f, placements: placements, area: CGRect(x: 40, y: 40, width: CGFloat(w) - 80, height: CGFloat(h) - 80 - 240), ctx: ctx)
        guard let image = ctx.makeImage() else { return Data() }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else { return Data() }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return Data() }
        return data as Data
    }

    static func points(_ r: CaseMapExportRequest) -> [String: CaseMapPoint] {
        var out: [String: CaseMapPoint] = [:]
        for (id, p) in r.placements { out[id.key] = p.point }
        return out
    }
}
