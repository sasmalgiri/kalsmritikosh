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

extension SIUReferralRecord {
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
