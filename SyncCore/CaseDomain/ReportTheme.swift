//
//  ReportTheme.swift
//  SyncCore (shared by the Mac app and the iPhone/iPad app)
//
//  Owner decision 2026-12-20 ("yes blue theme with current") — every report and soft copy the app shows or gives uses the
//  app's CURRENT blue (Theme.brandAlt in light mode, #3B6BE6) as its first theme: a header is a blue band with white text,
//  everything else is white paper with blue headings and accents; body text stays near-black for reading and printing.
//  Status colours (green, red, amber) are not part of this palette and stay as each document has them.
//
//  App theme 2026-12-20 (owner: "blue and white and creme and ocean"): the colours below are read from the app's one theme
//  (AppTheme.oceanBlue, SyncCore/AppTheme.swift) — the blue band stays; the theme's ocean (#0E7490, 5.4:1 on white) is the
//  secondary accent for third-level headings. Cream is a screen colour and is not used in print: paper stays white.
//
//  Contrast (WCAG 2.x, sRGB):
//  • white on #3B6BE6 ≈ 4.7:1 — just above the AA line (4.5:1), so by the owner's rule it carries only text of 14 pt
//    bold or more (a document title band);
//  • white on #2F56C0 ≈ 6.5:1 — AA for any size: it carries every smaller text on blue (table header rows, running page
//    headers);
//  • #3B6BE6 on white ≈ 4.7:1 — AA for headings and accents of any size; #2F56C0 on white ≈ 6.5:1 for links.
//  • near-black body text on the zebra tint #EEF3FD stays above 15:1.
//
//  One palette for every generator: PDF (Core Text / Core Graphics, sRGB — the archival PDF's output intent), Word (OOXML
//  hex values), HTML (CSS) and the phone's report PDF. Colours only: no generator's content, structure or text depends on it.
//

import CoreGraphics
import CoreText
import Foundation

public nonisolated enum ReportTheme {

    /// An sRGB colour with its hex spelling (OOXML takes "3B6BE6", CSS "#3B6BE6").
    public struct Colour: Sendable, Equatable {
        public let red: UInt8
        public let green: UInt8
        public let blue: UInt8
        public init(_ red: UInt8, _ green: UInt8, _ blue: UInt8) { self.red = red; self.green = green; self.blue = blue }
        /// A theme colour (sRGB).
        public init(_ c: AppTheme.RGB) { self.init(c.red, c.green, c.blue) }
        /// "3B6BE6" — the OOXML spelling.
        public var hex: String { String(format: "%02X%02X%02X", red, green, blue) }
        /// "#3B6BE6" — the CSS spelling.
        public var css: String { "#" + hex }
        /// The colour in the sRGB space (the space of the archival PDF's output intent).
        public var cgColor: CGColor {
            CGColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
        }
    }

    /// The theme's blue (AppTheme primary, Light, #3B6BE6): title bands (text ≥ 14 pt bold), headings and accents.
    public static let primary = Colour(AppTheme.current.palette.primary.light)
    /// The darker shade (AppTheme primaryDeep, #2F56C0) for any smaller white text on blue (table header rows, running
    /// page headers) and for links.
    public static let primaryDark = Colour(AppTheme.current.palette.primaryDeep.light)
    /// The theme's ocean (AppTheme secondary, Light, #0E7490; 5.4:1 on white): the secondary accent — third-level headings.
    public static let secondary = Colour(AppTheme.current.palette.secondary.light)
    /// Text on a blue band.
    public static let onPrimary = Colour(AppTheme.current.palette.onPrimary.light)
    /// The light blue tint of alternate table rows.
    public static let zebra = Colour(0xEE, 0xF3, 0xFD)
    /// Body text where a document sets one (near-black: readable and prints as black).
    public static let text = Colour(0x1C, 0x1C, 0x1E)

    // MARK: Bands in a Core Text frame

    /// The kind of band drawn behind a line laid out by Core Text.
    public enum Band: String, Sendable, CaseIterable {
        /// A document title: #3B6BE6 behind white text of 14 pt bold or more.
        case title
        /// A table header row or a running header: #2F56C0 behind smaller white text.
        case header
        /// An alternate table row: the light tint behind near-black text.
        case zebra

        public var fill: Colour {
            switch self {
            case .title: ReportTheme.primary
            case .header: ReportTheme.primaryDark
            case .zebra: ReportTheme.zebra
            }
        }
        /// Room above the ascent and below the descent of a banded line.
        var padding: (above: CGFloat, below: CGFloat) {
            switch self {
            case .title: (6, 5)
            case .header: (2.5, 2)
            case .zebra: (1.5, 1.5)
            }
        }
    }

    /// The attribute marking a paragraph to be drawn on a band (its value: a `Band` raw value). Core Text ignores it; the
    /// renderer reads it back through `drawBands`.
    public static let bandKey = NSAttributedString.Key("kalsmritikosh.reportBand")

    /// Fill the band behind every line of `frame` whose text carries `bandKey`, from `left` to `right` (page space). Call
    /// it before `CTFrameDraw`, so the text lies on the band. `text` is the attributed string the frame was set from.
    public static func drawBands(_ frame: CTFrame, text: NSAttributedString, left: CGFloat, right: CGFloat, in ctx: CGContext) {
        let lines = CTFrameGetLines(frame) as? [CTLine] ?? []
        guard !lines.isEmpty else { return }
        var origins = [CGPoint](repeating: .zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)
        let box = CTFrameGetPath(frame).boundingBox
        ctx.saveGState()
        for (i, line) in lines.enumerated() {
            let range = CTLineGetStringRange(line)
            guard range.location < text.length,
                  let raw = text.attribute(bandKey, at: range.location, effectiveRange: nil) as? String, let band = Band(rawValue: raw) else { continue }
            var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
            _ = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
            let baseline = box.minY + origins[i].y
            let pad = band.padding
            let rect = CGRect(x: left, y: baseline - descent - pad.below, width: right - left, height: ascent + descent + pad.above + pad.below)
            ctx.setFillColor(band.fill.cgColor)
            ctx.fill(rect)
        }
        ctx.restoreGState()
    }

    /// Fill one band behind a single line drawn at `baseline` (a running header or a repeated table header).
    public static func drawBand(_ band: Band, line: CTLine, baseline: CGFloat, left: CGFloat, right: CGFloat, in ctx: CGContext) {
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        _ = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
        let pad = band.padding
        ctx.saveGState()
        ctx.setFillColor(band.fill.cgColor)
        ctx.fill(CGRect(x: left, y: baseline - descent - pad.below, width: right - left, height: ascent + descent + pad.above + pad.below))
        ctx.restoreGState()
    }

    // MARK: HTML

    /// The theme's CSS: the page title (h1) a blue band with white text, section headings blue (h3 ocean), table header cells
    /// dark blue with white text, links dark blue, and colours kept when printed. `zebra` tints alternate rows that carry
    /// no class of their own (a row's status class keeps its status colour).
    public static func css(zebra: Bool = true) -> String {
        var s = "body{background:#fff;-webkit-print-color-adjust:exact;print-color-adjust:exact}"
        s += "h1{background:\(primary.css);color:\(onPrimary.css);padding:10px 14px;border-radius:6px}"
        s += "h2{color:\(primary.css)}h3{color:\(secondary.css)}"
        s += "th{background:\(primaryDark.css);color:\(onPrimary.css)}"
        s += "a{color:\(primaryDark.css)}"
        if zebra { s += "tr:nth-child(even):not([class]) td{background:\(self.zebra.css)}" }
        return s
    }
}
