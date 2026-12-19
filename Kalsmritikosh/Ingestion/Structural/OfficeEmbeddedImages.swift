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

import Foundation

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
    static func warning(prefix: String, bodyCount: Int, decorativeCount: Int) -> ParserWarning? {
        let total = bodyCount + decorativeCount
        guard total > 0 else { return nil }
        let noun = total == 1 ? "1 embedded picture was" : "\(total) embedded pictures were"
        return ParserWarning(severity: bodyCount > 0 ? .warning : .info, code: "\(prefix).embedded_images_unexamined",
                             message: "\(noun) not examined: their content has not been read. Open the original to look at them.")
    }
}
