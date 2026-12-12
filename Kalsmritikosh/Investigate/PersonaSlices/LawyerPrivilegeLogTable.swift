//
//  LawyerPrivilegeLogTable.swift
//  Kalsmritikosh
//
//  Form standards §B2 (owner instructions 2026-12-12) — the privilege review's printed log keeps the original metadata
//  the full privilege log studio collects (PrivilegeLog.swift: date, type, author, recipients, CC, Bates/control
//  number, description) through the review adapter, each in its own field, with configurable columns, the categories
//  agreed for the matter, a neutral description kept apart from the basis, a disposition and related documents. A
//  migration from a saved log is reconciled field by field: every source field is retained, suppressed (a restricted
//  person, a column the matter does not print) or changed since, with the reason. The FRCP 26(b)(5) benchmark asks for
//  enough to assess the claim without revealing its substance; it prescribes no single table, so the columns are the
//  matter's choice.
//

import Foundation

/// A column of the printed privilege log.
public nonisolated enum PrivilegeLogColumn: String, Codable, Sendable, CaseIterable {
    case number, document, control, date, type, author, recipients, cc, description, basis, disposition, related

    public var label: String {
        switch self {
        case .number: return CaseContextText.text("slice.law.col.number", "No.")
        case .document: return CaseContextText.text("slice.law.col.document", "Document")
        case .control: return CaseContextText.text("slice.law.col.control", "Control no.")
        case .date: return CaseContextText.text("slice.law.col.date", "Date")
        case .type: return CaseContextText.text("slice.law.col.type", "Type")
        case .author: return CaseContextText.text("slice.law.col.author", "Author (role)")
        case .recipients: return CaseContextText.text("slice.law.col.recipients", "Recipients")
        case .cc: return CaseContextText.text("slice.law.col.cc", "CC")
        case .description: return CaseContextText.text("slice.law.col.description", "Description")
        case .basis: return CaseContextText.text("slice.law.col.basis", "Basis")
        case .disposition: return CaseContextText.text("slice.law.col.disposition", "Disposition")
        case .related: return CaseContextText.text("slice.law.col.related", "Related documents")
        }
    }

    static func blankToNil(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

/// What happens to the document.
public nonisolated enum PrivilegeDisposition: String, Codable, Sendable, CaseIterable {
    case withheldInFull, producedRedacted, produced
    public var label: String {
        switch self {
        case .withheldInFull: return CaseContextText.text("slice.law.disp.withheld", "Withheld in full")
        case .producedRedacted: return CaseContextText.text("slice.law.disp.redacted", "Produced with redactions")
        case .produced: return CaseContextText.text("slice.law.disp.produced", "Produced")
        }
    }
}

/// A category agreed for this matter (a protocol or an order), with whom and when it was agreed.
public nonisolated struct PrivilegeAgreedCategory: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var label: String
    public var agreedWith: String
    public var agreedOn: String
    public init(label: String, agreedWith: String, agreedOn: String) {
        self.id = "agreed." + UUID().uuidString.prefix(8).lowercased()
        self.label = label; self.agreedWith = agreedWith; self.agreedOn = agreedOn
    }
}

/// One source field of a migrated log entry and what became of it.
public nonisolated struct PrivilegeFieldReconciliation: Sendable, Equatable {
    public enum Status: Sendable, Equatable { case retained, suppressed(String), changed(String) }
    public let entry: Int
    public let field: PrivilegeLogColumn
    public let sourceValue: String
    public let status: Status
}

extension PrivilegeReview {
    /// Add a category agreed for this matter (refused without its label, with whom and when).
    public mutating func agreeCategory(label: String, agreedWith: String, agreedOn: String) throws -> PrivilegeAgreedCategory {
        let parts = [label, agreedWith, agreedOn].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !parts.contains(where: \.isEmpty) else {
            throw PersonaWorkError.invalid(CaseContextText.text("slice.law.agreed.needed", "Name the category, with whom it was agreed and when."))
        }
        let c = PrivilegeAgreedCategory(label: parts[0], agreedWith: parts[1], agreedOn: parts[2])
        agreedCategories = (agreedCategories ?? []) + [c]
        return c
    }

    /// The columns printed, in order.
    public var printedColumns: [PrivilegeLogColumn] { columns ?? PrivilegeLogColumn.allCases }

    /// Names a neutral description must not contain: the item's withheld attachments and restricted people.
    func protectedNames(_ i: PrivilegeReviewItem) -> [String] {
        i.attachments.filter { scheme.isWithheld($0.classification) }.map(\.name)
            + i.recipients.filter(\.restricted).map(\.name) + (i.cc ?? []).filter(\.restricted).map(\.name)
    }

    /// Form standards §B2 — descriptions that name something withheld (they are not neutral).
    public var descriptionLeaks: [String] {
        items.compactMap { i in
            let d = (i.neutralDescription ?? "").lowercased()
            guard !d.isEmpty, let hit = protectedNames(i).first(where: { d.contains($0.lowercased()) }) else { return nil }
            return String(format: CaseContextText.text("slice.law.leak", "The description of “%1$@” names “%2$@”, which is withheld."), i.documentName, hit)
        }
    }

    /// Form standards §B2 — every field of every entry of the saved log, and what the printed log does with it.
    public func reconcile(with log: PrivilegeLog) -> [PrivilegeFieldReconciliation] {
        var out: [PrivilegeFieldReconciliation] = []
        let shown = Set(printedColumns)
        for (n, e) in log.entries.enumerated() {
            guard let item = items.first(where: { $0.migratedFrom == e.id }) else {
                out.append(PrivilegeFieldReconciliation(entry: n + 1, field: .document, sourceValue: e.bates,
                                                        status: .suppressed(CaseContextText.text("slice.law.rec.missing", "entry not in the review"))))
                continue
            }
            func one(_ f: PrivilegeLogColumn, _ source: String, _ now: String?, restricted: Bool = false) {
                guard !source.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                let status: PrivilegeFieldReconciliation.Status
                if restricted { status = .suppressed(CaseContextText.text("slice.law.rec.restricted", "person withheld from the log")) }
                else if !shown.contains(f) { status = .suppressed(CaseContextText.text("slice.law.rec.column", "column not printed for this matter")) }
                else if (now ?? "") != source.trimmingCharacters(in: .whitespaces) { status = .changed(now ?? "") }
                else { status = .retained }
                out.append(PrivilegeFieldReconciliation(entry: n + 1, field: f, sourceValue: source, status: status))
            }
            one(.date, e.date, item.documentDate)
            one(.type, e.docType, item.documentType)
            one(.author, e.author, item.author)
            one(.control, e.bates, item.controlNumber)
            one(.description, e.descriptionText, item.neutralDescription)
            one(.basis, e.privilege.code, item.classification)
            for r in Self.people(e.recipients) {
                let now = item.recipients.first { $0.name == r.name }
                one(.recipients, r.name, now?.name, restricted: now?.restricted == true)
            }
            for r in Self.people(e.cc) {
                let now = item.cc?.first { $0.name == r.name }
                one(.cc, r.name, now?.name, restricted: now?.restricted == true)
            }
        }
        return out
    }
}

/// The printed log's parts.
nonisolated enum PrivilegeLogTable {
    static func cell(_ s: String?) -> String {
        let t = (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "—" : t.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ")
    }

    static func people(_ list: [PrivilegeRecipient]) -> String {
        let open = list.filter { !$0.restricted }.map(\.name)
        let hidden = list.filter(\.restricted).count
        var parts = open
        if hidden > 0 { parts.append(String(format: CaseContextText.text("slice.law.restricted", "%lld recipient(s) withheld"), hidden)) }
        return parts.joined(separator: "; ")
    }

    static func value(_ c: PrivilegeLogColumn, _ i: PrivilegeReviewItem, number: Int, in r: PrivilegeReview) -> String {
        switch c {
        case .number: return "\(number)"
        case .document: return i.documentName
        case .control: return i.controlNumber ?? ""
        case .date: return i.documentDate ?? ""
        case .type: return i.documentType ?? ""
        case .author:
            guard let a = i.author else { return "" }
            return i.authorRole.map { a + " (" + $0 + ")" } ?? a
        case .recipients: return people(i.recipients)
        case .cc: return people(i.cc ?? [])
        case .description: return i.neutralDescription ?? ""
        case .basis:
            let label = r.label(of: i.classification) ?? CaseContextText.text("slice.law.unclassified", "Not yet classified")
            guard !i.reason.isEmpty, i.reason != i.neutralDescription else { return label }
            return label + " — " + i.reason
        case .disposition: return i.disposition?.label ?? ""
        case .related: return (i.relatedDocuments ?? []).joined(separator: "; ")
        }
    }

    static func table(_ r: PrivilegeReview) -> String {
        let cols = r.printedColumns
        guard !r.items.isEmpty, !cols.isEmpty else { return "" }
        var o = "| " + cols.map(\.label).joined(separator: " | ") + " |\n"
        o += "|" + cols.map { _ in "---|" }.joined() + "\n"
        for (n, i) in r.items.enumerated() {
            o += "| " + cols.map { cell(value($0, i, number: n + 1, in: r)) }.joined(separator: " | ") + " |\n"
        }
        return o + "\n"
    }

    static func agreedLegend(_ r: PrivilegeReview) -> String {
        guard let agreed = r.agreedCategories, !agreed.isEmpty else { return "" }
        var o = "**" + CaseContextText.text("slice.law.agreed", "Categories agreed for this matter") + ":**\n"
        for c in agreed {
            o += "- " + c.label + " — " + String(format: CaseContextText.text("slice.law.agreed.with", "agreed with %1$@ on %2$@"), c.agreedWith, c.agreedOn) + "\n"
        }
        return o + "\n"
    }

    /// Per entry: further review, attachments (a withheld one by its category and reason only) and the redacted copy.
    static func notes(_ r: PrivilegeReview) -> String {
        var o = ""
        for (n, i) in r.items.enumerated() {
            var lines: [String] = []
            if i.furtherReview { lines.append(CaseContextText.text("slice.law.further", "flagged for further review")) }
            for a in i.attachments {
                if r.scheme.isWithheld(a.classification) {
                    let label = r.label(of: a.classification) ?? a.classification
                    lines.append(CaseContextText.text("slice.law.attachmentWithheld", "Attachment withheld") + ": " + label + " — " + a.reason)
                } else {
                    lines.append(CaseContextText.text("slice.law.attachment", "Attachment") + ": " + a.name)
                }
            }
            if let c = r.redactedCopies.first(where: { $0.itemID == i.id }) {
                let state = c.validated ? CaseContextText.text("slice.law.copyValid", "Outgoing redacted copy validated")
                                        : CaseContextText.text("slice.law.copyInvalid", "Outgoing redacted copy FAILED validation")
                lines.append(state + " (SHA-256 \(c.sha256.prefix(12))…)")
            }
            guard !lines.isEmpty else { continue }
            o += "\(n + 1). **\(i.documentName)**\n" + lines.map { "   - " + $0 + "\n" }.joined()
        }
        guard !o.isEmpty else { return "" }
        return "## " + CaseContextText.text("slice.law.notes", "Notes per entry") + "\n" + o
    }
}
