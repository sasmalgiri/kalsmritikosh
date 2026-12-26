//
//  PDFPageInspector.swift
//  Kalsmritikosh
//
//  Evidence-reading program W3 (owner 2026-12-18, OCR brief §2 row 3) — a page with plausible native text can still
//  carry unread content: a scanned body under a typed heading, a pasted receipt, a stamp. The reader used to accept the
//  text layer before looking at the page's pictures, and text under 40 characters skipped the garbling check, so a
//  short heading above a scan prevented recognition.
//
//  This inspector looks at the page itself:
//    • raster regions — every image the page's content stream paints (image XObjects, also inside form XObjects),
//      with its placement in page space (PDF user space, points, origin bottom-left);
//    • native text lines with their boxes, and how much of each raster region they cover;
//    • implausible text — the mojibake detector, plus checks that also apply to SHORT text;
//    • ink — dark pixels outside the native text, for a page whose text is sparse (vector-drawn or outlined text);
//    • blankness — established only when the page has no text, no picture and renders uniformly background.
//  It renders a region crop for recognition, and classifies each recognised line against the native text by
//  coordinates (an exact overlap with the same text is a duplicate and is suppressed; the same place with different
//  text is a conflicting reading kept for review; elsewhere it is new text).
//

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
#if canImport(PDFKit)
import PDFKit
import os
#endif

nonisolated enum PDFPageInspector {
    /// A native text line and its box in page space.
    struct NativeLine: Sendable, Equatable {
        let text: String
        let rect: CGRect
    }

    /// A raster region smaller than this fraction of the page, or thinner than `minimumRegionSide` points, is not read.
    static let minimumRegionFraction: CGFloat = 0.01
    static let minimumRegionSide: CGFloat = 12
    /// A region whose native-text coverage is below this is "not covered by native text" and is read.
    static let coveredBelow: Double = 0.2
    /// A region at least this fraction of the page that gives no text is visual-only evidence (smaller ones — logos,
    /// rules — that give no text are decorative and pass).
    static let substantialFraction: CGFloat = 0.10
    /// Native text shorter than this is sparse: the page is checked for ink outside the text.
    static let sparseTextBelow = 40
    /// Dark pixels outside native text above this fraction of the page mean unread drawn content.
    static let inkFractionForRecognition = 0.02

    // MARK: - Pure geometry and text

    /// The fraction (0…1) of `region` covered by `rects` (each grown by `inset` points), sampled on a grid.
    static func coveredFraction(of region: CGRect, by rects: [CGRect], samples: Int = 24, inset: CGFloat = 2) -> Double {
        guard region.width > 0, region.height > 0, !rects.isEmpty else { return 0 }
        let grown = rects.map { $0.insetBy(dx: -inset, dy: -inset) }.filter { $0.intersects(region) }
        guard !grown.isEmpty else { return 0 }
        var hit = 0
        for i in 0..<samples {
            for j in 0..<samples {
                let p = CGPoint(x: region.minX + (CGFloat(i) + 0.5) / CGFloat(samples) * region.width,
                                y: region.minY + (CGFloat(j) + 0.5) / CGFloat(samples) * region.height)
                if grown.contains(where: { $0.contains(p) }) { hit += 1 }
            }
        }
        return Double(hit) / Double(samples * samples)
    }

    /// The raster regions worth reading: clipped to the page, big enough, not covered by native text, and not nested
    /// inside another kept region.
    static func uncoveredRasterRegions(raster: [CGRect], nativeRects: [CGRect], pageBox: CGRect) -> [CGRect] {
        let pageArea = pageBox.width * pageBox.height
        guard pageArea > 0 else { return [] }
        // Explicit steps and types: the chained form timed out the type checker on CI.
        let minimumArea: CGFloat = minimumRegionFraction * pageArea
        var candidates: [CGRect] = []
        for box in raster {
            let r: CGRect = box.standardized.intersection(pageBox)
            if r.isNull || r.width < minimumRegionSide || r.height < minimumRegionSide { continue }
            let area: CGFloat = r.width * r.height
            if area < minimumArea { continue }
            if coveredFraction(of: r, by: nativeRects) >= coveredBelow { continue }
            candidates.append(r)
        }
        candidates.sort { (a: CGRect, b: CGRect) -> Bool in a.width * a.height > b.width * b.height }
        var kept: [CGRect] = []
        for r in candidates where !kept.contains(where: { OrientedBox.sharedFraction($0, r) >= 0.9 }) {
            kept.append(r)
        }
        return kept
    }

    static func isSubstantial(_ region: CGRect, pageBox: CGRect) -> Bool {
        let pageArea = pageBox.width * pageBox.height
        return pageArea > 0 && region.width * region.height >= substantialFraction * pageArea
    }

    /// Scripts real documents are written in (Latin incl. extended and Vietnamese, Greek, Cyrillic, Armenian, Hebrew,
    /// Arabic incl. presentation forms, the Indic scripts, Thai, Lao, Myanmar, Georgian, Hangul, Ethiopic, kana, CJK,
    /// fullwidth forms). Letters mostly outside them mark a broken font encoding.
    static let readableScripts: [ClosedRange<UInt32>] = [
        0x41...0x7A, 0xC0...0x24F, 0x1E00...0x1EFF, 0x370...0x52F, 0x1F00...0x1FFF, 0x530...0x58F, 0x590...0x5FF,
        0x600...0x6FF, 0x750...0x77F, 0x8A0...0x8FF, 0xFB50...0xFDFF, 0xFE70...0xFEFF, 0x900...0xDFF, 0xE00...0xEFF,
        0x1000...0x109F, 0x10A0...0x10FF, 0x1100...0x11FF, 0x1200...0x137F, 0x3040...0x30FF, 0x3400...0x4DBF,
        0x4E00...0x9FFF, 0xAC00...0xD7AF, 0xFF00...0xFFEF
    ]

    /// Text that cannot be a faithful text layer: the mojibake detector for longer text, and for text of ANY length
    /// replacement characters, private-use or control characters, or letters mostly outside the readable scripts.
    static func looksImplausible(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if PDFLoader.looksLikeMojibake(trimmed) { return true }
        var scalars = 0, bad = 0, letters = 0, readable = 0
        for s in trimmed.unicodeScalars where !CharacterSet.whitespacesAndNewlines.contains(s) {
            scalars += 1
            let v = s.value
            if v == 0xFFFD || (0xE000...0xF8FF).contains(v) || (0xF0000...0x10FFFF).contains(v)
                || (v < 0x20) || (0x7F...0x9F).contains(v) {
                bad += 1
                continue
            }
            if CharacterSet.letters.contains(s) {
                letters += 1
                if Self.readableScripts.contains(where: { $0.contains(v) }) { readable += 1 }
            }
        }
        guard scalars > 0 else { return false }
        if Double(bad) / Double(scalars) >= 0.2 { return true }
        if letters >= 3, Double(readable) / Double(letters) < 0.5 { return true }
        return false
    }

    // MARK: - Format coverage D3 (2026-12-21): text layers of complex scripts

    /// What a page's native text layer needs before it is taken as the page's text.
    enum NativeLayer: Equatable, Sendable {
        /// Taken as it is (Latin, CJK, Cyrillic, … and a well-formed Arabic or Indic layer that cannot be checked).
        case trusted
        /// An Indic text layer: read the page in `language` and keep the native text only when the two agree.
        case crossCheck(language: String)
        /// The layer is broken: read the page from its picture in `language` (nil: no reader on this Mac reads the script —
        /// the native text is kept, marked garbled, and the page needs review).
        case broken(language: String?)
    }

    /// The Indic blocks (Devanagari … Malayalam) are laid out alike (ISCII): these offsets in each 128-point block are the
    /// signs a broken shaping table drops first — the vowel sign i written before its consonant, ii, the vowel signs u and
    /// uu written below, and the virama that forms conjuncts.
    static let indicPositionalSigns: Set<UInt32> = [0x3F, 0x40, 0x41, 0x42, 0x4D]
    /// At least this many Indic consonants with none of the positional signs is a broken layer (real Hindi, Bengali or Tamil
    /// prose of this length always holds some — measured 2026-12-21: the corpus's Core Text Hindi PDF had 30 consonants and
    /// none of them; the correct text has 14).
    static let indicConsonantsWithoutSigns = 12
    /// The share of character pairs a native Indic layer and its recognised reading must share to agree (Dice over scalar
    /// bigrams of the script). Measured 2026-12-21 on the corpus Hindi PDF: the broken layer against the recognised page
    /// 0.71; the correct text against the recognised page 1.0.
    static let indicAgreement = 0.85

    /// The Indic script block (its first code point) most of the text's Indic letters are in, when it holds at least three.
    static func indicBlock(of text: String) -> UInt32? {
        var counts: [UInt32: Int] = [:]
        for s in text.unicodeScalars {
            let v = s.value
            if v >= 0x900 && v <= 0xD7F { counts[v & ~0x7F, default: 0] += 1 }
        }
        var best: (block: UInt32, count: Int)? = nil
        for (block, count) in counts where count > (best?.count ?? 0) { best = (block, count) }
        guard let best, best.count >= 3 else { return nil }
        return best.block
    }

    /// Whether an Indic text layer has many consonants and none of the signs a broken shaping table drops.
    static func indicSignsMissing(_ text: String, block: UInt32) -> Bool {
        var consonants = 0
        for s in text.unicodeScalars {
            let v = s.value
            guard v >= block && v < block + 0x80 else { continue }
            let offset = v - block
            if indicPositionalSigns.contains(offset) { return false }
            // Consonants sit at offsets 0x15…0x39 in every Indic block.
            if offset >= 0x15 && offset <= 0x39 { consonants += 1 }
        }
        return consonants >= indicConsonantsWithoutSigns
    }

    /// Whether an Arabic text layer was written from shaped glyphs (visual order, not logical text): presentation forms
    /// beside dotless letters — the dots were separate glyphs and come back as ASCII fragments ("ٮ(", "ڡ.", "ٮ8").
    static func arabicLayerLooksBroken(_ text: String) -> Bool {
        let scalars = Array(text.unicodeScalars)
        var forms = 0, dotless = 0, fragments = 0
        for i in scalars.indices {
            let v = scalars[i].value
            if (v >= 0xFB50 && v <= 0xFDFF) || (v >= 0xFE70 && v <= 0xFEFC) { forms += 1 }
            guard v == 0x66E || v == 0x66F || v == 0x6A1 else { continue }
            dotless += 1
            guard i + 1 < scalars.count else { continue }
            let next = scalars[i + 1].value
            let asciiLetter = (next >= 0x41 && next <= 0x5A) || (next >= 0x61 && next <= 0x7A)
            if next > 0x20 && next < 0x7F && !asciiLetter { fragments += 1 }
        }
        return forms >= 2 && (fragments >= 1 || dotless >= 2)
    }

    /// What the page's native text layer needs (`supported`: the languages this Mac's reader reads).
    static func nativeLayer(_ text: String, supported: Set<String>) -> NativeLayer {
        if arabicLayerLooksBroken(text) {
            return .broken(language: ReadingLanguages.visionCode("ar", supported: supported))
        }
        guard let block = indicBlock(of: text) else { return .trusted }
        let language = ReadingLanguages.scriptLanguage(of: text).flatMap { ReadingLanguages.visionCode($0, supported: supported) }
        if indicSignsMissing(text, block: block) { return .broken(language: language) }
        guard let language else { return .trusted }
        return .crossCheck(language: language)
    }

    /// Whether a native Indic layer and the page's recognised reading say the same (`indicAgreement`). A reading with no
    /// letters of the script cannot judge the layer: it agrees.
    static func indicLayersAgree(native: String, recognized: String) -> Bool {
        let a = indicScalars(native), b = indicScalars(recognized)
        guard b.count >= 2, a.count >= 2 else { return true }
        return bigramDice(a, b) >= indicAgreement
    }

    static func indicScalars(_ text: String) -> [UInt32] {
        var out: [UInt32] = []
        for s in text.unicodeScalars where s.value >= 0x900 && s.value <= 0xD7F { out.append(s.value) }
        return out
    }

    /// Dice coefficient over adjacent pairs (multiset).
    static func bigramDice(_ a: [UInt32], _ b: [UInt32]) -> Double {
        func pairs(_ x: [UInt32]) -> [UInt64: Int] {
            var d: [UInt64: Int] = [:]
            guard x.count >= 2 else { return d }
            for i in 0..<(x.count - 1) {
                let key: UInt64 = (UInt64(x[i]) << 32) | UInt64(x[i + 1])
                d[key, default: 0] += 1
            }
            return d
        }
        let pa = pairs(a), pb = pairs(b)
        var shared = 0
        for (k, n) in pa { shared += min(n, pb[k] ?? 0) }
        let total = (a.count - 1) + (b.count - 1)
        guard total > 0 else { return 1 }
        return 2.0 * Double(shared) / Double(total)
    }

    /// Text reduced to lower-case letters and digits, for "the same words" comparisons.
    static func comparable(_ text: String) -> String {
        String(text.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    /// What a recognised line is, against the page's native text.
    enum Verdict: Equatable {
        /// The same words in the same place (or, without coordinates, words the native text already holds): suppressed.
        case duplicate
        /// The same place holds different native words: kept as a separate reading for review, beside the native text.
        case conflict(nativeText: String)
        /// Text the native layer does not hold.
        case new
    }

    /// Classify a recognised line. `rect` is its box in page space (nil when the engine gave no box).
    static func classify(_ text: String, rect: CGRect?, nativeLines: [NativeLine], nativeText: String) -> Verdict {
        let mine = comparable(text)
        guard !mine.isEmpty else { return .duplicate }
        guard let rect, rect.width > 0, rect.height > 0 else {
            return comparable(nativeText).contains(mine) ? .duplicate : .new
        }
        let overlapping = nativeLines.filter { OrientedBox.sharedFraction($0.rect, rect) >= 0.3 }
        guard !overlapping.isEmpty else { return .new }
        let theirs = overlapping.map(\.text).joined(separator: " ")
        let theirsComparable = comparable(theirs)
        if theirsComparable == mine || theirsComparable.contains(mine) { return .duplicate }
        return .conflict(nativeText: theirs)
    }

    /// A normalised box (0…1, origin bottom-left) inside `region` mapped into page space.
    static func pageRect(normalized box: CGRect, in region: CGRect) -> CGRect {
        CGRect(x: region.minX + box.minX * region.width, y: region.minY + box.minY * region.height,
               width: box.width * region.width, height: box.height * region.height)
    }

    #if canImport(PDFKit)
    // MARK: - Page facts

    /// The page's native text lines with their boxes (page space).
    static func nativeLines(of page: PDFPage) -> [NativeLine] {
        let box = page.bounds(for: .mediaBox)
        guard let selection = page.selection(for: box) else { return [] }
        return selection.selectionsByLine().compactMap { line in
            let text = (line.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rect = line.bounds(for: page)
            guard !text.isEmpty, rect.width > 0, rect.height > 0 else { return nil }
            return NativeLine(text: text, rect: rect)
        }
    }

    /// Every image the page paints, placed in page space (image XObjects and inline images, also inside forms).
    static func rasterRegions(of page: PDFPage) -> [CGRect] {
        guard let cgPage = page.pageRef else { return [] }
        let collector = RasterCollector()
        let stream = CGPDFContentStreamCreateWithPage(cgPage)
        defer { CGPDFContentStreamRelease(stream) }
        collector.scan(stream)
        return collector.regions
    }

    /// The page drawn into a grey bitmap at `dpi` (white background, unrotated page space); nil when it cannot render.
    static func renderGray(page: PDFPage, dpi: CGFloat) -> (pixels: [UInt8], width: Int, height: Int, scale: CGFloat)? {
        guard let cgPage = page.pageRef else { return nil }
        let box = page.bounds(for: .mediaBox)
        let scale = dpi / 72
        let w = Int((box.width * scale).rounded(.up)), h = Int((box.height * scale).rounded(.up))
        guard w > 0, h > 0, w * h <= 40_000_000,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -box.minX, y: -box.minY)
        ctx.drawPDFPage(cgPage)
        guard let data = ctx.data else { return nil }
        let buffer = UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: w * h)
        return (Array(buffer), w, h, scale)
    }

    /// The fraction of the page's pixels that are drawn (darker than near-white) outside `excluding` (page space);
    /// nil when the page could not be rendered.
    static func inkFraction(page: PDFPage, excluding: [CGRect], dpi: CGFloat = 36) -> Double? {
        guard let r = renderGray(page: page, dpi: dpi) else { return nil }
        let box = page.bounds(for: .mediaBox)
        let grown = excluding.map { $0.insetBy(dx: -4, dy: -4) }
        var ink = 0
        for y in 0..<r.height {
            for x in 0..<r.width where r.pixels[y * r.width + x] < 245 {
                if grown.isEmpty { ink += 1; continue }
                // Bitmap rows run top-down in memory; page space runs bottom-up.
                let p = CGPoint(x: box.minX + (CGFloat(x) + 0.5) / r.scale, y: box.minY + (CGFloat(r.height - 1 - y) + 0.5) / r.scale)
                if !grown.contains(where: { $0.contains(p) }) { ink += 1 }
            }
        }
        return Double(ink) / Double(r.width * r.height)
    }

    /// A region of the page rendered as a PNG in an owner-only staging folder (unrotated page space, so a recognised
    /// box maps straight back to the page). The caller removes `directory`. Nil when it cannot render or write.
    static func renderRegionPNG(page: PDFPage, region: CGRect, dpi: CGFloat, maxSide: CGFloat = 5000) -> (url: URL, directory: URL)? {
        guard let cgPage = page.pageRef, region.width > 0, region.height > 0 else { return nil }
        var scale = dpi / 72
        let longest = max(region.width, region.height) * scale
        if longest > maxSide { scale *= maxSide / longest }
        let w = Int((region.width * scale).rounded(.up)), h = Int((region.height * scale).rounded(.up))
        guard w > 0, h > 0,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.interpolationQuality = .high
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -region.minX, y: -region.minY)
        ctx.drawPDFPage(cgPage)
        guard let image = ctx.makeImage() else { return nil }
        let directory: URL
        do { directory = try SecureStaging.makeDirectory("ocrregion-") } catch {
            KalsmritikoshLog.ingestion.error("OCR region image not staged: \(error.localizedDescription, privacy: .private)")
            return nil
        }
        let url = directory.appendingPathComponent("region.png")
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            SecureStaging.remove(directory)
            return nil
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            KalsmritikoshLog.ingestion.error("OCR region image not written")
            SecureStaging.remove(directory)
            return nil
        }
        return (url, directory)
    }
    #endif
}

#if canImport(PDFKit)
/// Walks a page's content stream tracking the transformation matrix, and records where every image is painted.
nonisolated final class RasterCollector {
    private(set) var regions: [CGRect] = []
    private var ctm = CGAffineTransform.identity
    private var stack: [CGAffineTransform] = []
    private var depth = 0
    private static let maxFormDepth = 4

    /// Built once, never mutated after (the callbacks hold no state; each scan passes its own collector).
    nonisolated(unsafe) private static let table: CGPDFOperatorTableRef? = {
        guard let t = CGPDFOperatorTableCreate() else { return nil }
        CGPDFOperatorTableSetCallback(t, "q") { _, info in
            guard let info else { return }
            let me = Unmanaged<RasterCollector>.fromOpaque(info).takeUnretainedValue()
            me.stack.append(me.ctm)
        }
        CGPDFOperatorTableSetCallback(t, "Q") { _, info in
            guard let info else { return }
            let me = Unmanaged<RasterCollector>.fromOpaque(info).takeUnretainedValue()
            if let last = me.stack.popLast() { me.ctm = last }
        }
        CGPDFOperatorTableSetCallback(t, "cm") { scanner, info in
            guard let info else { return }
            let me = Unmanaged<RasterCollector>.fromOpaque(info).takeUnretainedValue()
            var v = [CGPDFReal](repeating: 0, count: 6)
            for i in stride(from: 5, through: 0, by: -1) {
                var n: CGPDFReal = 0
                guard CGPDFScannerPopNumber(scanner, &n) else { return }
                v[i] = n
            }
            let m = CGAffineTransform(a: v[0], b: v[1], c: v[2], d: v[3], tx: v[4], ty: v[5])
            me.ctm = m.concatenating(me.ctm)
        }
        CGPDFOperatorTableSetCallback(t, "Do") { scanner, info in
            guard let info else { return }
            let me = Unmanaged<RasterCollector>.fromOpaque(info).takeUnretainedValue()
            var name: UnsafePointer<CChar>?
            guard CGPDFScannerPopName(scanner, &name), let name else { return }
            me.paintXObject(named: name, stream: CGPDFScannerGetContentStream(scanner))
        }
        // An inline image (BI … ID … EI) paints the unit square too.
        CGPDFOperatorTableSetCallback(t, "EI") { _, info in
            guard let info else { return }
            let me = Unmanaged<RasterCollector>.fromOpaque(info).takeUnretainedValue()
            me.regions.append(CGRect(x: 0, y: 0, width: 1, height: 1).applying(me.ctm))
        }
        return t
    }()

    func scan(_ stream: CGPDFContentStreamRef) {
        guard let table = Self.table else { return }
        let scanner = CGPDFScannerCreate(stream, table, Unmanaged.passUnretained(self).toOpaque())
        defer { CGPDFScannerRelease(scanner) }
        _ = CGPDFScannerScan(scanner)
    }

    private func paintXObject(named name: UnsafePointer<CChar>, stream: CGPDFContentStreamRef) {
        guard let object = CGPDFContentStreamGetResource(stream, "XObject", name) else { return }
        var xstream: CGPDFStreamRef?
        guard CGPDFObjectGetValue(object, .stream, &xstream), let xstream,
              let dict = CGPDFStreamGetDictionary(xstream) else { return }
        var subtype: UnsafePointer<CChar>?
        guard CGPDFDictionaryGetName(dict, "Subtype", &subtype), let subtype else { return }
        switch String(cString: subtype) {
        case "Image":
            regions.append(CGRect(x: 0, y: 0, width: 1, height: 1).applying(ctm))
        case "Form":
            guard depth < Self.maxFormDepth else { return }
            var resources: CGPDFDictionaryRef?
            guard CGPDFDictionaryGetDictionary(dict, "Resources", &resources), let resources else { return }
            var matrix = CGAffineTransform.identity
            var array: CGPDFArrayRef?
            if CGPDFDictionaryGetArray(dict, "Matrix", &array), let array, CGPDFArrayGetCount(array) == 6 {
                var v = [CGPDFReal](repeating: 0, count: 6)
                for i in 0..<6 { var n: CGPDFReal = 0; _ = CGPDFArrayGetNumber(array, i, &n); v[i] = n }
                matrix = CGAffineTransform(a: v[0], b: v[1], c: v[2], d: v[3], tx: v[4], ty: v[5])
            }
            let saved = ctm, savedStack = stack
            ctm = matrix.concatenating(ctm)
            depth += 1
            let child = CGPDFContentStreamCreateWithStream(xstream, resources, stream)
            scan(child)
            CGPDFContentStreamRelease(child)
            depth -= 1
            ctm = saved
            stack = savedStack
        default:
            return
        }
    }
}
#endif
