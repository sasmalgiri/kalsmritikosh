//
//  OfficeEmbeddedImages.swift
//  Kalsmritikosh
//
//  Evidence-reading program W3 (owner 2026-12-18, OCR brief §2) — pictures inside Word, PowerPoint and Excel files (a
//  scanned signature page pasted into a letter, a photographed receipt on a slide, a stamp in a sheet) used to vanish:
//  the parsers read only the text runs. They are now inventoried as `.image` blocks with their place (paragraph, slide
//  and picture, sheet and anchor cell) and marked UNEXAMINED — their content has not been read, and the document says
//  so — rather than counted as covered. Pure OOXML relationship parsing; no third-party code.
//
//  Format coverage D11 (2026-12-21) — the pictures are now READ. Each picture file in the package's media folder
//  (word/media, xl/media, ppt/media) that text recognition can read is taken out by the content loader and read as its
//  own document, with the Office file as its parent (relation `embedded`, like an email's attachment): the same picture
//  reader as a scan or photo (Vision, in the case's reading languages, the wrong-language re-read, the size policy with
//  "Read anyway", the page account), and its recognised lines go to "Scan readings to check". One `plan` decides, for the
//  loader and the structural parser alike (same bytes, same answer), which pictures are read: a picture text recognition
//  cannot read (EMF, WMF, SVG, bytes no picture decoder opens), and every picture past the first `maxPicturesRead`, stays
//  unexamined and is counted as "not read"; a tiny decorative one (below the size read automatically: a logo, a bullet)
//  is not taken out and is recorded as skipped for its size.
//

import Foundation
import os
#if canImport(ImageIO)
import ImageIO
#endif

nonisolated enum OfficeEmbeddedImages {
    /// The attribute naming whether an embedded image's content was read.
    static let examinationKey = "examination"
    static let unexamined = "unexamined"

    struct Relationship: Equatable, Sendable {
        let id: String
        let type: String
        let target: String
        let external: Bool
    }

    /// The relationships part for a package part ("word/document.xml" → "word/_rels/document.xml.rels").
    static func relsPath(for part: String) -> String {
        let ns = part as NSString
        let dir = ns.deletingLastPathComponent
        let name = ns.lastPathComponent
        return dir.isEmpty ? "_rels/\(name).rels" : "\(dir)/_rels/\(name).rels"
    }

    /// The relationships of a .rels part, by id.
    static func relationships(_ xml: String) -> [String: Relationship] {
        var out: [String: Relationship] = [:]
        var cursor = xml.startIndex
        while let open = xml.range(of: "<Relationship ", range: cursor..<xml.endIndex),
              let close = xml.range(of: ">", range: open.upperBound..<xml.endIndex) {
            let tag = String(xml[open.upperBound..<close.lowerBound])
            if let id = attribute("Id", in: tag), let target = attribute("Target", in: tag) {
                out[id] = Relationship(id: id, type: attribute("Type", in: tag) ?? "", target: target,
                                       external: attribute("TargetMode", in: tag) == "External")
            }
            cursor = close.upperBound
        }
        return out
    }

    /// One attribute's value in a tag body (`name="value"` or `name='value'`), entity-decoded for &amp;.
    static func attribute(_ name: String, in tag: String) -> String? {
        for quote in ["\"", "'"] {
            guard let start = tag.range(of: " \(name)=\(quote)") ?? (tag.hasPrefix("\(name)=\(quote)") ? tag.range(of: "\(name)=\(quote)") : nil),
                  let end = tag.range(of: quote, range: start.upperBound..<tag.endIndex) else { continue }
            return String(tag[start.upperBound..<end.lowerBound]).replacingOccurrences(of: "&amp;", with: "&")
        }
        return nil
    }

    /// A relationship target resolved against the folder of the part that holds it ("../media/a.png" from
    /// "ppt/slides/slide1.xml" → "ppt/media/a.png"; an absolute "/word/media/a.png" → "word/media/a.png").
    static func resolve(target: String, from part: String) -> String {
        if target.hasPrefix("/") { return String(target.dropFirst()) }
        var components = (part as NSString).deletingLastPathComponent.split(separator: "/").map(String.init)
        for piece in target.split(separator: "/").map(String.init) {
            if piece == ".." { if !components.isEmpty { components.removeLast() } } else if piece != "." { components.append(piece) }
        }
        return components.joined(separator: "/")
    }

    static func isImage(_ r: Relationship) -> Bool { r.type.hasSuffix("/image") }

    /// The relationship ids of pictures in a part, in document order (`<a:blip r:embed=…>`, legacy `<v:imagedata r:id=…>`).
    static func pictureIDs(in xml: String) -> [String] {
        var ids: [String] = []
        var cursor = xml.startIndex
        while cursor < xml.endIndex {
            let blip = xml.range(of: "<a:blip ", range: cursor..<xml.endIndex)
            let legacy = xml.range(of: "<v:imagedata ", range: cursor..<xml.endIndex)
            guard let open = [blip, legacy].compactMap({ $0 }).min(by: { $0.lowerBound < $1.lowerBound }),
                  let close = xml.range(of: ">", range: open.upperBound..<xml.endIndex) else { break }
            let tag = String(xml[open.upperBound..<close.lowerBound])
            if let id = attribute("r:embed", in: tag) ?? attribute("r:id", in: tag) { ids.append(id) }
            cursor = close.upperBound
        }
        return ids
    }

    // MARK: - D11: which pictures are read

    /// An embedded picture read as its own document.
    static let readAsOwnDocument = "readAsOwnDocument"
    /// An embedded picture below the size read automatically (not taken out; a decorative logo or bullet).
    static let skippedTooSmall = "skippedTooSmall"
    /// Why an unexamined picture was not read (`notReadReason`).
    static let notReadReasonKey = "notReadReason"
    /// The name of the document a picture was read as (`readAs`).
    static let readAsKey = "readAs"
    /// Picture kinds text recognition reads (the image reader's formats).
    static let readableExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "bmp", "tif", "tiff", "heic", "webp"]
    /// At most this many pictures of one file are read (the rest stay unexamined, counted as not read).
    static let maxPicturesRead = 40
    /// A picture larger than this is not taken out (counted as not read).
    static let maxPictureBytes = 50_000_000

    /// What becomes of one picture file of the package.
    enum Disposition: Equatable, Sendable {
        /// Read as its own document, the `n`th picture read (1-based).
        case read(Int)
        /// Below the size read automatically.
        case tooSmall
        /// Not read: a kind text recognition does not read, bytes no picture decoder opens, too large, or past the limit.
        case notRead(reason: String)

        static let kindNotRead = "kindNotRead"
        static let couldNotOpen = "couldNotOpen"
        static let tooLarge = "tooLarge"
        static let overLimit = "overLimit"
    }

    /// The picture files of a package (entries under `mediaPrefix` that are pictures), sorted.
    static func mediaPictures(entries: [String], mediaPrefix: String) -> [String] {
        Array(Set(entries.filter { $0.hasPrefix(mediaPrefix) && !$0.hasSuffix("/") && mime($0).hasPrefix("image/") })).sorted()
    }

    /// The disposition of every picture file (`pictures`, sorted), deterministic for the same bytes. `size` gives an
    /// entry's uncompressed size (nil: unknown); `read` its bytes.
    static func plan(pictures: [String], size: (String) -> Int?, read: (String) throws -> Data) -> [String: Disposition] {
        var out: [String: Disposition] = [:]
        var n = 0
        for path in pictures.sorted() {
            // Release list A7 (2026-12-22): an SVG picture that carries text (a chart's labels, a diagram's boxes) is read
            // as its own document — its text elements, by the XML reader (SVG mode); one without text stays not read.
            if (path as NSString).pathExtension.lowercased() == "svg" {
                if let bytes = size(path), bytes > maxPictureBytes { out[path] = .notRead(reason: Disposition.tooLarge); continue }
                guard n < maxPicturesRead else { out[path] = .notRead(reason: Disposition.overLimit); continue }
                guard let data = try? read(path), svgHasText(data) else { out[path] = .notRead(reason: Disposition.kindNotRead); continue }
                n += 1
                out[path] = .read(n)
                continue
            }
            guard readableExtensions.contains((path as NSString).pathExtension.lowercased()) else {
                out[path] = .notRead(reason: Disposition.kindNotRead); continue
            }
            if let bytes = size(path), bytes > maxPictureBytes { out[path] = .notRead(reason: Disposition.tooLarge); continue }
            guard n < maxPicturesRead else { out[path] = .notRead(reason: Disposition.overLimit); continue }
            let data: Data
            do { data = try read(path) } catch {
                KalsmritikoshLog.ingestion.error("An embedded picture could not be taken out: \(String(describing: error), privacy: .public)")
                out[path] = .notRead(reason: Disposition.couldNotOpen); continue
            }
            guard let (w, h) = pixelSize(data) else { out[path] = .notRead(reason: Disposition.couldNotOpen); continue }
            if ImageOCRPolicy.tooSmall(width: w, height: h) { out[path] = .tooSmall; continue }
            n += 1
            out[path] = .read(n)
        }
        return out
    }

    /// Whether an SVG picture shows text (what the XML reader's SVG mode reads: text elements, title, description).
    static func svgHasText(_ data: Data) -> Bool {
        StructuredTextStructuralParser.xmlElementTexts(data).texts.contains { !$0.text.isEmpty }
    }

    /// Windows drawings (EMF / WMF, and their compressed forms) — vector pictures this app does not read.
    static let windowsDrawingExtensions: Set<String> = ["emf", "wmf", "emz", "wmz"]

    /// A picture's pixel size from its header (nil: no picture decoder opens it).
    static func pixelSize(_ data: Data) -> (Int, Int)? {
        #if canImport(ImageIO)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
              let w = props[kCGImagePropertyPixelWidth as String] as? Int,
              let h = props[kCGImagePropertyPixelHeight as String] as? Int else { return nil }
        return (w, h)
        #else
        return nil
        #endif
    }

    /// The name of the document the `n`th read picture becomes ("letter.docx picture 1.png").
    static func childFilename(parent: String, index: Int, path: String) -> String {
        let ext = (path as NSString).pathExtension.lowercased()
        return SafeFilename.sanitize("\(parent) picture \(index).\(ext.isEmpty ? "png" : ext)")
    }

    /// The content loader's part: take out the pictures the plan reads into a fresh staging folder; their URLs, in
    /// plan order, go under `embeddedPartURLsMetaKey` (the ingest reads each as a child document).
    static func stagePictures(zip: ZIPReader, entries: [ZIPEntry], mediaPrefix: String, parent: String) -> [URL] {
        let sizes = Dictionary(entries.map { ($0.name, $0.uncompressedSize) }) { a, _ in a }
        let plan = plan(pictures: mediaPictures(entries: entries.map(\.name), mediaPrefix: mediaPrefix),
                        size: { sizes[$0] }, read: { try zip.read($0) })
        let reads = plan.compactMap { path, d -> (Int, String)? in if case .read(let n) = d { return (n, path) }; return nil }.sorted { $0.0 < $1.0 }
        guard !reads.isEmpty else { return [] }
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kalsmritikosh-embedded-pictures", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        do { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) } catch {
            KalsmritikoshLog.ingestion.error("Embedded pictures folder could not be made: \(error.localizedDescription, privacy: .public)")
            return []
        }
        var urls: [URL] = []
        for (n, path) in reads {
            let url = dir.appendingPathComponent(childFilename(parent: parent, index: n, path: path))
            do { try zip.read(path).write(to: url, options: .atomic); urls.append(url) } catch {
                KalsmritikoshLog.ingestion.error("An embedded picture could not be staged: \(String(describing: error), privacy: .public)")
            }
        }
        return urls
    }

    /// The content loader's metadata for the pictures it staged (empty when none).
    static func stagedMetadata(zip: ZIPReader, entries: [ZIPEntry], mediaPrefix: String, parent: String) -> [String: AnyCodable] {
        guard let json = EmailLoader.encodeAttachmentURLs(stagePictures(zip: zip, entries: entries, mediaPrefix: mediaPrefix, parent: parent))
        else { return [:] }
        return [embeddedPartURLsMetaKey: AnyCodable(.string(json))]
    }

    /// Metadata key under which a content loader lists the embedded parts it staged (read as child documents with the
    /// relation `embedded`).
    static let embeddedPartURLsMetaKey = "d11_embeddedPartURLs"

    /// The attributes an embedded picture's block carries: unexamined (not read, with the reason), read as its own
    /// document (with that document's name), or skipped for its size.
    static func attributes(target: String, part: String, relationID: String?, placement: String,
                           disposition: Disposition?, parent: String) -> [String: AnyCodable] {
        var a = attributes(target: target, part: part, relationID: relationID, placement: placement)
        switch disposition {
        case .read(let n)?:
            a[examinationKey] = AnyCodable(.string(readAsOwnDocument))
            a[readAsKey] = AnyCodable(.string(childFilename(parent: parent, index: n, path: target)))
        case .tooSmall?:
            a[examinationKey] = AnyCodable(.string(skippedTooSmall))
        case .notRead(let reason)?:
            a[notReadReasonKey] = AnyCodable(.string(reason))
        case nil:
            a[notReadReasonKey] = AnyCodable(.string(target.isEmpty ? Disposition.couldNotOpen : Disposition.kindNotRead))
        }
        return a
    }

    /// Whether a picture with this disposition stays unexamined (not read): no disposition (not in the media folder) or
    /// not read.
    static func countsAsNotRead(_ d: Disposition?) -> Bool {
        switch d {
        case .read?, .tooSmall?: return false
        case .notRead?, nil: return true
        }
    }

    /// Whether a picture block counts as "not read" (unexamined).
    static func isUnexamined(_ attributes: [String: AnyCodable]) -> Bool {
        attributes[examinationKey] == AnyCodable(.string(unexamined))
    }

    /// The attributes an unexamined image block carries.
    static func attributes(target: String, part: String, relationID: String?, placement: String) -> [String: AnyCodable] {
        var a: [String: AnyCodable] = [
            examinationKey: AnyCodable(.string(unexamined)),
            "target": AnyCodable(.string(target)),
            "part": AnyCodable(.string(part)),
            "placement": AnyCodable(.string(placement)),
            "mime": AnyCodable(.string(mime(target)))
        ]
        if let relationID { a["relationID"] = AnyCodable(.string(relationID)) }
        return a
    }

    static func mime(_ path: String) -> String {
        switch (path as NSString).pathExtension.lowercased() {
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "tif", "tiff": return "image/tiff"
        case "bmp": return "image/bmp"
        case "emf": return "image/emf"
        case "wmf": return "image/wmf"
        case "svg": return "image/svg+xml"
        default: return "application/octet-stream"
        }
    }

    /// Media files in the package no placed picture refers to (kept in the inventory too: they are content).
    static func unplacedMedia(entries: [String], mediaPrefix: String, placed: Set<String>) -> [String] {
        entries.filter { $0.hasPrefix(mediaPrefix) && !$0.hasSuffix("/") && !placed.contains($0) }.sorted()
    }

    /// The warning for unexamined images: a warning (the document is partial) when a picture sits in the body, slides or
    /// sheets; information only when all of them are in page headers/footers (letterhead logos).
    /// Release list A7 (2026-12-22): the reason is said plainly — Windows drawings (EMF / WMF) by name, the others (an SVG
    /// with no text, a picture past the per-file limit, too large, or one no decoder opens) as such. `plan` is the file's
    /// picture plan (empty: the reason is not known).
    static func warning(prefix: String, bodyCount: Int, decorativeCount: Int, plan: [String: Disposition] = [:]) -> ParserWarning? {
        let total = bodyCount + decorativeCount
        guard total > 0 else { return nil }
        let noun = total == 1 ? "1 embedded picture was" : "\(total) embedded pictures were"
        let drawings = plan.filter { path, d in
            countsAsNotRead(d) && windowsDrawingExtensions.contains((path as NSString).pathExtension.lowercased())
        }.count
        let why: String
        if drawings > 0, drawings >= total {
            why = "Windows drawings (EMF or WMF), which this app does not read"
        } else if drawings > 0 {
            why = "\(drawings) of them Windows drawings (EMF or WMF), which this app does not read; the others past the number read per file, too large, or not a picture the Mac opens"
        } else {
            why = "a kind of picture this app does not read, or more pictures than are read per file"
        }
        return ParserWarning(severity: bodyCount > 0 ? .warning : .info, code: "\(prefix).embedded_images_unexamined",
                             message: "\(noun) not read (\(why)). Open the original to look at them.")
    }
}
