//
//  CaseOutgoingPreview.swift
//  Kalsmritikosh
//
//  Form standards §C (owner instructions 2026-12-12) — audience controls and the draft / review / issue events.
//  • The preview is of the ACTUAL outgoing package: the bytes as they would be written, read back for their file name,
//    document properties, headers and footers, hidden text and attachments, and each part checked for the work's
//    protected identities. A release rejected at the preview is recorded with its reason and leaves the saved draft as it
//    was (recoverable).
//  • A reviewed draft, a generated file, a decision recorded for someone else and an acknowledged filing are separate
//    events, each with who did it.
//

import Foundation
import PDFKit

public nonisolated struct CaseOutgoingPreview: Sendable, Equatable {
    public let fileName: String
    public let format: CaseIssuedFormat
    public let byteCount: Int
    /// Document properties (title, author, creator, subject, keywords, language).
    public let properties: [String: String]
    public let headersAndFooters: [String]
    public let hiddenText: [String]
    public let attachments: [String]
    /// The text a recipient reads.
    public let text: String
    /// The parts that name a protected identity (empty: clean).
    public let protectedFindings: [String]
    public let issuance: CaseIssuanceContext

    /// The preview as lines for the screen.
    public var lines: [String] {
        var o = [CaseContextText.text("issue.preview.file", "File name") + ": \(fileName)"]
        let r = issuance.recipient
        o.append(CaseContextText.text("issue.block.recipient", "Recipient") + ": " + r.kind.label + (r.name.map { " — \($0)" } ?? ""))
        for (k, v) in properties.sorted(by: { $0.key < $1.key }) { o.append(CaseContextText.text("issue.preview.property", "Property") + " \(k): \(v)") }
        for h in headersAndFooters { o.append(CaseContextText.text("issue.preview.headerFooter", "Header or footer") + ": \(h)") }
        o.append(CaseContextText.text("issue.preview.hidden", "Hidden text") + ": " + (hiddenText.isEmpty ? CaseContextText.text("issue.preview.none", "none") : hiddenText.joined(separator: "; ")))
        o.append(CaseContextText.text("issue.preview.attachments", "Attachments") + ": " + (attachments.isEmpty ? CaseContextText.text("issue.preview.none", "none") : attachments.joined(separator: "; ")))
        for f in protectedFindings { o.append(String(format: CaseContextText.text("issue.preview.protected", "A protected identity appears in: %@"), f)) }
        return o
    }
}

public nonisolated enum CaseOutgoingInspector {
    /// Read the package's own bytes as the recipient's software would.
    public static func inspect(_ data: Data, format: CaseIssuedFormat, fileName: String, text: String, protectedTerms: [String],
                               issuance: CaseIssuanceContext) -> CaseOutgoingPreview {
        var props: [String: String] = [:]
        var heads: [String] = []
        var hidden: [String] = []
        var attachments: [String] = []
        switch format {
        case .pdf:
            if let doc = PDFDocument(data: data) {
                for (k, v) in doc.documentAttributes ?? [:] {
                    guard let key = k as? String else { continue }
                    if let s = v as? String { props[key] = s } else if let a = v as? [String] { props[key] = a.joined(separator: ", ") }
                }
                if doc.pageCount > 1, let first = doc.page(at: 1)?.string?.components(separatedBy: "\n").first { heads.append(first) }
            }
            let raw = String(decoding: data, as: UTF8.self)
            if raw.contains("/EmbeddedFile") { attachments.append("/EmbeddedFile") }
            // Follow-up 4 — text drawn invisibly, too small, in the background's colour or outside the visible area.
            hidden += CaseOutgoingPDFHiddenText.findings(data).map(CaseOutgoingPDFHiddenText.line)
        case .docx:
            let zip = ZIPReader(data: data)
            let names = (try? zip.entries().map(\.name)) ?? []
            let known: Set<String> = ["[Content_Types].xml", "_rels/.rels", "docProps/core.xml", "word/document.xml", "word/_rels/document.xml.rels",
                                      "word/header1.xml", "word/footer1.xml"]
            attachments = names.filter { !known.contains($0) }
            if let core = try? zip.read("docProps/core.xml"), let s = String(data: core, encoding: .utf8) {
                for tag in ["dc:title", "dc:creator", "dc:subject", "cp:keywords", "dc:language", "cp:lastModifiedBy"] {
                    if let v = element(tag, in: s) { props[tag] = v }
                }
            }
            for part in ["word/header1.xml", "word/footer1.xml"] {
                if let d = try? zip.read(part), let s = String(data: d, encoding: .utf8) { heads.append(texts(in: s).joined()) }
            }
            if let d = try? zip.read("word/document.xml"), let s = String(data: d, encoding: .utf8) {
                // A run marked <w:vanish/> is hidden text.
                for run in s.components(separatedBy: "<w:r>").dropFirst() where run.contains("<w:vanish/>") { hidden += texts(in: run) }
            }
        case .markdown:
            break
        }
        let v = RedactionVerifier()
        var parts: [(String, String)] = [(CaseContextText.text("jrn.part.filename", "file name"), fileName), (CaseContextText.text("jrn.part.body", "body"), text)]
        for (k, val) in props { parts.append((CaseContextText.text("jrn.part.metadata", "metadata") + " " + k, val)) }
        for h in heads { parts.append((CaseContextText.text("issue.preview.headerFooter", "Header or footer"), h)) }
        for h in hidden { parts.append((CaseContextText.text("issue.preview.hidden", "Hidden text"), h)) }
        for a in attachments { parts.append((CaseContextText.text("jrn.part.attachment", "attachment"), a)) }
        let findings = parts.filter { !v.leaks(in: $0.1, protectedTerms: protectedTerms, artifact: $0.0).isEmpty }.map(\.0)
        return CaseOutgoingPreview(fileName: fileName, format: format, byteCount: data.count, properties: props, headersAndFooters: heads,
                                   hiddenText: hidden, attachments: attachments, text: text, protectedFindings: findings, issuance: issuance)
    }

    static func element(_ tag: String, in xml: String) -> String? {
        guard let a = xml.range(of: "<\(tag)>"), let b = xml.range(of: "</\(tag)>", range: a.upperBound..<xml.endIndex) else { return nil }
        return String(xml[a.upperBound..<b.lowerBound])
    }

    static func texts(in xml: String) -> [String] {
        xml.components(separatedBy: "<w:t").dropFirst().compactMap { piece in
            guard let open = piece.firstIndex(of: ">"), let close = piece.range(of: "</w:t>") else { return nil }
            return String(piece[piece.index(after: open)..<close.lowerBound])
        }
    }
}

// MARK: - Draft, review and issue events

public nonisolated struct CaseDocumentEvent: Sendable, Equatable {
    public enum Kind: String, Sendable, Equatable {
        /// A draft saved (a revision of the work).
        case drafted
        /// A reviewer's decision on the draft.
        case reviewed
        /// A decision made elsewhere and entered by someone else.
        case externalDecisionRecorded
        /// A file generated and recorded (an issue), to a recipient.
        case generated
        /// An external acknowledgment (a filing confirmed, a publication made).
        case acknowledged
    }
    public let kind: Kind
    /// Who did it (author, reviewer, recorder, issuer, the one who recorded the acknowledgment).
    public let by: String
    public let detail: String
    public let at: Date?
    public init(kind: Kind, by: String, detail: String, at: Date?) { self.kind = kind; self.by = by; self.detail = detail; self.at = at }
}

// MARK: - External acknowledgments and fields declared by the slices

extension ForensicScheduleRecord {
    /// Follow-up 1 — the expert report follows CPR Part 35 / PD 35 only when the engagement is commissioned for that forum.
    public func followsPrescribedForm(_ templateID: String) -> Bool? {
        templateID == "fa.expertReport" ? expertEngagement.map { $0.forum == .englandWalesPart35 } : nil
    }
}

extension SIUReferralRecord {
    /// Follow-up 1 — the submission worksheet follows the eFD-1 only when that form was chosen.
    public func followsPrescribedForm(_ templateID: String) -> Bool? {
        templateID == "siu.submission" ? submission.map { $0.form == .californiaEFD1 } : nil
    }

    /// The official submission's acknowledgment, once recorded with its evidence.
    public var externalEvents: [CaseDocumentEvent] {
        guard let c = submission?.confirmation else { return [] }
        return [CaseDocumentEvent(kind: .acknowledged, by: c.recordedBy, detail: c.acknowledgment + " — " + c.evidence, at: c.at)]
    }
}

extension FactCheckStory {
    /// Each publication, as recorded (the outlet's own acknowledgment that the revision went out).
    public var externalEvents: [CaseDocumentEvent] {
        publicationHistory.map { CaseDocumentEvent(kind: .acknowledged, by: $0.recordedBy, detail: "\($0.outlet), \($0.location), \($0.publishedAt)", at: nil) }
    }
}

extension PersonalDisputeRecord {
    /// The letter's material fields: what the sender supplied, what the app derived, and for an empty field which kind of
    /// absence the person recorded (unknown when nothing was said).
    public var fieldRecords: [CaseFieldRecord] {
        guard let l = letter else { return [] }
        let sender = l.senderName.isEmpty ? nil : l.senderName
        func f(_ key: String, _ v: String) -> CaseFieldRecord {
            let value = v.trimmingCharacters(in: .whitespaces).isEmpty ? nil : v
            let status = value == nil ? (l.fieldAvailability?[key] ?? .unknown) : .known
            return CaseFieldRecord(field: "letter.\(key)", value: value, availability: status, origin: .supplied, author: sender)
        }
        var o = [f("reference", l.reference), f("product", l.product), f("purchaseDate", l.purchaseDate), f("amount", l.amount)]
        if let r = refund {
            o.append(CaseFieldRecord(field: "refund.outstanding", value: r.currency + " " + NSDecimalNumber(decimal: r.outstanding).stringValue,
                                     origin: .derived, source: "requested − paid"))
        }
        return o
    }
}

// MARK: - Follow-up 4: hidden text in a PDF

/// Text a PDF holds that a reader of the page does not see: drawn invisibly (text render mode 3 or 7), too small to read
/// (under one point), in the colour of what lies behind it (white paper, or a filled rectangle drawn under it), or outside
/// the area it is clipped to or off the page. The page's content stream is read with CGPDFScanner (each text show with the
/// graphics and text state in force) and the words at that place are read back with PDFKit. Form XObjects are not entered
/// (the app's own PDFs draw none).
public nonisolated enum CaseOutgoingPDFHiddenText {
    public enum Reason: String, Sendable, Equatable {
        case invisible, tiny, sameColour, clipped
    }

    public struct Finding: Sendable, Equatable {
        public let page: Int
        public let reason: Reason
        public let text: String
    }

    public static func findings(_ data: Data) -> [Finding] {
        guard let doc = PDFDocument(data: data), let provider = CGDataProvider(data: data as CFData),
              let cg = CGPDFDocument(provider), cg.numberOfPages > 0 else { return [] }
        var out: [Finding] = []
        for n in 1...cg.numberOfPages {
            guard let page = cg.page(at: n), let kit = doc.page(at: n - 1) else { continue }
            let scan = PDFHiddenTextScan(pageBox: page.getBoxRect(.cropBox))
            scan.run(page)
            for hit in scan.hits {
                let words = kit.selection(for: hit.rect)?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let f = Finding(page: n, reason: hit.reason, text: words)
                if !out.contains(f) { out.append(f) }
            }
        }
        return out
    }

    /// One line per finding for the preview ("page 2, same colour as the background: …").
    public static func line(_ f: Finding) -> String {
        let why: String
        switch f.reason {
        case .invisible: why = CaseContextText.text("issue.hidden.invisible", "drawn invisibly")
        case .tiny: why = CaseContextText.text("issue.hidden.tiny", "too small to read")
        case .sameColour: why = CaseContextText.text("issue.hidden.colour", "the same colour as the background")
        case .clipped: why = CaseContextText.text("issue.hidden.clipped", "outside the visible area")
        }
        let words = f.text.isEmpty ? CaseContextText.text("issue.hidden.unread", "text not readable") : f.text
        return String(format: CaseContextText.text("issue.hidden.pdf", "page %1$lld, %2$@: %3$@"), f.page, why, words)
    }
}

/// The state the scanner keeps while it walks one page's content stream.
nonisolated final class PDFHiddenTextScan {
    struct Hit { let rect: CGRect; let reason: CaseOutgoingPDFHiddenText.Reason }
    struct Graphics {
        var ctm = CGAffineTransform.identity
        var fill: [CGFloat] = [0, 0, 0]
        var clip: CGRect?
    }

    let pageBox: CGRect
    var g = Graphics()
    var stack: [Graphics] = []
    var tm = CGAffineTransform.identity
    var tlm = CGAffineTransform.identity
    var fontSize: CGFloat = 0
    var leading: CGFloat = 0
    var renderMode = 0
    var pendingRect: CGRect?
    var clipPending = false
    /// Filled rectangles drawn so far (page space) with their colour: what lies behind later text.
    var backgrounds: [(rect: CGRect, colour: [CGFloat])] = []
    var hits: [Hit] = []

    init(pageBox: CGRect) { self.pageBox = pageBox }

    static func state(_ info: UnsafeMutableRawPointer?) -> PDFHiddenTextScan? {
        info.map { Unmanaged<PDFHiddenTextScan>.fromOpaque($0).takeUnretainedValue() }
    }

    static func numbers(_ s: CGPDFScannerRef, _ count: Int) -> [CGFloat]? {
        var out: [CGFloat] = []
        for _ in 0..<count {
            var v: CGPDFReal = 0
            guard CGPDFScannerPopNumber(s, &v) else { return nil }
            out.insert(CGFloat(v), at: 0)
        }
        return out
    }

    /// The operands of sc / scn: every number on the stack (a pattern name, if any, is ignored).
    static func allNumbers(_ s: CGPDFScannerRef) -> [CGFloat] {
        var out: [CGFloat] = []
        var v: CGPDFReal = 0
        while out.count < 4, CGPDFScannerPopNumber(s, &v) { out.insert(CGFloat(v), at: 0) }
        return out
    }

    static func rgb(_ c: [CGFloat]) -> [CGFloat] {
        switch c.count {
        case 1: return [c[0], c[0], c[0]]
        case 3: return c
        case 4: return [(1 - c[0]) * (1 - c[3]), (1 - c[1]) * (1 - c[3]), (1 - c[2]) * (1 - c[3])]
        default: return [0, 0, 0]
        }
    }

    static func matrix(_ n: [CGFloat]) -> CGAffineTransform { CGAffineTransform(a: n[0], b: n[1], c: n[2], d: n[3], tx: n[4], ty: n[5]) }

    func moveText(_ tx: CGFloat, _ ty: CGFloat) {
        tlm = CGAffineTransform(translationX: tx, y: ty).concatenating(tlm)
        tm = tlm
    }

    /// A text show of `bytes` bytes under the current state: hidden for one of four reasons, or not.
    func show(bytes: Int) {
        let m = tm.concatenating(g.ctm)
        let scale = sqrt(abs(m.a * m.d - m.b * m.c))
        let size = fontSize * scale
        let origin = CGPoint(x: m.tx, y: m.ty)
        let width = max(CGFloat(max(bytes, 1)) * max(size, 1) * 0.5, 2)
        let rect = CGRect(x: origin.x, y: origin.y - max(size, 2) * 0.25, width: width, height: max(size, 2) * 1.2)
        let reason: CaseOutgoingPDFHiddenText.Reason?
        if renderMode == 3 || renderMode == 7 {
            reason = .invisible
        } else if size < 1 {
            reason = .tiny
        } else if !pageBox.contains(origin) || (g.clip.map { !$0.contains(origin) } ?? false) {
            reason = .clipped
        } else {
            let behind = backgrounds.last { $0.rect.contains(origin) }?.colour ?? [1, 1, 1]
            let fill = Self.rgb(g.fill)
            reason = zip(fill, behind).allSatisfy { abs($0 - $1) < 0.06 } ? .sameColour : nil
        }
        if let reason { hits.append(Hit(rect: rect, reason: reason)) }
    }

    /// A path painted or ended: a pending clip takes effect; a filled rectangle becomes background.
    func endPath(filled: Bool) {
        if let r = pendingRect {
            let page = r.applying(g.ctm)
            if clipPending { g.clip = g.clip.map { $0.intersection(page) } ?? page }
            if filled { backgrounds.append((page, Self.rgb(g.fill))) }
        }
        pendingRect = nil
        clipPending = false
    }

    func run(_ page: CGPDFPage) {
        guard let table = CGPDFOperatorTableCreate() else { return }
        CGPDFOperatorTableSetCallback(table, "q") { _, i in
            guard let s = PDFHiddenTextScan.state(i) else { return }
            s.stack.append(s.g)
        }
        CGPDFOperatorTableSetCallback(table, "Q") { _, i in
            guard let s = PDFHiddenTextScan.state(i), let top = s.stack.popLast() else { return }
            s.g = top
        }
        CGPDFOperatorTableSetCallback(table, "cm") { sc, i in
            guard let s = PDFHiddenTextScan.state(i), let n = PDFHiddenTextScan.numbers(sc, 6) else { return }
            s.g.ctm = PDFHiddenTextScan.matrix(n).concatenating(s.g.ctm)
        }
        CGPDFOperatorTableSetCallback(table, "g") { sc, i in
            guard let s = PDFHiddenTextScan.state(i), let n = PDFHiddenTextScan.numbers(sc, 1) else { return }
            s.g.fill = n
        }
        CGPDFOperatorTableSetCallback(table, "rg") { sc, i in
            guard let s = PDFHiddenTextScan.state(i), let n = PDFHiddenTextScan.numbers(sc, 3) else { return }
            s.g.fill = n
        }
        CGPDFOperatorTableSetCallback(table, "k") { sc, i in
            guard let s = PDFHiddenTextScan.state(i), let n = PDFHiddenTextScan.numbers(sc, 4) else { return }
            s.g.fill = n
        }
        CGPDFOperatorTableSetCallback(table, "sc") { sc, i in
            guard let s = PDFHiddenTextScan.state(i) else { return }
            let n = PDFHiddenTextScan.allNumbers(sc)
            if !n.isEmpty { s.g.fill = n }
        }
        CGPDFOperatorTableSetCallback(table, "scn") { sc, i in
            guard let s = PDFHiddenTextScan.state(i) else { return }
            let n = PDFHiddenTextScan.allNumbers(sc)
            if !n.isEmpty { s.g.fill = n }
        }
        CGPDFOperatorTableSetCallback(table, "re") { sc, i in
            guard let s = PDFHiddenTextScan.state(i), let n = PDFHiddenTextScan.numbers(sc, 4) else { return }
            s.pendingRect = CGRect(x: n[0], y: n[1], width: n[2], height: n[3]).standardized
        }
        CGPDFOperatorTableSetCallback(table, "W") { _, i in PDFHiddenTextScan.state(i)?.clipPending = true }
        CGPDFOperatorTableSetCallback(table, "W*") { _, i in PDFHiddenTextScan.state(i)?.clipPending = true }
        CGPDFOperatorTableSetCallback(table, "n") { _, i in PDFHiddenTextScan.state(i)?.endPath(filled: false) }
        CGPDFOperatorTableSetCallback(table, "f") { _, i in PDFHiddenTextScan.state(i)?.endPath(filled: true) }
        CGPDFOperatorTableSetCallback(table, "F") { _, i in PDFHiddenTextScan.state(i)?.endPath(filled: true) }
        CGPDFOperatorTableSetCallback(table, "f*") { _, i in PDFHiddenTextScan.state(i)?.endPath(filled: true) }
        CGPDFOperatorTableSetCallback(table, "B") { _, i in PDFHiddenTextScan.state(i)?.endPath(filled: true) }
        CGPDFOperatorTableSetCallback(table, "S") { _, i in PDFHiddenTextScan.state(i)?.endPath(filled: false) }
        CGPDFOperatorTableSetCallback(table, "BT") { _, i in
            guard let s = PDFHiddenTextScan.state(i) else { return }
            s.tm = .identity; s.tlm = .identity
        }
        CGPDFOperatorTableSetCallback(table, "Tf") { sc, i in
            guard let s = PDFHiddenTextScan.state(i) else { return }
            var v: CGPDFReal = 0
            if CGPDFScannerPopNumber(sc, &v) { s.fontSize = CGFloat(v) }
        }
        CGPDFOperatorTableSetCallback(table, "Tr") { sc, i in
            guard let s = PDFHiddenTextScan.state(i) else { return }
            var v: CGPDFInteger = 0
            if CGPDFScannerPopInteger(sc, &v) { s.renderMode = v }
        }
        CGPDFOperatorTableSetCallback(table, "TL") { sc, i in
            guard let s = PDFHiddenTextScan.state(i), let n = PDFHiddenTextScan.numbers(sc, 1) else { return }
            s.leading = n[0]
        }
        CGPDFOperatorTableSetCallback(table, "Tm") { sc, i in
            guard let s = PDFHiddenTextScan.state(i), let n = PDFHiddenTextScan.numbers(sc, 6) else { return }
            s.tlm = PDFHiddenTextScan.matrix(n); s.tm = s.tlm
        }
        CGPDFOperatorTableSetCallback(table, "Td") { sc, i in
            guard let s = PDFHiddenTextScan.state(i), let n = PDFHiddenTextScan.numbers(sc, 2) else { return }
            s.moveText(n[0], n[1])
        }
        CGPDFOperatorTableSetCallback(table, "TD") { sc, i in
            guard let s = PDFHiddenTextScan.state(i), let n = PDFHiddenTextScan.numbers(sc, 2) else { return }
            s.leading = -n[1]; s.moveText(n[0], n[1])
        }
        CGPDFOperatorTableSetCallback(table, "T*") { _, i in
            guard let s = PDFHiddenTextScan.state(i) else { return }
            s.moveText(0, -s.leading)
        }
        CGPDFOperatorTableSetCallback(table, "Tj") { sc, i in
            guard let s = PDFHiddenTextScan.state(i) else { return }
            var str: CGPDFStringRef?
            let n = CGPDFScannerPopString(sc, &str) ? (str.map { CGPDFStringGetLength($0) } ?? 0) : 0
            s.show(bytes: n)
        }
        CGPDFOperatorTableSetCallback(table, "'") { sc, i in
            guard let s = PDFHiddenTextScan.state(i) else { return }
            var str: CGPDFStringRef?
            let n = CGPDFScannerPopString(sc, &str) ? (str.map { CGPDFStringGetLength($0) } ?? 0) : 0
            s.moveText(0, -s.leading)
            s.show(bytes: n)
        }
        CGPDFOperatorTableSetCallback(table, "\"") { sc, i in
            guard let s = PDFHiddenTextScan.state(i) else { return }
            var str: CGPDFStringRef?
            let n = CGPDFScannerPopString(sc, &str) ? (str.map { CGPDFStringGetLength($0) } ?? 0) : 0
            s.moveText(0, -s.leading)
            s.show(bytes: n)
        }
        CGPDFOperatorTableSetCallback(table, "TJ") { sc, i in
            guard let s = PDFHiddenTextScan.state(i) else { return }
            var array: CGPDFArrayRef?
            var bytes = 0
            if CGPDFScannerPopArray(sc, &array), let array {
                for k in 0..<CGPDFArrayGetCount(array) {
                    var str: CGPDFStringRef?
                    if CGPDFArrayGetString(array, k, &str), let str { bytes += CGPDFStringGetLength(str) }
                }
            }
            s.show(bytes: bytes)
        }
        let stream = CGPDFContentStreamCreateWithPage(page)
        let info = Unmanaged.passUnretained(self).toOpaque()
        let scanner = CGPDFScannerCreate(stream, table, info)
        _ = CGPDFScannerScan(scanner)
        CGPDFScannerRelease(scanner)
        CGPDFContentStreamRelease(stream)
        CGPDFOperatorTableRelease(table)
    }
}
