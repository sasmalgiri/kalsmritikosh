//
//  CaseMapFoundNameReview.swift
//  Kalsmritikosh
//
//  CS6 (owner instructions 2026-12-10, Deep Engineering §8.5) — names found in a case's documents are CANDIDATES, never
//  confirmed identities. The GUI walk's supplier-payment fixture drew "Bank transfer" and "Bill" as found names: the
//  document reader took transaction words for names. Two guards, both on the candidate side only:
//    • a conservative filter: a "name" made only of transaction and document words ("Bank transfer", "Bill", "Invoice"),
//      months or weekdays, or with no capital letter where its script has capitals, is set aside (counted, not drawn);
//    • "Not a name": a person's decision about one candidate, recorded append-only in the case's dismissals
//      (v229 case_map_link_dismissals, link id "notAName|<entity>") with who, when and why — the ledger's entity and its
//      mentions are never changed or deleted, and "Show again" records the restoring after it.
//  A candidate becomes a person of the case only through "Add to the case" (a person's act, logged like any other).
//

import Foundation

public nonisolated enum CaseMapFoundNameReview {
    /// The dismissal row's link id prefix and type word for "Not a name".
    public static let linkPrefix = "notAName|"
    public static let typeWord = "notAName"
    /// The reason recorded when the map's "Not a name" is used (stored in English, like every stored reason).
    public static let mapReason = "Marked “Not a name” on the case map"

    /// The dismissal's link id for one ledger entity (the found-name card's record id).
    public static func dismissalID(entity recordID: String) -> String { linkPrefix + recordID.lowercased() }

    /// The entity record ids (lower-cased) currently marked "Not a name" (the latest row per entity holds).
    public static func notNames(_ rows: [CaseMapLinkDismissal]) -> Set<String> {
        Set(CaseMapLinkDismissal.active(rows).compactMap { d in
            d.linkID.hasPrefix(linkPrefix) ? String(d.linkID.dropFirst(linkPrefix.count)) : nil
        })
    }

    /// The active "Not a name" rows (for "Show again"), newest first.
    public static func activeRows(_ rows: [CaseMapLinkDismissal]) -> [CaseMapLinkDismissal] {
        CaseMapLinkDismissal.active(rows).filter { $0.linkID.hasPrefix(linkPrefix) }.sorted { $0.recordedAt > $1.recordedAt }
    }

    /// Whether a found "name" is only ordinary words — transaction or document words, months, weekdays, greetings — or has
    /// no capital letter in a script that has capitals. Conservative: one word that is not on the list keeps the name
    /// ("City Bank", "Bill Evans" are kept; "Bank transfer", "Bill", "Invoice INV" are set aside).
    public static func isOrdinaryWords(_ name: String) -> Bool {
        let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let letters = words.filter { $0.contains(where: \.isLetter) }
        guard !letters.isEmpty else { return true }   // digits or punctuation only
        // A script with capitals, and not one capital anywhere: read as ordinary words ("bank transfer").
        let cased = letters.joined().contains { $0.isUppercase || $0.isLowercase }
        if cased, !letters.joined().contains(where: \.isUppercase) { return true }
        return letters.allSatisfy { w in
            let lw = w.lowercased()
            return ordinaryWords.contains(lw) || (lw.count <= 3 && lw.allSatisfy(\.isLetter) && w == w.uppercased() && codeWords.contains(lw))
        }
    }

    /// Transaction, document and calendar words in English (the reader's language for v1 documents).
    static let ordinaryWords: Set<String> = [
        // money and transactions
        "bank", "transfer", "transfers", "transferred", "bill", "bills", "billing", "invoice", "invoices", "invoiced", "receipt", "receipts",
        "payment", "payments", "paid", "pay", "payable", "receivable", "statement", "statements", "account", "accounts", "amount", "amounts",
        "balance", "total", "subtotal", "tax", "vat", "gst", "tds", "due", "debit", "credit", "deposit", "withdrawal", "cheque", "check",
        "wire", "refund", "refunds", "fee", "fees", "charge", "charges", "order", "orders", "purchase", "sale", "sales", "quote",
        "quotation", "estimate", "cash", "card", "loan", "interest", "salary", "transaction", "transactions", "remittance", "advance",
        "reimbursement", "expense", "expenses", "ledger", "voucher", "net", "gross", "outstanding",
        "overdue", "reversal", "reversed", "duplicate", "resend", "resent", "copy", "original", "approval", "approved", "approve",
        "request", "requested", "reminder", "urgent", "beneficiary", "payee", "payer", "supplier", "vendor", "customer",
        "client", "goods", "services", "service", "delivery", "shipment", "dispatch", "neft", "rtgs", "imps", "upi", "swift", "iban",
        "ifsc", "sort", "code", "branch", "online", "banking",
        // documents and correspondence
        "document", "documents", "page", "pages", "file", "files", "report", "summary", "reference", "ref", "number", "no", "details",
        "detail", "subject", "re", "fw", "fwd", "attachment", "attachments", "attached", "letter", "memo", "note", "notes", "email",
        "mail", "message", "minutes", "agenda", "contract", "agreement", "terms", "schedule", "annex", "annexure", "appendix", "exhibit",
        "dear", "regards", "thanks", "thank", "you", "sir", "madam", "hello", "hi", "kind", "best", "please", "find", "below", "above",
        "date", "dated", "time", "today", "yesterday", "tomorrow",
        // calendar
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december",
        "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
    ]

    /// Short upper-case codes that are document abbreviations, not initials ("INV", "PO", "GRN").
    static let codeWords: Set<String> = ["inv", "po", "grn", "txn", "ref", "pdf", "doc", "a/c", "ac", "dr", "cr", "no"]
}
